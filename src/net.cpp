#include "net.h"
#include "json.h"
#include "sha256.h"
#include "util.h"
#include "version.h"

#include <algorithm>
#include <cctype>
#include <set>

#include <windows.h>
#include <winhttp.h>

namespace dtinst {

namespace {

struct ParsedUrl {
    bool valid = false;
    bool isHttps = true;
    std::wstring host;
    INTERNET_PORT port = INTERNET_DEFAULT_HTTPS_PORT;
    std::wstring pathAndQuery;
};

ParsedUrl CrackUrl(const std::string& url) {
    ParsedUrl res;
    std::wstring wurl = Utf8ToWide(url);
    URL_COMPONENTS uc{};
    uc.dwStructSize = sizeof(uc);
    uc.dwHostNameLength = static_cast<DWORD>(-1);
    uc.dwUrlPathLength = static_cast<DWORD>(-1);
    uc.dwExtraInfoLength = static_cast<DWORD>(-1);

    if (!WinHttpCrackUrl(wurl.c_str(), static_cast<DWORD>(wurl.size()), 0, &uc)) {
        return res;
    }
    if (uc.nScheme != INTERNET_SCHEME_HTTPS && uc.nScheme != INTERNET_SCHEME_HTTP) {
        return res;
    }
    res.isHttps = (uc.nScheme == INTERNET_SCHEME_HTTPS);
    res.port = uc.nPort;
    if (uc.lpszHostName && uc.dwHostNameLength > 0) {
        res.host.assign(uc.lpszHostName, uc.dwHostNameLength);
    }
    if (uc.lpszUrlPath && uc.dwUrlPathLength > 0) {
        res.pathAndQuery.assign(uc.lpszUrlPath, uc.dwUrlPathLength);
    } else {
        res.pathAndQuery = L"/";
    }
    if (uc.lpszExtraInfo && uc.dwExtraInfoLength > 0) {
        res.pathAndQuery.append(uc.lpszExtraInfo, uc.dwExtraInfoLength);
    }
    res.valid = !res.host.empty();
    return res;
}

class WinHttpHandle {
public:
    WinHttpHandle() = default;
    explicit WinHttpHandle(HINTERNET h) : h_(h) {}
    ~WinHttpHandle() {
        if (h_) WinHttpCloseHandle(h_);
    }
    WinHttpHandle(const WinHttpHandle&) = delete;
    WinHttpHandle& operator=(const WinHttpHandle&) = delete;

