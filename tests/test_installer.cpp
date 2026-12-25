#include "catalog.h"
#include "engine.h"
#include "json.h"
#include "net.h"
#include "paths.h"
#include "sha256.h"
#include "util.h"
#include "vdf.h"
#include "version.h"
#include "zip.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <string>
#include <vector>

#include <windows.h>

namespace fs = std::filesystem;
using namespace dtinst;

namespace {

int g_failed = 0;
int g_passed = 0;

#define CHECK(cond, msg)                                                                          \
    do {                                                                                          \
        if (!(cond)) {                                                                            \
            std::cerr << "  [FAIL] " << (msg) << " (line " << __LINE__ << ")\n";                  \
            ++g_failed;                                                                           \
            return;                                                                               \
        }                                                                                         \
    } while (0)

struct Sandbox {
    fs::path root;
    fs::path gameDir;
    fs::path wsRoot;
    fs::path wsContentDir;
    fs::path wsAcfPath;
    fs::path profileDir;
    fs::path stateDir;

    explicit Sandbox(const std::string& tag) {
        root = fs::temp_directory_path() /
               Utf8ToWide("dtinst_test_" + tag + "_" + std::to_string(GetCurrentProcessId()) + "_" +
                          std::to_string(GetTickCount64()));
        std::error_code ec;
        fs::remove_all(root, ec);
        gameDir = root / L"steamapps" / L"common" / L"Dirt Town";
        wsRoot = root / L"steamapps" / L"workshop";
        wsContentDir = wsRoot / L"content" / L"5275590";
        wsAcfPath = wsRoot / L"appworkshop_5275590.acf";
        profileDir = root / L"AppData" / L"Dirt Town" / L"108367583";
        stateDir = root / L"LocalAppData" / L"DirtTownModInstaller";

        fs::create_directories(gameDir, ec);
        fs::create_directories(wsContentDir, ec);
        fs::create_directories(profileDir / L"saves", ec);
        fs::create_directories(profileDir / L"player", ec);
        fs::create_directories(stateDir, ec);

        std::string err;
        AtomicWriteText(gameDir / L"dirttown.exe", "FAKE_DIRTTOWN_EXE_BINARY", err);
    }

    ~Sandbox() {
        std::error_code ec;
        fs::remove_all(root, ec);
    }

    EngineContext MakeCtx() const {
        EngineContext ctx;
        ctx.offline = true;
        ctx.lang = Lang::En;
        ctx.backupSaves = true;
        ctx.skipProcessCheck = true;
        ctx.paths.gameDir = gameDir;
        ctx.paths.workshopDir = wsContentDir;
        ctx.paths.workshopAcf = wsAcfPath;
        ctx.paths.profileDir = profileDir;
        ctx.paths.stateDir = stateDir;
        ValidatePaths(ctx.paths);
        std::string err;
        LoadEmbeddedCatalog(ctx.catalog, err);
        return ctx;
    }
};

void WriteTextChecked(const fs::path& p, std::string_view text) {
    std::string err;
    if (!AtomicWriteText(p, text, err)) {
        std::cerr << "WriteTextChecked failed: " << err << "\n";
        std::exit(1);
    }
}

std::vector<std::uint8_t> ToBytes(std::string_view s) {
    return std::vector<std::uint8_t>(s.begin(), s.end());
}

// Builds a raw ZIP entry using pre-compressed RFC 1951 deflate bytes (for real Inflate verification)
bool CreateDeflateZipSingleFile(const fs::path& zipPath,
                                const std::string& name,
                                const std::vector<std::uint8_t>& deflatedPayload,
                                const std::vector<std::uint8_t>& expectedPlain,
                                std::string& err) {
    std::vector<std::uint8_t> out;
    auto u16 = [&](std::uint16_t v) {
        out.push_back(static_cast<std::uint8_t>(v & 0xFF));
        out.push_back(static_cast<std::uint8_t>((v >> 8) & 0xFF));
    };
    auto u32 = [&](std::uint32_t v) {
        out.push_back(static_cast<std::uint8_t>(v & 0xFF));
        out.push_back(static_cast<std::uint8_t>((v >> 8) & 0xFF));
        out.push_back(static_cast<std::uint8_t>((v >> 16) & 0xFF));
        out.push_back(static_cast<std::uint8_t>((v >> 24) & 0xFF));
    };

    std::uint32_t crc = ComputeCrc32(expectedPlain.data(), expectedPlain.size());
    std::uint32_t compSz = static_cast<std::uint32_t>(deflatedPayload.size());
    std::uint32_t uncompSz = static_cast<std::uint32_t>(expectedPlain.size());
    std::uint16_t nameLen = static_cast<std::uint16_t>(name.size());

    // Local File Header
    u32(0x04034b50U);
    u16(20);
    u16(0);
    u16(8); // Deflate
    u16(0);
    u16(0);
    u32(crc);
    u32(compSz);
    u32(uncompSz);
    u16(nameLen);
    u16(0);
    out.insert(out.end(), name.begin(), name.end());
    out.insert(out.end(), deflatedPayload.begin(), deflatedPayload.end());

    std::uint32_t cdOff = static_cast<std::uint32_t>(out.size());
    u32(0x02014b50U);
    u16(20);
    u16(20);
    u16(0);
    u16(8);
    u16(0);
    u16(0);
    u32(crc);
    u32(compSz);
    u32(uncompSz);
    u16(nameLen);
    u16(0);
    u16(0);
    u16(0);
    u16(0);
    u32(0);
    u32(0);
    out.insert(out.end(), name.begin(), name.end());
    std::uint32_t cdSz = static_cast<std::uint32_t>(out.size()) - cdOff;

    u32(0x06054b50U);
    u16(0);
    u16(0);
    u16(1);
    u16(1);
    u32(cdSz);
    u32(cdOff);
    u16(0);

    return AtomicWriteBytes(zipPath, out.data(), out.size(), err);
}

// =========================================================================
// Test 1: libraryfolders.vdf (old + new) & appworkshop_5275590.acf & paths
// =========================================================================
void Test01_VdfAcfAndPathInference() {
    std::cout << "[Test 01] libraryfolders.vdf (legacy + modern), appworkshop_5275590.acf, exe path inference...\n";

    const char* legacyVdf = R"(
"LibraryFolders"
{
    "TimeNextStatsReport" "1700000000"
    "1" "D:\\Games\\SteamLibrary"
    "2" "E:\\MoreGames"
}
)";
    auto legacyLibs = ParseLibraryFoldersVdf(legacyVdf);
    CHECK(legacyLibs.size() == 2, "legacy libraryfolders count == 2");
    CHECK(legacyLibs[0].path == "D:\\Games\\SteamLibrary", "legacy lib 0 path");
    CHECK(legacyLibs[1].path == "E:\\MoreGames", "legacy lib 1 path");

    const char* modernVdf = R"(
"libraryfolders"
{
    "0"
    {
        "path" "G:\\Steam"
        "apps"
        {
            "108600" "10288113049"
            "5275590" "347196611"
        }
    }
    "1"
    {
        "path" "E:\\SteamLibrary"
        "apps"
        {
            "1874880" "29782733515"
        }
    }
}
)";
    auto modernLibs = ParseLibraryFoldersVdf(modernVdf);
    CHECK(modernLibs.size() == 2, "modern libraryfolders count == 2");
    CHECK(modernLibs[0].path == "G:\\Steam", "modern lib 0 path");
    CHECK(modernLibs[0].apps.count(5275590) == 1, "modern lib 0 contains Dirt Town 5275590");
    CHECK(modernLibs[1].apps.count(5275590) == 0, "modern lib 1 does not contain 5275590");

    const char* sampleAcf = R"(
