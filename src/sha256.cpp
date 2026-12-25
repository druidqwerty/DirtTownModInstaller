#include "sha256.h"
#include "util.h"

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdio>
#include <vector>

#include <windows.h>
#include <bcrypt.h>

namespace dtinst {

namespace {

class BCryptSha256 {
public:
    bool Init(std::string& err) {
        NTSTATUS st = BCryptOpenAlgorithmProvider(&alg_, BCRYPT_SHA256_ALGORITHM, nullptr, 0);
        if (st < 0) {
            err = "BCryptOpenAlgorithmProvider(SHA256) failed";
            return false;
        }
        DWORD objLen = 0;
        DWORD resLen = 0;
        st = BCryptGetProperty(alg_, BCRYPT_OBJECT_LENGTH, reinterpret_cast<PUCHAR>(&objLen),
                               sizeof(objLen), &resLen, 0);
        if (st < 0 || objLen == 0) {
            err = "BCryptGetProperty(OBJECT_LENGTH) failed";
            return false;
        }
        objBuf_.resize(objLen);
        st = BCryptCreateHash(alg_, &hash_, objBuf_.data(), objLen, nullptr, 0, 0);
        if (st < 0) {
            err = "BCryptCreateHash failed";
            return false;
        }
        return true;
    }

    bool Update(const std::uint8_t* data, std::size_t len, std::string& err) {
        if (len == 0) return true;
        std::size_t off = 0;
        while (off < len) {
            ULONG chunk = static_cast<ULONG>(std::min<std::size_t>(len - off, 16 * 1024 * 1024));
            NTSTATUS st = BCryptHashData(hash_, const_cast<PUCHAR>(data + off), chunk, 0);
            if (st < 0) {
                err = "BCryptHashData failed";
                return false;
            }
            off += chunk;
        }
        return true;
    }

    bool Finalize(std::string& outHex, std::string& err) {
        std::array<std::uint8_t, 32> digest{};
        NTSTATUS st = BCryptFinishHash(hash_, digest.data(), static_cast<ULONG>(digest.size()), 0);
        if (st < 0) {
            err = "BCryptFinishHash failed";
            return false;
        }
        static constexpr char kHex[] = "0123456789abcdef";
        outHex.resize(64);
        for (std::size_t i = 0; i < 32; ++i) {
            outHex[i * 2] = kHex[(digest[i] >> 4) & 0xF];
            outHex[i * 2 + 1] = kHex[digest[i] & 0xF];
        }
        return true;
    }

    ~BCryptSha256() {
        if (hash_) BCryptDestroyHash(hash_);
        if (alg_) BCryptCloseAlgorithmProvider(alg_, 0);
    }

private:
    BCRYPT_ALG_HANDLE alg_ = nullptr;
    BCRYPT_HASH_HANDLE hash_ = nullptr;
    std::vector<std::uint8_t> objBuf_;
};

bool IsHex64(std::string_view s) {
    if (s.size() != 64) return false;
    for (char c : s) {
        if (!std::isxdigit(static_cast<unsigned char>(c))) return false;
    }
    return true;
}

} // namespace

std::string Sha256Buffer(const std::uint8_t* data, std::size_t len) {
    BCryptSha256 hasher;
    std::string err;
    std::string hex;
    if (!hasher.Init(err)) return {};
    if (!hasher.Update(data, len, err)) return {};
    if (!hasher.Finalize(hex, err)) return {};
    return hex;
}

std::string Sha256String(std::string_view text) {
    return Sha256Buffer(reinterpret_cast<const std::uint8_t*>(text.data()), text.size());
}

bool Sha256File(const std::filesystem::path& path, std::string& outHex, std::string& err) {
    outHex.clear();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        err = "Cannot open file for SHA-256: " + WideToUtf8(path.wstring());
        return false;
    }

    BCryptSha256 hasher;
    if (!hasher.Init(err)) {
        CloseHandle(h);
        return false;
    }

