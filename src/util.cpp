#include "util.h"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <fstream>
#include <iomanip>
#include <sstream>

#include <shellapi.h>
#include <shlobj.h>
#include <tlhelp32.h>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

std::atomic<std::uint64_t> g_tmpCounter{1};

bool IsWindowsReservedDeviceName(std::string_view component) {
    // Strip trailing dots/spaces and extension before checking reserved names.
    while (!component.empty() && (component.back() == '.' || component.back() == ' ')) {
        component.remove_suffix(1);
    }
    const auto dot = component.find('.');
    if (dot != std::string_view::npos) {
        component = component.substr(0, dot);
    }
    const std::string upper = [&]() {
        std::string r;
        r.reserve(component.size());
        for (char c : component) {
            r.push_back(static_cast<char>(std::toupper(static_cast<unsigned char>(c))));
        }
        return r;
    }();
    static constexpr const char* kReserved[] = {
        "CON", "PRN", "AUX", "NUL",
        "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
        "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"
    };
    for (const char* name : kReserved) {
        if (upper == name) return true;
    }
    return false;
}

std::string FormatWin32Error(DWORD code) {
    char buf[128];
    std::snprintf(buf, sizeof(buf), "Win32 error %lu (0x%08lX)",
                  static_cast<unsigned long>(code), static_cast<unsigned long>(code));
    return buf;
}

struct Semver {
    int major = 0;
    int minor = 0;
    int patch = 0;
    std::string prerelease;
    bool valid = false;
};

Semver ParseSemver(std::string_view s) {
    Semver out;
    s = std::string_view(s);
    while (!s.empty() && (s.front() == ' ' || s.front() == '\t')) s.remove_prefix(1);
    while (!s.empty() && (s.back() == ' ' || s.back() == '\t')) s.remove_suffix(1);
    if (!s.empty() && (s.front() == 'v' || s.front() == 'V')) {
        s.remove_prefix(1);
    }
    if (s.empty() || !std::isdigit(static_cast<unsigned char>(s.front()))) {
        return out;
    }
    const auto plus = s.find('+');
    if (plus != std::string_view::npos) {
        s = s.substr(0, plus);
    }
    const auto dash = s.find('-');
    if (dash != std::string_view::npos) {
        out.prerelease = std::string(s.substr(dash + 1));
        s = s.substr(0, dash);
    }
    int parts[3] = {0, 0, 0};
    int idx = 0;
    std::size_t pos = 0;
    while (pos < s.size() && idx < 3) {
        std::size_t dot = s.find('.', pos);
        std::string_view seg = (dot == std::string_view::npos) ? s.substr(pos) : s.substr(pos, dot - pos);
        if (seg.empty()) break;
        int val = 0;
        bool anyDigit = false;
        for (char c : seg) {
            if (!std::isdigit(static_cast<unsigned char>(c))) {
                anyDigit = false;
                break;
            }
            anyDigit = true;
            val = val * 10 + (c - '0');
        }
        if (!anyDigit) return out;
        parts[idx++] = val;
        if (dot == std::string_view::npos) break;
        pos = dot + 1;
    }
    if (idx == 0) return out;
    out.major = parts[0];
    out.minor = parts[1];
    out.patch = parts[2];
    out.valid = true;
    return out;
}

} // namespace

std::wstring Utf8ToWide(std::string_view s) {
    if (s.empty()) return {};
    int needed = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
    if (needed <= 0) return {};
    std::wstring ws(static_cast<std::size_t>(needed), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), ws.data(), needed);
    return ws;
}

std::string WideToUtf8(std::wstring_view ws) {
    if (ws.empty()) return {};
    int needed = WideCharToMultiByte(CP_UTF8, 0, ws.data(), static_cast<int>(ws.size()), nullptr, 0, nullptr, nullptr);
    if (needed <= 0) return {};
    std::string s(static_cast<std::size_t>(needed), '\0');
    WideCharToMultiByte(CP_UTF8, 0, ws.data(), static_cast<int>(ws.size()), s.data(), needed, nullptr, nullptr);
    return s;
}

std::string ToLowerAscii(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    for (char c : s) {
        out.push_back(static_cast<char>(std::tolower(static_cast<unsigned char>(c))));
    }
    return out;
}

