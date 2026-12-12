#ifndef SERVERDECK_KEM_API_H
#define SERVERDECK_KEM_API_H

#include <stddef.h>
#include <stdint.h>
#if defined(_WIN32)
#if defined(SERVERDECK_CRYPTO_BUILD)
#define SD_CRYPTO_API __declspec(dllexport)
#else
#define SD_CRYPTO_API __declspec(dllimport)
#endif
#else
#define SD_CRYPTO_API __attribute__((visibility("default")))
#endif
#ifdef __cplusplus
extern "C" {
#endif

/* Allocations are bounded and zero-initialized. Only free pointers returned here.
 * These functions are an internal FFI ABI, not a parser for untrusted addresses. */
SD_CRYPTO_API uint8_t* sd_crypto_alloc(size_t bytes);
SD_CRYPTO_API void sd_crypto_free(uint8_t* bytes);
SD_CRYPTO_API int sd_crypto_abi(void);

/* All buffers must be distinct and have exactly the declared fixed sizes.
 * Crypto/RNG failure clears size-validated outputs. Invalid buffer lengths are
 * rejected before dereferencing outputs. No secrets or diagnostics are logged. */
SD_CRYPTO_API int sd_kem_keypair(uint8_t* pk, size_t pklen,
                               uint8_t* sk, size_t sklen);
SD_CRYPTO_API int sd_kem_keypair_derand(uint8_t* pk, size_t pklen,
                                      uint8_t* sk, size_t sklen,
                                      const uint8_t* coins, size_t coinslen);
SD_CRYPTO_API int sd_kem_decapsulate(uint8_t* secret, size_t secretlen,
                                   const uint8_t* ct, size_t ctlen,
                                   const uint8_t* sk, size_t sklen);
/* Deterministic encapsulation supports offline known-answer/independent units.
 * Production client key establishment uses keypair + decapsulation only. */
SD_CRYPTO_API int sd_kem_encapsulate_derand(uint8_t* ct, size_t ctlen,
                                         uint8_t* secret, size_t secretlen,
                                         const uint8_t* pk, size_t pklen,
                                         const uint8_t* coins, size_t coinslen);
#ifdef __cplusplus
}
#endif
#endif
