using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Windows.Media.Control;
using Windows.Storage.Streams;

partial class SlateHUDHelper
{
    // ------------------------------------------------------------------ Artwork & cover cache
    const int ArtworkHttpTimeoutMs = 4000;
    const int MaxHttpArtworkBytes = 16 * 1024 * 1024;
    static readonly object artworkLock = new object();

    static string activeCoverPath = "";
    static string activeCoverAccent = "";
    static string lastTrackKey = "";
    static string lastTrackAlbum = "";
    static string lastCoverHash = "";
    static string staleCoverHash = "";
    static string staleCoverSourceTrack = "";
    static string onlineLookupKey = "";
    static string onlineArtworkTrack = "";

    static CoverSchedule coverSchedule = new CoverSchedule();
    static GlobalSystemMediaTransportControlsSession coverSession;
    static bool coverSubscribed;
    static int artworkVersion;
    static int artworkGeneration;

    static CancellationTokenSource onlineArtworkCts;
    static bool tlsConfigured;
    static readonly char[] HexChars = "0123456789abcdef".ToCharArray();
    static readonly Regex ArtworkIdentityRegex = new Regex(@"[^\p{L}\p{N}]", RegexOptions.CultureInvariant);
    static readonly Regex ArtistTopicRegex = new Regex(@"\s*-\s*Topic$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex TitleDecorationsRegex = new Regex(
        @"\s*[\(\[][^\)\]]*(?:official|video|audio|lyric|remaster|hd|4k|mv|prod\.|feat\.|ft\.|live|version|explicit|clean|deluxe|radio edit|acoustic|mono|stereo)[^\)\]]*[\)\]]",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex TitleFeatRegex = new Regex(@"\s+(?:feat\.?|ft\.?)\s+.*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex TitleSuffixRegex = new Regex(
        @"\s+-\s+(?:\d{4}\s+)?(?:remaster(?:ed)?|live|radio edit|single version|album version|acoustic|demo|mono|stereo|deluxe|instrumental)\b.*$",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex ArtistSplitRegex = new Regex(@"\s*(?:,|&|;|\bx\b|\bfeat\.?\b|\bft\.?\b|/)\s*", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex ArtworkSizeRegex = new Regex(@"100x100bb(\.[a-z]+)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    static void CleanupCovers(string folder, string activePath, DateTime now)
    {
        try
        {
            var files = new DirectoryInfo(folder).GetFiles("cover_*.png");
            Array.Sort(files, (a, b) => b.LastWriteTimeUtc.CompareTo(a.LastWriteTimeUtc));
            // Keep the current image, eight recent covers, and every image younger
            // than five minutes. Rainmeter may still be painting the previous track.
            for (int i = 8; i < files.Length; i++)
                if (!files[i].FullName.Equals(activePath, StringComparison.OrdinalIgnoreCase) &&
                    files[i].LastWriteTimeUtc < now.AddMinutes(-5))
                    try { files[i].Delete(); } catch { }
        }
        catch { }
    }

    static string HashBytes(byte[] bytes)
    {
        if (bytes == null || bytes.Length == 0) return "";
        using (var sha = SHA256.Create())
        {
            byte[] hash = sha.ComputeHash(bytes);
            char[] chars = new char[hash.Length * 2];
            for (int i = 0; i < hash.Length; i++)
            {
                byte b = hash[i];
                chars[i * 2] = HexChars[b >> 4];
                chars[i * 2 + 1] = HexChars[b & 0x0F];
            }
            return new string(chars);
        }
    }

    static string PublishCover(string folder, byte[] bytes)
    {
        if (bytes == null || bytes.Length == 0) return "";
        return PublishCover(folder, bytes, HashBytes(bytes));
    }

    static string PublishCover(string folder, byte[] bytes, string precomputedHash)
    {
        if (bytes == null || bytes.Length == 0 || string.IsNullOrEmpty(precomputedHash)) return "";
        // A new picture needs a new path so Rainmeter also invalidates its image cache.
        // Content identity avoids title/artist collisions and poisoned track caches.
        string path = Path.Combine(folder, "cover_" + precomputedHash + ".png");
        return File.Exists(path) || WriteBytesFast(path, bytes) ? path : "";
    }

    static async Task<byte[]> ReadCoverBytes(IRandomAccessStreamReference thumbnail)
    {
        if (thumbnail == null) return null;
        try
        {
            using (var stream = await AsTask(thumbnail.OpenReadAsync()))
            {
                // Refuse empty or unreasonable thumbnails before allocating a buffer.
                if (stream.Size == 0 || stream.Size > 32 * 1024 * 1024) return null;
                uint size = (uint)stream.Size;
                using (var reader = new DataReader(stream.GetInputStreamAt(0)))
                {
                    if (await AsTask(reader.LoadAsync(size)) != size) return null;
                    byte[] bytes = new byte[size];
                    reader.ReadBytes(bytes);
                    return bytes;
                }
            }
        }
        catch { return null; }
    }

    static async Task<string> ReadCover(IRandomAccessStreamReference thumbnail)
    {
        byte[] bytes = await ReadCoverBytes(thumbnail);
        return bytes != null ? PublishCover(CoverCacheDir, bytes) : "";
    }

    static bool IsBrowser(string id)
    {
        if (string.IsNullOrEmpty(id)) return false;
        string lower = id.ToLowerInvariant();
        return lower.Contains("brave") || lower.Contains("chrome") || lower.Contains("edge") ||
               lower.Contains("firefox") || lower.Contains("opera") || lower.Contains("vivaldi") ||
               lower.Contains("browser");
    }

    static string ArtworkIdentity(string value)
    {
        return ArtworkIdentityRegex.Replace((value ?? "").Normalize().ToLowerInvariant(), "");
    }

    internal static string CleanArtistForArtwork(string artist)
    {
        if (string.IsNullOrWhiteSpace(artist)) return "";
        return ArtistTopicRegex.Replace(artist.Trim(), "").Trim();
    }

    internal static string StripArtworkDecorations(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";
        string cleaned = TitleDecorationsRegex.Replace(text, "");
        cleaned = TitleFeatRegex.Replace(cleaned, "");
        cleaned = TitleSuffixRegex.Replace(cleaned, "");
        return cleaned.Trim();
    }

    internal static string PrimaryArtistIdentity(string artist)
    {
        string cleaned = CleanArtistForArtwork(artist);
        if (string.IsNullOrEmpty(cleaned)) return "";
        string[] parts = ArtistSplitRegex.Split(cleaned);
        return ArtworkIdentity(parts.Length > 0 ? parts[0] : cleaned);
    }

    internal static void AnalyzeCoverImage(byte[] imageBytes, bool checkHighResSquare, out string accent, out bool isHighResSquare)
    {
        accent = "";
        isHighResSquare = false;
        if (imageBytes == null || imageBytes.Length == 0) return;
        try
        {
            using (var ms = new MemoryStream(imageBytes))
            using (var img = Image.FromStream(ms, false, false))
            {
                if (checkHighResSquare)
                    isHighResSquare = img.Width >= 300 && img.Height >= 300 && Math.Abs(img.Width - img.Height) <= 16;
                using (var bmp = new Bitmap(16, 16))
                {
                    using (var g = Graphics.FromImage(bmp))
                    {
                        g.DrawImage(img, 0, 0, 16, 16);
                    }

                    double[] weights = new double[12];
                    double[] sumR = new double[12];
                    double[] sumG = new double[12];
                    double[] sumB = new double[12];

                    for (int y = 0; y < 16; y++)
                    {
                        for (int x = 0; x < 16; x++)
                        {
                            Color c = bmp.GetPixel(x, y);
                            if (c.A < 128) continue;
                            double h, s, l;
                            RgbToHsl(c.R, c.G, c.B, out h, out s, out l);
                            if (l < 0.10 || l > 0.90 || s < 0.15) continue;

                            int bin = (int)Math.Floor(h * 12.0) % 12;
                            if (bin < 0) bin = 0;
                            double w = s * (1.0 - Math.Abs(l - 0.5) * 1.4);
                            if (w < 0.05) w = 0.05;

                            weights[bin] += w;
                            sumR[bin] += c.R * w;
                            sumG[bin] += c.G * w;
                            sumB[bin] += c.B * w;
                        }
                    }

                    int bestBin = 0;
                    double bestWeight = weights[0];
                    for (int b = 1; b < 12; b++)
                    {
                        if (weights[b] > bestWeight)
                        {
                            bestWeight = weights[b];
                            bestBin = b;
                        }
                    }
                    if (bestWeight <= 0.5) return;

                    byte r = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(sumR[bestBin] / bestWeight)));
                    byte gCol = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(sumG[bestBin] / bestWeight)));
                    byte bCol = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(sumB[bestBin] / bestWeight)));

                    byte rUi, gUi, bUi;
                    ClampAccentLuminance(r, gCol, bCol, out rUi, out gUi, out bUi);
                    accent = string.Format(CultureInfo.InvariantCulture, "{0},{1},{2}", rUi, gUi, bUi);
                }
            }
        }
        catch { }
    }

    internal static string ExtractCoverAccent(byte[] imageBytes)
    {
        string accent;
        bool ignored;
        AnalyzeCoverImage(imageBytes, false, out accent, out ignored);
        return accent;
    }

    internal static bool IsHighResSquareImage(byte[] imageBytes)
    {
        if (imageBytes == null || imageBytes.Length == 0) return false;
        try
        {
            using (var ms = new MemoryStream(imageBytes))
            using (var img = Image.FromStream(ms, false, false))
            {
                return img.Width >= 300 && img.Height >= 300 && Math.Abs(img.Width - img.Height) <= 16;
            }
        }
        catch { return false; }
    }

    internal static string MatchingArtwork(string json, string title, string artist)
    {
        if (string.IsNullOrWhiteSpace(title) || string.IsNullOrWhiteSpace(artist) || artist == "Unknown Artist") return null;
        var data = new JavaScriptSerializer().DeserializeObject(json) as Dictionary<string, object>;
        object raw;
        if (data == null || !data.TryGetValue("results", out raw)) return null;
        var results = raw as object[];
        if (results == null) return null;

        string targetTitleExact = ArtworkIdentity(title);
        string targetArtistExact = ArtworkIdentity(artist);

        foreach (var result in results)
        {
            var item = result as Dictionary<string, object>;
            object track, performer, artwork;
            if (item == null || !item.TryGetValue("trackName", out track) ||
                !item.TryGetValue("artistName", out performer) || !item.TryGetValue("artworkUrl100", out artwork)) continue;
            if (ArtworkIdentity(track as string) != targetTitleExact ||
                ArtworkIdentity(performer as string) != targetArtistExact) continue;
            Uri uri;
            if (Uri.TryCreate(artwork as string, UriKind.Absolute, out uri) && uri.Scheme == "https") return uri.AbsoluteUri;
        }

        string cleanTitle = ArtworkIdentity(StripArtworkDecorations(title));
        string cleanArtist = ArtworkIdentity(CleanArtistForArtwork(artist));
        string primaryArtist = PrimaryArtistIdentity(artist);
        if (cleanTitle.Length < 3 || string.IsNullOrEmpty(cleanArtist)) return null;

        foreach (var result in results)
        {
            var item = result as Dictionary<string, object>;
            object track, performer, artwork;
            if (item == null || !item.TryGetValue("trackName", out track) ||
                !item.TryGetValue("artistName", out performer) || !item.TryGetValue("artworkUrl100", out artwork)) continue;
            string trackRaw = track as string;
            string perfRaw = performer as string;
            string candTitleClean = ArtworkIdentity(StripArtworkDecorations(trackRaw));
            string candTitleFull = ArtworkIdentity(trackRaw);
            bool titleMatch = candTitleClean == cleanTitle ||
                (cleanTitle.Length >= 4 && candTitleFull.StartsWith(cleanTitle, StringComparison.Ordinal)) ||
                (candTitleClean.Length >= 4 && cleanTitle.StartsWith(candTitleClean, StringComparison.Ordinal));
            if (!titleMatch) continue;

            string candArtistClean = ArtworkIdentity(CleanArtistForArtwork(perfRaw));
            string candPrimary = PrimaryArtistIdentity(perfRaw);
            bool artistMatch = candArtistClean == cleanArtist ||
                (primaryArtist.Length >= 3 && candPrimary == primaryArtist);
            if (!artistMatch) continue;

            Uri uri;
            if (Uri.TryCreate(artwork as string, UriKind.Absolute, out uri) && uri.Scheme == "https") return uri.AbsoluteUri;
        }
        return null;
    }

    internal static void ConfigureTls()
    {
        if (tlsConfigured) return;
        try { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288; }
        catch { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; }
        tlsConfigured = true;
    }

    static async Task<byte[]> ReadResponseBytesAsync(HttpWebRequest req)
    {
        using (var resp = await req.GetResponseAsync())
        {
            if (req.RequestUri != null &&
                string.Equals(req.RequestUri.Scheme, "https", StringComparison.OrdinalIgnoreCase) &&
                (resp.ResponseUri == null || !string.Equals(resp.ResponseUri.Scheme, "https", StringComparison.OrdinalIgnoreCase)))
                return null;
            if (resp.ContentLength > MaxHttpArtworkBytes) return null;
            int capacity = resp.ContentLength > 0 ? (int)resp.ContentLength : 0;
            using (var stream = resp.GetResponseStream())
            using (var ms = capacity > 0 ? new MemoryStream(capacity) : new MemoryStream())
            {
                if (stream == null) return new byte[0];
                byte[] buffer = new byte[8192];
                int read;
                while ((read = await stream.ReadAsync(buffer, 0, buffer.Length)) > 0)
                {
                    if (ms.Length + read > MaxHttpArtworkBytes) return null;
                    ms.Write(buffer, 0, read);
                }
                return ms.ToArray();
            }
        }
    }

    internal static Task<byte[]> FetchHttpBytesAsync(HttpWebRequest req, int timeoutMs = ArtworkHttpTimeoutMs,
        Func<HttpWebRequest, Task<byte[]>> transport = null, CancellationToken token = default(CancellationToken))
    {
        CancellationTokenRegistration reg = default(CancellationTokenRegistration);
        if (token.CanBeCanceled)
        {
            reg = token.Register(delegate { try { req.Abort(); } catch { } });
        }
        Task<byte[]> task = Bounded((transport ?? ReadResponseBytesAsync)(req), timeoutMs, () => req.Abort());
        if (!token.CanBeCanceled) return task;
        return DisposeRegistrationAfter(task, reg);
    }

    static async Task<byte[]> DisposeRegistrationAfter(Task<byte[]> task, CancellationTokenRegistration reg)
    {
        using (reg) return await task;
    }

    internal static void UpdateTrackIdentity(string trackKey, string title, string artist, string album)
    {
        lock (artworkLock)
        {
            if (trackKey == lastTrackKey) return;
            artworkGeneration++;
            if (title == "No Track Playing")
            {
                lastCoverHash = "";
                staleCoverHash = "";
                staleCoverSourceTrack = "";
                activeCoverPath = "";
                activeCoverAccent = "";
            }
            else
            {
                bool sameAlbum = !string.IsNullOrWhiteSpace(lastTrackAlbum) &&
                                 string.Equals(album, lastTrackAlbum, StringComparison.OrdinalIgnoreCase);
                if (string.Equals(trackKey, staleCoverSourceTrack, StringComparison.Ordinal))
                {
                    staleCoverHash = "";
                    staleCoverSourceTrack = "";
                }
                else if (!sameAlbum && !string.IsNullOrEmpty(lastCoverHash))
                {
                    // Track changed to a different album (or has no album, e.g. YouTube/single).
                    // Any thumbnail matching the previous track's cover hash is stale (lingering
                    // in Windows SMTC because Chromium never clears it).
                    staleCoverHash = lastCoverHash;
                    staleCoverSourceTrack = lastTrackKey;
                }
                activeCoverPath = "";
                activeCoverAccent = "";
                lastCoverHash = "";
            }
            lastTrackKey = trackKey;
            lastTrackAlbum = album;
            onlineArtworkTrack = "";
        }
    }

    internal static bool TryCommitOnlineArtwork(int requestGeneration, string trackKey, string path, string coverHash)
    {
        return TryCommitOnlineArtwork(requestGeneration, trackKey, path, coverHash, "");
    }

    internal static bool TryCommitOnlineArtwork(int requestGeneration, string trackKey, string path, string coverHash, string coverAccent)
    {
        if (string.IsNullOrEmpty(path)) return false;
        lock (artworkLock)
        {
            if (requestGeneration != artworkGeneration || !string.Equals(lastTrackKey, trackKey, StringComparison.Ordinal))
                return false;
            activeCoverPath = path;
            activeCoverAccent = coverAccent ?? "";
            onlineArtworkTrack = trackKey;
            lastCoverHash = coverHash ?? "";
            staleCoverHash = "";
            staleCoverSourceTrack = "";
            return true;
        }
    }

    static async Task<byte[]> FetchOnlineArtworkAsync(string title, string artist, CancellationToken token)
    {
        try
        {
            ConfigureTls();
            string cleanTitle = StripArtworkDecorations(title);

            string effectiveArtist = CleanArtistForArtwork(artist);
            string effectiveTitle = cleanTitle;
            int dashIdx = cleanTitle.IndexOf(" - ");
            if (dashIdx > 0)
            {
                string lead = cleanTitle.Substring(0, dashIdx).Trim();
                string trail = cleanTitle.Substring(dashIdx + 3).Trim();
                string aLow = (artist ?? "").ToLowerInvariant();
                if (aLow.Contains("rising") || aLow.Contains("records") || aLow.Contains("vevo") ||
                    aLow.Contains("topic") || aLow.Contains("youtube") || aLow.Contains("unknown") ||
                    aLow.Contains("music") || aLow.Contains("official") || string.IsNullOrWhiteSpace(artist))
                {
                    effectiveArtist = CleanArtistForArtwork(lead);
                    effectiveTitle = trail;
                }
            }

            var queries = new List<string>();
            if (!string.IsNullOrWhiteSpace(effectiveArtist) && !string.IsNullOrWhiteSpace(effectiveTitle))
                queries.Add(effectiveArtist + " " + effectiveTitle);
            if (!string.IsNullOrWhiteSpace(cleanTitle) && !queries.Contains(cleanTitle))
                queries.Add(cleanTitle);

            foreach (var q in queries)
            {
                if (token.IsCancellationRequested) return null;
                string query = q.Trim();
                if (string.IsNullOrEmpty(query)) continue;
                string url = "https://itunes.apple.com/search?term=" + Uri.EscapeDataString(query) + "&media=music&entity=song&limit=5";

                var req = (HttpWebRequest)WebRequest.Create(url);
                req.MaximumAutomaticRedirections = 3;
                req.UserAgent = "SlateHUD/2.5";

                byte[] jsonBytes = await FetchHttpBytesAsync(req, ArtworkHttpTimeoutMs, null, token);
                if (token.IsCancellationRequested || jsonBytes == null || jsonBytes.Length == 0) continue;
                string json = Encoding.UTF8.GetString(jsonBytes);

                string matchedUrl = MatchingArtwork(json, effectiveTitle, effectiveArtist);
                if (matchedUrl != null)
                {
                    string artUrl = ArtworkSizeRegex.Replace(matchedUrl, "512x512bb$1");

                    var imgReq = (HttpWebRequest)WebRequest.Create(artUrl);
                    imgReq.MaximumAutomaticRedirections = 3;
                    imgReq.UserAgent = "SlateHUD/2.5";
                    byte[] bytes = await FetchHttpBytesAsync(imgReq, ArtworkHttpTimeoutMs, null, token);
                    if (bytes != null && bytes.Length > 0) return bytes;
                }
            }
            return null;
        }
        catch { return null; }
    }

    static void TriggerOnlineArtworkLookup(string title, string artist, string trackKey)
    {
        int requestGeneration;
        CancellationTokenSource cts = new CancellationTokenSource();
        CancellationTokenSource previousCts = null;
        lock (artworkLock)
        {
            requestGeneration = artworkGeneration;
            previousCts = onlineArtworkCts;
            onlineArtworkCts = cts;
        }
        if (previousCts != null)
        {
            try { previousCts.Cancel(); } catch { }
            try { previousCts.Dispose(); } catch { }
        }
        CancellationToken token = cts.Token;
        Task.Run(async () =>
        {
            try
            {
                byte[] bytes = await FetchOnlineArtworkAsync(title, artist, token);
                if (token.IsCancellationRequested || bytes == null || bytes.Length == 0) return;
                lock (artworkLock)
                {
                    if (requestGeneration != artworkGeneration || !string.Equals(lastTrackKey, trackKey, StringComparison.Ordinal))
                        return;
                }
                string hash = HashBytes(bytes);
                string path = PublishCover(CoverCacheDir, bytes, hash);
                string accent = ExtractCoverAccent(bytes);
                if (TryCommitOnlineArtwork(requestGeneration, trackKey, path, hash, accent))
                {
                    SignalMediaWake(MediaWakeName);
                }
            }
            catch { }
        });
    }

    // Keep short retries after track/events for players that publish their old
    // picture first, then use a slow fallback for players that omit events.
    internal sealed class CoverSchedule
    {
        string identity;
        int version;
        DateTime retryUntil, nextRead;
        internal bool InRetryWindow(DateTime now)
        {
            return now < retryUntil;
        }
        internal bool Due(string key, int generation, DateTime now)
        {
            if (identity != key || version != generation)
            {
                identity = key;
                version = generation;
                retryUntil = now.AddSeconds(10);
                nextRead = DateTime.MinValue;
            }
            return now >= nextRead;
        }
        internal void Attempted(DateTime now)
        {
            nextRead = now.AddSeconds(now < retryUntil ? 2 : 30);
        }
    }

    internal static void InvalidateArtwork()
    {
        CancellationTokenSource previousCts = null;
        lock (artworkLock)
        {
            artworkGeneration++;
            previousCts = onlineArtworkCts;
            onlineArtworkCts = null;
            coverSchedule = new CoverSchedule();
            onlineLookupKey = "";
            onlineArtworkTrack = "";
            staleCoverHash = "";
            staleCoverSourceTrack = "";
            lastCoverHash = "";
            activeCoverPath = "";
            activeCoverAccent = "";
        }
        if (previousCts != null)
        {
            try { previousCts.Cancel(); } catch { }
            try { previousCts.Dispose(); } catch { }
        }
    }

    static void MediaPropertiesChanged(GlobalSystemMediaTransportControlsSession sender, MediaPropertiesChangedEventArgs args)
    {
        Interlocked.Increment(ref artworkVersion);
        SignalDaemonMediaWake(MediaWakeName, true);
    }

    static void PlaybackInfoChanged(GlobalSystemMediaTransportControlsSession sender, PlaybackInfoChangedEventArgs args)
    {
        SignalDaemonMediaWake(MediaWakeName, true);
    }

    static void TimelinePropertiesChanged(GlobalSystemMediaTransportControlsSession sender, TimelinePropertiesChangedEventArgs args)
    {
        SignalDaemonMediaWake(MediaWakeName, false);
    }

    static void TrackMediaSession(GlobalSystemMediaTransportControlsSession session)
    {
        if (object.Equals(coverSession, session)) return;
        if (coverSession != null && coverSubscribed)
        {
            try { coverSession.MediaPropertiesChanged -= MediaPropertiesChanged; } catch { }
            try { coverSession.PlaybackInfoChanged -= PlaybackInfoChanged; } catch { }
            try { coverSession.TimelinePropertiesChanged -= TimelinePropertiesChanged; } catch { }
        }
        coverSubscribed = false;
        coverSession = session;
        lock (artworkLock)
        {
            artworkGeneration++;
            coverSchedule = new CoverSchedule();
            activeCoverPath = "";
            activeCoverAccent = "";
            lastCoverHash = "";
            staleCoverHash = "";
            staleCoverSourceTrack = "";
            lastTrackKey = "";
            lastTrackAlbum = "";
            onlineLookupKey = "";
            onlineArtworkTrack = "";
        }
        if (session != null)
        {
            coverSubscribed = true;
            try { session.MediaPropertiesChanged += MediaPropertiesChanged; } catch { }
            try { session.PlaybackInfoChanged += PlaybackInfoChanged; } catch { }
            try { session.TimelinePropertiesChanged += TimelinePropertiesChanged; } catch { }
        }
    }
}
