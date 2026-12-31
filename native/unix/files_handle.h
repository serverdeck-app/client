#pragma once

#include "../include/files_protocol.h"

#include <cerrno>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/mount.h>
#include <sys/random.h>
#else
#include <sys/vfs.h>
#endif

namespace sd::files {
using Path = std::string;

inline std::string NewToken() {
  uint8_t bytes[16];
  Require(getentropy(bytes, sizeof(bytes)) == 0, "LOCAL_IO");
  return Hex(bytes);
}

inline Failure FileError(int error, bool checking = false) {
  switch (error) {
    case EACCES:
    case EPERM:
    case EROFS: return {"PERMISSION_DENIED"};
    case ENOENT:
    case ENOTDIR: return {checking ? "CONFLICT" : "NOT_FOUND"};
    case EEXIST: return {"CONFLICT"};
    case ELOOP:
    case EISDIR: return {checking ? "CONFLICT" : "UNSUPPORTED_TYPE"};
    default: return {"LOCAL_IO"};
  }
}

inline void RequireLocal(int fd) {
  struct statfs fs{};
  if (fstatfs(fd, &fs) != 0) throw FileError(errno);
#ifdef __APPLE__
  Require((fs.f_flags & MNT_LOCAL) != 0, "UNSUPPORTED");
#else
  // Linux lacks MNT_LOCAL. Accept identified local filesystems only, as
  // for catalog imports. In particular do not assume arbitrary FUSE is local.
  switch (static_cast<unsigned long>(fs.f_type)) {
    case 0xef53: case 0x58465342: case 0x9123683e: case 0x2fc12fc1:
    case 0xf2f52010: case 0x01021994: case 0x794c7630: case 0x4d44:
    case 0x2011bab0: case 0x5346544e: case 0x9660: case 0x15013346:
    case 0x73717368: case 0xe0f5e1e2: return;
    default: throw Failure{"UNSUPPORTED"};
  }
#endif
}

class File {
 public:
  File() = default;
  File(const File&) = delete;
  ~File() { if (fd_ >= 0) close(fd_); }

  std::string Select(const Path& path) {
    const auto slash = path.rfind('/');
    Require(!path.empty() && path.front() == '/' && slash + 1 < path.size() &&
            path.find('\0') == Path::npos, "INVALID_PATH");
    const auto name = path.substr(slash + 1);
    Require(name != "." && name != "..", "INVALID_PATH");
    path_ = path;
    return DisplayName(name);
  }
  int64_t OpenSource() {
    struct stat selected{};
    if (lstat(path_.c_str(), &selected) != 0) throw FileError(errno);
    Require(S_ISREG(selected.st_mode), "UNSUPPORTED_TYPE");
    fd_ = open(path_.c_str(), O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOCTTY | O_NOFOLLOW);
    if (fd_ < 0) throw FileError(errno, true);
    RequireLocal(fd_);
    if (fstat(fd_, &snapshot_) != 0) throw FileError(errno);
    Require(S_ISREG(snapshot_.st_mode), "UNSUPPORTED_TYPE");
    Require(snapshot_.st_ino != 0 && snapshot_.st_size >= 0, "UNSUPPORTED");
    Require(Matches(selected), "CONFLICT");
    return snapshot_.st_size;
  }
  void Verify() const {
    struct stat current{}, selected{};
    if (fstat(fd_, &current) != 0 || lstat(path_.c_str(), &selected) != 0)
      throw FileError(errno, true);
    Require(Matches(current) && Matches(selected), "CONFLICT");
  }
  template <class Check>
  void Create(const Check& check) {
    const auto slash = path_.rfind('/');
    const Path parent = path_.substr(0, slash ? slash : 1);
    File directory;
#ifdef __APPLE__
    const int flags = O_RDONLY;
#else
    const int flags = O_PATH;
#endif
    directory.fd_ = open(parent.c_str(), flags | O_DIRECTORY | O_CLOEXEC);
    if (directory.fd_ < 0) throw FileError(errno);
    RequireLocal(directory.fd_);
    check();
    fd_ = openat(directory.fd_, path_.c_str() + slash + 1,
                 O_WRONLY | O_CLOEXEC | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
    if (fd_ < 0) {
      if (errno == EISDIR || errno == ELOOP) throw Failure{"CONFLICT"};
      throw FileError(errno);
    }
  }
  size_t Read(uint8_t* out, size_t count) const {
    const auto n = read(fd_, out, count);
    if (n < 0) throw FileError(errno);
    return static_cast<size_t>(n);
  }
  size_t Write(const uint8_t* data, size_t count) const {
    const auto n = write(fd_, data, count);
    if (n < 0) throw FileError(errno);
    return static_cast<size_t>(n);
  }
  void Close() {
    if (close(std::exchange(fd_, -1)) != 0) throw FileError(errno);
  }

 private:
  bool Matches(const struct stat& st) const {
    if (!S_ISREG(st.st_mode) || st.st_dev != snapshot_.st_dev ||
        st.st_ino != snapshot_.st_ino || st.st_size != snapshot_.st_size) return false;
#ifdef __APPLE__
    const auto a = st.st_mtimespec, b = snapshot_.st_mtimespec;
#else
    const auto a = st.st_mtim, b = snapshot_.st_mtim;
#endif
    return a.tv_sec == b.tv_sec && a.tv_nsec == b.tv_nsec;
  }
  Path path_;
  int fd_ = -1;
  struct stat snapshot_{};
};
}  // namespace sd::files
