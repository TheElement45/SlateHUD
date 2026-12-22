using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Management;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Microsoft.Win32;

partial class SlateHUDHelper
{
    // ------------------------------------------------------------------ NVML (GPU), LHM & PageFile
    [StructLayout(LayoutKind.Sequential)] struct NvUtil { public uint gpu; public uint memory; }
    [StructLayout(LayoutKind.Sequential)] struct NvMem { public ulong total; public ulong free; public ulong used; }
    [DllImport("nvml.dll")] static extern int nvmlInit_v2();
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetHandleByIndex_v2(uint index, out IntPtr dev);
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetUtilizationRates(IntPtr dev, out NvUtil u);
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetMemoryInfo(IntPtr dev, out NvMem m);
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetTemperature(IntPtr dev, int sensor, out uint t);
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetPowerUsage(IntPtr dev, out uint milliwatts);
    [DllImport("nvml.dll")] static extern int nvmlDeviceGetFanSpeed(IntPtr dev, out uint percent);
    [DllImport("nvml.dll")] static extern int nvmlShutdown();

    static IntPtr gpuDev = IntPtr.Zero;
    static bool nvmlInitialized;
    const string UnavailableGpu = "-1, -1, -1, -1, -1, -1";
    const string DefaultLhmEndpoint = "http://127.0.0.1:8085/data.json";
    const int LhmHttpTimeoutMs = 500;

    internal struct TelemetryConfig
    {
        public string Provider;      // "auto", "nvml", "hwinfo", "afterburner", "lhm"
        public bool LhmEnabled;      // true when SysLhmEnabled=1 or Provider is hwinfo/afterburner/lhm
        public bool ExternalEnabled; // alias of LhmEnabled
        public bool GpuBatterySaver; // true when SysGpuBatterySaver!=0 (pause NVML polling on battery)
        public string LhmSource;     // "auto", "wmi", "http"
        public string LhmEndpoint;   // validated loopback HTTP URL
    }

    [StructLayout(LayoutKind.Sequential)]
    struct SystemPowerStatus
    {
        public byte ACLineStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public int BatteryLifeTime;
        public int BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool GetSystemPowerStatus(out SystemPowerStatus status);

    internal static bool IsRunningOnBattery()
    {
        try
        {
            SystemPowerStatus s;
            if (!GetSystemPowerStatus(out s)) return false;
            return s.ACLineStatus == 0 && (s.BatteryFlag & 128) == 0;
        }
        catch
        {
            return false;
        }
    }

    internal static bool ShouldPauseNvmlForBattery(TelemetryConfig cfg, bool onBattery)
    {
        return cfg.GpuBatterySaver && onBattery;
    }

    internal struct LhmSensorSample
    {
        public string HardwareType; // "Cpu", "GpuAmd", "GpuIntel", "GpuNvidia"
        public string SensorType;   // "Temperature", "Load", "SmallData", "Data", "Power", "Control", "Fan"
        public string Name;
        public double Value;
        public string Unit;         // "C", "F", "%", "MiB", "W", "RPM"
    }

    internal struct LhmTelemetryResult
    {
        public bool Reachable;
        public bool HasCpuTemp;
        public double CpuTempC;
        public string CpuTempName;
        public string CpuSource;    // "HWiNFO", "Afterburner", "LHM"
        public bool HasCpuPower;
        public double CpuPowerW;
        public string CpuPowerName;
        public string CpuPowerSource;
        public bool HasGpu;
        public int GpuUsage;
        public int GpuVramUsedMiB;
        public int GpuVramTotalMiB;
        public int GpuTempC;
        public int GpuPowerW;
        public int GpuFan;
        public string GpuFanUnit;
        public string GpuSource;    // "HWiNFO", "Afterburner", "LHM"
    }

    internal struct ExternalPollOutcome
    {
        public LhmTelemetryResult Telemetry;
        public bool LhmTried;
        public bool LhmReachable;
    }

    static bool hasCachedConfig;
    static DateTime lastVariablesWriteUtc = DateTime.MinValue;
    static DateTime lastUserSettingsWriteUtc = DateTime.MinValue;
    static TelemetryConfig cachedTelemetryConfig;

    static string GpuSnapshot(string values, DateTimeOffset now, string pageFile)
    {
        return GpuSnapshot(values, now, pageFile, null, null);
    }

    internal static string GpuSnapshot(string values, DateTimeOffset now, string pageFile, string cpuTempLine, string extGpuLine)
    {
        return GpuSnapshot(values, now, pageFile, cpuTempLine, extGpuLine, null);
    }

    internal static string GpuSnapshot(string values, DateTimeOffset now, string pageFile, string cpuTempLine, string extGpuLine, string cpuPowerLine)
    {
        return GpuSnapshot(values, now, pageFile, cpuTempLine, extGpuLine, cpuPowerLine, null);
    }

    internal static string GpuSnapshot(string values, DateTimeOffset now, string pageFile, string cpuTempLine, string extGpuLine, string cpuPowerLine, string gpuPausedReason)
    {
        var sb = new StringBuilder(values != null ? values.Length + 96 : 96);
        sb.Append(values).Append("\nUPDATED=").Append(UnixSeconds(now).ToString(CultureInfo.InvariantCulture));
        if (!string.IsNullOrEmpty(pageFile)) sb.Append("\nPAGEFILE=").Append(pageFile);
        if (!string.IsNullOrEmpty(cpuTempLine)) sb.Append("\nCPUTEMP=").Append(cpuTempLine);
        if (!string.IsNullOrEmpty(extGpuLine)) sb.Append("\nEXTGPU=").Append(extGpuLine);
        if (!string.IsNullOrEmpty(cpuPowerLine)) sb.Append("\nCPUPOWER=").Append(cpuPowerLine);
        if (!string.IsNullOrEmpty(gpuPausedReason)) sb.Append("\nGPUPAUSED=").Append(gpuPausedReason);
        return sb.ToString();
    }

    static string GpuSnapshot(string values, DateTimeOffset now)
    {
        return values + "\nUPDATED=" + UnixSeconds(now).ToString(CultureInfo.InvariantCulture);
    }

    internal static bool IsLoopbackEndpoint(string url)
    {
        if (string.IsNullOrWhiteSpace(url)) return false;
        Uri uri;
        if (!Uri.TryCreate(url.Trim(), UriKind.Absolute, out uri)) return false;
        if (!string.Equals(uri.Scheme, "http", StringComparison.OrdinalIgnoreCase)) return false;
        if (!string.IsNullOrEmpty(uri.UserInfo)) return false;
        if (uri.Port < 1 || uri.Port > 65535) return false;
        return string.Equals(uri.Host, "127.0.0.1", StringComparison.OrdinalIgnoreCase) ||
               string.Equals(uri.Host, "localhost", StringComparison.OrdinalIgnoreCase);
    }

    static void ApplyIniVariables(string text, Dictionary<string, string> values)
    {
        if (string.IsNullOrEmpty(text)) return;
        bool inVariables = true;
        bool seenSection = false;
        using (var reader = new StringReader(text))
        {
            string line;
            while ((line = reader.ReadLine()) != null)
            {
                string trimmed = line.Trim();
                if (trimmed.Length == 0 || trimmed[0] == ';') continue;
                if (trimmed[0] == '[' && trimmed[trimmed.Length - 1] == ']')
                {
                    seenSection = true;
                    inVariables = string.Equals(trimmed, "[Variables]", StringComparison.OrdinalIgnoreCase);
                    continue;
                }
                if (seenSection && !inVariables) continue;
                int eq = trimmed.IndexOf('=');
                if (eq <= 0) continue;
                string key = trimmed.Substring(0, eq).Trim();
                string val = trimmed.Substring(eq + 1).Trim();
                values[key] = val;
            }
        }
    }

    static readonly object iniConfigLock = new object();
    static string cachedIniBaseDir;
    static DateTime cachedIniVarWrite, cachedIniUserWrite;
    static long cachedIniVarLen = -1, cachedIniUserLen = -1;
    static long cachedIniVersion;
    static Dictionary<string, string> cachedIniMap;
    static long cachedTelemetryConfigVersion = -1;
    static int cachedResetHour = 4;
    static long cachedResetHourVersion = -1;
    static bool cachedMoveOnMaximized;
    static long cachedMoveOnMaximizedVersion = -1;

    static void StatIniFile(string path, out DateTime writeUtc, out long length)
    {
        writeUtc = DateTime.MinValue;
        length = -1;
        try
        {
            if (File.Exists(path))
            {
                var fi = new FileInfo(path);
                writeUtc = fi.LastWriteTimeUtc;
                length = fi.Length;
            }
        }
        catch { }
    }

    internal static Dictionary<string, string> GetMergedConfigVariables(string baseDir, out long version)
    {
        string normalized = baseDir ?? "";
        string varPath = Path.Combine(normalized, "Variables.inc");
        string userPath = Path.Combine(normalized, "UserSettings.inc");
        DateTime vWrite, uWrite;
        long vLen, uLen;
        StatIniFile(varPath, out vWrite, out vLen);
        StatIniFile(userPath, out uWrite, out uLen);

        lock (iniConfigLock)
        {
            if (cachedIniMap == null ||
                !string.Equals(cachedIniBaseDir, normalized, StringComparison.OrdinalIgnoreCase) ||
                vWrite != cachedIniVarWrite || vLen != cachedIniVarLen ||
                uWrite != cachedIniUserWrite || uLen != cachedIniUserLen)
            {
                var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                string varText = ReadTextSafe(varPath);
                if (varText != null) ApplyIniVariables(varText, map);
                string userText = ReadTextSafe(userPath);
                if (userText != null) ApplyIniVariables(userText, map);
                cachedIniBaseDir = normalized;
                cachedIniVarWrite = vWrite;
                cachedIniVarLen = vLen;
                cachedIniUserWrite = uWrite;
                cachedIniUserLen = uLen;
                cachedIniMap = map;
                cachedIniVersion++;
            }
            version = cachedIniVersion;
            return cachedIniMap;
        }
    }

    internal static void ResetConfigCacheForTest()
    {
        lock (iniConfigLock)
        {
            cachedIniBaseDir = null;
            cachedIniMap = null;
            cachedIniVarWrite = DateTime.MinValue;
            cachedIniUserWrite = DateTime.MinValue;
            cachedIniVarLen = -1;
            cachedIniUserLen = -1;
            cachedTelemetryConfigVersion = -1;
            cachedResetHourVersion = -1;
            cachedMoveOnMaximizedVersion = -1;
            hasCachedConfig = false;
        }
    }

    static TelemetryConfig ParseTelemetryConfigMap(Dictionary<string, string> map)
    {
        string provider = "auto";
        string rawProvider;
        if (map.TryGetValue("SysSensorProvider", out rawProvider))
        {
            string norm = rawProvider.Trim().ToLowerInvariant();
            if (norm == "ab" || norm == "mahm" || norm == "msiafterburner") norm = "afterburner";
            if (norm == "auto" || norm == "nvml" || norm == "hwinfo" || norm == "afterburner" || norm == "lhm")
                provider = norm;
        }

        string rawEnabled;
        bool enabled = map.TryGetValue("SysLhmEnabled", out rawEnabled) && rawEnabled.Trim() == "1";
        if (provider == "hwinfo" || provider == "afterburner" || provider == "lhm") enabled = true;

        string rawBatterySaver;
        bool gpuBatterySaver = !map.TryGetValue("SysGpuBatterySaver", out rawBatterySaver) || rawBatterySaver.Trim() != "0";

        string source = "auto";
        string rawSource;
        if (map.TryGetValue("LhmSource", out rawSource))
        {
            string norm = rawSource.Trim().ToLowerInvariant();
            if (norm == "auto" || norm == "wmi" || norm == "http") source = norm;
        }

        string endpoint = DefaultLhmEndpoint;
        string rawEndpoint;
        if (map.TryGetValue("LhmEndpoint", out rawEndpoint) && IsLoopbackEndpoint(rawEndpoint))
            endpoint = rawEndpoint.Trim();

        return new TelemetryConfig
        {
            Provider = provider,
            LhmEnabled = enabled,
            ExternalEnabled = enabled,
            GpuBatterySaver = gpuBatterySaver,
            LhmSource = source,
            LhmEndpoint = endpoint
        };
    }

    internal static TelemetryConfig ParseTelemetryConfig(string variablesText, string userSettingsText)
    {
        var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        ApplyIniVariables(variablesText, map);
        ApplyIniVariables(userSettingsText, map);
        return ParseTelemetryConfigMap(map);
    }

    internal static TelemetryConfig GetTelemetryConfig(string baseDir, out bool changed)
    {
        long version;
        Dictionary<string, string> map = GetMergedConfigVariables(baseDir, out version);
        lock (iniConfigLock)
        {
            if (!hasCachedConfig || cachedTelemetryConfigVersion != version)
            {
                changed = hasCachedConfig;
                cachedTelemetryConfig = ParseTelemetryConfigMap(map);
                cachedTelemetryConfigVersion = version;
                hasCachedConfig = true;
                return cachedTelemetryConfig;
            }
            changed = false;
            return cachedTelemetryConfig;
        }
    }

    static bool IsFiniteDouble(double value)
    {
        return !double.IsNaN(value) && !double.IsInfinity(value);
    }

    static string SanitizeLhmName(string name)
    {
        if (string.IsNullOrWhiteSpace(name)) return "";
        return name.Replace("\r", " ").Replace("\n", " ").Replace("|", "/").Trim();
    }

    static bool IsTempUnit(string unit)
    {
        if (string.IsNullOrWhiteSpace(unit)) return false;
        string u = unit.Trim().ToLowerInvariant();
        if (u == "c" || u == "\u00b0c" || u == "f" || u == "\u00b0f") return true;
        if (u.EndsWith("\u00b0c") || u.EndsWith("\u00b0f")) return true;
        return u.Contains("cels") || u.Contains("fahr");
    }

    static bool IsMemoryUnit(string unit)
    {
        if (string.IsNullOrWhiteSpace(unit)) return false;
        string u = unit.Trim().ToLowerInvariant();
        return u == "b" || u == "byte" || u == "bytes" ||
               u == "kb" || u == "kib" || u == "kbyte" || u == "kbytes" ||
               u == "mb" || u == "mib" || u == "mbyte" || u == "mbytes" ||
               u == "gb" || u == "gib" || u == "gbyte" || u == "gbytes";
    }

    static bool IsPowerUnit(string unit)
    {
        if (string.IsNullOrWhiteSpace(unit)) return false;
        string u = unit.Trim().ToLowerInvariant();
        return u == "w" || u == "mw" || u == "watt" || u == "watts";
    }

    static bool IsIntegratedGpuName(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return false;
        string lower = text.Trim().ToLowerInvariant();
        if (lower.Contains("arc") || lower.Contains("rx ") || lower.Contains("rtx") ||
            lower.Contains("gtx") || lower.Contains("geforce") || lower.Contains("quadro"))
            return false;
        return lower.Contains("uhd graphics") || lower.Contains("iris") || lower.Contains("hd graphics") ||
               lower.Contains("radeon(tm) graphics") || lower.Contains("radeon graphics") ||
               lower.Contains("vega graphics") || lower.Contains("amd radeon graphics");
    }

    static double NormalizeTempCelsius(double value, string unit)
    {
        if (!string.IsNullOrEmpty(unit))
        {
            string u = unit.Trim().ToLowerInvariant();
            if (u == "f" || u.EndsWith("f") || u.Contains("fahr"))
                return (value - 32.0) * 5.0 / 9.0;
        }
        return value;
    }

    static double NormalizeMemoryMiB(double value, string unit, string sensorType)
    {
        if (!string.IsNullOrEmpty(unit))
        {
            string u = unit.Trim().ToLowerInvariant();
            if (u.Contains("gb") || u.Contains("gib") || u.Contains("gbyte")) return value * 1024.0;
            if (u.Contains("mb") || u.Contains("mib") || u.Contains("mbyte")) return value;
            if (u.Contains("kb") || u.Contains("kib") || u.Contains("kbyte")) return value / 1024.0;
            if (u == "b" || u.Contains("byte")) return value / 1048576.0;
        }
        if (string.Equals(sensorType, "Data", StringComparison.OrdinalIgnoreCase)) return value * 1024.0;
        return value;
    }

    static int ScoreCpuTempName(string name)
    {
        if (string.IsNullOrWhiteSpace(name)) return -1;
        string lower = name.Trim().ToLowerInvariant();
        if (lower.Contains("distance to tjmax")) return -1;
        if (lower == "cpu package") return 4;
        if (lower.Contains("tctl/tdie") || lower.Contains("tdie")) return 3;
        if (lower == "core max" || lower == "package" || lower.Contains("core max")) return 2;
        if (lower == "core average") return 1;
        return 0;
    }

    static int ScoreLhmCpuPower(string name)
    {
        if (string.IsNullOrWhiteSpace(name)) return -1;
        string lower = name.Trim().ToLowerInvariant();
        if (lower.Contains("limit") || lower.Contains("dram") || lower.Contains("memory") ||
            lower.Contains("graphics") || lower.Contains("igpu") || lower.Contains("soc") ||
            lower.Contains("platform") || lower.Contains("psys") || lower.Contains("uncore") ||
            lower.Contains("system agent") || Regex.IsMatch(lower, @"\bcore\s*#?\d+"))
            return -1;
        if (lower == "cpu package" || lower == "cpu package power") return 5;
        if (lower == "package" || lower == "package power" || lower == "cpu ppt" || lower == "cpu power") return 4;
        if (lower.Contains("package") || lower.Contains("ppt")) return 3;
        if (lower == "cpu cores" || lower == "cores (smu)" || lower == "cpu core") return 2;
        if (lower.Contains("cpu")) return 1;
        return -1;
    }

    static int ScoreGpuLoadName(string name)
    {
        string lower = (name ?? "").Trim().ToLowerInvariant();
        if (lower == "gpu core") return 3;
        if (lower == "d3d 3d") return 2;
        if (lower.Contains("memory") || lower.Contains("copy") || lower.Contains("video") || lower.Contains("bus")) return 0;
        return 1;
    }

    static int ScoreGpuTempName(string name)
    {
        string lower = (name ?? "").Trim().ToLowerInvariant();
        if (lower == "gpu core") return 4;
        if (lower == "gpu package" || lower == "gpu vr soc") return 3;
        if (lower == "gpu hot spot" || lower == "gpu hotspot") return 2;
        return 1;
    }

    static int ScoreGpuVramUsedName(string name)
    {
        string lower = (name ?? "").Trim().ToLowerInvariant();
        if (lower == "gpu memory used") return 3;
        if (lower == "d3d dedicated memory used") return 2;
        if (lower.Contains("memory used") && !lower.Contains("shared")) return 1;
        return -1;
    }

    static int ScoreGpuVramTotalName(string name)
    {
        string lower = (name ?? "").Trim().ToLowerInvariant();
        if (lower == "gpu memory total") return 3;
        if (lower == "d3d dedicated memory total") return 2;
        if (lower.Contains("memory total") && !lower.Contains("shared")) return 1;
        return -1;
    }

    static int ScoreGpuPowerName(string name)
    {
        string lower = (name ?? "").Trim().ToLowerInvariant();
        if (lower == "gpu package") return 3;
        if (lower == "gpu power") return 2;
        if (lower == "gpu core") return 1;
        return 0;
    }

    struct GpuCandidate
    {
        public string HardwareType;
        public bool HasUsage;
        public int UsageScore;
        public int Usage;
        public int TempScore;
        public int TempC;
        public int VramUsedScore;
        public int VramUsedMiB;
        public int VramTotalScore;
        public int VramTotalMiB;
        public int PowerScore;
        public int PowerW;
        public int FanPctScore;
        public int FanPct;
        public int FanRpmScore;
        public int FanRpm;
    }

    static GpuCandidate CreateGpuCandidate(string hwType)
    {
        return new GpuCandidate
        {
            HardwareType = hwType,
            UsageScore = -1,
            TempScore = -1,
            TempC = -1,
            VramUsedScore = -1,
            VramUsedMiB = -1,
            VramTotalScore = -1,
            VramTotalMiB = -1,
            PowerScore = -1,
            PowerW = -1,
            FanPctScore = -1,
            FanPct = -1,
            FanRpmScore = -1,
            FanRpm = -1
        };
    }

