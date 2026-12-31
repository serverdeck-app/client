#pragma once

#include "../../native/include/files_protocol.h"
#include "../../native/include/security.h"

#include <bcrypt.h>
#include <cstring>

namespace sd::files {
using Path = std::wstring;

inline std::string NewToken() {
  uint8_t bytes[16];
  Require(BCryptGenRandom(nullptr, bytes, sizeof(bytes), BCRYPT_USE_SYSTEM_PREFERRED_RNG) == 0,
          "LOCAL_IO");
  return Hex(bytes);
}

inline Failure FileError(DWORD error, bool checking = false) {
  switch (error) {
    case ERROR_ACCESS_DENIED:
    case ERROR_WRITE_PROTECT: return {"PERMISSION_DENIED"};
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND: return {checking ? "CONFLICT" : "NOT_FOUND"};
    case ERROR_SHARING_VIOLATION:
    case ERROR_LOCK_VIOLATION: return {"BUSY"};
    case ERROR_ALREADY_EXISTS:
    case ERROR_FILE_EXISTS: return {"CONFLICT"};
    default: return {"LOCAL_IO"};
  }
}

inline bool DeviceName(Path part) {
  const auto dot = part.find(L'.');
  if (dot != Path::npos) part.resize(dot);
  while (!part.empty() && part.back() == L' ') part.pop_back();
  for (auto& ch : part)
    if (ch >= L'a' && ch <= L'z') ch = static_cast<wchar_t>(ch - L'a' + L'A');
  if (part == L"CON" || part == L"PRN" || part == L"AUX" || part == L"NUL" ||
      part == L"CONIN$" || part == L"CONOUT$") return true;
  return part.size() == 4 && (part.substr(0, 3) == L"COM" || part.substr(0, 3) == L"LPT") &&
         Path(L"0123456789¹²³").find(part[3]) != Path::npos;
}

class File {
 public:
  File() = default;
  File(const File&) = delete;
  ~File() { if (file_ != INVALID_HANDLE_VALUE) CloseHandle(file_); }

  std::string Select(const Path& path) {
    // Only absolute drive paths from SIGDN_FILESYSPATH. Reject alternate
    // streams, UNC/device namespaces and DOS aliases even with extensions.
    Require(path.size() > 3 && path[1] == L':' && path[2] == L'\\' &&
            ((path[0] >= L'A' && path[0] <= L'Z') || (path[0] >= L'a' && path[0] <= L'z')) &&
            path.find_first_of(L":/<>\"|?*", 2) == Path::npos &&
            path.find(L'\0') == Path::npos, "INVALID_PATH");
    const auto drive = GetDriveTypeW(path.substr(0, 3).c_str());
    Require(drive == DRIVE_FIXED || drive == DRIVE_REMOVABLE ||
            drive == DRIVE_RAMDISK || drive == DRIVE_CDROM, "UNSUPPORTED");
    Path part;
    for (size_t start = 3;;) {
      const auto end = path.find(L'\\', start);
      part = path.substr(start, end - start);
      Require(!part.empty() && part.back() != L' ' && part.back() != L'.', "INVALID_PATH");
      Require(!DeviceName(part), "UNSUPPORTED_TYPE");
      if (end == Path::npos) break;
      start = end + 1;
    }
    path_ = L"\\\\?\\" + path;
    return DisplayName(sd::Utf8(part));
  }

