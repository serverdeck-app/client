#include "pq_signature.h"
#include "pq_random.h"
#include "mldsa_native.h"

static const uint8_t context[] = "ServerDeck.UpdateCatalog/3";

int sd_mldsa65_public_from_seed(uint8_t* public_key, size_t public_length,
                              const uint8_t* seed, size_t seed_length) {
  uint8_t secret_key[4032];
  int result;
  if (!public_key || !seed || public_length != 1952 || seed_length != 32)
    return -1;
  result = serverdeck_mldsa65_keypair_internal(public_key, secret_key, seed);
  sd_crypto_wipe(secret_key, sizeof(secret_key));
  if (result) sd_crypto_wipe(public_key, public_length);
  return result;
}
int sd_mldsa65_sign_seed(uint8_t* signature, size_t signature_length,
                        const uint8_t* message, size_t message_length,
                        const uint8_t* seed, size_t seed_length) {
  uint8_t secret_key[4032], public_key[1952];
  int result;
  if (!signature || !message || !seed || signature_length != 3309 ||
      seed_length != 32 || !message_length || message_length > SD_PQ_MAX_PAYLOAD)
    return -1;
  result = serverdeck_mldsa65_keypair_internal(public_key, secret_key, seed);
  if (!result)
    result = serverdeck_mldsa65_signature(signature, message, message_length,
                                         context, sizeof(context) - 1, secret_key);
  sd_crypto_wipe(secret_key, sizeof(secret_key));
  sd_crypto_wipe(public_key, sizeof(public_key));
  if (result) sd_crypto_wipe(signature, signature_length);
  return result;
}
#if defined(__GNUC__)
__attribute__((visibility("default")))
#endif
int sd_mldsa65_verify(const uint8_t* public_key, size_t public_length,
                     const uint8_t* signature, size_t signature_length,
                     const uint8_t* message, size_t message_length) {
  if (!public_key || !signature || !message || public_length != 1952 ||
      signature_length != 3309 || !message_length ||
      message_length > SD_PQ_MAX_PAYLOAD) return -1;
  return serverdeck_mldsa65_verify(signature, message, message_length,
                                  context, sizeof(context) - 1, public_key);
}
