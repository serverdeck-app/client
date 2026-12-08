#include "pq_signature.h"
#include <string.h>
int main(void) {
  uint8_t seed[32] = {0}, signature[3309];
  const uint8_t message[] = "SDRELEASES002\n100000\n0\n";
  size_t i;
  memset(signature, 0xff, sizeof(signature));
  if (!sd_mldsa65_sign_seed(signature, sizeof(signature), message,
                            sizeof(message) - 1, seed, sizeof(seed))) return 1;
  for (i = 0; i < sizeof(signature); ++i) if (signature[i]) return 1;
  return 0;
}
