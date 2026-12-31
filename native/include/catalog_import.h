#pragma once

#include <windows.h>
#include <algorithm>
#include "security.h"
#include <cstdint>
#include <cstring>
#include <optional>
#include <string>
#include <vector>

namespace sd::catalog {
constexpr size_t kMaxBytes = 1048576, kMaxRowBytes = 8192, kMaxRows = 500;
enum class Failure { io, lineBytes, bytes, rows, stopped, timeout };
enum class FilePurpose { source, privateKey };

template <typename Check>
void ReadLocalFile(const std::wstring& path, std::vector<uint8_t>& bytes, int32_t& line,
                   const Check& check, FilePurpose purpose = FilePurpose::source) {
  if (path.size() < 4 || path[1] != L':' || path[2] != L'\\' ||
      path.find(L':', 2) != std::wstring::npos) throw Failure::io;
  const auto drive = GetDriveTypeW(path.substr(0, 3).c_str());
  if (drive != DRIVE_FIXED && drive != DRIVE_REMOVABLE && drive != DRIVE_CDROM &&
      drive != DRIVE_RAMDISK) throw Failure::io;
  sd::RejectReparse(path);
  check();
  sd::Handle file(CreateFileW(sd::ExtendedPath(path).c_str(), GENERIC_READ, FILE_SHARE_READ,
    nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_SEQUENTIAL_SCAN, nullptr));
  BY_HANDLE_FILE_INFORMATION info{};
  LARGE_INTEGER size{};
  if (!file.valid() || GetFileType(file.get()) != FILE_TYPE_DISK ||
      !GetFileInformationByHandle(file.get(), &info) ||
      (info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_OFFLINE)) ||
      !GetFileSizeEx(file.get(), &size) || size.QuadPart < 0) throw Failure::io;
  if (size.QuadPart > static_cast<int64_t>(kMaxBytes) ||
      (purpose == FilePurpose::privateKey && !size.QuadPart)) throw Failure::bytes;
  bytes.resize(static_cast<size_t>(size.QuadPart));
  size_t position = 0, length = 0;
  line = 1;
  while (position < bytes.size()) {
    check();
    const DWORD count = static_cast<DWORD>(std::min(bytes.size() - position, kMaxRowBytes));
    DWORD read = 0;
    if (!ReadFile(file.get(), bytes.data() + position, count, &read, nullptr) || !read) throw Failure::io;
    const auto end = position + read;
    if (purpose == FilePurpose::privateKey) {
      position = end;
      continue;
    }
    for (; position < end; ++position) {
      const auto c = bytes[position];
      if (c == '\n') {
        ++line;
        length = 0;
      } else if (c != '\r' && ++length > kMaxRowBytes) {
        throw Failure::lineBytes;
      }
    }
  }
  LARGE_INTEGER after{};
  if (!GetFileSizeEx(file.get(), &after) || after.QuadPart != size.QuadPart) throw Failure::io;
}

struct Budget {
  size_t total = 0, current = 0;
  void Charge(size_t bytes) {
    if (bytes > kMaxRowBytes - current) throw Failure::lineBytes;
    if (bytes > kMaxBytes - total) throw Failure::bytes;
    current += bytes;
    total += bytes;
  }
};

inline int Hex(wchar_t c) {
  if (c >= L'0' && c <= L'9') return c - L'0';
  if (c >= L'a' && c <= L'f') return c - L'a' + 10;
  if (c >= L'A' && c <= L'F') return c - L'A' + 10;
  return -1;
}

