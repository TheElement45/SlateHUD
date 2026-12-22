// SlateHUD.dll - thin native x64 Rainmeter plugin bridge for SlateHUDHelper.
// Reads lock-free snapshots from Local\SlateHUDHelper.SharedState (with disk cache fallback)
// and dispatches non-blocking commands over \\.\pipe\SlateHUDHelper.Pipe (with CLI fallback).

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <atomic>
#include <cstdint>
#include <cstring>
#include <cwctype>
#include <deque>
#include <memory>
#include <string>

namespace {

const wchar_t* kSharedMemoryName = L"Local\\SlateHUDHelper.SharedState";
const wchar_t* kPluginActiveEventName = L"Local\\SlateHUDHelper.PluginActive.v3";
const wchar_t* kPipeName = L"\\\\.\\pipe\\SlateHUDHelper.Pipe";
const wchar_t* kMediaWakeName = L"Local\\SlateHUDHelper.MediaWake";
const wchar_t* kDaemonMutexName = L"Local\\SlateHUDHelper.Daemon";

SRWLOCK g_EnsureLock = SRWLOCK_INIT;
ULONGLONG g_LastEnsureSpawnTick = 0;

SRWLOCK g_PluginActiveLock = SRWLOCK_INIT;
int g_ActiveMeasureCount = 0;
HANDLE g_PluginActiveEvent = nullptr;

void AcquirePluginActiveMarker() {
    AcquireSRWLockExclusive(&g_PluginActiveLock);
    ++g_ActiveMeasureCount;
    if (!g_PluginActiveEvent) {
        g_PluginActiveEvent = CreateEventW(nullptr, TRUE, TRUE, kPluginActiveEventName);
    }
    ReleaseSRWLockExclusive(&g_PluginActiveLock);
}

void ReleasePluginActiveMarker() {
    AcquireSRWLockExclusive(&g_PluginActiveLock);
    if (g_ActiveMeasureCount > 0 && --g_ActiveMeasureCount == 0 && g_PluginActiveEvent) {
        CloseHandle(g_PluginActiveEvent);
        g_PluginActiveEvent = nullptr;
    }
    ReleaseSRWLockExclusive(&g_PluginActiveLock);
}

const uint32_t kSharedMagic = 0x53485544u; // "SHUD"
const uint32_t kSharedVersion = 3u;
const int32_t kSharedSlotCount = 8;
const size_t kSharedHeaderBytes = 64;
const size_t kSharedSlotStride = 8192;
const int32_t kSharedMaxPayloadBytes = 8176;
const size_t kSharedTotalBytes = 73728;

enum RmGetType {
    RMG_MEASURENAME = 0,
    RMG_SKIN = 1
};

typedef LPCWSTR(__stdcall* FnRmReadString)(void* rm, LPCWSTR option, LPCWSTR defValue, BOOL replaceMeasures);
typedef LPCWSTR(__stdcall* FnRmReplaceVariables)(void* rm, LPCWSTR str);
typedef LPCWSTR(__stdcall* FnRmPathToAbsolute)(void* rm, LPCWSTR relativePath);
typedef void(__stdcall* FnRmExecute)(void* skin, LPCWSTR command);
typedef void*(__stdcall* FnRmGet)(void* rm, int type);

FnRmReadString g_RmReadString = nullptr;
FnRmReplaceVariables g_RmReplaceVariables = nullptr;
FnRmPathToAbsolute g_RmPathToAbsolute = nullptr;
FnRmExecute g_RmExecute = nullptr;
FnRmGet g_RmGet = nullptr;
INIT_ONCE g_ApiInitOnce = INIT_ONCE_STATIC_INIT;

BOOL CALLBACK InitRainmeterApi(PINIT_ONCE, PVOID, PVOID*) {
    HMODULE rmDll = GetModuleHandleW(L"Rainmeter.dll");
    if (rmDll) {
        g_RmReadString = reinterpret_cast<FnRmReadString>(GetProcAddress(rmDll, "RmReadString"));
        g_RmReplaceVariables = reinterpret_cast<FnRmReplaceVariables>(GetProcAddress(rmDll, "RmReplaceVariables"));
        g_RmPathToAbsolute = reinterpret_cast<FnRmPathToAbsolute>(GetProcAddress(rmDll, "RmPathToAbsolute"));
        g_RmExecute = reinterpret_cast<FnRmExecute>(GetProcAddress(rmDll, "RmExecute"));
        g_RmGet = reinterpret_cast<FnRmGet>(GetProcAddress(rmDll, "RmGet"));
    }
    return TRUE;
}

void EnsureApiResolved() {
    InitOnceExecuteOnce(&g_ApiInitOnce, InitRainmeterApi, nullptr, nullptr);
}

struct MeasureHandle {
    void* skin = nullptr;
    std::atomic<bool> alive{true};
    SRWLOCK cfgLock = SRWLOCK_INIT;
    SRWLOCK lifeLock = SRWLOCK_INIT;
    std::wstring helperPath;
    std::wstring finishAction;
};

SRWLOCK g_SharedLock = SRWLOCK_INIT;
int g_SharedRefCount = 0;
HANDLE g_SharedMap = nullptr;
const uint8_t* g_SharedView = nullptr;
ULONGLONG g_SharedNextOpenRetryTick = 0;
ULONGLONG g_SharedFirstMissTick = 0;

ULONGLONG StartupAwareBackoffMs(ULONGLONG nowTick, ULONGLONG& firstMissTick, ULONGLONG fastMs, ULONGLONG steadyMs) {
    if (firstMissTick == 0) {
        firstMissTick = nowTick;
    }
    return (nowTick - firstMissTick < 5000) ? fastMs : steadyMs;
}

void AcquireSharedRef() {
    AcquireSRWLockExclusive(&g_SharedLock);
    ++g_SharedRefCount;
    ReleaseSRWLockExclusive(&g_SharedLock);
}

void ReleaseSharedRef() {
    AcquireSRWLockExclusive(&g_SharedLock);
    if (g_SharedRefCount > 0 && --g_SharedRefCount == 0) {
        if (g_SharedView) {
            UnmapViewOfFile(g_SharedView);
            g_SharedView = nullptr;
        }
        if (g_SharedMap) {
            CloseHandle(g_SharedMap);
            g_SharedMap = nullptr;
        }
        g_SharedNextOpenRetryTick = 0;
        g_SharedFirstMissTick = 0;
    }
    ReleaseSRWLockExclusive(&g_SharedLock);
}

const uint8_t* GetOrOpenSharedView(ULONGLONG nowTick) {
    AcquireSRWLockShared(&g_SharedLock);
    if (g_SharedView) {
        const uint8_t* view = g_SharedView;
        ReleaseSRWLockShared(&g_SharedLock);
        return view;
    }
    if (nowTick < g_SharedNextOpenRetryTick) {
        ReleaseSRWLockShared(&g_SharedLock);
        return nullptr;
    }
    ReleaseSRWLockShared(&g_SharedLock);

    AcquireSRWLockExclusive(&g_SharedLock);
    if (!g_SharedView && nowTick >= g_SharedNextOpenRetryTick) {
        HANDLE hMap = g_SharedMap ? g_SharedMap : OpenFileMappingW(FILE_MAP_READ, FALSE, kSharedMemoryName);
        if (!hMap) {
            g_SharedNextOpenRetryTick = nowTick + StartupAwareBackoffMs(nowTick, g_SharedFirstMissTick, 100, 500);
        } else {
            const uint8_t* pView = reinterpret_cast<const uint8_t*>(
                MapViewOfFile(hMap, FILE_MAP_READ, 0, 0, kSharedTotalBytes));
            if (!pView) {
                CloseHandle(hMap);
                g_SharedMap = nullptr;
                g_SharedNextOpenRetryTick = nowTick + StartupAwareBackoffMs(nowTick, g_SharedFirstMissTick, 100, 500);
            } else {
                g_SharedMap = hMap;
                g_SharedView = pView;
                g_SharedNextOpenRetryTick = 0;
                g_SharedFirstMissTick = 0;
            }
        }
    }
    const uint8_t* view = g_SharedView;
    ReleaseSRWLockExclusive(&g_SharedLock);
    return view;
}

struct MeasureData {
    void* rm = nullptr;
    int slotIndex = -1;
    bool hasUpdated = false;
    bool hasSharedSeq = false;
    uint32_t lastSeq = 0u;
    uint32_t lastWriterGen = 0u;
    ULONGLONG nextShmRetryTick = 0;
    ULONGLONG firstShmMissTick = 0;
    ULONGLONG nextFallbackRetryTick = 0;
    ULONGLONG firstFallbackMissTick = 0;
    bool hasDiskMeta = false;
    std::wstring lastDiskPath;
    DWORD lastDiskVolume = 0;
    DWORD lastDiskIndexHigh = 0;
    DWORD lastDiskIndexLow = 0;
    FILETIME lastDiskWriteTime{};
    DWORD lastDiskSizeHigh = 0;
    DWORD lastDiskSizeLow = 0;
    std::wstring localFallbackPath;
    std::wstring fallbackPath;
    std::wstring cachedText;
    std::shared_ptr<MeasureHandle> handle;
};

std::wstring TrimWide(const std::wstring& s) {
    size_t start = 0;
    while (start < s.size() && std::iswspace(s[start])) start++;
    size_t end = s.size();
    while (end > start && std::iswspace(s[end - 1])) end--;
    return s.substr(start, end - start);
}

std::string TrimAscii(const std::string& s) {
    size_t start = 0;
    while (start < s.size() && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r' || s[start] == '\n')) start++;
    size_t end = s.size();
    while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r' || s[end - 1] == '\n')) end--;
    return s.substr(start, end - start);
}

int ParseSlotIndex(const std::wstring& streamName) {
    std::wstring s = TrimWide(streamName);
    for (size_t i = 0; i < s.size(); i++) s[i] = static_cast<wchar_t>(std::towlower(s[i]));
    if (s == L"media" || s == L"media.txt") return 0;
    if (s == L"mediahealth" || s == L"media-health" || s == L"media-health.txt") return 1;
    if (s == L"gpu" || s == L"gpu.txt") return 2;
    if (s == L"monitors" || s == L"monitors.txt") return 3;
    if (s == L"helperhealth" || s == L"helper-health" || s == L"helper-health.txt") return 4;
    if (s == L"network" || s == L"network.txt") return 5;
    if (s == L"battery" || s == L"battery.txt") return 6;
    if (s == L"usage" || s == L"usage.txt") return 7;
    return -1;
}

const wchar_t* SlotFileName(int slotIndex) {
    switch (slotIndex) {
    case 0: return L"media.txt";
    case 1: return L"media-health.txt";
    case 2: return L"gpu.txt";
    case 3: return L"monitors.txt";
    case 4: return L"helper-health.txt";
    case 5: return L"network.txt";
    case 6: return L"battery.txt";
    case 7: return L"usage.txt";
    default: return nullptr;
    }
}

std::wstring ResolveLocalAppDataFallback(int slotIndex) {
    const wchar_t* fileName = SlotFileName(slotIndex);
    if (!fileName) return std::wstring();
    DWORD needed = GetEnvironmentVariableW(L"LOCALAPPDATA", nullptr, 0);
    if (needed == 0) return std::wstring();
    std::wstring localApp(static_cast<size_t>(needed), L'\0');
    DWORD copied = GetEnvironmentVariableW(L"LOCALAPPDATA", &localApp[0], needed);
    if (copied == 0 || copied >= needed) return std::wstring();
    localApp.resize(copied);
    if (!localApp.empty() && localApp.back() != L'\\' && localApp.back() != L'/') {
        localApp.push_back(L'\\');
    }
    return localApp + L"SlateHUD\\Cache\\" + fileName;
}

void AssignUtf8ToWide(const char* data, size_t size, std::wstring& dest) {
    if (!data || size == 0) {
        dest.clear();
        return;
    }
    if (size <= static_cast<size_t>(kSharedMaxPayloadBytes)) {
        wchar_t wideBuf[kSharedMaxPayloadBytes];
        int written = MultiByteToWideChar(CP_UTF8, 0, data, static_cast<int>(size), wideBuf, kSharedMaxPayloadBytes);
        if (written > 0) {
            dest.assign(wideBuf, static_cast<size_t>(written));
            return;
        }
    }
    int len = MultiByteToWideChar(CP_UTF8, 0, data, static_cast<int>(size), nullptr, 0);
    if (len <= 0) {
        dest.clear();
        return;
    }
    dest.resize(static_cast<size_t>(len));
    MultiByteToWideChar(CP_UTF8, 0, data, static_cast<int>(size), &dest[0], len);
}

std::wstring Utf8ToWide(const std::string& utf8) {
    std::wstring out;
    AssignUtf8ToWide(utf8.data(), utf8.size(), out);
    return out;
}

std::string WideToUtf8(const std::wstring& wide) {
    if (wide.empty()) return std::string();
    int len = WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0, nullptr, nullptr);
    if (len <= 0) return std::string();
    std::string out(static_cast<size_t>(len), '\0');
    WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), &out[0], len, nullptr, nullptr);
    return out;
}

