#ifndef SERVERDECK_CATALOG_IMPORT_UNIX_H
#define SERVERDECK_CATALOG_IMPORT_UNIX_H
#include "kem_api.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/mount.h>
#else
#include <sys/vfs.h>
#endif

/* Validate the descriptor, not just the picker's path. A named pipe must
   not block admission. Do not query shell metadata or open any other file. */
static int sd_catalog_local(int fd) {
  struct statfs fs;
  if (fstatfs(fd, &fs) != 0) return 0;
#ifdef __APPLE__
  return (fs.f_flags & MNT_LOCAL) != 0;
#else
  /* Linux statfs has no MNT_LOCAL bit. Only accept identified local
     filesystems. In particular network, pseudo and unknown FUSE mounts
     cannot be identified as local by their path. */
  switch ((unsigned long)fs.f_type) {
    case 0xef53:     /* ext2, ext3, ext4 */
    case 0x58465342: /* XFS */
    case 0x9123683e: /* Btrfs */
    case 0x2fc12fc1: /* ZFS */
    case 0xf2f52010: /* F2FS */
    case 0x01021994: /* tmpfs */
    case 0x794c7630: /* overlayfs */
    case 0x4d44:     /* FAT */
    case 0x2011bab0: /* exFAT */
    case 0x5346544e: /* NTFS */
    case 0x9660:     /* ISO 9660 */
    case 0x15013346: /* UDF */
    case 0x73717368: /* squashfs */
    case 0xe0f5e1e2: /* EROFS */
      return 1;
    default:
      return 0;
  }
#endif
}

SD_CRYPTO_API void sd_catalog_cancel(int32_t *cancel) {
  __atomic_store_n(cancel, 1, __ATOMIC_RELEASE);
}

/* Buffer and cancellation word belong to the owner until the worker exits.
   A null line counter selects original key bytes without text processing. */
static int sd_read_import_file(const char *path, uint8_t *buffer, int32_t capacity,
                               const int32_t *cancel, int32_t *line) {
  if (!path || path[0] != '/' || !buffer || capacity != 1048576 ||
      !cancel || __atomic_load_n(cancel, __ATOMIC_ACQUIRE)) return -1;
  int fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOCTTY);
  if (fd < 0) return -1;
  int result = -1;
  struct stat st, after;
  if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || !sd_catalog_local(fd) || st.st_size < 0)
    goto done;
  if (st.st_size > capacity || (!line && !st.st_size)) {
    result = -2;
    goto done;
  }
  if (line) *line = 1;
  int length = 0, offset = 0;
  while (offset < st.st_size) {
    if (__atomic_load_n(cancel, __ATOMIC_ACQUIRE)) goto done;
    int amount = (int)st.st_size - offset;
    ssize_t n = read(fd, buffer + offset, amount > 8192 ? 8192 : (size_t)amount);
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) goto done;
    int end = offset + (int)n;
    if (!line) {
      offset = end;
      continue;
    }
    for (; offset < end; ++offset) {
      if (buffer[offset] == '\n') {
        ++*line;
        length = 0;
      } else if (buffer[offset] != '\r' && ++length > 8192) {
        result = -3;
        goto done;
      }
    }
  }
  if (fstat(fd, &after) == 0 && after.st_size == st.st_size &&
      !__atomic_load_n(cancel, __ATOMIC_ACQUIRE)) result = offset;
done:
  close(fd);
  return result;
}

SD_CRYPTO_API int sd_catalog_read(const char *path, uint8_t *buffer, int32_t capacity,
                                  const int32_t *cancel, int32_t *line) {
  return line ? sd_read_import_file(path, buffer, capacity, cancel, line) : -1;
}

SD_CRYPTO_API int sd_import_key_read(const char *path, uint8_t *buffer, int32_t capacity,
                                     const int32_t *cancel) {
  return sd_read_import_file(path, buffer, capacity, cancel, NULL);
}
#endif
