using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Windows.Foundation;
using Windows.Media;
using Windows.Media.Control;

partial class SlateHUDHelper
{
    const string MediaWakeName = "Local\\SlateHUDHelper.MediaWake";
    const string CoverRefreshName = "Local\\SlateHUDHelper.CoverRefresh";
    const string NoTrack = "TITLE=No Track Playing||ARTIST=Unknown Artist||ALBUM=||STATE=0||POS=00:00||DUR=00:00||POSSEC=0||DURSEC=0||PROG=0||COVER=||ACCENT=||PLAYER=||PLAYERNAME=||LOCKED=0||SESSIONS=0||SESSIONLIST=||CAPS=0,0,0,0,0,0||SHUFFLE=0||REPEAT=0";

    // Playback position is shown this many ms ahead to cancel the delay between sampling and drawing.
    const int PositionLeadMs = 500;
    static GlobalSystemMediaTransportControlsSessionManager subscribedMgr = null;
    static volatile EventWaitHandle daemonWakeHandle = null;
    static long lastTimelineWakeTicks = 0;
    static volatile bool wakeFollowUpRequested = false;
    static bool playerPrefCached = false;
    static PlayerPreference cachedPlayerPref;
    static readonly object playerPrefLock = new object();
    static readonly object playerNameCacheLock = new object();
    static readonly Dictionary<string, string> friendlyNameCache = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    static readonly Dictionary<string, bool> musicAppCache = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
    static readonly char[] PipeWhitespace = new[] { ' ', '\t' };

    static bool SignalMediaWake(string eventName)
    {
        if (string.Equals(eventName, MediaWakeName, StringComparison.Ordinal))
        {
            EventWaitHandle local = daemonWakeHandle;
            if (local != null)
            {
                try { return local.Set(); } catch { }
            }
        }
        EventWaitHandle wake;
        if (!EventWaitHandle.TryOpenExisting(eventName, out wake)) return false;
        using (wake) return wake.Set();
    }

    static void SignalDaemonMediaWake(string eventName, bool requestFollowUp)
    {
        if (!requestFollowUp)
        {
            long nowTicks = Stopwatch.GetTimestamp();
            long prevTicks = Interlocked.Read(ref lastTimelineWakeTicks);
            long minDelta = Stopwatch.Frequency / 4; // 250ms throttle
            if (prevTicks != 0 && nowTicks - prevTicks < minDelta) return;
            Interlocked.Exchange(ref lastTimelineWakeTicks, nowTicks);
        }
        else
        {
            wakeFollowUpRequested = true;
        }
        SignalMediaWake(eventName);
    }

    internal static bool RequestCoverRefresh(string refreshName, string wakeName)
    {
        if (!SignalMediaWake(refreshName)) return false;
        SignalMediaWake(wakeName);
        return true;
    }

    internal struct PlayerPreference
    {
        public string Id;
        public bool Locked;
    }