enum ShmReadResult {
    ShmUnavailable = 0,
    ShmUnchanged = 1,
    ShmUpdated = 2,
    ShmContended = 3
};

ShmReadResult TryReadSharedMemory(MeasureData* m, ULONGLONG nowTick) {
    if (!m || m->slotIndex < 0 || m->slotIndex >= kSharedSlotCount) {
        if (m) {
            m->hasSharedSeq = false;
            m->lastSeq = 0u;
            m->lastWriterGen = 0u;
        }
        return ShmUnavailable;
    }
    if (nowTick < m->nextShmRetryTick) {
        return ShmUnavailable;
    }

    const uint8_t* pView = GetOrOpenSharedView(nowTick);
    if (!pView) {
        m->hasSharedSeq = false;
        m->lastSeq = 0u;
        m->lastWriterGen = 0u;
        return ShmUnavailable;
    }

    const volatile uint32_t* header = reinterpret_cast<const volatile uint32_t*>(pView);
    if (header[0] != kSharedMagic || header[1] != kSharedVersion ||
        static_cast<int32_t>(header[2]) < kSharedSlotCount ||
        static_cast<size_t>(header[3]) != kSharedSlotStride) {
        m->hasSharedSeq = false;
        m->lastSeq = 0u;
        m->lastWriterGen = 0u;
        m->nextShmRetryTick = nowTick + StartupAwareBackoffMs(nowTick, m->firstShmMissTick, 100, 500);
        return ShmUnavailable;
    }

    uint32_t writerGen = header[4];
    const size_t slotOffset = kSharedHeaderBytes + static_cast<size_t>(m->slotIndex) * kSharedSlotStride;
    const volatile uint32_t* pSeq = reinterpret_cast<const volatile uint32_t*>(pView + slotOffset);
    const volatile int32_t* pLen = reinterpret_cast<const volatile int32_t*>(pView + slotOffset + 4);
    const char* pPayload = reinterpret_cast<const char*>(pView + slotOffset + 8);
    char rawBuf[kSharedMaxPayloadBytes];

    for (int attempt = 0; attempt < 8; attempt++) {
        uint32_t seq1 = *pSeq;
        std::atomic_thread_fence(std::memory_order_acquire);
        if (seq1 == 0u) {
            m->hasSharedSeq = false;
            m->lastSeq = 0u;
            m->lastWriterGen = 0u;
            m->nextShmRetryTick = nowTick + StartupAwareBackoffMs(nowTick, m->firstShmMissTick, 100, 500);
            return ShmUnavailable;
        }
        if (attempt == 0 && m->hasSharedSeq && writerGen != 0u && writerGen == m->lastWriterGen &&
            (seq1 & 1u) == 0u && seq1 == m->lastSeq && header[4] == writerGen) {
            m->firstShmMissTick = 0;
            return ShmUnchanged;
        }
        if ((seq1 & 1u) != 0u) {
            if (attempt < 4) YieldProcessor();
            else Sleep(0);
            continue;
        }
        int32_t len = *pLen;
        if (len < 0 || len > kSharedMaxPayloadBytes) {
            if (attempt < 4) YieldProcessor();
            else Sleep(0);
            continue;
        }
        if (len > 0) std::memcpy(rawBuf, pPayload, static_cast<size_t>(len));
        std::atomic_thread_fence(std::memory_order_acquire);
        uint32_t seq2 = *pSeq;
        if (seq1 == seq2) {
            AssignUtf8ToWide(rawBuf, static_cast<size_t>(len), m->cachedText);
            m->lastSeq = seq1;
            m->lastWriterGen = writerGen;
            m->hasSharedSeq = (writerGen != 0u);
            m->nextShmRetryTick = 0;
            m->firstShmMissTick = 0;
            m->hasDiskMeta = false;
            return ShmUpdated;
        }
    }
    return ShmContended;
}