    internal static LhmTelemetryResult SelectLhmTelemetry(IList<LhmSensorSample> samples)
    {
        var result = new LhmTelemetryResult
        {
            GpuTempC = -1,
            GpuVramUsedMiB = -1,
            GpuVramTotalMiB = -1,
            GpuPowerW = -1,
            GpuFan = -1,
            GpuFanUnit = "%"
        };
        if (samples == null || samples.Count == 0) return result;
        result.Reachable = true;

        int bestCpuScore = -1;
        int bestCpuPowerScore = -1;
        var gpuBuckets = new Dictionary<string, GpuCandidate>(StringComparer.OrdinalIgnoreCase);
        var gpuOrder = new List<string>();

        for (int i = 0; i < samples.Count; i++)
        {
            LhmSensorSample s = samples[i];
            if (!IsFiniteDouble(s.Value)) continue;

            if (string.Equals(s.HardwareType, "Cpu", StringComparison.OrdinalIgnoreCase))
            {
                if (string.Equals(s.SensorType, "Temperature", StringComparison.OrdinalIgnoreCase))
                {
                    double tempC = NormalizeTempCelsius(s.Value, s.Unit);
                    if (tempC >= -40.0 && tempC <= 150.0)
                    {
                        int score = ScoreCpuTempName(s.Name);
                        if (score > bestCpuScore)
                        {
                            bestCpuScore = score;
                            result.HasCpuTemp = true;
                            result.CpuTempC = tempC;
                            result.CpuTempName = SanitizeLhmName(s.Name);
                        }
                    }
                }
                else if (string.Equals(s.SensorType, "Power", StringComparison.OrdinalIgnoreCase))
                {
                    double watts = s.Value;
                    if (!string.IsNullOrEmpty(s.Unit) && string.Equals(s.Unit.Trim(), "mW", StringComparison.OrdinalIgnoreCase))
                        watts = watts / 1000.0;
                    if (watts >= 0.0 && watts <= 2000.0)
                    {
                        int score = ScoreLhmCpuPower(s.Name);
                        if (score > bestCpuPowerScore)
                        {
                            bestCpuPowerScore = score;
                            result.HasCpuPower = true;
                            result.CpuPowerW = watts;
                            result.CpuPowerName = SanitizeLhmName(s.Name);
                            result.CpuPowerSource = "LHM";
                        }
                    }
                }
                continue;
            }

            if (!string.Equals(s.HardwareType, "GpuAmd", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(s.HardwareType, "GpuIntel", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(s.HardwareType, "GpuNvidia", StringComparison.OrdinalIgnoreCase))
                continue;

            string hwKey = s.HardwareType;
            GpuCandidate cand;
            if (!gpuBuckets.TryGetValue(hwKey, out cand))
            {
                cand = CreateGpuCandidate(hwKey);
                gpuOrder.Add(hwKey);
            }

            if (string.Equals(s.SensorType, "Load", StringComparison.OrdinalIgnoreCase))
            {
                if (s.Value >= 0.0 && s.Value <= 100.0)
                {
                    int score = ScoreGpuLoadName(s.Name);
                    if (score > cand.UsageScore)
                    {
                        cand.UsageScore = score;
                        cand.HasUsage = true;
                        cand.Usage = (int)Math.Round(s.Value);
                    }
                }
            }
            else if (string.Equals(s.SensorType, "Temperature", StringComparison.OrdinalIgnoreCase))
            {
                double tempC = NormalizeTempCelsius(s.Value, s.Unit);
                if (tempC >= -40.0 && tempC <= 150.0)
                {
                    int score = ScoreGpuTempName(s.Name);
                    if (score > cand.TempScore)
                    {
                        cand.TempScore = score;
                        cand.TempC = (int)Math.Round(tempC);
                    }
                }
            }
            else if (string.Equals(s.SensorType, "SmallData", StringComparison.OrdinalIgnoreCase) ||
                     string.Equals(s.SensorType, "Data", StringComparison.OrdinalIgnoreCase))
            {
                double mib = NormalizeMemoryMiB(s.Value, s.Unit, s.SensorType);
                int usedScore = ScoreGpuVramUsedName(s.Name);
                if (usedScore >= 0 && mib >= 0.0 && usedScore > cand.VramUsedScore)
                {
                    cand.VramUsedScore = usedScore;
                    cand.VramUsedMiB = (int)Math.Round(mib);
                }
                int totalScore = ScoreGpuVramTotalName(s.Name);
                if (totalScore >= 0 && mib > 0.0 && totalScore > cand.VramTotalScore)
                {
                    cand.VramTotalScore = totalScore;
                    cand.VramTotalMiB = (int)Math.Round(mib);
                }
            }
            else if (string.Equals(s.SensorType, "Power", StringComparison.OrdinalIgnoreCase))
            {
                double watts = s.Value;
                if (!string.IsNullOrEmpty(s.Unit) && string.Equals(s.Unit.Trim(), "mW", StringComparison.OrdinalIgnoreCase))
                    watts = watts / 1000.0;
                if (watts >= 0.0 && watts <= 2000.0)
                {
                    int score = ScoreGpuPowerName(s.Name);
                    if (score > cand.PowerScore)
                    {
                        cand.PowerScore = score;
                        cand.PowerW = (int)Math.Round(watts);
                    }
                }
            }
            else if (string.Equals(s.SensorType, "Control", StringComparison.OrdinalIgnoreCase))
            {
                if (s.Value >= 0.0 && s.Value <= 100.0)
                {
                    string lower = (s.Name ?? "").Trim().ToLowerInvariant();
                    int score = lower == "gpu fan" ? 2 : (lower.Contains("fan") ? 1 : -1);
                    if (score > cand.FanPctScore)
                    {
                        cand.FanPctScore = score;
                        cand.FanPct = (int)Math.Round(s.Value);
                    }
                }
            }
            else if (string.Equals(s.SensorType, "Fan", StringComparison.OrdinalIgnoreCase))
            {
                if (s.Value >= 0.0)
                {
                    string lower = (s.Name ?? "").Trim().ToLowerInvariant();
                    int score = lower == "gpu fan" ? 2 : 1;
                    if (score > cand.FanRpmScore)
                    {
                        cand.FanRpmScore = score;
                        cand.FanRpm = (int)Math.Round(s.Value);
                    }
                }
            }

            gpuBuckets[hwKey] = cand;
        }

        // Prefer discrete/non-Intel GPUs when multiple GPU hardware nodes exist with load metrics.
        GpuCandidate chosen = CreateGpuCandidate("");
        int chosenRank = -1;
        for (int i = 0; i < gpuOrder.Count; i++)
        {
            GpuCandidate cand = gpuBuckets[gpuOrder[i]];
            if (!cand.HasUsage) continue;
            int rank = string.Equals(cand.HardwareType, "GpuIntel", StringComparison.OrdinalIgnoreCase) ? 1 : 2;
            if (rank > chosenRank)
            {
                chosen = cand;
                chosenRank = rank;
            }
        }

        if (chosen.HasUsage)
        {
            result.HasGpu = true;
            result.GpuUsage = chosen.Usage;
            result.GpuVramUsedMiB = chosen.VramUsedMiB;
            result.GpuVramTotalMiB = chosen.VramTotalMiB;
            result.GpuTempC = chosen.TempC;
            result.GpuPowerW = chosen.PowerW;
            if (chosen.FanPct >= 0)
            {
                result.GpuFan = chosen.FanPct;
                result.GpuFanUnit = "%";
            }
            else if (chosen.FanRpm >= 0)
            {
                result.GpuFan = chosen.FanRpm;
                result.GpuFanUnit = "RPM";
            }
            result.GpuSource = "LHM";
        }
        if (result.HasCpuTemp) result.CpuSource = "LHM";

        return result;
    }

    internal static string CpuTempLine(LhmTelemetryResult r)
    {
        if (!r.HasCpuTemp || string.IsNullOrEmpty(r.CpuTempName)) return null;
        string src = string.IsNullOrEmpty(r.CpuSource) ? "LHM" : r.CpuSource;
        return string.Format(CultureInfo.InvariantCulture, "{0:0.#}|{1}|{2}", r.CpuTempC, SanitizeLhmName(r.CpuTempName), src);
    }

    internal static string CpuPowerLine(LhmTelemetryResult r)
    {
        if (!r.HasCpuPower || string.IsNullOrEmpty(r.CpuPowerName)) return null;
        string src = string.IsNullOrEmpty(r.CpuPowerSource) ? "LHM" : r.CpuPowerSource;
        return string.Format(CultureInfo.InvariantCulture, "{0:0.#}|{1}|{2}", r.CpuPowerW, SanitizeLhmName(r.CpuPowerName), src);
    }

    internal static string ExtGpuLine(LhmTelemetryResult r)
    {
        if (!r.HasGpu) return null;
        string fanUnit = string.IsNullOrEmpty(r.GpuFanUnit) ? "%" : r.GpuFanUnit;
        string src = string.IsNullOrEmpty(r.GpuSource) ? "LHM" : r.GpuSource;
        return string.Format(CultureInfo.InvariantCulture, "{0}, {1}, {2}, {3}, {4}, {5}, {6}, {7}",
            r.GpuUsage, r.GpuVramUsedMiB, r.GpuVramTotalMiB, r.GpuTempC, r.GpuPowerW, r.GpuFan, fanUnit, src);
    }

    internal static string LhmGpuLine(LhmTelemetryResult r)
    {
        return ExtGpuLine(r);
    }

    static string InferHardwareTypeFromId(string id)
    {
        if (string.IsNullOrEmpty(id)) return "";
        string lower = id.ToLowerInvariant();
        if (lower.Contains("/amdcpu") || lower.Contains("/intelcpu") || lower.StartsWith("/cpu")) return "Cpu";
        if (lower.Contains("/gpu-amd")) return "GpuAmd";
        if (lower.Contains("/gpu-intel")) return "GpuIntel";
        if (lower.Contains("/gpu-nvidia")) return "GpuNvidia";
        return "";
    }

    static string InferHardwareTypeFromNode(string hardwareId, string sensorId, string imageUrl, string text, string inherited)
    {
        string byId = InferHardwareTypeFromId(hardwareId);
        if (!string.IsNullOrEmpty(byId)) return byId;
        byId = InferHardwareTypeFromId(sensorId);
        if (!string.IsNullOrEmpty(byId)) return byId;

        if (!string.IsNullOrEmpty(imageUrl))
        {
            string img = imageUrl.ToLowerInvariant();
            if (img.Contains("cpu.png")) return "Cpu";
            if (img.Contains("ati.png") || img.Contains("amd.png")) return "GpuAmd";
            if (img.Contains("nvidia.png")) return "GpuNvidia";
            if (img.Contains("intel.png"))
            {
                string t = (text ?? "").ToLowerInvariant();
                if (t.Contains("graphics") || t.Contains("arc") || t.Contains("uhd") || t.Contains("iris") || t.Contains("gpu"))
                    return "GpuIntel";
                return "Cpu";
            }
        }

        if (string.IsNullOrEmpty(inherited) && !string.IsNullOrEmpty(text))
        {
            string t = text.ToLowerInvariant();
            if (t.Contains("radeon")) return "GpuAmd";
            if (t.Contains("geforce") || t.Contains("rtx") || t.Contains("gtx") || t.Contains("quadro")) return "GpuNvidia";
            if (t.Contains("intel arc") || t.Contains("uhd graphics") || t.Contains("iris")) return "GpuIntel";
            if (t.Contains("ryzen") || t.Contains("epyc") || t.Contains("threadripper") ||
                t.Contains("core i") || t.Contains("core ultra") || t.Contains("xeon")) return "Cpu";
        }

        return inherited;
    }

    static string InferSensorCategory(string nodeType, string text, string sensorId, string inherited)
    {
        string sid = (sensorId ?? "").ToLowerInvariant();
        if (sid.Contains("/temperature/")) return "Temperature";
        if (sid.Contains("/load/")) return "Load";
        if (sid.Contains("/smalldata/")) return "SmallData";
        if (sid.Contains("/data/")) return "Data";
        if (sid.Contains("/power/")) return "Power";
        if (sid.Contains("/control/")) return "Control";
        if (sid.Contains("/fan/")) return "Fan";

        string candidate = !string.IsNullOrWhiteSpace(nodeType) ? nodeType.Trim() : (text ?? "").Trim();
        string lower = candidate.ToLowerInvariant();
        if (lower == "temperatures" || lower == "temperature") return "Temperature";
        if (lower == "loads" || lower == "load") return "Load";
        if (lower == "smalldata") return "SmallData";
        if (lower == "data") return "Data";
        if (lower == "powers" || lower == "power") return "Power";
        if (lower == "controls" || lower == "control") return "Control";
        if (lower == "fans" || lower == "fan") return "Fan";
        if (lower == "clocks" || lower == "clock" || lower == "voltages" || lower == "voltage" ||
            lower == "factors" || lower == "factor" || lower == "levels" || lower == "level" ||
            lower == "throughputs" || lower == "throughput") return "Other";
        return inherited;
    }

    static bool TryParseLhmValueText(string raw, out double value, out string unit)
    {
        value = 0;
        unit = "";
        if (string.IsNullOrWhiteSpace(raw)) return false;
        Match m = Regex.Match(raw.Trim(), @"^([+-]?\d+(?:[.,]\d+)?)\s*(.*)$");
        if (!m.Success) return false;
        string numText = m.Groups[1].Value.Replace(',', '.');
        if (!double.TryParse(numText, NumberStyles.Float, CultureInfo.InvariantCulture, out value)) return false;
        if (!IsFiniteDouble(value)) return false;
        unit = m.Groups[2].Value.Trim();
        return true;
    }

    static string GetDictString(Dictionary<string, object> dict, string key)
    {
        object obj;
        if (dict != null && dict.TryGetValue(key, out obj) && obj != null)
            return obj as string ?? obj.ToString();
        return "";
    }

    static void WalkLhmJson(Dictionary<string, object> node, string hwType, string sensorCategory, List<LhmSensorSample> samples)
    {
        if (node == null) return;
        string text = GetDictString(node, "Text");
        string hwId = GetDictString(node, "HardwareId");
        string sensorId = GetDictString(node, "SensorId");
        string imageUrl = GetDictString(node, "ImageURL");
        string nodeType = GetDictString(node, "Type");
        string rawValue = GetDictString(node, "Value");

        string nextHw = InferHardwareTypeFromNode(hwId, sensorId, imageUrl, text, hwType);
        string nextCat = InferSensorCategory(nodeType, text, sensorId, sensorCategory);

        object rawChildren;
        object[] children = node.TryGetValue("Children", out rawChildren) ? rawChildren as object[] : null;
        if (children != null && children.Length > 0)
        {
            for (int i = 0; i < children.Length; i++)
                WalkLhmJson(children[i] as Dictionary<string, object>, nextHw, nextCat, samples);
            return;
        }

        if (string.IsNullOrEmpty(nextHw) || string.IsNullOrEmpty(nextCat) || nextCat == "Other") return;
        if (string.IsNullOrWhiteSpace(text) || string.IsNullOrWhiteSpace(rawValue)) return;

        double val;
        string rawUnit;
        if (!TryParseLhmValueText(rawValue, out val, out rawUnit)) return;

        string normUnit = rawUnit;
        if (nextCat == "Temperature")
        {
            val = NormalizeTempCelsius(val, rawUnit);
            normUnit = "C";
        }
        else if (nextCat == "SmallData" || nextCat == "Data")
        {
            val = NormalizeMemoryMiB(val, rawUnit, nextCat);
            normUnit = "MiB";
        }
        else if (nextCat == "Power")
        {
            if (string.Equals(rawUnit, "mW", StringComparison.OrdinalIgnoreCase)) val = val / 1000.0;
            normUnit = "W";
        }
        else if (nextCat == "Load" || nextCat == "Control")
        {
            normUnit = "%";
        }
        else if (nextCat == "Fan")
        {
            normUnit = "RPM";
        }

        samples.Add(new LhmSensorSample
        {
            HardwareType = nextHw,
            SensorType = nextCat,
            Name = text.Trim(),
            Value = val,
            Unit = normUnit
        });
    }

    static readonly object lhmJsonLock = new object();
    static readonly JavaScriptSerializer lhmJsonSerializer = new JavaScriptSerializer();
    static Dictionary<string, string> cachedLhmHwTypes = null;
    static DateTime lhmHwTypesExpireUtc = DateTime.MinValue;
    static DateTime nextLhmWmiRetryUtc = DateTime.MinValue;
    static DateTime nextLhmHttpRetryUtc = DateTime.MinValue;
    static DateTime nextPartialLhmProbeUtc = DateTime.MinValue;
    static int lhmWmiInFlight = 0;

    internal static void ResetExternalTelemetryBackoff()
    {
        nextLhmWmiRetryUtc = DateTime.MinValue;
        nextLhmHttpRetryUtc = DateTime.MinValue;
        nextPartialLhmProbeUtc = DateTime.MinValue;
        lhmHwTypesExpireUtc = DateTime.MinValue;
        lock (extSharedBufLock)
        {
            hwinfoShm.Reset();
            afterburnerShm.Reset();
        }
    }

    internal static List<LhmSensorSample> ParseLhmJson(string json)
    {
        var samples = new List<LhmSensorSample>();
        if (string.IsNullOrWhiteSpace(json)) return samples;
        Dictionary<string, object> root;
        lock (lhmJsonLock)
        {
            root = lhmJsonSerializer.DeserializeObject(json) as Dictionary<string, object>;
        }
        if (root == null) return samples;
        WalkLhmJson(root, "", "", samples);
        return samples;
    }

    static List<LhmSensorSample> ReadLhmWmi(out bool reachable)
    {
        reachable = false;
        var samples = new List<LhmSensorSample>();
        try
        {
            var scope = new ManagementScope(@"\\.\root\LibreHardwareMonitor");
            scope.Connect();
            reachable = true;

            Dictionary<string, string> hwTypes = cachedLhmHwTypes;
            if (hwTypes == null || DateTime.UtcNow >= lhmHwTypesExpireUtc)
            {
                hwTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                using (var hwSearcher = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT Identifier, HardwareType FROM Hardware")))
                using (var hwResults = hwSearcher.Get())
                {
                    foreach (ManagementBaseObject hw in hwResults)
                    {
                        using (hw)
                        {
                            string id = hw["Identifier"] as string;
                            string hType = hw["HardwareType"] as string;
                            if (!string.IsNullOrEmpty(id) && !string.IsNullOrEmpty(hType))
                                hwTypes[id] = hType;
                        }
                    }
                }
                cachedLhmHwTypes = hwTypes;
                lhmHwTypesExpireUtc = DateTime.UtcNow.AddSeconds(60);
            }

            const string sensorQuery = "SELECT Name, SensorType, Value, Parent, Identifier FROM Sensor WHERE SensorType = 'Temperature' OR SensorType = 'Load' OR SensorType = 'Control' OR SensorType = 'Data' OR SensorType = 'SmallData' OR SensorType = 'Power' OR SensorType = 'Fan'";
            using (var searcher = new ManagementObjectSearcher(scope, new ObjectQuery(sensorQuery)))
            using (var results = searcher.Get())
            {
                foreach (ManagementBaseObject obj in results)
                {
                    using (obj)
                    {
                        string name = obj["Name"] as string;
                        string sensorType = obj["SensorType"] as string;
                        object rawVal = obj["Value"];
                        string parent = obj["Parent"] as string;
                        string identifier = obj["Identifier"] as string;
                        if (string.IsNullOrWhiteSpace(name) || string.IsNullOrWhiteSpace(sensorType) || rawVal == null) continue;

                        string hwType = "";
                        if (!string.IsNullOrEmpty(parent)) hwTypes.TryGetValue(parent, out hwType);
                        if (string.IsNullOrEmpty(hwType)) hwType = InferHardwareTypeFromId(parent);
                        if (string.IsNullOrEmpty(hwType)) hwType = InferHardwareTypeFromId(identifier);
                        if (string.IsNullOrEmpty(hwType)) continue;

                        double val = Convert.ToDouble(rawVal, CultureInfo.InvariantCulture);
                        if (!IsFiniteDouble(val)) continue;

                        string unit = "";
                        if (string.Equals(sensorType, "Temperature", StringComparison.OrdinalIgnoreCase)) unit = "C";
                        else if (string.Equals(sensorType, "Load", StringComparison.OrdinalIgnoreCase) ||
                                 string.Equals(sensorType, "Control", StringComparison.OrdinalIgnoreCase)) unit = "%";
                        else if (string.Equals(sensorType, "Data", StringComparison.OrdinalIgnoreCase))
                        {
                            val = val * 1024.0;
                            unit = "MiB";
                        }
                        else if (string.Equals(sensorType, "SmallData", StringComparison.OrdinalIgnoreCase)) unit = "MiB";
                        else if (string.Equals(sensorType, "Power", StringComparison.OrdinalIgnoreCase)) unit = "W";
                        else if (string.Equals(sensorType, "Fan", StringComparison.OrdinalIgnoreCase)) unit = "RPM";
                        else continue;

                        samples.Add(new LhmSensorSample
                        {
                            HardwareType = hwType,
                            SensorType = sensorType,
                            Name = name.Trim(),
                            Value = val,
                            Unit = unit
                        });
                    }
                }
            }
        }
        catch
        {
            return new List<LhmSensorSample>();
        }
        return samples;
    }

    static async Task<List<LhmSensorSample>> ReadLhmHttpAsync(string endpoint)
    {
        if (!IsLoopbackEndpoint(endpoint)) return new List<LhmSensorSample>();
        try
        {
            var req = (HttpWebRequest)WebRequest.Create(endpoint);
            req.Method = "GET";
            req.AllowAutoRedirect = false;
            req.Proxy = null;
            req.UserAgent = "SlateHUD/2.5";
            byte[] bytes = await FetchHttpBytesAsync(req, LhmHttpTimeoutMs);
            if (bytes == null || bytes.Length == 0) return new List<LhmSensorSample>();
            return ParseLhmJson(Encoding.UTF8.GetString(bytes));
        }
        catch
        {
            return new List<LhmSensorSample>();
        }
    }

    static async Task<LhmTelemetryResult> ReadLhmTelemetryAsync(TelemetryConfig cfg)
    {
        List<LhmSensorSample> samples = null;
        DateTime nowUtc = DateTime.UtcNow;
        if ((cfg.LhmSource == "auto" || cfg.LhmSource == "wmi") && nowUtc >= nextLhmWmiRetryUtc)
        {
            if (System.Threading.Interlocked.CompareExchange(ref lhmWmiInFlight, 1, 0) == 0)
            {
                try
                {
                    bool wmiOk = false;
                    samples = await Bounded(Task.Run(delegate
                    {
                        try
                        {
                            bool ok;
                            var list = ReadLhmWmi(out ok);
                            wmiOk = ok;
                            return list;
                        }
                        finally
                        {
                            System.Threading.Interlocked.Exchange(ref lhmWmiInFlight, 0);
                        }
                    }), 2000, delegate { });
                    if (!wmiOk) nextLhmWmiRetryUtc = DateTime.UtcNow.AddSeconds(30);
                }
                catch (TimeoutException)
                {
                    samples = null;
                    nextLhmWmiRetryUtc = DateTime.UtcNow.AddSeconds(30);
                }
            }
        }
        if ((samples == null || samples.Count == 0) && (cfg.LhmSource == "auto" || cfg.LhmSource == "http") && nowUtc >= nextLhmHttpRetryUtc)
        {
            samples = await ReadLhmHttpAsync(cfg.LhmEndpoint);
            if (samples == null || samples.Count == 0)
                nextLhmHttpRetryUtc = DateTime.UtcNow.AddSeconds(30);
        }
        return SelectLhmTelemetry(samples);
    }

    // ------------------------------------------------------------------ Shared Memory (HWiNFO & MSI Afterburner)
    const uint FILE_MAP_READ = 0x0004u;
    const uint HwinfoSignature = 0x53695748u; // "HWiS"
    const uint MahmSignature = 0x4D41484Du;   // "MAHM"
    const float MahmInvalidThreshold = 1e30f;

    [StructLayout(LayoutKind.Sequential)]
    struct MemoryBasicInformation
    {
        public IntPtr BaseAddress;
        public IntPtr AllocationBase;
        public uint AllocationProtect;
        public UIntPtr RegionSize;
        public uint State;
        public uint Protect;
        public uint Type;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr OpenFileMappingW(uint dwDesiredAccess, [MarshalAs(UnmanagedType.Bool)] bool bInheritHandle, string lpName);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr MapViewOfFile(IntPtr hFileMappingObject, uint dwDesiredAccess, uint dwFileOffsetHigh, uint dwFileOffsetLow, UIntPtr dwNumberOfBytesToMap);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool UnmapViewOfFile(IntPtr lpBaseAddress);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern UIntPtr VirtualQuery(IntPtr lpAddress, out MemoryBasicInformation lpBuffer, UIntPtr dwLength);

    static readonly object extSharedBufLock = new object();
    static readonly UIntPtr MbiSize = (UIntPtr)Marshal.SizeOf(typeof(MemoryBasicInformation));
    static readonly string[] HwinfoMapNames = new[] { @"Global\HWiNFO_SENS_SM2", @"Local\HWiNFO_SENS_SM2", "HWiNFO_SENS_SM2" };
    static readonly string[] AfterburnerMapNames = new[] { "MAHMSharedMemory", @"Global\MAHMSharedMemory" };
    static readonly byte[] extHeaderBuf = new byte[44];
    static byte[] extSharedBuf = null;
    static readonly Encoding Win1252 = InitWin1252();

    sealed class CachedExtShm
    {
        public IntPtr Map;
        public IntPtr View;
        public ulong RegionSize;
        public DateTime NextRetryUtc;
        public bool HasLastTime;
        public long LastTime;
        public LhmTelemetryResult CachedResult;

        public void Unmap()
        {
            if (View != IntPtr.Zero) { try { UnmapViewOfFile(View); } catch { } View = IntPtr.Zero; }
            if (Map != IntPtr.Zero) { try { CloseHandle(Map); } catch { } Map = IntPtr.Zero; }
            RegionSize = 0;
            HasLastTime = false;
            LastTime = 0;
        }

        public void Reset()
        {
            Unmap();
            NextRetryUtc = DateTime.MinValue;
            CachedResult = EmptyTelemetryResult();
        }
    }

    static readonly CachedExtShm hwinfoShm = new CachedExtShm();
    static readonly CachedExtShm afterburnerShm = new CachedExtShm();

    static bool EnsureExtShmOpen(CachedExtShm cache, string[] mapNames, DateTime nowUtc)
    {
        if (cache.View != IntPtr.Zero) return true;
        if (nowUtc < cache.NextRetryUtc) return false;
        for (int i = 0; i < mapNames.Length; i++)
        {
            string name = mapNames[i];
            if (string.IsNullOrEmpty(name)) continue;
            IntPtr hMap = IntPtr.Zero;
            IntPtr pView = IntPtr.Zero;
            try
            {
                hMap = OpenFileMappingW(FILE_MAP_READ, false, name);
                if (hMap == IntPtr.Zero) continue;
                pView = MapViewOfFile(hMap, FILE_MAP_READ, 0, 0, UIntPtr.Zero);
                if (pView == IntPtr.Zero) { CloseHandle(hMap); continue; }
                MemoryBasicInformation mbi;
                if (VirtualQuery(pView, out mbi, MbiSize) == UIntPtr.Zero || mbi.RegionSize.ToUInt64() == 0)
                {
                    UnmapViewOfFile(pView);
                    CloseHandle(hMap);
                    continue;
                }
                cache.Map = hMap;
                cache.View = pView;
                cache.RegionSize = mbi.RegionSize.ToUInt64();
                cache.NextRetryUtc = DateTime.MinValue;
                return true;
            }
            catch
            {
                if (pView != IntPtr.Zero) { try { UnmapViewOfFile(pView); } catch { } }
                if (hMap != IntPtr.Zero) { try { CloseHandle(hMap); } catch { } }
            }
        }
        cache.NextRetryUtc = nowUtc.AddSeconds(15);
        return false;
    }

    static int CopyExtShmSlice(IntPtr pView, ulong regionSize, int maxBytes, int neededBytes, out byte[] buffer)
    {
        buffer = null;
        int len = (int)Math.Min((ulong)Math.Min(maxBytes, neededBytes), regionSize);
        if (len <= 0) return 0;
        if (extSharedBuf == null || extSharedBuf.Length < len)
        {
            int alloc = Math.Min(maxBytes, ((len + 65535) / 65536) * 65536);
            if (alloc < len) alloc = len;
            extSharedBuf = new byte[alloc];
        }
        Marshal.Copy(pView, extSharedBuf, 0, len);
        buffer = extSharedBuf;
        return len;
    }

    static Encoding InitWin1252()
    {
        try { return Encoding.GetEncoding(1252); }
        catch { return Encoding.Default; }
    }

    static Encoding AnsiEncoding()
    {
        return Win1252;
    }

    static string ReadAnsiZ(byte[] data, int offset, int maxLen)
    {
        return ReadAnsiZ(data, data != null ? data.Length : 0, offset, maxLen);
    }

    static string ReadAnsiZ(byte[] data, int dataLength, int offset, int maxLen)
    {
        if (data == null || offset < 0 || offset >= dataLength || maxLen <= 0) return "";
        int limit = Math.Min(maxLen, dataLength - offset);
        int end = 0;
        while (end < limit && data[offset + end] != 0) end++;
        if (end <= 0) return "";
        return AnsiEncoding().GetString(data, offset, end).Trim();
    }

    static LhmTelemetryResult EmptyTelemetryResult()
    {
        return new LhmTelemetryResult
        {
            GpuTempC = -1,
            GpuVramUsedMiB = -1,
            GpuVramTotalMiB = -1,
            GpuPowerW = -1,
            GpuFan = -1,
            GpuFanUnit = "%"
        };
    }

    struct ExtGpuCandidate
    {
        public string HardwareType;
        public bool IsIntegrated;
        public bool HasUsage;
        public int UsageScore;
        public int Usage;
        public int TempScore;
        public int TempC;
        public int VramUsedScore;
        public int VramUsedMiB;
        public int VramTotalScore;
        public int VramTotalMiB;
        public int VramFreeMiB;
        public int PowerScore;
        public int PowerW;
        public int FanPctScore;
        public int FanPct;
        public int FanRpmScore;
        public int FanRpm;
    }

    static ExtGpuCandidate CreateExtGpuCandidate(string hwType, bool isIntegrated)
    {
        return new ExtGpuCandidate
        {
            HardwareType = hwType,
            IsIntegrated = isIntegrated,
            UsageScore = -1,
            TempScore = -1,
            TempC = -1,
            VramUsedScore = -1,
            VramUsedMiB = -1,
            VramTotalScore = -1,
            VramTotalMiB = -1,
            VramFreeMiB = -1,
            PowerScore = -1,
            PowerW = -1,
            FanPctScore = -1,
            FanPct = -1,
            FanRpmScore = -1,
            FanRpm = -1
        };
    }

    static string ClassifyHwinfoSensor(string name, out bool isGpu, out bool isIntegrated)
    {
        isGpu = false;
        isIntegrated = false;
        if (string.IsNullOrWhiteSpace(name)) return "";
        string lower = name.Trim().ToLowerInvariant();
        if (lower.Contains("gpu ") || lower.Contains("gpu[") || lower.StartsWith("gpu") ||
            lower.Contains("geforce") || lower.Contains("rtx") || lower.Contains("gtx") || lower.Contains("quadro") ||
            lower.Contains("nvidia") || lower.Contains("radeon") || lower.Contains("intel arc") ||
            lower.Contains("uhd graphics") || lower.Contains("iris") || lower.Contains("hd graphics"))
        {
            isGpu = true;
            isIntegrated = IsIntegratedGpuName(lower);
            if (lower.Contains("nvidia") || lower.Contains("geforce") || lower.Contains("rtx") || lower.Contains("gtx") || lower.Contains("quadro"))
                return "GpuNvidia";
            if (lower.Contains("amd") || lower.Contains("ati") || lower.Contains("radeon"))
                return "GpuAmd";
            if (lower.Contains("intel") || lower.Contains("arc") || lower.Contains("uhd") || lower.Contains("iris") || lower.Contains("hd graphics"))
                return "GpuIntel";
            return "GpuOther";
        }
        if (lower.Contains("cpu ") || lower.Contains("cpu[") || lower.StartsWith("cpu") ||
            lower.Contains("intel core") || lower.Contains("amd ryzen") || lower.Contains("ryzen") ||
            lower.Contains("epyc") || lower.Contains("threadripper") || lower.Contains("core ultra") || lower.Contains("xeon"))
        {
            return "Cpu";
        }
        return "";
    }

    static int ScoreHwinfoCpuTemp(string label)
    {
        if (string.IsNullOrWhiteSpace(label)) return -1;
        string lower = label.Trim().ToLowerInvariant();
        if (lower.Contains("distance to tjmax") || lower.Contains("thermal throttling") ||
            lower.Contains("limit") || lower.Contains("vrm") || lower.Contains("soc") || lower.Contains("ambient"))
            return -1;
        if (lower.Contains("cpu (tctl/tdie)") || lower == "cpu package") return 5;
        if (lower.Contains("tctl/tdie") || lower.Contains("cpu die (average)") || lower.Contains("package")) return 4;
        if (lower.Contains("core max") || lower == "cpu tdie" || lower == "cpu tctl") return 3;
        if (lower.Contains("core average") || lower == "cpu" || lower.Contains("ccd1")) return 2;
        return 1;
    }

    static int ScoreHwinfoCpuPower(string label)
    {
        if (string.IsNullOrWhiteSpace(label)) return -1;
        string lower = label.Trim().ToLowerInvariant();
        if (lower.Contains("limit") || lower.Contains("pl1") || lower.Contains("pl2") ||
            lower.Contains("maximum") || lower.Contains("max") || lower.Contains("minimum") || lower.Contains("min") ||
            lower.Contains("average") || lower.Contains("avg") || lower.Contains("dram") || lower.Contains("memory") ||
            lower.Contains("soc") || lower.Contains("gt ") || lower.Contains("igpu") || lower.Contains("uncore") ||
            lower.Contains("sa ") || lower.Contains("system agent") || lower.Contains("vdd") || lower.Contains("rail") ||
            lower.Contains("vrm") || lower.Contains("platform") || lower.Contains("psys") || lower.Contains("rest") ||
            lower.Contains("leakage") || lower.Contains("throttle") || Regex.IsMatch(lower, @"\bcore\s*#?\d+"))
            return -1;
        if (lower == "cpu package power" || lower == "cpu package power (smu)" || lower == "cpu package") return 5;
        if (lower == "cpu ppt" || lower == "package power" || lower == "cpu power" || lower == "cpu total power") return 4;
        if (lower.Contains("cpu package") || lower.Contains("package power") || lower.Contains("cpu ppt")) return 3;
        if (lower == "ia cores power" || lower == "cpu core power" || lower.Contains("cpu core power")) return 2;
        if (lower.Contains("cpu") && lower.Contains("power")) return 1;
        return -1;
    }

    internal static LhmTelemetryResult ParseHWiNFOBuffer(byte[] data, long nowUnixSeconds)
    {
        return ParseHWiNFOBuffer(data, data != null ? data.Length : 0, nowUnixSeconds);
    }

    internal static LhmTelemetryResult ParseHWiNFOBuffer(byte[] data, int dataLength, long nowUnixSeconds)
    {
        LhmTelemetryResult result = EmptyTelemetryResult();
        if (data == null || dataLength > data.Length || dataLength < 44) return result;

        uint signature = BitConverter.ToUInt32(data, 0);
        uint version = BitConverter.ToUInt32(data, 4);
        if (signature != HwinfoSignature || version < 1u) return result;

        long pollTime = BitConverter.ToInt64(data, 12);
        if (nowUnixSeconds > 0 && pollTime > 0 && (nowUnixSeconds - pollTime > 15 || pollTime - nowUnixSeconds > 30))
            return result;

        uint sensorOffset = BitConverter.ToUInt32(data, 20);
        uint sensorSize = BitConverter.ToUInt32(data, 24);
        uint sensorCount = BitConverter.ToUInt32(data, 28);
        uint readingOffset = BitConverter.ToUInt32(data, 32);
        uint readingSize = BitConverter.ToUInt32(data, 36);
        uint readingCount = BitConverter.ToUInt32(data, 40);

        if (sensorOffset < 44 || sensorSize < 264 || sensorCount > 4096 ||
            (long)sensorOffset + (long)sensorCount * (long)sensorSize > dataLength)
            return result;
        if (readingOffset < 44 || readingSize < 316 || readingCount > 32768 ||
            (long)readingOffset + (long)readingCount * (long)readingSize > dataLength)
            return result;

        result.Reachable = true;

        var sensorTypes = new string[sensorCount];
        var sensorIsGpu = new bool[sensorCount];
        var sensorIsIntegrated = new bool[sensorCount];
        for (uint s = 0; s < sensorCount; s++)
        {
            int sOff = (int)((long)sensorOffset + (long)s * (long)sensorSize);
            string name = ReadAnsiZ(data, dataLength, sOff + 8, 128);
            if (string.IsNullOrWhiteSpace(name))
                name = ReadAnsiZ(data, dataLength, sOff + 136, 128);
            bool isGpu;
            bool isIntegrated;
            sensorTypes[s] = ClassifyHwinfoSensor(name, out isGpu, out isIntegrated);
            sensorIsGpu[s] = isGpu;
            sensorIsIntegrated[s] = isIntegrated;
        }

        int bestCpuScore = -1;
        int bestCpuPowerScore = -1;
        var gpuBuckets = new Dictionary<uint, ExtGpuCandidate>();
        var gpuOrder = new List<uint>();

        for (uint r = 0; r < readingCount; r++)
        {
            int rOff = (int)((long)readingOffset + (long)r * (long)readingSize);
            int tReading = BitConverter.ToInt32(data, rOff);
            if (tReading != 1 && tReading != 3 && tReading != 5 && tReading != 7 && tReading != 8) continue;
            uint sensorIndex = BitConverter.ToUInt32(data, rOff + 4);
            if (sensorIndex >= sensorCount) continue;

            string hwType = sensorTypes[sensorIndex];
            if (string.IsNullOrEmpty(hwType)) continue;

            double val = BitConverter.ToDouble(data, rOff + 284);
            if (!IsFiniteDouble(val)) continue;

            string label = ReadAnsiZ(data, dataLength, rOff + 12, 128);
            if (string.IsNullOrWhiteSpace(label))
                label = ReadAnsiZ(data, dataLength, rOff + 140, 128);
            if (string.IsNullOrWhiteSpace(label)) continue;

            string unit = ReadAnsiZ(data, dataLength, rOff + 268, 16);

            if (hwType == "Cpu")
            {
                if (tReading == 1 && IsTempUnit(unit))
                {
                    double tempC = NormalizeTempCelsius(val, unit);
                    if (tempC >= -40.0 && tempC <= 150.0)
                    {
                        int score = ScoreHwinfoCpuTemp(label);
                        if (score > bestCpuScore)
                        {
                            bestCpuScore = score;
                            result.HasCpuTemp = true;
                            result.CpuTempC = tempC;
                            result.CpuTempName = SanitizeLhmName(label);
                            result.CpuSource = "HWiNFO";
                        }
                    }
                }
                else if (tReading == 5 && IsPowerUnit(unit))
                {
                    double watts = val;
                    if (string.Equals((unit ?? "").Trim(), "mw", StringComparison.OrdinalIgnoreCase)) watts /= 1000.0;
                    if (watts >= 0.0 && watts <= 2000.0)
                    {
                        int score = ScoreHwinfoCpuPower(label);
                        if (score > bestCpuPowerScore)
                        {
                            bestCpuPowerScore = score;
                            result.HasCpuPower = true;
                            result.CpuPowerW = watts;
                            result.CpuPowerName = SanitizeLhmName(label);
                            result.CpuPowerSource = "HWiNFO";
                        }
                    }
                }
                continue;
            }

            if (!sensorIsGpu[sensorIndex]) continue;

            ExtGpuCandidate cand;
            if (!gpuBuckets.TryGetValue(sensorIndex, out cand))
            {
                cand = CreateExtGpuCandidate(hwType, sensorIsIntegrated[sensorIndex]);
                gpuOrder.Add(sensorIndex);
            }

            string lower = label.Trim().ToLowerInvariant();
            string unitTrim = (unit ?? "").Trim();

            if (tReading == 7 && unitTrim == "%")
            {
                if (val >= 0.0 && val <= 100.0 &&
                    !lower.Contains("memory") && !lower.Contains("video") && !lower.Contains("bus") &&
                    !lower.Contains("copy") && !lower.Contains("encode") && !lower.Contains("decode") &&
                    !lower.Contains("power") && !lower.Contains("fan") && !lower.Contains("shared") && !lower.Contains("limit"))
                {
                    int score = (lower == "gpu core load" || lower == "gpu core" || lower == "gpu utilization") ? 4 :
                                ((lower == "gpu d3d usage" || lower == "d3d 3d") ? 3 :
                                ((lower == "gpu usage" || lower == "gpu load") ? 2 : 1));
                    if (score > cand.UsageScore)
                    {
                        cand.UsageScore = score;
                        cand.HasUsage = true;
                        cand.Usage = (int)Math.Round(val);
                    }
                }
            }
            else if (tReading == 1 && IsTempUnit(unit))
            {
                double tempC = NormalizeTempCelsius(val, unit);
                if (tempC >= -40.0 && tempC <= 150.0 &&
                    !lower.Contains("memory") && !lower.Contains("vrm") && !lower.Contains("limit") && !lower.Contains("ambient"))
                {
                    int score = (lower == "gpu temperature" || lower == "gpu core" || lower == "gpu edge") ? 4 :
                                ((lower == "gpu package" || lower == "gpu vr soc") ? 3 :
                                ((lower.Contains("hot spot") || lower.Contains("hotspot") || lower.Contains("junction")) ? 2 : 1));
                    if (score > cand.TempScore)
                    {
                        cand.TempScore = score;
                        cand.TempC = (int)Math.Round(tempC);
                    }
                }
            }
            else if ((tReading == 7 || tReading == 8) && IsMemoryUnit(unit))
            {
                double mib = NormalizeMemoryMiB(val, unit, "SmallData");
                if (mib >= 0.0 && !lower.Contains("shared") && !lower.Contains("system"))
                {
                    if (lower.Contains("free") && lower.Contains("memory"))
                    {
                        if (cand.VramFreeMiB < 0) cand.VramFreeMiB = (int)Math.Round(mib);
                    }
                    else
                    {
                        int usedScore = (lower.Contains("d3d memory dedicated") || lower.Contains("dedicated memory used") || lower.Contains("memory dedicated")) ? 3 :
                                        ((lower.Contains("gpu memory allocated") || lower.Contains("memory allocated")) ? 2 :
                                        ((lower.Contains("gpu memory used") || lower.Contains("memory used")) ? 1 : -1));
                        if (usedScore >= 0 && usedScore > cand.VramUsedScore)
                        {
                            cand.VramUsedScore = usedScore;
                            cand.VramUsedMiB = (int)Math.Round(mib);
                        }

                        int totalScore = (lower.Contains("gpu memory total") || lower.Contains("d3d dedicated memory total") || lower.Contains("dedicated memory total")) ? 3 :
                                         (lower.Contains("memory total") ? 1 : -1);
                        if (totalScore >= 0 && mib > 0.0 && totalScore > cand.VramTotalScore)
                        {
                            cand.VramTotalScore = totalScore;
                            cand.VramTotalMiB = (int)Math.Round(mib);
                        }
                    }
                }
            }
            else if (tReading == 5 && IsPowerUnit(unit))
            {
                double watts = val;
                if (string.Equals(unitTrim, "mw", StringComparison.OrdinalIgnoreCase)) watts /= 1000.0;
                if (watts >= 0.0 && watts <= 2000.0 &&
                    !lower.Contains("pcie") && !lower.Contains("8-pin") && !lower.Contains("16-pin") &&
                    !lower.Contains("12vhpwr") && !lower.Contains("limit") && !lower.Contains("maximum") &&
                    !lower.Contains("average") && !lower.Contains("input") && !lower.Contains("nvvdd") &&
                    !lower.Contains("fbvdd") && !lower.Contains("memory") && !lower.Contains("rail") && !lower.Contains("connector"))
                {
                    int score = (lower == "gpu power" || lower == "gpu power (total)" || lower == "gpu total power" ||
                                 lower == "gpu package power" || lower == "gpu board power") ? 4 :
                                ((lower == "gpu chip power" || lower == "gpu core power" || lower == "gpu asic power" || lower == "gpu ppt") ? 3 :
                                (lower.Contains("gpu") ? 1 : -1));
                    if (score > cand.PowerScore)
                    {
                        cand.PowerScore = score;
                        cand.PowerW = (int)Math.Round(watts);
                    }
                }
            }
            else if (tReading == 3 || lower.Contains("fan"))
            {
                if (unitTrim == "%" && val >= 0.0 && val <= 100.0)
                {
                    int score = (lower == "gpu fan" || lower == "gpu fan1") ? 2 : 1;
                    if (score > cand.FanPctScore)
                    {
                        cand.FanPctScore = score;
                        cand.FanPct = (int)Math.Round(val);
                    }
                }
                else if (tReading == 3 || string.Equals(unitTrim, "rpm", StringComparison.OrdinalIgnoreCase))
                {
                    if (val >= 0.0)
                    {
                        int score = (lower == "gpu fan" || lower == "gpu fan1") ? 2 : 1;
                        if (score > cand.FanRpmScore)
                        {
                            cand.FanRpmScore = score;
                            cand.FanRpm = (int)Math.Round(val);
                        }
                    }
                }
            }

            gpuBuckets[sensorIndex] = cand;
        }

        ExtGpuCandidate chosen = CreateExtGpuCandidate("", false);
        int chosenRank = -1;
        for (int i = 0; i < gpuOrder.Count; i++)
        {
            ExtGpuCandidate cand = gpuBuckets[gpuOrder[i]];
            if (!cand.HasUsage) continue;
            int rank = (cand.IsIntegrated || string.Equals(cand.HardwareType, "GpuIntel", StringComparison.OrdinalIgnoreCase)) ? 1 : 2;
            if (rank > chosenRank)
            {
                chosen = cand;
                chosenRank = rank;
            }
        }

        if (chosen.HasUsage)
        {
            if (chosen.VramTotalMiB < 0 && chosen.VramUsedMiB >= 0 && chosen.VramFreeMiB >= 0 && (chosen.VramUsedMiB + chosen.VramFreeMiB) > 0)
                chosen.VramTotalMiB = chosen.VramUsedMiB + chosen.VramFreeMiB;

            result.HasGpu = true;
            result.GpuUsage = chosen.Usage;
            result.GpuVramUsedMiB = chosen.VramUsedMiB;
            result.GpuVramTotalMiB = chosen.VramTotalMiB;
            result.GpuTempC = chosen.TempC;
            result.GpuPowerW = chosen.PowerW;
            if (chosen.FanPct >= 0)
            {
                result.GpuFan = chosen.FanPct;
                result.GpuFanUnit = "%";
            }
            else if (chosen.FanRpm >= 0)
            {
                result.GpuFan = chosen.FanRpm;
                result.GpuFanUnit = "RPM";
            }
            result.GpuSource = "HWiNFO";
        }

        return result;
    }

    static LhmTelemetryResult ReadHWiNFOTelemetry(long nowUnixSeconds)
    {
        const int maxBytes = 4 * 1024 * 1024;
        DateTime nowUtc = DateTime.UtcNow;
        lock (extSharedBufLock)
        {
            if (!EnsureExtShmOpen(hwinfoShm, HwinfoMapNames, nowUtc)) return EmptyTelemetryResult();
            try
            {
                if (hwinfoShm.RegionSize < 44) { hwinfoShm.Unmap(); hwinfoShm.NextRetryUtc = nowUtc.AddSeconds(15); return EmptyTelemetryResult(); }
                Marshal.Copy(hwinfoShm.View, extHeaderBuf, 0, 44);
                uint signature = BitConverter.ToUInt32(extHeaderBuf, 0);
                uint version = BitConverter.ToUInt32(extHeaderBuf, 4);
                long pollTime = BitConverter.ToInt64(extHeaderBuf, 12);
                if (signature != HwinfoSignature || version < 1u ||
                    (nowUnixSeconds > 0 && pollTime > 0 && (nowUnixSeconds - pollTime > 15 || pollTime - nowUnixSeconds > 30)))
                {
                    hwinfoShm.Unmap();
                    hwinfoShm.NextRetryUtc = nowUtc.AddSeconds(10);
                    return EmptyTelemetryResult();
                }
                if (hwinfoShm.HasLastTime && pollTime != 0 && pollTime == hwinfoShm.LastTime)
                    return hwinfoShm.CachedResult;

                uint sensorOffset = BitConverter.ToUInt32(extHeaderBuf, 20);
                uint sensorSize = BitConverter.ToUInt32(extHeaderBuf, 24);
                uint sensorCount = BitConverter.ToUInt32(extHeaderBuf, 28);
                uint readingOffset = BitConverter.ToUInt32(extHeaderBuf, 32);
                uint readingSize = BitConverter.ToUInt32(extHeaderBuf, 36);
                uint readingCount = BitConverter.ToUInt32(extHeaderBuf, 40);
                long sensorEnd = (long)sensorOffset + (long)sensorCount * (long)sensorSize;
                long readingEnd = (long)readingOffset + (long)readingCount * (long)readingSize;
                long needed = Math.Max(44L, Math.Max(sensorEnd, readingEnd));
                if (needed > maxBytes || (ulong)needed > hwinfoShm.RegionSize)
                    return EmptyTelemetryResult();

                byte[] buf;
                int len = CopyExtShmSlice(hwinfoShm.View, hwinfoShm.RegionSize, maxBytes, (int)needed, out buf);
                LhmTelemetryResult parsed = ParseHWiNFOBuffer(buf, len, nowUnixSeconds);
                hwinfoShm.HasLastTime = pollTime != 0;
                hwinfoShm.LastTime = pollTime;
                hwinfoShm.CachedResult = parsed;
                return parsed;
            }
            catch
            {
                hwinfoShm.Unmap();
                hwinfoShm.NextRetryUtc = nowUtc.AddSeconds(15);
                return EmptyTelemetryResult();
            }
        }
    }

    static string ClassifyAfterburnerVendor(string deviceAndFamily, string gpuId)
    {
        string combined = ((deviceAndFamily ?? "") + " " + (gpuId ?? "")).ToLowerInvariant();
        if (combined.Contains("ven_10de") || combined.Contains("nvidia") || combined.Contains("geforce") ||
            combined.Contains("rtx") || combined.Contains("gtx") || combined.Contains("quadro"))
            return "GpuNvidia";
        if (combined.Contains("ven_1002") || combined.Contains("amd") || combined.Contains("radeon") || combined.Contains("ati"))
            return "GpuAmd";
        if (combined.Contains("ven_8086") || combined.Contains("intel") || combined.Contains("arc") ||
            combined.Contains("uhd") || combined.Contains("iris"))
            return "GpuIntel";
        return "GpuOther";
    }

    internal static LhmTelemetryResult ParseAfterburnerBuffer(byte[] data, long nowUnixSeconds)
    {
        return ParseAfterburnerBuffer(data, data != null ? data.Length : 0, nowUnixSeconds);
    }

    internal static LhmTelemetryResult ParseAfterburnerBuffer(byte[] data, int dataLength, long nowUnixSeconds)
    {
        LhmTelemetryResult result = EmptyTelemetryResult();
        if (data == null || dataLength > data.Length || dataLength < 24) return result;

        uint signature = BitConverter.ToUInt32(data, 0);
        if (signature != MahmSignature) return result;

        uint version = BitConverter.ToUInt32(data, 4);
        uint headerSize = BitConverter.ToUInt32(data, 8);
        uint numEntries = BitConverter.ToUInt32(data, 12);
        uint entrySize = BitConverter.ToUInt32(data, 16);
        uint time = BitConverter.ToUInt32(data, 20);

        if (headerSize < 24 || entrySize < 1316 || numEntries > 4096) return result;
        if (nowUnixSeconds > 0 && time > 0 && (nowUnixSeconds - (long)time > 15 || (long)time - nowUnixSeconds > 30))
            return result;

        long entriesEnd = (long)headerSize + (long)numEntries * (long)entrySize;
        if (entriesEnd > dataLength) return result;

        result.Reachable = true;

        var gpuBuckets = new Dictionary<uint, ExtGpuCandidate>();
        var gpuOrder = new List<uint>();

        if (version >= 0x00020000u && headerSize >= 32)
        {
            uint numGpuEntries = BitConverter.ToUInt32(data, 24);
            uint gpuEntrySize = BitConverter.ToUInt32(data, 28);
            if (numGpuEntries > 0 && numGpuEntries <= 64 && gpuEntrySize >= 1304 &&
                entriesEnd + (long)numGpuEntries * (long)gpuEntrySize <= dataLength)
            {
                for (uint g = 0; g < numGpuEntries; g++)
                {
                    int gOff = (int)(entriesEnd + (long)g * (long)gpuEntrySize);
                    string gpuId = ReadAnsiZ(data, dataLength, gOff, 260);
                    string family = ReadAnsiZ(data, dataLength, gOff + 260, 260);
                    string device = ReadAnsiZ(data, dataLength, gOff + 520, 260);
                    uint memKb = BitConverter.ToUInt32(data, gOff + 1300);

                    string hwType = ClassifyAfterburnerVendor(device + " " + family, gpuId);
                    bool isInt = IsIntegratedGpuName(device + " " + family);
                    ExtGpuCandidate cand = CreateExtGpuCandidate(hwType, isInt);
                    if (memKb >= 65536u)
                    {
                        cand.VramTotalMiB = (int)Math.Round(memKb / 1024.0);
                        cand.VramTotalScore = 2;
                    }
                    gpuBuckets[g] = cand;
                    gpuOrder.Add(g);
                }
            }
        }

        int bestCpuScore = -1;
        int bestCpuPowerScore = -1;
        for (uint i = 0; i < numEntries; i++)
        {
            int eOff = (int)((long)headerSize + (long)i * (long)entrySize);
            string srcName = ReadAnsiZ(data, dataLength, eOff, 260);
            if (string.IsNullOrWhiteSpace(srcName)) continue;
            string srcUnits = ReadAnsiZ(data, dataLength, eOff + 260, 260);
            float fData = BitConverter.ToSingle(data, eOff + 1300);
            if (float.IsNaN(fData) || float.IsInfinity(fData) || Math.Abs(fData) >= MahmInvalidThreshold)
                continue;

            uint dwGpu;
            if (version >= 0x00020000u && entrySize >= 1324)
            {
                dwGpu = BitConverter.ToUInt32(data, eOff + 1316);
            }
            else
            {
                string lowName = srcName.Trim().ToLowerInvariant();
                if (lowName.StartsWith("cpu") || lowName.StartsWith("ram") || lowName.StartsWith("pagefile") ||
                    lowName.StartsWith("commit") || lowName.Contains("framerate") || lowName.Contains("frametime"))
                {
                    dwGpu = 0xFFFFFFFFu;
                }
                else
                {
                    Match gm = Regex.Match(lowName, @"^gpu(\d+)\s+");
                    uint parsedGpu;
                    if (gm.Success && uint.TryParse(gm.Groups[1].Value, out parsedGpu) && parsedGpu >= 1)
                        dwGpu = parsedGpu - 1u;
                    else
                        dwGpu = 0u;
                }
            }

            string lower = srcName.Trim().ToLowerInvariant();
            string unitTrim = (srcUnits ?? "").Trim();

            if (dwGpu == 0xFFFFFFFFu)
            {
                if (IsTempUnit(srcUnits))
                {
                    double tempC = NormalizeTempCelsius(fData, srcUnits);
                    if (tempC >= -40.0 && tempC <= 150.0 && !lower.Contains("distance to tjmax") && !lower.Contains("limit"))
                    {
                        int score = -1;
                        if (lower == "cpu temperature" || lower == "cpu package") score = 4;
                        else if (lower.Contains("tctl") || lower.Contains("tdie")) score = 3;
                        else if (Regex.IsMatch(lower, @"^cpu\d+\s+temperature$")) score = 1;
                        if (score > bestCpuScore)
                        {
                            bestCpuScore = score;
                            result.HasCpuTemp = true;
                            result.CpuTempC = tempC;
                            result.CpuTempName = SanitizeLhmName(srcName);
                            result.CpuSource = "Afterburner";
                        }
                    }
                }
                else if (IsPowerUnit(srcUnits))
                {
                    double watts = fData;
                    if (string.Equals(unitTrim, "mw", StringComparison.OrdinalIgnoreCase)) watts /= 1000.0;
                    if (watts >= 0.0 && watts <= 2000.0 &&
                        !lower.Contains("limit") && !lower.Contains("gpu") && !lower.Contains("ram") &&
                        !lower.Contains("dram") && !lower.Contains("soc") && !lower.Contains("max") && !lower.Contains("avg"))
                    {
                        int score = -1;
                        if (lower == "cpu power" || lower == "cpu package power" || lower == "cpu package") score = 4;
                        else if (lower == "cpu ppt" || lower.Contains("cpu package")) score = 3;
                        else if (lower.Contains("cpu") && lower.Contains("power")) score = 2;
                        if (score > bestCpuPowerScore)
                        {
                            bestCpuPowerScore = score;
                            result.HasCpuPower = true;
                            result.CpuPowerW = watts;
                            result.CpuPowerName = SanitizeLhmName(srcName);
                            result.CpuPowerSource = "Afterburner";
                        }
                    }
                }
                continue;
            }

            if (dwGpu >= 64u) continue;

            ExtGpuCandidate cand;
            if (!gpuBuckets.TryGetValue(dwGpu, out cand))
            {
                cand = CreateExtGpuCandidate("GpuOther", false);
                gpuOrder.Add(dwGpu);
            }

            string norm = StripGpuPrefix(lower);

            if (unitTrim == "%" && fData >= 0.0f && fData <= 100.0f &&
                !norm.Contains("fb") && !norm.Contains("vid") && !norm.Contains("bus") &&
                !norm.Contains("memory") && !norm.Contains("cpu") && !norm.Contains("ram") &&
                !norm.Contains("pagefile") && !norm.Contains("power") && !norm.Contains("fan"))
            {
                int score = (norm == "gpu usage" || norm == "usage") ? 3 : -1;
                if (score > cand.UsageScore)
                {
                    cand.UsageScore = score;
                    cand.HasUsage = true;
                    cand.Usage = (int)Math.Round(fData);
                }
            }
            else if (IsTempUnit(srcUnits))
            {
                double tempC = NormalizeTempCelsius(fData, srcUnits);
                if (tempC >= -40.0 && tempC <= 150.0 &&
                    !norm.Contains("pcb") && !norm.Contains("memory") && !norm.Contains("vrm") && !norm.Contains("limit"))
                {
                    int score = (norm == "gpu temperature" || norm == "temperature") ? 4 :
                                ((norm == "gpu temperature 2" || norm.Contains("hot spot") || norm.Contains("hotspot")) ? 2 : -1);
                    if (score > cand.TempScore)
                    {
                        cand.TempScore = score;
                        cand.TempC = (int)Math.Round(tempC);
                    }
                }
            }
            else if (IsMemoryUnit(srcUnits))
            {
                double mib = NormalizeMemoryMiB(fData, srcUnits, "SmallData");
                if (mib >= 0.0 && !norm.Contains("process") && !norm.Contains("ram") &&
                    !norm.Contains("pagefile") && !norm.Contains("shared") && !norm.Contains("clock"))
                {
                    int score = (norm.Contains("dedicated") && norm.Contains("memory")) ? 3 :
                                ((norm == "memory usage" || norm == "gpu memory usage") ? 2 : -1);
                    if (score > cand.VramUsedScore)
                    {
                        cand.VramUsedScore = score;
                        cand.VramUsedMiB = (int)Math.Round(mib);
                    }
                }
            }
            else if (IsPowerUnit(srcUnits))
            {
                double watts = fData;
                if (string.Equals(unitTrim, "mw", StringComparison.OrdinalIgnoreCase)) watts /= 1000.0;
                if (watts >= 0.0 && watts <= 2000.0 && !norm.Contains("cpu") && !norm.Contains("limit"))
                {
                    int score = (norm == "power" || norm == "gpu power" || norm == "gpu package power") ? 3 : -1;
                    if (score > cand.PowerScore)
                    {
                        cand.PowerScore = score;
                        cand.PowerW = (int)Math.Round(watts);
                    }
                }
            }
            else if (norm.Contains("fan"))
            {
                if (unitTrim == "%" && !norm.Contains("tachometer") && fData >= 0.0f && fData <= 100.0f)
                {
                    int score = (norm == "fan speed" || norm == "gpu fan speed") ? 3 : (norm == "fan speed 1" ? 2 : 1);
                    if (score > cand.FanPctScore)
                    {
                        cand.FanPctScore = score;
                        cand.FanPct = (int)Math.Round(fData);
                    }
                }
                else if (string.Equals(unitTrim, "rpm", StringComparison.OrdinalIgnoreCase) && fData >= 0.0f)
                {
                    int score = (norm == "fan tachometer" || norm == "gpu fan tachometer") ? 2 : 1;
                    if (score > cand.FanRpmScore)
                    {
                        cand.FanRpmScore = score;
                        cand.FanRpm = (int)Math.Round(fData);
                    }
                }
            }

            gpuBuckets[dwGpu] = cand;
        }

        ExtGpuCandidate chosen = CreateExtGpuCandidate("", false);
        int chosenRank = -1;
        for (int i = 0; i < gpuOrder.Count; i++)
        {
            ExtGpuCandidate cand = gpuBuckets[gpuOrder[i]];
            if (!cand.HasUsage) continue;
            int rank = (cand.IsIntegrated || string.Equals(cand.HardwareType, "GpuIntel", StringComparison.OrdinalIgnoreCase)) ? 1 : 2;
            if (rank > chosenRank)
            {
                chosen = cand;
                chosenRank = rank;
            }
        }

        if (chosen.HasUsage)
        {
            result.HasGpu = true;
            result.GpuUsage = chosen.Usage;
            result.GpuVramUsedMiB = chosen.VramUsedMiB;
            result.GpuVramTotalMiB = chosen.VramTotalMiB;
            result.GpuTempC = chosen.TempC;
            result.GpuPowerW = chosen.PowerW;
            if (chosen.FanPct >= 0)
            {
                result.GpuFan = chosen.FanPct;
                result.GpuFanUnit = "%";
            }
            else if (chosen.FanRpm >= 0)
            {
                result.GpuFan = chosen.FanRpm;
                result.GpuFanUnit = "RPM";
            }
            result.GpuSource = "Afterburner";
        }

        return result;
    }

    static LhmTelemetryResult ReadAfterburnerTelemetry(long nowUnixSeconds)
    {
        const int maxBytes = 4 * 1024 * 1024;
        DateTime nowUtc = DateTime.UtcNow;
        lock (extSharedBufLock)
        {
            if (!EnsureExtShmOpen(afterburnerShm, AfterburnerMapNames, nowUtc)) return EmptyTelemetryResult();
            try
            {
                if (afterburnerShm.RegionSize < 32) { afterburnerShm.Unmap(); afterburnerShm.NextRetryUtc = nowUtc.AddSeconds(15); return EmptyTelemetryResult(); }
                Marshal.Copy(afterburnerShm.View, extHeaderBuf, 0, 32);
                uint signature = BitConverter.ToUInt32(extHeaderBuf, 0);
                uint version = BitConverter.ToUInt32(extHeaderBuf, 4);
                uint headerSize = BitConverter.ToUInt32(extHeaderBuf, 8);
                uint numEntries = BitConverter.ToUInt32(extHeaderBuf, 12);
                uint entrySize = BitConverter.ToUInt32(extHeaderBuf, 16);
                uint time = BitConverter.ToUInt32(extHeaderBuf, 20);
                if (signature != MahmSignature || headerSize < 24 || entrySize < 1316 || numEntries > 4096 ||
                    (nowUnixSeconds > 0 && time > 0 && (nowUnixSeconds - (long)time > 15 || (long)time - nowUnixSeconds > 30)))
                {
                    afterburnerShm.Unmap();
                    afterburnerShm.NextRetryUtc = nowUtc.AddSeconds(10);
                    return EmptyTelemetryResult();
                }
                if (afterburnerShm.HasLastTime && time != 0 && (long)time == afterburnerShm.LastTime)
                    return afterburnerShm.CachedResult;

                long needed = (long)headerSize + (long)numEntries * (long)entrySize;
                if (version >= 0x00020000u && headerSize >= 32)
                {
                    uint numGpuEntries = BitConverter.ToUInt32(extHeaderBuf, 24);
                    uint gpuEntrySize = BitConverter.ToUInt32(extHeaderBuf, 28);
                    if (numGpuEntries > 0 && numGpuEntries <= 64 && gpuEntrySize >= 1304)
                        needed += (long)numGpuEntries * (long)gpuEntrySize;
                }
                if (needed > maxBytes || (ulong)needed > afterburnerShm.RegionSize)
                    return EmptyTelemetryResult();

                byte[] buf;
                int len = CopyExtShmSlice(afterburnerShm.View, afterburnerShm.RegionSize, maxBytes, (int)needed, out buf);
                LhmTelemetryResult parsed = ParseAfterburnerBuffer(buf, len, nowUnixSeconds);
                afterburnerShm.HasLastTime = time != 0;
                afterburnerShm.LastTime = time;
                afterburnerShm.CachedResult = parsed;
                return parsed;
            }
            catch
            {
                afterburnerShm.Unmap();
                afterburnerShm.NextRetryUtc = nowUtc.AddSeconds(15);
                return EmptyTelemetryResult();
            }
        }
    }

    static string StripGpuPrefix(string lower)
    {
        if (lower.Length > 4 && lower[0] == 'g' && lower[1] == 'p' && lower[2] == 'u')
        {
            int i = 3;
            while (i < lower.Length && lower[i] >= '0' && lower[i] <= '9') i++;
            if (i > 3 && i < lower.Length && char.IsWhiteSpace(lower[i]))
            {
                while (i < lower.Length && char.IsWhiteSpace(lower[i])) i++;
                return lower.Substring(i);
            }
        }
        return lower;
    }

    static void MergeExternalTelemetry(ref LhmTelemetryResult combined, LhmTelemetryResult src, bool needGpu)
    {
        if (src.Reachable) combined.Reachable = true;
        if (!combined.HasCpuTemp && src.HasCpuTemp)
        {
            combined.HasCpuTemp = true;
            combined.CpuTempC = src.CpuTempC;
            combined.CpuTempName = src.CpuTempName;
            combined.CpuSource = src.CpuSource;
        }
        if (!combined.HasCpuPower && src.HasCpuPower)
        {
            combined.HasCpuPower = true;
            combined.CpuPowerW = src.CpuPowerW;
            combined.CpuPowerName = src.CpuPowerName;
            combined.CpuPowerSource = src.CpuPowerSource;
        }
        if (needGpu && !combined.HasGpu && src.HasGpu)
        {
            combined.HasGpu = true;
            combined.GpuUsage = src.GpuUsage;
            combined.GpuVramUsedMiB = src.GpuVramUsedMiB;
            combined.GpuVramTotalMiB = src.GpuVramTotalMiB;
            combined.GpuTempC = src.GpuTempC;
            combined.GpuPowerW = src.GpuPowerW;
            combined.GpuFan = src.GpuFan;
            combined.GpuFanUnit = src.GpuFanUnit;
            combined.GpuSource = src.GpuSource;
        }
    }

    internal static LhmTelemetryResult SelectAutoExternalTelemetry(LhmTelemetryResult hwinfo, LhmTelemetryResult afterburner, LhmTelemetryResult lhm, bool needGpu)
    {
        LhmTelemetryResult combined = EmptyTelemetryResult();
        MergeExternalTelemetry(ref combined, hwinfo, needGpu);
        MergeExternalTelemetry(ref combined, afterburner, needGpu);
        MergeExternalTelemetry(ref combined, lhm, needGpu);
        return combined;
    }

    internal static ExternalPollOutcome TryReadFastExternalTelemetry(TelemetryConfig cfg, bool needExternalGpu, long nowUnixSeconds)
    {
        var outcome = new ExternalPollOutcome { Telemetry = EmptyTelemetryResult(), LhmTried = false, LhmReachable = false };
        if (cfg.Provider == "hwinfo")
        {
            outcome.Telemetry = ReadHWiNFOTelemetry(nowUnixSeconds);
            return outcome;
        }
        if (cfg.Provider == "afterburner")
        {
            outcome.Telemetry = ReadAfterburnerTelemetry(nowUnixSeconds);
            return outcome;
        }
        if (cfg.Provider == "auto")
        {
            LhmTelemetryResult combined = EmptyTelemetryResult();
            MergeExternalTelemetry(ref combined, ReadHWiNFOTelemetry(nowUnixSeconds), needExternalGpu);
            if (!(combined.HasCpuTemp && combined.HasCpuPower && (!needExternalGpu || combined.HasGpu)))
                MergeExternalTelemetry(ref combined, ReadAfterburnerTelemetry(nowUnixSeconds), needExternalGpu);
            outcome.Telemetry = combined;
        }
        return outcome;
    }

    static async Task<ExternalPollOutcome> ReadExternalTelemetryAsync(TelemetryConfig cfg, bool needExternalGpu, bool allowLhmNow, long nowUnixSeconds)
    {
        var outcome = new ExternalPollOutcome { Telemetry = EmptyTelemetryResult() };
        if (cfg.Provider == "hwinfo")
        {
            outcome.Telemetry = ReadHWiNFOTelemetry(nowUnixSeconds);
            return outcome;
        }
        if (cfg.Provider == "afterburner")
        {
            outcome.Telemetry = ReadAfterburnerTelemetry(nowUnixSeconds);
            return outcome;
        }
        if (cfg.Provider == "lhm")
        {
            if (allowLhmNow)
            {
                outcome.LhmTried = true;
                outcome.Telemetry = await ReadLhmTelemetryAsync(cfg);
                outcome.LhmReachable = outcome.Telemetry.Reachable;
            }
            return outcome;
        }

        // Auto order: HWiNFO -> MSI Afterburner -> LibreHardwareMonitor
        LhmTelemetryResult combined = EmptyTelemetryResult();
        MergeExternalTelemetry(ref combined, ReadHWiNFOTelemetry(nowUnixSeconds), needExternalGpu);
        if (combined.HasCpuTemp && combined.HasCpuPower && (!needExternalGpu || combined.HasGpu))
        {
            outcome.Telemetry = combined;
            return outcome;
        }

        MergeExternalTelemetry(ref combined, ReadAfterburnerTelemetry(nowUnixSeconds), needExternalGpu);
        if (combined.HasCpuTemp && combined.HasCpuPower && (!needExternalGpu || combined.HasGpu))
        {
            outcome.Telemetry = combined;
            return outcome;
        }

        bool onlyMissingSecondary = combined.HasCpuTemp && (!needExternalGpu || combined.HasGpu) && !combined.HasCpuPower;
        if (allowLhmNow && (!onlyMissingSecondary || DateTime.UtcNow >= nextPartialLhmProbeUtc))
        {
            outcome.LhmTried = true;
            LhmTelemetryResult lhm = await ReadLhmTelemetryAsync(cfg);
            outcome.LhmReachable = lhm.Reachable;
            MergeExternalTelemetry(ref combined, lhm, needExternalGpu);
            if (onlyMissingSecondary && !combined.HasCpuPower)
                nextPartialLhmProbeUtc = DateTime.UtcNow.AddSeconds(15);
            else if (combined.HasCpuPower)
                nextPartialLhmProbeUtc = DateTime.MinValue;
        }

        outcome.Telemetry = combined;
        return outcome;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct PerformanceInformation
    {
        public uint cb;
        public UIntPtr CommitTotal, CommitLimit, CommitPeak, PhysicalTotal, PhysicalAvailable, SystemCache, KernelTotal, KernelPaged, KernelNonpaged, PageSize;
        public uint HandleCount, ProcessCount, ThreadCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct EnumPageFileInformation
    {
        public uint cb;
        public uint Reserved;
        public UIntPtr TotalSize;
        public UIntPtr TotalInUse;
        public UIntPtr PeakUsage;
    }

    delegate bool EnumPageFilesProc(IntPtr context, ref EnumPageFileInformation info, [MarshalAs(UnmanagedType.LPWStr)] string file);
    [DllImport("psapi.dll", SetLastError = true)] static extern bool GetPerformanceInfo(out PerformanceInformation info, uint size);
    [DllImport("psapi.dll", EntryPoint = "EnumPageFilesW", SetLastError = true)] static extern bool EnumPageFiles(EnumPageFilesProc callback, IntPtr context);

    static readonly uint PerfInfoSize = (uint)Marshal.SizeOf(typeof(PerformanceInformation));
    [ThreadStatic] static ulong pfPageSize;
    [ThreadStatic] static ulong pfUsedBytes;
    [ThreadStatic] static ulong pfTotalBytes;
    static readonly EnumPageFilesProc PageFileCallback = OnEnumPageFile;

    static bool OnEnumPageFile(IntPtr context, ref EnumPageFileInformation info, string file)
    {
        pfUsedBytes += info.TotalInUse.ToUInt64() * pfPageSize;
        pfTotalBytes += info.TotalSize.ToUInt64() * pfPageSize;
        return true;
    }

    static string ReadPageFile()
    {
        try
        {
            PerformanceInformation perf = new PerformanceInformation();
            perf.cb = PerfInfoSize;
            if (!GetPerformanceInfo(out perf, perf.cb)) return null;
            ulong pageSize = perf.PageSize.ToUInt64();
            if (pageSize == 0) return null;
            pfPageSize = pageSize;
            pfUsedBytes = 0;
            pfTotalBytes = 0;
            if (!EnumPageFiles(PageFileCallback, IntPtr.Zero)) return null;
            return pfUsedBytes.ToString(CultureInfo.InvariantCulture) + "," + pfTotalBytes.ToString(CultureInfo.InvariantCulture);
        }
        catch { return null; }
    }

    static bool nvmlMissing = false;
    static bool nvmlPowerUnsupported = false;
    static bool nvmlFanUnsupported = false;

    static bool NvmlInit()
    {
        if (nvmlMissing) return false;
        try
        {
            if (!nvmlInitialized)
            {
                if (nvmlInit_v2() != 0) return false;
                nvmlInitialized = true;
            }
            if (nvmlDeviceGetHandleByIndex_v2(0, out gpuDev) == 0)
            {
                nvmlPowerUnsupported = false;
                nvmlFanUnsupported = false;
                return true;
            }
            GpuFailed();
            return false;
        }
        catch (DllNotFoundException)
        {
            nvmlMissing = true;
            GpuFailed();
            return false;
        }
        catch { GpuFailed(); return false; }
    }

    // Same column order the old nvidia-smi query used, plus power (W) and fan (%):
    // "usage, vramUsedMiB, vramTotalMiB, tempC, powerW, fanPercent"   (fan = -1 when unsupported)
    static string ReadGpu()
    {
        try
        {
            NvUtil u; NvMem m; uint temp = 0, mw = 0, fan = 0;
            if (nvmlDeviceGetUtilizationRates(gpuDev, out u) != 0 ||
                nvmlDeviceGetMemoryInfo(gpuDev, out m) != 0 || m.total == 0)
                return GpuFailed();
            bool hasTemp = nvmlDeviceGetTemperature(gpuDev, 0, out temp) == 0;
            bool hasPower = false;
            if (!nvmlPowerUnsupported)
            {
                int rc = nvmlDeviceGetPowerUsage(gpuDev, out mw);
                if (rc == 0) hasPower = true;
                else if (rc == 3) nvmlPowerUnsupported = true;
            }
            bool hasFan = false;
            if (!nvmlFanUnsupported)
            {
                int rc = nvmlDeviceGetFanSpeed(gpuDev, out fan);
                if (rc == 0) hasFan = true;
                else if (rc == 3) nvmlFanUnsupported = true;
            }
            return string.Format(CultureInfo.InvariantCulture, "{0}, {1}, {2}, {3}, {4}, {5}",
                u.gpu, m.used / 1048576UL, m.total / 1048576UL, hasTemp ? (int)temp : -1,
                hasPower ? (int)Math.Round(mw / 1000.0) : -1, hasFan ? (int)fan : -1);
        }
        catch { return GpuFailed(); }
    }

    static string GpuFailed()
    {
        if (nvmlInitialized) { try { nvmlShutdown(); } catch { } }
        nvmlInitialized = false;
        gpuDev = IntPtr.Zero;
        return UnavailableGpu;
    }

    // ------------------------------------------------------------------ Network VPN / DNS
    internal static string ClassifyDnsServer(string ip)
    {
        if (string.IsNullOrWhiteSpace(ip)) return "";
        string s = ip.Trim();
        int pct = s.IndexOf('%');
        if (pct > 0) s = s.Substring(0, pct);

        if (s == "1.1.1.1" || s == "1.0.0.1" || s == "1.1.1.2" || s == "1.0.0.2" ||
            s == "1.1.1.3" || s == "1.0.0.3" ||
            string.Equals(s, "2606:4700:4700::1111", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(s, "2606:4700:4700::1001", StringComparison.OrdinalIgnoreCase))
            return "Cloudflare";
        if (s == "8.8.8.8" || s == "8.8.4.4" ||
            string.Equals(s, "2001:4860:4860::8888", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(s, "2001:4860:4860::8844", StringComparison.OrdinalIgnoreCase))
            return "Google";
        if (s == "9.9.9.9" || s == "149.112.112.112" || s == "9.9.9.11" ||
            string.Equals(s, "2620:fe::fe", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(s, "2620:fe::9", StringComparison.OrdinalIgnoreCase))
            return "Quad9";
        if (s == "94.140.14.14" || s == "94.140.15.15" || s == "94.140.14.15" || s == "94.140.15.16")
            return "AdGuard";
        if (s == "208.67.222.222" || s == "208.67.220.220" || s == "208.67.222.123" || s == "208.67.220.123")
            return "OpenDNS";
        if (s == "76.76.2.0" || s == "76.76.10.0" || s == "76.76.2.1" || s == "76.76.2.2")
            return "Control D";
        if (s.StartsWith("45.90.28.", StringComparison.Ordinal) || s.StartsWith("45.90.30.", StringComparison.Ordinal))
            return "NextDNS";
        if (s == "127.0.0.1" || s == "::1")
            return "Local DNS";
        return s;
    }

    internal static string DetectVpnLabel(string name, string description, NetworkInterfaceType type)
    {
        string combined = ((name ?? "") + " " + (description ?? "")).ToLowerInvariant();
        if (combined.Contains("tailscale")) return "Tailscale";
        if (combined.Contains("wireguard")) return "WireGuard";
        if (combined.Contains("cloudflare") && combined.Contains("warp")) return "WARP";
        if (combined.Contains("warp")) return "WARP";
        if (combined.Contains("mullvad")) return "Mullvad";
        if (combined.Contains("nordlynx") || combined.Contains("nordvpn")) return "NordVPN";
        if (combined.Contains("proton")) return "ProtonVPN";
        if (combined.Contains("openvpn")) return "OpenVPN";
        if (combined.Contains("zerotier")) return "ZeroTier";
        if (combined.Contains("expressvpn")) return "ExpressVPN";
        if (combined.Contains("surfshark")) return "Surfshark";
        if (combined.Contains("windscribe")) return "Windscribe";
        if (combined.Contains("anyconnect")) return "AnyConnect";
        if (combined.Contains("globalprotect")) return "GlobalProtect";
        if (combined.Contains("fortinet") || combined.Contains("forticlient")) return "FortiVPN";
        if (combined.Contains("wintun") || combined.Contains("tap-windows") || combined.Contains("vpn"))
            return "VPN";
        if (type == NetworkInterfaceType.Tunnel || type == NetworkInterfaceType.Ppp)
            return "VPN";
        return "";
    }

    static string ReadInterfaceDnsMode(string nicId, bool isIpv6)
    {
        if (string.IsNullOrWhiteSpace(nicId)) return "dhcp";
        try
        {
            string subKey = isIpv6
                ? @"SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\" + nicId
                : @"SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\" + nicId;
            using (RegistryKey key = Registry.LocalMachine.OpenSubKey(subKey, false))
            {
                if (key == null) return "dhcp";
                string ns = key.GetValue("NameServer") as string;
                if (!string.IsNullOrWhiteSpace(ns)) return "static";
            }
        }
        catch { }
        return "dhcp";
    }

    internal static string ReadNetworkSnapshotBody()
    {
        NetworkInterface[] nics = null;
        try { nics = NetworkInterface.GetAllNetworkInterfaces(); }
        catch { }
        return ReadNetworkSnapshotBody(nics);
    }

    internal static string ReadNetworkSnapshotBody(NetworkInterface[] nics)
    {
        string vpnName = "";
        string primaryDns = "";
        string primaryNicId = "";
        bool primaryIsIpv6 = false;
        var allDns = new List<string>();
        var seenDns = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        try
        {
            if (nics == null) nics = NetworkInterface.GetAllNetworkInterfaces();
            int bestScore = -1;
            for (int i = 0; i < nics.Length; i++)
            {
                NetworkInterface nic = nics[i];
                if (nic.OperationalStatus != OperationalStatus.Up) continue;
                if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;

                string label = DetectVpnLabel(nic.Name, nic.Description, nic.NetworkInterfaceType);
                if (!string.IsNullOrEmpty(label) && string.IsNullOrEmpty(vpnName))
                    vpnName = label;

                IPInterfaceProperties props;
                try { props = nic.GetIPProperties(); }
                catch { continue; }
                if (props == null) continue;

                bool hasGateway = props.GatewayAddresses != null && props.GatewayAddresses.Count > 0;
                int score = (hasGateway ? 10 : 0) + (!string.IsNullOrEmpty(label) ? 5 : 0);
                if (props.DnsAddresses == null || props.DnsAddresses.Count == 0) continue;

                string candidateV4 = null;
                string candidateV6 = null;
                var nicDns = new List<string>();
                for (int j = 0; j < props.DnsAddresses.Count; j++)
                {
                    IPAddress addr = props.DnsAddresses[j];
                    if (addr == null) continue;
                    string text = addr.ToString();
                    if (text.StartsWith("fec0:", StringComparison.OrdinalIgnoreCase)) continue;
                    if (addr.AddressFamily == AddressFamily.InterNetwork && candidateV4 == null)
                        candidateV4 = text;
                    else if (addr.AddressFamily == AddressFamily.InterNetworkV6 && candidateV6 == null)
                        candidateV6 = text;
                    if (seenDns.Add(text)) nicDns.Add(text);
                }

                string chosen = candidateV4 ?? candidateV6;
                if (!string.IsNullOrEmpty(chosen) && score > bestScore)
                {
                    bestScore = score;
                    primaryDns = chosen;
                    primaryNicId = nic.Id;
                    primaryIsIpv6 = (candidateV4 == null && candidateV6 != null);
                }
                for (int j = 0; j < nicDns.Count; j++)
                    allDns.Add(nicDns[j]);
            }
        }
        catch { }

        string friendlyDns = ClassifyDnsServer(primaryDns);
        string dnsMode = ReadInterfaceDnsMode(primaryNicId, primaryIsIpv6);
        return "VPN=" + (!string.IsNullOrEmpty(vpnName) ? "1" : "0") +
               "\nVPNNAME=" + vpnName +
               "\nDNS=" + friendlyDns +
               "\nDNSRAW=" + string.Join(",", allDns.ToArray()) +
               "\nDNSMODE=" + dnsMode;
    }

    internal static bool ParseDnsCommandArgs(string[] args, out bool isAuto, out string primaryIp, out string secondaryIp, out bool isIpv6)
    {
        isAuto = false;
        primaryIp = "";
        secondaryIp = "";
        isIpv6 = false;
        if (args == null || args.Length < 2 || args.Length > 3) return false;

        string cmd = (args[0] ?? "").Trim().ToLowerInvariant();
        if (cmd != "setdns" && cmd != "applydns") return false;

        string arg1 = (args[1] ?? "").Trim();
        if (string.Equals(arg1, "auto", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(arg1, "dhcp", StringComparison.OrdinalIgnoreCase))
        {
            if (args.Length != 2) return false;
            isAuto = true;
            return true;
        }

        if (arg1.IndexOf('%') >= 0) return false;
        IPAddress ip1;
        if (!IPAddress.TryParse(arg1, out ip1)) return false;
        if (ip1.AddressFamily != AddressFamily.InterNetwork && ip1.AddressFamily != AddressFamily.InterNetworkV6)
            return false;

        primaryIp = ip1.ToString();
        isIpv6 = (ip1.AddressFamily == AddressFamily.InterNetworkV6);

        if (args.Length == 3)
        {
            string arg2 = (args[2] ?? "").Trim();
            if (string.IsNullOrEmpty(arg2) || arg2.IndexOf('%') >= 0) return false;
            IPAddress ip2;
            if (!IPAddress.TryParse(arg2, out ip2)) return false;
            if (ip2.AddressFamily != ip1.AddressFamily) return false;
            secondaryIp = ip2.ToString();
        }
        return true;
    }

    static string FindActiveDnsAdapterName()
    {
        string bestName = "";
        int bestScore = -1;
        try
        {
            NetworkInterface[] nics = NetworkInterface.GetAllNetworkInterfaces();
            for (int i = 0; i < nics.Length; i++)
            {
                NetworkInterface nic = nics[i];
                if (nic.OperationalStatus != OperationalStatus.Up) continue;
                if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                if (string.IsNullOrWhiteSpace(nic.Name) || nic.Name.IndexOf('"') >= 0) continue;

                IPInterfaceProperties props;
                try { props = nic.GetIPProperties(); }
                catch { continue; }
                if (props == null) continue;

                bool hasGateway = props.GatewayAddresses != null && props.GatewayAddresses.Count > 0;
                string vpnLabel = DetectVpnLabel(nic.Name, nic.Description, nic.NetworkInterfaceType);
                int score = (hasGateway ? 10 : 0) + (string.IsNullOrEmpty(vpnLabel) ? 2 : 0);
                if (score > bestScore)
                {
                    bestScore = score;
                    bestName = nic.Name;
                }
            }
        }
        catch { }
        return bestName;
    }

    static bool IsProcessElevated()
    {
        try
        {
            using (WindowsIdentity id = WindowsIdentity.GetCurrent())
            {
                if (id == null) return false;
                var principal = new WindowsPrincipal(id);
                return principal.IsInRole(WindowsBuiltInRole.Administrator);
            }
        }
        catch { return false; }
    }

    static bool RunSystemToolHidden(string exePath, string arguments, int timeoutMs, out string stdErr)
    {
        stdErr = "";
        try
        {
            var psi = new ProcessStartInfo(exePath, arguments);
            psi.CreateNoWindow = true;
            psi.UseShellExecute = false;
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            using (Process p = Process.Start(psi))
            {
                if (p == null) return false;
                var outSb = new StringBuilder();
                var errSb = new StringBuilder();
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null) lock (outSb) { if (outSb.Length > 0) outSb.AppendLine(); outSb.Append(e.Data); }
                };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null) lock (errSb) { if (errSb.Length > 0) errSb.AppendLine(); errSb.Append(e.Data); }
                };
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    stdErr = "Timed out";
                    return false;
                }
                p.WaitForExit();
                string errText, outText;
                lock (errSb) { errText = errSb.ToString().Trim(); }
                lock (outSb) { outText = outSb.ToString().Trim(); }
                stdErr = errText.Length > 0 ? errText : outText;
                return p.ExitCode == 0;
            }
        }
        catch (Exception ex)
        {
            stdErr = ex.Message;
            return false;
        }
    }

    internal static bool ApplyDnsDirect(bool isAuto, string primaryIp, string secondaryIp, bool isIpv6, out string error)
    {
        error = "";
        string adapter = FindActiveDnsAdapterName();
        if (string.IsNullOrEmpty(adapter))
        {
            error = "No active network adapter found";
            return false;
        }

        string netshPath = Path.Combine(Environment.SystemDirectory, "netsh.exe");
        string ipconfigPath = Path.Combine(Environment.SystemDirectory, "ipconfig.exe");
        string toolErr;

        if (isAuto)
        {
            if (!RunSystemToolHidden(netshPath, "interface ipv4 set dnsservers name=\"" + adapter + "\" source=dhcp", 8000, out toolErr))
            {
                error = string.IsNullOrEmpty(toolErr) ? "Failed to reset IPv4 DNS to DHCP" : toolErr;
                return false;
            }
            string ignored;
            RunSystemToolHidden(netshPath, "interface ipv6 set dnsservers name=\"" + adapter + "\" source=dhcp", 5000, out ignored);
        }
        else
        {
            string family = isIpv6 ? "ipv6" : "ipv4";
            if (!RunSystemToolHidden(netshPath, "interface " + family + " set dnsservers name=\"" + adapter + "\" source=static address=" + primaryIp + " validate=no", 8000, out toolErr))
            {
                error = string.IsNullOrEmpty(toolErr) ? "Failed to set primary DNS" : toolErr;
                return false;
            }
            if (!string.IsNullOrEmpty(secondaryIp))
            {
                if (!RunSystemToolHidden(netshPath, "interface " + family + " add dnsservers name=\"" + adapter + "\" address=" + secondaryIp + " index=2 validate=no", 8000, out toolErr))
                {
                    error = string.IsNullOrEmpty(toolErr) ? "Failed to set secondary DNS" : toolErr;
                    return false;
                }
            }
        }

        string flushIgnored;
        RunSystemToolHidden(ipconfigPath, "/flushdns", 5000, out flushIgnored);
        return true;
    }

    internal static bool ApplyDnsCommand(string[] args, out string error)
    {
        error = "";
        bool isAuto, isIpv6;
        string primaryIp, secondaryIp;
        if (!ParseDnsCommandArgs(args, out isAuto, out primaryIp, out secondaryIp, out isIpv6))
        {
            error = "Invalid DNS arguments";
            return false;
        }
        if (IsProcessElevated())
        {
            return ApplyDnsDirect(isAuto, primaryIp, secondaryIp, isIpv6, out error);
        }

        try
        {
            string exePath = Process.GetCurrentProcess().MainModule.FileName;
            string applyArgs = "applydns " + (isAuto ? "auto" : (primaryIp + (string.IsNullOrEmpty(secondaryIp) ? "" : " " + secondaryIp)));
            var psi = new ProcessStartInfo(exePath, applyArgs);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process p = Process.Start(psi))
            {
                if (p == null)
                {
                    error = "Could not start elevated DNS helper";
                    return false;
                }
                if (!p.WaitForExit(15000))
                {
                    error = "DNS update timed out";
                    return false;
                }
                if (p.ExitCode != 0)
                {
                    error = "DNS update failed";
                    return false;
                }
                return true;
            }
        }
        catch (Win32Exception ex)
        {
            error = ex.NativeErrorCode == 1223 ? "DNS change cancelled" : ex.Message;
            return false;
        }
        catch (Exception ex)
        {
            error = ex.Message;
            return false;
        }
    }

    // ------------------------------------------------------------------ Battery Health, Wattage & Power Mode
    const uint DigcfPresent = 0x00000002;
    const uint DigcfDeviceInterface = 0x00000010;
    const uint GenericReadWrite = 0xC0000000;
    const uint FileShareReadWrite = 0x00000003;
    const uint OpenExisting = 3;
    const uint FileAttributeNormal = 0x00000080;
    const uint IoctlBatteryQueryTag = 0x294040;
    const uint IoctlBatteryQueryInformation = 0x294044;
    const uint IoctlBatteryQueryStatus = 0x29404C;
    const uint BatteryCapacityRelative = 0x40000000;
    const int BatteryUnknownRate = unchecked((int)0x80000000);
    static readonly Guid GuidDevClassBattery = new Guid("72631e54-78a4-11d0-bcf7-00aa00b7b32a");

    static readonly Guid OverlayEfficiency = new Guid("961cc777-2547-4f9d-8174-7d86181b8a7a");
    static readonly Guid OverlayBalanced = new Guid("00000000-0000-0000-0000-000000000000");
    static readonly Guid OverlayPerformance = new Guid("ded574b5-45a0-4f42-8737-46345c09c238");

    static readonly Guid SchemePowerSaver = new Guid("a1841308-3541-4fab-bc81-f71556f20b4a");
    static readonly Guid SchemeBalanced = new Guid("381b4222-f694-41f0-9685-ff5bb260df2e");
    static readonly Guid SchemeHighPerformance = new Guid("8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c");

    [StructLayout(LayoutKind.Sequential)]
    struct SpDeviceInterfaceData
    {
        public int cbSize;
        public Guid InterfaceClassGuid;
        public int Flags;
        public IntPtr Reserved;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct BatteryQueryInformation
    {
        public uint BatteryTag;
        public int InformationLevel;
        public int AtRate;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct BatteryInformation
    {
        public uint Capabilities;
        public byte Technology;
        public byte Reserved0;
        public byte Reserved1;
        public byte Reserved2;
        public uint Chemistry;
        public uint DesignedCapacity;
        public uint FullChargedCapacity;
        public uint DefaultAlert1;
        public uint DefaultAlert2;
        public uint CriticalBias;
        public uint CycleCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct BatteryWaitStatus
    {
        public uint BatteryTag;
        public uint Timeout;
        public uint PowerState;
        public uint LowCapacity;
        public uint HighCapacity;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct BatteryStatus
    {
        public uint PowerState;
        public uint Capacity;
        public uint Voltage;
        public int Rate;
    }

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid classGuid, IntPtr enumerator, IntPtr hwndParent, uint flags);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SetupDiEnumDeviceInterfaces(IntPtr deviceInfoSet, IntPtr deviceInfoData, ref Guid interfaceClassGuid, uint memberIndex, ref SpDeviceInterfaceData deviceInterfaceData);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr deviceInfoSet, ref SpDeviceInterfaceData deviceInterfaceData, IntPtr detailData, int detailDataSize, out int requiredSize, IntPtr deviceInfoData);

    [DllImport("setupapi.dll", SetLastError = true)]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr deviceInfoSet);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateFile(string fileName, uint desiredAccess, uint shareMode, IntPtr securityAttributes, uint creationDisposition, uint flagsAndAttributes, IntPtr templateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(IntPtr device, uint ioControlCode, ref uint inBuffer, int inSize, out uint outBuffer, int outSize, out int bytesReturned, IntPtr overlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(IntPtr device, uint ioControlCode, ref BatteryQueryInformation inBuffer, int inSize, out BatteryInformation outBuffer, int outSize, out int bytesReturned, IntPtr overlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(IntPtr device, uint ioControlCode, ref BatteryWaitStatus inBuffer, int inSize, out BatteryStatus outBuffer, int outSize, out int bytesReturned, IntPtr overlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr LocalFree(IntPtr hMem);

    [DllImport("powrprof.dll")]
    static extern uint PowerGetEffectiveOverlayScheme(out Guid effectiveOverlayPolicyGuid);

    [DllImport("powrprof.dll")]
    static extern uint PowerSetActiveOverlayScheme(ref Guid overlayPolicyGuid);

    [DllImport("powrprof.dll")]
    static extern uint PowerGetActiveScheme(IntPtr userRootPowerKey, out IntPtr activePolicyGuid);

    [DllImport("powrprof.dll")]
    static extern uint PowerSetActiveScheme(IntPtr userRootPowerKey, ref Guid schemeGuid);

    internal static void ComputeBatteryHealth(uint designMwh, uint fullMwh, uint capabilities, out int healthPct, out int wearPct)
    {
        if ((capabilities & BatteryCapacityRelative) != 0 || designMwh == 0 || fullMwh == 0)
        {
            healthPct = -1;
            wearPct = -1;
            return;
        }
        int health = (int)Math.Round(((double)fullMwh / (double)designMwh) * 100.0);
        if (health < 0) health = 0;
        if (health > 100) health = 100;
        healthPct = health;
        wearPct = 100 - health;
    }

    internal static string FormatPowerModeName(Guid guid, bool isOverlay)
    {
        if (isOverlay)
        {
            if (guid == OverlayEfficiency) return "Efficiency";
            if (guid == OverlayPerformance) return "Performance";
            if (guid == OverlayBalanced || guid == SchemeBalanced) return "Balanced";
            return "Balanced";
        }
        if (guid == SchemePowerSaver) return "Efficiency";
        if (guid == SchemeHighPerformance) return "Performance";
        if (guid == SchemeBalanced) return "Balanced";
        return "Balanced";
    }

    internal static string NextPowerMode(string current)
    {
        if (string.Equals(current, "Efficiency", StringComparison.OrdinalIgnoreCase)) return "Balanced";
        if (string.Equals(current, "Balanced", StringComparison.OrdinalIgnoreCase)) return "Performance";
        return "Efficiency";
    }

    static bool TryGetActivePowerMode(out string modeName, out string kind)
    {
        modeName = "";
        kind = "none";
        try
        {
            Guid overlay;
            if (PowerGetEffectiveOverlayScheme(out overlay) == 0)
            {
                modeName = FormatPowerModeName(overlay, true);
                kind = "overlay";
                return true;
            }
        }
        catch { }

        try
        {
            IntPtr ptr;
            if (PowerGetActiveScheme(IntPtr.Zero, out ptr) == 0 && ptr != IntPtr.Zero)
            {
                try
                {
                    Guid active = (Guid)Marshal.PtrToStructure(ptr, typeof(Guid));
                    modeName = FormatPowerModeName(active, false);
                    kind = "scheme";
                    return true;
                }
                finally
                {
                    LocalFree(ptr);
                }
            }
        }
        catch { }
        return false;
    }

    internal static bool TrySetPowerMode(string targetMode, out string appliedMode)
    {
        appliedMode = "";
        string currentMode, kind;
        TryGetActivePowerMode(out currentMode, out kind);

        string desired = (targetMode ?? "").Trim().ToLowerInvariant();
        if (desired == "" || desired == "cycle")
            desired = NextPowerMode(currentMode).ToLowerInvariant();

        Guid overlayGuid;
        Guid schemeGuid;
        string label;
        if (desired == "efficiency" || desired == "powersaver" || desired == "silent")
        {
            overlayGuid = OverlayEfficiency;
            schemeGuid = SchemePowerSaver;
            label = "Efficiency";
        }
        else if (desired == "performance" || desired == "high")
        {
            overlayGuid = OverlayPerformance;
            schemeGuid = SchemeHighPerformance;
            label = "Performance";
        }
        else if (desired == "balanced")
        {
            overlayGuid = OverlayBalanced;
            schemeGuid = SchemeBalanced;
            label = "Balanced";
        }
        else
        {
            return false;
        }

        if (kind == "overlay")
        {
            try
            {
                if (PowerSetActiveOverlayScheme(ref overlayGuid) == 0)
                {
                    appliedMode = label;
                    return true;
                }
            }
            catch { }
        }

        try
        {
            if (PowerSetActiveScheme(IntPtr.Zero, ref schemeGuid) == 0)
            {
                appliedMode = label;
                return true;
            }
        }
        catch { }

        if (kind != "overlay")
        {
            try
            {
                if (PowerSetActiveOverlayScheme(ref overlayGuid) == 0)
                {
                    appliedMode = label;
                    return true;
                }
            }
            catch { }
        }
        return false;
    }

    struct CachedBatteryStatic
    {
        public uint Tag;
        public uint Capabilities;
        public uint DesignedCapacity;
        public uint FullChargedCapacity;
        public DateTime ExpiresUtc;
    }

    static readonly object batteryCacheLock = new object();
    static readonly int BatteryQueryInfoSize = Marshal.SizeOf(typeof(BatteryQueryInformation));
    static readonly int BatteryInfoSize = Marshal.SizeOf(typeof(BatteryInformation));
    static readonly int BatteryWaitStatusSize = Marshal.SizeOf(typeof(BatteryWaitStatus));
    static readonly int BatteryStatusSize = Marshal.SizeOf(typeof(BatteryStatus));
    static string[] cachedBatteryPaths = null;
    static DateTime batteryPathsExpireUtc = DateTime.MinValue;
    static readonly Dictionary<string, CachedBatteryStatic> cachedBatteryStatic = new Dictionary<string, CachedBatteryStatic>(StringComparer.OrdinalIgnoreCase);

    internal static void InvalidateBatteryCache()
    {
        lock (batteryCacheLock)
        {
            cachedBatteryPaths = null;
            batteryPathsExpireUtc = DateTime.MinValue;
            cachedBatteryStatic.Clear();
        }
    }

    static List<string> EnumerateBatteryDevicePaths()
    {
        var paths = new List<string>();
        Guid classGuid = GuidDevClassBattery;
        IntPtr hDevInfo = SetupDiGetClassDevs(ref classGuid, IntPtr.Zero, IntPtr.Zero, DigcfPresent | DigcfDeviceInterface);
        if (hDevInfo == IntPtr.Zero || hDevInfo == new IntPtr(-1)) return paths;

        try
        {
            for (uint index = 0; index < 8; index++)
            {
                var ifData = new SpDeviceInterfaceData();
                ifData.cbSize = Marshal.SizeOf(typeof(SpDeviceInterfaceData));
                if (!SetupDiEnumDeviceInterfaces(hDevInfo, IntPtr.Zero, ref classGuid, index, ref ifData))
                    break;

                int reqSize = 0;
                SetupDiGetDeviceInterfaceDetail(hDevInfo, ref ifData, IntPtr.Zero, 0, out reqSize, IntPtr.Zero);
                if (reqSize <= 4) continue;

                IntPtr detailBuf = Marshal.AllocHGlobal(reqSize);
                try
                {
                    Marshal.WriteInt32(detailBuf, IntPtr.Size == 8 ? 8 : 6);
                    int ignored;
                    if (!SetupDiGetDeviceInterfaceDetail(hDevInfo, ref ifData, detailBuf, reqSize, out ignored, IntPtr.Zero))
                        continue;

                    string devicePath = Marshal.PtrToStringUni(new IntPtr(detailBuf.ToInt64() + 4));
                    if (!string.IsNullOrEmpty(devicePath)) paths.Add(devicePath);
                }
                finally
                {
                    Marshal.FreeHGlobal(detailBuf);
                }
            }
        }
        finally
        {
            SetupDiDestroyDeviceInfoList(hDevInfo);
        }

        return paths;
    }

    static bool QueryBatteries(out uint totalDesignMwh, out uint totalFullMwh, out uint combinedCaps, out bool hasRate, out int totalRateMw)
    {
        totalDesignMwh = 0;
        totalFullMwh = 0;
        combinedCaps = 0;
        hasRate = false;
        totalRateMw = 0;
        bool foundAny = false;
        DateTime nowUtc = DateTime.UtcNow;

        string[] paths;
        lock (batteryCacheLock)
        {
            if (cachedBatteryPaths == null || nowUtc >= batteryPathsExpireUtc)
            {
                var found = EnumerateBatteryDevicePaths();
                cachedBatteryPaths = found.ToArray();
                batteryPathsExpireUtc = nowUtc.AddSeconds(cachedBatteryPaths.Length == 0 ? 30 : 60);
            }
            paths = cachedBatteryPaths;
        }

        for (int i = 0; i < paths.Length; i++)
        {
            string devicePath = paths[i];
            IntPtr hBatt = CreateFile(devicePath, GenericReadWrite, FileShareReadWrite, IntPtr.Zero, OpenExisting, FileAttributeNormal, IntPtr.Zero);
            if (hBatt == IntPtr.Zero || hBatt == new IntPtr(-1))
            {
                lock (batteryCacheLock) { batteryPathsExpireUtc = DateTime.MinValue; }
                continue;
            }

            try
            {
                uint timeout = 0;
                uint tag = 0;
                int returned = 0;
                if (!DeviceIoControl(hBatt, IoctlBatteryQueryTag, ref timeout, 4, out tag, 4, out returned, IntPtr.Zero) || tag == 0)
                    continue;

                foundAny = true;

                CachedBatteryStatic cachedStatic;
                bool haveStatic;
                lock (batteryCacheLock)
                {
                    haveStatic = cachedBatteryStatic.TryGetValue(devicePath, out cachedStatic) &&
                                 cachedStatic.Tag == tag &&
                                 nowUtc < cachedStatic.ExpiresUtc;
                }

                if (!haveStatic)
                {
                    var qInfo = new BatteryQueryInformation();
                    qInfo.BatteryTag = tag;
                    qInfo.InformationLevel = 0;
                    qInfo.AtRate = 0;
                    BatteryInformation bInfo;
                    if (DeviceIoControl(hBatt, IoctlBatteryQueryInformation, ref qInfo, BatteryQueryInfoSize,
                        out bInfo, BatteryInfoSize, out returned, IntPtr.Zero))
                    {
                        cachedStatic = new CachedBatteryStatic
                        {
                            Tag = tag,
                            Capabilities = bInfo.Capabilities,
                            DesignedCapacity = bInfo.DesignedCapacity,
                            FullChargedCapacity = bInfo.FullChargedCapacity,
                            ExpiresUtc = nowUtc.AddSeconds(300)
                        };
                        lock (batteryCacheLock) { cachedBatteryStatic[devicePath] = cachedStatic; }
                        haveStatic = true;
                    }
                }

                if (haveStatic)
                {
                    if ((cachedStatic.Capabilities & BatteryCapacityRelative) != 0)
                    {
                        combinedCaps |= BatteryCapacityRelative;
                    }
                    else if (cachedStatic.DesignedCapacity > 0 && cachedStatic.FullChargedCapacity > 0)
                    {
                        totalDesignMwh += cachedStatic.DesignedCapacity;
                        totalFullMwh += cachedStatic.FullChargedCapacity;
                    }
                }

                var wait = new BatteryWaitStatus();
                wait.BatteryTag = tag;
                BatteryStatus bStatus;
                if (DeviceIoControl(hBatt, IoctlBatteryQueryStatus, ref wait, BatteryWaitStatusSize,
                    out bStatus, BatteryStatusSize, out returned, IntPtr.Zero))
                {
                    if (bStatus.Rate != BatteryUnknownRate)
                    {
                        hasRate = true;
                        totalRateMw += bStatus.Rate;
                    }
                }
            }
            finally
            {
                CloseHandle(hBatt);
            }
        }

        return foundAny;
    }

    internal static string ReadBatterySnapshotBody(out bool present)
    {
        uint designMwh, fullMwh, caps;
        bool hasRate;
        int rateMw;
        present = QueryBatteries(out designMwh, out fullMwh, out caps, out hasRate, out rateMw);

        int healthPct = -1;
        int wearPct = -1;
        if (present) ComputeBatteryHealth(designMwh, fullMwh, caps, out healthPct, out wearPct);

        string powerMode, powerKind;
        TryGetActivePowerMode(out powerMode, out powerKind);

        return "PRESENT=" + (present ? "1" : "0") +
               "\nDESIGNMWH=" + (present && designMwh > 0 ? ((int)designMwh).ToString(CultureInfo.InvariantCulture) : "-1") +
               "\nFULLMWH=" + (present && fullMwh > 0 ? ((int)fullMwh).ToString(CultureInfo.InvariantCulture) : "-1") +
               "\nHEALTHPCT=" + healthPct.ToString(CultureInfo.InvariantCulture) +
               "\nWEARPCT=" + wearPct.ToString(CultureInfo.InvariantCulture) +
               "\nRATEMW=" + (present && hasRate ? rateMw.ToString(CultureInfo.InvariantCulture) : "") +
               "\nPOWERMODE=" + powerMode +
               "\nPOWERKIND=" + powerKind;
    }

    // ------------------------------------------------------------------ cumulative disk & network usage tracker
    [StructLayout(LayoutKind.Sequential)]
    struct DiskPerformance
    {
        public long BytesRead;
        public long BytesWritten;
        public long ReadTime;
        public long WriteTime;
        public long IdleTime;
        public uint ReadCount;
        public uint WriteCount;
        public uint QueueDepth;
        public uint SplitCount;
        public long QueryTime;
        public uint StorageDeviceNumber;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 8)]
        public short[] StorageManagerName;
    }

    const uint IoctlDiskPerformance = 0x00070020u;
    static readonly int DiskPerformanceSize = Marshal.SizeOf(typeof(DiskPerformance));

    [DllImport("kernel32.dll")]
    static extern ulong GetTickCount64();

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool DeviceIoControl(
        IntPtr hDevice,
        uint dwIoControlCode,
        IntPtr lpInBuffer,
        uint nInBufferSize,
        out DiskPerformance lpOutBuffer,
        uint nOutBufferSize,
        out uint lpBytesReturned,
        IntPtr lpOverlapped);

    internal static Dictionary<string, long[]> ReadDiskVolumeCounters()
    {
        var result = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
        DriveInfo[] drives;
        try { drives = DriveInfo.GetDrives(); }
        catch { return result; }
        for (int i = 0; i < drives.Length; i++)
        {
            DriveInfo di = drives[i];
            try
            {
                if (di.DriveType != DriveType.Fixed || !di.IsReady) continue;
                string name = (di.Name ?? "").Trim();
                if (name.Length < 2 || name[1] != ':') continue;
                string letter = char.ToUpperInvariant(name[0]) + ":";
                IntPtr h = CreateFile(@"\\.\" + letter, 0, FileShareReadWrite,
                    IntPtr.Zero, OpenExisting, 0, IntPtr.Zero);
                if (h == IntPtr.Zero || h == new IntPtr(-1)) continue;
                try
                {
                    DiskPerformance perf;
                    uint returned;
                    if (DeviceIoControl(h, IoctlDiskPerformance, IntPtr.Zero, 0,
                        out perf, (uint)DiskPerformanceSize, out returned, IntPtr.Zero))
                    {
                        long r = perf.BytesRead > 0 ? perf.BytesRead : 0L;
                        long w = perf.BytesWritten > 0 ? perf.BytesWritten : 0L;
                        result[letter] = new long[] { r, w };
                    }
                }
                finally
                {
                    CloseHandle(h);
                }
            }
            catch { }
        }
        return result;
    }

    static readonly string[] VirtualNicMarkers = new[]
    {
        "hyper-v", "vethernet", "virtualbox", "vmware", "wi-fi direct", "npcap",
        "wintun", "wireguard", "tailscale", "zerotier", "hamachi", "teredo",
        "6to4", "isatap", "wan miniport", "qos packet scheduler", "loopback",
        "microsoft kernel debug", "tap-windows", "tap-win"
    };

    internal static bool IsVirtualOrTunnelNic(NetworkInterface nic)
    {
        if (nic == null) return true;
        if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback ||
            nic.NetworkInterfaceType == NetworkInterfaceType.Tunnel ||
            nic.NetworkInterfaceType == NetworkInterfaceType.Unknown)
            return true;
        if (!string.IsNullOrEmpty(DetectVpnLabel(nic.Name, nic.Description, nic.NetworkInterfaceType)))
            return true;
        string combined = ((nic.Name ?? "") + " " + (nic.Description ?? "")).ToLowerInvariant();
        for (int i = 0; i < VirtualNicMarkers.Length; i++)
        {
            if (combined.IndexOf(VirtualNicMarkers[i], StringComparison.Ordinal) >= 0)
                return true;
        }
        return false;
    }

    internal static Dictionary<string, long[]> ReadPhysicalNetworkCounters()
    {
        NetworkInterface[] nics;
        try { nics = NetworkInterface.GetAllNetworkInterfaces(); }
        catch { return new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase); }
        return ReadPhysicalNetworkCounters(nics);
    }

    internal static Dictionary<string, long[]> ReadPhysicalNetworkCounters(NetworkInterface[] nics)
    {
        var result = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
        if (nics == null) return result;
        for (int i = 0; i < nics.Length; i++)
        {
            NetworkInterface nic = nics[i];
            try
            {
                if (IsVirtualOrTunnelNic(nic)) continue;
                string id = (nic.Id ?? "").Trim();
                if (id.Length == 0) continue;
                IPInterfaceStatistics stats = nic.GetIPStatistics();
                if (stats == null) continue;
                long rx = stats.BytesReceived > 0 ? stats.BytesReceived : 0L;
                long tx = stats.BytesSent > 0 ? stats.BytesSent : 0L;
                if (nic.OperationalStatus != OperationalStatus.Up && rx == 0L && tx == 0L) continue;
                result[id] = new long[] { rx, tx };
            }
            catch { }
        }
        return result;
    }

    internal static int GetDailyResetHour(string resourcesDir)
    {
        try
        {
            long version;
            Dictionary<string, string> map = GetMergedConfigVariables(resourcesDir, out version);
            lock (iniConfigLock)
            {
                if (cachedResetHourVersion == version) return cachedResetHour;
                int parsed = 4;
                string raw;
                if (map.TryGetValue("DailyResetHour", out raw))
                    int.TryParse(raw.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out parsed);
                if (parsed < 0) parsed = 0;
                else if (parsed > 23) parsed = 23;
                cachedResetHour = parsed;
                cachedResetHourVersion = version;
                return parsed;
            }
        }
        catch { return 4; }
    }

    internal static bool GetLayoutMoveOnMaximized(string resourcesDir)
    {
        try
        {
            long version;
            Dictionary<string, string> map = GetMergedConfigVariables(resourcesDir, out version);
            lock (iniConfigLock)
            {
                if (cachedMoveOnMaximizedVersion == version) return cachedMoveOnMaximized;
                string raw;
                bool enabled = map.TryGetValue("LayoutMoveOnMaximized", out raw) && raw.Trim() == "1";
                cachedMoveOnMaximized = enabled;
                cachedMoveOnMaximizedVersion = version;
                return enabled;
            }
        }
        catch { return false; }
    }

    internal static int CivilDayIndex(string dateStr)
    {
        if (string.IsNullOrEmpty(dateStr) || dateStr.Length != 10) return int.MinValue;
        int y, m, d;
        if (!int.TryParse(dateStr.Substring(0, 4), NumberStyles.Integer, CultureInfo.InvariantCulture, out y) ||
            dateStr[4] != '-' ||
            !int.TryParse(dateStr.Substring(5, 2), NumberStyles.Integer, CultureInfo.InvariantCulture, out m) ||
            dateStr[7] != '-' ||
            !int.TryParse(dateStr.Substring(8, 2), NumberStyles.Integer, CultureInfo.InvariantCulture, out d))
            return int.MinValue;
        if (m < 1 || m > 12 || d < 1 || d > 31) return int.MinValue;
        // Howard Hinnant's Gregorian civil-day formula (DST/timezone independent).
        int yc = y - (m <= 2 ? 1 : 0);
        int era = (yc >= 0 ? yc : yc - 399) / 400;
        int yoe = yc - era * 400;
        int mp = m + (m > 2 ? -3 : 9);
        int doy = (153 * mp + 2) / 5 + d - 1;
        int doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }

    internal static string ComputeUsageDay(int resetHour, DateTime localNow)
    {
        int h = Math.Max(0, Math.Min(23, resetHour));
        DateTime shifted = localNow.Hour < h ? localNow.Date.AddDays(-1) : localNow.Date;
        return shifted.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    }

    internal sealed class UsageTracker
    {
        const long SaveIntervalSeconds = 300L;
        const long DirtyThresholdBytes = 1024L;
        const long MaxDiskBytesPerSec = 20L * 1024L * 1024L * 1024L; // 20 GiB/s sanity cap
        const long MaxNetBytesPerSec = 5L * 1024L * 1024L * 1024L;   // 5 GiB/s sanity cap
        const string DiskCsvHeader = "Date,ReadBytes,WriteBytes,ReadGiB,WriteGiB";
        const string NetCsvHeader = "Date,DownBytes,UpBytes,DownGiB,UpGiB";

        readonly string stateDir;
        readonly string legacyCacheDir;
        int resetHour;
        bool loaded;
        bool hasBaseline;
        bool forceFlushPending;
        bool pendingDeferredFlush;
        long pendingDeferredFlushUnix;

        string usageDate = "";
        long savedBootUnix;
        uint sessionRmPid;
        long sessionRmStartUnix;

        long sessDiskR, sessDiskW, dayDiskR, dayDiskW;
        long sessNetRx, sessNetTx, dayNetRx, dayNetTx;
        double diskRateR, diskRateW, netRateRx, netRateTx;

        long savedDiskR, savedDiskW, savedNetRx, savedNetTx;
        string savedDate = "";
        long lastFlushUnix;
        bool sessionDirty;

        readonly SortedDictionary<string, long[]> diskHistory = new SortedDictionary<string, long[]>(StringComparer.Ordinal);
        readonly SortedDictionary<string, long[]> netHistory = new SortedDictionary<string, long[]>(StringComparer.Ordinal);
        readonly SortedDictionary<string, long[]> perDriveToday = new SortedDictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
        readonly Dictionary<string, long[]> lastRawDisk = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
        readonly Dictionary<string, long[]> lastRawNet = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);

        long hDisk7R, hDisk7W, hDisk30R, hDisk30W, hDiskAllR, hDiskAllW;
        long hNet7Rx, hNet7Tx, hNet30Rx, hNet30Tx, hNetAllRx, hNetAllTx;

        internal UsageTracker(string stateDir, string legacyCacheDir, int resetHour)
        {
            this.stateDir = stateDir;
            this.legacyCacheDir = legacyCacheDir;
            this.resetHour = Math.Max(0, Math.Min(23, resetHour));
        }

        internal void SetResetHour(int hour)
        {
            this.resetHour = Math.Max(0, Math.Min(23, hour));
        }

        internal string StatePath { get { return Path.Combine(stateDir, "usage-state.txt"); } }
        internal string DiskUsagePath { get { return Path.Combine(stateDir, "disk-usage.txt"); } }
        internal string NetUsagePath { get { return Path.Combine(stateDir, "net-usage.txt"); } }
        internal string DiskCsvPath { get { return Path.Combine(stateDir, "disk-history.csv"); } }
        internal string NetCsvPath { get { return Path.Combine(stateDir, "net-history.csv"); } }

        internal string GetHistoryCsvPath(string scope)
        {
            return string.Equals(scope, "disk", StringComparison.OrdinalIgnoreCase) ? DiskCsvPath : NetCsvPath;
        }

        static bool IsDateKey(string s)
        {
            return !string.IsNullOrEmpty(s) && s.Length == 10 && CivilDayIndex(s) != int.MinValue;
        }

        static long ParseNonNegLong(string s)
        {
            long v;
            if (long.TryParse((s ?? "").Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out v) && v > 0L)
                return v;
            double d;
            if (double.TryParse((s ?? "").Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out d) && d > 0.0 && d < 9e18)
                return (long)Math.Round(d);
            return 0L;
        }

        static void LoadCsv(string path, SortedDictionary<string, long[]> dest)
        {
            string raw = ReadTextSafe(path);
            if (string.IsNullOrEmpty(raw)) return;
            using (var reader = new StringReader(raw))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                {
                    string[] parts = line.Split(',');
                    if (parts.Length < 3 || !IsDateKey(parts[0].Trim())) continue;
                    string d = parts[0].Trim();
                    long a = ParseNonNegLong(parts[1]);
                    long b = ParseNonNegLong(parts[2]);
                    long[] prev;
                    if (dest.TryGetValue(d, out prev))
                        dest[d] = new long[] { Math.Max(prev[0], a), Math.Max(prev[1], b) };
                    else
                        dest[d] = new long[] { a, b };
                }
            }
        }

        static void MergeLegacyUsageTxt(string path, string keyA, string keyB, SortedDictionary<string, long[]> history)
        {
            string raw = ReadTextSafe(path);
            if (string.IsNullOrEmpty(raw)) return;
            string d = "";
            long a = 0L, b = 0L;
            using (var reader = new StringReader(raw))
            {
                string line;
                while ((line = reader.ReadLine()) != null)
                {
                    int eq = line.IndexOf('=');
                    if (eq <= 0) continue;
                    string k = line.Substring(0, eq).Trim();
                    string v = line.Substring(eq + 1).Trim();
                    if (string.Equals(k, "DATE", StringComparison.OrdinalIgnoreCase)) d = v;
                    else if (string.Equals(k, keyA, StringComparison.OrdinalIgnoreCase)) a = ParseNonNegLong(v);
                    else if (string.Equals(k, keyB, StringComparison.OrdinalIgnoreCase)) b = ParseNonNegLong(v);
                }
            }
            if (!IsDateKey(d)) return;
            long[] prev;
            if (history.TryGetValue(d, out prev))
                history[d] = new long[] { Math.Max(prev[0], a), Math.Max(prev[1], b) };
            else if (a > 0L || b > 0L)
                history[d] = new long[] { a, b };
        }

        static void ParsePairMap(string serialized, IDictionary<string, long[]> dest)
        {
            dest.Clear();
            if (string.IsNullOrEmpty(serialized)) return;
            string[] entries = serialized.Split(';');
            for (int i = 0; i < entries.Length; i++)
            {
                string entry = entries[i].Trim();
                if (entry.Length == 0) continue;
                int sep = entry.IndexOf('=');
                if (sep <= 0) continue;
                string key = entry.Substring(0, sep).Trim();
                string[] vals = entry.Substring(sep + 1).Split(',');
                if (key.Length == 0 || vals.Length < 2) continue;
                dest[key] = new long[] { ParseNonNegLong(vals[0]), ParseNonNegLong(vals[1]) };
            }
        }

        static string SerializePairMap(IEnumerable<KeyValuePair<string, long[]>> items)
        {
            var sb = new StringBuilder();
            bool first = true;
            foreach (KeyValuePair<string, long[]> kv in items)
            {
                if (!first) sb.Append(';');
                first = false;
                sb.Append(kv.Key);
                sb.Append('=');
                sb.Append(kv.Value[0].ToString(CultureInfo.InvariantCulture));
                sb.Append(',');
                sb.Append(kv.Value[1].ToString(CultureInfo.InvariantCulture));
            }
            return sb.ToString();
        }

        static string SerializeDrivesForSnapshot(SortedDictionary<string, long[]> drives)
        {
            var sb = new StringBuilder();
            bool first = true;
            foreach (KeyValuePair<string, long[]> kv in drives)
            {
                if (!first) sb.Append(';');
                first = false;
                sb.Append(kv.Key);
                sb.Append(kv.Value[0].ToString(CultureInfo.InvariantCulture));
                sb.Append(',');
                sb.Append(kv.Value[1].ToString(CultureInfo.InvariantCulture));
            }
            return sb.ToString();
        }

        void RecomputePastSums(string today)
        {
            hDisk7R = hDisk7W = hDisk30R = hDisk30W = hDiskAllR = hDiskAllW = 0L;
            hNet7Rx = hNet7Tx = hNet30Rx = hNet30Tx = hNetAllRx = hNetAllTx = 0L;
            int todayIdx = CivilDayIndex(today);
            foreach (KeyValuePair<string, long[]> kv in diskHistory)
            {
                if (string.Equals(kv.Key, today, StringComparison.Ordinal)) continue;
                long a = kv.Value[0], b = kv.Value[1];
                hDiskAllR += a; hDiskAllW += b;
                int idx = CivilDayIndex(kv.Key);
                if (todayIdx != int.MinValue && idx != int.MinValue)
                {
                    int diff = todayIdx - idx;
                    if (diff >= 1 && diff <= 6) { hDisk7R += a; hDisk7W += b; }
                    if (diff >= 1 && diff <= 29) { hDisk30R += a; hDisk30W += b; }
                }
            }
            foreach (KeyValuePair<string, long[]> kv in netHistory)
            {
                if (string.Equals(kv.Key, today, StringComparison.Ordinal)) continue;
                long a = kv.Value[0], b = kv.Value[1];
                hNetAllRx += a; hNetAllTx += b;
                int idx = CivilDayIndex(kv.Key);
                if (todayIdx != int.MinValue && idx != int.MinValue)
                {
                    int diff = todayIdx - idx;
                    if (diff >= 1 && diff <= 6) { hNet7Rx += a; hNet7Tx += b; }
                    if (diff >= 1 && diff <= 29) { hNet30Rx += a; hNet30Tx += b; }
                }
            }
        }

        void EnsureLoaded(DateTime localNow, long nowUnix)
        {
            if (loaded) return;
            loaded = true;
            string today = ComputeUsageDay(resetHour, localNow);
            usageDate = today;

            LoadCsv(DiskCsvPath, diskHistory);
            LoadCsv(NetCsvPath, netHistory);
            MergeLegacyUsageTxt(DiskUsagePath, "READ", "WRITE", diskHistory);
            MergeLegacyUsageTxt(NetUsagePath, "RX", "TX", netHistory);
            if (!string.IsNullOrEmpty(legacyCacheDir) && !PathsEqual(stateDir, legacyCacheDir))
            {
                MergeLegacyUsageTxt(Path.Combine(legacyCacheDir, "disk-usage.txt"), "READ", "WRITE", diskHistory);
                MergeLegacyUsageTxt(Path.Combine(legacyCacheDir, "net-usage.txt"), "RX", "TX", netHistory);
            }

            long[] existingDiskToday;
            if (diskHistory.TryGetValue(today, out existingDiskToday))
            {
                dayDiskR = existingDiskToday[0];
                dayDiskW = existingDiskToday[1];
            }
            long[] existingNetToday;
            if (netHistory.TryGetValue(today, out existingNetToday))
            {
                dayNetRx = existingNetToday[0];
                dayNetTx = existingNetToday[1];
            }

            string stateRaw = ReadTextSafe(StatePath);
            if (!string.IsNullOrEmpty(stateRaw))
            {
                string stDate = "";
                long stDiskR = 0L, stDiskW = 0L, stNetRx = 0L, stNetTx = 0L;
                string stDrives = "", stRawDisk = "", stRawNet = "";
                using (var reader = new StringReader(stateRaw))
                {
                    string line;
                    while ((line = reader.ReadLine()) != null)
                    {
                        int eq = line.IndexOf('=');
                        if (eq <= 0) continue;
                        string k = line.Substring(0, eq).Trim();
                        string v = line.Substring(eq + 1).Trim();
                        if (k == "DATE") stDate = v;
                        else if (k == "BOOT") savedBootUnix = ParseNonNegLong(v);
                        else if (k == "RMPID") sessionRmPid = (uint)ParseNonNegLong(v);
                        else if (k == "RMSTART") sessionRmStartUnix = ParseNonNegLong(v);
                        else if (k == "SESS_DISK_R") sessDiskR = ParseNonNegLong(v);
                        else if (k == "SESS_DISK_W") sessDiskW = ParseNonNegLong(v);
                        else if (k == "DAY_DISK_R") stDiskR = ParseNonNegLong(v);
                        else if (k == "DAY_DISK_W") stDiskW = ParseNonNegLong(v);
                        else if (k == "SESS_NET_RX") sessNetRx = ParseNonNegLong(v);
                        else if (k == "SESS_NET_TX") sessNetTx = ParseNonNegLong(v);
                        else if (k == "DAY_NET_RX") stNetRx = ParseNonNegLong(v);
                        else if (k == "DAY_NET_TX") stNetTx = ParseNonNegLong(v);
                        else if (k == "DRIVES") stDrives = v;
                        else if (k == "RAWDISK") stRawDisk = v;
                        else if (k == "RAWNET") stRawNet = v;
                    }
                }
                ParsePairMap(stRawDisk, lastRawDisk);
                ParsePairMap(stRawNet, lastRawNet);
                hasBaseline = savedBootUnix > 0L;
                if (string.Equals(stDate, today, StringComparison.Ordinal))
                {
                    dayDiskR = Math.Max(dayDiskR, stDiskR);
                    dayDiskW = Math.Max(dayDiskW, stDiskW);
                    dayNetRx = Math.Max(dayNetRx, stNetRx);
                    dayNetTx = Math.Max(dayNetTx, stNetTx);
                    ParsePairMap(stDrives, perDriveToday);
                }
                else if (IsDateKey(stDate))
                {
                    long[] prevD;
                    if (diskHistory.TryGetValue(stDate, out prevD))
                        diskHistory[stDate] = new long[] { Math.Max(prevD[0], stDiskR), Math.Max(prevD[1], stDiskW) };
                    else if (stDiskR > 0L || stDiskW > 0L)
                        diskHistory[stDate] = new long[] { stDiskR, stDiskW };
                    long[] prevN;
                    if (netHistory.TryGetValue(stDate, out prevN))
                        netHistory[stDate] = new long[] { Math.Max(prevN[0], stNetRx), Math.Max(prevN[1], stNetTx) };
                    else if (stNetRx > 0L || stNetTx > 0L)
                        netHistory[stDate] = new long[] { stNetRx, stNetTx };
                    perDriveToday.Clear();
                    forceFlushPending = true;
                }
            }

            RecomputePastSums(today);
            savedDiskR = dayDiskR;
            savedDiskW = dayDiskW;
            savedNetRx = dayNetRx;
            savedNetTx = dayNetTx;
            savedDate = usageDate;
            lastFlushUnix = nowUnix;
        }

        void RolloverIfNeeded(string today)
        {
            if (string.Equals(usageDate, today, StringComparison.Ordinal)) return;
            if (IsDateKey(usageDate) && (dayDiskR > 0L || dayDiskW > 0L || diskHistory.ContainsKey(usageDate)))
                diskHistory[usageDate] = new long[] { dayDiskR, dayDiskW };
            if (IsDateKey(usageDate) && (dayNetRx > 0L || dayNetTx > 0L || netHistory.ContainsKey(usageDate)))
                netHistory[usageDate] = new long[] { dayNetRx, dayNetTx };
            usageDate = today;
            dayDiskR = dayDiskW = 0L;
            dayNetRx = dayNetTx = 0L;
            perDriveToday.Clear();
            RecomputePastSums(today);
            forceFlushPending = true;
        }

        static void ApplyDeviceDeltas(
            Dictionary<string, long[]> rawNow,
            Dictionary<string, long[]> rawPrev,
            SortedDictionary<string, long[]> perDrive,
            bool addFullBootRaw,
            long maxDelta,
            out long totalDeltaA,
            out long totalDeltaB)
        {
            totalDeltaA = 0L;
            totalDeltaB = 0L;
            foreach (KeyValuePair<string, long[]> kv in rawNow)
            {
                long a = kv.Value[0] > 0L ? kv.Value[0] : 0L;
                long b = kv.Value[1] > 0L ? kv.Value[1] : 0L;
                long da = 0L, db = 0L;
                long[] prev;
                if (rawPrev.TryGetValue(kv.Key, out prev))
                {
                    if (a >= prev[0])
                    {
                        long cand = a - prev[0];
                        if (cand <= maxDelta) da = cand;
                    }
                    if (b >= prev[1])
                    {
                        long cand = b - prev[1];
                        if (cand <= maxDelta) db = cand;
                    }
                }
                else if (addFullBootRaw)
                {
                    da = a;
                    db = b;
                }
                rawPrev[kv.Key] = new long[] { a, b };
                totalDeltaA += da;
                totalDeltaB += db;
                if (perDrive != null && (da > 0L || db > 0L))
                {
                    long[] pd;
                    if (perDrive.TryGetValue(kv.Key, out pd))
                        perDrive[kv.Key] = new long[] { pd[0] + da, pd[1] + db };
                    else
                        perDrive[kv.Key] = new long[] { da, db };
                }
            }
        }

        static long SumDict(Dictionary<string, long[]> raw, int index)
        {
            long sum = 0L;
            foreach (KeyValuePair<string, long[]> kv in raw)
            {
                long v = kv.Value[index];
                if (v > 0L) sum += v;
            }
            return sum;
        }

        internal string Step(
            long nowUnix,
            long bootUnix,
            DateTime localNow,
            uint rmPid,
            long rmStartUnix,
            Dictionary<string, long[]> diskRaw,
            Dictionary<string, long[]> netRaw,
            double elapsedSec)
        {
            return Step(nowUnix, bootUnix, localNow, rmPid, rmStartUnix, diskRaw, netRaw, elapsedSec, false);
        }

        internal string Step(
            long nowUnix,
            long bootUnix,
            DateTime localNow,
            uint rmPid,
            long rmStartUnix,
            Dictionary<string, long[]> diskRaw,
            Dictionary<string, long[]> netRaw,
            double elapsedSec,
            bool deferFlush)
        {
            EnsureLoaded(localNow, nowUnix);
            if (diskRaw == null) diskRaw = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
            if (netRaw == null) netRaw = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);

            string today = ComputeUsageDay(resetHour, localNow);
            RolloverIfNeeded(today);

            double dt = elapsedSec;
            if (double.IsNaN(dt) || dt < 0.25) dt = 0.25;
            DateTime bootLocal = localNow.AddSeconds(-(nowUnix - bootUnix));
            bool bootedToday = string.Equals(ComputeUsageDay(resetHour, bootLocal), today, StringComparison.Ordinal);

            if (!hasBaseline)
            {
                hasBaseline = true;
                savedBootUnix = bootUnix;
                lastRawDisk.Clear();
                foreach (KeyValuePair<string, long[]> kv in diskRaw)
                    lastRawDisk[kv.Key] = new long[] { kv.Value[0], kv.Value[1] };
                lastRawNet.Clear();
                foreach (KeyValuePair<string, long[]> kv in netRaw)
                    lastRawNet[kv.Key] = new long[] { kv.Value[0], kv.Value[1] };

                if (bootedToday)
                {
                    long rawDiskR = SumDict(diskRaw, 0);
                    long rawDiskW = SumDict(diskRaw, 1);
                    long rawNetRx = SumDict(netRaw, 0);
                    long rawNetTx = SumDict(netRaw, 1);
                    dayDiskR = Math.Max(dayDiskR, rawDiskR);
                    dayDiskW = Math.Max(dayDiskW, rawDiskW);
                    dayNetRx = Math.Max(dayNetRx, rawNetRx);
                    dayNetTx = Math.Max(dayNetTx, rawNetTx);
                    perDriveToday.Clear();
                    foreach (KeyValuePair<string, long[]> kv in diskRaw)
                        perDriveToday[kv.Key] = new long[] { kv.Value[0], kv.Value[1] };
                }
                sessDiskR = sessDiskW = sessNetRx = sessNetTx = 0L;
                sessionRmPid = rmPid;
                sessionRmStartUnix = rmStartUnix;
                diskRateR = diskRateW = netRateRx = netRateTx = 0.0;
                forceFlushPending = true;
            }
            else if (Math.Abs(bootUnix - savedBootUnix) > 120L)
            {
                savedBootUnix = bootUnix;
                lastRawDisk.Clear();
                lastRawNet.Clear();
                long dR, dW, nRx, nTx;
                ApplyDeviceDeltas(diskRaw, lastRawDisk, perDriveToday, bootedToday, long.MaxValue, out dR, out dW);
                ApplyDeviceDeltas(netRaw, lastRawNet, null, bootedToday, long.MaxValue, out nRx, out nTx);
                dayDiskR += dR;
                dayDiskW += dW;
                dayNetRx += nRx;
                dayNetTx += nTx;
                sessDiskR = sessDiskW = sessNetRx = sessNetTx = 0L;
                sessionRmPid = rmPid;
                sessionRmStartUnix = rmStartUnix;
                diskRateR = dR / dt;
                diskRateW = dW / dt;
                netRateRx = nRx / dt;
                netRateTx = nTx / dt;
                forceFlushPending = true;
            }
            else
            {
                if (rmPid != 0u && (sessionRmPid == 0u || rmPid != sessionRmPid || Math.Abs(rmStartUnix - sessionRmStartUnix) > 5L))
                {
                    // New Rainmeter process: start a fresh session without affecting daily/history totals.
                    if (sessionRmPid != 0u)
                    {
                        sessDiskR = sessDiskW = sessNetRx = sessNetTx = 0L;
                        sessionDirty = true;
                    }
                    sessionRmPid = rmPid;
                    sessionRmStartUnix = rmStartUnix;
                }

                long maxDiskDelta = (long)Math.Min(long.MaxValue / 2, Math.Max(MaxDiskBytesPerSec, dt * MaxDiskBytesPerSec));
                long maxNetDelta = (long)Math.Min(long.MaxValue / 2, Math.Max(MaxNetBytesPerSec, dt * MaxNetBytesPerSec));
                long dR, dW, nRx, nTx;
                ApplyDeviceDeltas(diskRaw, lastRawDisk, perDriveToday, false, maxDiskDelta, out dR, out dW);
                ApplyDeviceDeltas(netRaw, lastRawNet, null, false, maxNetDelta, out nRx, out nTx);

                dayDiskR += dR; dayDiskW += dW;
                sessDiskR += dR; sessDiskW += dW;
                dayNetRx += nRx; dayNetTx += nTx;
                sessNetRx += nRx; sessNetTx += nTx;
                diskRateR = dR / dt;
                diskRateW = dW / dt;
                netRateRx = nRx / dt;
                netRateTx = nTx / dt;
            }

            long dirtyDelta = (dayDiskR - savedDiskR) + (dayDiskW - savedDiskW) +
                              (dayNetRx - savedNetRx) + (dayNetTx - savedNetTx);
            if (forceFlushPending ||
                !string.Equals(usageDate, savedDate, StringComparison.Ordinal) ||
                (nowUnix - lastFlushUnix >= SaveIntervalSeconds && (dirtyDelta >= DirtyThresholdBytes || sessionDirty)))
            {
                if (deferFlush)
                {
                    pendingDeferredFlush = true;
                    pendingDeferredFlushUnix = nowUnix;
                }
                else
                {
                    FlushInternal(nowUnix);
                }
            }
            return BuildSnapshot(nowUnix);
        }

        internal bool HasPendingFlush { get { return pendingDeferredFlush; } }

        internal void FlushPendingIfNeeded()
        {
            if (!pendingDeferredFlush || !loaded) return;
            pendingDeferredFlush = false;
            FlushInternal(pendingDeferredFlushUnix > 0 ? pendingDeferredFlushUnix : UnixSeconds(DateTimeOffset.UtcNow));
        }

        internal void Reset(string scope, string kind, long nowUnix, DateTime localNow)
        {
            EnsureLoaded(localNow, nowUnix);
            string today = ComputeUsageDay(resetHour, localNow);
            RolloverIfNeeded(today);
            bool isDisk = string.Equals(scope, "disk", StringComparison.OrdinalIgnoreCase);
            bool isDaily = string.Equals(kind, "daily", StringComparison.OrdinalIgnoreCase);
            if (isDisk)
            {
                sessDiskR = sessDiskW = 0L;
                if (isDaily)
                {
                    dayDiskR = dayDiskW = 0L;
                    perDriveToday.Clear();
                    diskHistory[usageDate] = new long[] { 0L, 0L };
                    RecomputePastSums(usageDate);
                }
            }
            else
            {
                sessNetRx = sessNetTx = 0L;
                if (isDaily)
                {
                    dayNetRx = dayNetTx = 0L;
                    netHistory[usageDate] = new long[] { 0L, 0L };
                    RecomputePastSums(usageDate);
                }
            }
            sessionDirty = true;
            forceFlushPending = true;
            FlushInternal(nowUnix);
        }

        internal void Flush(bool force)
        {
            if (!loaded) return;
            long nowUnix = UnixSeconds(DateTimeOffset.UtcNow);
            bool changed = forceFlushPending || sessionDirty ||
                           !string.Equals(usageDate, savedDate, StringComparison.Ordinal) ||
                           dayDiskR != savedDiskR || dayDiskW != savedDiskW ||
                           dayNetRx != savedNetRx || dayNetTx != savedNetTx;
            if (force || changed) FlushInternal(nowUnix);
        }

        static byte[] BuildCsvBytes(string header, SortedDictionary<string, long[]> entries)
        {
            const double GiB = 1073741824.0;
            var sb = new StringBuilder();
            sb.Append(header);
            sb.Append('\n');
            foreach (KeyValuePair<string, long[]> kv in entries)
            {
                long a = kv.Value[0];
                long b = kv.Value[1];
                sb.Append(kv.Key);
                sb.Append(',');
                sb.Append(a.ToString(CultureInfo.InvariantCulture));
                sb.Append(',');
                sb.Append(b.ToString(CultureInfo.InvariantCulture));
                sb.Append(',');
                sb.Append((a / GiB).ToString("0.000", CultureInfo.InvariantCulture));
                sb.Append(',');
                sb.Append((b / GiB).ToString("0.000", CultureInfo.InvariantCulture));
                sb.Append('\n');
            }
            return Utf8NoBom.GetBytes(sb.ToString());
        }

        void FlushInternal(long nowUnix)
        {
            try { Directory.CreateDirectory(stateDir); } catch { }
            diskHistory[usageDate] = new long[] { dayDiskR, dayDiskW };
            netHistory[usageDate] = new long[] { dayNetRx, dayNetTx };

            string diskBody = string.Format(CultureInfo.InvariantCulture, "DATE={0}\nREAD={1}\nWRITE={2}\n", usageDate, dayDiskR, dayDiskW);
            string netBody = string.Format(CultureInfo.InvariantCulture, "DATE={0}\nRX={1}\nTX={2}\n", usageDate, dayNetRx, dayNetTx);
            string stateBody = string.Format(CultureInfo.InvariantCulture,
                "DATE={0}\nBOOT={1}\nRMPID={2}\nRMSTART={3}\nSESS_DISK_R={4}\nSESS_DISK_W={5}\nDAY_DISK_R={6}\nDAY_DISK_W={7}\n" +
                "SESS_NET_RX={8}\nSESS_NET_TX={9}\nDAY_NET_RX={10}\nDAY_NET_TX={11}\nDRIVES={12}\nRAWDISK={13}\nRAWNET={14}\n",
                usageDate, savedBootUnix, sessionRmPid, sessionRmStartUnix,
                sessDiskR, sessDiskW, dayDiskR, dayDiskW,
                sessNetRx, sessNetTx, dayNetRx, dayNetTx,
                SerializePairMap(perDriveToday),
                SerializePairMap(lastRawDisk),
                SerializePairMap(lastRawNet));

            bool ok1 = WriteBytesFast(DiskCsvPath, BuildCsvBytes(DiskCsvHeader, diskHistory));
            bool ok2 = WriteBytesFast(NetCsvPath, BuildCsvBytes(NetCsvHeader, netHistory));
            bool ok3 = WriteBytesFast(DiskUsagePath, Utf8NoBom.GetBytes(diskBody));
            bool ok4 = WriteBytesFast(NetUsagePath, Utf8NoBom.GetBytes(netBody));
            bool ok5 = WriteBytesFast(StatePath, Utf8NoBom.GetBytes(stateBody));
            if (ok1 && ok2 && ok3 && ok4 && ok5)
            {
                savedDiskR = dayDiskR;
                savedDiskW = dayDiskW;
                savedNetRx = dayNetRx;
                savedNetTx = dayNetTx;
                savedDate = usageDate;
                lastFlushUnix = nowUnix;
                forceFlushPending = false;
                sessionDirty = false;
            }
        }

        internal string BuildSnapshot(long nowUnix)
        {
            return string.Format(CultureInfo.InvariantCulture,
                "UPDATED={0}\nDATE={1}\nBOOT={2}\n" +
                "SESS_DISK_R={3}\nSESS_DISK_W={4}\nDAY_DISK_R={5}\nDAY_DISK_W={6}\n" +
                "DRIVES={7}\nDISK_RATE_R={8}\nDISK_RATE_W={9}\n" +
                "SESS_NET_RX={10}\nSESS_NET_TX={11}\nDAY_NET_RX={12}\nDAY_NET_TX={13}\n" +
                "NET_RATE_RX={14}\nNET_RATE_TX={15}\n" +
                "HIST_DISK_7R={16}\nHIST_DISK_7W={17}\nHIST_DISK_30R={18}\nHIST_DISK_30W={19}\nHIST_DISK_ALLR={20}\nHIST_DISK_ALLW={21}\n" +
                "HIST_NET_7RX={22}\nHIST_NET_7TX={23}\nHIST_NET_30RX={24}\nHIST_NET_30TX={25}\nHIST_NET_ALLRX={26}\nHIST_NET_ALLTX={27}",
                nowUnix, usageDate, savedBootUnix,
                sessDiskR, sessDiskW, dayDiskR, dayDiskW,
                SerializeDrivesForSnapshot(perDriveToday),
                (long)Math.Round(diskRateR), (long)Math.Round(diskRateW),
                sessNetRx, sessNetTx, dayNetRx, dayNetTx,
                (long)Math.Round(netRateRx), (long)Math.Round(netRateTx),
                hDisk7R, hDisk7W, hDisk30R, hDisk30W, hDiskAllR, hDiskAllW,
                hNet7Rx, hNet7Tx, hNet30Rx, hNet30Tx, hNetAllRx, hNetAllTx);
        }
    }

    static string PollUsageSnapshot(UsageTracker tracker, uint rmPid, long rmStartUnix, double elapsedSec)
    {
        return PollUsageSnapshot(tracker, rmPid, rmStartUnix, elapsedSec, null, false);
    }

    static string PollUsageSnapshot(UsageTracker tracker, uint rmPid, long rmStartUnix, double elapsedSec, NetworkInterface[] sharedNics, bool deferFlush)
    {
        long nowUnix = UnixSeconds(DateTimeOffset.UtcNow);
        long bootUnix = nowUnix - (long)(GetTickCount64() / 1000UL);
        Dictionary<string, long[]> diskRaw = ReadDiskVolumeCounters();
        Dictionary<string, long[]> netRaw = sharedNics != null ? ReadPhysicalNetworkCounters(sharedNics) : ReadPhysicalNetworkCounters();
        return tracker.Step(nowUnix, bootUnix, DateTime.Now, rmPid, rmStartUnix, diskRaw, netRaw, elapsedSec, deferFlush);
    }

    internal static bool HandleUsageCommand(string[] args, out string error)
    {
        error = "";
        if (args == null || args.Length == 0)
        {
            error = "Missing usage command";
            return false;
        }
        string cmd = (args[0] ?? "").Trim().ToLowerInvariant();
        if (cmd == "usageflush")
        {
            string snap = null;
            lock (usageLock)
            {
                if (activeUsageTracker != null)
                {
                    activeUsageTracker.Flush(true);
                    snap = activeUsageTracker.BuildSnapshot(UnixSeconds(DateTimeOffset.UtcNow));
                }
            }
            if (snap != null && !string.IsNullOrEmpty(usageStreamPath))
                WriteFast(usageStreamPath, snap);
            return true;
        }
        if (cmd == "usagereset")
        {
            if (args.Length != 3) { error = "Invalid usagereset arguments"; return false; }
            string scope = (args[1] ?? "").Trim().ToLowerInvariant();
            string kind = (args[2] ?? "").Trim().ToLowerInvariant();
            if ((scope != "disk" && scope != "net") || (kind != "session" && kind != "daily"))
            {
                error = "Invalid usagereset arguments";
                return false;
            }
            string snap = null;
            long nowUnix = UnixSeconds(DateTimeOffset.UtcNow);
            lock (usageLock)
            {
                UsageTracker tracker = activeUsageTracker;
                if (tracker != null)
                {
                    tracker.Reset(scope, kind, nowUnix, DateTime.Now);
                    snap = tracker.BuildSnapshot(nowUnix);
                }
                else
                {
                    var tmp = new UsageTracker(SnapshotCacheDir, CacheDir, GetDailyResetHour(BaseDir));
                    tmp.Reset(scope, kind, nowUnix, DateTime.Now);
                }
            }
            if (snap != null && !string.IsNullOrEmpty(usageStreamPath))
                WriteFast(usageStreamPath, snap);
            return true;
        }
        if (cmd == "usageopen")
        {
            if (args.Length != 2) { error = "Invalid usageopen arguments"; return false; }
            string scope = (args[1] ?? "").Trim().ToLowerInvariant();
            if (scope != "disk" && scope != "net") { error = "Invalid usageopen scope"; return false; }
            string csvPath;
            string snap = null;
            lock (usageLock)
            {
                if (activeUsageTracker != null)
                {
                    activeUsageTracker.Flush(true);
                    csvPath = activeUsageTracker.GetHistoryCsvPath(scope);
                    snap = activeUsageTracker.BuildSnapshot(UnixSeconds(DateTimeOffset.UtcNow));
                }
                else
                {
                    csvPath = Path.Combine(SnapshotCacheDir, scope == "disk" ? "disk-history.csv" : "net-history.csv");
                }
            }
            if (snap != null && !string.IsNullOrEmpty(usageStreamPath))
                WriteFast(usageStreamPath, snap);
            if (!File.Exists(csvPath))
            {
                string header = scope == "disk"
                    ? "Date,ReadBytes,WriteBytes,ReadGiB,WriteGiB\n"
                    : "Date,DownBytes,UpBytes,DownGiB,UpGiB\n";
                WriteBytesFast(csvPath, Utf8NoBom.GetBytes(header));
            }
            try
            {
                Process.Start(new ProcessStartInfo(csvPath) { UseShellExecute = true });
                return true;
            }
            catch (Exception ex)
            {
                error = ex.Message;
                return false;
            }
        }
        error = "Unknown usage command";
        return false;
    }
}
