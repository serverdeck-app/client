#include "kem_api.h"
#include "fixtures/mlkem768_acvp.h"
#include <stdio.h>
#include <string.h>

#define CHECK(expression) do { if (!(expression)) { \
  fprintf(stderr, "Crypto unit failed at line %d\n", __LINE__); return 1; \
} } while (0)
static int digit(char c) { return c <= '9' ? c - '0' : c - 'a' + 10; }
static void decode(uint8_t* out, const char* text) {
  size_t i;
  for (i = 0; i < strlen(text) / 2; ++i)
    out[i] = (uint8_t)((digit(text[i * 2]) << 4) | digit(text[i * 2 + 1]));
}
static int matches(const uint8_t* actual, const char* hex) {
  size_t i;
  for (i = 0; i < strlen(hex) / 2; ++i)
    if (actual[i] != (uint8_t)((digit(hex[i * 2]) << 4) | digit(hex[i * 2 + 1])))
      return 0;
  return 1;
}
int main(void) {
  uint8_t pk[1184], sk[2400], coins[64], ct[1088], secret[32], second[32];
  uint8_t* allocated;
  CHECK(sd_crypto_abi() == 1);
  CHECK(sd_crypto_alloc(0) == NULL);
  CHECK(sd_crypto_alloc(1024u * 1024u + 1u) == NULL);
  allocated = sd_crypto_alloc(2400);
  CHECK(allocated != NULL && allocated[0] == 0 && allocated[2399] == 0);
  memset(allocated, 0x7f, 2400);
  sd_crypto_free(allocated);
  sd_crypto_free(NULL);

  decode(coins, keygen0_d); decode(coins + 32, keygen0_z);
  CHECK(sd_kem_keypair_derand(pk, sizeof(pk), sk, sizeof(sk), coins, 64) == 0);
  CHECK(matches(pk, keygen0_ek) && matches(sk, keygen0_dk));
  decode(pk, encapsulation0_ek); decode(coins, encapsulation0_m);
  CHECK(sd_kem_encapsulate_derand(ct, sizeof(ct), secret, 32, pk, sizeof(pk), coins, 32) == 0);
  CHECK(matches(ct, encapsulation0_c) && matches(secret, encapsulation0_k));
  decode(sk, decapsulation0_dk); decode(ct, decapsulation0_c);
  CHECK(sd_kem_decapsulate(secret, 32, ct, sizeof(ct), sk, sizeof(sk)) == 0);
  CHECK(matches(secret, decapsulation0_k));
  /* Modified ciphertext is implicit rejection, not an observable validity oracle. */
  decode(sk, decapsulation1_dk); decode(ct, decapsulation1_c);
  CHECK(sd_kem_decapsulate(secret, 32, ct, sizeof(ct), sk, sizeof(sk)) == 0);
  CHECK(matches(secret, decapsulation1_k));
  CHECK(sd_kem_decapsulate(secret, 31, ct, sizeof(ct), sk, sizeof(sk)) != 0);
  CHECK(sd_kem_decapsulate(secret, 32, ct, 1087, sk, sizeof(sk)) != 0);
  CHECK(sd_kem_decapsulate(secret, 32, ct, sizeof(ct), sk, 2399) != 0);
  CHECK(sd_kem_keypair_derand(pk, 1183, sk, sizeof(sk), coins, 64) != 0);
  CHECK(sd_kem_keypair_derand(pk, sizeof(pk), sk, sizeof(sk), coins, 63) != 0);
  CHECK(sd_kem_keypair(pk, sizeof(pk), sk, sizeof(sk)) == 0);
  memset(coins, 0x55, 32);
  CHECK(sd_kem_encapsulate_derand(ct, sizeof(ct), secret, 32, pk, sizeof(pk), coins, 32) == 0);
  CHECK(sd_kem_decapsulate(second, 32, ct, sizeof(ct), sk, sizeof(sk)) == 0);
  CHECK(memcmp(secret, second, 32) == 0);
  puts("ML-KEM-768 NIST ACVP/keygen/encap/decap/implicit-rejection/bounds units passed");
  return 0;
}