    HINTERNET Get() const { return h_; }
    explicit operator bool() const { return h_ != nullptr; }

private:
    HINTERNET h_ = nullptr;
};

HttpResponse PerformRequest(const std::wstring& method,
                            const std::string& url,
                            const std::wstring& extraHeaders,
                            const std::string& body,
                            int timeoutMs) {
    HttpResponse resp;
    ParsedUrl pu = CrackUrl(url);
    if (!pu.valid) {
        resp.error = "Invalid URL: " + url;
        return resp;
    }

    std::wstring ua = Utf8ToWide(std::string("DirtTownModInstaller/") + kAppVersion + " (druidqwerty)");
    WinHttpHandle session(WinHttpOpen(ua.c_str(), WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                      WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0));
    if (!session) {
        resp.error = "WinHttpOpen failed";
        return resp;
    }

    int resolveMs = std::min(timeoutMs, 5000);
    int connectMs = std::min(timeoutMs, 6000);
    WinHttpSetTimeouts(session.Get(), resolveMs, connectMs, timeoutMs, timeoutMs);

    DWORD redirectPolicy = WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
    WinHttpSetOption(session.Get(), WINHTTP_OPTION_REDIRECT_POLICY, &redirectPolicy, sizeof(redirectPolicy));

    WinHttpHandle conn(WinHttpConnect(session.Get(), pu.host.c_str(), pu.port, 0));
    if (!conn) {
        resp.error = "WinHttpConnect failed";
        return resp;
    }

    DWORD flags = pu.isHttps ? WINHTTP_FLAG_SECURE : 0;
    WinHttpHandle req(WinHttpOpenRequest(conn.Get(), method.c_str(), pu.pathAndQuery.c_str(),
                                         nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, flags));
    if (!req) {
        resp.error = "WinHttpOpenRequest failed";
        return resp;
    }

    if (!extraHeaders.empty()) {
        WinHttpAddRequestHeaders(req.Get(), extraHeaders.c_str(), static_cast<DWORD>(extraHeaders.size()),
                                 WINHTTP_ADDREQ_FLAG_ADD | WINHTTP_ADDREQ_FLAG_REPLACE);
    }

    LPVOID sendBuf = body.empty() ? WINHTTP_NO_REQUEST_DATA : const_cast<char*>(body.data());
    DWORD sendLen = static_cast<DWORD>(body.size());
    if (!WinHttpSendRequest(req.Get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0, sendBuf, sendLen, sendLen, 0)) {
        resp.error = "WinHttpSendRequest failed (offline or timeout)";
        return resp;
    }

    if (!WinHttpReceiveResponse(req.Get(), nullptr)) {
        resp.error = "WinHttpReceiveResponse failed (offline or timeout)";
        return resp;
    }

    DWORD statusCode = 0;
    DWORD statusSize = sizeof(statusCode);
    if (WinHttpQueryHeaders(req.Get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                            WINHTTP_HEADER_NAME_BY_INDEX, &statusCode, &statusSize, WINHTTP_NO_HEADER_INDEX)) {
        resp.statusCode = static_cast<int>(statusCode);
    }

    constexpr std::size_t kMaxBodyBytes = 16 * 1024 * 1024;
    for (;;) {
        DWORD avail = 0;
        if (!WinHttpQueryDataAvailable(req.Get(), &avail)) {
            resp.error = "WinHttpQueryDataAvailable failed";
            return resp;
        }
        if (avail == 0) break;
        if (resp.body.size() + avail > kMaxBodyBytes) {
            resp.error = "HTTP response exceeded 16 MiB limit";
            return resp;
        }
        std::size_t oldSz = resp.body.size();
        resp.body.resize(oldSz + avail);
        DWORD got = 0;
        if (!WinHttpReadData(req.Get(), resp.body.data() + oldSz, avail, &got)) {
            resp.error = "WinHttpReadData failed";
            return resp;
        }
        resp.body.resize(oldSz + got);
    }

    return resp;
}

} // namespace

HttpResponse HttpGet(const std::string& url, int timeoutMs) {
    return PerformRequest(L"GET", url, L"Accept: application/json, text/plain, text/html, */*\r\n", "", timeoutMs);
}

HttpResponse HttpPostForm(const std::string& url, const std::string& formBody, int timeoutMs) {
    return PerformRequest(L"POST", url,
                          L"Content-Type: application/x-www-form-urlencoded\r\nAccept: application/json\r\n",
                          formBody, timeoutMs);
}

bool HttpDownloadToFile(const std::string& url,
                        const std::filesystem::path& destPath,
                        int timeoutMs,
                        const ProgressCallback& onProgress,
                        std::string& err) {
    ParsedUrl pu = CrackUrl(url);
    if (!pu.valid) {
        err = "Invalid download URL: " + url;
        return false;
    }

    std::wstring ua = Utf8ToWide(std::string("DirtTownModInstaller/") + kAppVersion + " (druidqwerty)");
    WinHttpHandle session(WinHttpOpen(ua.c_str(), WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                      WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0));
    if (!session) {
        err = "WinHttpOpen failed";
        return false;
    }

    WinHttpSetTimeouts(session.Get(), 5000, 6000, timeoutMs, std::max(timeoutMs, 30000));
    DWORD redirectPolicy = WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
    WinHttpSetOption(session.Get(), WINHTTP_OPTION_REDIRECT_POLICY, &redirectPolicy, sizeof(redirectPolicy));

    WinHttpHandle conn(WinHttpConnect(session.Get(), pu.host.c_str(), pu.port, 0));
    if (!conn) {
        err = "WinHttpConnect failed for download";
        return false;
    }

    DWORD flags = pu.isHttps ? WINHTTP_FLAG_SECURE : 0;
    WinHttpHandle req(WinHttpOpenRequest(conn.Get(), L"GET", pu.pathAndQuery.c_str(),
                                         nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, flags));
    if (!req) {
        err = "WinHttpOpenRequest failed for download";
        return false;
    }

    if (!WinHttpSendRequest(req.Get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0,
                            WINHTTP_NO_REQUEST_DATA, 0, 0, 0) ||
        !WinHttpReceiveResponse(req.Get(), nullptr)) {
        err = "Network error while downloading " + url;
        return false;
    }

    DWORD statusCode = 0;
    DWORD statusSize = sizeof(statusCode);
    WinHttpQueryHeaders(req.Get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                        WINHTTP_HEADER_NAME_BY_INDEX, &statusCode, &statusSize, WINHTTP_NO_HEADER_INDEX);
    if (statusCode < 200 || statusCode >= 300) {
        err = "HTTP " + std::to_string(statusCode) + " while downloading " + url;
        return false;
    }

    std::uint64_t totalLen = 0;
    wchar_t lenBuf[64]{};
    DWORD lenBufBytes = sizeof(lenBuf);
    if (WinHttpQueryHeaders(req.Get(), WINHTTP_QUERY_CONTENT_LENGTH, WINHTTP_HEADER_NAME_BY_INDEX,
                            lenBuf, &lenBufBytes, WINHTTP_NO_HEADER_INDEX)) {
        totalLen = _wcstoui64(lenBuf, nullptr, 10);
    }

    std::error_code ec;
    if (destPath.has_parent_path()) {
        std::filesystem::create_directories(destPath.parent_path(), ec);
    }
    std::filesystem::path tmpPath(destPath.wstring() + L".dtinst.dl.tmp");
    HANDLE hFile = CreateFileW(tmpPath.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                               FILE_ATTRIBUTE_NORMAL, nullptr);
    if (hFile == INVALID_HANDLE_VALUE) {
        err = "Cannot create temporary download file";
        return false;
    }

    constexpr std::uint64_t kMaxDownloadBytes = 512ULL * 1024ULL * 1024ULL;
    std::vector<std::uint8_t> buf(64 * 1024);
    std::uint64_t downloaded = 0;

    for (;;) {
        DWORD avail = 0;
        if (!WinHttpQueryDataAvailable(req.Get(), &avail)) {
            CloseHandle(hFile);
            DeleteFileW(tmpPath.c_str());
            err = "Connection interrupted during download";
            return false;
        }
        if (avail == 0) break;

        DWORD toRead = static_cast<DWORD>(std::min<std::size_t>(avail, buf.size()));
        DWORD got = 0;
        if (!WinHttpReadData(req.Get(), buf.data(), toRead, &got)) {
            CloseHandle(hFile);
            DeleteFileW(tmpPath.c_str());
            err = "Read error during download";
            return false;
        }
        if (got == 0) break;
        if (downloaded + got > kMaxDownloadBytes) {
            CloseHandle(hFile);
            DeleteFileW(tmpPath.c_str());
            err = "Download exceeds 512 MiB safety limit";
            return false;
        }
        DWORD put = 0;
        if (!WriteFile(hFile, buf.data(), got, &put, nullptr) || put != got) {
            CloseHandle(hFile);
            DeleteFileW(tmpPath.c_str());
            err = "Disk write error during download";
            return false;
        }
        downloaded += got;
        if (onProgress) onProgress(downloaded, totalLen);
    }

    FlushFileBuffers(hFile);
    CloseHandle(hFile);

    if (!MoveFileExW(tmpPath.c_str(), destPath.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        DeleteFileW(tmpPath.c_str());
        err = "Cannot finalize downloaded file";
        return false;
    }
    return true;
}

std::vector<std::string> ExtractWorkshopIdsFromHtml(std::string_view html) {
    std::vector<std::string> out;
    std::set<std::string> seen;

    const std::string_view needle = "data-publishedfileid=\"";
    std::size_t pos = 0;
    while ((pos = html.find(needle, pos)) != std::string_view::npos) {
        pos += needle.size();
        std::size_t end = pos;
        while (end < html.size() && std::isdigit(static_cast<unsigned char>(html[end]))) {
            ++end;
        }
        if (end > pos && end < html.size() && html[end] == '"') {
            std::string id(html.substr(pos, end - pos));
            if (seen.insert(id).second) {
                out.push_back(std::move(id));
            }
        }
        pos = end;
    }
    return out;
}

std::vector<SteamPublishedFile> ParseAndFilterSteamDetailsJson(
    std::string_view jsonText,
    std::string_view requiredCreatorSteamId64,
    std::uint32_t requiredAppId,
    std::string& err) {
    std::vector<SteamPublishedFile> result;
    JsonValue root;
    if (!ParseJson(jsonText, root, err)) return result;

    const JsonValue* resp = root.Find("response");
    if (!resp || !resp->IsObject()) {
        err = "Missing 'response' object in Steam API payload";
        return result;
    }
    const JsonValue* details = resp->Find("publishedfiledetails");
    if (!details || !details->IsArray()) {
        err = "Missing 'publishedfiledetails' array in Steam API payload";
        return result;
    }

    for (const auto& item : details->AsArray()) {
        if (!item.IsObject()) continue;
        if (item.GetInt("result", 0) != 1) continue;

        std::string creator = item.GetString("creator");
        std::int64_t appId = item.GetInt("consumer_app_id", 0);
        // Handle stringified consumer_app_id just in case
        if (appId == 0) {
            std::string appStr = item.GetString("consumer_app_id");
            if (!appStr.empty()) appId = std::strtoll(appStr.c_str(), nullptr, 10);
        }

        // STRICT AUTHOR & APP FILTER: never accept foreign mods or other games!
        if (creator != requiredCreatorSteamId64) continue;
        if (static_cast<std::uint32_t>(appId) != requiredAppId) continue;

        SteamPublishedFile pf;
        pf.publishedFileId = item.GetString("publishedfileid");
        pf.creator = std::move(creator);
        pf.consumerAppId = static_cast<std::uint32_t>(appId);
        pf.title = item.GetString("title");
        pf.timeUpdated = item.GetInt("time_updated", 0);
        if (const auto* fsz = item.Find("file_size")) {
            if (fsz->IsNumber()) {
                pf.fileSize = static_cast<std::uint64_t>(std::max<std::int64_t>(0, fsz->AsInt(0)));
            } else if (fsz->IsString() && !fsz->AsString().empty()) {
                pf.fileSize = std::strtoull(fsz->AsString().c_str(), nullptr, 10);
            }
        }
        if (!pf.publishedFileId.empty()) {
            result.push_back(std::move(pf));
        }
    }
    return result;
}

bool ParseGitHubReleasesJson(std::string_view jsonText,
                             bool allowPrerelease,
                             GitHubReleaseInfo& out,
                             std::string& err) {
    out = GitHubReleaseInfo{};
    JsonValue root;
    if (!ParseJson(jsonText, root, err)) return false;

    const auto inspectRelease = [&](const JsonValue& rel) -> bool {
        if (!rel.IsObject()) return false;
        if (rel.GetBool("draft", false)) return false;
        bool isPre = rel.GetBool("prerelease", false);
        if (isPre && !allowPrerelease) return false;

        out.found = true;
        out.prerelease = isPre;
        out.tagName = rel.GetString("tag_name");
        out.htmlUrl = rel.GetString("html_url");

        if (const auto* assets = rel.Find("assets"); assets && assets->IsArray()) {
            bool exactSha256SumsFound = false;
            for (const auto& a : assets->AsArray()) {
                if (!a.IsObject()) continue;
                std::string name = a.GetString("name");
                std::string dl = a.GetString("browser_download_url");
                std::string lname = ToLowerAscii(name);
                if (lname == "sha256sums.txt") {
                    out.sha256SumsUrl = dl;
                    exactSha256SumsFound = true;
                } else if (lname.find("sha256") != std::string::npos) {
                    if (!exactSha256SumsFound && out.sha256SumsUrl.empty()) {
                        out.sha256SumsUrl = dl;
                    }
                } else if (lname.size() >= 4 && lname.compare(lname.size() - 4, 4, ".zip") == 0) {
                    if (out.zipDownloadUrl.empty()) {
                        out.zipAssetName = name;
                        out.zipDownloadUrl = dl;
                    }
                }
            }
        }
        return true;
    };

    if (root.IsArray()) {
        for (const auto& rel : root.AsArray()) {
            if (inspectRelease(rel)) return true;
        }
        return true;
    }
    if (root.IsObject()) {
        inspectRelease(root);
        return true;
    }
    err = "Unexpected GitHub releases JSON format";
    return false;
}

bool FetchAuthorWorkshopIds(const std::string& authorSteamId64,
                            std::uint32_t appId,
                            std::vector<std::string>& outIds,
                            std::string& err) {
    outIds.clear();
    std::string url = "https://steamcommunity.com/profiles/" + authorSteamId64 +
                      "/myworkshopfiles/?appid=" + std::to_string(appId) + "&p=1&numperpage=30";
    HttpResponse resp = HttpGet(url, 7000);
    if (!resp.error.empty()) {
        err = resp.error;
        return false;
    }
    if (resp.statusCode != 200) {
        err = "Steam Workshop profile page returned HTTP " + std::to_string(resp.statusCode);
        return false;
    }
    outIds = ExtractWorkshopIdsFromHtml(resp.body);
    return true;
}

bool FetchVerifiedSteamDetails(const std::vector<std::string>& workshopIds,
                               const std::string& requiredCreatorSteamId64,
                               std::uint32_t requiredAppId,
                               std::map<std::string, SteamPublishedFile>& outById,
                               std::string& err) {
    outById.clear();
    std::vector<std::string> cleanIds;
    std::set<std::string> seen;
    for (const auto& id : workshopIds) {
        std::string t = Trim(id);
        if (t.empty() || t == "0") continue;
        bool allDigits = std::all_of(t.begin(), t.end(), [](unsigned char c) { return std::isdigit(c) != 0; });
        if (!allDigits) continue;
        if (seen.insert(t).second) cleanIds.push_back(t);
    }
    if (cleanIds.empty()) return true;

    std::string form = "itemcount=" + std::to_string(cleanIds.size());
    for (std::size_t i = 0; i < cleanIds.size(); ++i) {
        form += "&publishedfileids[" + std::to_string(i) + "]=" + cleanIds[i];
    }

    HttpResponse resp = HttpPostForm(
        "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/",
        form, 7000);
    if (!resp.error.empty()) {
        err = resp.error;
        return false;
    }
    if (resp.statusCode != 200) {
        err = "Steam API returned HTTP " + std::to_string(resp.statusCode);
        return false;
    }

    auto filtered = ParseAndFilterSteamDetailsJson(resp.body, requiredCreatorSteamId64, requiredAppId, err);
    if (!err.empty()) return false;
    for (auto& pf : filtered) {
        outById[pf.publishedFileId] = std::move(pf);
    }
    return true;
}

bool FetchGitHubLatestRelease(const std::string& repoSlug,
                              bool allowPrerelease,
                              bool fetchSha256Sums,
                              GitHubReleaseInfo& out,
                              std::string& err) {
    out = GitHubReleaseInfo{};
    if (repoSlug.empty()) return false;

    std::string url = "https://api.github.com/repos/" + repoSlug + "/releases?per_page=10";
    HttpResponse resp = HttpGet(url, 7000);
    if (!resp.error.empty()) {
        err = resp.error;
        return false;
    }
    if (resp.statusCode == 404) {
        return true; // Repo or releases not published yet
    }
    if (resp.statusCode != 200) {
        err = "GitHub API returned HTTP " + std::to_string(resp.statusCode) + " for " + repoSlug;
        return false;
    }
    if (!ParseGitHubReleasesJson(resp.body, allowPrerelease, out, err)) {
        return false;
    }
    if (fetchSha256Sums && out.found && !out.sha256SumsUrl.empty()) {
        HttpResponse sumsResp = HttpGet(out.sha256SumsUrl, 6000);
        if (sumsResp.error.empty() && sumsResp.statusCode == 200) {
            out.sha256Sums = ParseSha256Sums(sumsResp.body);
        }
    }
    return true;
}

} // namespace dtinst
