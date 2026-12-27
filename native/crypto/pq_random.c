#include "pq_random.h"
#if defined(_WIN32)
#include <windows.h>
#include <bcrypt.h>
#elif defined(__APPLE__)
#include <stdlib.h>
#elif defined(__ANDROID__) || defined(__linux__)
#include <errno.h>
#include <sys/syscall.h>
#include <unistd.h>
#else
#error Unsupported crypto platform
#endif

void sd_crypto_wipe(void* data, size_t length) {
  volatile uint8_t* cursor = (volatile uint8_t*)data;
  while (length--) *cursor++ = 0;
}
int sd_random_bytes(uint8_t* output, size_t length) {
  if (!output || !length || length > 1024u * 1024u) return -1;
#if defined(SERVERDECK_CRYPTO_FORCE_RNG_FAILURE)
  sd_crypto_wipe(output, length);
  return -1;
#elif defined(_WIN32)
  if (BCryptGenRandom(NULL, output, (ULONG)length,
      BCRYPT_USE_SYSTEM_PREFERRED_RNG) >= 0) return 0;
  sd_crypto_wipe(output, length);
  return -1;
#elif defined(__APPLE__)
  arc4random_buf(output, length);
  return 0;
#else
  size_t offset = 0;
  while (offset < length) {
    /* Avoid the Bionic getrandom symbol introduced at API28. */
    ssize_t count = syscall(__NR_getrandom, output + offset, length - offset, 0);
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0) { sd_crypto_wipe(output, length); return -1; }
    offset += (size_t)count;
  }
  return 0;
#endif
}
/* Upstream randomized Pure ML-DSA API calls this external RNG contract.
 * Symbol is private to the linked image, never an ambient RNG provider. */
int randombytes(uint8_t* output, size_t length) {
  return sd_random_bytes(output, length);
}
