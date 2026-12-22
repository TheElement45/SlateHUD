// SlateHUDHelper - one small background helper for the SlateHUD Rainmeter suite.
//
//   SlateHUDHelper.exe ensure      start the daemon if it is not running, then exit (called by skins)
//   SlateHUDHelper.exe daemon      long-running: writes Cache\media.txt (+ cover) and Cache\gpu.txt
//   SlateHUDHelper.exe initnotes   create missing personal Notes files without changing existing data
//   SlateHUDHelper.exe playpause | next | prev | seek <percent>     one-shot media controls
//
// The daemon exits by itself when Rainmeter is no longer running.
// Written in C# 5 so it can be built with the csc.exe that ships with Windows.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Microsoft.Win32;

partial class SlateHUDHelper
{
    const string MutexName = "Local\\SlateHUDHelper.Daemon";
    internal const string SharedMemoryName = "Local\\SlateHUDHelper.SharedState";
    internal const string PluginActiveEventName = "Local\\SlateHUDHelper.PluginActive.v3";
    internal const string PipeName = "SlateHUDHelper.Pipe";
    internal static readonly UTF8Encoding Utf8NoBom = new UTF8Encoding(false);
    static readonly uint sharedWriterGen = CreateWriterGeneration();

    static uint CreateWriterGeneration()
    {
        uint g = (uint)(Environment.TickCount ^ Process.GetCurrentProcess().Id);
        return g == 0u ? 1u : g;
    }

    const uint SharedMagic = 0x53485544u; // "SHUD"
    const uint SharedVersion = 3u;
    const int SharedSlotCount = 8;
    const int SharedHeaderBytes = 64;
    const int SharedSlotStride = 8192;
    const int SharedMaxPayloadBytes = 8176;
    const int SharedTotalBytes = 73728;

    internal static readonly string[] LiveSnapshotFiles = new[] { "media.txt", "media-health.txt", "gpu.txt", "monitors.txt", "helper-health.txt", "network.txt", "battery.txt", "usage.txt" };
    static string BaseDir = AppDomain.CurrentDomain.BaseDirectory;
    internal static string CacheDir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Cache");
    internal static string CoverCacheDir = ResolveCoverCacheDir();
    internal static string SnapshotCacheDir = ResolveSnapshotCacheDir();
    internal static string SharedMemoryTarget = SharedMemoryName;
    internal static Func<bool> NativePluginActiveProbe = DefaultIsNativePluginActive;
    static int cleanedDiskSnapshots = 0;
    static volatile bool mediaNeeded = true;
    internal static volatile bool isDaemonProcess = false;
    static bool gpuNeeded = true;
    static bool netNeeded = true;
    static bool disksNeeded = true;
    static bool battNeeded = true;
    internal static volatile bool batteryDirty = false;
    internal static volatile bool networkDirty = true;
    internal static readonly object usageLock = new object();
    internal static UsageTracker activeUsageTracker = null;
    static string usageStreamPath = null;

    static int Main(string[] args)
    {
        string cmd = args.Length > 0 ? args[0].ToLowerInvariant() : "ensure";
        try
        {
            if (cmd == "initnotes")
            {
                InitializeNotes(Path.GetFullPath(Path.Combine(BaseDir, "..", "Notes")));
                Console.Write("READY");
                return 0;
            }
            if (cmd == "launchgame")
            {
                Console.OutputEncoding = Utf8NoBom;
                string message;
                int code = LaunchCatalogGame(args, BaseDir, out message);
                if (!string.IsNullOrEmpty(message)) Console.Write(message);
                return code;
            }
            if (cmd == "applydns")
            {
                bool isAuto, isIpv6;
                string primaryIp, secondaryIp, err;
                if (!ParseDnsCommandArgs(args, out isAuto, out primaryIp, out secondaryIp, out isIpv6))
                {
                    Console.Write("MEDIA:ERROR Invalid DNS arguments");
                    return 1;
                }
                if (!ApplyDnsDirect(isAuto, primaryIp, secondaryIp, isIpv6, out err))
                {
                    Console.Write("MEDIA:ERROR " + err);
                    return 1;
                }
                return 0;
            }
            if (cmd == "ensure") return Ensure();
            if (cmd == "daemon") return Daemon();
            if (cmd == "status") { Console.Write(Status().GetAwaiter().GetResult()); return 0; }   // debug: print once
            return Control(args).GetAwaiter().GetResult();
        }
        catch (Exception ex)
        {
            if (cmd == "status") Console.Write("ERROR: " + ex);
            if (cmd == "initnotes") { Console.Write("ERROR"); return 1; }
            if (cmd == "launchgame") { Console.Write("GAMEHUB:FAILED " + ex.Message); return 1; }
            if (cmd != "ensure" && cmd != "daemon" && cmd != "status")
            {
                Console.Write("MEDIA:ERROR " + ex.Message);
                return 1;
            }
        }
        return 0;
    }

    static void InitializeNotes(string notesDir)
    {
        Directory.CreateDirectory(Path.Combine(notesDir, "Data"));
        CreateNotesFile(Path.Combine(notesDir, "Settings.inc"), "[Variables]\r\nCurrentPage=1\r\n");
        for (int page = 1; page <= 3; page++)
        {
            var text = new StringBuilder("[Variables]\r\nPageTitle=Page " + page + "\r\n");
            for (int row = 1; row <= 5; row++)
                text.Append("Note" + row + "=\r\nStatus" + row + "=0\r\n");
            CreateNotesFile(Path.Combine(notesDir, "Data", "Page" + page + ".inc"), text.ToString());
        }
    }

