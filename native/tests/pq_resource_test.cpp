#include "build_identity.h"
#include "github_releases.h"
#include "setup_package.h"
#include "security.h"
#include <functional>
#include <fstream>
#include <iostream>
#include <iterator>
#include <vector>

namespace {
void Require(bool ok) { if (!ok) throw std::runtime_error("PQ_RESOURCE_UNIT"); }
struct DataModule {
  HMODULE value;
  explicit DataModule(const std::filesystem::path& path) : value(LoadLibraryExW(path.c_str(), nullptr,
      LOAD_LIBRARY_AS_DATAFILE_EXCLUSIVE | LOAD_LIBRARY_AS_IMAGE_RESOURCE)) { Require(value != nullptr); }
  ~DataModule() { FreeLibrary(value); }
};
sd::install::Identity Identity(const std::filesystem::path& path) {
  std::ifstream file(path, std::ios::binary); Require(file.is_open());
  const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(file)), {});
  Require(!bytes.empty());
  return {bytes.size(), sd::Sha256(bytes.data(), bytes.size())};
}
void Reject(const std::function<void()>& operation, const char* code = nullptr) {
  try { operation(); }
  catch (const sd::updates::Failure& error) { Require(!code || std::string(error.what()) == code); return; }
  throw std::runtime_error("PQ_RESOURCE_ACCEPTED_INVALID");
}
}
#ifdef SERVERDECK_LEGACY_MIGRATION_HELPER
int wmain(int argc, wchar_t** argv) {
  try {
    Require(argc == 5);
    const std::filesystem::path canonical = argv[1], legacy = argv[2], foreign = argv[3], dual = argv[4];
    DataModule setup(canonical), old(legacy);
    const sd::install::LoadedSetup helper(setup.value, canonical);
    Require(helper.package().version == sd::updates::ParseVersion("0.9.9"));
    const auto policy = sd::install::ReadInstallerPolicy(setup.value, legacy, Identity(legacy));
    Require(policy.authority == sd::updates::CatalogAuthority::legacyBootstrap &&
      policy.endpoint == sd::updates::kGitHubLatest);
    Reject([&] { sd::install::ReadInstallerPolicy(setup.value, foreign, Identity(foreign)); }, "SOURCE_UNTRUSTED");
    Reject([&] { sd::install::ReadInstallerPolicy(setup.value, dual, Identity(dual)); }, "SOURCE_UNTRUSTED");
    Reject([&] { sd::install::ReadInstallerPolicy(setup.value, canonical, Identity(canonical)); });
    Reject([&] { sd::install::ReadInstallerPolicy(setup.value, legacy, Identity(foreign)); }, "SOURCE_CHANGED");
    Reject([&] { sd::install::ReadInstallerPolicy(old.value, legacy, Identity(legacy)); }, "SOURCE_UNTRUSTED");
    std::cout << "canonical migration setup reuses the installed legacy channel with unchanged signing authority\n";
    return 0;
  } catch (const std::exception& error) { std::cerr << error.what() << '\n'; return 1; }
}
#else
int wmain(int argc, wchar_t** argv) {
  int phase = 0;
  try {
    Require(argc == 5);
    const std::filesystem::path dual = argv[1], legacy = argv[2], corrupt = argv[3], foreign = argv[4];
    DataModule trusted(dual), old(legacy), malformed(corrupt);
    phase = 1;
    const auto own = sd::install::ReadEmbeddedPolicy(trusted.value);
    Require(own && own->authority == sd::updates::CatalogAuthority::pq);
    Require(!sd::install::ReadEmbeddedPolicy(old.value));
    phase = 2;
    const auto original = sd::install::ReadEmbeddedLegacyPolicy(trusted.value);
    Require(original && original->authority == sd::updates::CatalogAuthority::legacyBootstrap);
    // The unchanged old admission sees the same bounded schema1 resource.
    Require(sd::updates::ParseLegacyPolicy(original->sourceBytes).sourceBytes == original->sourceBytes);
    phase = 3;
    Require(sd::install::ReadFilePolicy(dual, Identity(dual))->authority == sd::updates::CatalogAuthority::pq);
    phase = 4;
    Require(!sd::install::ReadFilePolicy(legacy, Identity(legacy)));
    Reject([&] { sd::install::ReadFileLegacyPolicy(dual, Identity(dual)); }, "SOURCE_UNTRUSTED");
    phase = 5;
    Require(sd::install::ReadInstallerPolicy(trusted.value, legacy, Identity(legacy)).authority ==
      sd::updates::CatalogAuthority::legacyBootstrap);
    phase = 6;
    Require(sd::install::ReadInstallerPolicy(trusted.value, dual, Identity(dual)).authority ==
      sd::updates::CatalogAuthority::pq);
    Reject([&] { sd::install::ReadInstallerPolicy(trusted.value, foreign, Identity(foreign)); }, "SOURCE_UNTRUSTED");
    Reject([&] { sd::install::ReadInstallerPolicy(trusted.value, corrupt, Identity(corrupt)); });
    Reject([&] { sd::install::ReadInstallerPolicy(trusted.value, legacy, Identity(dual)); }, "SOURCE_CHANGED");
    Reject([&] { sd::install::ReadInstallerPolicy(old.value, legacy, Identity(legacy)); }, "SOURCE_UNTRUSTED");
    Reject([&] { sd::install::ReadEmbeddedPolicy(malformed.value); });
    phase = 7;
    const auto version = sd::updates::ParseVersion("0.9.9");
    // Historical resource validation returns only manifest identity, not roots.
    sd::install::ValidateEmbeddedSetup(legacy, version, {});
    sd::install::ValidateEmbeddedSetup(dual, version, {});
    Reject([&] { sd::install::ValidateEmbeddedSetup(corrupt, version, {}); });
    phase = 8;
    sd::install::LoadedSetup ownSetup(trusted.value, dual);
    Require(ownSetup.package().version == version);
    Reject([&] { sd::install::LoadedSetup rejected(old.value, legacy); });
    std::cout << "PQ-only admission/legacy bootstrap/historical structural resource units passed\n";
    return 0;
  } catch (const std::exception& error) { std::cerr << "phase " << phase << ": " << error.what() << '\n'; return 1; }
}
#endif