"AppWorkshop"
{
    "appid" "5275590"
    "LastBuildID" "27634278"
    "WorkshopItemsInstalled"
    {
        "3862247526"
        {
            "size" "652322"
            "timeupdated" "1798100000"
            "manifest" "111222333"
        }
    }
    "WorkshopItemDetails"
    {
        "3862247526"
        {
            "manifest" "111222333"
            "timeupdated" "1798100000"
            "latest_timeupdated" "1798200000"
            "subscribedby" "108367583"
        }
    }
}
)";
    AppWorkshopAcf acf;
    std::string err;
    CHECK(ParseAppWorkshopAcf(sampleAcf, acf, err), "ParseAppWorkshopAcf succeeds");
    CHECK(acf.appId == 5275590, "ACF appId == 5275590");
    CHECK(acf.lastBuildId == "27634278", "ACF LastBuildID");
    CHECK(acf.installed.count("3862247526") == 1, "ACF installed contains 3862247526");
    CHECK(acf.installed["3862247526"].size == 652322, "ACF size");
    CHECK(acf.installed["3862247526"].timeUpdated == 1798100000, "ACF timeupdated");
    CHECK(acf.details["3862247526"].latestTimeUpdated == 1798200000, "ACF latest_timeupdated");

    fs::path inferred;
    CHECK(InferSteamAppsFromExePath(
              L"G:\\Steam\\steamapps\\workshop\\content\\5275590\\3862247526\\DirtTownModInstaller.exe", inferred),
          "InferSteamAppsFromExePath finds steamapps");
    CHECK(ToLowerAscii(WideToUtf8(inferred.wstring())) == "g:\\steam\\steamapps", "Inferred steamapps matches");

    ++g_passed;
}

// =========================================================================
// Test 2: Strict creator == 76561198068633311 & consumer_app_id == 5275590
// =========================================================================
void Test02_StrictAuthorAndAppFiltering() {
    std::cout << "[Test 02] Strict creator==76561198068633311 & consumer_app_id==5275590 filter...\n";

    const char* html = R"(
        <div class="workshopItem"><a data-publishedfileid="3862247526"></a></div>
        <div class="workshopItem"><a data-publishedfileid="3862616563"></a></div>
        <div class="workshopItem"><a data-publishedfileid="3862247526"></a></div>
    )";
    auto ids = ExtractWorkshopIdsFromHtml(html);
    CHECK(ids.size() == 2, "HTML extraction deduplicates to 2 IDs");
    CHECK(ids[0] == "3862247526" && ids[1] == "3862616563", "HTML extracted exact IDs");

    const char* steamJson = R"({
        "response": {
            "result": 1,
            "publishedfiledetails": [
                {
                    "publishedfileid": "3862247526",
                    "result": 1,
                    "creator": "76561198068633311",
                    "consumer_app_id": 5275590,
                    "title": "Dirt Town: Mod Economy",
                    "time_updated": 1798150000,
                    "file_size": 650000
                },
                {
                    "publishedfileid": "3850889215",
                    "result": 1,
                    "creator": "76561198000000001",
                    "consumer_app_id": 5275590,
                    "title": "FOREIGN USER MOD MUST BE REJECTED",
                    "time_updated": 1798150000,
                    "file_size": 999999
                },
                {
                    "publishedfileid": "3827367565",
                    "result": 1,
                    "creator": "76561198068633311",
                    "consumer_app_id": 108600,
                    "title": "PROJECT ZOMBOID MOD WRONG APPID",
                    "time_updated": 1798150000,
                    "file_size": 12345
                },
                {
                    "publishedfileid": "3862999999",
                    "result": 1,
                    "creator": "76561198068633311",
                    "consumer_app_id": 5275590,
                    "title": "Brand New Author Dirt Town Mod",
                    "time_updated": 1798199999,
                    "file_size": 4096
                },
                {
                    "publishedfileid": "9999999999",
                    "result": 9,
                    "creator": "76561198068633311",
                    "consumer_app_id": 5275590
                }
            ]
        }
    })";
    std::string err;
    auto kept = ParseAndFilterSteamDetailsJson(steamJson, kAuthorSteamId64, kDirtTownAppId, err);
    CHECK(err.empty(), "No JSON parse error");
    CHECK(kept.size() == 2, "Only 2 items survive strict author+app filter");
    CHECK(kept[0].publishedFileId == "3862247526", "First kept is Mod Economy");
    CHECK(kept[1].publishedFileId == "3862999999", "Second kept is author's new mod");

    // Verify MergeRemoteCatalog rejects spoofed author
    Catalog cat;
    CHECK(LoadEmbeddedCatalog(cat, err), "LoadEmbeddedCatalog succeeds");
    std::string spoofed = R"({"schema_version":1,"author_steam_id64":"76561199999999999","app_id":5275590,"mods":[]})";
    CHECK(!MergeRemoteCatalog(cat, spoofed, err), "Spoofed remote catalog rejected");

    ++g_passed;
}

