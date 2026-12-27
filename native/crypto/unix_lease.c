#include "kem_api.h"
#include <fcntl.h>
#include <errno.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

/* flock belongs to this open file description, unlike process-wide fcntl locks. */
SD_CRYPTO_API int sd_acquire_lease(const char *path) {
  int fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) return -1;
  struct stat st;
  if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_uid != geteuid() ||
      st.st_nlink != 1) {
    close(fd);
    return -1;
  }
  if (flock(fd, LOCK_EX | LOCK_NB)) {
    int code = errno;
    close(fd);
    return code == EWOULDBLOCK || code == EAGAIN ? -2 : -1;
  }
  return fd;
}

SD_CRYPTO_API void sd_release_lease(int fd) {
  close(fd);
}