  int64_t OpenSource() {
    CheckPath(false);
    file_ = OpenExisting(GENERIC_READ);
    if (file_ == INVALID_HANDLE_VALUE) throw FileError(GetLastError());
    snapshot_ = Inspect(file_, false);
    return snapshot_.size;
  }
  void Verify() const {
    CheckPath(true);
    sd::Handle selected(OpenExisting(FILE_READ_ATTRIBUTES));
    if (!selected.valid()) throw FileError(GetLastError(), true);
    Require(Matches(Inspect(file_, true)) && Matches(Inspect(selected.get(), true)), "CONFLICT");
  }
  template <class Check>
  void Create(const Check& check) {
    CheckPath(false, true);
    check();
    file_ = CreateFileW(path_.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                        FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file_ == INVALID_HANDLE_VALUE) throw FileError(GetLastError());
    Require(GetFileType(file_) == FILE_TYPE_DISK, "UNSUPPORTED_TYPE");
  }
  size_t Read(uint8_t* out, size_t count) const {
    DWORD n = 0;
    if (!ReadFile(file_, out, static_cast<DWORD>(count), &n, nullptr)) throw FileError(GetLastError());
    return n;
  }
  size_t Write(const uint8_t* data, size_t count) const {
    DWORD n = 0;
    if (!WriteFile(file_, data, static_cast<DWORD>(count), &n, nullptr)) throw FileError(GetLastError());
    return n;
  }
  void Close() {
    if (!CloseHandle(std::exchange(file_, INVALID_HANDLE_VALUE))) throw FileError(GetLastError());
  }

 private:
  struct Snapshot {
    FILE_ID_INFO id{};
    FILETIME modified{};
    int64_t size = 0;
  };
  void CheckPath(bool checking, bool creating = false) const {
    // Reject reparse points along the path and recheck the final object on
    // its handle. CREATE_NEW remains authoritative after this precheck.
    for (size_t end = path_.find(L'\\', 7);; end = path_.find(L'\\', end + 1)) {
      const bool last = end == Path::npos;
      const DWORD attrs = GetFileAttributesW(path_.substr(0, end).c_str());
      if (attrs == INVALID_FILE_ATTRIBUTES) {
        const auto error = GetLastError();
        if (creating && last && error == ERROR_FILE_NOT_FOUND) return;
        throw FileError(error, checking);
      }
      if (last && creating) throw Failure{"CONFLICT"};
      Require(!(attrs & FILE_ATTRIBUTE_REPARSE_POINT) &&
              (last ? !(attrs & FILE_ATTRIBUTE_DIRECTORY) : (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0),
              checking ? "CONFLICT" : "UNSUPPORTED_TYPE");
      if (last) return;
    }
  }
  HANDLE OpenExisting(DWORD access) const {
    return CreateFileW(path_.c_str(), access, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                       nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_SEQUENTIAL_SCAN,
                       nullptr);
  }
  static Snapshot Inspect(HANDLE file, bool checking) {
    BY_HANDLE_FILE_INFORMATION info{};
    if (!GetFileInformationByHandle(file, &info)) throw FileError(GetLastError(), checking);
    Require(GetFileType(file) == FILE_TYPE_DISK &&
            !(info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT |
                                       FILE_ATTRIBUTE_DEVICE)),
            checking ? "CONFLICT" : "UNSUPPORTED_TYPE");
    Snapshot result;
    if (!GetFileInformationByHandleEx(file, FileIdInfo, &result.id, sizeof(result.id))) {
      const DWORD error = GetLastError();
      if (error == ERROR_ACCESS_DENIED) throw FileError(error);
      throw Failure{checking ? "CONFLICT" : "UNSUPPORTED"};
    }
    result.modified = info.ftLastWriteTime;
    result.size = (static_cast<int64_t>(info.nFileSizeHigh) << 32) | info.nFileSizeLow;
    Require(result.size >= 0, "UNSUPPORTED");
    return result;
  }
  bool Matches(const Snapshot& other) const {
    return snapshot_.id.VolumeSerialNumber == other.id.VolumeSerialNumber &&
           std::memcmp(&snapshot_.id.FileId, &other.id.FileId, sizeof(other.id.FileId)) == 0 &&
           snapshot_.size == other.size && CompareFileTime(&snapshot_.modified, &other.modified) == 0;
  }

  Path path_;
  HANDLE file_ = INVALID_HANDLE_VALUE;
  Snapshot snapshot_;
};
}  // namespace sd::files