// =========================================================================
// Test 3: SHA-256 verification (binary + LF/CRLF .toml normalization)
// =========================================================================
void Test03_Sha256AndLfCrlfNormalization() {
    std::cout << "[Test 03] SHA-256 (BCrypt) binary & LF/CRLF normalized .toml matching...\n";

    CHECK(Sha256String("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
          "NIST SHA-256('abc') exact match");

    Sandbox sb("sha256");
    fs::path lfFile = sb.root / L"lf.toml";
    fs::path crlfFile = sb.root / L"crlf.toml";
    WriteTextChecked(lfFile, "price_multiplier = 1.0\n[item]\nprice = 5000\n");
    WriteTextChecked(crlfFile, "price_multiplier = 1.0\r\n[item]\r\nprice = 5000\r\n");

    std::string hLf, hCrlf, nhLf, nhCrlf, err;
    CHECK(Sha256File(lfFile, hLf, err) && Sha256File(crlfFile, hCrlf, err), "Raw SHA-256 computed");
    CHECK(hLf != hCrlf, "Raw SHA-256 differs between LF and CRLF");
    CHECK(Sha256FileNormalizedLf(lfFile, nhLf, err) && Sha256FileNormalizedLf(crlfFile, nhCrlf, err),
          "Normalized SHA-256 computed");
    CHECK(nhLf == nhCrlf, "Normalized LF SHA-256 matches identically for LF vs CRLF");

    // Verify EvaluateSingleMod treats LF game toml vs CRLF workshop toml as UpToDate!
    fs::path wsEco = sb.wsContentDir / L"3862247526";
    WriteTextChecked(wsEco / L"VERSION.dll", "MOD_ECONOMY_BIN_dirttown_mod_economy.log_v1");
    WriteTextChecked(wsEco / L"mod_shop_prices.toml", "price_multiplier = 1.0\r\n[item]\r\nprice = 5000\r\n");
    WriteTextChecked(sb.gameDir / L"VERSION.dll", "MOD_ECONOMY_BIN_dirttown_mod_economy.log_v1");
    WriteTextChecked(sb.gameDir / L"mod_shop_prices.toml", "price_multiplier = 1.0\n[item]\nprice = 5000\n");

    auto ctx = sb.MakeCtx();
    const ModSpec* eco = ctx.catalog.FindById("mod_economy");
    CHECK(eco != nullptr, "mod_economy present in catalog");
    auto ev = EvaluateSingleMod(ctx, *eco);
    CHECK(ev.status == ModStatusKind::InstalledUpToDate, "LF vs CRLF mod_shop_prices.toml evaluates as InstalledUpToDate");

    ++g_passed;
}

// =========================================================================
// Test 4: Stale Steam Workshop cache (both cases: game newer vs game==stale v1)
//         + GitHub SHA256SUMS.txt LF/CRLF .toml resilience
// =========================================================================
void Test04_StaleWorkshopCacheNoDowngrade() {
    std::cout << "[Test 04] Stale Steam Workshop cache (game newer vs outdated v1) & GH SHA256SUMS LF/CRLF...\n";

    Sandbox sb("stale");
    fs::path wsEco = sb.wsContentDir / L"3862247526";
    const std::string dllV1 = "MOD_ECONOMY_v1_dirttown_mod_economy.log";
    const std::string dllV2 = "MOD_ECONOMY_v2_dirttown_mod_economy.log_NEW";
    const std::string tomlV1 = "price_multiplier = 1.0\n";
    const std::string tomlV2Lf = "price_multiplier = 1.0\n# v2\n";
    const std::string tomlV2Crlf = "price_multiplier = 1.0\r\n# v2\r\n";

    // Case A: Workshop has older v1; Game already has newer v2 (with LF .toml while GitHub SHA256SUMS has CRLF .toml!)
    WriteTextChecked(wsEco / L"VERSION.dll", dllV1);
    WriteTextChecked(wsEco / L"mod_shop_prices.toml", tomlV1);
    WriteTextChecked(sb.gameDir / L"VERSION.dll", dllV2);
    WriteTextChecked(sb.gameDir / L"mod_shop_prices.toml", tomlV2Lf);

    WriteTextChecked(sb.wsAcfPath, R"(
"AppWorkshop"
{
    "appid" "5275590"
    "WorkshopItemsInstalled"
    {
        "3862247526" { "size" "100" "timeupdated" "1798100000" "manifest" "111" }
    }
}
)");

    auto ctx = sb.MakeCtx();
    std::string err;
    std::string acfText;
    CHECK(ReadFileText(sb.wsAcfPath, acfText, err) && ParseAppWorkshopAcf(acfText, ctx.acf, err), "Load ACF");

    // Inject newer Steam API timestamp + GitHub SHA256SUMS where VERSION.dll matches v2 and .toml is CRLF
    SteamPublishedFile spf;
    spf.publishedFileId = "3862247526";
    spf.creator = kAuthorSteamId64;
    spf.consumerAppId = kDirtTownAppId;
    spf.timeUpdated = 1798200000; // newer than local ACF 1798100000!
    ctx.steamDetails["3862247526"] = spf;

    GitHubReleaseInfo gh;
    gh.found = true;
    gh.tagName = "v1.3.0";
    gh.sha256Sums["VERSION.dll"] = Sha256String(dllV2);
    gh.sha256Sums["mod_shop_prices.toml"] = Sha256String(tomlV2Crlf); // CRLF differs raw from LF in game!
    ctx.githubReleases["mod_economy"] = gh;

    auto ev = EvaluateSingleMod(ctx, *ctx.catalog.FindById("mod_economy"));
    CHECK(ev.status == ModStatusKind::InstalledStaleWorkshopCache,
          "Case A: Game v2 (LF toml) vs GH SHA256SUMS (CRLF toml) & stale WS v1 -> InstalledStaleWorkshopCache");

    // Also verify GitHubReleases mode sees UpToDate despite LF/CRLF difference in mod_shop_prices.toml!
    ctx.source = InstallSource::GitHubReleases;
    auto evGh = EvaluateSingleMod(ctx, *ctx.catalog.FindById("mod_economy"));
    CHECK(evGh.status == ModStatusKind::InstalledUpToDate,
          "Case A (GitHub mode): Binary match + LF/CRLF .toml diff in SHA256SUMS -> InstalledUpToDate");
    ctx.source = InstallSource::WorkshopLocal;

    OperationResult res = InstallOrUpdateMod(ctx, "mod_economy");
    CHECK(res.success && res.skipped, "Case A: InstallOrUpdateMod skips downgrading to stale Workshop cache");

    std::string afterGameDll;
    CHECK(ReadFileText(sb.gameDir / L"VERSION.dll", afterGameDll, err) && afterGameDll == dllV2,
          "Case A: Game VERSION.dll remained v2 (no downgrade)");

    // Case B: Game AND local Workshop cache BOTH have outdated v1, while Steam API reports newer v2!
    WriteTextChecked(sb.gameDir / L"VERSION.dll", dllV1);
    WriteTextChecked(sb.gameDir / L"mod_shop_prices.toml", tomlV1);

    auto evStaleV1 = EvaluateSingleMod(ctx, *ctx.catalog.FindById("mod_economy"));
    CHECK(evStaleV1.status == ModStatusKind::UpdateAvailable,
          "Case B: Outdated v1 in game matching stale Workshop cache -> UpdateAvailable (NOT InstalledStaleWorkshopCache)");
    CHECK(evStaleV1.workshopStale && evStaleV1.workshopCacheMatchesGame,
          "Case B: workshopStale and workshopCacheMatchesGame flags set");
    CHECK(!evStaleV1.warnings.empty(), "Case B: Warning instructs user to refresh Steam cache or switch to GitHub");

    OperationResult resStaleV1 = InstallOrUpdateMod(ctx, "mod_economy");
    CHECK(resStaleV1.success && resStaleV1.skipped,
          "Case B: Skips re-copying identical stale v1 from Workshop");
    CHECK(resStaleV1.message.find("already has a newer version") == std::string::npos,
          "Case B: Must NOT falsely claim game already has a newer version");
    CHECK(resStaleV1.message.find("has not been downloaded by Steam yet") != std::string::npos,
          "Case B: Clear message explaining Steam Workshop cache is not updated yet");

    ++g_passed;
}

// =========================================================================
// Test 5: Full install cycle for mod_economy + dirt_radio + character_skins
// =========================================================================
void Test05_FullInstallThreeMods() {
    std::cout << "[Test 05] Full install cycle: mod_economy + dirt_radio + character_skins...\n";

    Sandbox sb("install3");
    // 1. mod_economy
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"VERSION.dll", "ECO_DLL_v1_dirttown_mod_economy.log");
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"mod_shop_prices.toml", "price_multiplier = 1.0\n");

    // 2. dirt_radio (+ SHA256SUMS.txt)
    const std::string radioDll = "RADIO_WINMM_v1_radio_native.log";
    const std::string radioExe = "RADIO_EXE_v1_DirtTownRadio";
    WriteTextChecked(sb.wsContentDir / L"3862616563" / L"WINMM.dll", radioDll);
    WriteTextChecked(sb.wsContentDir / L"3862616563" / L"DirtRadio.exe", radioExe);
    WriteTextChecked(sb.wsContentDir / L"3862616563" / L"SHA256SUMS.txt",
                     Sha256String(radioDll) + "  WINMM.dll\n" + Sha256String(radioExe) + "  DirtRadio.exe\n");

    // 3. character_skins (assign sandbox workshop ID in catalog for offline test)
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", "SKINS_DXGI_v1_character_skins_config.toml");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"skins.toml", "version = \"1.0.0\"\n");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.skin", "DIGS_HEAD01_BYTES");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.png", "PNG_HEAD01_BYTES");

    auto ctx = sb.MakeCtx();
    for (auto& m : ctx.catalog.mods) {
        if (m.id == "character_skins") m.workshopId = "3869990001";
    }

    auto r1 = InstallOrUpdateMod(ctx, "mod_economy");
    CHECK(r1.success && !r1.skipped, "mod_economy installed");
    auto r2 = InstallOrUpdateMod(ctx, "dirt_radio");
    CHECK(r2.success && !r2.skipped, "dirt_radio installed");
    auto r3 = InstallOrUpdateMod(ctx, "character_skins");
    CHECK(r3.success && !r3.skipped, "character_skins installed");

    CHECK(fs::is_regular_file(sb.gameDir / L"VERSION.dll"), "VERSION.dll copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"mod_shop_prices.toml"), "mod_shop_prices.toml copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"WINMM.dll"), "WINMM.dll copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"DirtRadio.exe"), "DirtRadio.exe copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"dxgi.dll"), "dxgi.dll copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"character_skins" / L"skins.toml"), "skins.toml copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"character_skins" / L"head_01.skin"), "head_01.skin copied");
    CHECK(fs::is_regular_file(sb.gameDir / L"character_skins" / L"head_01.png"), "head_01.png copied");

    // Check installed_state.json persistence
    InstalledState loaded;
    std::string err;
    CHECK(LoadInstalledState(sb.stateDir / L"installed_state.json", loaded, err), "LoadInstalledState OK");
    CHECK(loaded.mods.count("mod_economy") == 1, "state has mod_economy");
    CHECK(loaded.mods.count("dirt_radio") == 1, "state has dirt_radio");
    CHECK(loaded.mods.count("character_skins") == 1, "state has character_skins");
    CHECK(loaded.mods["character_skins"].files.size() == 4, "character_skins recorded all 4 files");

    // Re-evaluate: all 3 should be InstalledUpToDate
    ctx.state = loaded;
    CHECK(EvaluateSingleMod(ctx, *ctx.catalog.FindById("mod_economy")).status == ModStatusKind::InstalledUpToDate,
          "mod_economy status UpToDate");
    CHECK(EvaluateSingleMod(ctx, *ctx.catalog.FindById("dirt_radio")).status == ModStatusKind::InstalledUpToDate,
          "dirt_radio status UpToDate");
    CHECK(EvaluateSingleMod(ctx, *ctx.catalog.FindById("character_skins")).status == ModStatusKind::InstalledUpToDate,
          "character_skins status UpToDate");

    // Verify paired-update guard on dirt_radio if DirtRadio.exe disappears from Workshop
    fs::remove(sb.wsContentDir / L"3862616563" / L"DirtRadio.exe");
    auto rPairFail = InstallOrUpdateMod(ctx, "dirt_radio");
    CHECK(!rPairFail.success, "dirt_radio refuses install/update if DirtRadio.exe missing from pair");

    ++g_passed;
}

