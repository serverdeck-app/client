#include "pq_signature.h"
#include "mldsa_native.h"
#include "fixtures/mldsa65_acvp.h"
#include <stdio.h>
#include <string.h>

#define CHECK(expression) do { if (!(expression)) { \
  fprintf(stderr, "Signature unit failed at line %d\n", __LINE__); return 1; \
} } while (0)
static int digit(char c) { return c <= '9' ? c - '0' : c - 'a' + 10; }
static void decode(uint8_t* out, const char* text) {
  size_t i;
  for (i = 0; i < strlen(text) / 2; ++i)
    out[i] = (uint8_t)((digit(text[i * 2]) << 4) | digit(text[i * 2 + 1]));
}
static int matches(const uint8_t* actual, const char* text) {
  size_t i;
  for (i = 0; i < strlen(text) / 2; ++i)
    if (actual[i] != (uint8_t)((digit(text[i * 2]) << 4) | digit(text[i * 2 + 1]))) return 0;
  return 1;
}
int main(void) {
  uint8_t seed[32] = {0}, pk[1952], sk[4032], signature[3309], input[166], context[255];
  const uint8_t message[] = "SDRELEASES002\n100000\n0\n";
  decode(seed, keygen0_seed);
  CHECK(serverdeck_mldsa65_keypair_internal(pk, sk, seed) == 0);
  CHECK(matches(pk, keygen0_pk) && matches(sk, keygen0_sk));
  CHECK(sd_mldsa65_public_from_seed(pk, sizeof(pk), seed, sizeof(seed)) == 0);
  CHECK(matches(pk, keygen0_pk));
  decode(pk, verify0_pk); decode(signature, verify0_signature);
  decode(input, verify0_message); decode(context, verify0_context);
  CHECK(serverdeck_mldsa65_verify(signature, input, strlen(verify0_message) / 2,
    context, strlen(verify0_context) / 2, pk) == 0);
  /* The publisher's fixed context must not accept another valid FIPS context. */
  CHECK(sd_mldsa65_verify(pk, sizeof(pk), signature, sizeof(signature),
    input, strlen(verify0_message) / 2) != 0);
  decode(pk, verify1_pk); decode(signature, verify1_signature);
  decode(input, verify1_message); decode(context, verify1_context);
  CHECK(serverdeck_mldsa65_verify(signature, input, strlen(verify1_message) / 2,
    context, strlen(verify1_context) / 2, pk) != 0);
  memset(seed, 0, sizeof(seed));
  CHECK(sd_mldsa65_public_from_seed(pk, sizeof(pk), seed, sizeof(seed)) == 0);
  CHECK(sd_mldsa65_sign_seed(signature, sizeof(signature), message,
                            sizeof(message) - 1, seed, sizeof(seed)) == 0);
  CHECK(sd_mldsa65_verify(pk, sizeof(pk), signature, sizeof(signature),
                         message, sizeof(message) - 1) == 0);
  signature[17] ^= 1;
  CHECK(sd_mldsa65_verify(pk, sizeof(pk), signature, sizeof(signature),
                         message, sizeof(message) - 1) != 0);
  CHECK(sd_mldsa65_verify(pk, sizeof(pk), signature, 3308,
                         message, sizeof(message) - 1) != 0);
  CHECK(sd_mldsa65_public_from_seed(pk, 1951, seed, sizeof(seed)) != 0);
  CHECK(sd_mldsa65_sign_seed(signature, 3308, message,
                            sizeof(message) - 1, seed, sizeof(seed)) != 0);
  puts("ML-DSA65 fixed-context signing/verification/bounds units passed");
  return 0;
}