std::string Trim(std::string_view s) {
    std::size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
        ++start;
    }
    std::size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
        --end;
    }
    return std::string(s.substr(start, end - start));
}

bool ReadFileBytes(const fs::path& path, std::vector<std::uint8_t>& out, std::string& err) {
    out.clear();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        err = "Cannot open file for reading: " + WideToUtf8(path.wstring()) + " (" + FormatWin32Error(GetLastError()) + ")";
        return false;
    }
    LARGE_INTEGER li{};
    if (!GetFileSizeEx(h, &li) || li.QuadPart < 0) {
        DWORD ec = GetLastError();
        CloseHandle(h);
        err = "Cannot get file size: " + WideToUtf8(path.wstring()) + " (" + FormatWin32Error(ec) + ")";
        return false;
    }
    const std::uint64_t total = static_cast<std::uint64_t>(li.QuadPart);
    if (total > (512ULL * 1024ULL * 1024ULL)) {
        CloseHandle(h);
        err = "File exceeds 512 MiB safety limit: " + WideToUtf8(path.wstring());
        return false;
    }
    out.resize(static_cast<std::size_t>(total));
    std::size_t offset = 0;
    while (offset < out.size()) {
        DWORD toRead = static_cast<DWORD>(std::min<std::size_t>(out.size() - offset, 4 * 1024 * 1024));
        DWORD got = 0;
        if (!ReadFile(h, out.data() + offset, toRead, &got, nullptr)) {
            DWORD ec = GetLastError();
            CloseHandle(h);
            out.clear();
            err = "Read error on file: " + WideToUtf8(path.wstring()) + " (" + FormatWin32Error(ec) + ")";
            return false;
        }
        if (got == 0) break;
        offset += got;
    }
    CloseHandle(h);
    out.resize(offset);
    return true;
}

bool ReadFileText(const fs::path& path, std::string& out, std::string& err) {
    std::vector<std::uint8_t> bytes;
    if (!ReadFileBytes(path, bytes, err)) return false;
    out.assign(reinterpret_cast<const char*>(bytes.data()), bytes.size());
    return true;
}

