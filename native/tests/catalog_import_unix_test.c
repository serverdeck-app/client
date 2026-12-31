#include "../crypto/catalog_import_unix.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t bytes[1048576];

int main(void) {
  char name[] = "/tmp/serverdeck-catalog-XXXXXX";
  int fd = mkstemp(name);
  if (fd < 0) return 1;
  int32_t cancel = 0, line = 0;
  int ok = 0;
  if (sd_import_key_read(name, bytes, sizeof(bytes), &cancel) != -2) goto done;
  memset(bytes, 'a', sizeof(bytes));
  for (size_t i = 8191; i < sizeof(bytes); i += 8192) bytes[i] = '\n';
  if (write(fd, bytes, sizeof(bytes)) != (ssize_t)sizeof(bytes)) goto done;
  if (sd_catalog_read(name, bytes, sizeof(bytes), &cancel, &line) != (int)sizeof(bytes)) goto done;
  if (ftruncate(fd, sizeof(bytes) + 1) != 0 ||
      sd_catalog_read(name, bytes, sizeof(bytes), &cancel, &line) != -2) goto done;
  if (sd_import_key_read(name, bytes, sizeof(bytes), &cancel) != -2) goto done;
  if (ftruncate(fd, 0) != 0 || lseek(fd, 0, SEEK_SET) != 0) goto done;
  memset(bytes, 'a', 8195);
  bytes[1] = '\n';
  if (write(fd, bytes, 8195) != 8195 ||
      sd_catalog_read(name, bytes, sizeof(bytes), &cancel, &line) != -3 || line != 2) goto done;
  if (sd_import_key_read(name, bytes, sizeof(bytes), &cancel) != 8195) goto done;
  if (sd_catalog_read("/tmp", bytes, sizeof(bytes), &cancel, &line) != -1) goto done;
  sd_catalog_cancel(&cancel);
  if (sd_import_key_read(name, bytes, sizeof(bytes), &cancel) != -1) goto done;
  if (sd_catalog_read(name, bytes, sizeof(bytes), &cancel, &line) != -1) goto done;
  ok = 1;
done:
  close(fd);
  unlink(name);
  return ok ? 0 : 1;
}
