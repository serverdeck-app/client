#include "kem_api.h"
#include "mlkem_native.h"
#include <stdlib.h>
#include <string.h>
#include "pq_random.h"

#define SD_CRYPTO_MAX_ALLOC (1024u * 1024u)

uint8_t* sd_crypto_alloc(size_t bytes) {
  size_t* block;
  if (!bytes || bytes > SD_CRYPTO_MAX_ALLOC) return NULL;
  block = (size_t*)calloc(1, sizeof(size_t) + bytes);
  if (!block) return NULL;
  *block = bytes;
  return (uint8_t*)(block + 1);
}
void sd_crypto_free(uint8_t* bytes) {
  size_t* block;
  size_t size;
  if (!bytes) return;
  block = ((size_t*)bytes) - 1;
  size = *block;
  sd_crypto_wipe(block, sizeof(size_t) + size);
  free(block);
}
int sd_crypto_abi(void) { return 1; }

int sd_kem_keypair_derand(uint8_t* pk, size_t pklen, uint8_t* sk,
                         size_t sklen, const uint8_t* coins, size_t coinslen) {
  int result;
  if (!pk || !sk || !coins || pklen != 1184 || sklen != 2400 || coinslen != 64)
    return -1;
  result = serverdeck_mlkem768_keypair_derand(pk, sk, coins);
  if (result) { sd_crypto_wipe(pk, pklen); sd_crypto_wipe(sk, sklen); }
  return result;
}
int sd_kem_keypair(uint8_t* pk, size_t pklen, uint8_t* sk, size_t sklen) {
  uint8_t coins[64];
  int result = -1;
  if (!pk || !sk || pklen != 1184 || sklen != 2400) return -1;
  if (!sd_random_bytes(coins, sizeof(coins)))
    result = sd_kem_keypair_derand(pk, pklen, sk, sklen, coins, sizeof(coins));
  sd_crypto_wipe(coins, sizeof(coins));
  if (result) { sd_crypto_wipe(pk, pklen); sd_crypto_wipe(sk, sklen); }
  return result;
}
int sd_kem_decapsulate(uint8_t* secret, size_t secretlen, const uint8_t* ct,
                      size_t ctlen, const uint8_t* sk, size_t sklen) {
  int result;
  if (!secret || !ct || !sk || secretlen != 32 || ctlen != 1088 || sklen != 2400)
    return -1;
  result = serverdeck_mlkem768_dec(secret, ct, sk);
  if (result) sd_crypto_wipe(secret, secretlen);
  return result;
}
int sd_kem_encapsulate_derand(uint8_t* ct, size_t ctlen, uint8_t* secret,
                            size_t secretlen, const uint8_t* pk, size_t pklen,
                            const uint8_t* coins, size_t coinslen) {
  int result;
  if (!ct || !secret || !pk || !coins || ctlen != 1088 || secretlen != 32 ||
      pklen != 1184 || coinslen != 32) return -1;
  result = serverdeck_mlkem768_enc_derand(ct, secret, pk, coins);
  if (result) { sd_crypto_wipe(ct, ctlen); sd_crypto_wipe(secret, secretlen); }
  return result;
}