bool AtomicWriteBytes(const fs::path& path, const void* data, std::size_t len, std::string& err) {
    std::error_code ec;
    if (path.has_parent_path()) {
        fs::create_directories(path.parent_path(), ec);
        if (ec) {
            err = "Cannot create parent directory for " + WideToUtf8(path.wstring()) + ": " + ec.message();
            return false;
        }
    }

    const std::uint64_t seq = g_tmpCounter.fetch_add(1, std::memory_order_relaxed);
    std::wstring tmpName = path.wstring() + L".dtinst.tmp." +
                           std::to_wstring(GetCurrentProcessId()) + L"." + std::to_wstring(seq);
    fs::path tmpPath(tmpName);

    HANDLE h = CreateFileW(tmpPath.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        err = "Cannot create temp file: " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(GetLastError()) + ")";
        return false;
    }

    const auto* ptr = static_cast<const std::uint8_t*>(data);
    std::size_t written = 0;
    while (written < len) {
        DWORD chunk = static_cast<DWORD>(std::min<std::size_t>(len - written, 4 * 1024 * 1024));
        DWORD got = 0;
        if (!WriteFile(h, ptr + written, chunk, &got, nullptr) || got != chunk) {
            DWORD winErr = GetLastError();
            CloseHandle(h);
            DeleteFileW(tmpPath.c_str());
            err = "Write failed for " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(winErr) + ")";
            return false;
        }
        written += got;
    }

    if (!FlushFileBuffers(h)) {
        DWORD winErr = GetLastError();
        CloseHandle(h);
        DeleteFileW(tmpPath.c_str());
        err = "Flush failed for " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(winErr) + ")";
        return false;
    }
    CloseHandle(h);

    if (!MoveFileExW(tmpPath.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        DWORD winErr = GetLastError();
        DeleteFileW(tmpPath.c_str());
        err = "Atomic move failed to " + WideToUtf8(path.wstring()) + " (" + FormatWin32Error(winErr) + ")";
        return false;
    }
    return true;
}

bool AtomicWriteText(const fs::path& path, std::string_view text, std::string& err) {
    return AtomicWriteBytes(path, text.data(), text.size(), err);
}

bool AtomicCopyFile(const fs::path& src, const fs::path& dst, std::string& err) {
    std::error_code ec;
    if (dst.has_parent_path()) {
        fs::create_directories(dst.parent_path(), ec);
        if (ec) {
            err = "Cannot create directory for " + WideToUtf8(dst.wstring()) + ": " + ec.message();
            return false;
        }
    }

    HANDLE hSrc = CreateFileW(src.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (hSrc == INVALID_HANDLE_VALUE) {
        err = "Cannot open source file: " + WideToUtf8(src.wstring()) + " (" + FormatWin32Error(GetLastError()) + ")";
        return false;
    }

    const std::uint64_t seq = g_tmpCounter.fetch_add(1, std::memory_order_relaxed);
    std::wstring tmpName = dst.wstring() + L".dtinst.tmp." +
                           std::to_wstring(GetCurrentProcessId()) + L"." + std::to_wstring(seq);
    fs::path tmpPath(tmpName);

    HANDLE hDst = CreateFileW(tmpPath.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
    if (hDst == INVALID_HANDLE_VALUE) {
        DWORD winErr = GetLastError();
        CloseHandle(hSrc);
        err = "Cannot create temp destination file: " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(winErr) + ")";
        return false;
    }

    std::vector<std::uint8_t> buf(256 * 1024);
    for (;;) {
        DWORD got = 0;
        if (!ReadFile(hSrc, buf.data(), static_cast<DWORD>(buf.size()), &got, nullptr)) {
            DWORD winErr = GetLastError();
            CloseHandle(hSrc);
            CloseHandle(hDst);
            DeleteFileW(tmpPath.c_str());
            err = "Read error while copying " + WideToUtf8(src.wstring()) + " (" + FormatWin32Error(winErr) + ")";
            return false;
        }
        if (got == 0) break;
        DWORD put = 0;
        if (!WriteFile(hDst, buf.data(), got, &put, nullptr) || put != got) {
            DWORD winErr = GetLastError();
            CloseHandle(hSrc);
            CloseHandle(hDst);
            DeleteFileW(tmpPath.c_str());
            err = "Write error while copying to " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(winErr) + ")";
            return false;
        }
    }

    CloseHandle(hSrc);
    if (!FlushFileBuffers(hDst)) {
        DWORD winErr = GetLastError();
        CloseHandle(hDst);
        DeleteFileW(tmpPath.c_str());
        err = "Flush error on " + WideToUtf8(tmpPath.wstring()) + " (" + FormatWin32Error(winErr) + ")";
        return false;
    }
    CloseHandle(hDst);

    if (!MoveFileExW(tmpPath.c_str(), dst.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        DWORD winErr = GetLastError();
        DeleteFileW(tmpPath.c_str());
        err = "Atomic replace failed for " + WideToUtf8(dst.wstring()) + " (" + FormatWin32Error(winErr) + ")";
        return false;
    }
    return true;
}

bool FileContainsAnyMarker(const fs::path& path, const std::vector<std::string>& markers) {
    if (markers.empty()) return false;
    std::error_code ec;
    auto sz = fs::file_size(path, ec);
    if (ec || sz == 0 || sz > (64ULL * 1024ULL * 1024ULL)) {
        return false;
    }
    std::vector<std::uint8_t> data;
    std::string err;
    if (!ReadFileBytes(path, data, err)) return false;

    for (const auto& m : markers) {
        if (m.empty()) continue;
        // ASCII search
        auto it = std::search(data.begin(), data.end(), m.begin(), m.end());
        if (it != data.end()) return true;

        // UTF-16LE search
        std::wstring wm = Utf8ToWide(m);
        if (!wm.empty()) {
            const auto* wb = reinterpret_cast<const std::uint8_t*>(wm.data());
            const std::size_t wlen = wm.size() * sizeof(wchar_t);
            auto itw = std::search(data.begin(), data.end(), wb, wb + wlen);
            if (itw != data.end()) return true;
        }
    }
    return false;
}

bool IsProcessRunning(std::wstring_view exeName) {
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return false;

    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    bool found = false;
    if (Process32FirstW(snap, &pe)) {
        do {
            if (_wcsicmp(pe.szExeFile, std::wstring(exeName).c_str()) == 0) {
                found = true;
                break;
            }
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return found;
}

fs::path GetExecutablePath() {
    std::wstring buf(32768, L'\0');
    DWORD len = GetModuleFileNameW(nullptr, buf.data(), static_cast<DWORD>(buf.size()));
    if (len == 0 || len >= buf.size()) return {};
    buf.resize(len);
    return fs::path(buf);
}

fs::path GetLocalAppDataDir() {
    PWSTR p = nullptr;
    if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &p)) && p) {
        fs::path res(p);
        CoTaskMemFree(p);
        return res;
    }
    wchar_t envBuf[4096]{};
    DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", envBuf, static_cast<DWORD>(std::size(envBuf)));
    if (n > 0 && n < std::size(envBuf)) return fs::path(envBuf);
    return fs::temp_directory_path();
}

fs::path GetRoamingAppDataDir() {
    PWSTR p = nullptr;
    if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &p)) && p) {
        fs::path res(p);
        CoTaskMemFree(p);
        return res;
    }
    wchar_t envBuf[4096]{};
    DWORD n = GetEnvironmentVariableW(L"APPDATA", envBuf, static_cast<DWORD>(std::size(envBuf)));
    if (n > 0 && n < std::size(envBuf)) return fs::path(envBuf);
    return {};
}

