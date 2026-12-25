#include "vdf.h"
#include "util.h"

#include <algorithm>
#include <cctype>
#include <charconv>

namespace dtinst {

const VdfNode* VdfNode::FindCaseInsensitive(std::string_view key) const {
    if (!isSection) return nullptr;
    const std::string lk = ToLowerAscii(key);
    for (const auto& [k, v] : children) {
        if (ToLowerAscii(k) == lk) return &v;
    }
    return nullptr;
}

std::string VdfNode::GetStringCI(std::string_view key, std::string_view def) const {
    const auto* n = FindCaseInsensitive(key);
    if (!n || n->isSection) return std::string(def);
    return n->value;
}

std::int64_t VdfNode::GetIntCI(std::string_view key, std::int64_t def) const {
    std::string s = GetStringCI(key);
    if (s.empty()) return def;
    std::int64_t v = def;
    auto [ptr, ec] = std::from_chars(s.data(), s.data() + s.size(), v);
    if (ec == std::errc() && ptr == s.data() + s.size()) return v;
    return def;
}

namespace {

class VdfParser {
public:
    explicit VdfParser(std::string_view s) : s_(s) {
        if (s_.size() >= 3 && static_cast<unsigned char>(s_[0]) == 0xEF &&
            static_cast<unsigned char>(s_[1]) == 0xBB && static_cast<unsigned char>(s_[2]) == 0xBF) {
            pos_ = 3;
        }
    }

    bool Parse(VdfNode& root, std::string& err) {
        root = VdfNode{};
        root.isSection = true;
        return ParseEntries(root, false, 0, err);
    }

private:
    void SkipWsAndComments() {
        while (pos_ < s_.size()) {
            char c = s_[pos_];
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
                ++pos_;
            } else if (c == '/' && pos_ + 1 < s_.size() && s_[pos_ + 1] == '/') {
                pos_ += 2;
                while (pos_ < s_.size() && s_[pos_] != '\n') ++pos_;
            } else {
                break;
            }
        }
    }

    bool ReadToken(std::string& out, bool& wasQuoted, std::string& err) {
        SkipWsAndComments();
        if (pos_ >= s_.size()) return false;
        char c = s_[pos_];
        if (c == '{' || c == '}') {
            wasQuoted = false;
            out.assign(1, c);
            ++pos_;
            return true;
        }
        if (c == '"') {
            wasQuoted = true;
            ++pos_;
            out.clear();
            while (pos_ < s_.size()) {
                char ch = s_[pos_++];
                if (ch == '"') return true;
                if (ch == '\\' && pos_ < s_.size()) {
                    char next = s_[pos_++];
                    switch (next) {
                        case '\\': out.push_back('\\'); break;
                        case '"': out.push_back('"'); break;
                        case 'n': out.push_back('\n'); break;
                        case 't': out.push_back('\t'); break;
                        case 'r': out.push_back('\r'); break;
                        default:
                            out.push_back('\\');
                            out.push_back(next);
                            break;
                    }
                } else {
                    out.push_back(ch);
                }
            }
            err = "Unterminated quoted string in VDF";
            return false;
        }

        wasQuoted = false;
        std::size_t start = pos_;
        while (pos_ < s_.size()) {
            char ch = s_[pos_];
            if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' || ch == '{' || ch == '}' || ch == '"') {
                break;
            }
            ++pos_;
        }
        out.assign(s_.substr(start, pos_ - start));
        return true;
    }

    bool ParseEntries(VdfNode& parent, bool expectClosingBrace, int depth, std::string& err) {
        if (depth > 64) {
            err = "VDF nesting depth exceeded";
            return false;
        }
        for (;;) {
            SkipWsAndComments();
            if (pos_ >= s_.size()) {
                if (expectClosingBrace) {
                    err = "Unexpected EOF before '}' in VDF";
                    return false;
                }
                return true;
            }
            if (s_[pos_] == '}') {
                if (!expectClosingBrace) {
                    err = "Unexpected '}' at top level of VDF";
                    return false;
                }
                ++pos_;
                return true;
            }

            std::string key;
            bool keyQuoted = false;
            if (!ReadToken(key, keyQuoted, err)) {
                return err.empty();
            }
            if (!keyQuoted && (key == "{" || key == "}")) {
                err = "Unexpected brace where VDF key expected";
                return false;
            }

            SkipWsAndComments();
            if (pos_ >= s_.size()) {
                err = "Unexpected EOF after VDF key: " + key;
                return false;
            }

            if (s_[pos_] == '{') {
                ++pos_;
                VdfNode child;
                child.isSection = true;
                if (!ParseEntries(child, true, depth + 1, err)) return false;
                parent.children.emplace_back(std::move(key), std::move(child));
            } else {
                std::string val;
                bool valQuoted = false;
                if (!ReadToken(val, valQuoted, err)) {
                    if (err.empty()) err = "Missing value for VDF key: " + key;
                    return false;
                }
                if (!valQuoted && val == "{") {
                    VdfNode child;
                    child.isSection = true;
                    if (!ParseEntries(child, true, depth + 1, err)) return false;
                    parent.children.emplace_back(std::move(key), std::move(child));
                } else {
                    VdfNode leaf;
                    leaf.isSection = false;
                    leaf.value = std::move(val);
                    parent.children.emplace_back(std::move(key), std::move(leaf));
                }
            }
        }
    }

    std::string_view s_;
    std::size_t pos_ = 0;
};

bool IsAllDigits(std::string_view s) {
    if (s.empty()) return false;
    for (char c : s) {
        if (!std::isdigit(static_cast<unsigned char>(c))) return false;
    }
    return true;
}

} // namespace

