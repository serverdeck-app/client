#include <assert.h>
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>

int sd_acquire_lease(const char *path);
void sd_release_lease(int fd);

int main(void) {
  char name[] = "lease-XXXXXX";
  int temp = mkstemp(name);
  assert(temp >= 0);
  close(temp);
  int lease = sd_acquire_lease(name);
  assert(lease >= 0);
  int other = open(name, O_RDONLY);
  assert(other >= 0);
  close(other);
  assert(sd_acquire_lease(name) == -2);
  sd_release_lease(lease);
  lease = sd_acquire_lease(name);
  assert(lease >= 0);
  sd_release_lease(lease);
  unlink(name);
  return 0;
}