std::string FormatBytes(std::uint64_t bytes) {
    char buf[64];
    if (bytes < 1024ULL) {
        std::snprintf(buf, sizeof(buf), "%llu B", static_cast<unsigned long long>(bytes));
    } else if (bytes < 1024ULL * 1024ULL) {
        std::snprintf(buf, sizeof(buf), "%.1f KB", static_cast<double>(bytes) / 1024.0);
    } else if (bytes < 1024ULL * 1024ULL * 1024ULL) {
        std::snprintf(buf, sizeof(buf), "%.2f MB", static_cast<double>(bytes) / (1024.0 * 1024.0));
    } else {
        std::snprintf(buf, sizeof(buf), "%.2f GB", static_cast<double>(bytes) / (1024.0 * 1024.0 * 1024.0));
    }
    return buf;
}

std::string FormatUnixTime(std::int64_t unixSec) {
    if (unixSec <= 0) return "-";
    std::time_t tt = static_cast<std::time_t>(unixSec);
    std::tm localTm{};
    if (localtime_s(&localTm, &tt) != 0) return "-";
    char buf[32];
    std::strftime(buf, sizeof(buf), "%Y-%m-%d %H:%M", &localTm);
    return buf;
}

std::string FormatBackupTimestampNow() {
    auto now = std::chrono::system_clock::now();
    std::time_t tt = std::chrono::system_clock::to_time_t(now);
    std::tm localTm{};
    localtime_s(&localTm, &tt);
    char buf[32];
    std::strftime(buf, sizeof(buf), "%Y%m%d-%H%M%S", &localTm);
    return buf;
}

std::int64_t GetCurrentUnixTime() {
    auto now = std::chrono::system_clock::now();
    return std::chrono::duration_cast<std::chrono::seconds>(now.time_since_epoch()).count();
}

std::int64_t GetFileMtimeUnix(const fs::path& path) {
    WIN32_FILE_ATTRIBUTE_DATA fad{};
    if (!GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &fad)) {
        return 0;
    }
    ULARGE_INTEGER uli{};
    uli.LowPart = fad.ftLastWriteTime.dwLowDateTime;
    uli.HighPart = fad.ftLastWriteTime.dwHighDateTime;
    constexpr std::uint64_t kEpochDiff100Ns = 116444736000000000ULL;
    if (uli.QuadPart < kEpochDiff100Ns) return 0;
    return static_cast<std::int64_t>((uli.QuadPart - kEpochDiff100Ns) / 10000000ULL);
}