bool TryReadDiskFallback(MeasureData* m, const std::wstring& path, bool& unchanged) {
    unchanged = false;
    if (!m || path.empty()) return false;
    HANDLE hFile = CreateFileW(
        path.c_str(),
        GENERIC_READ,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        nullptr,
        OPEN_EXISTING,
        FILE_ATTRIBUTE_NORMAL,
        nullptr);
    if (hFile == INVALID_HANDLE_VALUE) return false;

    BY_HANDLE_FILE_INFORMATION info{};
    bool haveInfo = GetFileInformationByHandle(hFile, &info) != FALSE;
    if (haveInfo && m->hasDiskMeta &&
        m->lastDiskPath == path &&
        m->lastDiskVolume == info.dwVolumeSerialNumber &&
        m->lastDiskIndexHigh == info.nFileIndexHigh &&
        m->lastDiskIndexLow == info.nFileIndexLow &&
        m->lastDiskWriteTime.dwLowDateTime == info.ftLastWriteTime.dwLowDateTime &&
        m->lastDiskWriteTime.dwHighDateTime == info.ftLastWriteTime.dwHighDateTime &&
        m->lastDiskSizeHigh == info.nFileSizeHigh &&
        m->lastDiskSizeLow == info.nFileSizeLow) {
        CloseHandle(hFile);
        unchanged = true;
        return true;
    }

    LARGE_INTEGER fileSize{};
    if (!GetFileSizeEx(hFile, &fileSize) || fileSize.QuadPart < 0 || fileSize.QuadPart > 262144) {
        CloseHandle(hFile);
        return false;
    }

    size_t toRead = static_cast<size_t>(fileSize.QuadPart);
    std::string data;
    data.resize(toRead);
    size_t totalRead = 0;
    while (totalRead < toRead) {
        DWORD chunk = 0;
        if (!ReadFile(hFile, &data[totalRead], static_cast<DWORD>(toRead - totalRead), &chunk, nullptr) || chunk == 0) {
            break;
        }
        totalRead += chunk;
    }
    CloseHandle(hFile);

    size_t offset = 0;
    if (totalRead >= 3 &&
        static_cast<unsigned char>(data[0]) == 0xEF &&
        static_cast<unsigned char>(data[1]) == 0xBB &&
        static_cast<unsigned char>(data[2]) == 0xBF) {
        offset = 3;
    }
    AssignUtf8ToWide(data.data() + offset, totalRead - offset, m->cachedText);
    if (haveInfo) {
        m->hasDiskMeta = true;
        m->lastDiskPath = path;
        m->lastDiskVolume = info.dwVolumeSerialNumber;
        m->lastDiskIndexHigh = info.nFileIndexHigh;
        m->lastDiskIndexLow = info.nFileIndexLow;
        m->lastDiskWriteTime = info.ftLastWriteTime;
        m->lastDiskSizeHigh = info.nFileSizeHigh;
        m->lastDiskSizeLow = info.nFileSizeLow;
    } else {
        m->hasDiskMeta = false;
    }
    return true;
}