    std::vector<std::uint8_t> buf(256 * 1024);
    for (;;) {
        DWORD got = 0;
        if (!ReadFile(h, buf.data(), static_cast<DWORD>(buf.size()), &got, nullptr)) {
            CloseHandle(h);
            err = "Read error during SHA-256: " + WideToUtf8(path.wstring());
            return false;
        }
        if (got == 0) break;
        if (!hasher.Update(buf.data(), got, err)) {
            CloseHandle(h);
            return false;
        }
    }
    CloseHandle(h);
    return hasher.Finalize(outHex, err);
}

bool Sha256FileNormalizedLf(const std::filesystem::path& path, std::string& outHex, std::string& err) {
    outHex.clear();
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL | FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        err = "Cannot open file for normalized SHA-256: " + WideToUtf8(path.wstring());
        return false;
    }

    BCryptSha256 hasher;
    if (!hasher.Init(err)) {
        CloseHandle(h);
        return false;
    }

    std::vector<std::uint8_t> buf(256 * 1024);
    std::vector<std::uint8_t> norm;
    norm.reserve(256 * 1024);
    bool prevWasCr = false;

    for (;;) {
        DWORD got = 0;
        if (!ReadFile(h, buf.data(), static_cast<DWORD>(buf.size()), &got, nullptr)) {
            CloseHandle(h);
            err = "Read error during normalized SHA-256: " + WideToUtf8(path.wstring());
            return false;
        }
        if (got == 0) break;
        norm.clear();
        for (DWORD i = 0; i < got; ++i) {
            std::uint8_t b = buf[i];
            if (prevWasCr) {
                prevWasCr = false;
                if (b == '\n') {
                    norm.push_back('\n');
                    continue;
                }
                // Standalone CR -> normalize to LF
                norm.push_back('\n');
            }
            if (b == '\r') {
                prevWasCr = true;
            } else {
                norm.push_back(b);
            }
        }
        if (!norm.empty() && !hasher.Update(norm.data(), norm.size(), err)) {
            CloseHandle(h);
            return false;
        }
    }
    CloseHandle(h);

    if (prevWasCr) {
        std::uint8_t lf = '\n';
        if (!hasher.Update(&lf, 1, err)) return false;
    }
    return hasher.Finalize(outHex, err);
}

std::map<std::string, std::string> ParseSha256Sums(std::string_view text) {
    std::map<std::string, std::string> result;
    // Strip UTF-8 BOM if present
    if (text.size() >= 3 && static_cast<unsigned char>(text[0]) == 0xEF &&
        static_cast<unsigned char>(text[1]) == 0xBB && static_cast<unsigned char>(text[2]) == 0xBF) {
        text.remove_prefix(3);
    }

    std::size_t pos = 0;
    while (pos < text.size()) {
        std::size_t nl = text.find('\n', pos);
        std::string_view line = (nl == std::string_view::npos) ? text.substr(pos) : text.substr(pos, nl - pos);
        pos = (nl == std::string_view::npos) ? text.size() : nl + 1;

        std::string trimmed = Trim(line);
        if (trimmed.empty() || trimmed[0] == '#') continue;

        // Format: <64-hex>  <filename> or <64-hex> *<filename>
        std::size_t sp = trimmed.find_first_of(" \t");
        if (sp == std::string::npos) continue;
        std::string hash = ToLowerAscii(trimmed.substr(0, sp));
        if (!IsHex64(hash)) continue;

        std::string rest = Trim(trimmed.substr(sp + 1));
        if (!rest.empty() && rest[0] == '*') {
            rest.erase(0, 1);
            rest = Trim(rest);
        }
        if (rest.empty()) continue;

        std::string key = NormalizeRelKey(rest);
        result[key] = hash;
        // Also index lowercase filename-only if path is flat
        result[ToLowerAscii(key)] = hash;
    }
    return result;
}

} // namespace dtinst