std::string ReadRegistryString(HKEY root, const wchar_t* subkey, const wchar_t* valueName, REGSAM extraFlags) {
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(root, subkey, 0, KEY_READ | extraFlags, &hKey) != ERROR_SUCCESS) {
        return {};
    }
    DWORD type = 0;
    DWORD bytes = 0;
    LSTATUS st = RegQueryValueExW(hKey, valueName, nullptr, &type, nullptr, &bytes);
    if (st != ERROR_SUCCESS || (type != REG_SZ && type != REG_EXPAND_SZ) || bytes == 0) {
        RegCloseKey(hKey);
        return {};
    }
    std::wstring val(bytes / sizeof(wchar_t) + 1, L'\0');
    st = RegQueryValueExW(hKey, valueName, nullptr, &type, reinterpret_cast<LPBYTE>(val.data()), &bytes);
    RegCloseKey(hKey);
    if (st != ERROR_SUCCESS) return {};
    while (!val.empty() && val.back() == L'\0') val.pop_back();
    return WideToUtf8(val);
}

bool CheckDotNet8DesktopRuntime(std::string& detectedVersion) {
    detectedVersion.clear();
    const wchar_t* subkeys[] = {
        L"SOFTWARE\\dotnet\\Setup\\InstalledVersions\\x64\\sharedfx\\Microsoft.WindowsDesktop.App",
        L"SOFTWARE\\WOW6432Node\\dotnet\\Setup\\InstalledVersions\\x64\\sharedfx\\Microsoft.WindowsDesktop.App"
    };
    const REGSAM flags[] = { KEY_WOW64_64KEY, KEY_WOW64_32KEY };

    std::string best;
    for (const wchar_t* sk : subkeys) {
        for (REGSAM fl : flags) {
            HKEY hKey = nullptr;
            if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, sk, 0, KEY_READ | fl, &hKey) != ERROR_SUCCESS) {
                continue;
            }
            DWORD idx = 0;
            wchar_t nameBuf[256];
            for (;;) {
                DWORD nameLen = static_cast<DWORD>(std::size(nameBuf));
                LSTATUS st = RegEnumValueW(hKey, idx++, nameBuf, &nameLen, nullptr, nullptr, nullptr, nullptr);
                if (st != ERROR_SUCCESS) break;
                std::string ver = WideToUtf8(std::wstring_view(nameBuf, nameLen));
                if (ver.rfind("8.", 0) == 0) {
                    if (best.empty() || CompareSemver(ver, best) > 0) {
                        best = ver;
                    }
                }
            }
            RegCloseKey(hKey);
        }
    }

    if (best.empty()) {
        // Fallback: check filesystem under %ProgramFiles%\dotnet\shared\Microsoft.WindowsDesktop.App
        wchar_t pf[4096]{};
        DWORD n = GetEnvironmentVariableW(L"ProgramFiles", pf, static_cast<DWORD>(std::size(pf)));
        if (n > 0 && n < std::size(pf)) {
            fs::path dir = fs::path(pf) / L"dotnet" / L"shared" / L"Microsoft.WindowsDesktop.App";
            std::error_code ec;
            if (fs::is_directory(dir, ec)) {
                for (const auto& entry : fs::directory_iterator(dir, ec)) {
                    if (!entry.is_directory(ec)) continue;
                    std::string ver = WideToUtf8(entry.path().filename().wstring());
                    if (ver.rfind("8.", 0) == 0) {
                        if (best.empty() || CompareSemver(ver, best) > 0) {
                            best = ver;
                        }
                    }
                }
            }
        }
    }

    if (!best.empty()) {
        detectedVersion = best;
        return true;
    }
    return false;
}

bool CheckWebView2Runtime(std::string& detectedVersion) {
    detectedVersion.clear();
    struct Probe {
        HKEY root;
        const wchar_t* subkey;
        REGSAM flags;
    };
    const Probe probes[] = {
        { HKEY_LOCAL_MACHINE, L"SOFTWARE\\WOW6432Node\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}", KEY_WOW64_64KEY },
        { HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}", KEY_WOW64_32KEY },
        { HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}", KEY_WOW64_64KEY },
        { HKEY_CURRENT_USER,  L"Software\\Microsoft\\EdgeUpdate\\Clients\\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}", 0 }
    };
    for (const auto& p : probes) {
        std::string pv = ReadRegistryString(p.root, p.subkey, L"pv", p.flags);
        if (!pv.empty() && pv != "0.0.0.0") {
            detectedVersion = pv;
            return true;
        }
    }
    return false;
}