bool OverlappedTransfer(HANDLE hPipe, HANDLE hEvent, void* buf, DWORD len, bool isWrite, DWORD timeoutMs, DWORD& transferred) {
    transferred = 0;
    ResetEvent(hEvent);
    OVERLAPPED ov{};
    ov.hEvent = hEvent;
    BOOL ok = isWrite
        ? WriteFile(hPipe, buf, len, &transferred, &ov)
        : ReadFile(hPipe, buf, len, &transferred, &ov);
    if (!ok) {
        DWORD err = GetLastError();
        if (err != ERROR_IO_PENDING) return false;
        DWORD wait = WaitForSingleObject(hEvent, timeoutMs);
        if (wait != WAIT_OBJECT_0) {
            CancelIoEx(hPipe, &ov);
            GetOverlappedResult(hPipe, &ov, &transferred, TRUE);
            return false;
        }
        if (!GetOverlappedResult(hPipe, &ov, &transferred, FALSE)) return false;
    }
    return true;
}

bool TrySendPipeCommand(const std::string& cmdUtf8, std::string& replyUtf8) {
    replyUtf8.clear();
    HANDLE hPipe = INVALID_HANDLE_VALUE;
    for (int attempt = 0; attempt < 2; attempt++) {
        hPipe = CreateFileW(
            kPipeName,
            GENERIC_READ | GENERIC_WRITE,
            0,
            nullptr,
            OPEN_EXISTING,
            FILE_FLAG_OVERLAPPED,
            nullptr);
        if (hPipe != INVALID_HANDLE_VALUE) break;
        if (GetLastError() != ERROR_PIPE_BUSY || attempt == 1 || !WaitNamedPipeW(kPipeName, 150)) {
            return false;
        }
    }
    if (hPipe == INVALID_HANDLE_VALUE) return false;

    HANDLE hEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (!hEvent) {
        CloseHandle(hPipe);
        return false;
    }

    std::string line = cmdUtf8 + "\n";
    DWORD written = 0;
    bool writeOk = OverlappedTransfer(hPipe, hEvent, &line[0], static_cast<DWORD>(line.size()), true, 2000, written);
    if (!writeOk || written != line.size()) {
        CloseHandle(hEvent);
        CloseHandle(hPipe);
        return false;
    }

    char buf[512];
    DWORD read = 0;
    std::string reply;
    ULONGLONG deadline = GetTickCount64() + 2000;
    for (;;) {
        ULONGLONG now = GetTickCount64();
        if (now >= deadline) break;
        DWORD remaining = static_cast<DWORD>(deadline - now);
        if (!OverlappedTransfer(hPipe, hEvent, buf, sizeof(buf), false, remaining, read) || read == 0) {
            break;
        }
        reply.append(buf, read);
        if (reply.find('\n') != std::string::npos || reply.size() > 2048) break;
    }
    CloseHandle(hEvent);
    CloseHandle(hPipe);
    replyUtf8 = TrimAscii(reply);
    return !replyUtf8.empty();
}

