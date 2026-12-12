#ifndef SERVERDECK_PQ_RANDOM_H
#define SERVERDECK_PQ_RANDOM_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int sd_random_bytes(uint8_t* output, size_t length);
void sd_crypto_wipe(void* data, size_t length);
#ifdef __cplusplus
}
#endif
#endif
