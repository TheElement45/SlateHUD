using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.IO.Pipes;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

// Compiled alongside SlateHUDHelper.cs with /main:HelperRegression; never starts the daemon.
class HelperRegression
{
    static object Call(string name, params object[] args)
    {
        var methods = typeof(SlateHUDHelper).GetMethods(BindingFlags.NonPublic | BindingFlags.Static);
        for (int i = 0; i < methods.Length; i++)
            if (methods[i].Name == name && methods[i].GetParameters().Length == args.Length)
                return methods[i].Invoke(null, args);
        throw new MissingMethodException("SlateHUDHelper." + name);
    }

    static void Check(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }

    static int Main(string[] args)
    {
        try
        {
            bool cancelledMedia = false;
            var stalledMedia = new TaskCompletionSource<int>();
            var deadline = Stopwatch.StartNew();
            try
            {
                SlateHUDHelper.Bounded(stalledMedia.Task, 30, () => cancelledMedia = true).GetAwaiter().GetResult();
                throw new Exception("Stalled media operation completed without timing out");
            }
            catch (TimeoutException) { }
            Check(cancelledMedia && deadline.ElapsedMilliseconds < 2000, "Media timeout did not cancel promptly");
            stalledMedia.SetException(new IOException("Late media failure"));
            Check(SlateHUDHelper.Bounded(Task.FromResult(42), 1000, () => { throw new Exception("Unexpected cancellation"); })
                .GetAwaiter().GetResult() == 42, "Media loop could not recover after timeout");
            var failedMedia = new TaskCompletionSource<int>();
            failedMedia.SetException(new IOException("Player disconnected"));
            try
            {
                SlateHUDHelper.Bounded(failedMedia.Task, 1000, () => { }).GetAwaiter().GetResult();
                throw new Exception("Media failure was swallowed");
            }
            catch (IOException) { }
            Console.WriteLine("PASS: Bounded media calls, cancellation, failure propagation and recovery");

            string artworkJson = "{\"results\":[{\"trackName\":\"Wrong Song\",\"artistName\":\"Artist\",\"artworkUrl100\":\"https://example.com/wrong.png\"}," +
                "{\"trackName\":\"Song!\",\"artistName\":\"Artist\",\"artworkUrl100\":\"https://example.com/correct.png\"}]}";
            Check(SlateHUDHelper.MatchingArtwork(artworkJson, "song", "ARTIST") == "https://example.com/correct.png", "Validated artwork result was not selected");
            Check(SlateHUDHelper.MatchingArtwork(artworkJson, "Song", "Other Artist") == null, "Wrong artist replaced artwork");
            Check(SlateHUDHelper.MatchingArtwork(artworkJson, "Podcast episode", "Artist") == null, "Unrelated title replaced artwork");
            Check(SlateHUDHelper.MatchingArtwork(artworkJson, "Song", "Unknown Artist") == null, "Unknown artist accepted an unverified match");
            Check(SlateHUDHelper.MatchingArtwork("{\"results\":[]}", "Song", "Artist") == null, "Empty search returned artwork");
            string relaxedJson = "{\"results\":[{\"trackName\":\"Song\",\"artistName\":\"Artist\",\"artworkUrl100\":\"https://example.com/relaxed.png\"}]}";
            Check(SlateHUDHelper.MatchingArtwork(relaxedJson, "Song (Remastered 2011)", "Artist - Topic") == "https://example.com/relaxed.png",
                "Relaxed artwork match failed on - Topic artist and remaster suffix");
            Check(SlateHUDHelper.MatchingArtwork(relaxedJson, "Song (feat. Guest)", "Artist & Guest") == "https://example.com/relaxed.png",
                "Relaxed artwork match failed on feat/primary artist");
            Check(SlateHUDHelper.IsMusicApp("Spotify.exe") && SlateHUDHelper.IsMusicApp("AppleMusic.exe") &&
                SlateHUDHelper.IsMusicApp("vlc.exe") && SlateHUDHelper.IsMusicApp("com.github.th-ch.youtube-music") &&
                !SlateHUDHelper.IsMusicApp("msedge.exe") && !SlateHUDHelper.IsMusicApp("Discord.exe"),
                "IsMusicApp classification failed");
            Check(SlateHUDHelper.FriendlyPlayerName("com.github.th-ch.youtube-music") == "YouTube Music" &&
                SlateHUDHelper.FriendlyPlayerName("SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify") == "Spotify" &&
                SlateHUDHelper.FriendlyPlayerName("AppleInc.AppleMusicWin_nzyj5cx40ttqa!App") == "Apple Music" &&
                SlateHUDHelper.FriendlyPlayerName("msedge.exe") == "Edge" &&
                SlateHUDHelper.FriendlyPlayerName("Microsoft.WindowsSoundRecorder_8wekyb3d8bbwe!App") == "WindowsSoundRecorder",
                "FriendlyPlayerName mapping failed");
            byte[] vibrantPng;
            using (var bmp = new Bitmap(320, 320))
            using (var g = Graphics.FromImage(bmp))
            using (var ms = new MemoryStream())
            {
                g.Clear(Color.FromArgb(16, 40, 210));
                bmp.Save(ms, ImageFormat.Png);
                vibrantPng = ms.ToArray();
            }
            string vibrantRgb = SlateHUDHelper.ExtractCoverAccent(vibrantPng);
            Check(!string.IsNullOrEmpty(vibrantRgb), "ExtractCoverAccent failed on vibrant cover");
            string[] rgbParts = vibrantRgb.Split(',');
            double vibrantLum = SlateHUDHelper.RelativeLuminance(
                byte.Parse(rgbParts[0], CultureInfo.InvariantCulture),
                byte.Parse(rgbParts[1], CultureInfo.InvariantCulture),
                byte.Parse(rgbParts[2], CultureInfo.InvariantCulture));
            Check(vibrantLum >= 0.238 && vibrantLum <= 0.685, "ExtractCoverAccent luminance outside safe range: " + vibrantLum);
            Check(SlateHUDHelper.IsHighResSquareImage(vibrantPng), "IsHighResSquareImage rejected 320x320 PNG");
            byte[] monoPng;
            using (var bmp = new Bitmap(128, 128))
            using (var g = Graphics.FromImage(bmp))
            using (var ms = new MemoryStream())
            {
                g.Clear(Color.FromArgb(90, 90, 90));
                bmp.Save(ms, ImageFormat.Png);
                monoPng = ms.ToArray();
            }
            Check(SlateHUDHelper.ExtractCoverAccent(monoPng) == "", "ExtractCoverAccent returned accent for monochrome cover");
            Check(!SlateHUDHelper.IsHighResSquareImage(monoPng), "IsHighResSquareImage accepted 128x128 PNG");
            Check(SlateHUDHelper.ExtractCoverAccent(new byte[] { 1, 2, 3 }) == "", "ExtractCoverAccent failed on invalid bytes");
            foreach (string allowed in new[] { "playpause", "next", "prev", "seek", "shuffle", "repeat", "nextplayer", "lockplayer", "resetplayer", "refetchcover", "selectplayer", "focusplayer", "powermode", "setdns", "usageflush", "usagereset", "usageopen" })
                Check(SlateHUDHelper.IsAllowedPipeCommand(allowed), "Allowed pipe command rejected: " + allowed);
            Check(!SlateHUDHelper.IsAllowedPipeCommand("unknowncmd") && !SlateHUDHelper.IsAllowedPipeCommand("ping") && !SlateHUDHelper.IsAllowedPipeCommand(""),
                "Invalid command accepted by pipe allowlist");
            var helperFlags = BindingFlags.Static | BindingFlags.NonPublic;
            foreach (string field in new[] { "onlineLookupKey", "onlineArtworkTrack", "activeCoverPath", "staleCoverHash" })
                typeof(SlateHUDHelper).GetField(field, helperFlags).SetValue(null, "old");
            SlateHUDHelper.InvalidateArtwork();
            foreach (string field in new[] { "onlineLookupKey", "onlineArtworkTrack", "activeCoverPath", "staleCoverHash" })
                Check((string)typeof(SlateHUDHelper).GetField(field, helperFlags).GetValue(null) == "", "Refresh retained " + field);
            var refreshedSchedule = (SlateHUDHelper.CoverSchedule)typeof(SlateHUDHelper).GetField("coverSchedule", helperFlags).GetValue(null);
            Check(refreshedSchedule.Due("same track", 0, DateTime.UtcNow), "Manual refresh did not force an artwork read");

            SlateHUDHelper.ConfigureTls();
            Check((ServicePointManager.SecurityProtocol & (SecurityProtocolType.Tls | SecurityProtocolType.Tls11)) == 0,
                "Legacy TLS 1.0/1.1 protocols remained enabled");
            Check((ServicePointManager.SecurityProtocol & SecurityProtocolType.Tls12) == SecurityProtocolType.Tls12,
                "TLS 1.2 was not enabled");

            var stalledReq = (HttpWebRequest)WebRequest.Create("https://itunes.apple.com/search?term=test");
            var httpDeadline = Stopwatch.StartNew();
            try
            {
                SlateHUDHelper.FetchHttpBytesAsync(stalledReq, 30, r => new TaskCompletionSource<byte[]>().Task).GetAwaiter().GetResult();
                throw new Exception("Stalled HTTP artwork request completed without timing out");
            }
            catch (TimeoutException) { }
            Check(httpDeadline.ElapsedMilliseconds < 2000, "HTTP artwork timeout did not fire promptly");
            bool reqAborted = false;
            try
            {
                stalledReq.GetResponseAsync().GetAwaiter().GetResult();
            }
            catch (WebException wex)
            {
                reqAborted = wex.Status == WebExceptionStatus.RequestCanceled;
            }
            Check(reqAborted, "Timed-out HTTP artwork request was not aborted");

            SlateHUDHelper.UpdateTrackIdentity("player\tSong A\tArtist\tAlbum", "Song A", "Artist", "Album");
            int genA = (int)typeof(SlateHUDHelper).GetField("artworkGeneration", helperFlags).GetValue(null);
            SlateHUDHelper.UpdateTrackIdentity("player\tSong B\tOther\tAlbum2", "Song B", "Other", "Album2");
            int genB = (int)typeof(SlateHUDHelper).GetField("artworkGeneration", helperFlags).GetValue(null);
            Check(!SlateHUDHelper.TryCommitOnlineArtwork(genA, "player\tSong A\tArtist\tAlbum", "cover_a.png", "hashA"),
                "Stale online artwork commit succeeded after track change");
            Check((string)typeof(SlateHUDHelper).GetField("activeCoverPath", helperFlags).GetValue(null) == "",
                "Stale online artwork overwrote activeCoverPath");
            Check(SlateHUDHelper.TryCommitOnlineArtwork(genB, "player\tSong B\tOther\tAlbum2", "cover_b.png", "hashB"),
                "Current online artwork commit failed");
            Check((string)typeof(SlateHUDHelper).GetField("activeCoverPath", helperFlags).GetValue(null) == "cover_b.png",
                "Current online artwork did not update activeCoverPath");
            SlateHUDHelper.InvalidateArtwork();
            Check(!SlateHUDHelper.TryCommitOnlineArtwork(genB, "player\tSong B\tOther\tAlbum2", "cover_late.png", "hashLate"),
                "Late online artwork commit succeeded after InvalidateArtwork");

            // Stale-cover detection: same artist with empty album (e.g. YouTube channel) or different album
            // must mark the previous track's cover hash as stale, while same non-empty album keeps it.
            var staleHashField = typeof(SlateHUDHelper).GetField("staleCoverHash", helperFlags);
            var staleSourceField = typeof(SlateHUDHelper).GetField("staleCoverSourceTrack", helperFlags);
            var lastHashField = typeof(SlateHUDHelper).GetField("lastCoverHash", helperFlags);
            SlateHUDHelper.UpdateTrackIdentity("brave.exe\tVideo A\tHoYoFair\t", "Video A", "HoYoFair", "");
            lastHashField.SetValue(null, "hashVidA");
            SlateHUDHelper.UpdateTrackIdentity("brave.exe\tVideo B\tHoYoFair\t", "Video B", "HoYoFair", "");
            Check((string)staleHashField.GetValue(null) == "hashVidA",
                "Same artist with empty album did not mark previous cover as stale");
            Check((string)staleSourceField.GetValue(null) == "brave.exe\tVideo A\tHoYoFair\t",
                "staleCoverSourceTrack did not record previous track");
            SlateHUDHelper.UpdateTrackIdentity("brave.exe\tVideo A\tHoYoFair\t", "Video A", "HoYoFair", "");
            Check((string)staleHashField.GetValue(null) == "" && (string)staleSourceField.GetValue(null) == "",
                "Returning to source track did not clear staleCoverHash");

            SlateHUDHelper.UpdateTrackIdentity("player\tSong 1\tArtist\tAlbum 1", "Song 1", "Artist", "Album 1");
            lastHashField.SetValue(null, "hashAlb1");
            SlateHUDHelper.UpdateTrackIdentity("player\tSong 2\tArtist\tAlbum 2", "Song 2", "Artist", "Album 2");
            Check((string)staleHashField.GetValue(null) == "hashAlb1",
                "Same artist with different album did not mark previous cover as stale");

            SlateHUDHelper.InvalidateArtwork();
            SlateHUDHelper.UpdateTrackIdentity("player\tTrack 1\tArtist\tAlbum 1", "Track 1", "Artist", "Album 1");
            lastHashField.SetValue(null, "hashShared");
            SlateHUDHelper.UpdateTrackIdentity("player\tTrack 2\tArtist\tAlbum 1", "Track 2", "Artist", "Album 1");
            Check((string)staleHashField.GetValue(null) == "",
                "Same non-empty album unexpectedly marked shared cover as stale");

            SlateHUDHelper.UpdateTrackIdentity("brave.exe\tVideo X\tArtist\t", "Video X", "Artist", "");
            lastHashField.SetValue(null, "hashX");
            SlateHUDHelper.UpdateTrackIdentity("brave.exe\tVideo Y\tArtist\t", "Video Y", "Artist", "");
            Check((string)staleSourceField.GetValue(null) == "brave.exe\tVideo X\tArtist\t",
                "staleCoverSourceTrack was not set before InvalidateArtwork");
            SlateHUDHelper.InvalidateArtwork();
            Check((string)staleHashField.GetValue(null) == "" && (string)staleSourceField.GetValue(null) == "",
                "InvalidateArtwork did not clear staleCoverHash and staleCoverSourceTrack");

            var procField = typeof(SlateHUDHelper).GetField("rainmeterProc", helperFlags);
            var originalProc = (Process)procField.GetValue(null);
            var exited = Process.Start(new ProcessStartInfo("cmd.exe", "/c exit 0") { CreateNoWindow = true, UseShellExecute = false });
            int exitedId = exited.Id;
            exited.WaitForExit();
            try
            {
                procField.SetValue(null, exited);
                uint refreshedPid = SlateHUDHelper.GetActiveRainmeterPid();
                Check(refreshedPid != (uint)exitedId, "GetActiveRainmeterPid returned exited process ID");
            }
            finally
            {
                var currentProc = (Process)procField.GetValue(null);
                if (currentProc != null && !object.ReferenceEquals(currentProc, originalProc))
                    try { currentProc.Dispose(); } catch { }
                procField.SetValue(null, originalProc);
                try { exited.Dispose(); } catch { }
            }
            Console.WriteLine("PASS: Conservative artwork matching, thread-safe generation guard, TLS/timeout enforcement, and stale PID refresh");
            string root = args[0];
            var publisher = new SlateHUDHelper.SnapshotPublisher();
            string snapshotPath = Path.Combine(root, "publisher.txt");
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 100, 2), "Initial snapshot failed");
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 101, 2) &&
                File.ReadAllText(snapshotPath).StartsWith("UPDATED=100\n"), "Unchanged snapshot rewritten early");
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 102, 2) &&
                File.ReadAllText(snapshotPath).StartsWith("UPDATED=102\n"), "Heartbeat not renewed");
            Check(publisher.Publish(snapshotPath, "CONNECTED=0", 102, 2) &&
                File.ReadAllText(snapshotPath).EndsWith("CONNECTED=0"), "State change was delayed");
            using (var locked = new FileStream(snapshotPath, FileMode.Open, FileAccess.Read, FileShare.None))
                Check(!publisher.Publish(snapshotPath, "CONNECTED=1", 103, 2), "Locked write unexpectedly succeeded");
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 103, 2) &&
                File.ReadAllText(snapshotPath).EndsWith("CONNECTED=1"), "Failed write was not retried");
            File.Delete(snapshotPath);
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 103, 2) && File.Exists(snapshotPath), "Deleted snapshot not restored");
            Check(publisher.Publish(snapshotPath, "CONNECTED=1", 90, 2) &&
                File.ReadAllText(snapshotPath).StartsWith("UPDATED=90\n"), "Clock rollback suppressed heartbeat");
            Console.WriteLine("PASS: Snapshot throttling, immediate changes, failed-write retry, deletion and clock rollback");
            string notes = Path.Combine(root, "Notes");
            Call("InitializeNotes", notes);
            Check(File.ReadAllText(Path.Combine(notes, "Settings.inc")).Contains("CurrentPage=1"), "Missing initial tab");
            for (int page = 1; page <= 3; page++)
            {
                string text = File.ReadAllText(Path.Combine(notes, "Data", "Page" + page + ".inc"));
                Check(text.Contains("PageTitle=Page " + page) && text.Contains("Note5=\r\nStatus5=0"), "Incomplete page");
            }
            string personal = Path.Combine(notes, "Data", "Page1.inc");
            string settings = Path.Combine(notes, "Settings.inc");
            byte[] original = new UTF8Encoding(true).GetBytes("[Variables]\r\nNote1=Personal note: \u96e8\r\nStatus1=1\r\n");
            File.WriteAllBytes(personal, original);
            File.WriteAllText(settings, "[Variables]\r\nCurrentPage=3\r\n");
            File.Delete(Path.Combine(notes, "Data", "Page2.inc"));
            Call("InitializeNotes", notes);
            Check(Convert.ToBase64String(File.ReadAllBytes(personal)) == Convert.ToBase64String(original), "Personal data changed");
            Check(File.ReadAllText(settings).Contains("CurrentPage=3"), "Active tab changed");
            Check(File.Exists(Path.Combine(notes, "Data", "Page2.inc")), "Missing page not repaired");
            string resDir = Path.Combine(root, "Resources");
            string userSettingsPath = Path.Combine(resDir, "UserSettings.inc");
            SlateHUDHelper.EnsureUserSettings(resDir);
            Check(File.Exists(userSettingsPath) && File.ReadAllText(userSettingsPath).Contains("[Variables]"),
                "UserSettings.inc was not initialized with [Variables]");
            File.WriteAllText(userSettingsPath, "[Variables]\r\nCurrentTheme=TokyoNight\r\n");
            SlateHUDHelper.EnsureUserSettings(resDir);
            Check(File.ReadAllText(userSettingsPath).Contains("CurrentTheme=TokyoNight"),
                "EnsureUserSettings overwrote existing UserSettings.inc");
            Console.WriteLine("PASS: Notes and UserSettings creation and preservation");

            byte rOut, gOut, bOut;
            foreach (byte[] darkSample in new[] { new byte[] { 16, 38, 76 }, new byte[] { 76, 74, 72 }, new byte[] { 0, 0, 0 }, new byte[] { 108, 111, 157 } })
            {
                SlateHUDHelper.ClampAccentLuminance(darkSample[0], darkSample[1], darkSample[2], out rOut, out gOut, out bOut);
                double lumDark = SlateHUDHelper.RelativeLuminance(rOut, gOut, bOut);
                Check(lumDark >= 0.238 && lumDark <= 0.685,
                    "Dark Windows accent luminance out of safe range: " + lumDark);
            }
            SlateHUDHelper.ClampAccentLuminance(245, 245, 245, out rOut, out gOut, out bOut);
            double lumBright = SlateHUDHelper.RelativeLuminance(rOut, gOut, bOut);
            Check(lumBright >= 0.238 && lumBright <= 0.685,
                "Bright Windows accent luminance was not capped below white: " + lumBright);
            string winInc = SlateHUDHelper.BuildWindowsAccentInclude(0, 120, 215);
            Check(winInc.Contains("WindowsAccentColor=") && winInc.Contains("WindowsAccentGradient=270 |") &&
                winInc.Contains("WindowsAccentWarn=") && winInc.Contains("WindowsAccentCrit=") &&
                winInc.Contains("WindowsAccentCardFill=") && winInc.Contains("WindowsAccentHistory2="),
                "BuildWindowsAccentInclude missing derived palette keys");
            Check(winInc.Contains(",48\r\n") && winInc.Contains("WindowsAccentBarBack=") &&
                System.Text.RegularExpressions.Regex.IsMatch(winInc, @"(?m)^WindowsAccentBarBack=\d+,\d+,\d+,48\r?$"),
                "BuildWindowsAccentInclude BarBack alpha must be 48");
            Check(winInc.Contains("WindowsAccentGradient=270 |") && winInc.Contains(",230 ; 1.0"),
                "BuildWindowsAccentInclude gradient tip alpha must be 230");
            string grayInc = SlateHUDHelper.BuildWindowsAccentInclude(114, 114, 114);
            var grayMatch = System.Text.RegularExpressions.Regex.Match(grayInc, @"(?m)^WindowsAccentColor=(\d+),(\d+),(\d+),255\r?$");
            Check(grayMatch.Success && SlateHUDHelper.RelativeLuminance(
                byte.Parse(grayMatch.Groups[1].Value),
                byte.Parse(grayMatch.Groups[2].Value),
                byte.Parse(grayMatch.Groups[3].Value)) >= 0.43,
                "Neutral gray Windows accent must lift above ColorMuted luminance: " + grayMatch.Value);
            string redInc = SlateHUDHelper.BuildWindowsAccentInclude(232, 17, 35);
            string amberInc = SlateHUDHelper.BuildWindowsAccentInclude(255, 185, 0);
            Check(!redInc.Contains("WindowsAccentCrit=255,95,105,255"),
                "Red Windows accent did not shift WindowsAccentCrit away from default red");
            Check(!amberInc.Contains("WindowsAccentWarn=255,190,40,255"),
                "Amber Windows accent did not shift WindowsAccentWarn away from default amber");
            string orangeInc = SlateHUDHelper.BuildWindowsAccentInclude(247, 99, 12);
            var oWarn = System.Text.RegularExpressions.Regex.Match(orangeInc, @"(?m)^WindowsAccentWarn=(\d+),(\d+),(\d+),255\r?$");
            var oH2 = System.Text.RegularExpressions.Regex.Match(orangeInc, @"(?m)^WindowsAccentHistory2=(\d+),(\d+),(\d+),235\r?$");
            Check(oWarn.Success && oH2.Success, "Orange Windows accent missing Warn or History2");
            double owH, owS, owL, ohH, ohS, ohL;
            SlateHUDHelper.RgbToHsl(byte.Parse(oWarn.Groups[1].Value), byte.Parse(oWarn.Groups[2].Value), byte.Parse(oWarn.Groups[3].Value), out owH, out owS, out owL);
            SlateHUDHelper.RgbToHsl(byte.Parse(oH2.Groups[1].Value), byte.Parse(oH2.Groups[2].Value), byte.Parse(oH2.Groups[3].Value), out ohH, out ohS, out ohL);
            double owGap = Math.Abs(owH - ohH) * 360.0;
            if (owGap > 180.0) owGap = 360.0 - owGap;
            Check(owGap >= 35.0, "Orange Windows accent History2 too close to shifted Warn: " + owGap);
            Console.WriteLine("PASS: Windows accent luminance clamping and palette derivation");

            string gpu = (string)Call("GpuSnapshot", "0, 0, 8192, -1, -1, -1", new DateTimeOffset(1970, 1, 1, 0, 1, 40, TimeSpan.Zero));
            Check(gpu == "0, 0, 8192, -1, -1, -1\nUPDATED=100", "GPU heartbeat format or epoch incorrect");
            string gpuWithPage = (string)Call("GpuSnapshot", "0, 0, 8192, -1, -1, -1", new DateTimeOffset(1970, 1, 1, 0, 1, 40, TimeSpan.Zero), "1024,2048");
            Check(gpuWithPage == "0, 0, 8192, -1, -1, -1\nUPDATED=100\nPAGEFILE=1024,2048", "Pagefile snapshot format incorrect");
            Check((string)typeof(SlateHUDHelper).GetField("UnavailableGpu", BindingFlags.NonPublic | BindingFlags.Static).GetRawConstantValue() == "-1, -1, -1, -1, -1, -1", "Unavailable GPU was replaced with a plausible reading");
            Check(SlateHUDHelper.IsLoopbackEndpoint("http://127.0.0.1:8085/data.json") &&
                SlateHUDHelper.IsLoopbackEndpoint("http://localhost:8085/data.json") &&
                SlateHUDHelper.IsLoopbackEndpoint("http://localhost/data.json"),
                "Valid LHM loopback endpoint was rejected");
            Check(!SlateHUDHelper.IsLoopbackEndpoint("https://example.com/data.json") &&
                !SlateHUDHelper.IsLoopbackEndpoint("http://192.168.1.10:8085/data.json") &&
                !SlateHUDHelper.IsLoopbackEndpoint("file:///C:/test.json") &&
                !SlateHUDHelper.IsLoopbackEndpoint("http://user:pass@127.0.0.1:8085/data.json") &&
                !SlateHUDHelper.IsLoopbackEndpoint(""),
                "Non-loopback or unsafe LHM endpoint was accepted");

            var hwCfg = SlateHUDHelper.ParseTelemetryConfig("", "SysSensorProvider=hwinfo\n");
            Check(hwCfg.Provider == "hwinfo" && hwCfg.ExternalEnabled && hwCfg.LhmEnabled,
                "hwinfo provider config failed");
            var abCfg = SlateHUDHelper.ParseTelemetryConfig("", "SysSensorProvider=ab\n");
            Check(abCfg.Provider == "afterburner" && abCfg.ExternalEnabled && abCfg.LhmEnabled,
                "afterburner alias config failed");
            var mahmCfg = SlateHUDHelper.ParseTelemetryConfig("", "SysSensorProvider=mahm\n");
            Check(mahmCfg.Provider == "afterburner" && mahmCfg.ExternalEnabled,
                "mahm alias config failed");

            var lhmCfg = SlateHUDHelper.ParseTelemetryConfig(
                "[Variables]\r\nSysSensorProvider=auto\r\nSysLhmEnabled=0\r\nLhmSource=auto\r\nLhmEndpoint=http://127.0.0.1:8085/data.json\r\n",
                "[Variables]\r\nSysSensorProvider=lhm\r\nLhmSource=http\r\nLhmEndpoint=http://localhost:9090/data.json\r\n");
            Check(lhmCfg.Provider == "lhm" && lhmCfg.LhmEnabled && lhmCfg.LhmSource == "http" &&
                lhmCfg.LhmEndpoint == "http://localhost:9090/data.json",
                "TelemetryConfig override parsing failed");
            var unsafeCfg = SlateHUDHelper.ParseTelemetryConfig(
                "SysSensorProvider=bogus\nSysLhmEnabled=1\n",
                "LhmEndpoint=http://10.0.0.5:8085/data.json\n");
            Check(unsafeCfg.Provider == "auto" && unsafeCfg.LhmEnabled && unsafeCfg.GpuBatterySaver &&
                unsafeCfg.LhmEndpoint == "http://127.0.0.1:8085/data.json",
                "Invalid telemetry config did not fall back safely");
            var noBattSaverCfg = SlateHUDHelper.ParseTelemetryConfig("SysGpuBatterySaver=1\n", "SysGpuBatterySaver=0\n");
            Check(!noBattSaverCfg.GpuBatterySaver &&
                SlateHUDHelper.ShouldPauseNvmlForBattery(unsafeCfg, true) &&
                !SlateHUDHelper.ShouldPauseNvmlForBattery(unsafeCfg, false) &&
                !SlateHUDHelper.ShouldPauseNvmlForBattery(noBattSaverCfg, true),
                "SysGpuBatterySaver config or battery-pause gating failed");

            string intelAmdJson = "{\"Text\":\"Sensor\",\"Children\":[{\"Text\":\"PC\",\"Children\":[" +
                "{\"Text\":\"Intel Core i7\",\"HardwareId\":\"/intelcpu/0\",\"ImageURL\":\"images_icon/cpu.png\",\"Children\":[" +
                "{\"Text\":\"Temperatures\",\"Children\":[" +
                "{\"Text\":\"Distance to TjMax\",\"Value\":\"20.0 °C\"}," +
                "{\"Text\":\"Core Average\",\"Value\":\"58.0 °C\"}," +
                "{\"Text\":\"CPU Package\",\"Value\":\"64.5 °C\"}]}," +
                "{\"Text\":\"Powers\",\"Children\":[" +
                "{\"Text\":\"CPU Cores\",\"Value\":\"22.0 W\"}," +
                "{\"Text\":\"CPU Package\",\"Value\":\"35.4 W\"}," +
                "{\"Text\":\"CPU DRAM\",\"Value\":\"4.2 W\"}]}]}," +
                "{\"Text\":\"AMD Radeon RX 7800 XT\",\"HardwareId\":\"/gpu-amd/0\",\"ImageURL\":\"images_icon/ati.png\",\"Children\":[" +
                "{\"Text\":\"Loads\",\"Children\":[{\"Text\":\"GPU Core\",\"Value\":\"42.0 %\"}]}," +
                "{\"Text\":\"Temperatures\",\"Children\":[{\"Text\":\"GPU Hot Spot\",\"Value\":\"72.0 °C\"},{\"Text\":\"GPU Core\",\"Value\":\"61.0 °C\"}]}," +
                "{\"Text\":\"Data\",\"Children\":[{\"Text\":\"GPU Memory Used\",\"Value\":\"2.0 GB\"}]}," +
                "{\"Text\":\"SmallData\",\"Children\":[{\"Text\":\"GPU Memory Total\",\"Value\":\"8192.0 MB\"}]}," +
                "{\"Text\":\"Powers\",\"Children\":[{\"Text\":\"GPU Package\",\"Value\":\"145.0 W\"}]}," +
                "{\"Text\":\"Controls\",\"Children\":[{\"Text\":\"GPU Fan\",\"Value\":\"55.0 %\"}]}," +
                "{\"Text\":\"Fans\",\"Children\":[{\"Text\":\"GPU Fan\",\"Value\":\"1450 RPM\"}]}]}]}]}";
            var intelAmdSamples = SlateHUDHelper.ParseLhmJson(intelAmdJson);
            var intelAmdRes = SlateHUDHelper.SelectLhmTelemetry(intelAmdSamples);
            Check(intelAmdRes.Reachable && intelAmdRes.HasCpuTemp && Math.Abs(intelAmdRes.CpuTempC - 64.5) < 0.01 &&
                intelAmdRes.CpuTempName == "CPU Package", "Intel CPU Package selection failed");
            Check(intelAmdRes.HasCpuPower && Math.Abs(intelAmdRes.CpuPowerW - 35.4) < 0.01 &&
                intelAmdRes.CpuPowerName == "CPU Package" && intelAmdRes.CpuPowerSource == "LHM",
                "Intel CPU Package power selection failed");
            Check(intelAmdRes.HasGpu && intelAmdRes.GpuUsage == 42 && intelAmdRes.GpuVramUsedMiB == 2048 &&
                intelAmdRes.GpuVramTotalMiB == 8192 && intelAmdRes.GpuTempC == 61 &&
                intelAmdRes.GpuPowerW == 145 && intelAmdRes.GpuFan == 55 && intelAmdRes.GpuFanUnit == "%",
                "AMD GPU JSON parsing or selection failed");
            string fullGpuSnap = SlateHUDHelper.GpuSnapshot("-1, -1, -1, -1, -1, -1",
                new DateTimeOffset(1970, 1, 1, 0, 1, 40, TimeSpan.Zero), "1024,2048",
                SlateHUDHelper.CpuTempLine(intelAmdRes), SlateHUDHelper.LhmGpuLine(intelAmdRes),
                SlateHUDHelper.CpuPowerLine(intelAmdRes));
            Check(fullGpuSnap.Contains("\nPAGEFILE=1024,2048") &&
                fullGpuSnap.Contains("\nCPUTEMP=64.5|CPU Package|LHM") &&
                fullGpuSnap.Contains("\nEXTGPU=42, 2048, 8192, 61, 145, 55, %, LHM") &&
                fullGpuSnap.Contains("\nCPUPOWER=35.4|CPU Package|LHM"),
                "Extended LHM GpuSnapshot format incorrect: " + fullGpuSnap);

            string amdIntelJson = "{\"Text\":\"Sensor\",\"Children\":[{\"Text\":\"PC\",\"Children\":[" +
                "{\"Text\":\"AMD Ryzen 7\",\"HardwareId\":\"/amdcpu/0\",\"Children\":[" +
                "{\"Text\":\"Temperatures\",\"Children\":[" +
                "{\"Text\":\"Core Average\",\"Value\":\"52.0 °C\"}," +
                "{\"Text\":\"Core (Tctl/Tdie)\",\"Value\":\"140.0 °F\"}]}]}," +
                "{\"Text\":\"Intel Arc\",\"HardwareId\":\"/gpu-intel/0\",\"Children\":[" +
                "{\"Text\":\"Loads\",\"Children\":[{\"Text\":\"D3D 3D\",\"Value\":\"35.0 %\"}]}," +
                "{\"Text\":\"Temperatures\",\"Children\":[{\"Text\":\"GPU Core\",\"Value\":\"55.0 °C\"}]}," +
                "{\"Text\":\"Fans\",\"Children\":[{\"Text\":\"GPU Fan\",\"Value\":\"1450 RPM\"}]}]}]}]}";
            var amdIntelRes = SlateHUDHelper.SelectLhmTelemetry(SlateHUDHelper.ParseLhmJson(amdIntelJson));
            Check(amdIntelRes.HasCpuTemp && Math.Abs(amdIntelRes.CpuTempC - 60.0) < 0.01 &&
                amdIntelRes.CpuTempName == "Core (Tctl/Tdie)", "AMD Tctl/Tdie Fahrenheit conversion failed");
            Check(amdIntelRes.HasGpu && amdIntelRes.GpuUsage == 35 && amdIntelRes.GpuTempC == 55 &&
                amdIntelRes.GpuVramTotalMiB == -1 && amdIntelRes.GpuFan == 1450 && amdIntelRes.GpuFanUnit == "RPM",
                "Intel GPU RPM/partial VRAM parsing failed");
            Console.WriteLine("PASS: GPU heartbeat, unavailable sentinel, and LibreHardwareMonitor config/JSON telemetry");

            TestHWiNFOTelemetry();
            TestAfterburnerTelemetry();
            TestAutoExternalPriority();
            TestNetworkAndBatteryHelpers(args[0]);
            Console.WriteLine("PASS: HWiNFO, MSI Afterburner, and auto-priority external telemetry");

            var monitor = new DisplayProbe.Rect { Left = -1920, Top = 0, Right = 0, Bottom = 1080 };
            var work = new DisplayProbe.Rect { Left = -1920, Top = 0, Right = 0, Bottom = 1040 };
            Check(DisplayProbe.IsCaptureOverlay("Microsoft-Windows-SnipperCaptureForm", "") &&
                DisplayProbe.IsCaptureOverlay("Windows.UI.Core.CoreWindow", "ScreenClippingHost") &&
                DisplayProbe.IsCaptureOverlay("WinUIDesktopWin32WindowClass", "SnippingTool") &&
                !DisplayProbe.IsCaptureOverlay("Chrome_WidgetWin_1", "game"), "Capture overlay identification failed");
            Check(DisplayProbe.CaptureCoversMonitor(new DisplayProbe.Rect { Left=-1920, Top=0, Right=1920, Bottom=1080 }, monitor) &&
                !DisplayProbe.CaptureCoversMonitor(work, monitor), "Spanning capture overlay or editor geometry failed");
            Check(DisplayProbe.CoversMonitor(monitor, monitor) && !DisplayProbe.CoversMonitor(work, monitor),
                "Fullscreen geometry confused monitor bounds with work-area bounds");
            Check(DisplayProbe.IsClickThroughOverlay(0x00080020u) &&
                !DisplayProbe.IsClickThroughOverlay(0x00080000u) &&
                !DisplayProbe.IsClickThroughOverlay(0x00000020u) &&
                !DisplayProbe.IsClickThroughOverlay(0u),
                "Click-through overlay extended-style check failed");
            Check(DisplayProbe.WorkEqualsBounds(monitor, monitor) && !DisplayProbe.WorkEqualsBounds(work, monitor),
                "WorkEqualsBounds failed to distinguish auto-hide vs visible taskbar");
            Check(DisplayProbe.ClassifyFullscreenOccupancy(true, 0x17CF0000u, false, true, false) == 1 &&
                DisplayProbe.ClassifyFullscreenOccupancy(true, 0x17CF0000u, true, true, false) == 0 &&
                DisplayProbe.ClassifyFullscreenOccupancy(true, 0x17CF0000u, true, true, true) == 2 &&
                DisplayProbe.ClassifyFullscreenOccupancy(false, 0x17CF0000u, true, true, false) == 1 &&
                DisplayProbe.ClassifyFullscreenOccupancy(true, 0x17000000u, true, true, false) == 1 &&
                DisplayProbe.ClassifyFullscreenOccupancy(true, 0x17CF0000u, true, false, true) == 0,
                "ClassifyFullscreenOccupancy misclassified fullscreen or maximized window");
            string monitors = DisplayProbe.Snapshot(100, (uint)Process.GetCurrentProcess().Id, @"C:\Suite\");
            Check(monitors == null || (monitors.StartsWith("UPDATED=100\n") && monitors.Contains("\t") && monitors.Contains("\nSKINS=1\n")),
                "Malformed native display snapshot or missing skin inventory header");
            int pidLookups = 0, titleLookups = 0;
            var testSkins = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
            Func<IntPtr, uint> fakePid = delegate(IntPtr w) { pidLookups++; return w == new IntPtr(30) ? 9999u : 4242u; };
            Func<IntPtr, string> fakeTitle = delegate(IntPtr w)
            {
                titleLookups++;
                if (w == new IntPtr(10)) return @"C:\Suite\Apps\Apps.ini";
                if (w == new IntPtr(20)) return @"C:\Suite\System\System.ini";
                if (w == new IntPtr(25)) return @"C:\Suite\NowPlaying.ini";
                return @"C:\Other\Widget.ini";
            };
            Check(DisplayProbe.InspectWindow(new IntPtr(1), new IntPtr(99), true, "Chrome_WidgetWin_1", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "Visible non-Rainmeter window was skipped before fullscreen check");
            Check(!DisplayProbe.InspectWindow(new IntPtr(2), new IntPtr(99), false, "Chrome_WidgetWin_1", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "Hidden non-Rainmeter window was treated as fullscreen candidate");
            Check(pidLookups == 0, "Owner PID was queried for non-Rainmeter windows");
            Check(!DisplayProbe.InspectWindow(new IntPtr(10), new IntPtr(99), false, "RainmeterMeterWindow", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "RainmeterMeterWindow was treated as fullscreen candidate");
            Check(!DisplayProbe.InspectWindow(new IntPtr(20), new IntPtr(99), true, "RainmeterMeterWindow", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "Visible RainmeterMeterWindow was treated as fullscreen candidate");
            Check(!DisplayProbe.InspectWindow(new IntPtr(25), new IntPtr(99), false, "RainmeterMeterWindow", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "Root RainmeterMeterWindow was treated as fullscreen candidate");
            Check(!DisplayProbe.InspectWindow(new IntPtr(30), new IntPtr(99), true, "RainmeterMeterWindow", 4242u, @"C:\Suite\", fakePid, fakeTitle, testSkins),
                "Foreign RainmeterMeterWindow was treated as fullscreen candidate");
            Check(pidLookups == 4 && titleLookups == 3, "RainmeterMeterWindow owner/title filtering was not applied");
            Check(testSkins.ContainsKey("Apps") && !testSkins["Apps"], "Hidden loaded Rainmeter skin was omitted from inventory");
            Check(testSkins.ContainsKey("System") && testSkins["System"], "Visible loaded Rainmeter skin was omitted from inventory");
            Check(testSkins.ContainsKey("Root") && !testSkins["Root"], "Hidden root Rainmeter skin was omitted from inventory");
            Console.WriteLine(monitors == null ? "PASS: Fullscreen geometry (native desktop unavailable)" :
                "PASS: Fullscreen geometry and native display snapshot");

            string snapshot = Path.Combine(root, "media.txt");
            Check((bool)Call("WriteFast", snapshot, "previous"), "Initial snapshot failed");
            Check(File.ReadAllText(snapshot) == "previous", "Initial snapshot disappeared");
            using (var locked = new FileStream(snapshot, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                Check(!(bool)Call("WriteFast", snapshot, "replacement"), "Locked replacement reported success");
                Check(File.ReadAllText(snapshot) == "previous", "Failed replacement damaged previous snapshot");
            }
            Check((bool)Call("WriteFast", snapshot, "replacement"), "Retry failed after unlocking");
            Check(File.ReadAllText(snapshot) == "replacement", "Retry did not publish new value");
            Console.WriteLine("PASS: Locked-write failure and retry");

            string coverFolder = Path.Combine(root, "covers");
            Directory.CreateDirectory(coverFolder);
            for (int i = 0; i < 12; i++)
            {
                string cover = Path.Combine(coverFolder, "cover_" + i.ToString("D2") + ".png");
                Check((bool)Call("WriteBytesFast", cover, new byte[] { 137, 80, 78, 71 }), "Atomic image publication failed");
                File.SetLastWriteTimeUtc(cover, DateTime.UtcNow.AddHours(-i));
            }
            string activeCover = Path.Combine(coverFolder, "cover_11.png");
            Call("CleanupCovers", coverFolder, activeCover, DateTime.UtcNow);
            Check(File.Exists(activeCover), "Current cover was deleted");
            Check(File.Exists(Path.Combine(coverFolder, "cover_07.png")), "Recent cover was deleted too early");
            Check(!File.Exists(Path.Combine(coverFolder, "cover_08.png")), "Old unused cover was not cleaned up");
            Console.WriteLine("PASS: Atomic album-art publication and deferred cleanup preserve current/recent images");

            byte[] earlyArtwork = Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=");
            byte[] updatedArtwork = Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aBV8AAAAASUVORK5CYII=");
            string earlyPath = (string)Call("PublishCover", coverFolder, earlyArtwork);
            string updatedPath = (string)Call("PublishCover", coverFolder, updatedArtwork);
            Check(earlyPath != "" && updatedPath != "" && earlyPath != updatedPath,
                "Late artwork correction reused the old Rainmeter image path");
            Check(Convert.ToBase64String(File.ReadAllBytes(updatedPath)) == Convert.ToBase64String(updatedArtwork),
                "Corrected artwork was not published");
            Check(File.Exists(earlyPath), "Artwork correction removed a cover Rainmeter may still be using");
            DateTime originalWrite = DateTime.UtcNow.AddMinutes(-1);
            File.SetLastWriteTimeUtc(updatedPath, originalWrite);
            originalWrite = File.GetLastWriteTimeUtc(updatedPath);
            using (var locked = new FileStream(updatedPath, FileMode.Open, FileAccess.Read, FileShare.Read))
                Check((string)Call("PublishCover", coverFolder, updatedArtwork) == updatedPath,
                    "Unchanged artwork was unnecessarily rewritten");
            Check(File.GetLastWriteTimeUtc(updatedPath) == originalWrite, "Unchanged artwork touched disk");
            Check((string)Call("PublishCover", coverFolder, earlyArtwork) == earlyPath,
                "Returning to an earlier image did not reuse its content cache");
            Check((string)Call("PublishCover", coverFolder, new byte[0]) == "", "Empty artwork reused a stale cover");
            Check((string)Call("PublishCover", coverFolder, (byte[])null) == "", "Missing artwork reused a stale cover");
            Check((string)Call("PublishCover", Path.Combine(root, "missing-cover-folder"), updatedArtwork) == "",
                "Failed artwork publication returned a nonexistent or stale path");
            Console.WriteLine("PASS: Delayed artwork correction, distinct image paths, cache reuse and publication failure");

            var schedule = new SlateHUDHelper.CoverSchedule();
            DateTime coverClock = new DateTime(2026, 11, 5, 0, 0, 0, DateTimeKind.Utc);
            int coverReads = 0;
            for (int elapsedSecond = 0; elapsedSecond <= 100; elapsedSecond++)
            {
                DateTime now = coverClock.AddSeconds(elapsedSecond);
                if (schedule.Due("same track", 0, now))
                {
                    coverReads++;
                    schedule.Attempted(now);
                    if (elapsedSecond == 2)
                        Check((string)Call("PublishCover", coverFolder, updatedArtwork) == updatedPath,
                            "Delayed thumbnail retry lost the corrected image");
                }
                else if (elapsedSecond == 2) throw new Exception("Missing early retry for delayed artwork");
            }
            Check(coverReads <= 10 && coverReads >= 7, "Artwork polling did not back off or lost fallback checks");
            Check(!schedule.Due("same track", 0, coverClock.AddSeconds(101)), "Stable artwork reread every poll");
            Check(schedule.Due("same track", 1, coverClock.AddSeconds(101)), "Artwork event with unchanged metadata was ignored");
            schedule.Attempted(coverClock.AddSeconds(101));
            Check(schedule.Due("next track", 1, coverClock.AddSeconds(101)), "Track change waited for fallback timer");
            Check((bool)Call("ConsumerNeeded", null, "Root") &&
                (bool)Call("ConsumerNeeded", "UPDATED=100\n", "System"), "Unknown inventory disabled telemetry");
            string consumers = "UPDATED=100\nSKINS=1\nSKIN\tRoot\t0\nSKIN\tGames\t1\n";
            Check((bool)Call("ConsumerNeeded", consumers, "Root"), "Hidden loaded media skin lost telemetry");
            Check(!(bool)Call("ConsumerNeeded", consumers, "System"), "Unloaded GPU widget kept sampling");
            Check(!(bool)Call("ConsumerNeeded", "UPDATED=100\nSKINS=1\n", "Root"), "Empty suite kept media sampling");
            Console.WriteLine("PASS: Artwork retries, event invalidation, slow fallback and loaded-widget demand");

            string first = new string('A', 8192) + "\u96e8";
            string second = new string('B', 8192) + "\u97f3";
            Check((bool)Call("WriteFast", snapshot, first), "Unicode snapshot failed");
            Exception readFailure = null;
            int reads = 0;
            using (var stop = new ManualResetEvent(false))
            using (var started = new ManualResetEvent(false))
            {
                var reader = new Thread(() =>
                {
                    try
                    {
                        while (!stop.WaitOne(0))
                        {
                            using (var stream = new FileStream(snapshot, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                            using (var text = new StreamReader(stream, Encoding.UTF8))
                            {
                                string value = text.ReadToEnd();
                                Check(value == first || value == second, "Concurrent reader saw incomplete snapshot");
                            }
                            Interlocked.Increment(ref reads);
                            started.Set();
                        }
                    }
                    catch (Exception ex) { readFailure = ex; started.Set(); }
                });
                reader.Start();
                try
                {
                    Check(started.WaitOne(5000), "Reader did not start");
                    int published = 0;
                    for (int i = 0; i < 200; i++)
                        if ((bool)Call("WriteFast", snapshot, i % 2 == 0 ? second : first)) published++;
                    Check(published > 0, "No concurrent snapshot could be published");
                }
                finally { stop.Set(); reader.Join(); }
            }
            if (readFailure != null) throw readFailure;
            Check(reads > 0, "Concurrent reader did not run");
            Check(Directory.GetFiles(root, "*.tmp").Length == 0, "Temporary snapshots leaked");

            TimeSpan start = TimeSpan.FromSeconds(100), end = TimeSpan.FromSeconds(300);
            Check((long)Call("CalculateSeekPosition", start, end, 25.0) == TimeSpan.FromSeconds(150).Ticks, "Seek ignored start offset");
            Check((long)Call("CalculateSeekPosition", start, end, -10.0) == start.Ticks, "Seek did not clamp lower bound");
            Check((long)Call("CalculateSeekPosition", start, end, 150.0) == end.Ticks, "Seek did not clamp upper bound");
            Check((long)Call("CalculateSeekPosition", TimeSpan.Zero, end, 50.0) == TimeSpan.FromSeconds(150).Ticks, "Zero-start seeking regressed");

            string wakeName = "Local\\SlateHUDHelper.TestWake." + Guid.NewGuid().ToString("N");
            Check(!(bool)Call("SignalMediaWake", wakeName), "Missing media wake event reported signalled");
            using (var wake = new EventWaitHandle(false, EventResetMode.AutoReset, wakeName))
            {
                Check((bool)Call("SignalMediaWake", wakeName) && wake.WaitOne(0), "Media wake event was not signalled");
                Check(!SlateHUDHelper.RequestCoverRefresh(wakeName + ".missing", wakeName), "Missing daemon accepted a refresh");
                using (var refresh = new EventWaitHandle(false, EventResetMode.AutoReset, wakeName + ".refresh"))
                {
                    Check(SlateHUDHelper.RequestCoverRefresh(wakeName + ".refresh", wakeName), "Refresh request failed");
                    Check(refresh.WaitOne(0) && wake.WaitOne(0), "Refresh did not deliver invalidation and wake signals");
                    Check(!refresh.WaitOne(0), "Refresh signal was not consumed once");
                }
            }
            string prefDir = Path.Combine(root, "prefs");
            Directory.CreateDirectory(prefDir);
            string prefFile = Path.Combine(prefDir, "media_player.txt");
            File.WriteAllText(prefFile, "Spotify.exe");
            using (var hold = new FileStream(prefFile, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                Check(!SlateHUDHelper.ResetPlayerPreference(prefDir, 2, 10), "Locked player preference reset falsely succeeded");
                Check(File.Exists(prefFile), "Locked player preference disappeared unexpectedly");
            }
            var unlockThread = new Thread(() =>
            {
                using (var transientHold = new FileStream(prefFile, FileMode.Open, FileAccess.Read, FileShare.Read))
                    Thread.Sleep(40);
            });
            unlockThread.Start();
            Thread.Sleep(10);
            Check(SlateHUDHelper.ResetPlayerPreference(prefDir, 8, 15), "Transient sharing violation prevented resetting player preference");
            unlockThread.Join();
            Check(!File.Exists(prefFile), "Player preference was not cleared");
            Check(SlateHUDHelper.ResetPlayerPreference(prefDir, 1, 5), "Missing player preference reset reported failure");
            var missingPref = SlateHUDHelper.ReadPlayerPreference(prefDir);
            Check(string.IsNullOrEmpty(missingPref.Id) && !missingPref.Locked, "Missing preference file did not return empty preference");

            Check(SlateHUDHelper.WritePlayerPreference(prefDir, "Spotify.exe", false), "Could not write unlocked preference");
            var unlockedPref = SlateHUDHelper.ReadPlayerPreference(prefDir);
            Check(unlockedPref.Id == "Spotify.exe" && !unlockedPref.Locked, "Unlocked preference was not read back");
            Check(SlateHUDHelper.WritePlayerPreference(prefDir, "Spotify.exe", true), "Could not write locked preference");
            var lockedPref = SlateHUDHelper.ReadPlayerPreference(prefDir);
            Check(lockedPref.Id == "Spotify.exe" && lockedPref.Locked, "Locked preference was not read back");

            var candidates = new SlateHUDHelper.SessionCandidate[]
            {
                new SlateHUDHelper.SessionCandidate { Id = "Spotify.exe", Playing = false, IsMusic = false, IsCurrent = false },
                new SlateHUDHelper.SessionCandidate { Id = "Brave.exe", Playing = true, IsMusic = false, IsCurrent = true }
            };
            Check(SlateHUDHelper.ChooseSessionIndex(candidates, unlockedPref) == 1,
                "Saved paused player overrode a currently playing session");
            Check(SlateHUDHelper.ChooseSessionIndex(candidates, lockedPref) == 0,
                "Explicitly locked player did not override another playing session");
            candidates[1].Playing = false;
            Check(SlateHUDHelper.ChooseSessionIndex(candidates, unlockedPref) == 0,
                "Saved paused player was not selected when all sessions were idle");

            string cmdMediaPath = Path.Combine(root, "cmd-media.txt");
            string cmdHealthPath = Path.Combine(root, "cmd-health.txt");
            File.WriteAllText(cmdMediaPath, "TITLE=Song A||STATE=1");
            int polls = 0;
            bool publishedDelayed = SlateHUDHelper.PublishCommandSnapshot(
                () =>
                {
                    int current = Interlocked.Increment(ref polls);
                    return Task.FromResult(current < 4 ? "TITLE=Song A||STATE=1" : "TITLE=Song A||STATE=2");
                },
                cmdMediaPath, cmdHealthPath, "TITLE=Song A||STATE=1", 600, 35).GetAwaiter().GetResult();
            Check(publishedDelayed && polls == 4 && File.ReadAllText(cmdMediaPath) == "TITLE=Song A||STATE=2",
                "Media command exited before delayed player update was published to snapshot");
            CheckSharedMemoryAndPipe();
            CheckLaunchCatalogGame(root);
            CheckNativePluginExports(root);
            CheckMemoryOnlySnapshotsAndCoverDir(root);
            CheckPluginSyncLockedRenameAside(root);

            Console.WriteLine("PASS: Notes creation/preservation, locked-write retry, concurrent snapshots, seek offsets, media wake and session reset");
            return 0;
        }
        catch (Exception ex) { Console.Error.WriteLine(ex); return 1; }
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr LoadLibrary(string lpFileName);

    [DllImport("kernel32.dll", CharSet = CharSet.Ansi, SetLastError = true)]
    static extern IntPtr GetProcAddress(IntPtr hModule, string procName);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool FreeLibrary(IntPtr hModule);

    static void CheckSharedMemoryAndPipe()
    {
        string mapName = "Local\\SlateHUDHelper.TestShared." + Guid.NewGuid().ToString("N");
        try
        {
            var streams = new Dictionary<string, string>
            {
                { "media.txt", "TITLE=Test Track||ARTIST=\u96e8||STATE=1||CAPS=1,1,1,1" },
                { "media-health.txt", "UPDATED=12345\nCONNECTED=1" },
                { "gpu.txt", "12, 1024, 8192, 55, 60, 30\nUPDATED=12345" },
                { "monitors.txt", "UPDATED=12345\nAA\texternal\t1\t100\t0\t0\t1920\t1080\t0\n" },
                { "helper-health.txt", "UPDATED=12345" }
            };
            foreach (KeyValuePair<string, string> kv in streams)
            {
                Check(SlateHUDHelper.PublishSharedStream(mapName, kv.Key, kv.Value),
                    "Failed to publish shared memory slot: " + kv.Key);
                string readBack = SlateHUDHelper.ReadSharedStream(mapName, kv.Key);
                Check(readBack == kv.Value, "Shared memory mismatch for " + kv.Key);
            }
            Check(!SlateHUDHelper.PublishSharedStream(mapName, "WindowsAccent.inc", "ignored"),
                "Unexpectedly published non-stream file to shared memory");
        }
        finally
        {
            SlateHUDHelper.CloseSharedState(mapName);
        }

        string pipeName = "SlateHUDHelper.TestPipe." + Guid.NewGuid().ToString("N");
        var cts = new CancellationTokenSource();
        Task serverTask = SlateHUDHelper.PipeServerLoop(pipeName, cts.Token);
        try
        {
            string reply = null;
            bool connected = false;
            for (int attempt = 0; attempt < 20; attempt++)
            {
                if (SlateHUDHelper.TrySendPipeCommand(pipeName, "ping", 200, out reply))
                {
                    connected = true;
                    break;
                }
                Thread.Sleep(25);
            }
            Check(connected && reply == "OK", "Pipe ping failed: " + (reply ?? "null"));

            string unknownReply = null;
            Check(SlateHUDHelper.TrySendPipeCommand(pipeName, "unknowncmd", 500, out unknownReply) &&
                  unknownReply != null && unknownReply.StartsWith("MEDIA:ERROR", StringComparison.Ordinal),
                "Unknown pipe command did not return MEDIA:ERROR");

            using (var silentClient = new NamedPipeClientStream(".", pipeName, PipeDirection.InOut, PipeOptions.None))
            {
                silentClient.Connect(500);
                string replyAfterSilent = null;
                Check(SlateHUDHelper.TrySendPipeCommand(pipeName, "ping", 500, out replyAfterSilent) &&
                      replyAfterSilent == "OK",
                    "Silent pipe client blocked subsequent ping: " + (replyAfterSilent ?? "null"));
            }
        }
        finally
        {
            cts.Cancel();
            try { serverTask.Wait(1000); } catch { }
            cts.Dispose();
        }
    }

    static void CheckLaunchCatalogGame(string scratch)
    {
        string launchDir = Path.Combine(scratch, "launch-test");
        string gameFolder = Path.Combine(launchDir, "GameOne");
        string workDir = Path.Combine(gameFolder, "bin");
        Directory.CreateDirectory(workDir);
        string exePath = Path.Combine(workDir, "GameOne.exe");
        File.WriteAllText(exePath, "stub");

        string rev = "0123456789abcdef0123456789abcdef";
        string gameListPath = Path.Combine(launchDir, "GameList.inc");
        string jsonPath = Path.Combine(launchDir, "game_library.json");
        string validInc = string.Join("\r\n", new[]
        {
            "[Variables]",
            "GameLibraryRevision=" + rev,
            "Game1Category=RPG",
            "Game1Title=Game One",
            "Game1GameId=steam:101",
            "Game1GamePath=" + exePath,
            "Game1GameSource=steam:test",
            "Game1GameFolder=" + gameFolder,
            "Game1GameArguments=-fullscreen",
            "Game1GameWorkingDirectory=" + workDir,
            "Game1GameAvailable=1",
            "Game1GameConfidence=platform",
            "Game2Category=Other",
            "Game2Title=Unavailable Game",
            "Game2GameId=steam:102",
            "Game2GamePath=D:\\Missing\\nope.exe",
            "Game2GameSource=steam:test",
            "Game2GameFolder=",
            "Game2GameArguments=",
            "Game2GameWorkingDirectory=",
            "Game2GameAvailable=0",
            "Game2GameConfidence=platform"
        });
        File.WriteAllText(gameListPath, validInc, new UTF8Encoding(false));

        string outMsg, target, launchArgs, launchWorkDir;
        int rc = SlateHUDHelper.LaunchCatalogGame("steam:101", rev, false, gameListPath, jsonPath, true,
            out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc == 0 && outMsg == "GAMEHUB:LAUNCHED" && target == exePath &&
              launchArgs == "-fullscreen" && launchWorkDir == workDir,
            "Fast C# game launcher failed valid dry-run: " + outMsg);

        rc = SlateHUDHelper.LaunchCatalogGame("steam:101", rev, true, gameListPath, jsonPath, true,
            out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc == 0 && outMsg == "GAMEHUB:FOLDER" && target == gameFolder,
            "Fast C# game launcher failed open-folder dry-run: " + outMsg);

        rc = SlateHUDHelper.LaunchCatalogGame("steam:101", "fedcba9876543210fedcba9876543210", false,
            gameListPath, jsonPath, true, out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc != 0 && outMsg == "GAMEHUB:STALE",
            "Fast C# game launcher missed stale library revision: " + outMsg);

        rc = SlateHUDHelper.LaunchCatalogGame("steam:102", rev, false, gameListPath, jsonPath, true,
            out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc != 0 && outMsg.StartsWith("GAMEHUB:FAILED", StringComparison.Ordinal),
            "Fast C# game launcher launched an unavailable game: " + outMsg);

        rc = SlateHUDHelper.LaunchCatalogGame("bad id", rev, false, gameListPath, jsonPath, true,
            out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc != 0 && outMsg.StartsWith("GAMEHUB:FAILED", StringComparison.Ordinal),
            "Fast C# game launcher accepted an invalid ID: " + outMsg);

        // Legacy fallback using unrevisioned game_library.json
        File.WriteAllText(gameListPath, "[Variables]\r\nGameCardH=348\r\n", new UTF8Encoding(false));
        string escapedExe = exePath.Replace("\\", "\\\\");
        string escapedFolder = gameFolder.Replace("\\", "\\\\");
        File.WriteAllText(jsonPath,
            "{\"Version\":1,\"Revision\":\"\",\"Games\":[{\"Id\":\"hoyo:starrail\",\"Path\":\"" +
            escapedExe + "\",\"Folder\":\"" + escapedFolder + "\",\"Arguments\":\"\",\"WorkingDirectory\":\"\",\"Available\":true}]}",
            new UTF8Encoding(false));
        rc = SlateHUDHelper.LaunchCatalogGame("hoyo:starrail", "legacy", false, gameListPath, jsonPath, true,
            out outMsg, out target, out launchArgs, out launchWorkDir);
        Check(rc == 0 && outMsg == "GAMEHUB:LAUNCHED" && target == exePath,
            "Fast C# game launcher JSON fallback failed: " + outMsg);
    }

    static void CheckNativePluginExports(string scratch)
    {
        if (IntPtr.Size != 8) return;
        string dllPath = Path.GetFullPath(Path.Combine(scratch, "..", "..", "@Resources", "Plugins", "SlateHUD.dll"));
        Check(File.Exists(dllPath), "Missing compiled native plugin: " + dllPath);
        IntPtr mod = LoadLibrary(dllPath);
        Check(mod != IntPtr.Zero, "Failed to load SlateHUD.dll via LoadLibrary");
        try
        {
            string[] exports = new[] { "Initialize", "Reload", "Update", "GetString", "ExecuteBang", "Finalize" };
            for (int i = 0; i < exports.Length; i++)
            {
                Check(GetProcAddress(mod, exports[i]) != IntPtr.Zero,
                    "SlateHUD.dll missing export: " + exports[i]);
            }
        }
        finally
        {
            FreeLibrary(mod);
        }
    }

    static void CheckMemoryOnlySnapshotsAndCoverDir(string scratch)
    {
        string origCacheDir = SlateHUDHelper.CacheDir;
        string origSnapshotDir = SlateHUDHelper.SnapshotCacheDir;
        string origSharedTarget = SlateHUDHelper.SharedMemoryTarget;
        bool origDaemon = SlateHUDHelper.isDaemonProcess;
        Func<bool> origProbe = SlateHUDHelper.NativePluginActiveProbe;

        string testCache = Path.Combine(scratch, "mem-only-cache");
        string testSnap = Path.Combine(scratch, "mem-only-snap");
        string mapName = "Local\\SlateHUDHelper.TestMemOnly." + Guid.NewGuid().ToString("N");
        Directory.CreateDirectory(testCache);
        Directory.CreateDirectory(testSnap);

        string healthLegacyDisk = Path.Combine(testCache, "helper-health.txt");
        string mediaLegacyDisk = Path.Combine(testCache, "media.txt");
        string healthSnapDisk = Path.Combine(testSnap, "helper-health.txt");
        string mediaSnapDisk = Path.Combine(testSnap, "media.txt");
        string gpuSnapDisk = Path.Combine(testSnap, "gpu.txt");
        string gpuLegacyDisk = Path.Combine(testCache, "gpu.txt");
        File.WriteAllText(healthLegacyDisk, "UPDATED=1");
        File.WriteAllText(mediaLegacyDisk, "TITLE=Old");
        File.WriteAllText(healthSnapDisk, "UPDATED=2");

        try
        {
            SlateHUDHelper.CacheDir = testCache;
            SlateHUDHelper.SnapshotCacheDir = testSnap;
            SlateHUDHelper.SharedMemoryTarget = mapName;
            SlateHUDHelper.isDaemonProcess = true;
            SlateHUDHelper.ResetSnapshotCleanupForTest();
            SlateHUDHelper.NativePluginActiveProbe = delegate { return true; };

            Check(SlateHUDHelper.WriteFast(healthSnapDisk, "UPDATED=999"), "Memory-only WriteFast failed for helper-health");
            Check(SlateHUDHelper.WriteFast(mediaSnapDisk, "TITLE=LiveTrack||STATE=1"), "Memory-only WriteFast failed for media");

            Check(SlateHUDHelper.ReadSharedStream(mapName, "helper-health.txt") == "UPDATED=999",
                "Shared memory missing helper-health payload");
            Check(SlateHUDHelper.ReadSharedStream(mapName, "media.txt") == "TITLE=LiveTrack||STATE=1",
                "Shared memory missing media payload");
            Check(!File.Exists(healthLegacyDisk), "Pre-existing legacy helper-health.txt was not cleaned up in memory-only mode");
            Check(!File.Exists(mediaLegacyDisk), "Pre-existing legacy media.txt was not cleaned up in memory-only mode");
            Check(!File.Exists(healthSnapDisk), "Pre-existing snapshot helper-health.txt was not cleaned up in memory-only mode");

            Check(SlateHUDHelper.PluginActiveEventName.EndsWith(".v3", StringComparison.Ordinal),
                "PluginActiveEventName must be versioned (.v3) for v3 shared memory");

            SlateHUDHelper.NativePluginActiveProbe = delegate { return false; };
            Check(SlateHUDHelper.WriteFast(gpuSnapDisk, "10, 512, 8192, 50, 40, 20\nUPDATED=1000"),
                "Disk fallback WriteFast failed for gpu");
            Check(File.Exists(gpuSnapDisk), "gpu.txt was not written to SnapshotCacheDir when native plugin was inactive");
            Check(!File.Exists(gpuLegacyDisk), "gpu.txt unexpectedly wrote to legacy CacheDir instead of SnapshotCacheDir");
            Check(SlateHUDHelper.ReadSharedStream(mapName, "gpu.txt") == "10, 512, 8192, 50, 40, 20\nUPDATED=1000",
                "gpu.txt was not published to shared memory in fallback mode");

            // Switching back to native plugin active must clean up transient disk snapshots again.
            SlateHUDHelper.NativePluginActiveProbe = delegate { return true; };
            Check(SlateHUDHelper.WriteFast(healthSnapDisk, "UPDATED=1001"),
                "Memory-only WriteFast failed after disk fallback");
            Check(!File.Exists(gpuSnapDisk), "Transient gpu.txt was not cleaned up when native plugin became active again");

            // SyncWindowsAccent must not rewrite WindowsAccent.inc when content is unchanged.
            string accentPath = Path.Combine(testCache, "WindowsAccent.inc");
            typeof(SlateHUDHelper).GetField("accentDirty", BindingFlags.Static | BindingFlags.NonPublic).SetValue(null, true);
            SlateHUDHelper.SyncWindowsAccent(testCache, false);
            Check(File.Exists(accentPath), "SyncWindowsAccent did not create WindowsAccent.inc");
            DateTime oldAccentStamp = DateTime.UtcNow.AddMinutes(-2);
            File.SetLastWriteTimeUtc(accentPath, oldAccentStamp);
            oldAccentStamp = File.GetLastWriteTimeUtc(accentPath);
            typeof(SlateHUDHelper).GetField("accentDirty", BindingFlags.Static | BindingFlags.NonPublic).SetValue(null, true);
            Check(!SlateHUDHelper.SyncWindowsAccent(testCache, false), "SyncWindowsAccent rewrote unchanged WindowsAccent.inc");
            Check(File.GetLastWriteTimeUtc(accentPath) == oldAccentStamp, "SyncWindowsAccent touched unchanged WindowsAccent.inc on disk");

            string coverDir = SlateHUDHelper.ResolveCoverCacheDir();
            string snapDir = SlateHUDHelper.ResolveSnapshotCacheDir();
            Check(!string.IsNullOrEmpty(coverDir), "ResolveCoverCacheDir returned empty");
            Check(!string.IsNullOrEmpty(snapDir), "ResolveSnapshotCacheDir returned empty");
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (!string.IsNullOrEmpty(localAppData))
            {
                string expectedCoverSuffix = Path.Combine("SlateHUD", "Cache", "Covers");
                string expectedSnapSuffix = Path.Combine("SlateHUD", "Cache");
                Check(coverDir.EndsWith(expectedCoverSuffix, StringComparison.OrdinalIgnoreCase),
                    "ResolveCoverCacheDir did not target SlateHUD\\Cache\\Covers: " + coverDir);
                Check(snapDir.EndsWith(expectedSnapSuffix, StringComparison.OrdinalIgnoreCase),
                    "ResolveSnapshotCacheDir did not target SlateHUD\\Cache: " + snapDir);
                Check(!string.Equals(Path.GetFullPath(coverDir).TrimEnd('\\', '/'),
                    Path.GetFullPath(testCache).TrimEnd('\\', '/'), StringComparison.OrdinalIgnoreCase),
                    "ResolveCoverCacheDir unexpectedly pointed at CacheDir");
            }
        }
        finally
        {
            SlateHUDHelper.CacheDir = origCacheDir;
            SlateHUDHelper.SnapshotCacheDir = origSnapshotDir;
            SlateHUDHelper.SharedMemoryTarget = origSharedTarget;
            SlateHUDHelper.isDaemonProcess = origDaemon;
            SlateHUDHelper.NativePluginActiveProbe = origProbe;
            SlateHUDHelper.ResetSnapshotCleanupForTest();
            SlateHUDHelper.CloseSharedState(mapName);
        }
    }

    static void CheckPluginSyncLockedRenameAside(string scratch)
    {
        if (IntPtr.Size != 8) return;
        string realDll = Path.GetFullPath(Path.Combine(scratch, "..", "..", "@Resources", "Plugins", "SlateHUD.dll"));
        if (!File.Exists(realDll)) return;

        string pluginDir = Path.Combine(scratch, "plugin-sync-test");
        Directory.CreateDirectory(pluginDir);
        string dst = Path.Combine(pluginDir, "SlateHUD.dll");
        string src = Path.Combine(scratch, "SlateHUD.new.dll");

        byte[] origBytes = File.ReadAllBytes(realDll);
        byte[] updatedBytes = new byte[origBytes.Length + 16];
        Buffer.BlockCopy(origBytes, 0, updatedBytes, 0, origBytes.Length);
        updatedBytes[origBytes.Length] = 0x42;

        File.WriteAllBytes(dst, origBytes);
        File.WriteAllBytes(src, updatedBytes);

        IntPtr mod = LoadLibrary(dst);
        Check(mod != IntPtr.Zero, "Failed to lock test SlateHUD.dll via LoadLibrary");
        try
        {
            Check(SlateHUDHelper.SyncPluginFile(src, pluginDir),
                "SyncPluginFile failed to replace locked SlateHUD.dll via rename-aside");
            byte[] dstAfter = File.ReadAllBytes(dst);
            Check(dstAfter.Length == updatedBytes.Length && dstAfter[origBytes.Length] == 0x42,
                "Synced SlateHUD.dll contents did not match updated source");
            Check(Directory.GetFiles(pluginDir, "SlateHUD.dll.*.old").Length >= 1,
                "Locked old DLL was not moved aside to SlateHUD.dll.*.old");
            Check(!SlateHUDHelper.SyncPluginFile(src, pluginDir),
                "SyncPluginFile needlessly replaced identical SHA-256 SlateHUD.dll");
        }
        finally
        {
            FreeLibrary(mod);
        }

        // Once unlocked, a subsequent SyncPluginFile cleans up leftover .old files.
        Check(!SlateHUDHelper.SyncPluginFile(src, pluginDir),
            "SyncPluginFile reported change when already identical after unlock");
        Check(Directory.GetFiles(pluginDir, "SlateHUD.dll.*.old").Length == 0,
            "Leftover SlateHUD.dll.*.old was not cleaned up after unlock");
    }

    static void WriteUInt32(byte[] buf, int offset, uint val)
    {
        byte[] b = BitConverter.GetBytes(val);
        Buffer.BlockCopy(b, 0, buf, offset, 4);
    }

    static void WriteInt32(byte[] buf, int offset, int val)
    {
        byte[] b = BitConverter.GetBytes(val);
        Buffer.BlockCopy(b, 0, buf, offset, 4);
    }

    static void WriteInt64(byte[] buf, int offset, long val)
    {
        byte[] b = BitConverter.GetBytes(val);
        Buffer.BlockCopy(b, 0, buf, offset, 8);
    }

    static void WriteSingle(byte[] buf, int offset, float val)
    {
        byte[] b = BitConverter.GetBytes(val);
        Buffer.BlockCopy(b, 0, buf, offset, 4);
    }

    static void WriteDouble(byte[] buf, int offset, double val)
    {
        byte[] b = BitConverter.GetBytes(val);
        Buffer.BlockCopy(b, 0, buf, offset, 8);
    }

    static void WriteAnsiZ(byte[] buf, int offset, int maxLen, string text)
    {
        if (string.IsNullOrEmpty(text)) return;
        byte[] bytes = Encoding.GetEncoding(1252).GetBytes(text);
        int count = Math.Min(maxLen - 1, bytes.Length);
        Buffer.BlockCopy(bytes, 0, buf, offset, count);
        buf[offset + count] = 0;
    }

    struct HwSensorSpec
    {
        public string OrigName;
        public string UserName;
    }

    struct HwReadingSpec
    {
        public int Type; // 1=TEMP, 3=FAN, 5=POWER, 7=USAGE, 8=OTHER
        public uint SensorIdx;
        public string Label;
        public string Unit;
        public double Value;
    }

    static byte[] BuildHWiNFOBuffer(uint signature, long pollTime, HwSensorSpec[] sensors, HwReadingSpec[] readings, int sensorStride, int readingStride)
    {
        int headerSize = 44;
        int sensorOffset = headerSize;
        int readingOffset = sensorOffset + sensors.Length * sensorStride;
        int totalSize = readingOffset + readings.Length * readingStride;
        byte[] buf = new byte[totalSize];

        WriteUInt32(buf, 0, signature);
        WriteUInt32(buf, 4, 1u);
        WriteUInt32(buf, 8, 1u);
        WriteInt64(buf, 12, pollTime);
        WriteUInt32(buf, 20, (uint)sensorOffset);
        WriteUInt32(buf, 24, (uint)sensorStride);
        WriteUInt32(buf, 28, (uint)sensors.Length);
        WriteUInt32(buf, 32, (uint)readingOffset);
        WriteUInt32(buf, 36, (uint)readingStride);
        WriteUInt32(buf, 40, (uint)readings.Length);

        for (int i = 0; i < sensors.Length; i++)
        {
            int off = sensorOffset + i * sensorStride;
            WriteUInt32(buf, off, (uint)(100 + i));
            WriteUInt32(buf, off + 4, 0u);
            WriteAnsiZ(buf, off + 8, 128, sensors[i].OrigName);
            WriteAnsiZ(buf, off + 136, 128, sensors[i].UserName);
        }

        for (int i = 0; i < readings.Length; i++)
        {
            int off = readingOffset + i * readingStride;
            WriteInt32(buf, off, readings[i].Type);
            WriteUInt32(buf, off + 4, readings[i].SensorIdx);
            WriteUInt32(buf, off + 8, (uint)(200 + i));
            WriteAnsiZ(buf, off + 12, 128, readings[i].Label);
            WriteAnsiZ(buf, off + 140, 128, readings[i].Label);
            WriteAnsiZ(buf, off + 268, 16, readings[i].Unit);
            WriteDouble(buf, off + 284, readings[i].Value);
        }

        return buf;
    }

    struct AbGpuSpec
    {
        public string GpuId;
        public string Family;
        public string Device;
        public uint MemKb;
    }

    struct AbEntrySpec
    {
        public string Name;
        public string Units;
        public float Value;
        public uint GpuIdx;
    }

    static byte[] BuildAfterburnerBuffer(uint signature, uint version, uint time, AbEntrySpec[] entries, AbGpuSpec[] gpus)
    {
        int headerSize = 32;
        int entrySize = 1324;
        int gpuEntrySize = 1304;
        int entriesStart = headerSize;
        int gpusStart = entriesStart + entries.Length * entrySize;
        int totalSize = gpusStart + (gpus != null ? gpus.Length * gpuEntrySize : 0);
        byte[] buf = new byte[totalSize];

        WriteUInt32(buf, 0, signature);
        WriteUInt32(buf, 4, version);
        WriteUInt32(buf, 8, (uint)headerSize);
        WriteUInt32(buf, 12, (uint)entries.Length);
        WriteUInt32(buf, 16, (uint)entrySize);
        WriteUInt32(buf, 20, time);
        WriteUInt32(buf, 24, (uint)(gpus != null ? gpus.Length : 0));
        WriteUInt32(buf, 28, (uint)gpuEntrySize);

        for (int i = 0; i < entries.Length; i++)
        {
            int off = entriesStart + i * entrySize;
            WriteAnsiZ(buf, off, 260, entries[i].Name);
            WriteAnsiZ(buf, off + 260, 260, entries[i].Units);
            WriteSingle(buf, off + 1300, entries[i].Value);
            WriteUInt32(buf, off + 1316, entries[i].GpuIdx);
        }

        if (gpus != null)
        {
            for (int g = 0; g < gpus.Length; g++)
            {
                int off = gpusStart + g * gpuEntrySize;
                WriteAnsiZ(buf, off, 260, gpus[g].GpuId);
                WriteAnsiZ(buf, off + 260, 260, gpus[g].Family);
                WriteAnsiZ(buf, off + 520, 260, gpus[g].Device);
                WriteUInt32(buf, off + 1300, gpus[g].MemKb);
            }
        }

        return buf;
    }

    static void TestHWiNFOTelemetry()
    {
        long now = 1700000000L;
        var sensors = new[]
        {
            new HwSensorSpec { OrigName = "ASUS ROG Motherboard", UserName = "" },
            new HwSensorSpec { OrigName = "Intel Core i7-14700K", UserName = "" },
            new HwSensorSpec { OrigName = "Intel UHD Graphics 770", UserName = "" },
            new HwSensorSpec { OrigName = "AMD Radeon RX 7800 XT", UserName = "" }
        };
        var readings = new[]
        {
            new HwReadingSpec { Type = 1, SensorIdx = 0, Label = "CPU", Unit = "\u00b0C", Value = 39.0 },
            new HwReadingSpec { Type = 1, SensorIdx = 1, Label = "Distance to TjMax", Unit = "\u00b0C", Value = 25.0 },
            new HwReadingSpec { Type = 1, SensorIdx = 1, Label = "CPU Package", Unit = "\u00b0C", Value = 67.5 },
            new HwReadingSpec { Type = 5, SensorIdx = 1, Label = "CPU Package Power (Maximum)", Unit = "W", Value = 150.0 },
            new HwReadingSpec { Type = 5, SensorIdx = 1, Label = "CPU Package Power", Unit = "W", Value = 48.6 },
            new HwReadingSpec { Type = 5, SensorIdx = 1, Label = "CPU DRAM Power", Unit = "W", Value = 3.1 },
            new HwReadingSpec { Type = 7, SensorIdx = 2, Label = "GPU Core Load", Unit = "%", Value = 12.0 },
            new HwReadingSpec { Type = 1, SensorIdx = 2, Label = "GPU Temperature", Unit = "\u00b0C", Value = 42.0 },
            new HwReadingSpec { Type = 7, SensorIdx = 3, Label = "GPU Core Load", Unit = "%", Value = 63.0 },
            new HwReadingSpec { Type = 1, SensorIdx = 3, Label = "GPU Temperature", Unit = "\u00b0C", Value = 64.0 },
            new HwReadingSpec { Type = 7, SensorIdx = 3, Label = "GPU Memory Usage", Unit = "%", Value = 50.0 },
            new HwReadingSpec { Type = 8, SensorIdx = 3, Label = "GPU D3D Memory Dedicated", Unit = "MB", Value = 4096.0 },
            new HwReadingSpec { Type = 8, SensorIdx = 3, Label = "GPU Memory Free", Unit = "GB", Value = 12.0 },
            new HwReadingSpec { Type = 5, SensorIdx = 3, Label = "GPU Power", Unit = "W", Value = 210.0 },
            new HwReadingSpec { Type = 3, SensorIdx = 3, Label = "GPU Fan", Unit = "%", Value = 48.0 }
        };

        // Test extended struct strides (>264 / >316) as in HWiNFO v7.6+/v8.x
        byte[] hwBuf = BuildHWiNFOBuffer(0x53695748u, now - 1, sensors, readings, 272, 336);
        byte[] hwOversized = new byte[hwBuf.Length + 512];
        Buffer.BlockCopy(hwBuf, 0, hwOversized, 0, hwBuf.Length);
        for (int g = hwBuf.Length; g < hwOversized.Length; g++) hwOversized[g] = 0xAA;
        var res = SlateHUDHelper.ParseHWiNFOBuffer(hwOversized, hwBuf.Length, now);
        Check(res.Reachable && res.HasCpuTemp && Math.Abs(res.CpuTempC - 67.5) < 0.01 &&
            res.CpuTempName == "CPU Package" && res.CpuSource == "HWiNFO",
            "HWiNFO CPU Package parsing failed");
        Check(res.HasCpuPower && Math.Abs(res.CpuPowerW - 48.6) < 0.01 &&
            res.CpuPowerName == "CPU Package Power" && res.CpuPowerSource == "HWiNFO",
            "HWiNFO CPU Package Power parsing failed");
        Check(res.HasGpu && res.GpuSource == "HWiNFO" && res.GpuUsage == 63 && res.GpuTempC == 64 &&
            res.GpuVramUsedMiB == 4096 && res.GpuVramTotalMiB == 16384 && res.GpuPowerW == 210 &&
            res.GpuFan == 48 && res.GpuFanUnit == "%",
            "HWiNFO discrete GPU + computed VRAM total failed");

        // Fahrenheit AMD Tctl/Tdie + RPM fan
        var amdSensors = new[]
        {
            new HwSensorSpec { OrigName = "AMD Ryzen 7 7800X3D", UserName = "" },
            new HwSensorSpec { OrigName = "Intel Arc A770", UserName = "" }
        };
        var amdReadings = new[]
        {
            new HwReadingSpec { Type = 1, SensorIdx = 0, Label = "CPU (Tctl/Tdie)", Unit = "\u00b0F", Value = 149.0 },
            new HwReadingSpec { Type = 7, SensorIdx = 1, Label = "GPU Utilization", Unit = "%", Value = 33.0 },
            new HwReadingSpec { Type = 1, SensorIdx = 1, Label = "GPU Core", Unit = "\u00b0C", Value = 55.0 },
            new HwReadingSpec { Type = 3, SensorIdx = 1, Label = "GPU Fan", Unit = "RPM", Value = 1350.0 }
        };
        var amdRes = SlateHUDHelper.ParseHWiNFOBuffer(BuildHWiNFOBuffer(0x53695748u, now, amdSensors, amdReadings, 264, 316), now);
        Check(amdRes.HasCpuTemp && Math.Abs(amdRes.CpuTempC - 65.0) < 0.01 && amdRes.CpuTempName == "CPU (Tctl/Tdie)",
            "HWiNFO Fahrenheit Tctl/Tdie conversion failed");
        Check(amdRes.HasGpu && amdRes.GpuFan == 1350 && amdRes.GpuFanUnit == "RPM",
            "HWiNFO RPM fan parsing failed");

        // Stale (>15s), bad signature, and truncated buffers must be rejected safely
        Check(!SlateHUDHelper.ParseHWiNFOBuffer(BuildHWiNFOBuffer(0x53695748u, now - 30, sensors, readings, 264, 316), now).Reachable,
            "Stale HWiNFO buffer was accepted");
        Check(!SlateHUDHelper.ParseHWiNFOBuffer(BuildHWiNFOBuffer(0x12345678u, now, sensors, readings, 264, 316), now).Reachable,
            "Invalid HWiNFO signature was accepted");
        Check(!SlateHUDHelper.ParseHWiNFOBuffer(new byte[12], now).Reachable,
            "Truncated HWiNFO buffer was accepted");
    }

    static void TestAfterburnerTelemetry()
    {
        uint now = 1700000000u;
        var gpus = new[]
        {
            new AbGpuSpec { GpuId = "PCI\\VEN_8086&DEV_A780", Family = "Intel", Device = "Intel UHD Graphics 770", MemKb = 0u },
            new AbGpuSpec { GpuId = "PCI\\VEN_10DE&DEV_2704", Family = "NVIDIA", Device = "GeForce RTX 4080", MemKb = 16777216u }
        };
        var entries = new[]
        {
            new AbEntrySpec { Name = "CPU1 temperature", Units = "\u00b0C", Value = 54.0f, GpuIdx = 0xFFFFFFFFu },
            new AbEntrySpec { Name = "CPU temperature", Units = "\u00b0C", Value = 62.0f, GpuIdx = 0xFFFFFFFFu },
            new AbEntrySpec { Name = "CPU power", Units = "W", Value = 41.5f, GpuIdx = 0xFFFFFFFFu },
            new AbEntrySpec { Name = "GPU usage", Units = "%", Value = 10.0f, GpuIdx = 0u },
            new AbEntrySpec { Name = "GPU usage", Units = "%", Value = 74.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "GPU temperature", Units = "\u00b0C", Value = 66.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "Memory usage", Units = "MB", Value = 6144.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "Power", Units = "%", Value = 88.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "Power", Units = "W", Value = 245.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "Fan speed", Units = "%", Value = 52.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "Fan tachometer", Units = "RPM", Value = 1600.0f, GpuIdx = 1u },
            new AbEntrySpec { Name = "GPU2 temperature", Units = "\u00b0C", Value = float.MaxValue, GpuIdx = 1u }
        };

        byte[] abBuf = BuildAfterburnerBuffer(0x4D41484Du, 0x00020000u, now - 1u, entries, gpus);
        byte[] abOversized = new byte[abBuf.Length + 512];
        Buffer.BlockCopy(abBuf, 0, abOversized, 0, abBuf.Length);
        for (int g = abBuf.Length; g < abOversized.Length; g++) abOversized[g] = 0x55;
        var res = SlateHUDHelper.ParseAfterburnerBuffer(abOversized, abBuf.Length, (long)now);
        Check(res.Reachable && res.HasCpuTemp && Math.Abs(res.CpuTempC - 62.0) < 0.01 &&
            res.CpuTempName == "CPU temperature" && res.CpuSource == "Afterburner",
            "Afterburner CPU temperature parsing failed");
        Check(res.HasCpuPower && Math.Abs(res.CpuPowerW - 41.5) < 0.01 &&
            res.CpuPowerName == "CPU power" && res.CpuPowerSource == "Afterburner",
            "Afterburner CPU power parsing failed");
        Check(res.HasGpu && res.GpuSource == "Afterburner" && res.GpuUsage == 74 && res.GpuTempC == 66 &&
            res.GpuVramUsedMiB == 6144 && res.GpuVramTotalMiB == 16384 &&
            res.GpuPowerW == 245 && res.GpuFan == 52 && res.GpuFanUnit == "%",
            "Afterburner GPU parsing (or % TDP rejection / dwMemAmount KiB->MiB) failed");

        // 0xDEAD signature on exit, stale time (>15s), and truncated buffer rejected
        Check(!SlateHUDHelper.ParseAfterburnerBuffer(BuildAfterburnerBuffer(0xDEADu, 0x00020000u, now, entries, gpus), (long)now).Reachable,
            "Afterburner 0xDEAD buffer was accepted");
        Check(!SlateHUDHelper.ParseAfterburnerBuffer(BuildAfterburnerBuffer(0x4D41484Du, 0x00020000u, now - 30u, entries, gpus), (long)now).Reachable,
            "Stale Afterburner buffer was accepted");
        Check(!SlateHUDHelper.ParseAfterburnerBuffer(new byte[10], (long)now).Reachable,
            "Truncated Afterburner buffer was accepted");
    }

    static void TestAutoExternalPriority()
    {
        var hw = new SlateHUDHelper.LhmTelemetryResult
        {
            Reachable = true, HasCpuTemp = true, CpuTempC = 60.0, CpuTempName = "CPU Package", CpuSource = "HWiNFO",
            HasGpu = true, GpuUsage = 50, GpuVramUsedMiB = 2000, GpuVramTotalMiB = 8000, GpuTempC = 55, GpuPowerW = 120, GpuFan = 40, GpuFanUnit = "%", GpuSource = "HWiNFO"
        };
        var ab = new SlateHUDHelper.LhmTelemetryResult
        {
            Reachable = true, HasCpuTemp = true, CpuTempC = 65.0, CpuTempName = "CPU temperature", CpuSource = "Afterburner",
            HasGpu = true, GpuUsage = 70, GpuVramUsedMiB = 3000, GpuVramTotalMiB = 8000, GpuTempC = 62, GpuPowerW = 150, GpuFan = 50, GpuFanUnit = "%", GpuSource = "Afterburner"
        };
        var lhm = new SlateHUDHelper.LhmTelemetryResult
        {
            Reachable = true, HasCpuTemp = true, CpuTempC = 70.0, CpuTempName = "Core (Tctl/Tdie)", CpuSource = "LHM",
            HasCpuPower = true, CpuPowerW = 55.0, CpuPowerName = "CPU Package", CpuPowerSource = "LHM",
            HasGpu = true, GpuUsage = 80, GpuVramUsedMiB = 4000, GpuVramTotalMiB = 8000, GpuTempC = 68, GpuPowerW = 180, GpuFan = 60, GpuFanUnit = "%", GpuSource = "LHM"
        };

        var allThree = SlateHUDHelper.SelectAutoExternalTelemetry(hw, ab, lhm, true);
        Check(allThree.CpuSource == "HWiNFO" && allThree.GpuSource == "HWiNFO",
            "Auto priority did not prefer HWiNFO over Afterburner and LHM");

        var noHw = SlateHUDHelper.SelectAutoExternalTelemetry(new SlateHUDHelper.LhmTelemetryResult(), ab, lhm, true);
        Check(noHw.CpuSource == "Afterburner" && noHw.GpuSource == "Afterburner",
            "Auto priority did not fall back from HWiNFO to Afterburner");

        var abGpuOnly = new SlateHUDHelper.LhmTelemetryResult
        {
            Reachable = true, HasCpuTemp = false,
            HasGpu = true, GpuUsage = 70, GpuVramUsedMiB = 3000, GpuVramTotalMiB = 8000, GpuTempC = 62, GpuPowerW = 150, GpuFan = 50, GpuFanUnit = "%", GpuSource = "Afterburner"
        };
        var split = SlateHUDHelper.SelectAutoExternalTelemetry(new SlateHUDHelper.LhmTelemetryResult(), abGpuOnly, lhm, true);
        Check(split.CpuSource == "LHM" && split.GpuSource == "Afterburner" &&
            split.HasCpuPower && split.CpuPowerSource == "LHM" && Math.Abs(split.CpuPowerW - 55.0) < 0.01,
            "Auto priority per-metric fallback (LHM CPU + Afterburner GPU) failed");
    }

    static void TestNetworkAndBatteryHelpers(string scratch)
    {
        Check(SlateHUDHelper.ClassifyDnsServer("1.1.1.1") == "Cloudflare", "Cloudflare DNS classification failed");
        Check(SlateHUDHelper.ClassifyDnsServer("8.8.8.8") == "Google", "Google DNS classification failed");
        Check(SlateHUDHelper.ClassifyDnsServer("9.9.9.9") == "Quad9", "Quad9 DNS classification failed");
        Check(SlateHUDHelper.ClassifyDnsServer("94.140.14.14") == "AdGuard", "AdGuard DNS classification failed");
        Check(SlateHUDHelper.ClassifyDnsServer("127.0.0.1") == "Local DNS", "Local DNS classification failed");
        Check(SlateHUDHelper.ClassifyDnsServer("192.168.1.1") == "192.168.1.1", "Raw DNS IP fallback failed");

        bool dnsAuto, dnsV6;
        string dnsP, dnsS;
        Check(SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "auto" }, out dnsAuto, out dnsP, out dnsS, out dnsV6) && dnsAuto,
            "ParseDnsCommandArgs failed on setdns auto");
        Check(SlateHUDHelper.ParseDnsCommandArgs(new[] { "applydns", "dhcp" }, out dnsAuto, out dnsP, out dnsS, out dnsV6) && dnsAuto,
            "ParseDnsCommandArgs failed on applydns dhcp");
        Check(SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "1.1.1.1", "1.0.0.1" }, out dnsAuto, out dnsP, out dnsS, out dnsV6) &&
            !dnsAuto && !dnsV6 && dnsP == "1.1.1.1" && dnsS == "1.0.0.1",
            "ParseDnsCommandArgs failed on IPv4 pair");
        Check(SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "2606:4700:4700::1111" }, out dnsAuto, out dnsP, out dnsS, out dnsV6) &&
            !dnsAuto && dnsV6 && dnsP == "2606:4700:4700::1111" && dnsS == "",
            "ParseDnsCommandArgs failed on IPv6 single");
        Check(!SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "1.1.1.1", "2606:4700:4700::1111" }, out dnsAuto, out dnsP, out dnsS, out dnsV6),
            "ParseDnsCommandArgs accepted mixed IPv4/IPv6");
        Check(!SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "1.1.1.1 & calc" }, out dnsAuto, out dnsP, out dnsS, out dnsV6),
            "ParseDnsCommandArgs accepted injected command");
        Check(!SlateHUDHelper.ParseDnsCommandArgs(new[] { "setdns", "auto", "1.1.1.1" }, out dnsAuto, out dnsP, out dnsS, out dnsV6),
            "ParseDnsCommandArgs accepted extra arg with auto");

        Check(SlateHUDHelper.DetectVpnLabel("wg0", "WireGuard Tunnel", System.Net.NetworkInformation.NetworkInterfaceType.Unknown) == "WireGuard", "WireGuard detection failed");
        Check(SlateHUDHelper.DetectVpnLabel("Tailscale", "Tailscale Tunnel", System.Net.NetworkInformation.NetworkInterfaceType.Tunnel) == "Tailscale", "Tailscale detection failed");
        Check(SlateHUDHelper.DetectVpnLabel("CloudflareWARP", "Cloudflare WARP", System.Net.NetworkInformation.NetworkInterfaceType.Unknown) == "WARP", "WARP detection failed");
        Check(SlateHUDHelper.DetectVpnLabel("OpenVPN Data Channel", "TAP-Windows Adapter V9", System.Net.NetworkInformation.NetworkInterfaceType.Ethernet) == "OpenVPN", "OpenVPN detection failed");
        Check(SlateHUDHelper.DetectVpnLabel("Ethernet", "Intel(R) Ethernet Controller", System.Net.NetworkInformation.NetworkInterfaceType.Ethernet) == "", "Normal Ethernet misclassified as VPN");

        int h, w;
        SlateHUDHelper.ComputeBatteryHealth(50000, 45000, 0, out h, out w);
        Check(h == 90 && w == 10, "Battery health/wear calculation failed");
        SlateHUDHelper.ComputeBatteryHealth(50000, 52000, 0, out h, out w);
        Check(h == 100 && w == 0, "Battery health >100% was not clamped");
        SlateHUDHelper.ComputeBatteryHealth(100, 90, 0x40000000u, out h, out w);
        Check(h == -1 && w == -1, "Relative capacity battery was not rejected");
        SlateHUDHelper.ComputeBatteryHealth(0, 45000, 0, out h, out w);
        Check(h == -1 && w == -1, "Zero design capacity was not rejected");

        Check(SlateHUDHelper.FormatPowerModeName(new Guid("961cc777-2547-4f9d-8174-7d86181b8a7a"), true) == "Efficiency", "Overlay Efficiency format failed");
        Check(SlateHUDHelper.FormatPowerModeName(Guid.Empty, true) == "Balanced", "Overlay Balanced format failed");
        Check(SlateHUDHelper.FormatPowerModeName(new Guid("ded574b5-45a0-4f42-8737-46345c09c238"), true) == "Performance", "Overlay Performance format failed");
        Check(SlateHUDHelper.NextPowerMode("Efficiency") == "Balanced" &&
            SlateHUDHelper.NextPowerMode("Balanced") == "Performance" &&
            SlateHUDHelper.NextPowerMode("Performance") == "Efficiency",
            "NextPowerMode cycle failed");

        string memName = "Local\\SlateHUDHelper.Test8Slots." + Guid.NewGuid().ToString("N");
        try
        {
            SlateHUDHelper.EnsureSharedState(memName);
            Check(SlateHUDHelper.GetSharedSlotIndex("network.txt") == 5 &&
                SlateHUDHelper.GetSharedSlotIndex("battery.txt") == 6 &&
                SlateHUDHelper.GetSharedSlotIndex("usage.txt") == 7,
                "Shared memory slot indices incorrect");
            SlateHUDHelper.PublishSharedStream(memName, "network.txt", "VPN=1\nVPNNAME=WireGuard\nDNS=Cloudflare");
            SlateHUDHelper.PublishSharedStream(memName, "battery.txt", "PRESENT=1\nHEALTHPCT=92\nWEARPCT=8\nRATEMW=-14200\nPOWERMODE=Balanced");
            SlateHUDHelper.PublishSharedStream(memName, "usage.txt", "UPDATED=1000\nSESS_DISK_W=4096\nDAY_NET_RX=8192");
            string netRead = SlateHUDHelper.ReadSharedStream(memName, "network");
            string battRead = SlateHUDHelper.ReadSharedStream(memName, "battery");
            string usageRead = SlateHUDHelper.ReadSharedStream(memName, "usage");
            Check(netRead != null && netRead.Contains("VPNNAME=WireGuard"), "Network shared slot round-trip failed");
            Check(battRead != null && battRead.Contains("RATEMW=-14200"), "Battery shared slot round-trip failed");
            Check(usageRead != null && usageRead.Contains("SESS_DISK_W=4096") && usageRead.Contains("DAY_NET_RX=8192"),
                "Usage shared slot round-trip failed");
        }
        finally
        {
            SlateHUDHelper.CloseSharedState(memName);
        }
        CheckUsageTracker(scratch);
        Console.WriteLine("PASS: DNS/VPN classification, battery health/power mode helpers, 8-slot shared memory, and UsageTracker");
    }

    static void CheckUsageTracker(string scratch)
    {
        Check(SlateHUDHelper.CivilDayIndex("2024-03-01") - SlateHUDHelper.CivilDayIndex("2024-02-28") == 2,
            "CivilDayIndex failed leap year check");
        Check(SlateHUDHelper.CivilDayIndex("2026-01-01") - SlateHUDHelper.CivilDayIndex("2025-12-31") == 1,
            "CivilDayIndex failed year boundary check");

        string dir = Path.Combine(scratch, "usage-test-" + Guid.NewGuid().ToString("N"));
        string legacy = Path.Combine(dir, "legacy");
        Directory.CreateDirectory(dir);
        Directory.CreateDirectory(legacy);
        try
        {
            // Seed legacy v2.5.0 files for today and verify migration reconciles up to OS raw counters without double-counting.
            DateTime nowLocal = new DateTime(2026, 12, 19, 12, 0, 0);
            DateTime bootLocal = new DateTime(2026, 12, 19, 11, 0, 0);
            long nowUnix = 1797652800L;
            long bootUnix = nowUnix - 3600L;
            File.WriteAllText(Path.Combine(dir, "disk-usage.txt"), "DATE=2026-12-19\nREAD=1000\nWRITE=2000\n");
            File.WriteAllText(Path.Combine(dir, "net-usage.txt"), "DATE=2026-12-19\nRX=500\nTX=300\n");

            var tracker = new SlateHUDHelper.UsageTracker(dir, legacy, 4);
            var disk1 = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            disk1["C:"] = new long[] { 5000L, 10000L };
            disk1["D:"] = new long[] { 1000L, 0L };
            var net1 = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            net1["nic-1"] = new long[] { 4000L, 1000L };

            string s1 = tracker.Step(nowUnix, bootUnix, nowLocal, 100u, nowUnix - 3000L, disk1, net1, 1.0);
            Check(s1.Contains("DAY_DISK_R=6000") && s1.Contains("DAY_DISK_W=10000") &&
                s1.Contains("DAY_NET_RX=4000") && s1.Contains("DAY_NET_TX=1000") &&
                s1.Contains("SESS_DISK_W=0") && s1.Contains("DRIVES=C:5000,10000;D:1000,0"),
                "First migration did not reconcile today to OS totals cleanly: " + s1);

            // Skin refresh (same Rainmeter PID and start time) preserves session and accumulates exact deltas.
            var disk2 = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            disk2["C:"] = new long[] { 7000L, 14000L };
            disk2["D:"] = new long[] { 1500L, 500L };
            var net2 = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            net2["nic-1"] = new long[] { 6000L, 1500L };
            string s2 = tracker.Step(nowUnix + 2, bootUnix, nowLocal.AddSeconds(2), 100u, nowUnix - 3000L, disk2, net2, 2.0);
            Check(s2.Contains("SESS_DISK_W=4500") && s2.Contains("DAY_DISK_W=14500") &&
                s2.Contains("SESS_NET_RX=2000") && s2.Contains("DAY_NET_RX=6000") &&
                s2.Contains("DISK_RATE_W=2250"),
                "Delta accumulation or rate calculation failed: " + s2);

            // Reloading tracker from disk preserves session when Rainmeter PID matches, resets when PID changes.
            tracker.Flush(true);
            string diskCsv = File.ReadAllText(Path.Combine(dir, "disk-history.csv"));
            string netCsv = File.ReadAllText(Path.Combine(dir, "net-history.csv"));
            Check(diskCsv.StartsWith("Date,ReadBytes,WriteBytes,ReadGiB,WriteGiB\n", StringComparison.Ordinal) &&
                diskCsv.Contains("2026-12-19,8500,14500,0.000,0.000"),
                "Disk CSV header or GiB columns incorrect: " + diskCsv);
            Check(netCsv.StartsWith("Date,DownBytes,UpBytes,DownGiB,UpGiB\n", StringComparison.Ordinal) &&
                netCsv.Contains("2026-12-19,6000,1500,0.000,0.000"),
                "Net CSV header or GiB columns incorrect: " + netCsv);
            var reloaded = new SlateHUDHelper.UsageTracker(dir, legacy, 4);
            string s3 = reloaded.Step(nowUnix + 3, bootUnix, nowLocal.AddSeconds(3), 100u, nowUnix - 3000L, disk2, net2, 1.0);
            Check(s3.Contains("SESS_DISK_W=4500") && s3.Contains("SESS_NET_RX=2000"),
                "Reloaded tracker lost session across helper restart with same Rainmeter PID: " + s3);

            string s4 = reloaded.Step(nowUnix + 4, bootUnix, nowLocal.AddSeconds(4), 200u, nowUnix + 4, disk2, net2, 1.0);
            Check(s4.Contains("SESS_DISK_W=0") && s4.Contains("DAY_DISK_W=14500") &&
                s4.Contains("SESS_NET_RX=0") && s4.Contains("DAY_NET_RX=6000"),
                "New Rainmeter PID did not reset session while preserving daily totals: " + s4);

            // Counter rollback re-baselines without corrupting totals.
            var diskRollback = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            diskRollback["C:"] = new long[] { 100L, 200L };
            diskRollback["D:"] = new long[] { 1500L, 500L };
            string s5 = reloaded.Step(nowUnix + 5, bootUnix, nowLocal.AddSeconds(5), 200u, nowUnix + 4, diskRollback, net2, 1.0);
            Check(s5.Contains("DAY_DISK_W=14500"), "Counter rollback corrupted daily write total: " + s5);

            // Sanity cap ignores impossible single-poll jump.
            var diskSpike = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            diskSpike["C:"] = new long[] { 100L, 200L + 50L * 1024L * 1024L * 1024L };
            diskSpike["D:"] = new long[] { 1500L, 500L };
            string s6 = reloaded.Step(nowUnix + 6, bootUnix, nowLocal.AddSeconds(6), 200u, nowUnix + 4, diskSpike, net2, 1.0);
            Check(s6.Contains("DAY_DISK_W=14500"), "Sanity cap allowed impossible single-second disk spike: " + s6);

            // Reset session leaves daily intact; reset daily zeroes both while preserving past days.
            reloaded.Reset("disk", "session", nowUnix + 7, nowLocal.AddSeconds(7));
            string s7 = reloaded.BuildSnapshot(nowUnix + 7);
            Check(s7.Contains("SESS_DISK_W=0") && s7.Contains("DAY_DISK_W=14500"),
                "Reset disk session affected daily total: " + s7);

            // Day rollover at 4 AM moves previous day into history sums.
            DateTime nextDay = new DateTime(2026, 12, 20, 4, 0, 1);
            long nextUnix = nowUnix + 16 * 3600L;
            string s8 = reloaded.Step(nextUnix, bootUnix, nextDay, 200u, nowUnix + 4, diskSpike, net2, 1.0);
            Check(s8.Contains("DATE=2026-12-20") && s8.Contains("DAY_DISK_W=0") &&
                s8.Contains("HIST_DISK_7W=14500") && s8.Contains("HIST_NET_7RX=6000"),
                "Day rollover did not commit previous day to 7-day history sums: " + s8);

            // Reboot on the new day captures boot-window bytes in today's total.
            long newBootUnix = nextUnix + 30L;
            var diskBoot = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            diskBoot["C:"] = new long[] { 300L, 700L };
            string s9 = reloaded.Step(nextUnix + 60L, newBootUnix, nextDay.AddSeconds(60), 300u, nextUnix + 60L, diskBoot, net2, 1.0);
            Check(s9.Contains("DAY_DISK_W=700") && s9.Contains("HIST_DISK_7W=14500") && s9.Contains("SESS_DISK_W=0"),
                "Reboot did not capture boot-window bytes cleanly: " + s9);

            reloaded.Reset("disk", "daily", nextUnix + 61L, nextDay.AddSeconds(61));
            string s10 = reloaded.BuildSnapshot(nextUnix + 61L);
            Check(s10.Contains("DAY_DISK_W=0") && s10.Contains("HIST_DISK_7W=14500"),
                "Reset disk daily erased previous day history: " + s10);

            // Live non-elevated OS counter smoke check.
            Dictionary<string, long[]> liveDisk = SlateHUDHelper.ReadDiskVolumeCounters();
            Dictionary<string, long[]> liveNet = SlateHUDHelper.ReadPhysicalNetworkCounters();
            Check(liveDisk != null && liveNet != null, "Live counter readers returned null");

            // bootDay != today on first migration must not drag yesterday's boot bytes into today.
            string dir2 = Path.Combine(dir, "prevboot");
            Directory.CreateDirectory(dir2);
            File.WriteAllText(Path.Combine(dir2, "disk-usage.txt"), "DATE=2026-12-19\nREAD=111\nWRITE=222\n");
            var t2 = new SlateHUDHelper.UsageTracker(dir2, dir2, 4);
            string sb = t2.Step(nowUnix, nowUnix - 12 * 3600L, nowLocal, 50u, nowUnix - 100L, disk1, net1, 1.0);
            Check(sb.Contains("DAY_DISK_R=111") && sb.Contains("DAY_DISK_W=222"),
                "Pre-rollover boot dragged prior-day raw bytes into today on migration: " + sb);

            // deferFlush publishes initial snapshot without synchronous disk writes until FlushPendingIfNeeded().
            string dir3 = Path.Combine(dir, "deferred");
            Directory.CreateDirectory(dir3);
            var t3 = new SlateHUDHelper.UsageTracker(dir3, dir3, 4);
            string sd = t3.Step(nowUnix, bootUnix, nowLocal, 100u, nowUnix - 3000L, disk1, net1, 1.0, true);
            Check(sd.Contains("DAY_DISK_W=10000") && t3.HasPendingFlush && !File.Exists(Path.Combine(dir3, "usage-state.txt")),
                "deferFlush wrote usage-state.txt synchronously or missed pending flag");
            t3.FlushPendingIfNeeded();
            Check(!t3.HasPendingFlush && File.Exists(Path.Combine(dir3, "usage-state.txt")),
                "FlushPendingIfNeeded did not persist deferred usage state");

            // Unified INI config cache reads all settings and invalidates on UserSettings.inc change.
            string cfgDir = Path.Combine(dir, "cfg");
            Directory.CreateDirectory(cfgDir);
            File.WriteAllText(Path.Combine(cfgDir, "Variables.inc"), "[Variables]\nDailyResetHour=4\nLayoutMoveOnMaximized=0\nSysLhmEnabled=0\n");
            File.WriteAllText(Path.Combine(cfgDir, "UserSettings.inc"), "[Variables]\nDailyResetHour=6\nLayoutMoveOnMaximized=1\nSysLhmEnabled=1\n");
            SlateHUDHelper.ResetConfigCacheForTest();
            bool cfgChanged;
            var tc1 = SlateHUDHelper.GetTelemetryConfig(cfgDir, out cfgChanged);
            Check(!cfgChanged && tc1.ExternalEnabled && SlateHUDHelper.GetDailyResetHour(cfgDir) == 6 &&
                SlateHUDHelper.GetLayoutMoveOnMaximized(cfgDir),
                "Unified INI config cache did not read initial merged settings");
            File.WriteAllText(Path.Combine(cfgDir, "UserSettings.inc"), "[Variables]\nDailyResetHour=3\nLayoutMoveOnMaximized=0\nSysLhmEnabled=0\nSysSensorProvider=nvml\n");
            var tc2 = SlateHUDHelper.GetTelemetryConfig(cfgDir, out cfgChanged);
            Check(cfgChanged && !tc2.ExternalEnabled && tc2.Provider == "nvml" &&
                SlateHUDHelper.GetDailyResetHour(cfgDir) == 3 && !SlateHUDHelper.GetLayoutMoveOnMaximized(cfgDir),
                "Unified INI config cache did not invalidate on UserSettings.inc update");

            // Fast SHM telemetry helper must return cleanly without invoking LHM HTTP/WMI.
            var fastOutcome = SlateHUDHelper.TryReadFastExternalTelemetry(
                new SlateHUDHelper.TelemetryConfig { Provider = "lhm", ExternalEnabled = true }, true, nowUnix);
            Check(!fastOutcome.LhmTried, "TryReadFastExternalTelemetry unexpectedly invoked LHM");
        }
        finally
        {
            try { Directory.Delete(dir, true); } catch { }
        }
    }
}
