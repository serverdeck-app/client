#pragma once
#include "pq_signature.h"
#include "release_catalog.h"
#include <stdexcept>
#include <string>

// Synthetic seed only. Never reads publisher keys; same signer used by isolated
// pending and update-service variants, not linked to any product target.
namespace sd::test {
struct PqUnitSigner {
  static std::string Hex(const uint8_t* bytes, size_t count) {
    std::string result; constexpr char digits[] = "0123456789abcdef";
    for (size_t i = 0; i < count; ++i) { result += digits[bytes[i] >> 4]; result += digits[bytes[i] & 15]; }
    return result;
  }
  updates::Policy Policy() const {
    const uint8_t seed[32]{}; uint8_t publicKey[SD_MLDSA65_PUBLIC_BYTES]{};
    if (sd_mldsa65_public_from_seed(publicKey, sizeof(publicKey), seed, sizeof(seed)))
      throw std::runtime_error("PQ_UNIT_PUBLIC");
    return updates::ParsePolicy("{\"schema\":2,\"endpoint\":\"https://updates.example/stable\",\"downloadHosts\":[\"assets.example\"],"
      "\"storeFormat\":2,\"keys\":[{\"id\":\"pq-unit\",\"mldsa65\":\"" + Hex(publicKey, sizeof(publicKey)) + "\"}]}");
  }
  std::string Envelope(const std::string& payload) const {
    const uint8_t seed[32]{}; uint8_t signature[SD_MLDSA65_SIGNATURE_BYTES]{};
    if (sd_mldsa65_sign_seed(signature, sizeof(signature), reinterpret_cast<const uint8_t*>(payload.data()),
        payload.size(), seed, sizeof(seed))) throw std::runtime_error("PQ_UNIT_SIGN");
    return "SDCATALOG003\npq-unit\n" + Hex(signature, sizeof(signature)) + '\n' + payload;
  }
  std::string Catalog(const std::string& records, int count = 1) const {
    return Envelope("SDRELEASES002\n99990\n" + std::to_string(count) + '\n' + records);
  }
  std::string Catalog(const updates::Release& release, bool = false) const {
    return Catalog(release.version.text + "\nwindows-x64\n1\n2\n99900\n" + std::to_string(release.setupSize) + '\n' +
      release.setupHash + '\n' + std::to_string(release.appSize) + '\n' + release.appHash + '\n' + release.url + "\n0KLQtdGB0YI=\n");
  }
};
}  // namespace sd::test
