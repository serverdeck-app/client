#ifndef SERVERDECK_PQ_SIGNATURE_H
#define SERVERDECK_PQ_SIGNATURE_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
enum { SD_MLDSA65_PUBLIC_BYTES = 1952, SD_MLDSA65_SIGNATURE_BYTES = 3309,
       SD_MLDSA65_SEED_BYTES = 32, SD_PQ_MAX_PAYLOAD = 128 * 1024 };
/* Pure ML-DSA-65, fixed FIPS204 context ServerDeck.UpdateCatalog/3.
 * Exact sizes required; disjoint valid buffers are caller-owned. */
int sd_mldsa65_public_from_seed(uint8_t* public_key, size_t public_length,
                              const uint8_t* seed, size_t seed_length);
int sd_mldsa65_sign_seed(uint8_t* signature, size_t signature_length,
                        const uint8_t* message, size_t message_length,
                        const uint8_t* seed, size_t seed_length);
int sd_mldsa65_verify(const uint8_t* public_key, size_t public_length,
                     const uint8_t* signature, size_t signature_length,
                     const uint8_t* message, size_t message_length);
#ifdef __cplusplus
}
#endif
#endif
