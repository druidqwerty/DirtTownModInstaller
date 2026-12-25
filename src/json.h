#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace dtinst {

class JsonValue {
public:
    enum class Type { Null, Bool, Int, Double, String, Array, Object };

    using Array = std::vector<JsonValue>;
    using Object = std::vector<std::pair<std::string, JsonValue>>;

    JsonValue() = default;
    JsonValue(std::nullptr_t) : type_(Type::Null) {}
    JsonValue(bool b) : type_(Type::Bool), boolVal_(b) {}
    JsonValue(std::int64_t i) : type_(Type::Int), intVal_(i) {}
    JsonValue(int i) : type_(Type::Int), intVal_(i) {}
    JsonValue(std::uint64_t u) : type_(Type::Int), intVal_(static_cast<std::int64_t>(u)) {}
    JsonValue(double d) : type_(Type::Double), doubleVal_(d) {}
    JsonValue(std::string s) : type_(Type::String), strVal_(std::move(s)) {}
    JsonValue(const char* s) : type_(Type::String), strVal_(s ? s : "") {}
    JsonValue(Array a) : type_(Type::Array), arrVal_(std::move(a)) {}
    JsonValue(Object o) : type_(Type::Object), objVal_(std::move(o)) {}

    static JsonValue MakeObject() { return JsonValue(Object{}); }
    static JsonValue MakeArray() { return JsonValue(Array{}); }

    Type GetType() const { return type_; }
    bool IsNull() const { return type_ == Type::Null; }
    bool IsBool() const { return type_ == Type::Bool; }
    bool IsInt() const { return type_ == Type::Int; }
    bool IsDouble() const { return type_ == Type::Double; }
    bool IsNumber() const { return type_ == Type::Int || type_ == Type::Double; }
    bool IsString() const { return type_ == Type::String; }
    bool IsArray() const { return type_ == Type::Array; }
    bool IsObject() const { return type_ == Type::Object; }

    bool AsBool(bool def = false) const { return type_ == Type::Bool ? boolVal_ : def; }
    std::int64_t AsInt(std::int64_t def = 0) const {
        if (type_ == Type::Int) return intVal_;
        if (type_ == Type::Double) return static_cast<std::int64_t>(doubleVal_);
        return def;
    }
    double AsDouble(double def = 0.0) const {
        if (type_ == Type::Double) return doubleVal_;
        if (type_ == Type::Int) return static_cast<double>(intVal_);
        return def;
    }
    const std::string& AsString() const {
        static const std::string kEmpty;
        return type_ == Type::String ? strVal_ : kEmpty;
    }
    std::string AsStringOr(std::string_view def) const {
        return type_ == Type::String ? strVal_ : std::string(def);
    }

    const Array& AsArray() const {
        static const Array kEmpty;
        return type_ == Type::Array ? arrVal_ : kEmpty;
    }
    Array& AsArrayMut() {
        if (type_ != Type::Array) {
            type_ = Type::Array;
            arrVal_.clear();
        }
        return arrVal_;
    }

    const Object& AsObject() const {
        static const Object kEmpty;
        return type_ == Type::Object ? objVal_ : kEmpty;
    }
    Object& AsObjectMut() {
        if (type_ != Type::Object) {
            type_ = Type::Object;
            objVal_.clear();
        }
        return objVal_;
    }

    const JsonValue* Find(std::string_view key) const;
    JsonValue* FindMut(std::string_view key);
    void Set(std::string key, JsonValue val);
    void Push(JsonValue val);

    std::string GetString(std::string_view key, std::string_view def = "") const;
    std::int64_t GetInt(std::string_view key, std::int64_t def = 0) const;
    bool GetBool(std::string_view key, bool def = false) const;

private:
    Type type_ = Type::Null;
    bool boolVal_ = false;
    std::int64_t intVal_ = 0;
    double doubleVal_ = 0.0;
    std::string strVal_;
    Array arrVal_;
    Object objVal_;
};

bool ParseJson(std::string_view input, JsonValue& out, std::string& err);
std::string DumpJson(const JsonValue& val, int indent = 2);

} // namespace dtinst