// PuTTY stores escaped bytes in the system code page. Require a lossless
// round trip, including when Windows uses UTF-8 for non-Unicode applications.
inline std::optional<std::wstring> DecodeSessionName(const std::wstring& key) {
  if (key.empty() || key.size() > kMaxRowBytes) return {};
  std::string bytes;
  for (size_t i = 0; i < key.size(); ++i) {
    int c = key[i];
    if (c == '%') {
      if (i + 2 >= key.size()) return {};
      const int high = Hex(key[i + 1]), low = Hex(key[i + 2]);
      if (high < 0 || low < 0) return {};
      c = high * 16 + low;
      i += 2;
    } else if (c > 127) {
      return {};
    }
    if (!c) return {};
    bytes.push_back(static_cast<char>(c));
  }
  const int count = static_cast<int>(bytes.size());
  const UINT page = GetACP();
  std::wstring text(bytes.size(), L'\0');
  const int size = MultiByteToWideChar(page, MB_ERR_INVALID_CHARS, bytes.data(), count, text.data(), count);
  if (!size) return {};
  text.resize(size);
  const DWORD flags = page == CP_UTF8 || page == 54936 ? WC_ERR_INVALID_CHARS : WC_NO_BEST_FIT_CHARS;
  std::string check(bytes.size(), '\0');
  if (WideCharToMultiByte(page, flags, text.data(), size, check.data(), count, nullptr, nullptr) != count ||
      check != bytes) return {};
  return text;
}

inline bool DefaultSession(const std::wstring& key) {
  const auto name = DecodeSessionName(key);
  return name && CompareStringOrdinal(name->c_str(), -1, L"Default Settings", -1, TRUE) == CSTR_EQUAL;
}

struct Session {
  std::optional<std::wstring> displayName, protocol, host, username;
  std::optional<DWORD> port, proxyMethod, addressFamily;
  bool logHostEmpty = false, preConnectEmpty = false;
};

// The query dependency has RegQueryValueExW semantics for an already opened
// subkey. Tests supply synthetic metadata, bytes and racing second reads.
template <typename Query>
Session ReadSession(const std::wstring& key, Query& query, Budget& budget) {
  budget.current = 0;
  budget.Charge((key.size() + 1) * sizeof(WCHAR));
  const auto sizeOf = [&](const wchar_t* name, DWORD expected) -> std::optional<DWORD> {
    DWORD type = 0, count = 0;
    const auto status = query(name, &type, nullptr, &count);
    if (status == ERROR_FILE_NOT_FOUND) return {};
    if (status != ERROR_SUCCESS) throw Failure::io;
    budget.Charge(count);
    return type == expected ? count : 0;
  };
  const auto read = [&](const wchar_t* name, DWORD expected, void* buffer, DWORD capacity) {
    DWORD type = 0, count = capacity;
    const auto status = query(name, &type, static_cast<BYTE*>(buffer), &count);
    if (status == ERROR_MORE_DATA) return false;
    if (status != ERROR_SUCCESS) throw Failure::io;
    return type == expected && count == capacity;
  };
  const auto empty = [&](const wchar_t* name) {
    const auto count = sizeOf(name, REG_SZ);
    if (!count) return true;
    if (*count != sizeof(WCHAR)) return false;
    WCHAR value = 1;
    return read(name, REG_SZ, &value, sizeof(value)) && value == 0;
  };
  const auto number = [&](const wchar_t* name) -> std::optional<DWORD> {
    const auto count = sizeOf(name, REG_DWORD);
    DWORD value = 0;
    if (count != sizeof(value) || !read(name, REG_DWORD, &value, sizeof(value))) return {};
    return value;
  };
  const auto text = [&](const wchar_t* name, bool optional = false) -> std::optional<std::wstring> {
    const auto count = sizeOf(name, REG_SZ);
    if (!count && optional) return L"";
    if (!count || !*count || *count % sizeof(WCHAR)) return {};
    std::wstring value(*count / sizeof(WCHAR), L'\0');
    if (!read(name, REG_SZ, value.data(), *count) || value.find(L'\0') != value.size() - 1) return {};
    value.pop_back();
    if (!value.empty() && !WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value.data(),
        static_cast<int>(value.size()), nullptr, 0, nullptr, nullptr)) return {};
    return value;
  };
  Session result;
  result.displayName = DecodeSessionName(key);
  result.protocol = text(L"Protocol");
  result.host = text(L"HostName");
  result.username = text(L"UserName", true);
  result.port = number(L"PortNumber");
  result.proxyMethod = number(L"ProxyMethod");
  result.addressFamily = number(L"AddressFamily");
  result.logHostEmpty = empty(L"LogHost");
  result.preConnectEmpty = empty(L"PreConnectCommand");
  return result;
}
}  // namespace sd::catalog