void RunCliFallback(const std::wstring& helperPath, const std::wstring& args, bool waitForExit, bool detached = false) {
    if (helperPath.empty()) return;
    std::wstring cmdLine = L"\"" + helperPath + L"\" " + args;
    STARTUPINFOW si{};
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    PROCESS_INFORMATION pi{};
    DWORD creationFlags = CREATE_NO_WINDOW | (detached ? DETACHED_PROCESS : 0u);
    if (CreateProcessW(nullptr, &cmdLine[0], nullptr, nullptr, FALSE, creationFlags, nullptr, nullptr, &si, &pi)) {
        if (waitForExit) WaitForSingleObject(pi.hProcess, 8000);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
    }
}

void TryNativeEnsureDaemon(const std::wstring& helperPath) {
    HANDLE hMutex = OpenMutexW(SYNCHRONIZE, FALSE, kDaemonMutexName);
    if (hMutex) {
        CloseHandle(hMutex);
        return;
    }
    AcquireSRWLockExclusive(&g_EnsureLock);
    ULONGLONG now = GetTickCount64();
    if (g_LastEnsureSpawnTick != 0 && now - g_LastEnsureSpawnTick < 5000) {
        ReleaseSRWLockExclusive(&g_EnsureLock);
        return;
    }
    g_LastEnsureSpawnTick = now;
    ReleaseSRWLockExclusive(&g_EnsureLock);
    RunCliFallback(helperPath, L"daemon", false, true);
}

