#pragma once

#include <cstdint>
#include <filesystem>
#include <string>
#include <string_view>
#include <vector>

#include <windows.h>

namespace dtinst {

std::wstring Utf8ToWide(std::string_view s);
std::string WideToUtf8(std::wstring_view ws);

std::string ToLowerAscii(std::string_view s);
std::string Trim(std::string_view s);

bool ReadFileBytes(const std::filesystem::path& path, std::vector<std::uint8_t>& out, std::string& err);
bool ReadFileText(const std::filesystem::path& path, std::string& out, std::string& err);

bool AtomicWriteBytes(const std::filesystem::path& path, const void* data, std::size_t len, std::string& err);
bool AtomicWriteText(const std::filesystem::path& path, std::string_view text, std::string& err);
bool AtomicCopyFile(const std::filesystem::path& src, const std::filesystem::path& dst, std::string& err);

bool FileContainsAnyMarker(const std::filesystem::path& path, const std::vector<std::string>& markers);

bool IsProcessRunning(std::wstring_view exeName);
std::filesystem::path GetExecutablePath();
std::filesystem::path GetLocalAppDataDir();
std::filesystem::path GetRoamingAppDataDir();

std::string FormatBytes(std::uint64_t bytes);
std::string FormatUnixTime(std::int64_t unixSec);
std::string FormatBackupTimestampNow();
std::int64_t GetCurrentUnixTime();
std::int64_t GetFileMtimeUnix(const std::filesystem::path& path);

std::string ReadRegistryString(HKEY root, const wchar_t* subkey, const wchar_t* valueName, REGSAM extraFlags = 0);
bool CheckDotNet8DesktopRuntime(std::string& detectedVersion);
bool CheckWebView2Runtime(std::string& detectedVersion);

int CompareSemver(std::string_view a, std::string_view b);

bool IsSafeRelativePath(std::string_view rel, std::string& normalizedSlashPath);
bool PathStartsWithDir(const std::filesystem::path& child, const std::filesystem::path& parent);
std::string NormalizeRelKey(std::string_view rel);

bool OpenUrl(const std::string& url);
bool OpenUrlWithSteamFallback(const std::string& steamUrl, const std::string& httpsUrl);

} // namespace dtinst