bool ParseVdf(std::string_view text, VdfNode& root, std::string& err) {
    VdfParser parser(text);
    return parser.Parse(root, err);
}

std::vector<SteamLibraryFolder> ParseLibraryFoldersVdf(std::string_view text) {
    std::vector<SteamLibraryFolder> result;
    VdfNode root;
    std::string err;
    if (!ParseVdf(text, root, err)) return result;

    const VdfNode* libRoot = root.FindCaseInsensitive("libraryfolders");
    if (!libRoot) {
        libRoot = root.FindCaseInsensitive("LibraryFolders");
    }
    if (!libRoot || !libRoot->isSection) return result;

    for (const auto& [k, node] : libRoot->children) {
        if (!IsAllDigits(k)) continue;
        SteamLibraryFolder folder;
        if (!node.isSection) {
            // Legacy Steam libraryfolders.vdf format: "1"  "D:\\SteamLibrary"
            folder.path = Trim(node.value);
        } else {
            // Modern format: "0" { "path" "G:\\Steam" "apps" { "5275590" "12345" } }
            folder.path = Trim(node.GetStringCI("path"));
            if (const auto* appsNode = node.FindCaseInsensitive("apps"); appsNode && appsNode->isSection) {
                for (const auto& [appKey, _] : appsNode->children) {
                    std::uint32_t appId = 0;
                    auto [ptr, ec] = std::from_chars(appKey.data(), appKey.data() + appKey.size(), appId);
                    if (ec == std::errc() && ptr == appKey.data() + appKey.size()) {
                        folder.apps.insert(appId);
                    }
                }
            }
        }
        if (!folder.path.empty()) {
            result.push_back(std::move(folder));
        }
    }
    return result;
}

bool ParseAppWorkshopAcf(std::string_view text, AppWorkshopAcf& out, std::string& err) {
    out = AppWorkshopAcf{};
    VdfNode root;
    if (!ParseVdf(text, root, err)) return false;

    const VdfNode* appWs = root.FindCaseInsensitive("AppWorkshop");
    if (!appWs || !appWs->isSection) {
        err = "Missing AppWorkshop root section";
        return false;
    }

    out.appId = static_cast<std::uint32_t>(appWs->GetIntCI("appid", 0));
    out.lastBuildId = appWs->GetStringCI("LastBuildID");
    out.timeLastUpdated = appWs->GetIntCI("TimeLastUpdated", 0);

    if (const auto* inst = appWs->FindCaseInsensitive("WorkshopItemsInstalled"); inst && inst->isSection) {
        for (const auto& [wid, node] : inst->children) {
            if (!node.isSection || !IsAllDigits(wid)) continue;
            WorkshopInstalledEntry entry;
            entry.size = static_cast<std::uint64_t>(std::max<std::int64_t>(0, node.GetIntCI("size", 0)));
            entry.timeUpdated = node.GetIntCI("timeupdated", 0);
            entry.manifest = node.GetStringCI("manifest");
            out.installed[wid] = std::move(entry);
        }
    }

    if (const auto* det = appWs->FindCaseInsensitive("WorkshopItemDetails"); det && det->isSection) {
        for (const auto& [wid, node] : det->children) {
            if (!node.isSection || !IsAllDigits(wid)) continue;
            WorkshopDetailEntry entry;
            entry.manifest = node.GetStringCI("manifest");
            entry.timeUpdated = node.GetIntCI("timeupdated", 0);
            entry.timeTouched = node.GetIntCI("timetouched", 0);
            entry.latestTimeUpdated = node.GetIntCI("latest_timeupdated", 0);
            entry.latestManifest = node.GetStringCI("latest_manifest");
            entry.subscribedBy = node.GetStringCI("subscribedby");
            out.details[wid] = std::move(entry);
        }
    }
    return true;
}

std::vector<SteamLoginUser> ParseLoginUsersVdf(std::string_view text) {
    std::vector<SteamLoginUser> users;
    VdfNode root;
    std::string err;
    if (!ParseVdf(text, root, err)) return users;

    const VdfNode* usersNode = root.FindCaseInsensitive("users");
    if (!usersNode || !usersNode->isSection) return users;

    constexpr std::uint64_t kSteamId64Base = 76561197960265728ULL;
    for (const auto& [idStr, node] : usersNode->children) {
        if (!node.isSection || !IsAllDigits(idStr)) continue;
        std::uint64_t id64 = 0;
        auto [ptr, ec] = std::from_chars(idStr.data(), idStr.data() + idStr.size(), id64);
        if (ec != std::errc() || ptr != idStr.data() + idStr.size() || id64 < kSteamId64Base) continue;

        SteamLoginUser u;
        u.steamId64 = idStr;
        u.accountId32 = static_cast<std::uint32_t>(id64 - kSteamId64Base);
        u.accountName = node.GetStringCI("AccountName");
        u.personaName = node.GetStringCI("PersonaName");
        u.autoLogin = (node.GetIntCI("AutoLogin", 0) != 0);
        u.mostRecent = (node.GetIntCI("MostRecent", 0) != 0);
        u.timestamp = node.GetIntCI("timestamp", 0);
        users.push_back(std::move(u));
    }

    std::sort(users.begin(), users.end(), [](const SteamLoginUser& a, const SteamLoginUser& b) {
        if (a.mostRecent != b.mostRecent) return a.mostRecent > b.mostRecent;
        if (a.autoLogin != b.autoLogin) return a.autoLogin > b.autoLogin;
        return a.timestamp > b.timestamp;
    });
    return users;
}

} // namespace dtinst
