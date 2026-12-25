#include "zip.h"
#include "util.h"

#include <algorithm>
#include <array>
#include <cstring>
#include <limits>

namespace dtinst {

namespace fs = std::filesystem;

namespace {

std::uint16_t ReadU16(const std::uint8_t* p) {
    return static_cast<std::uint16_t>(p[0]) | (static_cast<std::uint16_t>(p[1]) << 8);
}

std::uint32_t ReadU32(const std::uint8_t* p) {
    return static_cast<std::uint32_t>(p[0]) |
           (static_cast<std::uint32_t>(p[1]) << 8) |
           (static_cast<std::uint32_t>(p[2]) << 16) |
           (static_cast<std::uint32_t>(p[3]) << 24);
}

std::uint64_t ReadU64(const std::uint8_t* p) {
    return static_cast<std::uint64_t>(ReadU32(p)) |
           (static_cast<std::uint64_t>(ReadU32(p + 4)) << 32);
}

void WriteU16(std::vector<std::uint8_t>& out, std::uint16_t v) {
    out.push_back(static_cast<std::uint8_t>(v & 0xFF));
    out.push_back(static_cast<std::uint8_t>((v >> 8) & 0xFF));
}

void WriteU32(std::vector<std::uint8_t>& out, std::uint32_t v) {
    out.push_back(static_cast<std::uint8_t>(v & 0xFF));
    out.push_back(static_cast<std::uint8_t>((v >> 8) & 0xFF));
    out.push_back(static_cast<std::uint8_t>((v >> 16) & 0xFF));
    out.push_back(static_cast<std::uint8_t>((v >> 24) & 0xFF));
}

// =========================================================================
// RFC 1951 Deflate (Inflate) decoder — pure C++20, zero external deps.
// =========================================================================

struct HuffmanTable {
    static constexpr int kMaxBits = 15;
    std::array<int, kMaxBits + 1> count{};
    std::vector<std::uint16_t> symbols;
    int maxLen = 0;

    bool Build(const std::uint8_t* lengths, int numSymbols, std::string& err) {
        count.fill(0);
        maxLen = 0;
        for (int i = 0; i < numSymbols; ++i) {
            if (lengths[i] > kMaxBits) {
                err = "Huffman code length > 15";
                return false;
            }
            if (lengths[i] > 0) {
                count[lengths[i]]++;
                if (lengths[i] > maxLen) maxLen = lengths[i];
            }
        }
        if (maxLen == 0) {
            symbols.clear();
            return true;
        }
        int left = 1;
        for (int len = 1; len <= kMaxBits; ++len) {
            left <<= 1;
            left -= count[len];
            if (left < 0) {
                err = "Over-subscribed Huffman tree";
                return false;
            }
        }
        std::array<int, kMaxBits + 1> offsets{};
        int total = 0;
        for (int len = 1; len <= kMaxBits; ++len) {
            offsets[len] = total;
            total += count[len];
        }
        symbols.assign(static_cast<std::size_t>(total), 0);
        for (int sym = 0; sym < numSymbols; ++sym) {
            int len = lengths[sym];
            if (len != 0) {
                symbols[static_cast<std::size_t>(offsets[len]++)] = static_cast<std::uint16_t>(sym);
            }
        }
        return true;
    }
};

class BitReader {
public:
    BitReader(const std::uint8_t* data, std::size_t size) : data_(data), size_(size) {}

    bool ReadBits(int n, std::uint32_t& out) {
        if (n == 0) {
            out = 0;
            return true;
        }
        while (bitCount_ < n) {
            if (pos_ >= size_) return false;
            bitBuf_ |= static_cast<std::uint64_t>(data_[pos_++]) << bitCount_;
            bitCount_ += 8;
        }
        out = static_cast<std::uint32_t>(bitBuf_ & ((1ULL << n) - 1ULL));
        bitBuf_ >>= n;
        bitCount_ -= n;
        return true;
    }

    void AlignToByte() {
        int drop = bitCount_ & 7;
        bitBuf_ >>= drop;
        bitCount_ -= drop;
    }