// =========================================================================
// Test 6: Update preserving protected configs + save backup (saves/ & player/)
// =========================================================================
void Test06_UpdatePreservingProtectedConfigsAndSaveBackup() {
    std::cout << "[Test 06] Update preserving user configs & backup of saves/ and player/...\n";

    Sandbox sb("update_cfg");
    const std::string origSave = "SAVE_GAME_BINARY_WORLD_1_EXACT";
    const std::string origOwned = "owned = [\"dq_station_wagon45\"]\n";
    WriteTextChecked(sb.profileDir / L"saves" / L"world1.sav", origSave);
    WriteTextChecked(sb.profileDir / L"player" / L"owned.toml", origOwned);

    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"VERSION.dll", "ECO_V1_dirttown_mod_economy.log");
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"mod_shop_prices.toml", "price_multiplier = 1.0\n");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", "SKINS_V1_character_skins_config.toml");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"skins.toml", "version = \"1.0.0\"\n");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.skin", "HEAD01_V1_MESH");

    auto ctx = sb.MakeCtx();
    for (auto& m : ctx.catalog.mods) {
        if (m.id == "character_skins") m.workshopId = "3869990001";
    }

    CHECK(InstallOrUpdateMod(ctx, "mod_economy").success, "Initial install mod_economy v1");
    CHECK(InstallOrUpdateMod(ctx, "character_skins").success, "Initial install character_skins v1");

    const std::string localOverrides = "price_multiplier = 0.5\n# my custom prices\n";
    const std::string skinCfg = "selected_skin = \"heavy_welder\"\nlanguage = \"ru\"\n";
    WriteTextChecked(sb.gameDir / L"mod_shop_prices.local.toml", localOverrides);
    WriteTextChecked(sb.gameDir / L"character_skins_config.toml", skinCfg);

    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"VERSION.dll", "ECO_V2_dirttown_mod_economy.log_UPDATED");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", "SKINS_V2_character_skins_config.toml_UPDATED");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.skin", "HEAD01_V2_MESH_UPGRADED");

    auto updEco = InstallOrUpdateMod(ctx, "mod_economy");
    CHECK(updEco.success && !updEco.backupDir.empty(), "Update mod_economy to v2 succeeded with backup");
    auto updSkins = InstallOrUpdateMod(ctx, "character_skins");
    CHECK(updSkins.success && !updSkins.backupDir.empty(), "Update character_skins to v2 succeeded with backup");

    std::string txt, err;
    CHECK(ReadFileText(sb.gameDir / L"mod_shop_prices.local.toml", txt, err) && txt == localOverrides,
          "mod_shop_prices.local.toml preserved untouched");
    CHECK(ReadFileText(sb.gameDir / L"character_skins_config.toml", txt, err) && txt == skinCfg,
          "character_skins_config.toml preserved untouched");

    BackupManifest bm;
    CHECK(LoadBackupManifest(updSkins.backupDir, bm, err), "Load backup_manifest.json");
    CHECK(bm.includesSaves, "Backup manifest recorded includesSaves == true");
    CHECK(fs::is_regular_file(updSkins.backupDir / L"files" / L"profile" / L"saves" / L"world1.sav"),
          "saves/world1.sav backed up");
    CHECK(fs::is_regular_file(updSkins.backupDir / L"files" / L"profile" / L"player" / L"owned.toml"),
          "player/owned.toml backed up");

    ++g_passed;
}

