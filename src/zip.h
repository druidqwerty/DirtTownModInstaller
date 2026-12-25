#pragma once

#include <cstdint>
#include <filesystem>
#include <string>
#include <utility>
#include <vector>

namespace dtinst {

struct ZipExtractOptions {
    std::uint64_t maxTotalBytes = 512ULL * 1024ULL * 1024ULL;
    std::size_t maxEntries = 4096;
};

struct ZipExtractResult {
    std::vector<std::string> extractedRelPaths;
    std::uint64_t totalBytes = 0;
};

std::uint32_t ComputeCrc32(const std::uint8_t* data, std::size_t len);

// Extracts a ZIP archive safely (supports Stored + Deflate, ZIP64, CRC32 check, anti-Zip-Slip, size/count caps).
bool ExtractZipArchive(const std::filesystem::path& zipPath,
                       const std::filesystem::path& destDir,
                       const ZipExtractOptions& opts,
                       ZipExtractResult& out,
                       std::string& err);

// Helper used by unit tests to create a valid Stored ZIP archive with exact raw entry names.
bool CreateStoredZip(const std::filesystem::path& zipPath,
                     const std::vector<std::pair<std::string, std::vector<std::uint8_t>>>& entries,
                     std::string& err);

} // namespace dtinst
