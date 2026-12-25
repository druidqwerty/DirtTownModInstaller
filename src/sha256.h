#pragma once

#include <cstdint>
#include <filesystem>
#include <map>
#include <string>
#include <string_view>

namespace dtinst {

std::string Sha256Buffer(const std::uint8_t* data, std::size_t len);
std::string Sha256String(std::string_view text);

bool Sha256File(const std::filesystem::path& path, std::string& outHex, std::string& err);
bool Sha256FileNormalizedLf(const std::filesystem::path& path, std::string& outHex, std::string& err);

// Parses SHA256SUMS.txt into normalized relative path -> lowercase 64-hex hash.
std::map<std::string, std::string> ParseSha256Sums(std::string_view text);

} // namespace dtinst