// =========================================================================
// Test 8: Full byte-exact Rollback with SHA-256 verification & new-file removal
// =========================================================================
void Test08_ByteExactRollbackAndCorruptGuard() {
    std::cout << "[Test 08] Byte-exact Rollback with SHA-256 verify, new-file cleanup & corrupt guard...\n";

    Sandbox sb("rollback");
    const std::string origSave = "SAVE_GAME_BINARY_WORLD_1_EXACT";
    WriteTextChecked(sb.profileDir / L"saves" / L"world1.sav", origSave);

    const std::string skinsDllV1 = "SKINS_V1_character_skins_config.toml";
    const std::string head1V1 = "HEAD01_V1_MESH";
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", skinsDllV1);
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"skins.toml", "version = \"1.0.0\"\n");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.skin", head1V1);

    auto ctx = sb.MakeCtx();
    for (auto& m : ctx.catalog.mods) {
        if (m.id == "character_skins") m.workshopId = "3869990001";
    }

    auto instV1 = InstallOrUpdateMod(ctx, "character_skins");
    CHECK(instV1.success, "Initial install v1");

    const std::string skinCfg = "selected_skin = \"heavy_welder\"\n";
    WriteTextChecked(sb.gameDir / L"character_skins_config.toml", skinCfg);

    // Upgrade Workshop to v2 with an extra newly created file head_02.skin
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", "SKINS_V2_character_skins_config.toml_UPDATED");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_01.skin", "HEAD01_V2_MESH_UPGRADED");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"head_02.skin", "HEAD02_NEW_FILE_IN_V2");

    auto updV2 = InstallOrUpdateMod(ctx, "character_skins");
    CHECK(updV2.success && !updV2.backupDir.empty(), "Upgrade to v2 succeeded");
    CHECK(fs::is_regular_file(sb.gameDir / L"character_skins" / L"head_02.skin"), "head_02.skin created in v2");

    // Simulate save corruption
    WriteTextChecked(sb.profileDir / L"saves" / L"world1.sav", "CORRUPTED_SAVE");

    // Rollback v2 -> v1 with restoreSaves=true
    auto rbV2 = RollbackBackup(ctx, updV2.backupDir, true);
    CHECK(rbV2.success, "Rollback v2 -> v1 succeeded");

    std::string hActual, txt, err;
    CHECK(Sha256File(sb.gameDir / L"dxgi.dll", hActual, err) && hActual == Sha256String(skinsDllV1),
          "dxgi.dll restored byte-for-byte to v1");
    CHECK(Sha256File(sb.gameDir / L"character_skins" / L"head_01.skin", hActual, err) &&
              hActual == Sha256String(head1V1),
          "head_01.skin restored byte-for-byte to v1");
    CHECK(!fs::exists(sb.gameDir / L"character_skins" / L"head_02.skin"),
          "Newly created head_02.skin removed by rollback");
    CHECK(Sha256File(sb.profileDir / L"saves" / L"world1.sav", hActual, err) && hActual == Sha256String(origSave),
          "saves/world1.sav restored byte-for-byte");
    CHECK(ReadFileText(sb.gameDir / L"character_skins_config.toml", txt, err) && txt == skinCfg,
          "Protected character_skins_config.toml still preserved");

    // Tamper backup file and verify Rollback blocks BEFORE touching game files
    WriteTextChecked(updV2.backupDir / L"files" / L"game" / L"dxgi.dll", "TAMPERED_BACKUP_BYTES");
    CHECK(!RollbackBackup(ctx, updV2.backupDir, false).success,
          "Rollback strictly rejects tampered backup with SHA-256 mismatch");

    // Rollback initial install v1 -> clean state (removes dxgi.dll and empty character_skins/ dir)
    auto rbV1 = RollbackBackup(ctx, instV1.backupDir, false);
    CHECK(rbV1.success, "Rollback initial install v1 succeeded");
    CHECK(!fs::exists(sb.gameDir / L"dxgi.dll"), "dxgi.dll removed on initial-install rollback");
    CHECK(!fs::exists(sb.gameDir / L"character_skins"), "Empty character_skins/ dir cleaned on rollback");

    ++g_passed;
}

// =========================================================================
// Test 7: Foreign VERSION.dll / dxgi.dll overwrite & delete protection
// =========================================================================
void Test07_ForeignFileProtection() {
    std::cout << "[Test 07] Refuses to overwrite or delete foreign VERSION.dll / dxgi.dll...\n";

    Sandbox sb("foreign");
    const std::string foreignVersion = "SOME_THIRD_PARTY_RESHADE_OR_OTHER_PROXY_DLL";
    const std::string foreignDxgi = "FOREIGN_DXGI_SPECIALK_PROXY_DLL";
    WriteTextChecked(sb.gameDir / L"VERSION.dll", foreignVersion);
    WriteTextChecked(sb.gameDir / L"dxgi.dll", foreignDxgi);

    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"VERSION.dll", "OUR_ECO_dirttown_mod_economy.log");
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"mod_shop_prices.toml", "price_multiplier = 1.0\n");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"dxgi.dll", "OUR_SKINS_character_skins_config.toml");
    WriteTextChecked(sb.wsContentDir / L"3869990001" / L"character_skins" / L"skins.toml", "version = \"1.0.0\"\n");

    auto ctx = sb.MakeCtx();
    for (auto& m : ctx.catalog.mods) {
        if (m.id == "character_skins") m.workshopId = "3869990001";
    }

    CHECK(EvaluateSingleMod(ctx, *ctx.catalog.FindById("mod_economy")).status == ModStatusKind::ConflictForeign,
          "Foreign VERSION.dll detected as ConflictForeign");
    CHECK(EvaluateSingleMod(ctx, *ctx.catalog.FindById("character_skins")).status == ModStatusKind::ConflictForeign,
          "Foreign dxgi.dll detected as ConflictForeign");

    auto rEco = InstallOrUpdateMod(ctx, "mod_economy");
    CHECK(!rEco.success && rEco.foreignBlocked, "Install blocked on foreign VERSION.dll");
    auto rSkins = InstallOrUpdateMod(ctx, "character_skins");
    CHECK(!rSkins.success && rSkins.foreignBlocked, "Install blocked on foreign dxgi.dll");
    auto rUninst = UninstallMod(ctx, "mod_economy");
    CHECK(!rUninst.success && rUninst.foreignBlocked, "Uninstall blocked on foreign VERSION.dll");

    std::string txt, err;
    CHECK(ReadFileText(sb.gameDir / L"VERSION.dll", txt, err) && txt == foreignVersion,
          "Foreign VERSION.dll remained byte-identical");
    CHECK(ReadFileText(sb.gameDir / L"dxgi.dll", txt, err) && txt == foreignDxgi,
          "Foreign dxgi.dll remained byte-identical");

    ++g_passed;
}

// =========================================================================
// Test 9: Native g350d_pack ManagedBySteam + local duplicate warning (no auto-delete!)
// =========================================================================
void Test09_NativeG350dManagedAndLocalDuplicateWarning() {
    std::cout << "[Test 09] Native g350d_pack ManagedBySteam & local copy warning without deletion...\n";

    Sandbox sb("g350d");
    WriteTextChecked(sb.wsContentDir / L"3862313240" / L"mod.toml", "format = 2\nid = \"dq_g350d_sw45\"\n");
    WriteTextChecked(sb.wsAcfPath, R"(
"AppWorkshop"
{
    "appid" "5275590"
    "WorkshopItemsInstalled"
    {
        "3862313240" { "size" "31000000" "timeupdated" "1798123456" "manifest" "777" }
    }
}
)");

    const std::string localModToml = "format = 2\nid = \"dq_g350d_sw45\"\n# local user copy\n";
    fs::path localCopyFile = sb.profileDir / L"mods" / L"dq_g350d_45" / L"mod.toml";
    WriteTextChecked(localCopyFile, localModToml);

    auto ctx = sb.MakeCtx();
    std::string acfText, err;
    CHECK(ReadFileText(sb.wsAcfPath, acfText, err) && ParseAppWorkshopAcf(acfText, ctx.acf, err), "Load ACF");

    auto ev = EvaluateSingleMod(ctx, *ctx.catalog.FindById("g350d_pack"));
    CHECK(ev.status == ModStatusKind::ManagedBySteam, "g350d_pack status is ManagedBySteam");
    CHECK(ev.localDuplicateWarning, "localDuplicateWarning flag is true");
    CHECK(!ev.warnings.empty(), "Duplicate copy warning message generated");

    auto op = InstallOrUpdateMod(ctx, "g350d_pack");
    CHECK(op.success && op.skipped, "InstallOrUpdateMod cleanly skips native Workshop mod");

    std::string afterLocal;
    CHECK(ReadFileText(localCopyFile, afterLocal, err) && afterLocal == localModToml,
          "Local mods\\dq_g350d_45 copy was NEVER deleted or modified automatically");

    ++g_passed;
}

