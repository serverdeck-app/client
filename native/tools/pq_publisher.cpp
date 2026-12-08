#include "pq_signature.h"
#include "pq_random.h"
#include <windows.h>
#include <algorithm>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <vector>

namespace {
[[noreturn]] void Invalid() { throw std::runtime_error("PQ_OPERATION_FAILED"); }
struct Handle {
  HANDLE value = INVALID_HANDLE_VALUE;
  explicit Handle(HANDLE handle) : value(handle) { if (value == INVALID_HANDLE_VALUE) Invalid(); }
  ~Handle() { CloseHandle(value); }
};
std::filesystem::path CheckedPath(const wchar_t* input) {
  const auto path = std::filesystem::absolute(input).lexically_normal();
  for (auto part = path; !part.empty();) {
    const auto attributes = GetFileAttributesW(part.c_str());
    if (attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_REPARSE_POINT)) Invalid();
    const auto parent = part.parent_path(); if (parent == part) break; part = parent;
  }
  return path;
}
std::vector<uint8_t> Read(const std::filesystem::path& path, size_t maximum, size_t exact = 0) {
  Handle file(CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
    FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_SEQUENTIAL_SCAN, nullptr));
  BY_HANDLE_FILE_INFORMATION info{}; LARGE_INTEGER size{};
  if (!GetFileInformationByHandle(file.value, &info) ||
      (info.dwFileAttributes & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY)) ||
      !GetFileSizeEx(file.value, &size) || size.QuadPart <= 0 ||
      static_cast<uint64_t>(size.QuadPart) > maximum ||
      (exact && static_cast<uint64_t>(size.QuadPart) != exact)) Invalid();
  std::vector<uint8_t> bytes(static_cast<size_t>(size.QuadPart));
  size_t offset = 0;
  while (offset < bytes.size()) {
    DWORD count = 0;
    if (!ReadFile(file.value, bytes.data() + offset,
        static_cast<DWORD>(bytes.size() - offset), &count, nullptr) || !count) {
      sd_crypto_wipe(bytes.data(), bytes.size()); Invalid();
    }
    offset += count;
  }
  return bytes;
}
void Write(const std::filesystem::path& path, const std::vector<uint8_t>& bytes) {
  if (std::filesystem::exists(path)) { if (Read(path, bytes.size(), bytes.size()) != bytes) Invalid(); return; }
  bool created = false;
  try {
    {
      Handle file(CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
        FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_WRITE_THROUGH, nullptr));
      created = true; DWORD count = 0;
      if (!WriteFile(file.value, bytes.data(), static_cast<DWORD>(bytes.size()), &count, nullptr) ||
          count != bytes.size() || !FlushFileBuffers(file.value)) Invalid();
    }
  } catch (...) {
    if (created) DeleteFileW(path.c_str());
    throw;
  }
}
void Payload(const std::vector<uint8_t>& bytes) {
  const char prefix[] = "SDRELEASES002\n";
  if (bytes.size() <= sizeof(prefix) - 1 || bytes.back() != '\n' ||
      std::memcmp(bytes.data(), prefix, sizeof(prefix) - 1) ||
        std::any_of(bytes.begin(), bytes.end(), [](uint8_t c) { return (c < 32 && c != '\n') || c > 126; })) Invalid();
}
struct Secret {
  std::vector<uint8_t> bytes;
  ~Secret() { sd_crypto_wipe(bytes.data(), bytes.size()); }
};
}

int wmain(int argc, wchar_t** argv) {
  try {
    if (argc == 2 && std::wstring(argv[1]) == L"--version") {
      std::cout << "ServerDeck PQ publisher ABI1 ML-DSA-65 Pure context26\n"; return 0;
    }
    if (argc != 4 && argc != 5) Invalid();
    const auto command = std::wstring(argv[1]);
    const auto first = CheckedPath(argv[2]), second = CheckedPath(argv[3]);
    if (command == L"public" && argc == 4) {
      const Secret seed{Read(first, 32, 32)};
      std::vector<uint8_t> key(SD_MLDSA65_PUBLIC_BYTES);
      if (sd_mldsa65_public_from_seed(key.data(), key.size(), seed.bytes.data(), seed.bytes.size())) Invalid();
      Write(second, key); return 0;
    }
    if (argc != 5) Invalid(); const auto third = CheckedPath(argv[4]);
    const auto message = Read(second, SD_PQ_MAX_PAYLOAD); Payload(message);
    if (command == L"sign") {
      const Secret seed{Read(first, 32, 32)};
      std::vector<uint8_t> signature(SD_MLDSA65_SIGNATURE_BYTES);
      if (sd_mldsa65_sign_seed(signature.data(), signature.size(), message.data(), message.size(),
          seed.bytes.data(), seed.bytes.size())) Invalid();
      Write(third, signature); return 0;
    }
    if (command == L"verify") {
      const auto key = Read(first, SD_MLDSA65_PUBLIC_BYTES, SD_MLDSA65_PUBLIC_BYTES);
      const auto signature = Read(third, SD_MLDSA65_SIGNATURE_BYTES, SD_MLDSA65_SIGNATURE_BYTES);
      if (sd_mldsa65_verify(key.data(), key.size(), signature.data(), signature.size(),
          message.data(), message.size())) Invalid();
      return 0;
    }
    Invalid();
  } catch (...) {
    // Neither exception text, paths nor any secret bytes leave this boundary.
    std::cerr << "PQ signing operation failed.\n"; return 1;
  }
}
