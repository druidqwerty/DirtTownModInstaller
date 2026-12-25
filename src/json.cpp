#include "json.h"

#include <cctype>
#include <charconv>
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace dtinst {

const JsonValue* JsonValue::Find(std::string_view key) const {
    if (type_ != Type::Object) return nullptr;
    for (const auto& [k, v] : objVal_) {
        if (k == key) return &v;
    }
    return nullptr;
}

JsonValue* JsonValue::FindMut(std::string_view key) {
    if (type_ != Type::Object) return nullptr;
    for (auto& [k, v] : objVal_) {
        if (k == key) return &v;
    }
    return nullptr;
}

void JsonValue::Set(std::string key, JsonValue val) {
    if (type_ != Type::Object) {
        type_ = Type::Object;
        objVal_.clear();
    }
    for (auto& [k, v] : objVal_) {
        if (k == key) {
            v = std::move(val);
            return;
        }
    }
    objVal_.emplace_back(std::move(key), std::move(val));
}

void JsonValue::Push(JsonValue val) {
    if (type_ != Type::Array) {
        type_ = Type::Array;
        arrVal_.clear();
    }
    arrVal_.push_back(std::move(val));
}

std::string JsonValue::GetString(std::string_view key, std::string_view def) const {
    const auto* v = Find(key);
    return (v && v->IsString()) ? v->AsString() : std::string(def);
}

std::int64_t JsonValue::GetInt(std::string_view key, std::int64_t def) const {
    const auto* v = Find(key);
    return (v && v->IsNumber()) ? v->AsInt(def) : def;
}

bool JsonValue::GetBool(std::string_view key, bool def) const {
    const auto* v = Find(key);
    return (v && v->IsBool()) ? v->AsBool(def) : def;
}

namespace {

void AppendUtf8(std::string& out, std::uint32_t cp) {
    if (cp <= 0x7F) {
        out.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7FF) {
        out.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0xFFFF) {
        out.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0x10FFFF) {
        out.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
}

class JsonParser {
public:
    explicit JsonParser(std::string_view s) : s_(s) {
        if (s_.size() >= 3 && static_cast<unsigned char>(s_[0]) == 0xEF &&
            static_cast<unsigned char>(s_[1]) == 0xBB && static_cast<unsigned char>(s_[2]) == 0xBF) {
            pos_ = 3;
        }
    }

    bool Parse(JsonValue& out, std::string& err) {
        SkipWs();
        if (!ParseValue(out, 0, err)) return false;
        SkipWs();
        if (pos_ != s_.size()) {
            err = "Unexpected trailing characters in JSON at offset " + std::to_string(pos_);
            return false;
        }
        return true;
    }

private:
    void SkipWs() {
        while (pos_ < s_.size()) {
            char c = s_[pos_];
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') ++pos_;
            else break;
        }
    }

    bool ParseValue(JsonValue& out, int depth, std::string& err) {
        if (depth > 128) {
            err = "JSON nesting depth exceeded";
            return false;
        }
        SkipWs();
        if (pos_ >= s_.size()) {
            err = "Unexpected end of JSON input";
            return false;
        }
        char c = s_[pos_];
        if (c == '{') return ParseObject(out, depth + 1, err);
        if (c == '[') return ParseArray(out, depth + 1, err);
        if (c == '"') {
            std::string str;
            if (!ParseString(str, err)) return false;
            out = JsonValue(std::move(str));
            return true;
        }
        if (c == 't') return ParseLiteral("true", JsonValue(true), out, err);
        if (c == 'f') return ParseLiteral("false", JsonValue(false), out, err);
        if (c == 'n') return ParseLiteral("null", JsonValue(nullptr), out, err);
        if (c == '-' || std::isdigit(static_cast<unsigned char>(c))) {
            return ParseNumber(out, err);
        }
        err = std::string("Unexpected character '") + c + "' in JSON at offset " + std::to_string(pos_);
        return false;
    }

    bool ParseLiteral(std::string_view lit, JsonValue val, JsonValue& out, std::string& err) {
        if (s_.substr(pos_, lit.size()) != lit) {
            err = "Invalid JSON literal at offset " + std::to_string(pos_);
            return false;
        }
        pos_ += lit.size();
        out = std::move(val);
        return true;
    }

    bool ParseHex4(std::uint32_t& out) {
        if (pos_ + 4 > s_.size()) return false;
        std::uint32_t v = 0;
        for (int i = 0; i < 4; ++i) {
            char c = s_[pos_++];
            v <<= 4;
            if (c >= '0' && c <= '9') v |= static_cast<std::uint32_t>(c - '0');
            else if (c >= 'a' && c <= 'f') v |= static_cast<std::uint32_t>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') v |= static_cast<std::uint32_t>(c - 'A' + 10);
            else return false;
        }
        out = v;
        return true;
    }

    bool ParseString(std::string& out, std::string& err) {
        if (pos_ >= s_.size() || s_[pos_] != '"') {
            err = "Expected '\"' at offset " + std::to_string(pos_);
            return false;
        }
        ++pos_;
        out.clear();
        while (pos_ < s_.size()) {
            char c = s_[pos_++];
            if (c == '"') return true;
            if (static_cast<unsigned char>(c) < 0x20) {
                err = "Unescaped control char in JSON string";
                return false;
            }
            if (c == '\\') {
                if (pos_ >= s_.size()) {
                    err = "Unterminated escape in JSON string";
                    return false;
                }
                char esc = s_[pos_++];
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        std::uint32_t cp = 0;
                        if (!ParseHex4(cp)) {
                            err = "Invalid \\uXXXX escape in JSON";
                            return false;
                        }
                        if (cp >= 0xD800 && cp <= 0xDBFF) {
                            if (pos_ + 6 <= s_.size() && s_[pos_] == '\\' && s_[pos_ + 1] == 'u') {
                                pos_ += 2;
                                std::uint32_t low = 0;
                                if (!ParseHex4(low) || low < 0xDC00 || low > 0xDFFF) {
                                    err = "Invalid UTF-16 surrogate pair in JSON";
                                    return false;
                                }
                                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            }
                        }
                        AppendUtf8(out, cp);
                        break;
                    }
                    default:
                        err = "Unknown escape sequence in JSON string";
                        return false;
                }
            } else {
                out.push_back(c);
            }
        }
        err = "Unterminated JSON string";
        return false;
    }

    bool ParseNumber(JsonValue& out, std::string& err) {
        std::size_t start = pos_;
        if (s_[pos_] == '-') ++pos_;
        if (pos_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[pos_]))) {
            err = "Invalid JSON number at offset " + std::to_string(start);
            return false;
        }
        if (s_[pos_] == '0') {
            ++pos_;
        } else {
            while (pos_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[pos_]))) ++pos_;
        }
        bool isFloat = false;
        if (pos_ < s_.size() && s_[pos_] == '.') {
            isFloat = true;
            ++pos_;
            if (pos_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[pos_]))) {
                err = "Invalid decimal in JSON number";
                return false;
            }
            while (pos_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[pos_]))) ++pos_;
        }
        if (pos_ < s_.size() && (s_[pos_] == 'e' || s_[pos_] == 'E')) {
            isFloat = true;
            ++pos_;
            if (pos_ < s_.size() && (s_[pos_] == '+' || s_[pos_] == '-')) ++pos_;
            if (pos_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[pos_]))) {
                err = "Invalid exponent in JSON number";
                return false;
            }
            while (pos_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[pos_]))) ++pos_;
        }
        std::string_view tok = s_.substr(start, pos_ - start);
        if (!isFloat) {
            std::int64_t iv = 0;
            auto [ptr, ec] = std::from_chars(tok.data(), tok.data() + tok.size(), iv);
            if (ec == std::errc() && ptr == tok.data() + tok.size()) {
                out = JsonValue(iv);
                return true;
            }
        }
        std::string tmp(tok);
        char* endp = nullptr;
        double dv = std::strtod(tmp.c_str(), &endp);
        if (!endp || endp != tmp.c_str() + tmp.size() || !std::isfinite(dv)) {
            err = "Number out of range in JSON";
            return false;
        }
        out = JsonValue(dv);
        return true;
    }

    bool ParseArray(JsonValue& out, int depth, std::string& err) {
        ++pos_; // '['
        JsonValue::Array arr;
        SkipWs();
        if (pos_ < s_.size() && s_[pos_] == ']') {
            ++pos_;
            out = JsonValue(std::move(arr));
            return true;
        }
        for (;;) {
            JsonValue elem;
            if (!ParseValue(elem, depth, err)) return false;
            arr.push_back(std::move(elem));
            SkipWs();
            if (pos_ >= s_.size()) {
                err = "Unterminated JSON array";
                return false;
            }
            if (s_[pos_] == ']') {
                ++pos_;
                out = JsonValue(std::move(arr));
                return true;
            }
            if (s_[pos_] != ',') {
                err = "Expected ',' or ']' in JSON array";
                return false;
            }
            ++pos_;
        }
    }

    bool ParseObject(JsonValue& out, int depth, std::string& err) {
        ++pos_; // '{'
        JsonValue::Object obj;
        SkipWs();
        if (pos_ < s_.size() && s_[pos_] == '}') {
            ++pos_;
            out = JsonValue(std::move(obj));
            return true;
        }
        for (;;) {
            SkipWs();
            std::string key;
            if (!ParseString(key, err)) return false;
            SkipWs();
            if (pos_ >= s_.size() || s_[pos_] != ':') {
                err = "Expected ':' after JSON object key";
                return false;
            }
            ++pos_;
            JsonValue val;
            if (!ParseValue(val, depth, err)) return false;
            // Replace if duplicate key
            bool replaced = false;
            for (auto& [k, v] : obj) {
                if (k == key) {
                    v = std::move(val);
                    replaced = true;
                    break;
                }
            }
            if (!replaced) obj.emplace_back(std::move(key), std::move(val));
            SkipWs();
            if (pos_ >= s_.size()) {
                err = "Unterminated JSON object";
                return false;
            }
            if (s_[pos_] == '}') {
                ++pos_;
                out = JsonValue(std::move(obj));
                return true;
            }
            if (s_[pos_] != ',') {
                err = "Expected ',' or '}' in JSON object";
                return false;
            }
            ++pos_;
        }
    }

    std::string_view s_;
    std::size_t pos_ = 0;
};