// =========================================================================
// Test 10: ZIP extraction (Stored + real RFC1951 Deflate) + Zip Slip protection
// =========================================================================
void Test10_ZipExtractDeflateAndZipSlip() {
    std::cout << "[Test 10] ZIP unpacker (Stored + Deflate) & anti-Zip-Slip protection...\n";

    Sandbox sb("zip");
    std::string err;

    // 1. Valid Stored ZIP
    fs::path goodZip = sb.root / L"good_stored.zip";
    CHECK(CreateStoredZip(goodZip,
                          {{"VERSION.dll", ToBytes("GOOD_DLL_CONTENT")},
                           {"character_skins/skins.toml", ToBytes("version = \"1.0.0\"\n")}},
                          err),
          "CreateStoredZip succeeded");
    fs::path outDir = sb.root / L"out_stored";
    ZipExtractResult zres;
    CHECK(ExtractZipArchive(goodZip, outDir, ZipExtractOptions{}, zres, err), "Extract stored ZIP succeeded");
    CHECK(zres.extractedRelPaths.size() == 2, "Extracted 2 entries");
    std::string txt;
    CHECK(ReadFileText(outDir / L"character_skins" / L"skins.toml", txt, err) && txt == "version = \"1.0.0\"\n",
          "Extracted nested file content matches");

    // 2. Real RFC 1951 Deflate ZIP (fixed Huffman compressed "Hello Dirt Town! Hello Dirt Town! Hello Dirt Town!")
    // Pre-verified raw deflate stream (Python: zlib.compressobj(9, zlib.DEFLATED, -15).compress(b"Hello Dirt Town! " * 4))
    const std::string plainStr = "Hello Dirt Town! Hello Dirt Town! Hello Dirt Town! Hello Dirt Town! ";
    // Fixed-Huffman deflate of plainStr:
    // Let's test uncompressed/fixed/dynamic deflate via actual zlib raw stream bytes for "Hello Dirt Town! " * 4:
    const std::vector<std::uint8_t> deflatedBytes = {
        0xf3, 0x48, 0xcd, 0xc9, 0xc9, 0x57, 0x70, 0xc9, 0x2c, 0x2a, 0x51, 0x08, 0xc9, 0x2f, 0xcf, 0x53,
        0x54, 0xf0, 0x20, 0x5d, 0x00, 0x00
    };
    fs::path deflateZip = sb.root / L"good_deflate.zip";
    CHECK(CreateDeflateZipSingleFile(deflateZip, "hello.txt", deflatedBytes, ToBytes(plainStr), err),
          "CreateDeflateZipSingleFile succeeded");
    fs::path outDeflate = sb.root / L"out_deflate";
    CHECK(ExtractZipArchive(deflateZip, outDeflate, ZipExtractOptions{}, zres, err),
          "Extract RFC1951 Deflate ZIP succeeded with CRC32 match");
    CHECK(ReadFileText(outDeflate / L"hello.txt", txt, err) && txt == plainStr,
          "Fixed-Huffman inflated text matches byte-for-byte");

    // 2b. Real RFC 1951 Dynamic Huffman (BTYPE=2) Deflate ZIP
    std::string dynPlain;
    for (int i = 0; i < 18; ++i) {
        char lineBuf[128];
        std::uint32_t h = static_cast<std::uint32_t>(static_cast<std::uint64_t>(i) * 2654435761ULL);
        std::snprintf(lineBuf, sizeof(lineBuf),
                      "item_%02d = [id=skin_%02d, price=%d, hash=%08x, flag=%s]\n",
                      i, i, 1250 + i * 373, h, (i % 2 == 0) ? "true" : "false");
        dynPlain += lineBuf;
    }
    const std::vector<std::uint8_t> dynDeflated = {
        0x6d, 0xd3, 0x4d, 0x6e, 0xc3, 0x20, 0x10, 0x86, 0xe1, 0x7d, 0x4f, 0x91, 0x03, 0x64, 0xc1, 0x30,
        0xc3, 0x0c, 0x2c, 0x7c, 0x92, 0xaa, 0xaa, 0x30, 0x3f, 0x8d, 0xd5, 0xb4, 0xaa, 0x92, 0xf4, 0xfe,
        0x75, 0x22, 0x40, 0x9a, 0x06, 0xaf, 0xec, 0xc5, 0xa3, 0x0f, 0xc9, 0x2f, 0xdb, 0xad, 0x7c, 0xbd,
        0x1b, 0x73, 0x58, 0x0e, 0xaf, 0x5b, 0x5e, 0xae, 0x9f, 0xdb, 0xf7, 0xfe, 0x75, 0x3c, 0xfc, 0x5c,
        0xb6, 0x54, 0x16, 0xb0, 0x6e, 0x7f, 0x3f, 0xc5, 0xeb, 0x69, 0x31, 0xed, 0x39, 0x1e, 0xea, 0x39,
        0x7e, 0x2c, 0xb7, 0xcb, 0x6f, 0x79, 0x7b, 0xd9, 0x1e, 0x18, 0x14, 0x86, 0x81, 0xd9, 0x62, 0xc3,
        0xa1, 0xa0, 0x48, 0x58, 0xa1, 0xe1, 0x1a, 0xcf, 0xd7, 0xa1, 0xad, 0xd2, 0x76, 0xe8, 0x10, 0xb8,
        0x69, 0x4c, 0x5c, 0x2a, 0xb2, 0x9d, 0x4c, 0xa3, 0xc2, 0xd8, 0xb1, 0x45, 0x0e, 0x0d, 0xe7, 0x18,
        0x99, 0x33, 0xe0, 0x6c, 0x9a, 0x94, 0xa6, 0xa1, 0x85, 0x6c, 0xd3, 0xe2, 0x73, 0x2e, 0x9c, 0x68,
        0x32, 0xed, 0x14, 0x76, 0x1d, 0x23, 0x80, 0x6b, 0x18, 0x04, 0x1c, 0x1b, 0x71, 0xb3, 0x69, 0x56,
        0x9a, 0x87, 0x26, 0xef, 0x9b, 0x5e, 0x1d, 0xa5, 0x1c, 0x2d, 0x4f, 0xa6, 0x45, 0x61, 0x19, 0xd8,
        0x33, 0x34, 0xec, 0xd0, 0x93, 0xc3, 0x2c, 0xb3, 0x69, 0xaf, 0xb4, 0xef, 0x9a, 0x2c, 0x52, 0xd3,
        0x15, 0xd6, 0x35, 0xe5, 0xfb, 0x49, 0x9e, 0xa6, 0x83, 0xc2, 0x61, 0x60, 0xbe, 0x1f, 0xe3, 0x81,
        0x7d, 0xad, 0x48, 0x82, 0x61, 0x32, 0x0d, 0x2a, 0x33, 0x18, 0x99, 0x51, 0xf0, 0x3d, 0x33, 0x5b,
        0x6c, 0x4c, 0xa6, 0xc4, 0xe7, 0x69, 0x50, 0x99, 0xc1, 0xc8, 0xcc, 0xa1, 0xeb, 0x99, 0xa5, 0xb4,
        0x27, 0x17, 0xc3, 0x3a, 0x9b, 0x56, 0x99, 0xc1, 0xc8, 0xcc, 0x89, 0xed, 0x99, 0x71, 0x0c, 0x61,
        0x25, 0x4a, 0x93, 0x69, 0x95, 0x19, 0x8c, 0xcc, 0xd8, 0x84, 0x9e, 0x99, 0xf1, 0x19, 0x6c, 0xae,
        0x79, 0x36, 0xad, 0x32, 0x83, 0x91, 0x19, 0x93, 0xf4, 0xcc, 0xa2, 0x18, 0x1f, 0x25, 0x96, 0xc9,
        0xb4, 0xca, 0x0c, 0x46, 0x66, 0xbc, 0xff, 0xdf, 0x86, 0xc9, 0x91, 0xb1, 0xe0, 0xea, 0x6c, 0x5a,
        0x65, 0x06, 0x23, 0x33, 0xb1, 0xd0, 0x33, 0x6b, 0x37, 0x73, 0x72, 0xaf, 0x41, 0x65, 0x06, 0x23,
        0x33, 0x71, 0xa1, 0x67, 0xe6, 0x21, 0x56, 0xa0, 0xf4, 0xef, 0x5e, 0xff, 0x01
    };
    fs::path dynZip = sb.root / L"good_dynamic.zip";
    CHECK(CreateDeflateZipSingleFile(dynZip, "catalog_dyn.txt", dynDeflated, ToBytes(dynPlain), err),
          "CreateDeflateZipSingleFile (Dynamic Huffman BTYPE=2) succeeded");
    fs::path outDyn = sb.root / L"out_dyn";
    CHECK(ExtractZipArchive(dynZip, outDyn, ZipExtractOptions{}, zres, err),
          "Extract Dynamic-Huffman Deflate ZIP succeeded with CRC32 match");
    CHECK(ReadFileText(outDyn / L"catalog_dyn.txt", txt, err) && txt == dynPlain,
          "Dynamic-Huffman inflated text matches byte-for-byte");

    // 3. Zip Slip attack: ../evil.dll MUST be rejected!
    fs::path evilZip = sb.root / L"evil_zipslip.zip";
    CHECK(CreateStoredZip(evilZip, {{"../evil.dll", ToBytes("PWNED")}}, err), "Create evil zip");
    fs::path outEvil = sb.root / L"safe_dir" / L"extract_target";
    CHECK(!ExtractZipArchive(evilZip, outEvil, ZipExtractOptions{}, zres, err),
          "Zip Slip ../evil.dll was strictly rejected");
    CHECK(!fs::exists(sb.root / L"safe_dir" / L"evil.dll"), "No file written outside destination directory");

    // 4. Zip Slip variant: absolute / drive letter path
    fs::path evilZip2 = sb.root / L"evil_drive.zip";
    CHECK(CreateStoredZip(evilZip2, {{"C:/Temp/evil.dll", ToBytes("PWNED")}}, err), "Create evil drive zip");
    CHECK(!ExtractZipArchive(evilZip2, outEvil, ZipExtractOptions{}, zres, err),
          "Drive-letter path in ZIP strictly rejected");

    ++g_passed;
}

