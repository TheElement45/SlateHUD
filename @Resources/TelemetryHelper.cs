using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Management;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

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
        public string LhmSource;     // "auto", "wmi", "http"
        public string LhmEndpoint;   // validated loopback HTTP URL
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
        var sb = new StringBuilder(GpuSnapshot(values, now));
        if (!string.IsNullOrEmpty(pageFile)) sb.Append("\nPAGEFILE=").Append(pageFile);
        if (!string.IsNullOrEmpty(cpuTempLine)) sb.Append("\nCPUTEMP=").Append(cpuTempLine);
        if (!string.IsNullOrEmpty(extGpuLine)) sb.Append("\nEXTGPU=").Append(extGpuLine);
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

    internal static TelemetryConfig ParseTelemetryConfig(string variablesText, string userSettingsText)
    {
        var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        ApplyIniVariables(variablesText, map);
        ApplyIniVariables(userSettingsText, map);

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
            LhmSource = source,
            LhmEndpoint = endpoint
        };
    }

    static TelemetryConfig GetTelemetryConfig(string baseDir, out bool changed)
    {
        string varPath = Path.Combine(baseDir, "Variables.inc");
        string userPath = Path.Combine(baseDir, "UserSettings.inc");
        DateTime varTime = DateTime.MinValue;
        DateTime userTime = DateTime.MinValue;
        try { if (File.Exists(varPath)) varTime = File.GetLastWriteTimeUtc(varPath); } catch { }
        try { if (File.Exists(userPath)) userTime = File.GetLastWriteTimeUtc(userPath); } catch { }

        if (!hasCachedConfig || varTime != lastVariablesWriteUtc || userTime != lastUserSettingsWriteUtc)
        {
            changed = hasCachedConfig;
            string varText = File.Exists(varPath) ? ReadTextSafe(varPath) : "";
            string userText = File.Exists(userPath) ? ReadTextSafe(userPath) : "";
            cachedTelemetryConfig = ParseTelemetryConfig(varText, userText);
            lastVariablesWriteUtc = varTime;
            lastUserSettingsWriteUtc = userTime;
            hasCachedConfig = true;
            return cachedTelemetryConfig;
        }

        changed = false;
        return cachedTelemetryConfig;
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

    internal static List<LhmSensorSample> ParseLhmJson(string json)
    {
        var samples = new List<LhmSensorSample>();
        if (string.IsNullOrWhiteSpace(json)) return samples;
        var root = new JavaScriptSerializer().DeserializeObject(json) as Dictionary<string, object>;
        if (root == null) return samples;
        WalkLhmJson(root, "", "", samples);
        return samples;
    }

    static List<LhmSensorSample> ReadLhmWmi()
    {
        var samples = new List<LhmSensorSample>();
        try
        {
            var scope = new ManagementScope(@"\\.\root\LibreHardwareMonitor");
            scope.Connect();

            var hwTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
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

            using (var searcher = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT Name, SensorType, Value, Parent, Identifier FROM Sensor")))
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
            req.Timeout = LhmHttpTimeoutMs;
            req.ReadWriteTimeout = LhmHttpTimeoutMs;
            req.AllowAutoRedirect = false;
            req.Proxy = null;
            req.UserAgent = "SlateHUD/2.4";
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
        if (cfg.LhmSource == "auto" || cfg.LhmSource == "wmi")
            samples = await Task.Run(() => ReadLhmWmi());
        if ((samples == null || samples.Count == 0) && (cfg.LhmSource == "auto" || cfg.LhmSource == "http"))
            samples = await ReadLhmHttpAsync(cfg.LhmEndpoint);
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

    static byte[] ReadSharedMemoryBytes(string[] mapNames, int maxBytes)
    {
        if (mapNames == null || maxBytes <= 0) return null;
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
                if (pView == IntPtr.Zero) continue;
                MemoryBasicInformation mbi;
                if (VirtualQuery(pView, out mbi, (UIntPtr)Marshal.SizeOf(typeof(MemoryBasicInformation))) == UIntPtr.Zero)
                    continue;
                ulong regionSize = mbi.RegionSize.ToUInt64();
                if (regionSize == 0) continue;
                int len = (int)Math.Min((ulong)maxBytes, regionSize);
                if (len <= 0) continue;
                byte[] buf = new byte[len];
                Marshal.Copy(pView, buf, 0, len);
                return buf;
            }
            catch
            {
            }
            finally
            {
                if (pView != IntPtr.Zero) { try { UnmapViewOfFile(pView); } catch { } }
                if (hMap != IntPtr.Zero) { try { CloseHandle(hMap); } catch { } }
            }
        }
        return null;
    }

    static Encoding AnsiEncoding()
    {
        try { return Encoding.GetEncoding(1252); }
        catch { return Encoding.Default; }
    }

    static string ReadAnsiZ(byte[] data, int offset, int maxLen)
    {
        if (data == null || offset < 0 || offset >= data.Length || maxLen <= 0) return "";
        int limit = Math.Min(maxLen, data.Length - offset);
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

    internal static LhmTelemetryResult ParseHWiNFOBuffer(byte[] data, long nowUnixSeconds)
    {
        LhmTelemetryResult result = EmptyTelemetryResult();
        if (data == null || data.Length < 44) return result;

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
            (long)sensorOffset + (long)sensorCount * (long)sensorSize > data.Length)
            return result;
        if (readingOffset < 44 || readingSize < 316 || readingCount > 32768 ||
            (long)readingOffset + (long)readingCount * (long)readingSize > data.Length)
            return result;

        result.Reachable = true;

        var sensorTypes = new string[sensorCount];
        var sensorIsGpu = new bool[sensorCount];
        var sensorIsIntegrated = new bool[sensorCount];
        for (uint s = 0; s < sensorCount; s++)
        {
            int sOff = (int)((long)sensorOffset + (long)s * (long)sensorSize);
            string origName = ReadAnsiZ(data, sOff + 8, 128);
            string userName = ReadAnsiZ(data, sOff + 136, 128);
            string name = !string.IsNullOrWhiteSpace(origName) ? origName : userName;
            bool isGpu;
            bool isIntegrated;
            sensorTypes[s] = ClassifyHwinfoSensor(name, out isGpu, out isIntegrated);
            sensorIsGpu[s] = isGpu;
            sensorIsIntegrated[s] = isIntegrated;
        }

        int bestCpuScore = -1;
        var gpuBuckets = new Dictionary<uint, ExtGpuCandidate>();
        var gpuOrder = new List<uint>();

        for (uint r = 0; r < readingCount; r++)
        {
            int rOff = (int)((long)readingOffset + (long)r * (long)readingSize);
            int tReading = BitConverter.ToInt32(data, rOff);
            uint sensorIndex = BitConverter.ToUInt32(data, rOff + 4);
            if (sensorIndex >= sensorCount) continue;

            string hwType = sensorTypes[sensorIndex];
            if (string.IsNullOrEmpty(hwType)) continue;

            string labelOrig = ReadAnsiZ(data, rOff + 12, 128);
            string labelUser = ReadAnsiZ(data, rOff + 140, 128);
            string label = !string.IsNullOrWhiteSpace(labelOrig) ? labelOrig : labelUser;
            if (string.IsNullOrWhiteSpace(label)) continue;

            string unit = ReadAnsiZ(data, rOff + 268, 16);
            double val = BitConverter.ToDouble(data, rOff + 284);
            if (!IsFiniteDouble(val)) continue;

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
        byte[] buf = ReadSharedMemoryBytes(new[] { @"Global\HWiNFO_SENS_SM2", @"Local\HWiNFO_SENS_SM2", "HWiNFO_SENS_SM2" }, 4 * 1024 * 1024);
        return ParseHWiNFOBuffer(buf, nowUnixSeconds);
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
        LhmTelemetryResult result = EmptyTelemetryResult();
        if (data == null || data.Length < 24) return result;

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
        if (entriesEnd > data.Length) return result;

        result.Reachable = true;

        var gpuBuckets = new Dictionary<uint, ExtGpuCandidate>();
        var gpuOrder = new List<uint>();

        if (version >= 0x00020000u && headerSize >= 32)
        {
            uint numGpuEntries = BitConverter.ToUInt32(data, 24);
            uint gpuEntrySize = BitConverter.ToUInt32(data, 28);
            if (numGpuEntries > 0 && numGpuEntries <= 64 && gpuEntrySize >= 1304 &&
                entriesEnd + (long)numGpuEntries * (long)gpuEntrySize <= data.Length)
            {
                for (uint g = 0; g < numGpuEntries; g++)
                {
                    int gOff = (int)(entriesEnd + (long)g * (long)gpuEntrySize);
                    string gpuId = ReadAnsiZ(data, gOff, 260);
                    string family = ReadAnsiZ(data, gOff + 260, 260);
                    string device = ReadAnsiZ(data, gOff + 520, 260);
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
        for (uint i = 0; i < numEntries; i++)
        {
            int eOff = (int)((long)headerSize + (long)i * (long)entrySize);
            string srcName = ReadAnsiZ(data, eOff, 260);
            if (string.IsNullOrWhiteSpace(srcName)) continue;
            string srcUnits = ReadAnsiZ(data, eOff + 260, 260);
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
                continue;
            }

            if (dwGpu >= 64u) continue;

            ExtGpuCandidate cand;
            if (!gpuBuckets.TryGetValue(dwGpu, out cand))
            {
                cand = CreateExtGpuCandidate("GpuOther", false);
                gpuOrder.Add(dwGpu);
            }

            string norm = Regex.Replace(lower, @"^gpu\d+\s+", "");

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
        byte[] buf = ReadSharedMemoryBytes(new[] { "MAHMSharedMemory", @"Global\MAHMSharedMemory" }, 4 * 1024 * 1024);
        return ParseAfterburnerBuffer(buf, nowUnixSeconds);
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
        if (combined.HasCpuTemp && (!needExternalGpu || combined.HasGpu))
        {
            outcome.Telemetry = combined;
            return outcome;
        }

        MergeExternalTelemetry(ref combined, ReadAfterburnerTelemetry(nowUnixSeconds), needExternalGpu);
        if (combined.HasCpuTemp && (!needExternalGpu || combined.HasGpu))
        {
            outcome.Telemetry = combined;
            return outcome;
        }

        if (allowLhmNow)
        {
            outcome.LhmTried = true;
            LhmTelemetryResult lhm = await ReadLhmTelemetryAsync(cfg);
            outcome.LhmReachable = lhm.Reachable;
            MergeExternalTelemetry(ref combined, lhm, needExternalGpu);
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

    static string ReadPageFile()
    {
        try
        {
            PerformanceInformation perf = new PerformanceInformation();
            perf.cb = (uint)Marshal.SizeOf(typeof(PerformanceInformation));
            if (!GetPerformanceInfo(out perf, perf.cb)) return null;
            ulong pageSize = perf.PageSize.ToUInt64();
            if (pageSize == 0) return null;
            ulong usedBytes = 0, totalBytes = 0;
            bool ok = EnumPageFiles((IntPtr context, ref EnumPageFileInformation info, string file) =>
            {
                usedBytes += info.TotalInUse.ToUInt64() * pageSize;
                totalBytes += info.TotalSize.ToUInt64() * pageSize;
                return true;
            }, IntPtr.Zero);
            if (!ok) return null;
            return usedBytes.ToString(CultureInfo.InvariantCulture) + "," + totalBytes.ToString(CultureInfo.InvariantCulture);
        }
        catch { return null; }
    }

    static bool NvmlInit()
    {
        try
        {
            if (!nvmlInitialized)
            {
                if (nvmlInit_v2() != 0) return false;
                nvmlInitialized = true;
            }
            if (nvmlDeviceGetHandleByIndex_v2(0, out gpuDev) == 0) return true;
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
            bool hasPower = nvmlDeviceGetPowerUsage(gpuDev, out mw) == 0;
            bool hasFan = nvmlDeviceGetFanSpeed(gpuDev, out fan) == 0;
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
}