    internal static PlayerPreference ReadPlayerPreference(string cacheFolder)
    {
        string preference = Path.Combine(cacheFolder, "media_player.txt");
        if (!File.Exists(preference)) return new PlayerPreference();
        for (int attempt = 0; attempt < 3; attempt++)
        {
            try
            {
                using (var stream = new FileStream(preference, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (var reader = new StreamReader(stream, Encoding.UTF8))
                {
                    string raw = (reader.ReadToEnd() ?? "").Trim();
                    if (raw.Length == 0) return new PlayerPreference();
                    if (raw.StartsWith("LOCK=", StringComparison.OrdinalIgnoreCase))
                        return new PlayerPreference { Id = raw.Substring(5).Trim(), Locked = true };
                    if (raw.StartsWith("PREFER=", StringComparison.OrdinalIgnoreCase))
                        return new PlayerPreference { Id = raw.Substring(7).Trim(), Locked = false };
                    return new PlayerPreference { Id = raw, Locked = false };
                }
            }
            catch (FileNotFoundException) { return new PlayerPreference(); }
            catch (DirectoryNotFoundException) { return new PlayerPreference(); }
            catch (IOException) { if (attempt == 2) return new PlayerPreference(); Thread.Sleep(10); }
            catch (UnauthorizedAccessException) { return new PlayerPreference(); }
        }
        return new PlayerPreference();
    }

    static PlayerPreference ReadCachedPlayerPreference(string cacheFolder)
    {
        if (!isDaemonProcess) return ReadPlayerPreference(cacheFolder);
        lock (playerPrefLock)
        {
            if (!playerPrefCached)
            {
                cachedPlayerPref = ReadPlayerPreference(cacheFolder);
                playerPrefCached = true;
            }
            return cachedPlayerPref;
        }
    }

    internal static bool WritePlayerPreference(string cacheFolder, string id, bool locked)
    {
        if (string.IsNullOrWhiteSpace(id)) return false;
        Directory.CreateDirectory(cacheFolder);
        bool ok = WriteFast(Path.Combine(cacheFolder, "media_player.txt"), (locked ? "LOCK=" : "") + id.Trim());
        if (ok && isDaemonProcess)
        {
            lock (playerPrefLock)
            {
                cachedPlayerPref = new PlayerPreference { Id = id.Trim(), Locked = locked };
                playerPrefCached = true;
            }
        }
        return ok;
    }

    internal static bool ResetPlayerPreference(string cacheFolder, int retries = 5, int delayMs = 25)
    {
        string preference = Path.Combine(cacheFolder, "media_player.txt");
        for (int attempt = 0; attempt <= retries; attempt++)
        {
            if (!File.Exists(preference))
            {
                if (isDaemonProcess)
                {
                    lock (playerPrefLock) { cachedPlayerPref = new PlayerPreference(); playerPrefCached = true; }
                }
                return true;
            }
            try
            {
                File.Delete(preference);
                if (!File.Exists(preference))
                {
                    if (isDaemonProcess)
                    {
                        lock (playerPrefLock) { cachedPlayerPref = new PlayerPreference(); playerPrefCached = true; }
                    }
                    return true;
                }
            }
            catch (FileNotFoundException) { return true; }
            catch (DirectoryNotFoundException) { return true; }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
            if (attempt < retries && delayMs > 0) Thread.Sleep(delayMs);
        }
        return !File.Exists(preference);
    }

    static void ManagerSessionsChanged(GlobalSystemMediaTransportControlsSessionManager sender, SessionsChangedEventArgs args)
    {
        SignalDaemonMediaWake(MediaWakeName, true);
    }

    static void ManagerCurrentSessionChanged(GlobalSystemMediaTransportControlsSessionManager sender, CurrentSessionChangedEventArgs args)
    {
        SignalDaemonMediaWake(MediaWakeName, true);
    }

    static void TrackManagerEvents(GlobalSystemMediaTransportControlsSessionManager mgr)
    {
        if (object.Equals(subscribedMgr, mgr)) return;
        if (subscribedMgr != null)
        {
            try { subscribedMgr.SessionsChanged -= ManagerSessionsChanged; } catch { }
            try { subscribedMgr.CurrentSessionChanged -= ManagerCurrentSessionChanged; } catch { }
        }
        subscribedMgr = mgr;
        if (mgr != null)
        {
            try { mgr.SessionsChanged += ManagerSessionsChanged; } catch { }
            try { mgr.CurrentSessionChanged += ManagerCurrentSessionChanged; } catch { }
        }
    }

    static Task<bool> WaitHandleAsync(WaitHandle handle, int timeoutMs)
    {
        var tcs = new TaskCompletionSource<bool>();
        object gate = new object();
        RegisteredWaitHandle reg = null;
        bool completed = false;
        reg = ThreadPool.RegisterWaitForSingleObject(handle, delegate(object state, bool timedOut)
        {
            RegisteredWaitHandle toUnregister = null;
            lock (gate)
            {
                if (completed) return;
                completed = true;
                toUnregister = reg;
                reg = null;
            }
            if (toUnregister != null) { try { toUnregister.Unregister(null); } catch { } }
            tcs.TrySetResult(!timedOut);
        }, null, timeoutMs, true);
        lock (gate)
        {
            if (completed && reg != null)
            {
                try { reg.Unregister(null); } catch { }
                reg = null;
            }
        }
        return tcs.Task;
    }

    static async Task MediaLoop()
    {
        GlobalSystemMediaTransportControlsSessionManager mgr = null;
        string lastMedia = null;
        var healthPublisher = new SnapshotPublisher();
        string mediaPath = Path.Combine(SnapshotCacheDir, "media.txt");
        string healthPath = Path.Combine(SnapshotCacheDir, "media-health.txt");
        DateTime nextCoverCleanup = DateTime.MinValue;
        bool followUp = false;
        using (var refresh = new EventWaitHandle(false, EventResetMode.AutoReset, CoverRefreshName))
        using (var wake = new EventWaitHandle(false, EventResetMode.AutoReset, MediaWakeName))
        {
            daemonWakeHandle = wake;
            try
            {
                while (true)
                {
                    if (!mediaNeeded)
                    {
                        TrackMediaSession(null);
                        TrackManagerEvents(null);
                        mgr = null;
                        lastMedia = null;
                        followUp = false;
                        await WaitHandleAsync(wake, 5000);
                        continue;
                    }
                    bool connected = false;
                    try
                    {
                        if (refresh.WaitOne(0)) InvalidateArtwork();
                        if (mgr == null) mgr = await AsTask(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
                        TrackManagerEvents(mgr);
                        string media = await BuildMediaStatus(mgr, lastMedia == null);
                        connected = (media == lastMedia && (ShouldSkipDiskForStream(mediaPath) || File.Exists(mediaPath))) || WriteFast(mediaPath, media);
                        if (connected) lastMedia = media;
                    }
                    catch
                    {
                        TrackMediaSession(null);
                        TrackManagerEvents(null);
                        mgr = null;
                        if (lastMedia != NoTrack && WriteFast(mediaPath, NoTrack)) lastMedia = NoTrack;
                    }

                    healthPublisher.Publish(healthPath,
                        "CONNECTED=" + (connected ? "1" : "0"), UnixSeconds(DateTimeOffset.UtcNow), 2);
                    DateTime nowUtc = DateTime.UtcNow;
                    if (nowUtc >= nextCoverCleanup)
                    {
                        nextCoverCleanup = nowUtc.AddSeconds(60);
                        string currentCover;
                        lock (artworkLock) { currentCover = activeCoverPath; }
                        CleanupCovers(CoverCacheDir, currentCover, nowUtc);
                    }
                    bool isPlaying = lastMedia != null && lastMedia.IndexOf("||STATE=1||", StringComparison.Ordinal) >= 0;
                    int delay = followUp ? 150 : (isPlaying ? 1000 : 2000);
                    bool woken = await WaitHandleAsync(wake, delay);
                    followUp = woken && wakeFollowUpRequested;
                    wakeFollowUpRequested = false;
                }
            }
            finally
            {
                daemonWakeHandle = null;
            }
        }
    }

    // ------------------------------------------------------------------ SMTC helpers
    internal static async Task<T> Bounded<T>(Task<T> task, int timeoutMs, Action cancel)
    {
        using (var timer = new CancellationTokenSource())
        {
            if (await Task.WhenAny(task, Task.Delay(timeoutMs, timer.Token)) != task)
            {
                try { cancel(); } catch { }
                ObserveFailure(task);
                throw new TimeoutException("Media operation timed out");
            }
            timer.Cancel();
            return await task;
        }
    }

    static void ObserveFailure(Task task)
    {
        task.ContinueWith(t => { var ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
    }

    static Task<T> AsTask<T>(IAsyncOperation<T> operation)
    {
        var tcs = new TaskCompletionSource<T>();
        operation.Completed = (info, status) =>
        {
            try
            {
                if (status == AsyncStatus.Completed) tcs.TrySetResult(info.GetResults());
                else if (status == AsyncStatus.Error) tcs.TrySetException(info.ErrorCode);
                else tcs.TrySetCanceled();
            }
            catch (Exception ex) { tcs.TrySetException(ex); }
        };
        return Bounded(tcs.Task, 1500, () => operation.Cancel());
    }

    internal static bool IsMusicApp(string id)
    {
        if (string.IsNullOrEmpty(id)) return false;
        lock (playerNameCacheLock)
        {
            bool cached;
            if (musicAppCache.TryGetValue(id, out cached)) return cached;
        }
        string lower = id.ToLowerInvariant();
        bool result = lower.Contains("youtube") || lower.Contains("pear") || lower.Contains("spotify") ||
               lower.Contains("applemusic") || lower.Contains("zunemusic") || lower.Contains("tidal") ||
               lower.Contains("deezer") || lower.Contains("qobuz") || lower.Contains("amazonmusic") ||
               lower.Contains("musicbee") || lower.Contains("foobar2000") || lower.Contains("aimp") ||
               lower.Contains("winamp") || lower.Contains("vlc") || lower.Contains("dopamine") ||
               lower.Contains("cider") || lower.Contains("plexamp") || lower.Contains("audacious") ||
               lower.Contains("mediamonkey") || lower.Contains("soundcloud") || lower.Contains("itunes") ||
               lower.Contains("groove");
        lock (playerNameCacheLock)
        {
            if (musicAppCache.Count < 128) musicAppCache[id] = result;
        }
        return result;
    }

    internal static string FriendlyPlayerName(string id)
    {
        if (string.IsNullOrWhiteSpace(id)) return "";
        lock (playerNameCacheLock)
        {
            string cached;
            if (friendlyNameCache.TryGetValue(id, out cached)) return cached;
        }
        string s = id.Trim();
        string lower = s.ToLowerInvariant();
        string result = null;
        if (lower == "com.github.th-ch.youtube-music" || lower.Contains("youtube-music") ||
            lower.Contains("youtubemusic") || lower.Contains("pear")) result = "YouTube Music";
        else if (lower.Contains("spotify")) result = "Spotify";
        else if (lower.Contains("applemusic")) result = "Apple Music";
        else if (lower.Contains("zunemusic") || lower.Contains("windowsmediaplayer") || lower.Contains("media.player")) result = "Media Player";
        else if (lower.Contains("tidal")) result = "TIDAL";
        else if (lower.Contains("deezer")) result = "Deezer";
        else if (lower.Contains("qobuz")) result = "Qobuz";
        else if (lower.Contains("amazonmusic")) result = "Amazon Music";
        else if (lower.Contains("musicbee")) result = "MusicBee";
        else if (lower.Contains("foobar2000")) result = "foobar2000";
        else if (lower.Contains("aimp")) result = "AIMP";
        else if (lower.Contains("vlc")) result = "VLC";
        else if (lower.Contains("cider")) result = "Cider";
        else if (lower.Contains("plexamp")) result = "Plexamp";
        else if (lower.Contains("winamp")) result = "Winamp";
        else if (lower.Contains("dopamine")) result = "Dopamine";
        else if (lower.Contains("audacious")) result = "Audacious";
        else if (lower.Contains("mediamonkey")) result = "MediaMonkey";
        else if (lower.Contains("soundcloud")) result = "SoundCloud";
        else if (lower.Contains("itunes")) result = "iTunes";
        else if (lower.Contains("msedge")) result = "Edge";
        else if (lower.Contains("chrome")) result = "Chrome";
        else if (lower.Contains("brave")) result = "Brave";
        else if (lower.Contains("firefox")) result = "Firefox";
        else if (lower.Contains("opera")) result = "Opera";
        else if (lower.Contains("vivaldi")) result = "Vivaldi";
        else if (lower.Contains("discord")) result = "Discord";
        if (result == null)
        {
            int slash = Math.Max(s.LastIndexOf('\\'), s.LastIndexOf('/'));
            if (slash >= 0 && slash + 1 < s.Length) s = s.Substring(slash + 1);
            int bang = s.IndexOf('!');
            int underscore = s.IndexOf('_');
            if (bang > 0 && underscore > 0 && underscore < bang)
            {
                string pkg = s.Substring(0, underscore);
                int dot = pkg.LastIndexOf('.');
                if (dot >= 0 && dot + 1 < pkg.Length) pkg = pkg.Substring(dot + 1);
                if (!string.IsNullOrWhiteSpace(pkg)) s = pkg;
            }
            if (s.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                s = s.Substring(0, s.Length - 4);
            result = Clean(s, "Media player");
        }
        lock (playerNameCacheLock)
        {
            if (friendlyNameCache.Count < 128) friendlyNameCache[id] = result;
        }
        return result;
    }

    static string FormatSessionList(IReadOnlyList<GlobalSystemMediaTransportControlsSession> sessions)
    {
        if (sessions == null || sessions.Count == 0) return "";
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var entries = new List<string>();
        for (int i = 0; i < sessions.Count && entries.Count < 8; i++)
        {
            string rawId = (sessions[i].SourceAppUserModelId ?? "").Trim();
            if (string.IsNullOrEmpty(rawId)) continue;
            string safeId = Clean(rawId, "").Replace(";", " ").Replace("~", " ");
            if (string.IsNullOrEmpty(safeId) || !seen.Add(safeId)) continue;
            string friendly = Clean(FriendlyPlayerName(rawId), safeId).Replace(";", " ").Replace("~", " ");
            entries.Add(safeId + "~" + friendly);
        }
        return string.Join(";", entries.ToArray());
    }

    internal struct SessionCandidate
    {
        public string Id;
        public bool Playing;
        public bool IsMusic;
        public bool IsCurrent;
    }

    internal static int ChooseSessionIndex(IList<SessionCandidate> candidates, PlayerPreference pref)
    {
        if (candidates == null || candidates.Count == 0) return -1;
        if (pref.Locked && !string.IsNullOrEmpty(pref.Id))
        {
            for (int i = 0; i < candidates.Count; i++)
                if (string.Equals(candidates[i].Id, pref.Id, StringComparison.OrdinalIgnoreCase)) return i;
        }
        if (!string.IsNullOrEmpty(pref.Id))
        {
            for (int i = 0; i < candidates.Count; i++)
                if (candidates[i].Playing && string.Equals(candidates[i].Id, pref.Id, StringComparison.OrdinalIgnoreCase)) return i;
        }
        for (int i = 0; i < candidates.Count; i++)
            if (candidates[i].Playing && candidates[i].IsMusic) return i;
        for (int i = 0; i < candidates.Count; i++)
            if (candidates[i].Playing) return i;
        if (!string.IsNullOrEmpty(pref.Id))
        {
            for (int i = 0; i < candidates.Count; i++)
                if (string.Equals(candidates[i].Id, pref.Id, StringComparison.OrdinalIgnoreCase)) return i;
        }
        for (int i = 0; i < candidates.Count; i++)
            if (candidates[i].IsMusic) return i;
        for (int i = 0; i < candidates.Count; i++)
            if (candidates[i].IsCurrent) return i;
        return 0;
    }

    static GlobalSystemMediaTransportControlsSession SelectBestSession(GlobalSystemMediaTransportControlsSessionManager mgr)
    {
        IReadOnlyList<GlobalSystemMediaTransportControlsSession> sessions;
        GlobalSystemMediaTransportControlsSessionPlaybackInfo pb;
        return SelectBestSession(mgr, ReadCachedPlayerPreference(CacheDir), out sessions, out pb);
    }

    static GlobalSystemMediaTransportControlsSession SelectBestSession(GlobalSystemMediaTransportControlsSessionManager mgr, PlayerPreference pref)
    {
        IReadOnlyList<GlobalSystemMediaTransportControlsSession> sessions;
        GlobalSystemMediaTransportControlsSessionPlaybackInfo pb;
        return SelectBestSession(mgr, pref, out sessions, out pb);
    }

    static GlobalSystemMediaTransportControlsSession SelectBestSession(
        GlobalSystemMediaTransportControlsSessionManager mgr,
        PlayerPreference pref,
        out IReadOnlyList<GlobalSystemMediaTransportControlsSession> allSessions,
        out GlobalSystemMediaTransportControlsSessionPlaybackInfo selectedPlaybackInfo)
    {
        var sessions = mgr.GetSessions();
        allSessions = sessions;
        selectedPlaybackInfo = null;
        if (sessions == null || sessions.Count == 0)
        {
            var cur = mgr.GetCurrentSession();
            if (cur != null) selectedPlaybackInfo = cur.GetPlaybackInfo();
            return cur;
        }
        var current = mgr.GetCurrentSession();
        var candidates = new SessionCandidate[sessions.Count];
        var playbacks = new GlobalSystemMediaTransportControlsSessionPlaybackInfo[sessions.Count];
        for (int i = 0; i < sessions.Count; i++)
        {
            var s = sessions[i];
            string id = s.SourceAppUserModelId ?? "";
            var pb = s.GetPlaybackInfo();
            playbacks[i] = pb;
            candidates[i] = new SessionCandidate
            {
                Id = id,
                Playing = pb != null && pb.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing,
                IsMusic = IsMusicApp(id),
                IsCurrent = current != null && string.Equals(id, current.SourceAppUserModelId, StringComparison.OrdinalIgnoreCase)
            };
        }
        int best = ChooseSessionIndex(candidates, pref);
        if (best >= 0 && best < sessions.Count)
        {
            selectedPlaybackInfo = playbacks[best];
            return sessions[best];
        }
        if (current != null)
        {
            selectedPlaybackInfo = current.GetPlaybackInfo();
            return current;
        }
        selectedPlaybackInfo = playbacks[0];
        return sessions[0];
    }

    static string Clean(string input, string fallback)
    {
        if (string.IsNullOrWhiteSpace(input)) return fallback;
        return input.Replace("\r", " ").Replace("\n", " ").Replace("||", " ").Trim();
    }

    static string FormatTime(TimeSpan ts)
    {
        if (ts.TotalSeconds < 0) ts = TimeSpan.Zero;
        if (ts.TotalHours >= 1)
            return string.Format("{0}:{1:D2}:{2:D2}", (int)ts.TotalHours, ts.Minutes, ts.Seconds);
        return string.Format("{0:D2}:{1:D2}", (int)ts.TotalMinutes, ts.Seconds);
    }

    // Same line format the NowPlaying skin has always parsed.
    static Task<string> BuildMediaStatus(GlobalSystemMediaTransportControlsSessionManager mgr)
    {
        return BuildMediaStatus(mgr, false);
    }

    static async Task<string> BuildMediaStatus(GlobalSystemMediaTransportControlsSessionManager mgr, bool deferCoverRead)
    {
        if (mgr == null) return NoTrack;
        PlayerPreference pref = ReadCachedPlayerPreference(CacheDir);
        IReadOnlyList<GlobalSystemMediaTransportControlsSession> allSessions;
        GlobalSystemMediaTransportControlsSessionPlaybackInfo pbInfo;
        var session = SelectBestSession(mgr, pref, out allSessions, out pbInfo);
        TrackMediaSession(session);
        if (session == null) return NoTrack;

        var props = await AsTask(session.TryGetMediaPropertiesAsync());
        if (pbInfo == null) pbInfo = session.GetPlaybackInfo();
        var timeline = session.GetTimelineProperties();

        string title = Clean(props != null ? props.Title : null, "No Track Playing");
        string artist = Clean(props != null ? props.Artist : null, "Unknown Artist");
        string albumRaw = props != null && !string.IsNullOrWhiteSpace(props.AlbumTitle) ? props.AlbumTitle.Trim() : "";
        string album = Clean(albumRaw, "");
        string player = session.SourceAppUserModelId ?? "";

        string trackKey = player + "\t" + title + "\t" + artist + "\t" + albumRaw;
        UpdateTrackIdentity(trackKey, title, artist, albumRaw);

        int state = 0;
        if (pbInfo != null)
        {
            if (pbInfo.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing) state = 1;
            else if (pbInfo.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Paused) state = 2;
        }

        TimeSpan pos = TimeSpan.Zero, dur = TimeSpan.Zero;
        int prog = 0;
        if (timeline != null)
        {
            dur = timeline.EndTime - timeline.StartTime;
            pos = timeline.Position - timeline.StartTime;

            if (state == 1 && timeline.LastUpdatedTime != DateTimeOffset.MinValue)
            {
                var elapsed = DateTimeOffset.UtcNow - timeline.LastUpdatedTime;
                if (elapsed.TotalSeconds > 0 && elapsed.TotalSeconds < 3600) pos = pos + elapsed;
                pos = pos + TimeSpan.FromMilliseconds(PositionLeadMs);   // helper poll + skin read delay
            }
            if (dur.TotalSeconds > 0)
            {
                if (pos > dur) pos = dur;
                if (pos < TimeSpan.Zero) pos = TimeSpan.Zero;
                prog = (int)Math.Round((pos.TotalSeconds / dur.TotalSeconds) * 100.0);
            }
        }

        string coverKey = session.SourceAppUserModelId + "\n" + title + "\n" + artist + "\n" +
            (props == null ? "" : props.AlbumTitle) + "\n" + dur.Ticks.ToString(CultureInfo.InvariantCulture);
        DateTime coverTime = DateTime.UtcNow;
        int generation = Interlocked.CompareExchange(ref artworkVersion, 0, 0);

        bool isBrowser = IsBrowser(session.SourceAppUserModelId);
        bool shouldCheckCover = false;
        bool needSmtcRead = false;
        int smtcRequestGen = 0;
        lock (artworkLock)
        {
            shouldCheckCover = coverSchedule.Due(coverKey, generation, coverTime);
            if (shouldCheckCover)
            {
                smtcRequestGen = artworkGeneration;
                if (props != null && title != "No Track Playing")
                {
                    // After the initial 10s stabilization window, stop re-reading SMTC thumbnails
                    // while a valid non-stale cover is already cached for this track.
                    bool hasValidCover = !string.IsNullOrEmpty(activeCoverPath) && string.IsNullOrEmpty(staleCoverHash);
                    bool skipSteadyRead = hasValidCover && !coverSchedule.InRetryWindow(coverTime);
                    needSmtcRead = !skipSteadyRead && (trackKey != onlineArtworkTrack || string.IsNullOrEmpty(activeCoverPath));
                }
                else
                {
                    activeCoverPath = "";
                    activeCoverAccent = "";
                    coverSchedule.Attempted(coverTime);
                }
            }
        }

        bool smtcHighResSquare = false;
        bool deferredCoverStarted = false;
        if (deferCoverRead && shouldCheckCover && needSmtcRead && props != null && props.Thumbnail != null && title != "No Track Playing")
        {
            deferredCoverStarted = true;
            var thumbRef = props.Thumbnail;
            int reqGen = smtcRequestGen;
            string reqTrackKey = trackKey;
            bool reqIsBrowser = isBrowser;
            DateTime reqCoverTime = coverTime;
            string reqTitle = title;
            string reqArtist = artist;
            Task.Run(async () =>
            {
                try
                {
                    byte[] smtcBytes = await ReadCoverBytes(thumbRef);
                    string publishedPath = null;
                    string smtcHash = null;
                    string smtcAccent = "";
                    bool highResSquare = false;
                    bool unchangedValidCover = false;
                    if (smtcBytes != null && smtcBytes.Length > 0)
                    {
                        smtcHash = HashBytes(smtcBytes);
                        bool isStale;
                        lock (artworkLock)
                        {
                            isStale = !string.IsNullOrEmpty(staleCoverHash) &&
                                      string.Equals(smtcHash, staleCoverHash, StringComparison.OrdinalIgnoreCase);
                            unchangedValidCover = !isStale &&
                                                  !string.IsNullOrEmpty(activeCoverPath) &&
                                                  string.Equals(smtcHash, lastCoverHash, StringComparison.OrdinalIgnoreCase);
                        }
                        if (!isStale && !unchangedValidCover)
                        {
                            publishedPath = PublishCover(CoverCacheDir, smtcBytes, smtcHash);
                            if (!string.IsNullOrEmpty(publishedPath))
                                AnalyzeCoverImage(smtcBytes, reqIsBrowser, out smtcAccent, out highResSquare);
                        }
                    }

                    bool triggerOnlineAsync = false;
                    lock (artworkLock)
                    {
                        if (reqGen == artworkGeneration && string.Equals(reqTrackKey, lastTrackKey, StringComparison.Ordinal))
                        {
                            if (reqTrackKey != onlineArtworkTrack || string.IsNullOrEmpty(activeCoverPath))
                            {
                                if (smtcBytes != null && smtcBytes.Length > 0)
                                {
                                    if (!string.IsNullOrEmpty(staleCoverHash) && string.Equals(smtcHash, staleCoverHash, StringComparison.OrdinalIgnoreCase))
                                    {
                                        activeCoverPath = "";
                                        activeCoverAccent = "";
                                    }
                                    else if (!unchangedValidCover)
                                    {
                                        activeCoverPath = publishedPath ?? "";
                                        activeCoverAccent = !string.IsNullOrEmpty(activeCoverPath) ? smtcAccent : "";
                                        lastCoverHash = smtcHash;
                                        staleCoverHash = "";
                                        staleCoverSourceTrack = "";
                                        if (reqIsBrowser && highResSquare && !string.IsNullOrEmpty(activeCoverPath))
                                            onlineLookupKey = reqTrackKey;
                                    }
                                }
                                else
                                {
                                    activeCoverPath = "";
                                    activeCoverAccent = "";
                                }
                            }
                            coverSchedule.Attempted(reqCoverTime);
                            if ((string.IsNullOrEmpty(activeCoverPath) || reqIsBrowser) && reqTrackKey != onlineLookupKey)
                            {
                                onlineLookupKey = reqTrackKey;
                                triggerOnlineAsync = true;
                            }
                        }
                    }
                    if (triggerOnlineAsync) TriggerOnlineArtworkLookup(reqTitle, reqArtist, reqTrackKey);
                    SignalMediaWake(MediaWakeName);
                }
                catch { }
            });
        }
        else if (shouldCheckCover && props != null && title != "No Track Playing")
        {
            byte[] smtcBytes = needSmtcRead ? await ReadCoverBytes(props.Thumbnail) : null;
            string publishedPath = null;
            string smtcHash = null;
            string smtcAccent = "";
            bool unchangedValidCover = false;
            if (needSmtcRead && smtcBytes != null && smtcBytes.Length > 0)
            {
                smtcHash = HashBytes(smtcBytes);
                bool isStale;
                lock (artworkLock)
                {
                    isStale = !string.IsNullOrEmpty(staleCoverHash) &&
                              string.Equals(smtcHash, staleCoverHash, StringComparison.OrdinalIgnoreCase);
                    unchangedValidCover = !isStale &&
                                          !string.IsNullOrEmpty(activeCoverPath) &&
                                          string.Equals(smtcHash, lastCoverHash, StringComparison.OrdinalIgnoreCase);
                }
                if (!isStale && !unchangedValidCover)
                {
                    publishedPath = PublishCover(CoverCacheDir, smtcBytes, smtcHash);
                    if (!string.IsNullOrEmpty(publishedPath))
                    {
                        AnalyzeCoverImage(smtcBytes, isBrowser, out smtcAccent, out smtcHighResSquare);
                    }
                }
            }

            lock (artworkLock)
            {
                if (smtcRequestGen == artworkGeneration && string.Equals(trackKey, lastTrackKey, StringComparison.Ordinal))
                {
                    if (needSmtcRead && (trackKey != onlineArtworkTrack || string.IsNullOrEmpty(activeCoverPath)))
                    {
                        if (smtcBytes != null && smtcBytes.Length > 0)
                        {
                            if (!string.IsNullOrEmpty(staleCoverHash) && string.Equals(smtcHash, staleCoverHash, StringComparison.OrdinalIgnoreCase))
                            {
                                // Stale SMTC thumbnail from previous track detected! Discard it.
                                activeCoverPath = "";
                                activeCoverAccent = "";
                            }
                            else if (!unchangedValidCover)
                            {
                                activeCoverPath = publishedPath ?? "";
                                activeCoverAccent = !string.IsNullOrEmpty(activeCoverPath) ? smtcAccent : "";
                                lastCoverHash = smtcHash;
                                staleCoverHash = "";
                                staleCoverSourceTrack = "";
                                if (isBrowser && smtcHighResSquare && !string.IsNullOrEmpty(activeCoverPath))
                                    onlineLookupKey = trackKey;
                            }
                        }
                        else
                        {
                            activeCoverPath = "";
                            activeCoverAccent = "";
                        }
                    }
                    coverSchedule.Attempted(coverTime);
                }
            }
        }

        // If SMTC provides no cover, or cover is stale, or player is a browser with low-res/stale thumbnail:
        // Trigger background online artwork lookup to fetch official high-res album cover.
        bool triggerOnline = false;
        string coverResult;
        string accentResult;
        lock (artworkLock)
        {
            if (!deferredCoverStarted && title != "No Track Playing" && (string.IsNullOrEmpty(activeCoverPath) || isBrowser) && trackKey != onlineLookupKey)
            {
                onlineLookupKey = trackKey;
                triggerOnline = true;
            }
            coverResult = activeCoverPath;
            accentResult = activeCoverAccent;
        }
        if (triggerOnline) TriggerOnlineArtworkLookup(title, artist, trackKey);

        bool isLocked = pref.Locked && !string.IsNullOrEmpty(pref.Id) &&
                        string.Equals(pref.Id, player, StringComparison.OrdinalIgnoreCase);
        int sessionCount = allSessions != null ? allSessions.Count : 1;
        string sessionList = FormatSessionList(allSessions);
        string playerClean = Clean(player, "Media player");
        string playerFriendly = Clean(FriendlyPlayerName(player), playerClean);

        int posSec = (int)Math.Max(0, Math.Floor(pos.TotalSeconds));
        int durSec = (int)Math.Max(0, Math.Floor(dur.TotalSeconds));

        var controls = pbInfo != null ? pbInfo.Controls : null;
        bool shuffleCap = controls != null && controls.IsShuffleEnabled;
        bool repeatCap = controls != null && controls.IsRepeatEnabled;
        int shuffleVal = (pbInfo != null && pbInfo.IsShuffleActive.HasValue && pbInfo.IsShuffleActive.Value) ? 1 : 0;
        int repeatVal = 0;
        if (pbInfo != null && pbInfo.AutoRepeatMode.HasValue)
        {
            if (pbInfo.AutoRepeatMode.Value == MediaPlaybackAutoRepeatMode.Track) repeatVal = 1;
            else if (pbInfo.AutoRepeatMode.Value == MediaPlaybackAutoRepeatMode.List) repeatVal = 2;
        }
        string caps = controls == null ? "0,0,0,0,0,0" : string.Format(CultureInfo.InvariantCulture,
            "{0},{1},{2},{3},{4},{5}",
            controls.IsPreviousEnabled ? 1 : 0, controls.IsPlayPauseToggleEnabled ? 1 : 0,
            controls.IsNextEnabled ? 1 : 0, controls.IsPlaybackPositionEnabled && dur.TotalSeconds > 0 ? 1 : 0,
            shuffleCap ? 1 : 0, repeatCap ? 1 : 0);
        return string.Format(CultureInfo.InvariantCulture,
            "TITLE={0}||ARTIST={1}||ALBUM={2}||STATE={3}||POS={4}||DUR={5}||POSSEC={6}||DURSEC={7}||PROG={8}||COVER={9}||ACCENT={10}||PLAYER={11}||PLAYERNAME={12}||LOCKED={13}||SESSIONS={14}||SESSIONLIST={15}||CAPS={16}||SHUFFLE={17}||REPEAT={18}",
            title, artist, album, state, FormatTime(pos), FormatTime(dur), posSec, durSec, prog,
            coverResult, accentResult, playerClean, playerFriendly, isLocked ? 1 : 0,
            sessionCount, sessionList, caps, shuffleVal, repeatVal);
    }

    static async Task<string> Status()
    {
        Directory.CreateDirectory(CacheDir);
        var mgr = await AsTask(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
        return await BuildMediaStatus(mgr);
    }

    // ------------------------------------------------------------------ one-shot controls
    static long CalculateSeekPosition(TimeSpan start, TimeSpan end, double percent)
    {
        percent = Math.Max(0, Math.Min(100, percent));
        return start.Ticks + (long)((end.Ticks - start.Ticks) * (percent / 100.0));
    }

    internal static async Task<bool> PublishCommandSnapshot(Func<Task<string>> pollMedia, string mediaPath,
        string healthPath, string baseline, int timeoutMs, int intervalMs)
    {
        var sw = Stopwatch.StartNew();
        string latest = null;
        bool changed = false;
        while (true)
        {
            try { latest = await pollMedia(); }
            catch { latest = null; }
            if (!string.IsNullOrEmpty(latest) && latest != baseline)
            {
                changed = true;
                break;
            }
            if (sw.ElapsedMilliseconds >= timeoutMs) break;
            if (intervalMs > 0) await Task.Delay(intervalMs);
        }
        bool published = false;
        if (!string.IsNullOrEmpty(latest))
        {
            if (!ShouldSkipDiskForStream(mediaPath))
            {
                string dir = Path.GetDirectoryName(mediaPath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            }
            published = WriteFast(mediaPath, latest);
            if (!string.IsNullOrEmpty(healthPath))
                WriteFast(healthPath,
                    "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture) +
                    "\nCONNECTED=" + (published ? "1" : "0"));
        }
        SignalMediaWake(MediaWakeName);
        return changed && published;
    }

    static readonly SemaphoreSlim pipeControlGate = new SemaphoreSlim(1, 1);
    static readonly SemaphoreSlim dnsControlGate = new SemaphoreSlim(1, 1);

    internal struct ControlResult
    {
        public bool Ok;
        public string Message;
    }

    static readonly Regex SafeUwpAumidPattern = new Regex(@"^[A-Za-z0-9._-]+![A-Za-z0-9._-]+$", RegexOptions.CultureInvariant);

    const uint GW_OWNER = 4;
    const int GWL_EXSTYLE = -20;
    const int WS_EX_TOOLWINDOW = 0x00000080;

    delegate bool FocusEnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(FocusEnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hWnd, uint uCmd);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int dwProcessId);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out FocusRect rect);
    [StructLayout(LayoutKind.Sequential)] struct FocusRect { public int Left, Top, Right, Bottom; }

    static bool IsBrowserAumid(string lower)
    {
        return lower.Contains("msedge") || lower.Contains("chrome") || lower.Contains("brave") ||
               lower.Contains("firefox") || lower.Contains("opera") || lower.Contains("vivaldi");
    }

    internal static List<string> GetCandidateProcessNames(string aumid)
    {
        var names = new List<string>();
        if (string.IsNullOrWhiteSpace(aumid)) return names;
        string lower = aumid.ToLowerInvariant();
        bool isBrowser = IsBrowserAumid(lower);
        if (!isBrowser && (lower.Contains("youtube") || lower.Contains("pear")))
        {
            names.Add("YouTube Music");
            names.Add("YouTubeMusic");
            names.Add("youtube-music");
            names.Add("Pear Desktop");
            names.Add("PearDesktop");
        }
        if (lower.Contains("spotify")) names.Add("Spotify");
        if (lower.Contains("applemusic")) names.Add("AppleMusic");
        if (lower.Contains("zunemusic") || lower.Contains("media.player"))
        {
            names.Add("Microsoft.Media.Player");
            names.Add("Music.UI");
        }
        if (lower.Contains("msedge")) names.Add("msedge");
        if (lower.Contains("chrome")) names.Add("chrome");
        if (lower.Contains("brave")) names.Add("brave");
        if (lower.Contains("firefox")) names.Add("firefox");
        if (lower.Contains("opera")) names.Add("opera");
        if (lower.Contains("vivaldi")) names.Add("vivaldi");
        if (lower.Contains("vlc")) names.Add("vlc");
        if (lower.Contains("foobar2000")) names.Add("foobar2000");
        if (lower.Contains("musicbee")) names.Add("MusicBee");
        if (lower.Contains("aimp")) names.Add("AIMP");
        if (lower.Contains("tidal")) names.Add("TIDAL");
        if (lower.Contains("cider")) names.Add("Cider");
        if (lower.Contains("plexamp")) names.Add("Plexamp");

        string baseName = aumid.Trim();
        int slash = Math.Max(baseName.LastIndexOf('\\'), baseName.LastIndexOf('/'));
        if (slash >= 0 && slash + 1 < baseName.Length) baseName = baseName.Substring(slash + 1);
        int bang = baseName.IndexOf('!');
        if (bang > 0) baseName = baseName.Substring(0, bang);
        int underscore = baseName.IndexOf('_');
        if (underscore > 0) baseName = baseName.Substring(0, underscore);
        if (baseName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
            baseName = baseName.Substring(0, baseName.Length - 4);
        if (!string.IsNullOrWhiteSpace(baseName) && !names.Contains(baseName))
            names.Add(baseName);
        return names;
    }

    internal static int ScoreFocusWindow(string windowTitle, string aumid, string trackTitle)
    {
        if (string.IsNullOrWhiteSpace(windowTitle)) return 0;
        string lowerAumid = (aumid ?? "").ToLowerInvariant();
        bool isBrowser = IsBrowserAumid(lowerAumid);
        int score = 0;

        string safeTrack = (trackTitle ?? "").Trim();
        if (safeTrack.Length >= 3 && !string.Equals(safeTrack, "No Track Playing", StringComparison.OrdinalIgnoreCase))
        {
            if (windowTitle.IndexOf(safeTrack, StringComparison.OrdinalIgnoreCase) >= 0)
            {
                score += 100;
            }
            else
            {
                int sep = safeTrack.IndexOf(" - ", StringComparison.Ordinal);
                if (sep >= 4)
                {
                    string prefix = safeTrack.Substring(0, sep).Trim();
                    if (prefix.Length >= 4 && windowTitle.IndexOf(prefix, StringComparison.OrdinalIgnoreCase) >= 0)
                        score += 70;
                }
            }
        }

        if (!isBrowser && (lowerAumid.Contains("youtube") || lowerAumid.Contains("pear")))
        {
            if (windowTitle.IndexOf("youtube music", StringComparison.OrdinalIgnoreCase) >= 0 ||
                windowTitle.IndexOf("pear", StringComparison.OrdinalIgnoreCase) >= 0)
                score += 25;
        }
        else if (isBrowser)
        {
            if (windowTitle.IndexOf("youtube music", StringComparison.OrdinalIgnoreCase) >= 0)
                score += 22;
            else if (windowTitle.IndexOf("youtube", StringComparison.OrdinalIgnoreCase) >= 0)
                score += 20;
        }

        return score;
    }

    static bool FocusPlayerWindow(string aumid)
    {
        return FocusPlayerWindow(aumid, "");
    }

    static bool FocusPlayerWindow(string aumid, string trackTitle)
    {
        if (string.IsNullOrWhiteSpace(aumid)) return false;
        var pids = new HashSet<uint>();
        var candidateSet = new HashSet<string>(GetCandidateProcessNames(aumid), StringComparer.OrdinalIgnoreCase);
        if (candidateSet.Count > 0)
        {
            try
            {
                var procs = Process.GetProcesses();
                for (int p = 0; p < procs.Length; p++)
                {
                    try
                    {
                        if (candidateSet.Contains(procs[p].ProcessName))
                            pids.Add((uint)procs[p].Id);
                    }
                    catch { }
                    finally { procs[p].Dispose(); }
                }
            }
            catch { }
        }

        if (pids.Count > 0)
        {
            IntPtr bestMain = IntPtr.Zero;
            int bestScore = -1;
            long bestArea = -1;
            IntPtr fallbackWnd = IntPtr.Zero;
            long fallbackArea = -1;

            EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
            {
                if (!IsWindowVisible(hWnd) && !IsIconic(hWnd)) return true;
                uint pid;
                GetWindowThreadProcessId(hWnd, out pid);
                if (!pids.Contains(pid)) return true;
                long area = 0;
                if (!IsIconic(hWnd))
                {
                    FocusRect r;
                    if (!GetWindowRect(hWnd, out r) || (r.Right - r.Left) <= 1 || (r.Bottom - r.Top) <= 1)
                        return true;
                    area = (long)(r.Right - r.Left) * (long)(r.Bottom - r.Top);
                }
                else
                {
                    area = 100000;
                }

                bool owned = GetWindow(hWnd, GW_OWNER) != IntPtr.Zero;
                bool tool = (GetWindowLong(hWnd, GWL_EXSTYLE) & WS_EX_TOOLWINDOW) != 0;
                int len = GetWindowTextLength(hWnd);
                if (!owned && !tool && len > 0)
                {
                    var sb = new StringBuilder(Math.Min(len + 1, 512));
                    GetWindowText(hWnd, sb, sb.Capacity);
                    int score = ScoreFocusWindow(sb.ToString(), aumid, trackTitle);
                    if (score > bestScore || (score == bestScore && area > bestArea))
                    {
                        bestScore = score;
                        bestArea = area;
                        bestMain = hWnd;
                    }
                }
                else if (area > fallbackArea)
                {
                    fallbackArea = area;
                    fallbackWnd = hWnd;
                }
                return true;
            }, IntPtr.Zero);

            IntPtr target = bestMain != IntPtr.Zero ? bestMain : fallbackWnd;
            if (target != IntPtr.Zero)
            {
                try { AllowSetForegroundWindow(-1); } catch { }
                if (IsIconic(target)) ShowWindow(target, 9);
                BringWindowToTop(target);
                SetForegroundWindow(target);
                return true;
            }
        }

        string trimmed = aumid.Trim();
        if (SafeUwpAumidPattern.IsMatch(trimmed))
        {
            try
            {
                var psi = new ProcessStartInfo("explorer.exe", "shell:AppsFolder\\" + trimmed);
                psi.UseShellExecute = true;
                using (Process p = Process.Start(psi)) { }
                return true;
            }
            catch { }
        }
        return false;
    }

    internal static bool IsAllowedPipeCommand(string cmd)
    {
        if (string.IsNullOrEmpty(cmd)) return false;
        return cmd == "playpause" || cmd == "next" || cmd == "prev" || cmd == "seek" ||
               cmd == "shuffle" || cmd == "repeat" ||
               cmd == "nextplayer" || cmd == "lockplayer" || cmd == "resetplayer" ||
               cmd == "refetchcover" || cmd == "selectplayer" || cmd == "focusplayer" ||
               cmd == "powermode" || cmd == "setdns" ||
               cmd == "usageflush" || cmd == "usagereset" || cmd == "usageopen";
    }

    static async Task<ControlResult> ExecuteControlCoreAsync(string[] args)
    {
        if (args == null || args.Length == 0 || string.IsNullOrWhiteSpace(args[0]))
            return new ControlResult { Ok = true, Message = "OK" };

        string cmd = args[0].ToLowerInvariant();
        if (cmd == "powermode")
        {
            string target = args.Length > 1 ? args[1] : "cycle";
            string applied;
            if (!TrySetPowerMode(target, out applied))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not switch Windows power mode" };
            batteryDirty = true;
            try
            {
                bool battPresent;
                string battBody = ReadBatterySnapshotBody(out battPresent);
                if (!string.IsNullOrEmpty(battBody))
                    WriteFast(Path.Combine(SnapshotCacheDir, "battery.txt"),
                        "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture) + "\n" + battBody);
            }
            catch { }
            return new ControlResult { Ok = true, Message = "OK" };
        }
        if (cmd == "usageflush" || cmd == "usagereset" || cmd == "usageopen")
        {
            string usageErr;
            if (!HandleUsageCommand(args, out usageErr))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR " + (string.IsNullOrEmpty(usageErr) ? "Usage command failed" : usageErr) };
            return new ControlResult { Ok = true, Message = "OK" };
        }
        if (cmd == "setdns")
        {
            string dnsErr;
            if (!ApplyDnsCommand(args, out dnsErr))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR " + dnsErr };
            networkDirty = true;
            try
            {
                string netBody = ReadNetworkSnapshotBody();
                if (!string.IsNullOrEmpty(netBody))
                    WriteFast(Path.Combine(SnapshotCacheDir, "network.txt"),
                        "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture) + "\n" + netBody);
            }
            catch { }
            return new ControlResult { Ok = true, Message = "OK" };
        }
        if (cmd == "refetchcover")
        {
            if (!RequestCoverRefresh(CoverRefreshName, MediaWakeName))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Media helper is unavailable for artwork refresh" };
            return new ControlResult { Ok = true, Message = "OK" };
        }

        string mediaPath = Path.Combine(SnapshotCacheDir, "media.txt");
        string healthPath = Path.Combine(SnapshotCacheDir, "media-health.txt");
        string baseline = ShouldSkipDiskForStream(mediaPath)
            ? (ReadSharedStream(SharedMemoryTarget, "media.txt") ?? ReadTextSafe(mediaPath))
            : ReadTextSafe(mediaPath);
        if (cmd == "resetplayer")
        {
            if (!ResetPlayerPreference(CacheDir))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not reset player preference" };
            try
            {
                var resetMgr = await AsTask(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
                if (resetMgr != null)
                    await PublishCommandSnapshot(() => BuildMediaStatus(resetMgr), mediaPath, healthPath, baseline, 600, 40);
                else SignalMediaWake(MediaWakeName);
            }
            catch { SignalMediaWake(MediaWakeName); }
            return new ControlResult { Ok = true, Message = "OK" };
        }

        var mgr = await AsTask(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
        if (mgr == null) return new ControlResult { Ok = true, Message = "OK" };
        var session = SelectBestSession(mgr);
        if (session == null) return new ControlResult { Ok = true, Message = "OK" };

        if (cmd == "focusplayer")
        {
            string trackTitle = "";
            try
            {
                var focusProps = await AsTask(session.TryGetMediaPropertiesAsync());
                if (focusProps != null) trackTitle = Clean(focusProps.Title, "");
            }
            catch { }
            bool focused = FocusPlayerWindow(session.SourceAppUserModelId, trackTitle);
            return focused
                ? new ControlResult { Ok = true, Message = "OK" }
                : new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not focus player window" };
        }

        if (cmd == "selectplayer")
        {
            string targetId = args.Length > 1 ? string.Join(" ", args, 1, args.Length - 1).Trim() : "";
            if (string.IsNullOrEmpty(targetId))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Selected player is unavailable" };
            var sessions = mgr.GetSessions();
            GlobalSystemMediaTransportControlsSession matched = null;
            if (sessions != null)
            {
                for (int i = 0; i < sessions.Count; i++)
                {
                    if (string.Equals(sessions[i].SourceAppUserModelId, targetId, StringComparison.OrdinalIgnoreCase))
                    {
                        matched = sessions[i];
                        break;
                    }
                }
            }
            if (matched == null)
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Selected player is unavailable" };
            PlayerPreference currentPref = ReadPlayerPreference(CacheDir);
            if (!WritePlayerPreference(CacheDir, matched.SourceAppUserModelId, currentPref.Locked))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not switch player preference" };
        }
        else if (cmd == "nextplayer")
        {
            var sessions = mgr.GetSessions();
            PlayerPreference currentPref = ReadPlayerPreference(CacheDir);
            for (int i = 0; i < sessions.Count; i++)
                if (sessions[i].SourceAppUserModelId == session.SourceAppUserModelId)
                {
                    var target = sessions[(i + 1) % sessions.Count];
                    if (!WritePlayerPreference(CacheDir, target.SourceAppUserModelId, currentPref.Locked))
                        return new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not switch player preference" };
                    break;
                }
        }
        else if (cmd == "lockplayer")
        {
            PlayerPreference currentPref = ReadPlayerPreference(CacheDir);
            bool nextLock = !(currentPref.Locked &&
                string.Equals(currentPref.Id, session.SourceAppUserModelId, StringComparison.OrdinalIgnoreCase));
            if (!WritePlayerPreference(CacheDir, session.SourceAppUserModelId, nextLock))
                return new ControlResult { Ok = false, Message = "MEDIA:ERROR Could not lock player preference" };
        }
        else if (cmd == "playpause") await AsTask(session.TryTogglePlayPauseAsync());
        else if (cmd == "next") await AsTask(session.TrySkipNextAsync());
        else if (cmd == "prev") await AsTask(session.TrySkipPreviousAsync());
        else if (cmd == "shuffle")
        {
            var pb = session.GetPlaybackInfo();
            bool nextShuffle = !(pb != null && pb.IsShuffleActive.HasValue && pb.IsShuffleActive.Value);
            await AsTask(session.TryChangeShuffleActiveAsync(nextShuffle));
        }
        else if (cmd == "repeat")
        {
            var pb = session.GetPlaybackInfo();
            MediaPlaybackAutoRepeatMode nextRepeat = MediaPlaybackAutoRepeatMode.List;
            if (pb != null && pb.AutoRepeatMode.HasValue)
            {
                if (pb.AutoRepeatMode.Value == MediaPlaybackAutoRepeatMode.List) nextRepeat = MediaPlaybackAutoRepeatMode.Track;
                else if (pb.AutoRepeatMode.Value == MediaPlaybackAutoRepeatMode.Track) nextRepeat = MediaPlaybackAutoRepeatMode.None;
            }
            await AsTask(session.TryChangeAutoRepeatModeAsync(nextRepeat));
        }
        else if (cmd == "seek" && args.Length > 1)
        {
            double pct;
            if (double.TryParse(args[1], NumberStyles.Any, CultureInfo.InvariantCulture, out pct) && !double.IsNaN(pct))
            {
                var tl = session.GetTimelineProperties();
                if (tl != null && tl.EndTime > tl.StartTime)
                {
                    await AsTask(session.TryChangePlaybackPositionAsync(CalculateSeekPosition(tl.StartTime, tl.EndTime, pct)));
                }
            }
        }
        await PublishCommandSnapshot(() => BuildMediaStatus(mgr), mediaPath, healthPath, baseline, 600, 40);
        return new ControlResult { Ok = true, Message = "OK" };
    }

    internal static async Task<string> ExecutePipeCommandAsync(string line, string pipeName)
    {
        if (string.IsNullOrWhiteSpace(line)) return "MEDIA:ERROR Empty command";
        string trimmed = line.Trim();
        int firstWs = trimmed.IndexOfAny(PipeWhitespace);
        string cmd = (firstWs > 0 ? trimmed.Substring(0, firstWs) : trimmed).ToLowerInvariant();
        if (cmd == "ping") return "OK";

        if (!IsAllowedPipeCommand(cmd))
            return "MEDIA:ERROR Unknown pipe command";

        string[] tokens;
        if (cmd == "selectplayer" && firstWs > 0)
            tokens = new[] { cmd, trimmed.Substring(firstWs + 1).Trim() };
        else
            tokens = trimmed.Split(PipeWhitespace, StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length == 0) return "MEDIA:ERROR Empty command";

        if (cmd == "usageflush" || cmd == "usagereset" || cmd == "usageopen")
        {
            string usageErr = "";
            bool ok = HandleUsageCommand(tokens, out usageErr);
            return ok ? "OK" : "MEDIA:ERROR " + (string.IsNullOrEmpty(usageErr) ? "Usage command failed" : usageErr);
        }
        if (cmd == "setdns")
        {
            await dnsControlGate.WaitAsync();
            try
            {
                string dnsErr = "";
                bool ok = await Task.Run(() => ApplyDnsCommand(tokens, out dnsErr));
                if (!ok) return "MEDIA:ERROR " + (string.IsNullOrEmpty(dnsErr) ? "DNS update failed" : dnsErr);
                networkDirty = true;
                try
                {
                    string netBody = ReadNetworkSnapshotBody();
                    if (!string.IsNullOrEmpty(netBody))
                        WriteFast(Path.Combine(SnapshotCacheDir, "network.txt"),
                            "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture) + "\n" + netBody);
                }
                catch { }
                return "OK";
            }
            catch (Exception ex)
            {
                return "MEDIA:ERROR " + ex.Message;
            }
            finally
            {
                dnsControlGate.Release();
            }
        }

        await pipeControlGate.WaitAsync();
        try
        {
            ControlResult res = await ExecuteControlCoreAsync(tokens);
            return res.Ok ? "OK" : (!string.IsNullOrEmpty(res.Message) ? res.Message : "MEDIA:ERROR Command failed");
        }
        catch (Exception ex)
        {
            return "MEDIA:ERROR " + ex.Message;
        }
        finally
        {
            pipeControlGate.Release();
        }
    }

    const int PipeReadTimeoutMs = 2000;
    const int PipeMaxLineLength = 1024;

    static PipeSecurity CreateCurrentUserPipeSecurity()
    {
        try
        {
            using (WindowsIdentity identity = WindowsIdentity.GetCurrent())
            {
                if (identity == null || identity.User == null) return null;
                var security = new PipeSecurity();
                security.AddAccessRule(new PipeAccessRule(
                    identity.User,
                    PipeAccessRights.ReadWrite | PipeAccessRights.CreateNewInstance,
                    AccessControlType.Allow));
                return security;
            }
        }
        catch
        {
            return null;
        }
    }

    static async Task HandlePipeClientAsync(NamedPipeServerStream server, string pipeName)
    {
        using (server)
        {
            try
            {
                string line;
                using (var reader = new StreamReader(server, Encoding.UTF8, false, 512, true))
                using (var timer = new CancellationTokenSource())
                {
                    Task<string> readTask = reader.ReadLineAsync();
                    if (await Task.WhenAny(readTask, Task.Delay(PipeReadTimeoutMs, timer.Token)) != readTask)
                    {
                        ObserveFailure(readTask);
                        return;
                    }
                    timer.Cancel();
                    line = await readTask;
                }
                if (line != null && line.Length > PipeMaxLineLength) return;

                string reply = await ExecutePipeCommandAsync(line, pipeName);
                using (var writer = new StreamWriter(server, Utf8NoBom, 512, true))
                {
                    writer.NewLine = "\n";
                    writer.WriteLine(reply);
                    writer.Flush();
                }
            }
            catch { }
        }
    }

    static Task PipeServerLoop()
    {
        return PipeServerLoop(PipeName, CancellationToken.None);
    }

    internal static async Task PipeServerLoop(string pipeName, CancellationToken token)
    {
        PipeSecurity pipeSecurity = CreateCurrentUserPipeSecurity();
        while (!token.IsCancellationRequested)
        {
            NamedPipeServerStream server = null;
            CancellationTokenRegistration reg = default(CancellationTokenRegistration);
            bool retryDelay = false;
            try
            {
                server = new NamedPipeServerStream(
                    pipeName,
                    PipeDirection.InOut,
                    NamedPipeServerStream.MaxAllowedServerInstances,
                    PipeTransmissionMode.Byte,
                    PipeOptions.Asynchronous,
                    1024,
                    1024,
                    pipeSecurity);

                if (token.CanBeCanceled)
                {
                    NamedPipeServerStream closingServer = server;
                    reg = token.Register(() => { try { closingServer.Dispose(); } catch { } });
                }

                await Task.Factory.FromAsync(server.BeginWaitForConnection, server.EndWaitForConnection, null);
            }
            catch
            {
                reg.Dispose();
                if (server != null) { try { server.Dispose(); } catch { } }
                if (token.IsCancellationRequested) break;
                retryDelay = true;
            }

            if (retryDelay)
            {
                await Task.Delay(50);
                continue;
            }

            reg.Dispose();
            var accepted = server;
            var ignored = Task.Run(() => HandlePipeClientAsync(accepted, pipeName));
        }
    }

    internal static bool TrySendPipeCommand(string pipeName, string commandLine, int connectTimeoutMs, out string response)
    {
        response = null;
        if (string.IsNullOrWhiteSpace(pipeName) || string.IsNullOrWhiteSpace(commandLine)) return false;
        try
        {
            using (var client = new NamedPipeClientStream(".", pipeName, PipeDirection.InOut, PipeOptions.None))
            {
                client.Connect(connectTimeoutMs);
                using (var writer = new StreamWriter(client, Utf8NoBom, 512, true))
                using (var reader = new StreamReader(client, Encoding.UTF8, false, 512, true))
                {
                    writer.NewLine = "\n";
                    writer.WriteLine(commandLine.Trim());
                    writer.Flush();
                    response = reader.ReadLine();
                    return response != null;
                }
            }
        }
        catch
        {
            response = null;
            return false;
        }
    }

    static async Task<int> Control(string[] args)
    {
        if (args == null || args.Length == 0 || string.IsNullOrWhiteSpace(args[0])) return 0;

        string commandLine = string.Join(" ", args);
        string pipeReply;
        if (!isDaemonProcess && TrySendPipeCommand(PipeName, commandLine, 150, out pipeReply))
        {
            if (string.Equals(pipeReply, "OK", StringComparison.Ordinal)) return 0;
            if (!string.IsNullOrEmpty(pipeReply)) Console.Write(pipeReply);
            return 1;
        }

        ControlResult res = await ExecuteControlCoreAsync(args);
        if (!res.Ok)
        {
            if (!string.IsNullOrEmpty(res.Message)) Console.Write(res.Message);
            return 1;
        }
        return 0;
    }
}