// =========================================================================
// Test 11: End-to-end real DirtTownModInstaller.exe --cli execution on sandbox
// =========================================================================
void Test11_RealExeCliIntegration() {
    std::cout << "[Test 11] Real DirtTownModInstaller.exe --cli --status / --install / --rollback on sandbox...\n";

    fs::path exePath(Utf8ToWide(DTINST_EXE_PATH));
    CHECK(fs::is_regular_file(exePath), "DirtTownModInstaller.exe exists at DTINST_EXE_PATH");

    Sandbox sb("cli_e2e");
    // Put author mod (mod_economy) AND a foreign mod (999888777) in sandbox Workshop & ACF!
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"VERSION.dll", "CLI_ECO_DLL_dirttown_mod_economy.log");
    WriteTextChecked(sb.wsContentDir / L"3862247526" / L"mod_shop_prices.toml", "price_multiplier = 1.0\n");
    WriteTextChecked(sb.wsContentDir / L"999888777" / L"mod.toml", "id = \"foreign_mod_should_never_appear\"\n");
    WriteTextChecked(sb.wsAcfPath, R"(
"AppWorkshop"
{
    "appid" "5275590"
    "WorkshopItemsInstalled"
    {
        "3862247526" { "size" "200" "timeupdated" "1798100000" "manifest" "111" }
        "999888777"  { "size" "500" "timeupdated" "1798100000" "manifest" "999" }
    }
}
)");

    auto runExe = [&](const std::wstring& extraArgs, DWORD& exitCode, std::string& stdOut) -> bool {
        SECURITY_ATTRIBUTES sa{};
        sa.nLength = sizeof(sa);
        sa.bInheritHandle = TRUE;
        HANDLE hRead = nullptr, hWrite = nullptr;
        if (!CreatePipe(&hRead, &hWrite, &sa, 0)) return false;
        SetHandleInformation(hRead, HANDLE_FLAG_INHERIT, 0);

        STARTUPINFOW si{};
        si.cb = sizeof(si);
        si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
        si.wShowWindow = SW_HIDE;
        si.hStdOutput = hWrite;
        si.hStdError = hWrite;

        std::wstring cmd = L"\"" + exePath.wstring() + L"\" " + extraArgs;
        PROCESS_INFORMATION pi{};
        BOOL ok = CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW,
                                 nullptr, nullptr, &si, &pi);
        CloseHandle(hWrite);
        if (!ok) {
            CloseHandle(hRead);
            return false;
        }

        stdOut.clear();
        char buf[4096];
        DWORD got = 0;
        while (ReadFile(hRead, buf, sizeof(buf), &got, nullptr) && got > 0) {
            stdOut.append(buf, got);
        }
        CloseHandle(hRead);

        WaitForSingleObject(pi.hProcess, 15000);
        GetExitCodeProcess(pi.hProcess, &exitCode);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
        return true;
    };

    std::wstring baseArgs =
        L"--cli --offline --lang en "
        L"--game-dir \"" + sb.gameDir.wstring() + L"\" "
        L"--workshop-dir \"" + sb.wsContentDir.wstring() + L"\" "
        L"--profile-dir \"" + sb.profileDir.wstring() + L"\" "
        L"--state-dir \"" + sb.stateDir.wstring() + L"\" ";

    DWORD code = 999;
    std::string out;
    CHECK(runExe(baseArgs + L"--status", code, out), "Launched DirtTownModInstaller.exe --cli --status");
    CHECK(code == 0, "CLI --status returned exit code 0");
    CHECK(out.find("mod_economy") != std::string::npos, "CLI output lists mod_economy");
    CHECK(out.find("dirt_radio") != std::string::npos, "CLI output lists dirt_radio");
    CHECK(out.find("character_skins") != std::string::npos, "CLI output lists character_skins");
    CHECK(out.find("g350d_pack") != std::string::npos, "CLI output lists g350d_pack");
    CHECK(out.find("mod_installer") != std::string::npos, "CLI output lists mod_installer");
    CHECK(out.find("999888777") == std::string::npos, "Foreign Workshop ID 999888777 NEVER shown in CLI output");

    // Also test real CLI --install mod_economy & --uninstall mod_economy on sandbox!
    CHECK(runExe(baseArgs + L"--install mod_economy", code, out), "Launched CLI --install mod_economy");
    CHECK(code == 0, "CLI --install mod_economy returned exit code 0");
    CHECK(fs::is_regular_file(sb.gameDir / L"VERSION.dll"), "CLI --install copied VERSION.dll");

    CHECK(runExe(baseArgs + L"--uninstall mod_economy", code, out), "Launched CLI --uninstall mod_economy");
    CHECK(code == 0, "CLI --uninstall mod_economy returned exit code 0");
    CHECK(!fs::exists(sb.gameDir / L"VERSION.dll"), "CLI --uninstall removed VERSION.dll cleanly");

    // Verify CLI --rollback restores VERSION.dll from the uninstall backup!
    auto backups = ListBackups(sb.stateDir);
    CHECK(!backups.empty(), "Uninstall backup exists in sandbox stateDir");
    CHECK(runExe(baseArgs + L"--rollback \"" + backups.front().backupDir.wstring() + L"\"", code, out),
          "Launched CLI --rollback");
    CHECK(code == 0, "CLI --rollback returned exit code 0");
    CHECK(fs::is_regular_file(sb.gameDir / L"VERSION.dll"), "CLI --rollback restored VERSION.dll");

    ++g_passed;
}