int CompareSemver(std::string_view a, std::string_view b) {
    Semver sa = ParseSemver(a);
    Semver sb = ParseSemver(b);
    if (!sa.valid && !sb.valid) {
        if (a < b) return -1;
        if (a > b) return 1;
        return 0;
    }
    if (sa.valid != sb.valid) return sa.valid ? 1 : -1;
    if (sa.major != sb.major) return (sa.major < sb.major) ? -1 : 1;
    if (sa.minor != sb.minor) return (sa.minor < sb.minor) ? -1 : 1;
    if (sa.patch != sb.patch) return (sa.patch < sb.patch) ? -1 : 1;
    if (sa.prerelease.empty() && sb.prerelease.empty()) return 0;
    if (sa.prerelease.empty()) return 1;  // release > prerelease
    if (sb.prerelease.empty()) return -1;
    if (sa.prerelease < sb.prerelease) return -1;
    if (sa.prerelease > sb.prerelease) return 1;
    return 0;
}

bool IsSafeRelativePath(std::string_view rel, std::string& normalizedSlashPath) {
    normalizedSlashPath.clear();
    if (rel.empty()) return false;
    // Reject NUL or control characters, colon (drive letters / ADS), leading slash/backslash.
    for (unsigned char c : rel) {
        if (c < 0x20 || c == ':' || c == '*' || c == '?' || c == '"' || c == '<' || c == '>' || c == '|') {
            return false;
        }
    }
    if (rel.front() == '/' || rel.front() == '\\') return false;

    std::vector<std::string> parts;
    std::size_t pos = 0;
    while (pos <= rel.size()) {
        std::size_t sep = rel.find_first_of("/\\", pos);
        std::string_view seg = (sep == std::string_view::npos) ? rel.substr(pos) : rel.substr(pos, sep - pos);
        if (!seg.empty()) {
            if (seg == "." || seg == "..") return false;
            if (seg.back() == ' ' || seg.back() == '.') return false;
            if (IsWindowsReservedDeviceName(seg)) return false;
            parts.emplace_back(seg);
        }
        if (sep == std::string_view::npos) break;
        pos = sep + 1;
    }
    if (parts.empty()) return false;

    for (std::size_t i = 0; i < parts.size(); ++i) {
        if (i > 0) normalizedSlashPath.push_back('/');
        normalizedSlashPath += parts[i];
    }
    return true;
}

bool PathStartsWithDir(const fs::path& child, const fs::path& parent) {
    std::error_code ec1, ec2;
    fs::path absChild = fs::weakly_canonical(child, ec1);
    fs::path absParent = fs::weakly_canonical(parent, ec2);
    if (ec1 || ec2) {
        absChild = child.lexically_normal();
        absParent = parent.lexically_normal();
    }
    std::wstring c = absChild.wstring();
    std::wstring p = absParent.wstring();
    auto lowerW = [](std::wstring& s) {
        for (wchar_t& ch : s) {
            if (ch == L'/') ch = L'\\';
            else ch = static_cast<wchar_t>(towlower(ch));
        }
        while (s.size() > 3 && s.back() == L'\\') s.pop_back();
    };
    lowerW(c);
    lowerW(p);
    if (c.size() < p.size()) return false;
    if (c.compare(0, p.size(), p) != 0) return false;
    return (c.size() == p.size()) || (c[p.size()] == L'\\');
}

std::string NormalizeRelKey(std::string_view rel) {
    std::string s = Trim(rel);
    while (s.rfind("./", 0) == 0 || s.rfind(".\\", 0) == 0) {
        s.erase(0, 2);
    }
    for (char& c : s) {
        if (c == '\\') c = '/';
    }
    return s;
}

bool OpenUrl(const std::string& url) {
    if (url.empty()) return false;
    std::wstring wurl = Utf8ToWide(url);
    HINSTANCE res = ShellExecuteW(nullptr, L"open", wurl.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    return reinterpret_cast<std::intptr_t>(res) > 32;
}

bool OpenUrlWithSteamFallback(const std::string& steamUrl, const std::string& httpsUrl) {
    if (!steamUrl.empty() && OpenUrl(steamUrl)) {
        return true;
    }
    return OpenUrl(httpsUrl);
}

} // namespace dtinst
