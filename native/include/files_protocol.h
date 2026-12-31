#pragma once

#include <algorithm>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace sd::files {
constexpr int64_t kLimit = 64 * 1024 * 1024;
constexpr int64_t kChunk = 16384;

// Only these constant codes cross the Flutter boundary.
struct Failure { const char* code; };
inline void Require(bool ok, const char* code = "INVALID_RESPONSE") {
  if (!ok) throw Failure{code};
}

inline bool Uuid(const std::string& id) {
  if (id.size() != 36 || id[14] != '4' ||
      std::string("89ab").find(id[19]) == std::string::npos) return false;
  for (size_t i = 0; i < id.size(); ++i) {
    const bool dash = i == 8 || i == 13 || i == 18 || i == 23;
    const char c = id[i];
    if (dash ? c != '-' : !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return false;
  }
  return true;
}

inline std::string Hex(const uint8_t (&random)[16]) {
  constexpr char digits[] = "0123456789abcdef";
  std::string token;
  token.reserve(32);
  for (uint8_t b : random) {
    token += digits[b >> 4];
    token += digits[b & 15];
  }
  return token;
}

// Decode UTF-8 before returning a native basename. Unix filenames can contain
// arbitrary bytes. Never turn malformed input into a different filename.
inline std::string DisplayName(const std::string& name) {
  constexpr auto fallback = "Выбранный документ";
  if (name.empty() || name.size() > 255 || name == "." || name == "..") return fallback;
  for (size_t i = 0; i < name.size();) {
    const auto first = static_cast<uint8_t>(name[i++]);
    if (first >= 0x80 && (first < 0xc2 || first > 0xf4)) return fallback;
    const size_t extra = first < 0x80 ? 0 : first < 0xe0 ? 1 : first < 0xf0 ? 2 : 3;
    uint32_t cp = first & (0x7f >> (extra ? extra + 1 : 0));
    if (extra > name.size() - i) return fallback;
    for (size_t j = 0; j < extra; ++j) {
      const auto next = static_cast<uint8_t>(name[i++]);
      if ((next & 0xc0) != 0x80) return fallback;
      cp = (cp << 6) | (next & 0x3f);
    }
    if ((extra == 2 && cp < 0x800) || (extra == 3 && cp < 0x10000) ||
        cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff) ||
        cp == '/' || cp <= 31 || (cp >= 0x7f && cp <= 0x9f) ||
        (cp >= 0x2028 && cp <= 0x202e) || (cp >= 0x2066 && cp <= 0x2069) ||
        cp == 0xfeff) return fallback;
  }
  return name;
}

struct Buffer {
  Buffer() = default;
  Buffer(Buffer&&) = default;
  Buffer(const Buffer&) = delete;
  ~Buffer() {
    volatile uint8_t* data = bytes.data();
    for (size_t i = 0; i < bytes.size(); ++i) data[i] = 0;
  }
  std::vector<uint8_t> bytes;
};

enum class Method { pick, verify, read, write, finish, cancel };

struct Request : Buffer {
  Method method = Method::pick;
  std::string epoch, action, token;
  bool upload = false;
  int64_t offset = -1, count = -1;
};

// Codecs expose only strings, exact integer types and Uint8List. A missing or
// incorrectly typed field fails, even when the map has the expected length.
template <class Args>
Request Decode(const std::string& method, const Args& args) {
  Request call;
  Require(args.Int("version") == 1);
  call.epoch = args.Text("ownerEpoch");
  call.action = args.Text("actionId");
  Require(Uuid(call.epoch) && Uuid(call.action));
  if (method == "pick") {
    Require(args.Size() == 4);
    const auto direction = args.Text("direction");
    Require(direction == "upload" || direction == "download");
    call.upload = direction == "upload";
  } else if (method == "cancel") {
    Require(args.Size() == 3);
    call.method = Method::cancel;
  } else {
    call.token = args.Text("token");
    Require(call.token.size() == 32 &&
            call.token.find_first_not_of("0123456789abcdef") == std::string::npos);
    if (method == "verifySource" || method == "finish") {
      Require(args.Size() == 4);
      call.method = method == "finish" ? Method::finish : Method::verify;
    } else {
      Require(args.Size() == 6);
      call.offset = args.Int("offset");
      Require(call.offset >= 0 && call.offset <= kLimit);
      if (method == "read") {
        call.method = Method::read;
        call.count = args.Int("count");
        Require(call.count > 0 && call.count <= kChunk);
        Require(call.count <= (call.offset == kLimit ? 1 : kLimit - call.offset), "LIMIT");
      } else {
        Require(method == "write");
        call.method = Method::write;
        const auto bytes = args.Bytes();
        Require(bytes.second > 0 && bytes.second <= static_cast<size_t>(kChunk));
        Require(bytes.second <= static_cast<size_t>(kLimit - call.offset), "LIMIT");
        call.bytes.assign(bytes.first, bytes.first + bytes.second);
      }
    }
  }
  return call;
}

struct Response : Buffer {
  Method method = Method::pick;
  const char* error = nullptr;
  std::string name, token;
  int64_t size = -1;
  bool Terminal() const {
    return error || method == Method::finish || (method == Method::pick && token.empty());
  }
};
}  // namespace sd::files
