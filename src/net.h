#pragma once

#include <cstdint>
#include <filesystem>
#include <functional>
#include <map>
#include <string>
#include <string_view>
#include <vector>

namespace dtinst {

struct HttpResponse {
    int statusCode = 0;
    std::string body;
    std::string error;
};

struct SteamPublishedFile {
    std::string publishedFileId;
    std::string creator;
    std::uint32_t consumerAppId = 0;
    std::string title;
    std::int64_t timeUpdated = 0;
    std::uint64_t fileSize = 0;
};

struct GitHubReleaseInfo {
    bool found = false;
    bool prerelease = false;
    std::string tagName;
    std::string htmlUrl;
    std::string zipAssetName;
    std::string zipDownloadUrl;
    std::string sha256SumsUrl;
    std::map<std::string, std::string> sha256Sums;
};

HttpResponse HttpGet(const std::string& url, int timeoutMs = 7000);
HttpResponse HttpPostForm(const std::string& url, const std::string& formBody, int timeoutMs = 7000);

using ProgressCallback = std::function<void(std::uint64_t downloaded, std::uint64_t total)>;
bool HttpDownloadToFile(const std::string& url,
                        const std::filesystem::path& destPath,
                        int timeoutMs,
                        const ProgressCallback& onProgress,
                        std::string& err);

// Pure parsers (also directly covered by offline unit tests!)
std::vector<std::string> ExtractWorkshopIdsFromHtml(std::string_view html);

// Parses GetPublishedFileDetails/v1/ JSON and STRICTLY keeps ONLY items where:
// creator == requiredCreatorSteamId64 && consumer_app_id == requiredAppId && result == 1.
std::vector<SteamPublishedFile> ParseAndFilterSteamDetailsJson(
    std::string_view jsonText,
    std::string_view requiredCreatorSteamId64,
    std::uint32_t requiredAppId,
    std::string& err);

bool ParseGitHubReleasesJson(std::string_view jsonText,
                             bool allowPrerelease,
                             GitHubReleaseInfo& out,
                             std::string& err);

// Live network helpers (graceful timeout & offline fallback)
bool FetchAuthorWorkshopIds(const std::string& authorSteamId64,
                            std::uint32_t appId,
                            std::vector<std::string>& outIds,
                            std::string& err);

bool FetchVerifiedSteamDetails(const std::vector<std::string>& workshopIds,
                               const std::string& requiredCreatorSteamId64,
                               std::uint32_t requiredAppId,
                               std::map<std::string, SteamPublishedFile>& outById,
                               std::string& err);

bool FetchGitHubLatestRelease(const std::string& repoSlug,
                              bool allowPrerelease,
                              bool fetchSha256Sums,
                              GitHubReleaseInfo& out,
                              std::string& err);

} // namespace dtinst