void SignalMediaWake() {
    HANDLE hEvent = OpenEventW(EVENT_MODIFY_STATE, FALSE, kMediaWakeName);
    if (hEvent) {
        SetEvent(hEvent);
        CloseHandle(hEvent);
    }
}

std::wstring EscapeLuaSingleQuoted(const std::wstring& s) {
    std::wstring out;
    out.reserve(s.size());
    for (size_t i = 0; i < s.size(); i++) {
        wchar_t ch = s[i];
        if (ch == L'\r' || ch == L'\n') {
            out.push_back(L' ');
        } else if (ch == L'\\' || ch == L'\'') {
            out.push_back(L'\\');
            out.push_back(ch);
        } else if (ch == L'[') {
            out.push_back(L'\xFF3B');
        } else if (ch == L']') {
            out.push_back(L'\xFF3D');
        } else {
            out.push_back(ch);
        }
    }
    return out;
}

struct BangJob {
    std::shared_ptr<MeasureHandle> handle;
    std::wstring args;
    bool isSeek = false;
};

void ExecuteBangJob(BangJob* job) {
    if (!job || !job->handle || !job->handle->alive.load()) return;

    std::wstring trimmed = TrimWide(job->args);
    if (trimmed.empty()) return;

    std::wstring firstToken;
    for (size_t i = 0; i < trimmed.size(); i++) {
        if (std::iswspace(trimmed[i])) break;
        firstToken.push_back(static_cast<wchar_t>(std::towlower(trimmed[i])));
    }

    std::wstring helperPath;
    std::wstring finishAction;
    AcquireSRWLockShared(&job->handle->cfgLock);
    helperPath = job->handle->helperPath;
    finishAction = job->handle->finishAction;
    ReleaseSRWLockShared(&job->handle->cfgLock);

    bool forceCli = (firstToken == L"ensure" || firstToken == L"initnotes" ||
                     firstToken == L"launchgame" || firstToken == L"daemon");

    std::string replyUtf8;
    bool dispatched = false;
    if (firstToken == L"ensure") {
        TryNativeEnsureDaemon(helperPath);
        dispatched = true;
    } else if (!forceCli) {
        dispatched = TrySendPipeCommand(WideToUtf8(trimmed), replyUtf8);
    }
    if (!dispatched) {
        RunCliFallback(helperPath, trimmed, firstToken != L"daemon");
        if (!forceCli) SignalMediaWake();
    }

    if (!finishAction.empty() && job->handle->alive.load() && g_RmExecute) {
        std::wstring command = finishAction;
        if (replyUtf8.compare(0, 11, "MEDIA:ERROR") == 0) {
            std::wstring errWide = EscapeLuaSingleQuoted(Utf8ToWide(replyUtf8));
            size_t pos = command.find(L"FinishControl()");
            if (pos != std::wstring::npos) {
                command.replace(pos, 15, L"FinishControl('" + errWide + L"')");
            }
        }
        AcquireSRWLockShared(&job->handle->lifeLock);
        if (job->handle->alive.load() && job->handle->skin) {
            g_RmExecute(job->handle->skin, command.c_str());
        }
        ReleaseSRWLockShared(&job->handle->lifeLock);
    }
}

