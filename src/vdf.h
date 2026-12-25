#pragma once

#include <cstdint>
#include <map>
#include <set>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace dtinst {

struct VdfNode {
    bool isSection = false;
    std::string value;
    std::vector<std::pair<std::string, VdfNode>> children;

    const VdfNode* FindCaseInsensitive(std::string_view key) const;
    std::string GetStringCI(std::string_view key, std::string_view def = "") const;
    std::int64_t GetIntCI(std::string_view key, std::int64_t def = 0) const;
};

bool ParseVdf(std::string_view text, VdfNode& root, std::string& err);

struct SteamLibraryFolder {
    std::string path;
    std::set<std::uint32_t> apps;
};

std::vector<SteamLibraryFolder> ParseLibraryFoldersVdf(std::string_view text);

struct WorkshopInstalledEntry {
    std::uint64_t size = 0;
    std::int64_t timeUpdated = 0;
    std::string manifest;
};

struct WorkshopDetailEntry {
    std::string manifest;
    std::int64_t timeUpdated = 0;
    std::int64_t timeTouched = 0;
    std::int64_t latestTimeUpdated = 0;
    std::string latestManifest;
    std::string subscribedBy;
};

struct AppWorkshopAcf {
    std::uint32_t appId = 0;
    std::string lastBuildId;
    std::int64_t timeLastUpdated = 0;
    std::map<std::string, WorkshopInstalledEntry> installed;
    std::map<std::string, WorkshopDetailEntry> details;
};

bool ParseAppWorkshopAcf(std::string_view text, AppWorkshopAcf& out, std::string& err);

struct SteamLoginUser {
    std::string steamId64;
    std::uint32_t accountId32 = 0;
    std::string accountName;
    std::string personaName;
    bool autoLogin = false;
    bool mostRecent = false;
    std::int64_t timestamp = 0;
};

std::vector<SteamLoginUser> ParseLoginUsersVdf(std::string_view text);

} // namespace dtinst