    static void CreateNotesFile(string path, string text)
    {
        if (File.Exists(path)) return;
        FileStream file;
        try { file = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None); }
        catch (IOException) { if (File.Exists(path)) return; throw; }
        using (file)
        using (var writer = new StreamWriter(file, new UTF8Encoding(true))) writer.Write(text);
    }

    internal static void EnsureUserSettings(string resourcesDir)
    {
        if (string.IsNullOrEmpty(resourcesDir)) return;
        Directory.CreateDirectory(resourcesDir);
        CreateNotesFile(Path.Combine(resourcesDir, "UserSettings.inc"),
            "; Local user overrides (git-ignored). Values written here override Variables.inc.\r\n[Variables]\r\n");
    }

    // ------------------------------------------------------------------ ensure
    static int Ensure()
    {
        Mutex existing;
        if (Mutex.TryOpenExisting(MutexName, out existing)) { existing.Dispose(); return 0; }

        // Start the daemon detached so it survives skin refreshes / unloads.
        // Daemon() owns UserSettings, accent, and plugin sync after acquiring the mutex.
        var psi = new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName, "daemon");
        psi.CreateNoWindow = true;
        psi.UseShellExecute = false;
        psi.WindowStyle = ProcessWindowStyle.Hidden;
        using (Process p = Process.Start(psi)) { }
        return 0;
    }

    // ------------------------------------------------------------------ daemon
    static int Daemon()
    {
        bool createdNew;
        using (var mutex = new Mutex(true, MutexName, out createdNew))
        {
            if (!createdNew) return 0;
            isDaemonProcess = true;
            Directory.CreateDirectory(CacheDir);
            CoverCacheDir = ResolveCoverCacheDir();
            SnapshotCacheDir = ResolveSnapshotCacheDir();
            try { EnsureSharedState(SharedMemoryName); SeedSharedStateFromDisk(SnapshotCacheDir, CacheDir, SharedMemoryName); } catch { }
            usageStreamPath = Path.Combine(SnapshotCacheDir, "usage.txt");
            bool healthPublishedAtStartup = false;
            try
            {
                healthPublishedAtStartup = WriteFast(Path.Combine(SnapshotCacheDir, "helper-health.txt"),
                    "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture));
            }
            catch { }
            try { EnsureUserSettings(BaseDir); } catch { }
            bool accentExisted = false;
            try
            {
                accentExisted = File.Exists(Path.Combine(CacheDir, "WindowsAccent.inc"));
                if (!accentExisted) SyncWindowsAccent(CacheDir, false);
            }
            catch { }
            object pluginMetaLock = new object();
            DateTime startupPluginStamp = DateTime.MinValue;
            long startupPluginLen = -1;
            bool startupPluginSynced = false;
            Task startupMaintenanceTask = Task.Run(() =>
            {
                try
                {
                    string cacheFull = Path.GetFullPath(CacheDir).TrimEnd('\\', '/');
                    string coverFull = Path.GetFullPath(CoverCacheDir).TrimEnd('\\', '/');
                    if (!string.Equals(coverFull, cacheFull, StringComparison.OrdinalIgnoreCase))
                    {
                        var oldCovers = Directory.GetFiles(CacheDir, "cover_*.png");
                        for (int i = 0; i < oldCovers.Length; i++)
                        {
                            try { File.Delete(oldCovers[i]); } catch { }
                        }
                    }
                }
                catch { }
                if (!PathsEqual(SnapshotCacheDir, CacheDir)) CleanupSnapshotFilesInDir(CacheDir);
                if (accentExisted)
                {
                    try { SyncWindowsAccent(CacheDir, false); } catch { }
                }
                try
                {
                    DateTime stamp = DateTime.MinValue;
                    long len = -1;
                    string srcDll = Path.Combine(BaseDir, "Plugins", "SlateHUD.dll");
                    if (File.Exists(srcDll))
                    {
                        var fi = new FileInfo(srcDll);
                        stamp = fi.LastWriteTimeUtc;
                        len = fi.Length;
                    }
                    bool synced = SyncRainmeterPluginWithResult(BaseDir);
                    lock (pluginMetaLock)
                    {
                        startupPluginStamp = stamp;
                        startupPluginLen = len;
                        startupPluginSynced = synced;
                    }
                }
                catch { }
            });
            UserPreferenceChangedEventHandler prefHandler = delegate { accentDirty = true; };
            PowerModeChangedEventHandler powerHandler = delegate { InvalidateBatteryCache(); batteryDirty = true; };
            NetworkAddressChangedEventHandler netAddrHandler = delegate { networkDirty = true; };
            NetworkAvailabilityChangedEventHandler netAvailHandler = delegate { networkDirty = true; };
            try { SystemEvents.UserPreferenceChanged += prefHandler; } catch { }
            try { SystemEvents.PowerModeChanged += powerHandler; } catch { }
            try { NetworkChange.NetworkAddressChanged += netAddrHandler; } catch { }
            try { NetworkChange.NetworkAvailabilityChanged += netAvailHandler; } catch { }
            try
            {
                // Run all three loops concurrently so tick-0 display/GPU/usage probes
                // do not delay SMTC startup or named-pipe availability.
                Task.WhenAny(
                    Task.Run(() => DaemonLoop(healthPublishedAtStartup)),
                    Task.Run(() => MediaLoop()),
                    Task.Run(() => PipeServerLoop())).GetAwaiter().GetResult().GetAwaiter().GetResult();
            }
            finally
            {
                try { startupMaintenanceTask.Wait(2000); } catch { }
                try
                {
                    bool syncedSnap;
                    DateTime stampSnap;
                    long lenSnap;
                    lock (pluginMetaLock)
                    {
                        syncedSnap = startupPluginSynced;
                        stampSnap = startupPluginStamp;
                        lenSnap = startupPluginLen;
                    }
                    string srcDll = Path.Combine(BaseDir, "Plugins", "SlateHUD.dll");
                    bool sourceUnchanged = syncedSnap && File.Exists(srcDll);
                    if (sourceUnchanged)
                    {
                        var fi = new FileInfo(srcDll);
                        sourceUnchanged = fi.LastWriteTimeUtc == stampSnap && fi.Length == lenSnap;
                    }
                    if (!sourceUnchanged) SyncRainmeterPlugin(BaseDir);
                }
                catch { }
                try { SystemEvents.UserPreferenceChanged -= prefHandler; } catch { }
                try { SystemEvents.PowerModeChanged -= powerHandler; } catch { }
                try { NetworkChange.NetworkAddressChanged -= netAddrHandler; } catch { }
                try { NetworkChange.NetworkAvailabilityChanged -= netAvailHandler; } catch { }
            }
            GC.KeepAlive(mutex);
        }
        return 0;
    }

    static Process rainmeterProc = null;
    static uint rainmeterPid = 0u;
    static long rainmeterStartUnix = 0L;

    static void ResetRainmeterProc()
    {
        if (rainmeterProc != null)
        {
            try { rainmeterProc.Dispose(); } catch { }
            rainmeterProc = null;
        }
        rainmeterPid = 0u;
        rainmeterStartUnix = 0L;
    }

    static bool IsRainmeterRunning()
    {
        if (rainmeterProc != null)
        {
            try
            {
                if (!rainmeterProc.HasExited) return true;
                ResetRainmeterProc();
            }
            catch
            {
                ResetRainmeterProc();
            }
        }
        var procs = Process.GetProcessesByName("Rainmeter");
        if (procs.Length > 0)
        {
            rainmeterProc = procs[0];
            try { rainmeterPid = (uint)rainmeterProc.Id; } catch { rainmeterPid = 0u; }
            try { rainmeterStartUnix = UnixSeconds(new DateTimeOffset(rainmeterProc.StartTime.ToUniversalTime(), TimeSpan.Zero)); } catch { rainmeterStartUnix = 0L; }
            for (int i = 1; i < procs.Length; i++) procs[i].Dispose();
            return true;
        }
        return false;
    }

    internal static uint GetActiveRainmeterPid()
    {
        if (rainmeterProc != null)
        {
            try
            {
                if (!rainmeterProc.HasExited) return rainmeterPid;
                ResetRainmeterProc();
            }
            catch
            {
                ResetRainmeterProc();
            }
        }
        return IsRainmeterRunning() ? rainmeterPid : 0u;
    }

    internal static void GetActiveRainmeterInfo(out uint pid, out long startUnix)
    {
        pid = GetActiveRainmeterPid();
        startUnix = pid != 0u ? rainmeterStartUnix : 0L;
    }

    // Keep freshness timestamps without replacing unchanged files on every poll.
    // Commit the cache only after a successful write so failures retry next poll.
    internal sealed class SnapshotPublisher
    {
        string lastBody;
        long lastPublished;
        internal bool Publish(string path, string body, long now, int heartbeatSeconds)
        {
            if (body == lastBody && now >= lastPublished &&
                now - lastPublished < heartbeatSeconds &&
                (ShouldSkipDiskForStream(path) || File.Exists(path))) return true;
            if (!WriteFast(path, "UPDATED=" + now.ToString(CultureInfo.InvariantCulture) + "\n" + body)) return false;
            lastBody = body;
            lastPublished = now;
            return true;
        }
    }

    static async Task DaemonLoop(bool healthPublishedAtStartup)
    {
        int tick = 0, rainmeterMisses = 0;
        bool nvmlOk = false;
        bool nvmlPausedForBattery = false;
        var displayPublisher = new SnapshotPublisher();
        var networkPublisher = new SnapshotPublisher();
        var batteryPublisher = new SnapshotPublisher();
        DateTime nextGpuRetry = DateTime.MinValue;
        DateTime nextLhmRetry = DateTime.MinValue;
        DateTime nextBatteryProbe = DateTime.MinValue;
        Task<ExternalPollOutcome> extPollTask = null;
        ExternalPollOutcome cachedExtOutcome = default(ExternalPollOutcome);
        cachedExtOutcome.Telemetry = EmptyTelemetryResult();
        bool batteryPresent = true;
        string suitePath = Path.GetFullPath(Path.Combine(BaseDir, "..")) + Path.DirectorySeparatorChar;
        string monitorsPath = Path.Combine(SnapshotCacheDir, "monitors.txt");
        string gpuPath = Path.Combine(SnapshotCacheDir, "gpu.txt");
        string networkPath = Path.Combine(SnapshotCacheDir, "network.txt");
        string batteryPath = Path.Combine(SnapshotCacheDir, "battery.txt");
        string healthPath = Path.Combine(SnapshotCacheDir, "helper-health.txt");
        usageStreamPath = Path.Combine(SnapshotCacheDir, "usage.txt");
        var usageTracker = new UsageTracker(SnapshotCacheDir, CacheDir, GetDailyResetHour(BaseDir));
        lock (usageLock)
        {
            activeUsageTracker = usageTracker;
        }
        long lastUsageStamp = Stopwatch.GetTimestamp();

        try
        {
        while (true)
        {
            long startTicks = Stopwatch.GetTimestamp();
            // Quit when Rainmeter is gone (checked every 5 ticks, must be missing twice in a row).
            if (tick % 5 == 0)
            {
                if (!IsRainmeterRunning()) rainmeterMisses++; else rainmeterMisses = 0;
                if (rainmeterMisses >= 2) return;
            }

            string state = null;
            try
            {
                uint pid = rainmeterMisses > 0 ? 0u : GetActiveRainmeterPid();
                state = DisplayProbe.Snapshot(UnixSeconds(DateTimeOffset.UtcNow), pid, suitePath, GetLayoutMoveOnMaximized(BaseDir));
                if (state != null)
                {
                    int nl = state.IndexOf('\n');
                    displayPublisher.Publish(monitorsPath,
                        nl >= 0 ? state.Substring(nl + 1) : state, UnixSeconds(DateTimeOffset.UtcNow), 2);
                }
            }
            catch { /* Leave the previous snapshot for stale-data handling. */ }

            bool prevMediaNeeded = mediaNeeded;
            mediaNeeded = ConsumerNeeded(state, "Root");
            if (mediaNeeded && !prevMediaNeeded) SignalMediaWake(MediaWakeName);
            netNeeded = ConsumerNeeded(state, "Network");
            disksNeeded = ConsumerNeeded(state, "Disks");
            battNeeded = ConsumerNeeded(state, "Battery");
            bool needed = ConsumerNeeded(state, "System");
            if (needed != gpuNeeded)
            {
                gpuNeeded = needed;
                nextGpuRetry = DateTime.MinValue;
                nextLhmRetry = DateTime.MinValue;
                ResetExternalTelemetryBackoff();
                if (!needed) { GpuFailed(); nvmlOk = false; }
            }

            if (tick == 0)
            {
                // Run independent tick-0 probes concurrently so a slow NVML init does
                // not block Network, Battery, or initial Usage snapshots.
                uint initRmPid; long initRmStart;
                GetActiveRainmeterInfo(out initRmPid, out initRmStart);
                System.Net.NetworkInformation.NetworkInterface[] sharedNics = null;
                try { sharedNics = System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces(); } catch { }

                var tick0Tasks = new System.Collections.Generic.List<Task>(4);

                tick0Tasks.Add(Task.Run(() =>
                {
                    try
                    {
                        bool needFlush = false;
                        string initUsage;
                        lock (usageLock)
                        {
                            initUsage = PollUsageSnapshot(usageTracker, initRmPid, initRmStart, 1.0, sharedNics, true);
                            needFlush = usageTracker.HasPendingFlush;
                        }
                        if (!string.IsNullOrEmpty(initUsage)) WriteFast(usageStreamPath, initUsage);
                        lastUsageStamp = Stopwatch.GetTimestamp();
                        if (needFlush)
                        {
                            Task.Run(() =>
                            {
                                lock (usageLock)
                                {
                                    try { usageTracker.FlushPendingIfNeeded(); } catch { }
                                }
                            });
                        }
                    }
                    catch { }
                }));

                if (gpuNeeded)
                {
                    tick0Tasks.Add(Task.Run(() =>
                    {
                        bool cfgChanged;
                        TelemetryConfig cfg = GetTelemetryConfig(BaseDir, out cfgChanged);
                        string gpu = UnavailableGpu;
                        bool pauseNvml = ShouldPauseNvmlForBattery(cfg, IsRunningOnBattery());
                        nvmlPausedForBattery = pauseNvml;
                        if (!pauseNvml && (cfg.Provider == "auto" || cfg.Provider == "nvml"))
                        {
                            nvmlOk = NvmlInit();
                            nextGpuRetry = DateTime.UtcNow.AddSeconds(30);
                            gpu = nvmlOk ? ReadGpu() : UnavailableGpu;
                            if (gpu == UnavailableGpu) nvmlOk = false;
                        }

                        string cpuTempLine = null;
                        string cpuPowerLine = null;
                        string extGpuLine = null;
                        if (cfg.ExternalEnabled && cfg.Provider != "nvml")
                        {
                            bool needExternalGpu = (cfg.Provider != "auto") || (!pauseNvml && gpu == UnavailableGpu);
                            long pollNow = UnixSeconds(DateTimeOffset.UtcNow);
                            if (cfg.Provider == "auto" || cfg.Provider == "hwinfo" || cfg.Provider == "afterburner")
                            {
                                cachedExtOutcome = TryReadFastExternalTelemetry(cfg, needExternalGpu, pollNow);
                                cpuTempLine = cachedExtOutcome.Telemetry.HasCpuTemp ? CpuTempLine(cachedExtOutcome.Telemetry) : null;
                                cpuPowerLine = cachedExtOutcome.Telemetry.HasCpuPower ? CpuPowerLine(cachedExtOutcome.Telemetry) : null;
                                extGpuLine = cachedExtOutcome.Telemetry.HasGpu ? ExtGpuLine(cachedExtOutcome.Telemetry) : null;
                            }
                            bool satisfiedFast = (cfg.Provider == "hwinfo" || cfg.Provider == "afterburner") ||
                                (cachedExtOutcome.Telemetry.HasCpuTemp && cachedExtOutcome.Telemetry.HasCpuPower &&
                                 (!needExternalGpu || cachedExtOutcome.Telemetry.HasGpu));
                            if (!satisfiedFast)
                            {
                                bool allowLhmNow = DateTime.UtcNow >= nextLhmRetry;
                                extPollTask = Task.Run(() => ReadExternalTelemetryAsync(cfg, needExternalGpu, allowLhmNow, pollNow));
                            }
                        }

                        string gpuPausedReason = (pauseNvml && (cfg.Provider == "auto" || cfg.Provider == "nvml")) ? "battery" : null;
                        WriteFast(gpuPath,
                            GpuSnapshot(gpu, DateTimeOffset.UtcNow, ReadPageFile(), cpuTempLine, extGpuLine, cpuPowerLine, gpuPausedReason));
                    }));
                }

                if (netNeeded)
                {
                    tick0Tasks.Add(Task.Run(() =>
                    {
                        try
                        {
                            networkDirty = false;
                            string netBody = ReadNetworkSnapshotBody(sharedNics);
                            if (!string.IsNullOrEmpty(netBody))
                                networkPublisher.Publish(networkPath, netBody,
                                    UnixSeconds(DateTimeOffset.UtcNow), 9);
                        }
                        catch { }
                    }));
                }

                if (battNeeded)
                {
                    tick0Tasks.Add(Task.Run(() =>
                    {
                        try
                        {
                            batteryDirty = false;
                            bool localPresent;
                            string battBody = ReadBatterySnapshotBody(out localPresent);
                            batteryPresent = localPresent;
                            if (!localPresent) nextBatteryProbe = DateTime.UtcNow.AddSeconds(30);
                            if (!string.IsNullOrEmpty(battBody))
                                batteryPublisher.Publish(batteryPath, battBody,
                                    UnixSeconds(DateTimeOffset.UtcNow), 7);
                        }
                        catch { }
                    }));
                }

                await Task.WhenAll(tick0Tasks.ToArray());
            }

            // --- gpu / LHM telemetry (every 2nd tick) ---
            if (tick > 0 && gpuNeeded && tick % 2 == 0)
            {
                bool cfgChanged;
                TelemetryConfig cfg = GetTelemetryConfig(BaseDir, out cfgChanged);
                if (cfgChanged)
                {
                    nextGpuRetry = DateTime.MinValue;
                    nextLhmRetry = DateTime.MinValue;
                    nvmlMissing = false;
                    ResetExternalTelemetryBackoff();
                }

                string gpu = UnavailableGpu;
                bool pauseNvml = ShouldPauseNvmlForBattery(cfg, IsRunningOnBattery());
                if (pauseNvml != nvmlPausedForBattery)
                {
                    nvmlPausedForBattery = pauseNvml;
                    if (!pauseNvml) nextGpuRetry = DateTime.MinValue;
                }
                if (pauseNvml)
                {
                    if (nvmlOk) { GpuFailed(); nvmlOk = false; }
                }
                else if (cfg.Provider == "auto" || cfg.Provider == "nvml")
                {
                    if (!nvmlOk && DateTime.UtcNow >= nextGpuRetry)
                    {
                        nvmlOk = NvmlInit();
                        nextGpuRetry = DateTime.UtcNow.AddSeconds(30);
                    }
                    gpu = nvmlOk ? ReadGpu() : UnavailableGpu;
                    if (gpu == UnavailableGpu) nvmlOk = false;
                }
                else if (nvmlOk)
                {
                    GpuFailed();
                    nvmlOk = false;
                }

                string cpuTempLine = null;
                string cpuPowerLine = null;
                string extGpuLine = null;
                if (cfg.ExternalEnabled && cfg.Provider != "nvml")
                {
                    if (extPollTask != null && extPollTask.IsCompleted)
                    {
                        try
                        {
                            cachedExtOutcome = extPollTask.GetAwaiter().GetResult();
                            if (cachedExtOutcome.LhmTried && !cachedExtOutcome.LhmReachable)
                                nextLhmRetry = DateTime.UtcNow.AddSeconds(30);
                        }
                        catch { }
                        extPollTask = null;
                    }
                    if (extPollTask == null)
                    {
                        bool needExternalGpu = (cfg.Provider != "auto") || (!pauseNvml && gpu == UnavailableGpu);
                        bool allowLhmNow = DateTime.UtcNow >= nextLhmRetry;
                        long pollNow = UnixSeconds(DateTimeOffset.UtcNow);
                        extPollTask = Task.Run(() => ReadExternalTelemetryAsync(cfg, needExternalGpu, allowLhmNow, pollNow));
                    }
                    cpuTempLine = cachedExtOutcome.Telemetry.HasCpuTemp ? CpuTempLine(cachedExtOutcome.Telemetry) : null;
                    cpuPowerLine = cachedExtOutcome.Telemetry.HasCpuPower ? CpuPowerLine(cachedExtOutcome.Telemetry) : null;
                    extGpuLine = cachedExtOutcome.Telemetry.HasGpu ? ExtGpuLine(cachedExtOutcome.Telemetry) : null;
                }
                else
                {
                    if (extPollTask != null && extPollTask.IsCompleted) extPollTask = null;
                    cachedExtOutcome.Telemetry = EmptyTelemetryResult();
                }

                string gpuPausedReason = (pauseNvml && (cfg.Provider == "auto" || cfg.Provider == "nvml")) ? "battery" : null;

                // A timestamp is published even for unchanged values. Consumers can
                // distinguish a genuine idle GPU from a stopped or stalled helper.
                WriteFast(gpuPath,
                    GpuSnapshot(gpu, DateTimeOffset.UtcNow, ReadPageFile(), cpuTempLine, extGpuLine, cpuPowerLine, gpuPausedReason));
            }

            // --- network VPN/DNS snapshot (event-driven + 10s fallback) ---
            if (tick > 0 && netNeeded && (networkDirty || tick % 10 == 0))
            {
                try
                {
                    networkDirty = false;
                    string netBody = ReadNetworkSnapshotBody();
                    if (!string.IsNullOrEmpty(netBody))
                        networkPublisher.Publish(networkPath, netBody,
                            UnixSeconds(DateTimeOffset.UtcNow), 9);
                }
                catch { }
            }

            // --- battery health, wattage & power mode snapshot (every 8th tick, or 30s when no battery) ---
            if (tick > 0 && battNeeded && (batteryDirty || (tick % 8 == 0 && (batteryPresent || DateTime.UtcNow >= nextBatteryProbe))))
            {
                try
                {
                    batteryDirty = false;
                    string battBody = ReadBatterySnapshotBody(out batteryPresent);
                    if (!batteryPresent) nextBatteryProbe = DateTime.UtcNow.AddSeconds(30);
                    if (!string.IsNullOrEmpty(battBody))
                        batteryPublisher.Publish(batteryPath, battBody,
                            UnixSeconds(DateTimeOffset.UtcNow), 7);
                }
                catch { }
            }

            // --- cumulative disk/network usage snapshot (1s when Disks/Network loaded, 10s otherwise) ---
            if (tick > 0 && (disksNeeded || netNeeded || tick % 10 == 0))
            {
                try
                {
                    long nowStamp = Stopwatch.GetTimestamp();
                    double elapsedSec = (double)(nowStamp - lastUsageStamp) / Stopwatch.Frequency;
                    lastUsageStamp = nowStamp;
                    uint rmPid; long rmStart;
                    GetActiveRainmeterInfo(out rmPid, out rmStart);
                    string usageBody;
                    lock (usageLock)
                    {
                        usageTracker.SetResetHour(GetDailyResetHour(BaseDir));
                        usageBody = PollUsageSnapshot(usageTracker, rmPid, rmStart, elapsedSec);
                    }
                    if (!string.IsNullOrEmpty(usageBody))
                        WriteFast(usageStreamPath, usageBody);
                }
                catch { }
            }

            // Independent of media queries and widget demand; watchdogs never
            // spawn an extra CLR process while this heartbeat is healthy.
            if (tick % 5 == 0 && (tick > 0 || !healthPublishedAtStartup))
                WriteFast(healthPath,
                    "UPDATED=" + UnixSeconds(DateTimeOffset.UtcNow).ToString(CultureInfo.InvariantCulture));

            if (accentDirty || (tick > 0 && tick % 30 == 0))
                try { SyncWindowsAccent(CacheDir, true); } catch { }

            tick++;
            int elapsedMs = (int)((Stopwatch.GetTimestamp() - startTicks) * 1000L / Stopwatch.Frequency);
            await Task.Delay(Math.Max(1, 1000 - elapsedMs));
        }
        }
        finally
        {
            lock (usageLock)
            {
                try { usageTracker.Flush(true); } catch { }
                if (ReferenceEquals(activeUsageTracker, usageTracker)) activeUsageTracker = null;
            }
        }
    }

    static bool ConsumerNeeded(string snapshot, string config)
    {
        // Unknown inventory must not disable telemetry. Hidden but loaded skins
        // remain consumers so showing them again needs no initialization delay.
        if (snapshot == null || !snapshot.Contains("\nSKINS=1\n")) return true;
        return snapshot.IndexOf("\nSKIN\t" + config + "\t", StringComparison.OrdinalIgnoreCase) >= 0;
    }

    static long UnixSeconds(DateTimeOffset now)
    {
        return (long)(now - new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero)).TotalSeconds;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool MoveFileEx(string existingPath, string newPath, uint flags);

    internal static string ResolveCoverCacheDir()
    {
        try
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (!string.IsNullOrEmpty(localAppData))
            {
                string dir = Path.Combine(localAppData, "SlateHUD", "Cache", "Covers");
                Directory.CreateDirectory(dir);
                return dir;
            }
        }
        catch { }
        return CacheDir;
    }

    internal static string ResolveSnapshotCacheDir()
    {
        try
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (!string.IsNullOrEmpty(localAppData))
            {
                string dir = Path.Combine(localAppData, "SlateHUD", "Cache");
                Directory.CreateDirectory(dir);
                return dir;
            }
        }
        catch { }
        return CacheDir;
    }

    static bool PathsEqual(string a, string b)
    {
        if (string.IsNullOrEmpty(a) || string.IsNullOrEmpty(b)) return false;
        try
        {
            string fa = Path.GetFullPath(a).TrimEnd('\\', '/');
            string fb = Path.GetFullPath(b).TrimEnd('\\', '/');
            return string.Equals(fa, fb, StringComparison.OrdinalIgnoreCase);
        }
        catch
        {
            return false;
        }
    }

    static void CleanupSnapshotFilesInDir(string dir)
    {
        if (string.IsNullOrEmpty(dir)) return;
        for (int i = 0; i < LiveSnapshotFiles.Length; i++)
        {
            try
            {
                string p = Path.Combine(dir, LiveSnapshotFiles[i]);
                if (File.Exists(p)) File.Delete(p);
            }
            catch { }
        }
    }

    static bool DefaultIsNativePluginActive()
    {
        try
        {
            EventWaitHandle ev;
            if (EventWaitHandle.TryOpenExisting(PluginActiveEventName, out ev))
            {
                ev.Dispose();
                return true;
            }
        }
        catch { }
        return false;
    }

    internal static void ResetSnapshotCleanupForTest()
    {
        Interlocked.Exchange(ref cleanedDiskSnapshots, 0);
    }

    static string cachedSnapRaw, cachedSnapNorm, cachedCacheRaw, cachedCacheNorm;

    static string NormalizeDirCached(string raw, ref string cachedRaw, ref string cachedNorm)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "";
        if (string.Equals(raw, cachedRaw, StringComparison.Ordinal)) return cachedNorm;
        try
        {
            string norm = Path.GetFullPath(raw).TrimEnd('\\', '/');
            cachedRaw = raw;
            cachedNorm = norm;
            return norm;
        }
        catch { return ""; }
    }

    static bool IsCacheStreamPath(string path, int slot)
    {
        if (string.IsNullOrWhiteSpace(path) || slot < 0) return false;
        try
        {
            string dir = (Path.GetDirectoryName(Path.GetFullPath(path)) ?? "").TrimEnd('\\', '/');
            string snapNorm = NormalizeDirCached(SnapshotCacheDir, ref cachedSnapRaw, ref cachedSnapNorm);
            string cacheNorm = NormalizeDirCached(CacheDir, ref cachedCacheRaw, ref cachedCacheNorm);
            return (snapNorm.Length > 0 && string.Equals(dir, snapNorm, StringComparison.OrdinalIgnoreCase)) ||
                   (cacheNorm.Length > 0 && string.Equals(dir, cacheNorm, StringComparison.OrdinalIgnoreCase));
        }
        catch
        {
            return false;
        }
    }

    static bool IsCacheStreamPath(string path)
    {
        return IsCacheStreamPath(path, GetSharedSlotIndex(path));
    }

    internal static bool ShouldSkipDiskForStream(string path)
    {
        return isDaemonProcess && IsCacheStreamPath(path) &&
               NativePluginActiveProbe != null && NativePluginActiveProbe();
    }

    static void CleanupDiskSnapshotsOnce()
    {
        if (Interlocked.CompareExchange(ref cleanedDiskSnapshots, 1, 0) != 0) return;
        CleanupSnapshotFilesInDir(SnapshotCacheDir);
        if (!PathsEqual(SnapshotCacheDir, CacheDir)) CleanupSnapshotFilesInDir(CacheDir);
    }

    internal static bool WriteFast(string path, string text)
    {
        int slot = GetSharedSlotIndex(path);
        bool isStream = isDaemonProcess && IsCacheStreamPath(path, slot);
        if (isStream && NativePluginActiveProbe != null && NativePluginActiveProbe())
        {
            if (PublishSharedStreamSlot(SharedMemoryTarget, slot, text))
            {
                CleanupDiskSnapshotsOnce();
                return true;
            }
        }
        byte[] bytes = Utf8NoBom.GetBytes(text ?? "");
        bool ok = WriteBytesFast(path, bytes);
        if (ok && isStream)
        {
            Interlocked.Exchange(ref cleanedDiskSnapshots, 0);
            try
            {
                PublishSharedStreamBytes(SharedMemoryTarget, slot, bytes);
            }
            catch { }
        }
        return ok;
    }

    static bool WriteBytesFast(string path, byte[] bytes)
    {
        string tempPath = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        bool moved = false;
        try
        {
            try
            {
                File.WriteAllBytes(tempPath, bytes);
            }
            catch (DirectoryNotFoundException)
            {
                if (!IsCacheStreamPath(path)) return false;
                string dir = Path.GetDirectoryName(path);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                File.WriteAllBytes(tempPath, bytes);
            }
            // Keep the previous complete snapshot readable until its replacement is ready.
            // Same-directory rename: REPLACE_EXISTING | WRITE_THROUGH. A sharing
            // violation leaves the old snapshot intact and is retried next tick.
            moved = MoveFileEx(tempPath, path, 0x1 | 0x8);
            return moved;
        }
        catch (IOException) { return false; }
        catch (UnauthorizedAccessException) { return false; }
        finally
        {
            if (!moved) { try { File.Delete(tempPath); } catch { } }
        }
    }

    static string ReadTextSafe(string path)
    {
        try
        {
            using (var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var reader = new StreamReader(stream, Encoding.UTF8))
                return reader.ReadToEnd();
        }
        catch { return null; }
    }

    static uint lastAccentRaw = 0;
    static volatile bool accentDirty = true;
    static DateTime lastAccentRefreshUtc = DateTime.MinValue;

    static double LinearizeChannel(byte c)
    {
        double s = c / 255.0;
        return s <= 0.03928 ? s / 12.92 : Math.Pow((s + 0.055) / 1.055, 2.4);
    }

    internal static double RelativeLuminance(byte r, byte g, byte b)
    {
        return 0.2126 * LinearizeChannel(r) + 0.7152 * LinearizeChannel(g) + 0.0722 * LinearizeChannel(b);
    }

    internal static void RgbToHsl(byte rByte, byte gByte, byte bByte, out double h, out double s, out double l)
    {
        double r = rByte / 255.0;
        double g = gByte / 255.0;
        double b = bByte / 255.0;
        double max = Math.Max(r, Math.Max(g, b));
        double min = Math.Min(r, Math.Min(g, b));
        l = (max + min) * 0.5;
        if (max - min < 1e-9)
        {
            h = 0.0;
            s = 0.0;
            return;
        }
        double d = max - min;
        s = l > 0.5 ? d / (2.0 - max - min) : d / (max + min);
        if (max == r) h = (g - b) / d + (g < b ? 6.0 : 0.0);
        else if (max == g) h = (b - r) / d + 2.0;
        else h = (r - g) / d + 4.0;
        h /= 6.0;
    }

    static double HueToRgb(double p, double q, double t)
    {
        if (t < 0.0) t += 1.0;
        if (t > 1.0) t -= 1.0;
        if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
        if (t < 0.5) return q;
        if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
        return p;
    }

    internal static void HslToRgb(double h, double s, double l, out byte r, out byte g, out byte b)
    {
        h = h - Math.Floor(h);
        if (s < 0.0) s = 0.0; else if (s > 1.0) s = 1.0;
        if (l < 0.0) l = 0.0; else if (l > 1.0) l = 1.0;
        if (s <= 1e-9)
        {
            byte v = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(l * 255.0)));
            r = v; g = v; b = v;
            return;
        }
        double q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
        double p = 2.0 * l - q;
        r = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(HueToRgb(p, q, h + 1.0 / 3.0) * 255.0)));
        g = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(HueToRgb(p, q, h) * 255.0)));
        b = (byte)Math.Max(0, Math.Min(255, (int)Math.Round(HueToRgb(p, q, h - 1.0 / 3.0) * 255.0)));
    }

    static double FindLightnessForLuminance(double h, double s, double lo, double hi, double targetLum, bool findMinimumAbove)
    {
        double best = findMinimumAbove ? hi : lo;
        for (int i = 0; i < 24; i++)
        {
            double mid = (lo + hi) * 0.5;
            byte tr, tg, tb;
            HslToRgb(h, s, mid, out tr, out tg, out tb);
            double lum = RelativeLuminance(tr, tg, tb);
            if (findMinimumAbove)
            {
                if (lum >= targetLum) { best = mid; hi = mid; }
                else lo = mid;
            }
            else
            {
                if (lum <= targetLum) { best = mid; lo = mid; }
                else hi = mid;
            }
        }
        return best;
    }

    internal static void ClampAccentLuminance(byte rIn, byte gIn, byte bIn, out byte rOut, out byte gOut, out byte bOut)
    {
        double lum = RelativeLuminance(rIn, gIn, bIn);
        if (lum >= 0.24 && lum <= 0.68)
        {
            rOut = rIn; gOut = gIn; bOut = bIn;
            return;
        }
        double h, s, l;
        RgbToHsl(rIn, gIn, bIn, out h, out s, out l);
        double targetL = lum < 0.24
            ? FindLightnessForLuminance(h, s, l, 0.94, 0.24, true)
            : FindLightnessForLuminance(h, s, 0.20, l, 0.68, false);
        HslToRgb(h, s, targetL, out rOut, out gOut, out bOut);
    }

    static byte BlendWithWhite(byte c, double whiteWeight)
    {
        return (byte)Math.Max(0, Math.Min(255, (int)Math.Round(c * (1.0 - whiteWeight) + 255.0 * whiteWeight)));
    }

    static bool TryReadDword(RegistryKey key, string valueName, out uint result)
    {
        result = 0;
        if (key == null) return false;
        object val = key.GetValue(valueName);
        if (val is int) { result = (uint)(int)val; return true; }
        if (val is long) { result = (uint)(long)val; return true; }
        return false;
    }

    static void ReadWindowsAccentRgb(out byte r, out byte g, out byte b)
    {
        try
        {
            using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Explorer\Accent"))
            {
                uint bgr;
                if (TryReadDword(key, "AccentColorMenu", out bgr) && bgr != 0u)
                {
                    r = (byte)(bgr & 0xFFu);
                    g = (byte)((bgr >> 8) & 0xFFu);
                    b = (byte)((bgr >> 16) & 0xFFu);
                    return;
                }
            }
        }
        catch { }

        try
        {
            using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\DWM"))
            {
                uint bgr;
                if (TryReadDword(key, "AccentColor", out bgr) && bgr != 0u)
                {
                    r = (byte)(bgr & 0xFFu);
                    g = (byte)((bgr >> 8) & 0xFFu);
                    b = (byte)((bgr >> 16) & 0xFFu);
                    return;
                }
                uint argb;
                if (TryReadDword(key, "ColorizationColor", out argb) && argb != 0u)
                {
                    r = (byte)((argb >> 16) & 0xFFu);
                    g = (byte)((argb >> 8) & 0xFFu);
                    b = (byte)(argb & 0xFFu);
                    return;
                }
            }
        }
        catch { }

        r = 0; g = 120; b = 215; // Default Windows 10/11 blue
    }

    static double HueDistanceDegrees(double h1, double h2)
    {
        double d = Math.Abs(h1 - h2) % 360.0;
        return d > 180.0 ? 360.0 - d : d;
    }

    internal static string BuildWindowsAccentInclude(byte rRaw, byte gRaw, byte bRaw)
    {
        byte rUi, gUi, bUi;
        ClampAccentLuminance(rRaw, gRaw, bRaw, out rUi, out gUi, out bUi);

        double h, s, lUi;
        RgbToHsl(rUi, gUi, bUi, out h, out s, out lUi);
        double lumUi = RelativeLuminance(rUi, gUi, bUi);
        // Keep active accent brighter than ColorMuted (alpha 130, ~5.5:1 on dark card).
        double minUiLum = s < 0.12 ? 0.44 : 0.30;
        if (lumUi < minUiLum)
        {
            double lMin = FindLightnessForLuminance(h, s, lUi, 0.94, minUiLum, true);
            HslToRgb(h, s, lMin, out rUi, out gUi, out bUi);
            RgbToHsl(rUi, gUi, bUi, out h, out s, out lUi);
            lumUi = RelativeLuminance(rUi, gUi, bUi);
        }

        byte rBase, gBase, bBase;
        HslToRgb(h, Math.Min(1.0, s * 1.05), Math.Min(0.86, lUi + 0.14), out rBase, out gBase, out bBase);

        double lTip = Math.Max(0.32, lUi - 0.12);
        byte rTip, gTip, bTip;
        HslToRgb(h, s, lTip, out rTip, out gTip, out bTip);
        if (RelativeLuminance(rTip, gTip, bTip) < 0.22)
        {
            lTip = FindLightnessForLuminance(h, s, lTip, lUi, 0.22, true);
            HslToRgb(h, s, lTip, out rTip, out gTip, out bTip);
        }

        byte rSt = BlendWithWhite(rUi, 0.30);
        byte gSt = BlendWithWhite(gUi, 0.30);
        byte bSt = BlendWithWhite(bUi, 0.30);
        int strokeAlpha = lumUi >= 0.35 ? 48 : 58;

        byte rBb = BlendWithWhite(rUi, 0.60);
        byte gBb = BlendWithWhite(gUi, 0.60);
        byte bBb = BlendWithWhite(bUi, 0.60);

        byte rCard = (byte)(12 + (int)Math.Round((rRaw / 255.0) * 6.0));
        byte gCard = (byte)(13 + (int)Math.Round((gRaw / 255.0) * 6.0));
        byte bCard = (byte)(16 + (int)Math.Round((bRaw / 255.0) * 6.0));

        byte rCov = (byte)(26 + (int)Math.Round((rRaw / 255.0) * 10.0));
        byte gCov = (byte)(27 + (int)Math.Round((gRaw / 255.0) * 10.0));
        byte bCov = (byte)(31 + (int)Math.Round((bRaw / 255.0) * 10.0));

        byte rInp = (byte)(22 + (int)Math.Round((rRaw / 255.0) * 8.0));
        byte gInp = (byte)(22 + (int)Math.Round((gRaw / 255.0) * 8.0));
        byte bInp = (byte)(26 + (int)Math.Round((bRaw / 255.0) * 8.0));

        // Shift warning/critical hues first so History2 can avoid both alert hues too.
        byte rWarn = 255, gWarn = 190, bWarn = 40;
        byte rCrit = 255, gCrit = 95, bCrit = 105;
        double hDeg = h * 360.0;
        double warnH = 42.0;
        double critH = 354.0;
        if (s >= 0.15)
        {
            bool warnChanged = false;
            bool critChanged = false;
            if (HueDistanceDegrees(hDeg, warnH) < 28.0)
            {
                warnH = hDeg >= 40.0 ? 22.0 : 58.0;
                warnChanged = true;
                if (HueDistanceDegrees(warnH, critH) < 32.0)
                {
                    critH = 342.0;
                    critChanged = true;
                }
            }
            if (HueDistanceDegrees(hDeg, critH) < 30.0)
            {
                double c1 = 326.0;
                double c2 = 10.0;
                bool c1Ok = HueDistanceDegrees(c1, warnH) >= 30.0;
                bool c2Ok = HueDistanceDegrees(c2, warnH) >= 30.0;
                double d1 = HueDistanceDegrees(c1, hDeg);
                double d2 = HueDistanceDegrees(c2, hDeg);
                if (c1Ok && (!c2Ok || d1 >= d2)) critH = c1;
                else if (c2Ok) critH = c2;
                else critH = 318.0;
                critChanged = true;
            }
            if (warnChanged)
                HslToRgb(warnH / 360.0, 0.95, 0.62, out rWarn, out gWarn, out bWarn);
            if (critChanged)
            {
                HslToRgb(critH / 360.0, 0.92, 0.66, out rCrit, out gCrit, out bCrit);
                if (RelativeLuminance(rCrit, gCrit, bCrit) < 0.25)
                {
                    double lCrit = FindLightnessForLuminance(critH / 360.0, 0.92, 0.66, 0.85, 0.25, true);
                    HslToRgb(critH / 360.0, 0.92, lCrit, out rCrit, out gCrit, out bCrit);
                }
            }
        }

        byte rH2, gH2, bH2;
        if (s < 0.12)
        {
            rH2 = 130; gH2 = 170; bH2 = 255;
        }
        else
        {
            double[] offsets = new double[] { 50.0, 120.0, 180.0, -120.0, -50.0 };
            double bestHue = hDeg + 50.0;
            double bestMinSep = -1.0;
            for (int oi = 0; oi < offsets.Length; oi++)
            {
                double cand = (hDeg + offsets[oi]) % 360.0;
                if (cand < 0.0) cand += 360.0;
                double dAcc = HueDistanceDegrees(cand, hDeg);
                double dWarn = HueDistanceDegrees(cand, warnH);
                double dCrit = HueDistanceDegrees(cand, critH);
                double minSep = Math.Min(dAcc, Math.Min(dWarn, dCrit));
                if (minSep >= 35.0)
                {
                    bestHue = cand;
                    break;
                }
                if (minSep > bestMinSep)
                {
                    bestMinSep = minSep;
                    bestHue = cand;
                }
            }
            double h2 = bestHue / 360.0;
            double s2 = Math.Max(0.45, Math.Min(0.85, s));
            double l2 = 0.68;
            HslToRgb(h2, s2, l2, out rH2, out gH2, out bH2);
            if (RelativeLuminance(rH2, gH2, bH2) < 0.30)
            {
                l2 = FindLightnessForLuminance(h2, s2, l2, 0.90, 0.30, true);
                HslToRgb(h2, s2, l2, out rH2, out gH2, out bH2);
            }
        }

        return string.Format(CultureInfo.InvariantCulture,
            "; Generated dynamically by SlateHUDHelper\r\n[Variables]\r\n" +
            "WindowsAccentRaw={0},{1},{2},255\r\n" +
            "WindowsAccentR={3}\r\nWindowsAccentG={4}\r\nWindowsAccentB={5}\r\n" +
            "WindowsAccentColor={3},{4},{5},255\r\n" +
            "WindowsAccentWarn={31},{32},{33},255\r\n" +
            "WindowsAccentCrit={34},{35},{36},255\r\n" +
            "WindowsAccentStroke={6},{7},{8},{9}\r\n" +
            "WindowsAccentBarBack={10},{11},{12},48\r\n" +
            "WindowsAccentGradient=270 | {13},{14},{15},255 ; 0.0 | {3},{4},{5},255 ; 0.5 | {16},{17},{18},230 ; 1.0\r\n" +
            "WindowsAccentCardFill={19},{20},{21}\r\n" +
            "WindowsAccentCoverFill={22},{23},{24}\r\n" +
            "WindowsAccentInputFill={25},{26},{27}\r\n" +
            "WindowsAccentHistory2={28},{29},{30},235\r\n" +
            "WindowsAccentDivider={10},{11},{12},28\r\n" +
            "WindowsAccentPill={10},{11},{12},16\r\n" +
            "WindowsAccentSwitchFill={10},{11},{12},20\r\n" +
            "WindowsAccentCoverNote={10},{11},{12},75\r\n" +
            "WindowsAccentCheckboxEmpty={10},{11},{12},75\r\n",
            rRaw, gRaw, bRaw,
            rUi, gUi, bUi,
            rSt, gSt, bSt, strokeAlpha,
            rBb, gBb, bBb,
            rBase, gBase, bBase,
            rTip, gTip, bTip,
            rCard, gCard, bCard,
            rCov, gCov, bCov,
            rInp, gInp, bInp,
            rH2, gH2, bH2,
            rWarn, gWarn, bWarn,
            rCrit, gCrit, bCrit);
    }

    static bool IsWindowsAccentThemeActive()
    {
        try
        {
            long version;
            Dictionary<string, string> map = GetMergedConfigVariables(BaseDir, out version);
            string theme;
            return map.TryGetValue("CurrentTheme", out theme) &&
                   string.Equals(theme.Trim(), "WindowsAccent", StringComparison.OrdinalIgnoreCase);
        }
        catch { return false; }
    }

    static void SyncWindowsAccent(string cacheDir)
    {
        SyncWindowsAccent(cacheDir, false);
    }

    internal static bool SyncWindowsAccent(string cacheDir, bool notifyRainmeter)
    {
        byte rRaw, gRaw, bRaw;
        ReadWindowsAccentRgb(out rRaw, out gRaw, out bRaw);
        uint rawKey = 0xFF000000u | ((uint)rRaw << 16) | ((uint)gRaw << 8) | bRaw;

        try
        {
            string target = Path.Combine(cacheDir, "WindowsAccent.inc");
            bool targetExists = File.Exists(target);
            if (rawKey == lastAccentRaw && targetExists)
            {
                accentDirty = false;
                return false;
            }

            bool changed = (lastAccentRaw != 0u && rawKey != lastAccentRaw) || !targetExists;
            accentDirty = false;
            lastAccentRaw = rawKey;

            string data = BuildWindowsAccentInclude(rRaw, gRaw, bRaw);
            if (targetExists)
            {
                string existing = ReadTextSafe(target);
                if (string.Equals(existing, data, StringComparison.Ordinal)) return false;
            }
            if (!WriteFast(target, data)) return false;

            if (changed && notifyRainmeter && isDaemonProcess && IsWindowsAccentThemeActive() &&
                (DateTime.UtcNow - lastAccentRefreshUtc).TotalSeconds >= 2.0 && rainmeterProc != null)
            {
                try
                {
                    string rmExe = rainmeterProc.MainModule.FileName;
                    if (!string.IsNullOrEmpty(rmExe) && File.Exists(rmExe))
                    {
                        lastAccentRefreshUtc = DateTime.UtcNow;
                        var psi = new ProcessStartInfo(rmExe, "!RefreshGroup SlateHUD");
                        psi.CreateNoWindow = true;
                        psi.UseShellExecute = false;
                        using (Process p = Process.Start(psi)) { }
                    }
                }
                catch { }
            }
            return true;
        }
        catch { return false; }
    }

    // ------------------------------------------------------------------ shared memory & plugin sync
    static readonly object sharedLock = new object();
    static readonly Dictionary<string, MemoryMappedFile> sharedMaps = new Dictionary<string, MemoryMappedFile>(StringComparer.Ordinal);
    static readonly Dictionary<string, MemoryMappedViewAccessor> sharedViews = new Dictionary<string, MemoryMappedViewAccessor>(StringComparer.Ordinal);

    internal static int GetSharedSlotIndex(string nameOrPath)
    {
        if (string.IsNullOrWhiteSpace(nameOrPath)) return -1;
        string name = Path.GetFileName(nameOrPath.Trim()).ToLowerInvariant();
        if (name == "media.txt" || name == "media") return 0;
        if (name == "media-health.txt" || name == "media-health" || name == "mediahealth") return 1;
        if (name == "gpu.txt" || name == "gpu") return 2;
        if (name == "monitors.txt" || name == "monitors") return 3;
        if (name == "helper-health.txt" || name == "helper-health" || name == "helperhealth") return 4;
        if (name == "network.txt" || name == "network") return 5;
        if (name == "battery.txt" || name == "battery") return 6;
        if (name == "usage.txt" || name == "usage") return 7;
        return -1;
    }

    static MemoryMappedViewAccessor GetOrCreateSharedView(string mapName)
    {
        MemoryMappedViewAccessor view;
        if (sharedViews.TryGetValue(mapName, out view)) return view;

        MemoryMappedFile mmf = MemoryMappedFile.CreateOrOpen(mapName, SharedTotalBytes, MemoryMappedFileAccess.ReadWrite);
        view = mmf.CreateViewAccessor(0, SharedTotalBytes, MemoryMappedFileAccess.ReadWrite);
        if (view.ReadUInt32(0) != SharedMagic || view.ReadUInt32(4) != SharedVersion ||
            view.ReadInt32(8) != SharedSlotCount || view.ReadInt32(12) != SharedSlotStride)
        {
            view.Write(0, SharedMagic);
            view.Write(4, SharedVersion);
            view.Write(8, SharedSlotCount);
            view.Write(12, SharedSlotStride);
            for (int i = 0; i < SharedSlotCount; i++)
            {
                int slotOffset = SharedHeaderBytes + i * SharedSlotStride;
                view.Write(slotOffset, 0u);
                view.Write(slotOffset + 4, 0);
            }
            Thread.MemoryBarrier();
        }
        view.Write(16, sharedWriterGen);
        Thread.MemoryBarrier();
        sharedMaps[mapName] = mmf;
        sharedViews[mapName] = view;
        return view;
    }

    internal static void EnsureSharedState(string mapName)
    {
        if (string.IsNullOrWhiteSpace(mapName)) return;
        lock (sharedLock)
        {
            GetOrCreateSharedView(mapName);
        }
    }

    internal static void CloseSharedState(string mapName)
    {
        if (string.IsNullOrWhiteSpace(mapName)) return;
        lock (sharedLock)
        {
            MemoryMappedViewAccessor view;
            if (sharedViews.TryGetValue(mapName, out view))
            {
                try { view.Dispose(); } catch { }
                sharedViews.Remove(mapName);
            }
            MemoryMappedFile mmf;
            if (sharedMaps.TryGetValue(mapName, out mmf))
            {
                try { mmf.Dispose(); } catch { }
                sharedMaps.Remove(mapName);
            }
        }
    }

    internal static bool PublishSharedStream(string mapName, string nameOrPath, string text)
    {
        return PublishSharedStreamSlot(mapName, GetSharedSlotIndex(nameOrPath), text);
    }

    static bool PublishSharedStreamSlot(string mapName, int slot, string text)
    {
        if (slot < 0 || string.IsNullOrWhiteSpace(mapName)) return false;
        return PublishSharedStreamBytes(mapName, slot, Utf8NoBom.GetBytes(text ?? ""));
    }

    static bool PublishSharedStreamBytes(string mapName, int slot, byte[] bytes)
    {
        if (slot < 0 || string.IsNullOrWhiteSpace(mapName) || bytes == null) return false;
        int len = bytes.Length;
        if (len > SharedMaxPayloadBytes)
        {
            len = SharedMaxPayloadBytes;
            while (len > 0 && (bytes[len] & 0xC0) == 0x80) len--;
        }

        int slotOffset = SharedHeaderBytes + slot * SharedSlotStride;
        lock (sharedLock)
        {
            MemoryMappedViewAccessor view = GetOrCreateSharedView(mapName);
            uint seq = view.ReadUInt32(slotOffset);
            if ((seq & 1u) != 0u) seq++;
            view.Write(slotOffset, seq + 1u);
            Thread.MemoryBarrier();
            view.Write(slotOffset + 4, len);
            if (len > 0) view.WriteArray(slotOffset + 8, bytes, 0, len);
            view.Write(slotOffset + 8 + len, (byte)0);
            Thread.MemoryBarrier();
            view.Write(slotOffset, seq + 2u);
        }
        return true;
    }

    internal static string ReadSharedStream(string mapName, string nameOrPath)
    {
        int slot = GetSharedSlotIndex(nameOrPath);
        if (slot < 0 || string.IsNullOrWhiteSpace(mapName)) return null;
        try
        {
            if (isDaemonProcess)
            {
                lock (sharedLock)
                {
                    MemoryMappedViewAccessor view = GetOrCreateSharedView(mapName);
                    if (view != null && view.ReadUInt32(0) == SharedMagic && view.ReadUInt32(4) == SharedVersion)
                        return ReadSharedSlotFromView(view, slot);
                }
            }
            using (MemoryMappedFile mmf = MemoryMappedFile.OpenExisting(mapName, MemoryMappedFileRights.Read))
            using (MemoryMappedViewAccessor view = mmf.CreateViewAccessor(0, SharedTotalBytes, MemoryMappedFileAccess.Read))
            {
                if (view.ReadUInt32(0) != SharedMagic || view.ReadUInt32(4) != SharedVersion) return null;
                return ReadSharedSlotFromView(view, slot);
            }
        }
        catch { }
        return null;
    }

    static string ReadSharedSlotFromView(MemoryMappedViewAccessor view, int slot)
    {
        int slotOffset = SharedHeaderBytes + slot * SharedSlotStride;
        for (int attempt = 0; attempt < 8; attempt++)
        {
            uint seq1 = view.ReadUInt32(slotOffset);
            Thread.MemoryBarrier();
            if (seq1 == 0u || (seq1 & 1u) != 0u)
            {
                if (seq1 == 0u) return null;
                Thread.Sleep(0);
                continue;
            }
            int len = view.ReadInt32(slotOffset + 4);
            if (len < 0 || len > SharedMaxPayloadBytes)
            {
                Thread.Sleep(0);
                continue;
            }
            byte[] buf = new byte[len];
            if (len > 0) view.ReadArray(slotOffset + 8, buf, 0, len);
            Thread.MemoryBarrier();
            uint seq2 = view.ReadUInt32(slotOffset);
            if (seq1 == seq2) return Encoding.UTF8.GetString(buf);
        }
        return null;
    }

    static void SeedSharedStateFromDisk(string snapshotDir, string legacyCacheDir, string mapName)
    {
        bool sameDir = PathsEqual(snapshotDir, legacyCacheDir);
        for (int i = 0; i < LiveSnapshotFiles.Length; i++)
        {
            string full = Path.Combine(snapshotDir, LiveSnapshotFiles[i]);
            bool found = File.Exists(full);
            if (!found && !sameDir)
            {
                full = Path.Combine(legacyCacheDir, LiveSnapshotFiles[i]);
                found = File.Exists(full);
            }
            if (found)
            {
                string content = ReadTextSafe(full);
                if (content != null) PublishSharedStreamSlot(mapName, i, content);
            }
        }
    }

    static bool FilesIdentical(string a, string b)
    {
        var ia = new FileInfo(a);
        var ib = new FileInfo(b);
        if (!ia.Exists || !ib.Exists || ia.Length != ib.Length) return false;
        using (var sha = SHA256.Create())
        using (var sa = new FileStream(a, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        using (var sb = new FileStream(b, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        {
            byte[] ha = sha.ComputeHash(sa);
            byte[] hb = sha.ComputeHash(sb);
            if (ha.Length != hb.Length) return false;
            for (int i = 0; i < ha.Length; i++)
            {
                if (ha[i] != hb[i]) return false;
            }
            return true;
        }
    }

    internal static bool SyncPluginFile(string src, string pluginsDir)
    {
        bool upToDate;
        return SyncPluginFile(src, pluginsDir, out upToDate);
    }

    internal static bool SyncPluginFile(string src, string pluginsDir, out bool upToDate)
    {
        upToDate = false;
        if (string.IsNullOrEmpty(src) || !File.Exists(src) || string.IsNullOrEmpty(pluginsDir)) return false;
        Directory.CreateDirectory(pluginsDir);

        try
        {
            string[] oldStale = Directory.GetFiles(pluginsDir, "SlateHUD.dll.*.old");
            for (int i = 0; i < oldStale.Length; i++)
            {
                try { File.Delete(oldStale[i]); } catch { }
            }
        }
        catch { }

        string dst = Path.Combine(pluginsDir, "SlateHUD.dll");
        if (FilesIdentical(src, dst))
        {
            upToDate = true;
            return false;
        }

        string stagedTmp = Path.Combine(pluginsDir, "SlateHUD.dll." + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            File.Copy(src, stagedTmp, true);
            if (MoveFileEx(stagedTmp, dst, 0x1 | 0x8))
            {
                upToDate = true;
                return true;
            }

            if (File.Exists(dst))
            {
                string stalePath = Path.Combine(pluginsDir, "SlateHUD.dll." + Guid.NewGuid().ToString("N") + ".old");
                if (MoveFileEx(dst, stalePath, 0))
                {
                    if (MoveFileEx(stagedTmp, dst, 0x8))
                    {
                        try { File.Delete(stalePath); } catch { }
                        upToDate = true;
                        return true;
                    }
                    MoveFileEx(stalePath, dst, 0);
                }
            }
        }
        finally
        {
            try { if (File.Exists(stagedTmp)) File.Delete(stagedTmp); } catch { }
        }
        return false;
    }

    static void SyncRainmeterPlugin(string resourcesDir)
    {
        SyncRainmeterPluginWithResult(resourcesDir);
    }

    static bool SyncRainmeterPluginWithResult(string resourcesDir)
    {
        if (string.IsNullOrEmpty(resourcesDir)) return false;
        string src = Path.Combine(resourcesDir, "Plugins", "SlateHUD.dll");
        if (!File.Exists(src)) return false;

        string appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        if (!string.IsNullOrEmpty(appData))
        {
            string rmDir = Path.Combine(appData, "Rainmeter");
            if (Directory.Exists(rmDir))
            {
                string pluginsDir = Path.Combine(rmDir, "Plugins");
                bool upToDate;
                SyncPluginFile(src, pluginsDir, out upToDate);
                return upToDate;
            }
        }

        if (IsRainmeterRunning() && rainmeterProc != null)
        {
            try
            {
                string exePath = rainmeterProc.MainModule.FileName;
                string exeDir = !string.IsNullOrEmpty(exePath) ? Path.GetDirectoryName(exePath) : null;
                if (!string.IsNullOrEmpty(exeDir))
                {
                    string pluginsDir = Path.Combine(exeDir, "Plugins");
                    bool upToDate;
                    SyncPluginFile(src, pluginsDir, out upToDate);
                    return upToDate;
                }
            }
            catch { }
        }
        return false;
    }

    // ------------------------------------------------------------------ fast game launcher
    sealed class CatalogGameEntry
    {
        public string Id;
        public string Title;
        public string Path;
        public string Source;
        public string Folder;
        public string Arguments;
        public string WorkingDirectory;
        public bool Available;
    }

    sealed class GameLibraryJson
    {
        public int Version { get; set; }
        public string Revision { get; set; }
        public List<GameRecordJson> Games { get; set; }
    }

    sealed class GameRecordJson
    {
        public string Id { get; set; }
        public string Title { get; set; }
        public string Path { get; set; }
        public string Source { get; set; }
        public string Folder { get; set; }
        public string Arguments { get; set; }
        public string WorkingDirectory { get; set; }
        public bool Available { get; set; }
    }

    static readonly Regex GameIdPattern = new Regex(
        @"^(steam:[0-9]+|hoyo:[a-z0-9]+|(folder|epic|legacy|shortcut):[a-f0-9]{64})$",
        RegexOptions.CultureInvariant);
    static readonly Regex RevisionPattern = new Regex(
        @"^(legacy|[a-f0-9]{32})$",
        RegexOptions.CultureInvariant);
    static readonly Regex GameUriPattern = new Regex(
        @"^[a-zA-Z][a-zA-Z0-9+.-]*://",
        RegexOptions.CultureInvariant);
    static readonly Regex GameVarLinePattern = new Regex(
        @"^Game(\d+)(Category|Title|GameId|GamePath|GameSource|GameFolder|GameArguments|GameWorkingDirectory|GameAvailable|GameConfidence)=(.*)$",
        RegexOptions.CultureInvariant);
    static readonly Regex LegacyMeterBlockPattern = new Regex(
        @"(?ms)^\[Meter(RPG|Action|Strategy|Other)\d+\]\r?\n(.*?)(?=^\[|\z)",
        RegexOptions.CultureInvariant);

    static string ParseGameLibraryRevision(string text)
    {
        if (string.IsNullOrEmpty(text)) return "";
        Match m = Regex.Match(text, @"(?m)^GameLibraryRevision=([a-f0-9]{32})\r?$", RegexOptions.CultureInvariant);
        return m.Success ? m.Groups[1].Value : "";
    }

    static List<CatalogGameEntry> ParseGeneratedGamesFromInc(string text)
    {
        var result = new List<CatalogGameEntry>();
        if (string.IsNullOrEmpty(text)) return result;

        var indexed = new SortedDictionary<int, Dictionary<string, string>>();
        using (var reader = new StringReader(text))
        {
            string line;
            while ((line = reader.ReadLine()) != null)
            {
                Match m = GameVarLinePattern.Match(line);
                if (!m.Success) continue;
                int idx = int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
                Dictionary<string, string> fields;
                if (!indexed.TryGetValue(idx, out fields))
                {
                    fields = new Dictionary<string, string>(StringComparer.Ordinal);
                    indexed[idx] = fields;
                }
                fields[m.Groups[2].Value] = m.Groups[3].Value;
            }
        }

        foreach (KeyValuePair<int, Dictionary<string, string>> kv in indexed)
        {
            Dictionary<string, string> v = kv.Value;
            string gid, gpath, gsrc;
            if (!v.TryGetValue("GameId", out gid) || string.IsNullOrEmpty(gid)) continue;
            if (!v.TryGetValue("GamePath", out gpath) || string.IsNullOrEmpty(gpath)) continue;
            if (!v.TryGetValue("GameSource", out gsrc) || string.IsNullOrEmpty(gsrc)) continue;

            string title = ""; v.TryGetValue("Title", out title);
            string folder = ""; v.TryGetValue("GameFolder", out folder);
            string args = ""; v.TryGetValue("GameArguments", out args);
            string workDir = ""; v.TryGetValue("GameWorkingDirectory", out workDir);
            string availStr = ""; v.TryGetValue("GameAvailable", out availStr);

            result.Add(new CatalogGameEntry
            {
                Id = gid,
                Title = title ?? "",
                Path = gpath,
                Source = gsrc,
                Folder = folder ?? "",
                Arguments = args ?? "",
                WorkingDirectory = workDir ?? "",
                Available = availStr == "1"
            });
        }

        if (indexed.Count > 0) return result;
        foreach (Match block in LegacyMeterBlockPattern.Matches(text))
        {
            var v = new Dictionary<string, string>(StringComparer.Ordinal);
            using (var reader = new StringReader(block.Groups[2].Value))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                {
                    int eq = line.IndexOf('=');
                    if (eq > 0) v[line.Substring(0, eq)] = line.Substring(eq + 1);
                }
            }
            string gid, gpath, gsrc;
            if (!v.TryGetValue("GameId", out gid) || string.IsNullOrEmpty(gid)) continue;
            if (!v.TryGetValue("GamePath", out gpath) || string.IsNullOrEmpty(gpath)) continue;
            if (!v.TryGetValue("GameSource", out gsrc) || string.IsNullOrEmpty(gsrc)) continue;

            string textVal = ""; v.TryGetValue("Text", out textVal);
            if (textVal != null && textVal.StartsWith("[\\x25B8]", StringComparison.Ordinal))
                textVal = textVal.Substring(8).TrimStart();
            string folder = ""; v.TryGetValue("GameFolder", out folder);
            string args = ""; v.TryGetValue("GameArguments", out args);
            string workDir = ""; v.TryGetValue("GameWorkingDirectory", out workDir);
            string availStr = ""; v.TryGetValue("GameAvailable", out availStr);

            result.Add(new CatalogGameEntry
            {
                Id = gid,
                Title = textVal ?? "",
                Path = gpath,
                Source = gsrc,
                Folder = folder ?? "",
                Arguments = args ?? "",
                WorkingDirectory = workDir ?? "",
                Available = availStr == "1"
            });
        }

        return result;
    }

    static List<CatalogGameEntry> ParseGamesFromJson(string jsonText, out bool hasRevision)
    {
        hasRevision = false;
        var result = new List<CatalogGameEntry>();
        if (string.IsNullOrWhiteSpace(jsonText)) return result;

        var serializer = new JavaScriptSerializer();
        GameLibraryJson lib = serializer.Deserialize<GameLibraryJson>(jsonText);
        if (lib == null) return result;
        hasRevision = !string.IsNullOrEmpty(lib.Revision);
        if (lib.Games == null) return result;

        for (int i = 0; i < lib.Games.Count; i++)
        {
            GameRecordJson item = lib.Games[i];
            if (item == null || string.IsNullOrEmpty(item.Id)) continue;
            result.Add(new CatalogGameEntry
            {
                Id = item.Id,
                Title = item.Title ?? "",
                Path = item.Path ?? "",
                Source = item.Source ?? "",
                Folder = item.Folder ?? "",
                Arguments = item.Arguments ?? "",
                WorkingDirectory = item.WorkingDirectory ?? "",
                Available = item.Available
            });
        }
        return result;
    }

    internal static int LaunchCatalogGame(string[] args, string resourcesDir, out string output)
    {
        string id = "";
        string revision = "";
        bool openFolder = false;
        for (int i = 1; i < args.Length; i++)
        {
            string arg = args[i] ?? "";
            if (string.Equals(arg, "-OpenFolder", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(arg, "--open-folder", StringComparison.OrdinalIgnoreCase))
            {
                openFolder = true;
            }
            else if (string.Equals(arg, "-Id", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
            {
                id = args[++i] ?? "";
            }
            else if (string.Equals(arg, "-Revision", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
            {
                revision = args[++i] ?? "";
            }
            else if (arg.Length > 0 && arg[0] != '-')
            {
                if (string.IsNullOrEmpty(id)) id = arg;
                else if (string.IsNullOrEmpty(revision)) revision = arg;
            }
        }

        string suiteRoot = Path.GetFullPath(Path.Combine(resourcesDir, ".."));
        string gameListPath = Path.Combine(suiteRoot, "Games", "GameList.inc");
        string jsonCachePath = Path.Combine(resourcesDir, "Cache", "game_library.json");
        string target, launchArgs, workDir;
        return LaunchCatalogGame(id, revision, openFolder, gameListPath, jsonCachePath, false,
            out output, out target, out launchArgs, out workDir);
    }

    internal static int LaunchCatalogGame(string id, string revision, bool openFolder,
        string gameListPath, string jsonCachePath, bool dryRun,
        out string output, out string launchedTarget, out string launchedArgs, out string launchedWorkDir)
    {
        launchedTarget = null;
        launchedArgs = null;
        launchedWorkDir = null;

        if (string.IsNullOrEmpty(id) || !GameIdPattern.IsMatch(id))
        {
            output = "GAMEHUB:FAILED Invalid game identifier.";
            return 1;
        }
        if (!string.IsNullOrEmpty(revision) && !RevisionPattern.IsMatch(revision))
        {
            output = "GAMEHUB:FAILED Invalid library revision.";
            return 1;
        }

        string published = (!string.IsNullOrEmpty(gameListPath) && File.Exists(gameListPath))
            ? File.ReadAllText(gameListPath, Encoding.UTF8)
            : "";
        string publishedRevision = ParseGameLibraryRevision(published);
        string currentRevision = !string.IsNullOrEmpty(publishedRevision) ? publishedRevision : "legacy";
        if (!string.IsNullOrEmpty(revision) && !string.Equals(revision, currentRevision, StringComparison.Ordinal))
        {
            output = "GAMEHUB:STALE";
            return 2;
        }

        List<CatalogGameEntry> games;
        if (!string.IsNullOrEmpty(publishedRevision))
        {
            games = ParseGeneratedGamesFromInc(published);
        }
        else if (!string.IsNullOrEmpty(jsonCachePath) && File.Exists(jsonCachePath))
        {
            bool jsonHasRevision;
            List<CatalogGameEntry> jsonGames = ParseGamesFromJson(File.ReadAllText(jsonCachePath, Encoding.UTF8), out jsonHasRevision);
            games = jsonHasRevision ? ParseGeneratedGamesFromInc(published) : jsonGames;
        }
        else
        {
            games = ParseGeneratedGamesFromInc(published);
        }

        CatalogGameEntry entry = null;
        for (int i = 0; i < games.Count; i++)
        {
            if (string.Equals(games[i].Id, id, StringComparison.Ordinal))
            {
                entry = games[i];
                break;
            }
        }
        if (entry == null)
        {
            output = "GAMEHUB:FAILED Game unavailable. Scan to retry or correct its override.";
            return 1;
        }

        if (openFolder)
        {
            if (string.IsNullOrEmpty(entry.Folder))
            {
                output = "GAMEHUB:FAILED No installation folder is recorded for this game.";
                return 1;
            }
            if (!Directory.Exists(entry.Folder))
            {
                output = "GAMEHUB:FAILED Installation folder is unavailable.";
                return 1;
            }
            launchedTarget = entry.Folder;
            if (!dryRun) Process.Start(new ProcessStartInfo(entry.Folder) { UseShellExecute = true });
            output = "GAMEHUB:FOLDER";
            return 0;
        }

        if (!entry.Available)
        {
            output = "GAMEHUB:FAILED Game unavailable. Scan to retry or correct its override.";
            return 1;
        }
        if (!string.IsNullOrEmpty(entry.Folder) && !Directory.Exists(entry.Folder))
        {
            output = "GAMEHUB:FAILED Installation folder is unavailable.";
            return 1;
        }
        if (string.IsNullOrEmpty(entry.Path))
        {
            output = "GAMEHUB:FAILED Launch target is missing. Scan or correct its override.";
            return 1;
        }

        bool isUri = GameUriPattern.IsMatch(entry.Path);
        if (!isUri)
        {
            if (!File.Exists(entry.Path))
            {
                output = "GAMEHUB:FAILED Launch target is missing. Scan or correct its override.";
                return 1;
            }
            if (!string.IsNullOrEmpty(entry.WorkingDirectory) && !Directory.Exists(entry.WorkingDirectory))
            {
                output = "GAMEHUB:FAILED Working directory is missing.";
                return 1;
            }
        }

        launchedTarget = entry.Path;
        launchedArgs = !string.IsNullOrEmpty(entry.Arguments) ? entry.Arguments : null;
        launchedWorkDir = (!isUri && !string.IsNullOrEmpty(entry.WorkingDirectory)) ? entry.WorkingDirectory : null;

        if (!dryRun)
        {
            var psi = new ProcessStartInfo(entry.Path);
            psi.UseShellExecute = true;
            if (launchedArgs != null) psi.Arguments = launchedArgs;
            if (launchedWorkDir != null) psi.WorkingDirectory = launchedWorkDir;
            Process.Start(psi);
        }

        output = "GAMEHUB:LAUNCHED";
        return 0;
    }
}