    bool ReadAlignedBytes(std::uint8_t* dst, std::size_t n) {
        AlignToByte();
        while (n > 0 && bitCount_ >= 8) {
            *dst++ = static_cast<std::uint8_t>(bitBuf_ & 0xFF);
            bitBuf_ >>= 8;
            bitCount_ -= 8;
            --n;
        }
        if (pos_ + n > size_) return false;
        if (n > 0) {
            std::memcpy(dst, data_ + pos_, n);
            pos_ += n;
        }
        return true;
    }

    bool DecodeSymbol(const HuffmanTable& tbl, int& symOut) {
        int code = 0;
        int first = 0;
        int index = 0;
        for (int len = 1; len <= tbl.maxLen; ++len) {
            std::uint32_t bit = 0;
            if (!ReadBits(1, bit)) return false;
            code = (code << 1) | static_cast<int>(bit);
            int cnt = tbl.count[len];
            if (code - cnt < first) {
                symOut = tbl.symbols[static_cast<std::size_t>(index + (code - first))];
                return true;
            }
            index += cnt;
            first = (first + cnt) << 1;
        }
        return false;
    }

private:
    const std::uint8_t* data_ = nullptr;
    std::size_t size_ = 0;
    std::size_t pos_ = 0;
    std::uint64_t bitBuf_ = 0;
    int bitCount_ = 0;
};

bool InflateRaw(const std::uint8_t* src,
                std::size_t srcLen,
                std::size_t maxOutBytes,
                std::vector<std::uint8_t>& out,
                std::string& err) {
    static constexpr std::uint16_t kLenBase[29] = {
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
    };
    static constexpr std::uint8_t kLenExtra[29] = {
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
    };
    static constexpr std::uint16_t kDistBase[30] = {
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
        257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577
    };
    static constexpr std::uint8_t kDistExtra[30] = {
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
    };
    static constexpr std::uint8_t kCodeLenOrder[19] = {
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
    };

    out.clear();
    BitReader br(src, srcLen);

    bool finalBlock = false;
    while (!finalBlock) {
        std::uint32_t bfinal = 0;
        std::uint32_t btype = 0;
        if (!br.ReadBits(1, bfinal) || !br.ReadBits(2, btype)) {
            err = "Truncated deflate block header";
            return false;
        }
        finalBlock = (bfinal != 0);

        if (btype == 0) {
            std::uint8_t hdr[4]{};
            if (!br.ReadAlignedBytes(hdr, 4)) {
                err = "Truncated stored deflate block header";
                return false;
            }
            std::uint16_t len = ReadU16(hdr);
            std::uint16_t nlen = ReadU16(hdr + 2);
            if (static_cast<std::uint16_t>(len ^ 0xFFFF) != nlen) {
                err = "Corrupted stored deflate block length";
                return false;
            }
            if (out.size() + len > maxOutBytes) {
                err = "Inflated size exceeds safety limit";
                return false;
            }
            std::size_t oldSz = out.size();
            out.resize(oldSz + len);
            if (len > 0 && !br.ReadAlignedBytes(out.data() + oldSz, len)) {
                err = "Truncated stored deflate block data";
                return false;
            }
        } else if (btype == 1 || btype == 2) {
            HuffmanTable litLenTbl;
            HuffmanTable distTbl;

            if (btype == 1) {
                std::uint8_t ll[288];
                for (int i = 0; i <= 143; ++i) ll[i] = 8;
                for (int i = 144; i <= 255; ++i) ll[i] = 9;
                for (int i = 256; i <= 279; ++i) ll[i] = 7;
                for (int i = 280; i <= 287; ++i) ll[i] = 8;
                std::uint8_t dl[32];
                for (int i = 0; i < 32; ++i) dl[i] = 5;
                if (!litLenTbl.Build(ll, 288, err) || !distTbl.Build(dl, 32, err)) return false;
            } else {
                std::uint32_t hlit = 0, hdist = 0, hclen = 0;
                if (!br.ReadBits(5, hlit) || !br.ReadBits(5, hdist) || !br.ReadBits(4, hclen)) {
                    err = "Truncated dynamic Huffman header";
                    return false;
                }
                int numLit = static_cast<int>(hlit) + 257;
                int numDist = static_cast<int>(hdist) + 1;
                int numCodeLen = static_cast<int>(hclen) + 4;
                if (numLit > 286 || numDist > 30) {
                    err = "Invalid HLIT/HDIST in dynamic Huffman header";
                    return false;
                }

                std::uint8_t codeLens[19]{};
                for (int i = 0; i < numCodeLen; ++i) {
                    std::uint32_t cl = 0;
                    if (!br.ReadBits(3, cl)) {
                        err = "Truncated code-length table";
                        return false;
                    }
                    codeLens[kCodeLenOrder[i]] = static_cast<std::uint8_t>(cl);
                }
                HuffmanTable clTbl;
                if (!clTbl.Build(codeLens, 19, err)) return false;

                std::vector<std::uint8_t> allLens(static_cast<std::size_t>(numLit + numDist), 0);
                int idx = 0;
                while (idx < numLit + numDist) {
                    int sym = 0;
                    if (!br.DecodeSymbol(clTbl, sym)) {
                        err = "Invalid code-length symbol";
                        return false;
                    }
                    if (sym < 16) {
                        allLens[static_cast<std::size_t>(idx++)] = static_cast<std::uint8_t>(sym);
                    } else if (sym == 16) {
                        if (idx == 0) {
                            err = "Repeat code 16 with no previous length";
                            return false;
                        }
                        std::uint32_t extra = 0;
                        if (!br.ReadBits(2, extra)) {
                            err = "Truncated repeat-16 bits";
                            return false;
                        }
                        int rep = 3 + static_cast<int>(extra);
                        std::uint8_t prev = allLens[static_cast<std::size_t>(idx - 1)];
                        if (idx + rep > numLit + numDist) {
                            err = "Code-length overflow on sym 16";
                            return false;
                        }
                        for (int r = 0; r < rep; ++r) allLens[static_cast<std::size_t>(idx++)] = prev;
                    } else if (sym == 17) {
                        std::uint32_t extra = 0;
                        if (!br.ReadBits(3, extra)) {
                            err = "Truncated repeat-17 bits";
                            return false;
                        }
                        int rep = 3 + static_cast<int>(extra);
                        if (idx + rep > numLit + numDist) {
                            err = "Code-length overflow on sym 17";
                            return false;
                        }
                        idx += rep;
                    } else if (sym == 18) {
                        std::uint32_t extra = 0;
                        if (!br.ReadBits(7, extra)) {
                            err = "Truncated repeat-18 bits";
                            return false;
                        }
                        int rep = 11 + static_cast<int>(extra);
                        if (idx + rep > numLit + numDist) {
                            err = "Code-length overflow on sym 18";
                            return false;
                        }
                        idx += rep;
                    } else {
                        err = "Unexpected code-length symbol";
                        return false;
                    }
                }

                if (allLens[256] == 0) {
                    err = "Missing end-of-block symbol (256) in dynamic Huffman tree";
                    return false;
                }
                if (!litLenTbl.Build(allLens.data(), numLit, err)) return false;
                if (!distTbl.Build(allLens.data() + numLit, numDist, err)) return false;
            }

            for (;;) {
                int sym = 0;
                if (!br.DecodeSymbol(litLenTbl, sym)) {
                    err = "Failed to decode literal/length symbol";
                    return false;
                }
                if (sym < 256) {
                    if (out.size() + 1 > maxOutBytes) {
                        err = "Inflated size exceeds safety limit";
                        return false;
                    }
                    out.push_back(static_cast<std::uint8_t>(sym));
                } else if (sym == 256) {
                    break;
                } else if (sym <= 285) {
                    int li = sym - 257;
                    std::uint32_t extraLen = 0;
                    if (kLenExtra[li] > 0 && !br.ReadBits(kLenExtra[li], extraLen)) {
                        err = "Truncated length extra bits";
                        return false;
                    }
                    std::size_t matchLen = static_cast<std::size_t>(kLenBase[li] + extraLen);

                    int dsym = 0;
                    if (!br.DecodeSymbol(distTbl, dsym) || dsym >= 30) {
                        err = "Invalid distance symbol";
                        return false;
                    }
                    std::uint32_t extraDist = 0;
                    if (kDistExtra[dsym] > 0 && !br.ReadBits(kDistExtra[dsym], extraDist)) {
                        err = "Truncated distance extra bits";
                        return false;
                    }
                    std::size_t dist = static_cast<std::size_t>(kDistBase[dsym] + extraDist);
                    if (dist == 0 || dist > out.size()) {
                        err = "Back-reference distance out of range";
                        return false;
                    }
                    if (out.size() + matchLen > maxOutBytes) {
                        err = "Inflated size exceeds safety limit";
                        return false;
                    }
                    std::size_t copyPos = out.size() - dist;
                    out.reserve(out.size() + matchLen);
                    for (std::size_t k = 0; k < matchLen; ++k) {
                        out.push_back(out[copyPos + k]);
                    }
                } else {
                    err = "Reserved literal/length symbol (>285)";
                    return false;
                }
            }
        } else {
            err = "Reserved deflate block type (3)";
            return false;
        }
    }
    return true;
}

} // namespace

std::uint32_t ComputeCrc32(const std::uint8_t* data, std::size_t len) {
    static const std::array<std::uint32_t, 256> kTable = []() {
        std::array<std::uint32_t, 256> t{};
        for (std::uint32_t i = 0; i < 256; ++i) {
            std::uint32_t c = i;
            for (int k = 0; k < 8; ++k) {
                c = (c & 1) ? (0xEDB88320U ^ (c >> 1)) : (c >> 1);
            }
            t[i] = c;
        }
        return t;
    }();
    std::uint32_t crc = 0xFFFFFFFFU;
    for (std::size_t i = 0; i < len; ++i) {
        crc = kTable[(crc ^ data[i]) & 0xFFU] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFFU;
}

bool ExtractZipArchive(const fs::path& zipPath,
                       const fs::path& destDir,
                       const ZipExtractOptions& opts,
                       ZipExtractResult& out,
                       std::string& err) {
    out = ZipExtractResult{};
    std::vector<std::uint8_t> buf;
    if (!ReadFileBytes(zipPath, buf, err)) return false;

    if (buf.size() < 22) {
        err = "ZIP archive is too small";
        return false;
    }

    // Locate End of Central Directory (EOCD) record signature 0x06054b50
    const std::size_t maxComment = 65535;
    const std::size_t searchStart = (buf.size() > 22 + maxComment) ? (buf.size() - 22 - maxComment) : 0;
    std::size_t eocdPos = std::string::npos;
    for (std::size_t p = buf.size() - 22;; --p) {
        if (ReadU32(buf.data() + p) == 0x06054b50U) {
            std::uint16_t commentLen = ReadU16(buf.data() + p + 20);
            if (p + 22 + commentLen == buf.size()) {
                eocdPos = p;
                break;
            }
        }
        if (p == searchStart) break;
    }
    if (eocdPos == std::string::npos) {
        err = "ZIP EOCD signature not found";
        return false;
    }

    std::uint64_t cdCount = ReadU16(buf.data() + eocdPos + 10);
    std::uint64_t cdSize = ReadU32(buf.data() + eocdPos + 12);
    std::uint64_t cdOffset = ReadU32(buf.data() + eocdPos + 16);

    // Check ZIP64 EOCD locator (20 bytes before EOCD)
    if (eocdPos >= 20 && ReadU32(buf.data() + eocdPos - 20) == 0x07064b50U) {
        std::uint64_t z64Off = ReadU64(buf.data() + eocdPos - 12);
        if (z64Off + 56 <= buf.size() && ReadU32(buf.data() + z64Off) == 0x06064b50U) {
            cdCount = ReadU64(buf.data() + z64Off + 32);
            cdSize = ReadU64(buf.data() + z64Off + 40);
            cdOffset = ReadU64(buf.data() + z64Off + 48);
        }
    }

    if (cdCount > opts.maxEntries) {
        err = "ZIP entry count exceeds safety limit (" + std::to_string(cdCount) + ")";
        return false;
    }
    if (cdOffset > buf.size() || cdSize > buf.size() - cdOffset) {
        err = "ZIP central directory out of bounds";
        return false;
    }

    std::error_code ec;
    fs::create_directories(destDir, ec);
    if (ec) {
        err = "Cannot create extraction destination directory: " + ec.message();
        return false;
    }

    std::size_t pos = static_cast<std::size_t>(cdOffset);
    const std::size_t cdEnd = static_cast<std::size_t>(cdOffset + cdSize);

    for (std::uint64_t i = 0; i < cdCount; ++i) {
        if (pos + 46 > cdEnd || ReadU32(buf.data() + pos) != 0x02014b50U) {
            err = "Invalid ZIP central directory entry at index " + std::to_string(i);
            return false;
        }
        std::uint16_t flags = ReadU16(buf.data() + pos + 8);
        std::uint16_t method = ReadU16(buf.data() + pos + 10);
        std::uint32_t expectedCrc = ReadU32(buf.data() + pos + 16);
        std::uint64_t compSize = ReadU32(buf.data() + pos + 20);
        std::uint64_t uncompSize = ReadU32(buf.data() + pos + 24);
        std::uint16_t nameLen = ReadU16(buf.data() + pos + 28);
        std::uint16_t extraLen = ReadU16(buf.data() + pos + 30);
        std::uint16_t commentLen = ReadU16(buf.data() + pos + 32);
        std::uint64_t localOff = ReadU32(buf.data() + pos + 42);

        if (pos + 46 + nameLen + extraLen + commentLen > cdEnd) {
            err = "Truncated ZIP central directory entry";
            return false;
        }
        if ((flags & 0x1U) != 0) {
            err = "Encrypted ZIP archives are not supported";
            return false;
        }

        std::string rawName(reinterpret_cast<const char*>(buf.data() + pos + 46), nameLen);
        const std::uint8_t* extraPtr = buf.data() + pos + 46 + nameLen;

        // Parse ZIP64 extra field (header ID 0x0001) if needed
        if (compSize == 0xFFFFFFFFU || uncompSize == 0xFFFFFFFFU || localOff == 0xFFFFFFFFU) {
            std::size_t epos = 0;
            while (epos + 4 <= extraLen) {
                std::uint16_t hid = ReadU16(extraPtr + epos);
                std::uint16_t dsz = ReadU16(extraPtr + epos + 2);
                epos += 4;
                if (epos + dsz > extraLen) break;
                if (hid == 0x0001) {
                    std::size_t foff = 0;
                    if (uncompSize == 0xFFFFFFFFU && foff + 8 <= dsz) {
                        uncompSize = ReadU64(extraPtr + epos + foff);
                        foff += 8;
                    }
                    if (compSize == 0xFFFFFFFFU && foff + 8 <= dsz) {
                        compSize = ReadU64(extraPtr + epos + foff);
                        foff += 8;
                    }
                    if (localOff == 0xFFFFFFFFU && foff + 8 <= dsz) {
                        localOff = ReadU64(extraPtr + epos + foff);
                        foff += 8;
                    }
                    break;
                }
                epos += dsz;
            }
        }

        pos += 46 + nameLen + extraLen + commentLen;

        bool isDir = (!rawName.empty() && (rawName.back() == '/' || rawName.back() == '\\'));
        std::string checkName = rawName;
        while (!checkName.empty() && (checkName.back() == '/' || checkName.back() == '\\')) {
            checkName.pop_back();
        }
        if (checkName.empty()) {
            if (isDir) continue;
            err = "Empty entry name in ZIP";
            return false;
        }

        std::string safeRel;
        if (!IsSafeRelativePath(checkName, safeRel)) {
            err = "Blocked unsafe path in ZIP (Zip Slip protection): " + rawName;
            return false;
        }

        fs::path targetPath = destDir / fs::path(Utf8ToWide(safeRel));
        if (!PathStartsWithDir(targetPath, destDir)) {
            err = "Blocked path escaping destination directory: " + rawName;
            return false;
        }

        if (isDir) {
            fs::create_directories(targetPath, ec);
            if (ec) {
                err = "Cannot create directory " + safeRel + ": " + ec.message();
                return false;
            }
            continue;
        }

        if (uncompSize > opts.maxTotalBytes || out.totalBytes + uncompSize > opts.maxTotalBytes) {
            err = "ZIP archive exceeds maximum uncompressed size limit";
            return false;
        }

        // Read local file header
        if (localOff + 30 > buf.size() || ReadU32(buf.data() + localOff) != 0x04034b50U) {
            err = "Invalid ZIP local file header for " + safeRel;
            return false;
        }
        std::uint16_t lfhNameLen = ReadU16(buf.data() + localOff + 26);
        std::uint16_t lfhExtraLen = ReadU16(buf.data() + localOff + 28);
        std::uint64_t dataOff = localOff + 30 + lfhNameLen + lfhExtraLen;
        if (dataOff > buf.size() || compSize > buf.size() - dataOff) {
            err = "Truncated ZIP file payload for " + safeRel;
            return false;
        }

        const std::uint8_t* payload = buf.data() + dataOff;
        std::vector<std::uint8_t> extracted;

        if (method == 0) {
            if (compSize != uncompSize) {
                err = "Stored ZIP entry size mismatch for " + safeRel;
                return false;
            }
            extracted.assign(payload, payload + compSize);
        } else if (method == 8) {
            std::size_t budget = static_cast<std::size_t>(
                std::min<std::uint64_t>(opts.maxTotalBytes - out.totalBytes, uncompSize + 1024));
            if (!InflateRaw(payload, static_cast<std::size_t>(compSize), budget, extracted, err)) {
                err = "Deflate error in " + safeRel + ": " + err;
                return false;
            }
            if (extracted.size() != uncompSize) {
                err = "Uncompressed size mismatch for " + safeRel;
                return false;
            }
        } else {
            err = "Unsupported ZIP compression method " + std::to_string(method) + " for " + safeRel;
            return false;
        }

        std::uint32_t actualCrc = ComputeCrc32(extracted.data(), extracted.size());
        if (actualCrc != expectedCrc) {
            err = "CRC32 checksum mismatch for " + safeRel;
            return false;
        }

        if (!AtomicWriteBytes(targetPath, extracted.data(), extracted.size(), err)) {
            return false;
        }

        out.totalBytes += extracted.size();
        out.extractedRelPaths.push_back(safeRel);
    }

    return true;
}

bool CreateStoredZip(const fs::path& zipPath,
                     const std::vector<std::pair<std::string, std::vector<std::uint8_t>>>& entries,
                     std::string& err) {
    std::vector<std::uint8_t> archive;
    std::vector<std::uint8_t> centralDir;

    for (const auto& [name, data] : entries) {
        const std::uint32_t localOff = static_cast<std::uint32_t>(archive.size());
        const std::uint32_t crc = ComputeCrc32(data.data(), data.size());
        const std::uint32_t sz = static_cast<std::uint32_t>(data.size());
        const std::uint16_t nameLen = static_cast<std::uint16_t>(name.size());

        // Local file header
        WriteU32(archive, 0x04034b50U);
        WriteU16(archive, 20);      // version needed
        WriteU16(archive, 0x0800);  // UTF-8 flag
        WriteU16(archive, 0);       // method = stored
        WriteU16(archive, 0);       // mod time
        WriteU16(archive, 0);       // mod date
        WriteU32(archive, crc);
        WriteU32(archive, sz);
        WriteU32(archive, sz);
        WriteU16(archive, nameLen);
        WriteU16(archive, 0);       // extra len
        archive.insert(archive.end(), name.begin(), name.end());
        archive.insert(archive.end(), data.begin(), data.end());

        // Central directory entry
        WriteU32(centralDir, 0x02014b50U);
        WriteU16(centralDir, 20);   // version made by
        WriteU16(centralDir, 20);   // version needed
        WriteU16(centralDir, 0x0800);
        WriteU16(centralDir, 0);    // stored
        WriteU16(centralDir, 0);
        WriteU16(centralDir, 0);
        WriteU32(centralDir, crc);
        WriteU32(centralDir, sz);
        WriteU32(centralDir, sz);
        WriteU16(centralDir, nameLen);
        WriteU16(centralDir, 0);
        WriteU16(centralDir, 0);
        WriteU16(centralDir, 0);
        WriteU16(centralDir, 0);
        WriteU32(centralDir, 0);
        WriteU32(centralDir, localOff);
        centralDir.insert(centralDir.end(), name.begin(), name.end());
    }

    const std::uint32_t cdOff = static_cast<std::uint32_t>(archive.size());
    const std::uint32_t cdSz = static_cast<std::uint32_t>(centralDir.size());
    archive.insert(archive.end(), centralDir.begin(), centralDir.end());

    // EOCD
    WriteU32(archive, 0x06054b50U);
    WriteU16(archive, 0);
    WriteU16(archive, 0);
    WriteU16(archive, static_cast<std::uint16_t>(entries.size()));
    WriteU16(archive, static_cast<std::uint16_t>(entries.size()));
    WriteU32(archive, cdSz);
    WriteU32(archive, cdOff);
    WriteU16(archive, 0);

    return AtomicWriteBytes(zipPath, archive.data(), archive.size(), err);
}

} // namespace dtinst