SRWLOCK g_QueueLock = SRWLOCK_INIT;
std::deque<std::unique_ptr<BangJob>> g_BangQueue;
bool g_QueueWorkerRunning = false;

VOID CALLBACK QueueWorkerCallback(PTP_CALLBACK_INSTANCE instance, PVOID context) {
    HMODULE pinned = static_cast<HMODULE>(context);
    for (;;) {
        std::unique_ptr<BangJob> job;
        AcquireSRWLockExclusive(&g_QueueLock);
        if (g_BangQueue.empty()) {
            g_QueueWorkerRunning = false;
            ReleaseSRWLockExclusive(&g_QueueLock);
            break;
        }
        job = std::move(g_BangQueue.front());
        g_BangQueue.pop_front();
        ReleaseSRWLockExclusive(&g_QueueLock);

        ExecuteBangJob(job.get());
    }
    if (pinned) {
        FreeLibraryWhenCallbackReturns(instance, pinned);
    }
}

bool IsSeekCommand(const std::wstring& args) {
    std::wstring trimmed = TrimWide(args);
    if (trimmed.size() < 4) return false;
    for (size_t i = 0; i < 4; i++) {
        if (std::towlower(trimmed[i]) != L"seek"[i]) return false;
    }
    return trimmed.size() == 4 || std::iswspace(trimmed[4]);
}

void EnqueueBangJob(std::unique_ptr<BangJob> job) {
    bool startWorker = false;
    AcquireSRWLockExclusive(&g_QueueLock);
    if (job->isSeek) {
        for (size_t i = g_BangQueue.size(); i > 0; i--) {
            auto& existing = g_BangQueue[i - 1];
            if (existing->isSeek && existing->handle == job->handle) {
                existing->args = std::move(job->args);
                ReleaseSRWLockExclusive(&g_QueueLock);
                return;
            }
        }
    }
    g_BangQueue.push_back(std::move(job));
    if (!g_QueueWorkerRunning) {
        g_QueueWorkerRunning = true;
        startWorker = true;
    }
    ReleaseSRWLockExclusive(&g_QueueLock);

    if (startWorker) {
        HMODULE selfModule = nullptr;
        GetModuleHandleExW(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
            reinterpret_cast<LPCWSTR>(&QueueWorkerCallback),
            &selfModule);
        if (!TrySubmitThreadpoolCallback(QueueWorkerCallback, selfModule, nullptr)) {
            std::unique_ptr<BangJob> fallbackJob;
            AcquireSRWLockExclusive(&g_QueueLock);
            if (!g_BangQueue.empty()) {
                fallbackJob = std::move(g_BangQueue.front());
                g_BangQueue.pop_front();
            }
            g_QueueWorkerRunning = false;
            ReleaseSRWLockExclusive(&g_QueueLock);
            if (selfModule) FreeLibrary(selfModule);
            if (fallbackJob) ExecuteBangJob(fallbackJob.get());
        }
    }
}

} // namespace