void WriteEscapedString(std::string& out, std::string_view s) {
    out.push_back('"');
    for (unsigned char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned>(c));
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
                break;
        }
    }
    out.push_back('"');
}

void DumpImpl(const JsonValue& v, int indent, int level, std::string& out) {
    auto nlIndent = [&](int lvl) {
        if (indent > 0) {
            out.push_back('\n');
            out.append(static_cast<std::size_t>(lvl * indent), ' ');
        }
    };
    switch (v.GetType()) {
        case JsonValue::Type::Null:
            out += "null";
            break;
        case JsonValue::Type::Bool:
            out += v.AsBool() ? "true" : "false";
            break;
        case JsonValue::Type::Int:
            out += std::to_string(v.AsInt());
            break;
        case JsonValue::Type::Double: {
            char buf[64];
            std::snprintf(buf, sizeof(buf), "%.15g", v.AsDouble());
            out += buf;
            break;
        }
        case JsonValue::Type::String:
            WriteEscapedString(out, v.AsString());
            break;
        case JsonValue::Type::Array: {
            const auto& arr = v.AsArray();
            if (arr.empty()) {
                out += "[]";
                break;
            }
            out.push_back('[');
            for (std::size_t i = 0; i < arr.size(); ++i) {
                if (i > 0) out.push_back(',');
                nlIndent(level + 1);
                DumpImpl(arr[i], indent, level + 1, out);
            }
            nlIndent(level);
            out.push_back(']');
            break;
        }
        case JsonValue::Type::Object: {
            const auto& obj = v.AsObject();
            if (obj.empty()) {
                out += "{}";
                break;
            }
            out.push_back('{');
            for (std::size_t i = 0; i < obj.size(); ++i) {
                if (i > 0) out.push_back(',');
                nlIndent(level + 1);
                WriteEscapedString(out, obj[i].first);
                out += (indent > 0) ? ": " : ":";
                DumpImpl(obj[i].second, indent, level + 1, out);
            }
            nlIndent(level);
            out.push_back('}');
            break;
        }
    }
}

} // namespace

bool ParseJson(std::string_view input, JsonValue& out, std::string& err) {
    JsonParser parser(input);
    return parser.Parse(out, err);
}

std::string DumpJson(const JsonValue& val, int indent) {
    std::string out;
    DumpImpl(val, indent, 0, out);
    return out;
}

} // namespace dtinst