// =========================================================================
// Test 12: Regressions — SHA256SUMS.txt asset priority, nested dir uninstall,
//          and RU/EN re-evaluation consistency
// =========================================================================
void Test12_RegressionsSha256PriorityNestedUninstallAndLangSwitch() {
    std::cout << "[Test 12] Regressions: exact SHA256SUMS.txt priority, nested dir uninstall, RU/EN re-eval...\n";

    // 1. Exact SHA256SUMS.txt must win over earlier asset containing substring "sha256"
    const char* ghJson = R"([
        {
            "tag_name": "v1.2.0",
            "draft": false,
            "prerelease": false,
            "html_url": "https://github.com/druidqwerty/DirtTownModEconomy/releases/tag/v1.2.0",
            "assets": [
                {
                    "name": "notes-sha256-info.txt",
                    "browser_download_url": "https://example.invalid/notes-sha256-info.txt"
                },
                {
                    "name": "DirtTownModEconomy-v1.2.0-win64.zip",
                    "browser_download_url": "https://example.invalid/mod.zip"
                },
                {
                    "name": "SHA256SUMS.txt",
                    "browser_download_url": "https://example.invalid/SHA256SUMS.txt"
                }
            ]
        }
    ])";
    GitHubReleaseInfo rel;
    std::string err;
    CHECK(ParseGitHubReleasesJson(ghJson, false, rel, err), "ParseGitHubReleasesJson succeeds");
    CHECK(rel.found && rel.sha256SumsUrl == "https://example.invalid/SHA256SUMS.txt",
          "Exact SHA256SUMS.txt overrides earlier *sha256* asset");

    // 2. Nested subdirectory cleanup on UninstallMod (both GameRootAndDir & NativeWorkshopMod)
    Sandbox sb("nested_uninst");
    // 2a. character_skins with nested subdirs + protected config
    WriteTextChecked(sb.gameDir / L"dxgi.dll", "SKINS_DXGI_character_skins_config.toml");
    WriteTextChecked(sb.gameDir / L"character_skins" / L"skins.toml", "version = \"1.0.0\"\n");
    WriteTextChecked(sb.gameDir / L"character_skins" / L"meshes" / L"helmets" / L"head_01.skin", "SKIN_BYTES");
    WriteTextChecked(sb.gameDir / L"character_skins" / L"textures" / L"hi_vis" / L"vest.png", "PNG_BYTES");
    WriteTextChecked(sb.gameDir / L"character_skins_config.toml", "selected_skin = \"site_foreman\"\n");

    // 2b. local g350d_pack with nested subdirs (no Workshop subscription)
    fs::path localG350 = sb.profileDir / L"mods" / L"dq_g350d_45";
    WriteTextChecked(localG350 / L"mod.toml", "format = 2\nid = \"dq_g350d_sw45\"\n");
    WriteTextChecked(localG350 / L"meshes" / L"wheels" / L"tire.mesh", "MESH_BYTES");
    WriteTextChecked(localG350 / L"audio" / L"horn" / L"dual.ogg", "OGG_BYTES");

    auto ctx = sb.MakeCtx();

    auto uSkins = UninstallMod(ctx, "character_skins");
    CHECK(uSkins.success && !uSkins.skipped, "UninstallMod(character_skins) succeeded");
    CHECK(!fs::exists(sb.gameDir / L"dxgi.dll"), "dxgi.dll removed");
    CHECK(!fs::exists(sb.gameDir / L"character_skins"),
          "Nested subdirs AND root character_skins/ completely removed");
    CHECK(fs::is_regular_file(sb.gameDir / L"character_skins_config.toml"),
          "Protected character_skins_config.toml preserved");

    auto uG350 = UninstallMod(ctx, "g350d_pack");
    CHECK(uG350.success && !uG350.skipped, "UninstallMod(g350d_pack) succeeded");
    CHECK(!fs::exists(localG350), "Nested subdirs AND root mods\\dq_g350d_45 completely removed");

    auto evG350After = EvaluateSingleMod(ctx, *ctx.catalog.FindById("g350d_pack"));
    CHECK(evG350After.status == ModStatusKind::NotSubscribed,
          "After uninstalling nested local g350d_pack, status cleanly returns NotSubscribed (not InstalledLocal)");

    // 3. Language switch re-evaluation produces clean RU vs EN labels without mixing
    std::vector<ModEvaluation> evalsRu, evalsEn;
    ctx.lang = Lang::Ru;
    EvaluateAllMods(ctx, evalsRu);
    ctx.lang = Lang::En;
    EvaluateAllMods(ctx, evalsEn);
    CHECK(!evalsRu.empty() && evalsRu.size() == evalsEn.size(), "RU and EN evaluation counts match");
    CHECK(evalsRu[0].workshopLabel != evalsEn[0].workshopLabel,
          "workshopLabel re-evaluates cleanly between RU and EN");

    ++g_passed;
}

} // namespace

int main() {
    std::cout << "=== DirtTownModInstaller Test Suite ===\n";
    Test01_VdfAcfAndPathInference();
    Test02_StrictAuthorAndAppFiltering();
    Test03_Sha256AndLfCrlfNormalization();
    Test04_StaleWorkshopCacheNoDowngrade();
    Test05_FullInstallThreeMods();
    Test06_UpdatePreservingProtectedConfigsAndSaveBackup();
    Test07_ForeignFileProtection();
    Test08_ByteExactRollbackAndCorruptGuard();
    Test09_NativeG350dManagedAndLocalDuplicateWarning();
    Test10_ZipExtractDeflateAndZipSlip();
    Test11_RealExeCliIntegration();
    Test12_RegressionsSha256PriorityNestedUninstallAndLangSwitch();

    std::cout << "\nSummary: " << g_passed << " suites passed, " << g_failed << " failures.\n";
    return (g_failed == 0) ? 0 : 1;
}