extern "C" {

__declspec(dllexport) void Initialize(void** data, void* rm) {
    EnsureApiResolved();
    AcquirePluginActiveMarker();
    AcquireSharedRef();
    auto* measure = new MeasureData();
    measure->rm = rm;
    measure->handle = std::make_shared<MeasureHandle>();
    if (g_RmGet) {
        measure->handle->skin = g_RmGet(rm, RMG_SKIN);
    }
    *data = measure;
}

__declspec(dllexport) void Reload(void* data, void* rm, double* /*maxValue*/) {
    auto* measure = static_cast<MeasureData*>(data);
    if (!measure) return;
    measure->rm = rm;

    std::wstring streamName;
    if (g_RmReadString) {
        LPCWSTR s = g_RmReadString(rm, L"Stream", L"", FALSE);
        if (s) streamName = s;
        LPCWSTR fb = g_RmReadString(rm, L"FallbackPath", L"", TRUE);
        if (fb && *fb) {
            LPCWSTR absFb = g_RmPathToAbsolute ? g_RmPathToAbsolute(rm, fb) : fb;
            measure->fallbackPath = absFb ? absFb : L"";
        } else {
            measure->fallbackPath.clear();
        }

        LPCWSTR hp = g_RmReadString(rm, L"HelperPath", L"#@#SlateHUDHelper.exe", TRUE);
        std::wstring hpResolved = hp ? hp : L"";
        if (!hpResolved.empty() && g_RmPathToAbsolute) {
            LPCWSTR absHp = g_RmPathToAbsolute(rm, hpResolved.c_str());
            if (absHp) hpResolved = absHp;
        }

        LPCWSTR fa = g_RmReadString(rm, L"FinishAction", L"", FALSE);
        std::wstring finish = fa ? fa : L"";

        if (measure->handle) {
            AcquireSRWLockExclusive(&measure->handle->cfgLock);
            measure->handle->helperPath = hpResolved;
            measure->handle->finishAction = finish;
            ReleaseSRWLockExclusive(&measure->handle->cfgLock);
        }
    }
    measure->slotIndex = ParseSlotIndex(streamName);
    measure->localFallbackPath = ResolveLocalAppDataFallback(measure->slotIndex);
    measure->hasSharedSeq = false;
    measure->lastSeq = 0u;
    measure->lastWriterGen = 0u;
    measure->nextShmRetryTick = 0;
    measure->firstShmMissTick = 0;
    measure->nextFallbackRetryTick = 0;
    measure->firstFallbackMissTick = 0;
    measure->hasDiskMeta = false;
    measure->lastDiskPath.clear();
}

__declspec(dllexport) double Update(void* data) {
    auto* measure = static_cast<MeasureData*>(data);
    if (!measure) return 0.0;
    measure->hasUpdated = true;

    ULONGLONG nowTick = GetTickCount64();
    ShmReadResult shm = TryReadSharedMemory(measure, nowTick);
    if (shm == ShmUnchanged || shm == ShmUpdated || shm == ShmContended) {
        return measure->cachedText.empty() ? 0.0 : 1.0;
    }
    if (nowTick < measure->nextFallbackRetryTick) {
        return measure->cachedText.empty() ? 0.0 : 1.0;
    }
    bool unchanged = false;
    if (!TryReadDiskFallback(measure, measure->localFallbackPath, unchanged) &&
        !TryReadDiskFallback(measure, measure->fallbackPath, unchanged)) {
        measure->cachedText.clear();
        measure->hasDiskMeta = false;
        measure->nextFallbackRetryTick = nowTick + StartupAwareBackoffMs(nowTick, measure->firstFallbackMissTick, 250, 1000);
        return 0.0;
    }
    measure->nextFallbackRetryTick = 0;
    measure->firstFallbackMissTick = 0;
    return measure->cachedText.empty() ? 0.0 : 1.0;
}

__declspec(dllexport) LPCWSTR GetString(void* data) {
    auto* measure = static_cast<MeasureData*>(data);
    if (!measure) return L"";
    if (!measure->hasUpdated) {
        Update(data);
    }
    return measure->cachedText.c_str();
}

__declspec(dllexport) void ExecuteBang(void* data, LPCWSTR args) {
    auto* measure = static_cast<MeasureData*>(data);
    if (!measure || !measure->handle || !args || !*args) return;

    LPCWSTR finalArgs = args;
    if (g_RmReplaceVariables && measure->rm) {
        LPCWSTR expanded = g_RmReplaceVariables(measure->rm, args);
        if (expanded) finalArgs = expanded;
    }
    std::unique_ptr<BangJob> job(new BangJob());
    job->handle = measure->handle;
    job->args = finalArgs;
    job->isSeek = IsSeekCommand(job->args);
    EnqueueBangJob(std::move(job));
}

__declspec(dllexport) void Finalize(void* data) {
    auto* measure = static_cast<MeasureData*>(data);
    if (!measure) return;
    if (measure->handle) {
        AcquireSRWLockExclusive(&measure->handle->lifeLock);
        measure->handle->alive.store(false);
        measure->handle->skin = nullptr;
        ReleaseSRWLockExclusive(&measure->handle->lifeLock);
    }
    delete measure;
    ReleaseSharedRef();
    ReleasePluginActiveMarker();
}

} // extern "C"
