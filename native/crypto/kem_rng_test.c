#include "kem_api.h"
#include <stdio.h>
#include <string.h>

int main(void) {
  uint8_t pk[1184], sk[2400];
  size_t i;
  memset(pk, 0xff, sizeof(pk)); memset(sk, 0xff, sizeof(sk));
  if (sd_kem_keypair(pk, sizeof(pk), sk, sizeof(sk)) == 0) return 1;
  for (i = 0; i < sizeof(pk); ++i) if (pk[i]) return 1;
  for (i = 0; i < sizeof(sk); ++i) if (sk[i]) return 1;
  puts("RNG failure rejects establishment and clears validated outputs");
  return 0;
}
