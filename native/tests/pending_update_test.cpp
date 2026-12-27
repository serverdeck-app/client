#include "pending_update.h"
#include "update_service.h"
#include "startup_update.h"
#include "scheduled_update.h"
#include "update_resume.h"
#include "update_opening_prompt.h"
#include "build_identity.h"
#include "setup_package.h"
#include "mcp_json.h"
#include <bcrypt.h>
#include "pq_unit_signer.h"
#include <algorithm>
#include <cstring>
#include <exception>
#include <fstream>
#include <iostream>
#include <string_view>

namespace {
void Require(bool value, const char* reason) { if (!value) throw std::runtime_error(reason); }
template<class F> void Reject(F action, const char* code) {
  try { action(); } catch (const sd::updates::Failure& error) {
    if (std::string(error.what()) != code) throw std::runtime_error(std::string("wrong rejection: ") + error.what() + " expected " + code);
    return;
  }
  throw std::runtime_error("invalid pending operation accepted");
}
struct Interrupted {};
struct LegacySigner {
  BCRYPT_ALG_HANDLE algorithm = nullptr; BCRYPT_KEY_HANDLE key = nullptr;
  LegacySigner() {
    Require(BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_ECDSA_P256_ALGORITHM, nullptr, 0) >= 0, "algorithm");
    Require(BCryptGenerateKeyPair(algorithm, &key, 256, 0) >= 0 && BCryptFinalizeKeyPair(key, 0) >= 0, "key");
  }
  ~LegacySigner() { if (key) BCryptDestroyKey(key); if (algorithm) BCryptCloseAlgorithmProvider(algorithm, 0); }
  static std::string Hex(const uint8_t* bytes, size_t size) {
    std::string result; constexpr char hex[] = "0123456789abcdef";
    for (size_t i = 0; i < size; ++i) { result += hex[bytes[i] >> 4]; result += hex[bytes[i] & 15]; }
    return result;
  }
  sd::updates::Policy Policy() {
    uint8_t blob[72]{}; ULONG length = 0;
    Require(BCryptExportKey(key, nullptr, BCRYPT_ECCPUBLIC_BLOB, blob, 72, &length, 0) >= 0 && length == 72, "public");
    return sd::updates::ParseLegacyPolicy("{\"schema\":1,\"endpoint\":\"https://updates.example/stable\",\"downloadHosts\":[\"assets.example\"],"
      "\"storeFormat\":2,\"keys\":[{\"id\":\"unit\",\"p256\":\"" + Hex(blob + 8, 64) + "\"}]}");
  }
  std::string Catalog(const sd::updates::Release& release, bool staticCatalog = false) {
    const auto header = staticCatalog ? "SDRELEASES002\n99990\n1\n" : "SDRELEASES001\n99990\n100100\n1\n";
    const auto bytes = header + release.version.text + "\nwindows-x64\n1\n2\n99900\n" +
      std::to_string(release.setupSize) + '\n' + release.setupHash + '\n' + std::to_string(release.appSize) + '\n' +
      release.appHash + '\n' + release.url + "\n0KLQtdGB0YI=\n";
    const auto hash = sd::Sha256(reinterpret_cast<const uint8_t*>(bytes.data()), bytes.size());
    uint8_t digest[32]{}; for (size_t i = 0; i < 32; ++i) digest[i] = static_cast<uint8_t>(std::stoul(hash.substr(i * 2, 2), nullptr, 16));
    uint8_t signature[64]{}; ULONG length = 0;
    Require(BCryptSignHash(key, nullptr, digest, 32, signature, 64, &length, 0) >= 0 && length == 64, "signature");
    return std::string(staticCatalog ? "SDCATALOG002\nunit\n" : "SDCATALOG001\nunit\n") + Hex(signature, 64) + '\n' + bytes;
  }
};

#ifdef SERVERDECK_PQ_TEST_CATALOG
using Signer = sd::test::PqUnitSigner;
#else
using Signer = LegacySigner;
#endif
struct Transport : sd::updates::ArtifactTransport {
  std::string body; int requests = 0;
  struct Request : sd::updates::ArtifactRequest {
    std::string body; size_t offset = 0;
    explicit Request(std::string bytes) : body(std::move(bytes)) {}
    sd::updates::ArtifactHeaders Start(uint64_t, const std::atomic<bool>&) override { return {200, {}, {}}; }
    size_t Read(uint8_t* out, size_t capacity, uint64_t, const std::atomic<bool>&) override {
      const auto count = std::min(capacity, body.size() - offset); if (count) std::memcpy(out, body.data() + offset, count);
      offset += count; return count;
    }
  };
  std::unique_ptr<sd::updates::ArtifactRequest> Open(const std::string&) override { ++requests; return std::make_unique<Request>(body); }
};
sd::updates::Release MakeRelease(const char* version, const std::string& setup) {
  sd::updates::Release result; result.version = sd::updates::ParseVersion(version); result.platform = "windows-x64";
  result.bootstrapAbi = 1; result.storeFormat = 2; result.published = 99900; result.notes = "Тест";
  result.setupSize = setup.size(); result.setupHash = sd::Sha256(reinterpret_cast<const uint8_t*>(setup.data()), setup.size());
  const std::string app = "synthetic app"; result.appSize = app.size();
  result.appHash = sd::Sha256(reinterpret_cast<const uint8_t*>(app.data()), app.size());
#ifdef SERVERDECK_PQ_TEST_CATALOG
  result.url = "https://github.com/serverdeck-app/client/releases/download/v" + result.version.text + "/ServerDeckSetup.exe";
#else
  result.url = "https://assets.example/setup.exe";
#endif
  return result;
}
struct Registration : sd::install::Registration {
  std::optional<sd::install::Installation> record;
  void CheckOwnership() override {}
  void SetRecoveryLink() override {}
  void CheckStartup() override {}
  void SetStartup() override {}
  bool StartupMatches() override { return true; }
  void RemoveStartup() override {}
  void SetUpdateSchedule(bool, bool) override {}
  void Set(const sd::install::Installation& value) override { record = value; }
  bool Matches(const sd::install::Installation& value) override {
    return record && record->sid == value.sid && record->version == value.version && record->app == value.app && record->setup == value.setup;
  }
  void Remove() override { record.reset(); }
  void RemoveRecoveryLink() override {}
};
struct Launch : sd::install::HandoffPort {
  DWORD result = WAIT_OBJECT_0; int calls = 0;
  std::wstring arguments;
  bool failSpawn = false;
  std::function<void()> beforeReady;
  std::unique_ptr<sd::Handle> permit;
  std::unique_ptr<sd::Handle> Spawn(const std::filesystem::path&, const std::wstring& command, const std::array<HANDLE, 5>& handles) override {
    ++calls; HANDLE process = nullptr;
    arguments = command;
    if (failSpawn) throw sd::updates::Failure("HANDOFF_FAILED");
    HANDLE readOnlyPermit = nullptr;
    Require(DuplicateHandle(GetCurrentProcess(), handles[4], GetCurrentProcess(), &readOnlyPermit, SYNCHRONIZE, FALSE, 0) != FALSE,
      "fake permit observer");
    permit = std::make_unique<sd::Handle>(readOnlyPermit);
    Require(DuplicateHandle(GetCurrentProcess(), GetCurrentProcess(), GetCurrentProcess(), &process, SYNCHRONIZE, FALSE, 0) != FALSE, "fake process handle");
    return std::make_unique<sd::Handle>(process);
  }
  DWORD WaitReady(HANDLE, HANDLE, DWORD timeout) override {
    Require(timeout == 3000, "startup readiness deadline");
    if (beforeReady) beforeReady();
    return result;
  }
};
struct Source : sd::updates::CatalogSource {
  std::string bytes, failure; int calls = 0;
  sd::updates::PendingValidation validation;
  std::function<void()> duringFetch;
  std::string Fetch(const std::atomic<bool>&) override {
    ++calls;
    if (duringFetch) duringFetch();
    if (!failure.empty()) throw sd::updates::Failure(failure.c_str());
    return bytes;
  }
  sd::updates::CatalogWithPendingValidation FetchWithPending(const sd::updates::Release&,
      const std::atomic<bool>& cancel, const std::string&) override {
    return {Fetch(cancel), validation, {}, {}};
  }
};
std::vector<uint8_t> ResourceFixture() {
  std::vector<uint8_t> bytes(1536);
  const auto put = [&](size_t offset, const auto& value) { std::memcpy(bytes.data() + offset, &value, sizeof(value)); };
  IMAGE_DOS_HEADER dos{}; dos.e_magic = IMAGE_DOS_SIGNATURE; dos.e_lfanew = 128; put(0, dos);
  const DWORD signature = IMAGE_NT_SIGNATURE; put(128, signature);
  IMAGE_FILE_HEADER file{}; file.Machine = IMAGE_FILE_MACHINE_AMD64; file.NumberOfSections = 1; file.SizeOfOptionalHeader = sizeof(IMAGE_OPTIONAL_HEADER64); put(132, file);
  IMAGE_OPTIONAL_HEADER64 optional{}; optional.Magic = IMAGE_NT_OPTIONAL_HDR64_MAGIC; optional.SizeOfHeaders = 512;
  optional.NumberOfRvaAndSizes = IMAGE_NUMBEROF_DIRECTORY_ENTRIES; optional.DataDirectory[IMAGE_DIRECTORY_ENTRY_RESOURCE] = {4096, 1024}; put(152, optional);
  IMAGE_SECTION_HEADER section{}; section.VirtualAddress = 4096; section.PointerToRawData = 512; section.SizeOfRawData = 1024; put(392, section);
  IMAGE_RESOURCE_DIRECTORY directory{}; directory.NumberOfIdEntries = 1; put(512, directory);
  IMAGE_RESOURCE_DIRECTORY_ENTRY entry{}; entry.Name = 10; entry.DataIsDirectory = 1; entry.OffsetToDirectory = 32; put(528, entry);
  directory = {}; directory.NumberOfNamedEntries = 1; put(544, directory);
  entry = {}; entry.NameIsString = 1; entry.NameOffset = 128; entry.DataIsDirectory = 1; entry.OffsetToDirectory = 64; put(560, entry);
  directory = {}; directory.NumberOfIdEntries = 1; put(576, directory);
  entry = {}; entry.Name = 1033; entry.OffsetToData = 96; put(592, entry);
  const std::string text = "SDBUILD001\n0.2.0\n";
  IMAGE_RESOURCE_DATA_ENTRY data{}; data.OffsetToData = 4096 + 192; data.Size = static_cast<DWORD>(text.size()); put(608, data);
  const std::wstring name = L"SERVERDECK_BUILD_V1"; const WORD count = static_cast<WORD>(name.size()); put(640, count);
  std::memcpy(bytes.data() + 642, name.data(), name.size() * sizeof(wchar_t)); std::memcpy(bytes.data() + 704, text.data(), text.size());
  return bytes;
}
}
#ifdef SERVERDECK_PQ_TEST_CATALOG
int wmain(int argc, wchar_t** argv) {
#else
int main() {
#endif
  using namespace sd::updates;
  std::filesystem::path root;
  try {
    wchar_t temp[32768]{}; Require(GetTempPathW(32768, temp) != 0, "temp");
    root = std::filesystem::path(temp) / (L"ServerDeckPendingUnit-" + sd::Uuid()); sd::SecureDirectory(root);
    Signer signer;
#ifdef SERVERDECK_PQ_TEST_CATALOG
    Require(argc == 2, "installed resource fixture required");
    const std::filesystem::path installedImage(argv[1]);
    std::ifstream imageFile(installedImage, std::ios::binary);
    const std::vector<uint8_t> imageBytes((std::istreambuf_iterator<char>(imageFile)), {});
    const sd::install::Identity identity{imageBytes.size(), sd::Sha256(imageBytes.data(), imageBytes.size())};
    const auto installedPolicy = sd::install::ReadFilePolicy(installedImage, identity);
    Require(installedPolicy && installedPolicy->authority == CatalogAuthority::pq, "installed PQ authority");
    const auto policy = *installedPolicy;
#else
    const auto policy = signer.Policy();
#endif
    const std::string oldBytes = "verified old synthetic setup", newBytes(131073, 'n');
    const auto old = MakeRelease("0.2.0", oldBytes), next = MakeRelease("0.3.0", newBytes);
    const auto oldCatalog = signer.Catalog(old), newCatalog = signer.Catalog(next);
#ifdef SERVERDECK_PQ_TEST_CATALOG
    {
      const auto scenario = root / L"pq-authority-reject-legacy"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      const auto validator = [](const std::filesystem::path&, const Version&, const sd::install::Identity&) {};
      PendingStore pqStore(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const PendingCommit commit = [](const PendingConsent&, const PendingWrite& write) { write([] {}); };
      const auto ready = pqStore.Download(old, oldCatalog, 100000, transport, cancel, commit);
      sd::install::Files files(paths); const auto consent = files.ReadRecord(L"pending/consent.v1");
      auto corrupt = oldCatalog; corrupt.back() = 'x'; const auto requests = transport.requests;
      Reject([&] { pqStore.Download(old, corrupt, 100000, transport, cancel, commit); }, "INVALID_CATALOG");
      Require(transport.requests == requests && files.ReadRecord(L"pending/consent.v1") == consent,
        "bad003 touched pending or transferred bytes");
      // Valid legacy002 stays signed and intact, but cannot become installed-PQ authority.
      LegacySigner legacy; auto legacyPolicy = legacy.Policy(); legacyPolicy.downloadHosts.push_back("github.com");
      const auto legacyCatalog = legacy.Catalog(old, true);
      Require(ParseCatalog(legacyCatalog, legacyPolicy, 100000).protocol == 2, "valid002 fixture");
      Reject([&] { pqStore.Download(old, legacyCatalog, 100000, transport, cancel, commit); }, "INVALID_CATALOG");
      Require(transport.requests == requests && files.ReadRecord(L"pending/consent.v1") == consent &&
        pqStore.Restore()->consent.id == ready.consent.id, "legacy002 replaced PQ consent");
      // Persist002 using its explicit authority, then reopen with installed-PQ roots.
      const auto legacyScenario = root / L"old-pending-new-roots"; sd::SecureDirectory(legacyScenario);
      const sd::install::Paths legacyPaths{legacyScenario / L"install", legacyScenario / L"data", legacyScenario / L"programs", sd::UserSid()};
      PendingStore oldStore(legacyPaths, legacyPolicy, validator);
      const auto oldReady = oldStore.Download(old, legacyCatalog, 100000, transport, cancel, commit);
      sd::install::Files oldFiles(legacyPaths); const auto oldConsent = oldFiles.ReadRecord(L"pending/consent.v1");
      PendingStore currentStore(legacyPaths, policy, validator);
      Reject([&] { currentStore.Restore(); }, "INVALID_CATALOG");
      Require(oldFiles.ReadRecord(L"pending/consent.v1") == oldConsent &&
        oldFiles.Inspect(PendingPath(oldReady.consent.slot, L"ServerDeckSetup.exe")) == oldReady.consent.setup,
        "PQ rejection deleted old signed bytes/consent");
    }
#endif
    {
      const auto scenario = root / L"static-catalog"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, [](const std::filesystem::path&, const Version&, const sd::install::Identity&) {});
      Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto catalog = signer.Catalog(old, true);
      const auto ready = store.Download(old, catalog, 100000 + 365 * 86400, transport, cancel,
        [](const PendingConsent&, const PendingWrite& write) { write([] {}); });
      const auto restored = store.Restore();
      Require(restored && restored->consent.id == ready.consent.id && restored->catalog == catalog &&
        SameIdentity(restored->release, old), "static catalog pending restoration failed");
    }
    const auto validator = [](const std::filesystem::path&, const Version&, const sd::install::Identity&) {};
    const PendingCommit commit = [](const PendingConsent&, const PendingWrite& write) { write([] {}); };
    {
      const auto image = sd::install::ModuleFile();
      const auto withResource = [&](const wchar_t* name, void* bytes, DWORD size) {
        const auto copy = root / name;
        std::filesystem::copy_file(image, copy);
        const auto update = BeginUpdateResourceW(copy.c_str(), FALSE);
        Require(update != nullptr, "open temporary resource fixture");
        const auto changed = UpdateResourceW(update, RT_RCDATA, L"SERVERDECK_AUTO_UPDATE_V1",
          MAKELANGID(LANG_ENGLISH, SUBLANG_ENGLISH_US), bytes, size);
        Require(EndUpdateResourceW(update, !changed) && changed, "update marker in temporary fixture");
        return copy;
      };
      const auto noResource = withResource(L"legacy-helper.exe", nullptr, 0);
      char terminated[] = "SD_AUTO_UPDATE_V1";
      const auto withTerminator = withResource(L"terminated-helper.exe", terminated, static_cast<DWORD>(sizeof(terminated)));
      Reject([&] { sd::install::RequireAutomaticSetupResource(withTerminator); }, "AUTO_HELPER_UNSUPPORTED");
      const auto readImage = [](const std::filesystem::path& path) {
        std::ifstream input(path, std::ios::binary);
        return std::string(std::istreambuf_iterator<char>(input), {});
      };
      const auto supported = readImage(image), unsupported = readImage(noResource);
      const auto modern = MakeRelease("0.3.0", supported), legacy = MakeRelease("0.2.0", unsupported);
      const auto modernCatalog = signer.Catalog(modern), legacyCatalog = signer.Catalog(legacy);
      const auto scenario = root / L"auto-resource"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      sd::install::Files files(paths);
      PendingStore store(paths, policy, validator); Transport transport; std::atomic<bool> cancel{false};
      transport.body = unsupported;
      Reject([&] { store.Download(legacy, legacyCatalog, 100000, transport, cancel, commit, {}, 7); }, "AUTO_HELPER_UNSUPPORTED");
      Require(!store.Restore() && !files.Exists(PendingPath(0, L"owner.v1")) &&
        !files.Exists(PendingPath(0, L"ServerDeckSetup.exe")), "unsupported automatic staging survived");
      transport.body = supported;
      const auto staged = store.Download(modern, modernCatalog, 100000, transport, cancel, commit, {}, 7);
      const auto automatic = store.Restore();
      Require(automatic && automatic->consent.id == staged.consent.id && automatic->consent.policyGeneration == 7,
        "authenticated automatic package failed to restore with its policy generation");
      transport.body = unsupported;
      Reject([&] { store.Download(legacy, legacyCatalog, 100000, transport, cancel, commit, {}, 7); }, "AUTO_HELPER_UNSUPPORTED");
      Require(store.Restore()->consent.id == staged.consent.id && !files.Exists(PendingPath(1, L"owner.v1")),
        "unsupported replacement displaced the prior prepared package or left staging");
      const auto manual = store.Download(legacy, legacyCatalog, 100000, transport, cancel, commit);
      Require(!manual.consent.policyGeneration && store.Restore()->consent.id == manual.consent.id,
        "resource is required for the manual path");
      const auto requests = transport.requests;
      Reject([&] { store.Download(modern, modernCatalog, 100000, transport, cancel, commit, {}, 7); }, "MANUAL_PENDING");
      Require(transport.requests == requests && store.Restore()->consent.id == manual.consent.id,
        "automatic download displaced the manual package");
      Require(store.RetireVerified(manual.consent, RetirementReason::revoked, commit, true),
        "could not persist missing latest setup requirement");
      const auto legacyFallback = MakeRelease("0.4.0", unsupported);
      const auto fallbackCatalog = signer.Catalog(legacyFallback);
      Reject([&] { store.Download(legacyFallback, fallbackCatalog, 100000, transport, cancel, commit); },
        "LEGACY_HELPER_UNSUPPORTED");
      Require(!store.Restore(), "legacy setup became ready while the latest setup was absent");
      transport.body = supported;
      const auto modernFallback = store.Download(modern, modernCatalog, 100000, transport, cancel, commit);
      Require(!modernFallback.consent.policyGeneration && store.Restore()->consent.id == modernFallback.consent.id,
        "capable fallback setup could not carry manual consent");
      const PendingSetupCommit setupCommit = [](const std::string&, const PendingWrite& write) { write([] {}); };
      store.ReconcileRetiredSetup(manual.release.version.text, false, nullptr, setupCommit);
      transport.body = unsupported;
      const auto recovered = store.Download(legacyFallback, fallbackCatalog, 100000, transport, cancel, commit);
      auto v1Spelling = EncodePending(recovered.consent);
      v1Spelling.insert(v1Spelling.find('{') + 1, " ");
      files.WriteRecord(L"pending/consent.v1", v1Spelling);
      store.ValidateSupportedSetup(recovered.consent);
      auto stale = recovered.consent;
      stale.id = sd::Utf8(sd::Uuid());
      Reject([&] { store.ValidateSupportedSetup(stale); }, "SOURCE_CHANGED");
      store.ReconcileRetiredSetup(manual.release.version.text, true, nullptr, setupCommit);
      {
        sd::install::Lease maintenance(paths, false);
        Reject([&] { store.RequireSupportedSetup(maintenance, recovered.consent); }, "LEGACY_HELPER_UNSUPPORTED");
        Require(store.Read(maintenance)->consent.id == recovered.consent.id,
          "guarding a previously staged legacy helper consumed its manual consent");
      }

      for (const auto* variant : {L"auto-apply", L"auto-revoked", L"auto-logoff", L"explicit-auto", L"tray-handoff",
          L"visible-spawn-refused", L"visible-outcome-io",
          L"scheduled-session", L"scheduled-mode", L"scheduled-parent",
          L"gui-visible-success", L"gui-visible-skip", L"gui-visible-revoked", L"gui-tray-success",
          L"gui-tray-failed", L"gui-tray-opening-failed",
          L"gui-activation-refused", L"gui-changed-transaction", L"gui-uninstalled",
          L"gui-missing-application", L"gui-missing-occupied-application", L"gui-directory-application",
          L"gui-mismatched-application", L"gui-mismatched-setup", L"gui-resized-setup",
          L"gui-locked-setup", L"gui-locked-occupied-setup", L"gui-locked-app-resized-setup",
          L"gui-locked-occupied-app-resized-setup", L"gui-unrecoverable"}) {
        const std::wstring_view caseName(variant);
        const bool revoke = caseName == L"auto-revoked", logoff = caseName == L"auto-logoff";
        const auto automaticRoot = root / variant; sd::SecureDirectory(automaticRoot);
        const sd::install::Paths automaticPaths{automaticRoot / L"install", automaticRoot / L"data", automaticRoot / L"programs", sd::UserSid()};
        const std::string app = "synthetic app", beforeSetup = "synthetic installed setup";
        const sd::install::Bytes payload{reinterpret_cast<const uint8_t*>(app.data()), app.size()};
        const sd::install::Package before{legacy.version, payload, {reinterpret_cast<const uint8_t*>(beforeSetup.data()), beforeSetup.size()}};
        const sd::install::Package offered{modern.version, payload, {reinterpret_cast<const uint8_t*>(supported.data()), supported.size()}};
        sd::install::Files automaticFiles(automaticPaths);
        Registration registration;
        {
          sd::install::Lease initialization(automaticPaths, true);
          sd::install::Executor executor(automaticFiles, initialization, registration, validator);
          executor.Apply(before, true);
        }
        PendingStore automaticPending(automaticPaths, policy, validator);
        const auto preferences = MakeFilePreferenceStore(automaticPaths);
        preferences->Save(WithUpdateMode(preferences->Load(), UpdateMode::automatic));
        transport.body = supported;
        const auto selected = automaticPending.Download(modern, modernCatalog, 100000, transport, cancel, commit, {}, 1);
        if (caseName == L"visible-outcome-io") {
          using namespace sd::install;
          auto lease = std::make_unique<Lease>(automaticPaths, true);
          Executor executor(automaticFiles, *lease, registration, validator);
          OutcomeStore outcomes(automaticPaths);
          const ApplyOutcome prior{sd::Utf8(sd::Uuid()), selected.consent.id, modern.version, selected.consent.app, selected.consent.setup,
            99999, ApplyState::failed, "TIMEOUT"};
          outcomes.Save(prior, *lease);
          auto lockedOutcome = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"update-apply-outcome.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(lockedOutcome->valid(), "could not lock outcome publication");
          Source source;
          source.failure = "NETWORK_UNAVAILABLE";
          std::exception_ptr deferred;
          try { ApplySelectedPending(executor, automaticPending, *lease, selected.consent, offered, policy, source, {}, {},
            PendingHandoffMode::automaticVisible, [] {}); }
          catch (const Failure& error) {
            Require(std::string_view(error.what()) == "STORAGE_IO", "unexpected apply failure");
            deferred = std::current_exception();
          }
          Require(deferred != nullptr, "locked outcome must delay visible finalization");
          const auto finalize = [&](const std::function<bool(const std::string&)>& retry) {
            try { std::rethrow_exception(deferred); }
            catch (const std::exception& error) {
              return ResolveVisiblePendingFailure(executor, automaticPending, *lease, selected.consent, error, retry);
            }
          };
          Require(!finalize([](const std::string&) { return false; }), "cancelled finalization authorized visible launch");
          const auto cancelledFinalization = outcomes.ReadCheck();
          Require(cancelledFinalization && cancelledFinalization->code == "STORAGE_IO" &&
            cancelledFinalization->pendingId == selected.consent.id && lease->Owns(automaticPaths, true),
            "cancelled finalization discarded the available check outcome or released authority");
          int writesRetried = 0;
          const auto finalized = finalize([&](const std::string& code) {
              const auto outcome = outcomes.ReadApply();
              Require(++writesRetried == 1 && code == "STORAGE_IO" && lease->Owns(automaticPaths, true) &&
                executor.Current()->version == before.version && outcome && outcome->attempt == prior.attempt,
                "visible outcome retry lost the old confirmed installation");
              lockedOutcome.reset();
              return true;
            });
          const auto outcome = outcomes.ReadApply();
          Require(finalized && !*finalized && writesRetried == 1 && source.calls == 1 &&
            outcome && outcome->code == "NETWORK_UNAVAILABLE" && !automaticFiles.Exists(L"journal.v1"),
            "retry reapplied the package or omitted the durable failure");
          auto earlyLock = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"update-apply-outcome.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(earlyLock->valid(), "could not lock outcome for pre-admission failure");
          int earlyRetries = 0;
          const auto earlyFinalized = ResolveVisiblePendingFailure(executor, automaticPending, *lease, selected.consent,
            Failure("SOURCE_UNTRUSTED"), [&](const std::string& code) {
              Require(++earlyRetries == 1 && code == "STORAGE_IO" && lease->Owns(automaticPaths, true) &&
                executor.Current()->version == before.version, "early failure retry lost verified installation");
              earlyLock.reset();
              return true;
            });
          const auto earlyOutcome = outcomes.ReadApply();
          Require(earlyFinalized && !*earlyFinalized && earlyRetries == 1 &&
            earlyOutcome && earlyOutcome->code == "SOURCE_UNTRUSTED" && earlyOutcome->consentId == selected.consent.id,
            "early retry lost the original diagnostic or package");
          const ResumeTime time{100000, 1000};
          const UpdateSession session{3, 18403};
          const auto lockCommit = [&] {
            auto handle = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"commit.v1").c_str(),
              GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(handle->valid(), "could not lock commit metadata");
            return handle;
          };
          auto lockedCommit = lockCommit();
          int markerRetries = 0;
          const auto marker = PrepareVisibleResumeAfterApply(executor, selected.consent, false, session, [&] { return time; },
            [&](const std::string& code) {
              Require(++markerRetries == 1 && code == "STORAGE_IO" && lease->Owns(automaticPaths, true),
                "initial commit verification did not retain the opening retry");
              lockedCommit.reset();
              return true;
            });
          Require(marker && markerRetries == 1, "initial marker proof was not retried");
          auto expired = *marker;
          expired.created.utc -= 120;
          ResumeStore(automaticPaths).Publish(*lease, expired);
          const auto oldMarker = automaticFiles.ReadRecord(L"update-resume.v1");
          auto lockedMarker = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"update-resume.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(lockedMarker->valid(), "could not prevent the expired marker from being replaced");
          lockedCommit = lockCommit();
          int opens = 0, openingRetries = 0;
          Launch unexpectedHandoff;
          const GuiRelaunchPorts ports{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
            [&](GuiLaunch launch, const std::string& attempt) {
              Lease probe(automaticPaths, true, 0);
              const auto written = ResumeStore(automaticPaths).ReadActive(probe, time).active;
              Require(launch == GuiLaunch::resumeVisible && attempt == marker->attempt && written &&
                written->attempt == attempt && written->commit == marker->commit && written->created.utc == time.utc &&
                written->mode == ResumeMode::visibleSkip && written->skip &&
                EncodePending(*written->skip) == EncodePending(selected.consent), "visible retry changed the exact skip marker");
              Executor reopened(automaticFiles, probe, registration, validator);
              StartupInvocation invocation;
              const GuiResumeRequest request{launch, attempt, [&] { return time; },
                [&] { return std::optional<UpdateSession>{session}; }};
              Require(PrepareGuiStartup(reopened, automaticPending, probe, automaticPaths, before.version,
                invocation, unexpectedHandoff, true, &request) == StartupAction::host && invocation.skip,
                "retry did not return to the former verified installation with the skip");
              ++opens;
            }, {}, [&](const std::string& code) {
              Require(++openingRetries <= 2 && code == "STORAGE_IO" && !opens, "temporary I/O was treated as a completed launch");
              if (openingRetries == 1) {
                lockedCommit.reset();
              } else {
                Reject([&] { Lease pendingMaintenance(automaticPaths, false, 0); }, "BUSY");
                const sd::Handle competingOwner(CreateFileW((automaticPaths.data / L"owner.lock").c_str(),
                  GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
                Require(!competingOwner.valid() && GetLastError() == ERROR_SHARING_VIOLATION,
                  "marker publication released the owner before it succeeded");
                const auto stillFailed = outcomes.ReadApply();
                Require(automaticFiles.ReadRecord(L"update-resume.v1") == oldMarker && stillFailed &&
                  stillFailed->attempt == marker->attempt && stillFailed->code == earlyOutcome->code &&
                  !automaticFiles.Exists(L"journal.v1"), "failed replacement changed the live marker or update result");
                lockedMarker.reset();
              }
              return true;
            }};
          Require(RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), *marker, selected.consent, ports) &&
            opens == 1 && openingRetries == 2 && source.calls == 1 && !unexpectedHandoff.calls,
            "opening retry reran maintenance or lost visible recovery");

          lease = std::make_unique<Lease>(automaticPaths, true, 0);
          Executor interrupted(automaticFiles, *lease, registration, validator, [&](const char* stage) {
            if (std::string_view(stage) == "committed") throw Interrupted{};
          });
          Source commitSource;
          commitSource.bytes = modernCatalog;
          bool stopped = false;
          try { ApplySelectedPending(interrupted, automaticPending, *lease, selected.consent, offered, policy, commitSource, [] { return 100000; }, {},
            PendingHandoffMode::automaticVisible, [] {}); }
          catch (const Interrupted&) { stopped = true; }
          const auto admitted = outcomes.ReadApply();
          Require(stopped && admitted && admitted->state == ApplyState::applying,
            "fixture did not stop with a durable commit and unfinished outcome");
          lockedOutcome = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"update-apply-outcome.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(lockedOutcome->valid(), "could not lock post-commit outcome");
          Executor recoveredExecutor(automaticFiles, *lease, registration, validator);
          int reconciliationRetries = 0;
          const auto committed = ResolveVisiblePendingFailure(recoveredExecutor, automaticPending, *lease, selected.consent,
            Failure("STORAGE_IO"), [&](const std::string& code) {
              const auto installed = recoveredExecutor.Current();
              Require(++reconciliationRetries == 1 && code == "STORAGE_IO" && installed &&
                installed->app == selected.consent.app && installed->setup == selected.consent.setup &&
                recoveredExecutor.CurrentCommitId(*installed) == admitted->attempt,
                "post-commit outcome retry failed to confirm exact durable installation");
              lockedOutcome.reset();
              return true;
            });
          const auto completed = outcomes.ReadApply();
          Require(committed && *committed && reconciliationRetries == 1 && commitSource.calls == 1 &&
            completed && completed->attempt == admitted->attempt && completed->state == ApplyState::installed,
            "reconciliation did not finish the original successful attempt");
          const auto committedMarker = PrepareResumeAfterApply(recoveredExecutor, selected.consent,
            PendingHandoffMode::automaticVisible, true, session, time);
          Require(committedMarker.mode == ResumeMode::visibleOpen && committedMarker.commit == admitted->attempt,
            "post-commit retry produced a skip or detached its commit");
          continue;
        }
        if (caseName == L"explicit-auto" || caseName == L"tray-handoff" || caseName == L"visible-spawn-refused") {
          using namespace sd::install;
          const bool trayHandoff = caseName == L"tray-handoff";
          const bool spawnRefused = caseName == L"visible-spawn-refused";
          auto lease = std::make_unique<Lease>(automaticPaths, true);
          Executor executor(automaticFiles, *lease, registration, validator);
          Launch process;
          const auto restart = [&](const PendingConsent* exact) {
            PrepareUpdateRestart(executor, automaticPending, *lease, automaticPaths, before.version, process,
              selected.release.version, selected.consent.id, exact, [] {}, trayHandoff);
          };
          auto mismatched = selected.consent;
          mismatched.verifiedAt++;
          Reject([&] { restart(nullptr); }, "SOURCE_CHANGED");
          Reject([&] { restart(&mismatched); }, "SOURCE_CHANGED");
          Require(!process.calls, "invalid authorization spawned a helper");
          process.result = WAIT_TIMEOUT;
          process.failSpawn = spawnRefused;
          const auto* failureCode = spawnRefused ? "HANDOFF_FAILED" : "TIMEOUT";
          Reject([&] { restart(&selected.consent); }, failureCode);
          Require(spawnRefused ? !process.permit : WaitForSingleObject(process.permit->get(), 0) == WAIT_TIMEOUT,
            "failed restart permitted install");
          const ResumeTime time{100000, 1000};
          const UpdateSession session{3, 18403};
          const auto handoffFailure = HandoffFailureOutcome(selected.consent, Failure(failureCode));
          if (trayHandoff || spawnRefused) {
            const auto fallback = PrepareUpdateRestartFallback(
              executor, before.version, selected.consent, handoffFailure, session, time, trayHandoff);
            Require(fallback.mode == (trayHandoff ? ResumeMode::tray : ResumeMode::visibleSkip) && fallback.skip &&
              EncodePending(*fallback.skip) == EncodePending(selected.consent), "handoff failure lost the exact skip");
            int launches = 0, prompts = 0;
            const GuiRelaunchPorts ports{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
              [&](GuiLaunch mode, const std::string& attempt) {
                Lease receiving(automaticPaths, true, 0);
                const auto activeMarker = ResumeStore(automaticPaths).ReadActive(receiving, time).active;
                Require(mode == (trayHandoff ? GuiLaunch::resumeTray : GuiLaunch::resumeVisible) &&
                  activeMarker && activeMarker->attempt == attempt && attempt == handoffFailure.attempt,
                  "opening after handoff failure changed the accepted visibility or attempt");
                ++launches;
              }, {}, [&](const std::string&) { ++prompts; return false; }};
            Require(RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), fallback, selected.consent, ports) &&
              process.calls == 1 && launches == 1 && prompts == 0, "recovery repeated the helper or showed a prompt");
            continue;
          }
          const auto earlier = HandoffFailureOutcome(selected.consent, Failure("NETWORK_UNAVAILABLE"));
          OutcomeStore outcomes(automaticPaths);
          outcomes.Save(earlier);
          {
            const sd::Handle lockedCommit(CreateFileW(automaticFiles.Path(L"commit.v1").c_str(),
              GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedCommit.valid(), "could not lock bootstrap commit");
            {
              const sd::Handle locked(CreateFileW(automaticFiles.Path(L"data/update-check-outcome.v1").c_str(),
                GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
              Require(locked.valid(), "could not lock bootstrap handoff outcome");
              Require(!PersistHandoffFailure(automaticPaths, handoffFailure), "locked outcome ignored the publication fault");
              Reject([&] { PrepareUpdateRestartFallback(executor, before.version, selected.consent, handoffFailure, session, time); },
                "STORAGE_IO");
              const auto stillEarlier = outcomes.ReadCheck();
              Require(lease->Owns(automaticPaths, true) && stillEarlier && stillEarlier->attempt == earlier.attempt &&
                !automaticFiles.Exists(L"update-resume.v1") && CanRetryGuiOpening("STORAGE_IO") && process.calls == 1,
                "outcome failure lost owner, prepared a resume marker, or repeated setup");
            }
            Reject([&] { PrepareUpdateRestartFallback(executor, before.version, selected.consent, handoffFailure, session, time); },
              "STORAGE_IO");
            const auto stillRecorded = outcomes.ReadCheck();
            Require(stillRecorded && stillRecorded->attempt == handoffFailure.attempt && stillRecorded->code == "TIMEOUT" &&
              !automaticFiles.Exists(L"update-resume.v1") && process.calls == 1, "failed verification lost the ACK outcome");
          }
          const auto marker = PrepareUpdateRestartFallback(executor, before.version, selected.consent, handoffFailure, session, time);
          const auto recorded = outcomes.ReadCheck();
          Require(recorded && recorded->code == "TIMEOUT" && recorded->pendingId == selected.consent.id &&
            recorded->attempt == handoffFailure.attempt && marker.attempt == recorded->attempt,
            "opening retry changed the original handoff result");
          int opens = 0;
          int sessionChecks = 0;
          const GuiRelaunchPorts interruptedOpening{[&] { return time; }, [&]() -> std::optional<UpdateSession> {
            return ++sessionChecks == 1 ? std::optional<UpdateSession>{session} : std::nullopt;
          }, [&](GuiLaunch, const std::string&) { ++opens; }, {}, {}};
          Require(!RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), marker,
            selected.consent, interruptedOpening) && !opens, "lost session launched a visible window");
          lease = std::make_unique<Lease>(automaticPaths, true, 0);
          const auto afterCancellation = outcomes.ReadCheck();
          Require(afterCancellation && afterCancellation->attempt == handoffFailure.attempt &&
            afterCancellation->code == "TIMEOUT", "cancel before launch replaced the real handoff diagnostic");
          const GuiRelaunchPorts ports{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
            [&](GuiLaunch launch, const std::string& attempt) {
              Require(launch == GuiLaunch::resumeVisible && attempt == marker.attempt, "restart fallback changed visibility");
              Lease probe(automaticPaths, true, 0);
              Executor resumed(automaticFiles, probe, registration, validator);
              StartupInvocation invocation;
              const GuiResumeRequest request{launch, attempt, ports.now, ports.activeSession};
              Require(PrepareGuiStartup(resumed, automaticPending, probe, automaticPaths, before.version, invocation, process,
                true, &request) == StartupAction::host && invocation.skip &&
                EncodePending(*invocation.skip) == EncodePending(selected.consent), "restart fallback did not skip exact consent");
              ++opens;
            }, {}, {}};
          Require(RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), marker, selected.consent, ports) &&
            opens == 1 && process.calls == 1, "failed restart fell back to another installation");
          lease = std::make_unique<Lease>(automaticPaths, true, 0);
          auto retainedOwner = lease->TakeOwner();
          lease.reset();
          auto occupiedMaintenance = std::make_unique<Lease>(automaticPaths, false, 0);
          outcomes.Save(earlier);
          const auto unavailableOpening = HandoffFailureOutcome(selected.consent, Failure("BUSY"));
          {
            const sd::Handle lockedOutcome(CreateFileW(automaticFiles.Path(L"data/update-check-outcome.v1").c_str(),
              GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedOutcome.valid(), "could not lock outcome for unavailable maintenance");
            Reject([&] { ResumeFailedUpdateOpening(automaticPaths, retainedOwner, unavailableOpening, 0); }, "BUSY");
            const auto stillEarlier = outcomes.ReadCheck();
            Require(stillEarlier && stillEarlier->attempt == earlier.attempt && retainedOwner,
              "failed resume touched the locked outcome or lost the original owner");
          }
          Reject([&] { ResumeFailedUpdateOpening(automaticPaths, retainedOwner, unavailableOpening, 0); }, "BUSY");
          const auto afterBusy = outcomes.ReadCheck();
          Require(afterBusy && afterBusy->attempt == unavailableOpening.attempt && afterBusy->code == "BUSY" &&
            retainedOwner && process.calls == 1 && opens == 1 && !automaticFiles.Exists(L"update-resume.v1"),
            "retry with busy maintenance lost the original diagnostic or started another process");
          occupiedMaintenance.reset();
          lease = Lease::Resume(automaticPaths, retainedOwner, 0);
          const auto openingAttempt = sd::Utf8(sd::Uuid());
          const auto checkBeforeOpening = outcomes.ReadCheck();
          const auto callsBeforeOpening = process.calls;
          auto openingOwner = lease->TakeOwner();
          lease.reset();
          {
            Lease maintenance(automaticPaths, false, 0);
            Reject([&] { Lease::Resume(automaticPaths, openingOwner, 0); }, "BUSY");
            const auto stillOriginal = outcomes.ReadCheck();
            Require(openingOwner && checkBeforeOpening && stillOriginal && stillOriginal->attempt == checkBeforeOpening->attempt,
              "busy maintenance lost the opening owner or prior diagnostic");
          }
          lease = Lease::Resume(automaticPaths, openingOwner, 0);
          const auto prepareOpening = [&] {
            Executor live(automaticFiles, *lease, registration, validator);
            return PrepareUpdateRestartReopen(live, before.version, selected.consent, openingAttempt, session, time);
          };
          for (const auto* record : {L"commit.v1", L"installation.v1"}) {
            const auto prior = automaticFiles.ReadRecord(record);
            sd::AtomicFile(automaticFiles.Path(record), std::vector<uint8_t>(kRecordLimit + 1, 'x'));
            Reject(prepareOpening, "RECOVERY_REQUIRED");
            automaticFiles.WriteRecord(record, prior);
          }
          const auto journalDirectory = automaticPaths.install / L"journal.v1";
          sd::SecureDirectory(journalDirectory);
          Reject(prepareOpening, "RECOVERY_REQUIRED");
          Require(RemoveDirectoryW(journalDirectory.c_str()), "accepted opening touched the invalid journal object");
          {
            const sd::Handle lockedCommit(CreateFileW(automaticFiles.Path(L"commit.v1").c_str(),
              GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedCommit.valid(), "could not lock commit before an accepted opening");
            Reject(prepareOpening, "STORAGE_IO");
            const auto stillOriginal = outcomes.ReadCheck();
            Require(checkBeforeOpening && stillOriginal && stillOriginal->attempt == checkBeforeOpening->attempt &&
              process.calls == callsBeforeOpening && !automaticFiles.Exists(L"update-resume.v1"),
              "temporary failure opening the owner overwrote diagnostics or tried to apply");
          }
          const auto opening = [&] {
            const sd::Handle lockedStaging(CreateFileW((automaticPaths.install / L".stage.lock").c_str(),
              GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedStaging.valid(), "could not lock the unrelated staging record");
            return prepareOpening();
          }();
          const auto checkAfterOpening = outcomes.ReadCheck();
          Require(opening.mode == ResumeMode::visibleSkip && opening.attempt == openingAttempt &&
            opening.skip && EncodePending(*opening.skip) == EncodePending(selected.consent) &&
            checkBeforeOpening && checkAfterOpening && checkBeforeOpening->attempt == checkAfterOpening->attempt &&
            process.calls == callsBeforeOpening, "accepted opening applied setup or overwrote the latest diagnostic");
          const std::vector<std::vector<std::string>> launchFailures{
            {"STORAGE_IO"}, {"GUI_LAUNCH_FAILED", "STORAGE_IO"}, {"GUI_LAUNCH_FAILED"}};
          for (const auto& failures : launchFailures) {
            size_t launches = 0, prompts = 0, publishedOpenings = 0;
            std::unique_ptr<sd::Handle> blockedCommit;
            const GuiRelaunchPorts blockedLaunch{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
              [&](GuiLaunch launch, const std::string& attempt) {
                Lease probe(automaticPaths, true, 0);
                const auto active = ResumeStore(automaticPaths).ReadActive(probe, time).active;
                if (launch == GuiLaunch::resumeVisible && attempt == openingAttempt && active && active->skip &&
                    active->mode == ResumeMode::visibleSkip && EncodePending(*active->skip) == EncodePending(selected.consent))
                  ++publishedOpenings;
                throw Failure(failures.at(launches++).c_str());
              }, {}, [&](const std::string& code) {
                Require(code == failures.at(prompts), "restart retry showed the wrong code");
                if (++prompts < failures.size()) {
                  blockedCommit = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"commit.v1").c_str(),
                    GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
                  Require(blockedCommit->valid(), "could not block preparation of the second opening");
                  return true;
                }
                blockedCommit.reset();
                return false;
              }};
            Require(!RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), opening,
              selected.consent, blockedLaunch) && publishedOpenings == 1 && launches == 1 && prompts == failures.size(),
              "cancelled retry opened unexpectedly or missed the exact persisted skip");
            lease = std::make_unique<Lease>(automaticPaths, true, 0);
            const auto afterRefusal = outcomes.ReadCheck();
            const bool actualLaunchFailed = failures.back() == "GUI_LAUNCH_FAILED";
            Require(afterRefusal && afterRefusal->code == (actualLaunchFailed ? "GUI_LAUNCH_FAILED" : checkBeforeOpening->code) &&
              (afterRefusal->attempt != checkBeforeOpening->attempt) == actualLaunchFailed &&
              !automaticFiles.Exists(L"update-resume.v1") && process.calls == callsBeforeOpening,
              "cancelled retry preserved or replaced the wrong diagnostic");
          }
          struct DamagedRecord {
            std::wstring name;
            std::optional<std::string> bytes;
            const wchar_t* blocked = nullptr;
          };
          const DamagedRecord damagedRecords[]{
            {L"commit.v1", std::string(kRecordLimit + 1, 'x')}, {L"journal.v1", {}},
            {L"commit.v1", "invalid commit\n"}, {L"installation.v1", "invalid installation\n"},
            {L"commit.v1", {}}, {L"installation.v1", {}},
            {L"commit.v1", {}, L"installation.v1"}, {L"commit.v1", "invalid commit\n", L"installation.v1"},
            {L"installation.v1", {}, L"commit.v1"}, {L"installation.v1", "invalid installation\n", L"commit.v1"}};
          for (const auto& [name, bytes, blocked] : damagedRecords) {
            const bool journal = name == L"journal.v1";
            const auto prior = journal ? std::string{} : automaticFiles.ReadRecord(name);
            for (const bool competing : {true, false}) {
              std::unique_ptr<sd::Handle> concurrentOwner;
              std::unique_ptr<sd::Handle> lockedMetadata;
              std::vector<std::string> openingCodes;
              int launches = 0, activations = 0;
              const GuiRelaunchPorts damagedAfterPublish{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
                [&](GuiLaunch, const std::string&) {
                  ++launches;
                  Lease competitor(automaticPaths, true, 0);
                  if (journal) sd::SecureDirectory(journalDirectory);
                  else if (bytes) sd::AtomicFile(automaticFiles.Path(name), std::vector<uint8_t>(bytes->begin(), bytes->end()));
                  else automaticFiles.Remove(name);
                  if (blocked) {
                    lockedMetadata = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(blocked).c_str(),
                      GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
                    Require(lockedMetadata->valid(), "could not lock the other canonical record");
                  }
                  if (competing) concurrentOwner = competitor.TakeOwner();
                  throw Failure("GUI_LAUNCH_FAILED");
                }, [&] { ++activations; return true; }, [&](const std::string& code) {
                  openingCodes.push_back(code);
                  return openingCodes.size() <= 2;
                }};
              Require(!RelaunchAfterUpdate(automaticFiles, validator, std::move(lease), opening,
                selected.consent, damagedAfterPublish) && launches == 1 && !activations &&
                openingCodes == std::vector<std::string>{"GUI_LAUNCH_FAILED", "RECOVERY_REQUIRED"},
                "damaged installation was retried or used for owner activation");
              concurrentOwner.reset();
              lockedMetadata.reset();
              lease = std::make_unique<Lease>(automaticPaths, true, 0);
              if (journal) Require(RemoveDirectoryW(journalDirectory.c_str()), "the invalid journal was changed during opening");
              else automaticFiles.WriteRecord(name, prior);
              if (competing) Require(ResumeStore(automaticPaths).Remove(*lease, opening), "could not remove the synthetic owner's marker");
              else Require(!automaticFiles.Exists(L"update-resume.v1"), "failed opening kept the old marker under a vacant owner");
            }
          }
          Executor restarted(automaticFiles, *lease, registration, validator);
          process.result = WAIT_OBJECT_0;
          PrepareUpdateRestart(restarted, automaticPending, *lease, automaticPaths, before.version, process,
            selected.release.version, selected.consent.id, &selected.consent, [] {});
          Require(process.arguments.find(L" --apply-pending-auto-visible ") != std::wstring::npos &&
            WaitForSingleObject(process.permit->get(), 0) == WAIT_OBJECT_0, "valid explicit automatic restart chose wrong helper");
          const auto trayFallback = PrepareUpdateRestartFallback(restarted, before.version, selected.consent,
            handoffFailure, session, time, true);
          Require(trayFallback.mode == ResumeMode::tray && trayFallback.skip &&
            EncodePending(*trayFallback.skip) == EncodePending(selected.consent), "tray failure did not preserve the hidden owner");
          PrepareUpdateRestart(restarted, automaticPending, *lease, automaticPaths, before.version, process,
            selected.release.version, selected.consent.id, &selected.consent, [] {}, true);
          Require(process.arguments.find(L" --apply-pending-auto-tray ") != std::wstring::npos &&
            WaitForSingleObject(process.permit->get(), 0) == WAIT_OBJECT_0, "hidden automatic restart chose wrong helper");
          bool soleActiveSession = true;
          process.beforeReady = [&] { soleActiveSession = false; };
          Reject([&] { PrepareUpdateRestart(restarted, automaticPending, *lease, automaticPaths, before.version, process,
            selected.release.version, selected.consent.id, &selected.consent, [&] {
              if (!soleActiveSession) throw Failure("OWNER_OTHER_LOGON");
            }, true); }, "OWNER_OTHER_LOGON");
          Require(WaitForSingleObject(process.permit->get(), 0) == WAIT_TIMEOUT,
            "competing session after native readiness received permit");
          process.beforeReady = [&] { preferences->Save(WithUpdateMode(preferences->Load(), UpdateMode::notify)); };
          Reject([&] { PrepareUpdateRestart(restarted, automaticPending, *lease, automaticPaths, before.version, process,
            selected.release.version, selected.consent.id, &selected.consent, [] {}); }, "CANCELLED");
          Require(WaitForSingleObject(process.permit->get(), 0) == WAIT_TIMEOUT &&
            restarted.Current()->version == before.version && automaticPending.Read(*lease)->consent.id == selected.consent.id,
            "revoked restart left a permit or changed stored consent or installation");
          auto waitingOutcomeLock = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(L"data/update-check-outcome.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(waitingOutcomeLock->valid(), "could not lock post-permit check outcome");
          const auto helperWaitFailure = HandoffFailureOutcome(selected.consent, Failure("TIMEOUT"));
          const auto setupCalls = process.calls;
          int checkedRetries = 0;
          Require(PersistHandoffFailure(automaticPaths, helperWaitFailure, [&] {
            Require(++checkedRetries == 1 && lease->Owns(automaticPaths, true), "post-permit diagnostic lost the owner");
            waitingOutcomeLock.reset();
            return true;
          }), "post-permit failure did not persist after storage became available");
          const auto helperOutcome = outcomes.ReadCheck();
          Require(helperOutcome && helperOutcome->attempt == helperWaitFailure.attempt && helperOutcome->code == "TIMEOUT" &&
            !automaticFiles.Exists(L"update-resume.v1") && process.calls == setupCalls && restarted.Current()->version == before.version,
            "diagnostic persistence opened the app or attempted installation");
          automaticFiles.Remove(L"ServerDeckSetup.exe");
          {
            const sd::Handle lockedApp(CreateFileW(automaticFiles.Path(L"ServerDeck.exe").c_str(),
              GENERIC_READ, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedApp.valid(), "could not lock the old application for replacement verification");
            Reject(prepareOpening, "RECOVERY_REQUIRED");
          }
          try {
            PrepareUpdateRestartFallback(restarted, before.version, selected.consent, handoffFailure, session, time);
            throw std::runtime_error("fallback accepted incomplete installation");
          } catch (const Failure& error) {
            Require(std::string_view(error.what()) == "RECOVERY_REQUIRED" && !CanRetryGuiOpening(error.what()) &&
              CanRetryGuiOpening("BUSY"), "unverified installation was offered another opening attempt");
          }
          automaticFiles.Remove(L"ServerDeck.exe");
          automaticFiles.Remove(L"installation.v1");
          automaticFiles.Remove(L"commit.v1");
          sd::SecureDirectory(automaticPaths.install / L"commit.v1");
          Reject(prepareOpening, "RECOVERY_REQUIRED");
          continue;
        }
        if (caseName.find(L"gui-") == 0) {
          using namespace sd::install;
          auto guiLease = std::make_unique<Lease>(automaticPaths, true);
          Executor executor(automaticFiles, *guiLease, registration, validator);
          const bool trayOpeningFailed = caseName == L"gui-tray-opening-failed";
          const bool trayFailed = caseName == L"gui-tray-failed" || trayOpeningFailed;
          const bool trayResume = caseName == L"gui-tray-success" || trayFailed;
          const bool revokedRelease = caseName == L"gui-visible-revoked";
          const bool success = caseName != L"gui-visible-skip" && !revokedRelease && !trayFailed;
          const auto mode = trayResume ? PendingHandoffMode::automaticTray : PendingHandoffMode::automaticVisible;
          Source source;
          source.bytes = modernCatalog;
          if (caseName == L"gui-unrecoverable") {
            Executor damaged(automaticFiles, *guiLease, registration, validator, [&](const char* point) {
              if (std::string_view(point) != "files") return;
              automaticFiles.Remove(L"ServerDeck.exe");
              automaticFiles.Remove(L"ServerDeck.previous");
              throw Failure("STORAGE_IO");
            });
            Reject([&] { ApplySelectedPending(damaged, automaticPending, *guiLease, selected.consent, offered, policy, source,
              [] { return 100000; }, {}, mode, [] {}); }, "RECOVERY_REQUIRED");
            const auto outcome = OutcomeStore(automaticPaths).ReadCheck();
            const auto applying = OutcomeStore(automaticPaths).ReadApply();
            const auto journal = DecodeJournal(automaticFiles.ReadRecord(L"journal.v1"));
            Require(outcome && outcome->code == "RECOVERY_REQUIRED" && outcome->pendingId == selected.consent.id &&
              outcome->stage == CheckStage::handoff && applying && applying->state == ApplyState::applying &&
              applying->attempt == journal.id && !automaticFiles.Exists(L"update-resume.v1"),
              "incomplete recovery lost failure status or replaced uncertain transaction authority");
            continue;
          }
          if (revokedRelease) {
            source.validation.invalidated = RetirementReason::revoked;
            auto priorRetirement = selected.consent;
            priorRetirement.id = sd::Utf8(sd::Uuid());
            priorRetirement.slot ^= 1;
            priorRetirement.version = before.version;
            priorRetirement.policyGeneration.reset();
            automaticFiles.WriteRecord(kVerifiedRetirementPath,
              "SDVERIFIEDRETIRE001\n" + sd::mcp::Encode(sd::mcp::Json::Object{
                {"consent", EncodePending(priorRetirement)}, {"reason", "changed"}, {"requiresModernSetup", false}}) + '\n');
            auto locked = std::make_unique<sd::Handle>(CreateFileW(automaticFiles.Path(kVerifiedRetirementPath).c_str(),
              GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(locked->valid(), "could not lock verified retirement");
            bool deferredRetirement = false;
            try {
              ApplySelectedPending(executor, automaticPending, *guiLease, selected.consent, offered, policy, source,
                [] { return 100000; }, {}, mode, [] {});
            } catch (const Failure& error) {
              Require(std::string_view(error.what()) == "STORAGE_IO", "unverified exception was used to retry retirement");
              int retries = 0;
              const auto outcome = ResolveVisiblePendingFailure(executor, automaticPending, *guiLease, selected.consent, error,
                [&](const std::string& code) {
                  const auto stillPending = automaticPending.Read(*guiLease);
                  Require(++retries == 1 && code == "STORAGE_IO" && stillPending && stillPending->consent.id == selected.consent.id &&
                    executor.Current()->version == before.version && !automaticFiles.Exists(L"journal.v1"),
                    "unpublished retirement changed the active pointer or installation");
                  locked.reset();
                  return true;
                }, [] {});
              deferredRetirement = outcome && !*outcome && retries == 1;
            }
            Require(deferredRetirement, "confirmed retirement did not survive its first publication failure");
          } else {
            if (!success) source.failure = "NETWORK_UNAVAILABLE";
            Require(ApplySelectedPending(executor, automaticPending, *guiLease, selected.consent, offered, policy, source,
              [] { return 100000; }, {}, mode, [] {}) == success, "fixture did not reach expected GUI apply outcome");
          }
          const auto installedVersion = success ? modern.version : before.version;
          ResumeTime time{100000, 1000};
          const UpdateSession session{3, 18403};
          auto marker = PrepareResumeAfterApply(executor, selected.consent, mode, success, session, time);
          Require(marker.installed.version == installedVersion && marker.skip.has_value() != success &&
            marker.mode == (trayResume ? ResumeMode::tray : success ? ResumeMode::visibleOpen : ResumeMode::visibleSkip),
            "durable apply outcome did not produce the proper marker");
          if (revokedRelease) {
            const auto outcome = OutcomeStore(automaticPaths).ReadApply();
            Require(!automaticPending.Read(*guiLease) && automaticPending.RetiredNotice().code == "RELEASE_REVOKED" &&
              outcome && outcome->state == ApplyState::failed && outcome->code == "RELEASE_REVOKED" &&
              outcome->consentId == selected.consent.id, "confirmed v2 revocation did not retire the exact active package");
            Launch process;
            StartupInvocation invocation;
            const GuiResumeRequest shortcut{GuiLaunch::ordinary, {}, [&] { return time; },
              [&] { return std::optional<UpdateSession>{session}; }};
            Require(PrepareGuiStartup(executor, automaticPending, *guiLease, automaticPaths, before.version, invocation, process,
              true, &shortcut) == StartupAction::host && process.calls == 0 && source.calls == 1,
              "ordinary startup handed off a definitively revoked v2 consent");
            continue;
          }
          if (caseName != L"gui-visible-success" && caseName != L"gui-visible-skip" && !trayResume) {
            std::unique_ptr<Lease> competing;
            std::unique_ptr<sd::Handle> artifactLock;
            OVERLAPPED artifactRange{};
            int launches = 0, activations = 0;
            const bool uninstalled = caseName == L"gui-uninstalled";
            const bool missingApplication = caseName == L"gui-missing-application" || caseName == L"gui-missing-occupied-application";
            const bool directoryApplication = caseName == L"gui-directory-application";
            const bool mismatchedApplication = caseName == L"gui-mismatched-application";
            const bool mismatchedSetup = caseName == L"gui-mismatched-setup";
            const bool resizedSetup = caseName == L"gui-resized-setup";
            const bool lockSetup = caseName == L"gui-locked-setup" || caseName == L"gui-locked-occupied-setup";
            const bool lockAppWithResizedSetup = caseName == L"gui-locked-app-resized-setup" ||
              caseName == L"gui-locked-occupied-app-resized-setup";
            const bool changedTransaction = caseName != L"gui-activation-refused" && !lockSetup;
            const auto unlockArtifact = [&] {
              if (!artifactLock) return;
              Require(UnlockFileEx(artifactLock->get(), 0, 1, 0, &artifactRange) != FALSE, "could not unlock artifact");
              artifactLock.reset();
            };
            std::vector<std::string> visibleCodes;
            const GuiRelaunchPorts busyPorts{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
              [&](GuiLaunch, const std::string& attempt) {
                Require(attempt == marker.attempt, "relaunch did not bind the marker UUID");
                if (++launches != 1) return;
                competing = std::make_unique<Lease>(automaticPaths, true, 0);
                if (uninstalled) {
                  automaticFiles.Remove(L"update-resume.v1");
                  automaticFiles.Remove(L"commit.v1");
                  automaticFiles.Remove(L"installation.v1");
                  automaticFiles.Remove(L"ServerDeck.exe");
                  automaticFiles.Remove(L"ServerDeckSetup.exe");
                  competing.reset();
                } else if (missingApplication || directoryApplication) {
                  automaticFiles.Remove(L"ServerDeck.exe");
                  if (directoryApplication) sd::SecureDirectory(automaticFiles.Path(L"ServerDeck.exe"));
                  if (caseName == L"gui-missing-application" || directoryApplication) competing.reset();
                } else if (mismatchedApplication || mismatchedSetup || resizedSetup) {
                  auto changedBytes = mismatchedApplication ? app : supported;
                  if (resizedSetup) changedBytes.push_back('x');
                  else changedBytes.front() ^= 1;
                  automaticFiles.WriteArtifact(mismatchedApplication ? L"ServerDeck.exe" : L"ServerDeckSetup.exe",
                    reinterpret_cast<const uint8_t*>(changedBytes.data()), changedBytes.size());
                  if (mismatchedApplication) competing.reset();
                } else if (lockSetup || lockAppWithResizedSetup) {
                  if (lockAppWithResizedSetup)
                    automaticFiles.WriteArtifact(L"ServerDeckSetup.exe", reinterpret_cast<const uint8_t*>(supported.data()), supported.size() - 1);
                  artifactLock = std::make_unique<sd::Handle>(CreateFileW(
                    automaticFiles.Path(lockAppWithResizedSetup ? L"ServerDeck.exe" : L"ServerDeckSetup.exe").c_str(),
                    GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
                  Require(artifactLock->valid() && LockFileEx(artifactLock->get(), LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY,
                    0, 1, 0, &artifactRange), "could not lock a byte of the unchanged artifact");
                  if (caseName == L"gui-locked-setup" || caseName == L"gui-locked-app-resized-setup") competing.reset();
                } else if (changedTransaction) {
                  Executor other(automaticFiles, *competing, registration, validator);
                  Require(other.Repair() == InstallResult::repaired, "could not replace transaction with same bytes");
                }
                if (competing) competing->ReleaseMaintenance();
                throw Failure("GUI_LAUNCH_FAILED");
              }, [&] { ++activations; return false; }, [&](const std::string& code) {
                visibleCodes.push_back(code);
                if (code == "BUSY" || code == "STORAGE_IO") {
                  unlockArtifact();
                  competing.reset();
                }
                return visibleCodes.size() < 3;
              }};
            Require(RelaunchAfterUpdate(automaticFiles, validator, std::move(guiLease),
              marker, selected.consent, busyPorts) != changedTransaction, "wrong relaunch result after concurrent owner");
            unlockArtifact();
            Require(launches == (changedTransaction ? 1 : 2) && activations == (changedTransaction || lockSetup ? 0 : 1) &&
              visibleCodes == std::vector<std::string>{"GUI_LAUNCH_FAILED",
                uninstalled ? "INSTALL_REQUIRED" : changedTransaction ? "SOURCE_CHANGED" :
                  caseName == L"gui-locked-setup" ? "STORAGE_IO" : "BUSY"},
              ("stale transaction activated another owner or negative ACK counted as opening: " + sd::Utf8(std::wstring(caseName))).c_str());
            continue;
          }
          int starts = 0, visibleRetries = 0;
          const GuiRelaunchPorts ports{[&] { return time; }, [&] { return std::optional<UpdateSession>{session}; },
            [&](GuiLaunch launchMode, const std::string& attempt) {
              Require(launchMode == (trayResume ? GuiLaunch::resumeTray : GuiLaunch::resumeVisible) &&
                attempt == marker.attempt, "wrong resume launch or marker UUID");
              Lease probe(automaticPaths, true, 0);
              const auto activeMarker = ResumeStore(automaticPaths).ReadActive(probe, time).active;
              Require(activeMarker && activeMarker->attempt == marker.attempt && activeMarker->commit == marker.commit,
                "released authority without publishing resume intent");
              if (++starts == 1) {
                if (trayFailed) time.uptime += 120000;
                throw Failure("STORAGE_IO");
              }
              Require(activeMarker->created.uptime == time.uptime && activeMarker->created.utc == time.utc,
                "expired launch marker was not replaced with the checked time");
              if (trayOpeningFailed) throw Failure("GUI_LAUNCH_FAILED");
            }, {}, [&](const std::string&) { ++visibleRetries; return true; }};
          const bool opened = RelaunchAfterUpdate(
            automaticFiles, validator, std::move(guiLease), marker, selected.consent, ports);
          if (trayOpeningFailed) {
            const auto outcome = OutcomeStore(automaticPaths).ReadCheck();
            Require(!opened && starts == 2 && visibleRetries == 0 && source.calls == 1 &&
              outcome && outcome->code == "GUI_LAUNCH_FAILED" && outcome->pendingId == selected.consent.id &&
              !automaticFiles.Exists(L"update-resume.v1"),
              "failed tray reopen lost its exact diagnostic, opened a dialog, or left the old marker");
            continue;
          }
          Require(opened &&
            starts == 2 && visibleRetries == (trayResume ? 0 : 1) && source.calls == 1,
            "launch retry changed visibility or repeated apply");
          marker.created = time;
          Lease resumedLease(automaticPaths, true);
          Executor resumed(automaticFiles, resumedLease, registration, validator);
          Launch process;
          const auto launchMode = trayResume ? GuiLaunch::resumeTray : GuiLaunch::resumeVisible;
          auto active = session;
          const auto makeRequest = [&](GuiLaunch launch) -> GuiResumeRequest {
            return {launch, marker.attempt, [&] { return time; }, [&] { return std::optional<UpdateSession>{active}; }};
          };
          auto request = makeRequest(launchMode);
          auto wrong = makeRequest(trayResume ? GuiLaunch::resumeVisible : GuiLaunch::resumeTray);
          StartupInvocation invocation;
          const auto run = [&](const GuiResumeRequest& input) {
            return PrepareGuiStartup(resumed, automaticPending, resumedLease, automaticPaths, installedVersion, invocation, process, true, &input);
          };
          if (!success) {
            const sd::Handle lockedMarker(CreateFileW(automaticFiles.Path(L"update-resume.v1").c_str(), GENERIC_READ, 0,
              nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(lockedMarker.valid(), "could not deny reading resume marker");
            Reject([&] { run(request); }, "STORAGE_IO");
            Require(run(makeRequest(GuiLaunch::ordinary)) == StartupAction::host && invocation.skipAutomatic &&
              invocation.code == "STORAGE_IO" && !process.calls, "unreadable marker blocked ordinary opening");
            invocation = {};
          }
          Reject([&] { run(wrong); }, "SOURCE_CHANGED");
          auto olderRequest = request;
          olderRequest.expectedAttempt = sd::Utf8(sd::Uuid());
          Reject([&] { run(olderRequest); }, "SOURCE_CHANGED");
          ++active.logon;
          Reject([&] { run(request); }, "BUSY");
          active = session;
          if (success) {
            ResumeStore guiResumes(automaticPaths);
            Require(guiResumes.Remove(resumedLease, marker), "foreign logon changed the legitimate marker");
            auto wrongCommit = marker;
            wrongCommit.attempt = sd::Utf8(sd::Uuid());
            wrongCommit.commit = wrongCommit.attempt;
            guiResumes.Publish(resumedLease, wrongCommit);
            auto requestedWrongCommit = request;
            requestedWrongCommit.expectedAttempt = wrongCommit.attempt;
            Reject([&] { run(requestedWrongCommit); }, "SOURCE_CHANGED");
            Require(guiResumes.Remove(resumedLease, wrongCommit), "failed commit match consumed the marker");
            guiResumes.Publish(resumedLease, marker);
          }
          if (!success) {
            const auto shortcut = makeRequest(GuiLaunch::ordinary);
            Require(run(shortcut) == StartupAction::host && !invocation.tray && invocation.skip &&
              EncodePending(*invocation.skip) == EncodePending(selected.consent) && !process.calls,
              "shortcut failed to consume the exact skip before reopening");
          } else {
            Require(run(request) == StartupAction::host && invocation.tray == trayResume &&
              invocation.openCommitted && !process.calls, "resume did not open the committed image with the requested visibility");
          }
          Reject([&] { run(request); }, "SOURCE_CHANGED");
          if (!success) {
            Require(run(makeRequest(GuiLaunch::ordinary)) == StartupAction::host && !process.calls,
              "consuming the marker lost the skip within the invocation");
            ResumeStore guiResumes(automaticPaths);
            auto olderMarker = marker;
            olderMarker.skip->id = sd::Utf8(sd::Uuid());
            guiResumes.Publish(resumedLease, olderMarker);
            invocation = {};
            Require(run(request) == StartupAction::host && !process.calls, "resume applied a different pending package");
            guiResumes.Publish(resumedLease, marker);
            Require(resumed.Repair() == InstallResult::repaired, "could not replace resume baseline commit");
            Reject([&] { run(request); }, "SOURCE_CHANGED");
            Require(guiResumes.Remove(resumedLease, marker), "new same-byte commit consumed the old skip marker");
            OutcomeStore previous(automaticPaths);
            auto failure = previous.ReadApply().value();
            for (int opening = 0; opening < 2; ++opening) {
              invocation = {};
              Require(run(makeRequest(GuiLaunch::ordinary)) == StartupAction::host && !process.calls &&
                automaticPending.Read(resumedLease)->consent.id == selected.consent.id &&
                previous.ReadApply()->attempt == failure.attempt,
                "ordinary opening retried or consumed a failed automatic update");
            }
            failure.consentId = sd::Utf8(sd::Uuid());
            previous.Save(failure, resumedLease);
            invocation = {};
            Require(run(makeRequest(GuiLaunch::ordinary)) == StartupAction::handedOff && process.calls == 1 &&
              process.arguments.find(L" --apply-pending-auto-visible ") != std::wstring::npos,
              "old failure suppressed a different automatic consent");
          }
          continue;
        }
        if (caseName.find(L"scheduled-") == 0) {
          uint64_t ticks = 100;
          uint64_t utc = 100000;
          const auto filesBefore = automaticFiles.Inspect(L"ServerDeck.exe");
          Source source; source.bytes = signer.Catalog(modern, true);
          Launch process;
          sd::install::ScheduledUpdatePorts ports;
          ports.validateSetup = validator;
          ports.loadPolicy = [&](const sd::install::Installation&) { return policy; };
          ports.uptime = [&] { return ticks; };
          ports.utc = [&] { return utc; };
          ports.source = &source;
          const auto run = [&] { return sd::install::RunScheduledUpdate(automaticPaths, before.version, registration, process, ports); };
          if (caseName != L"scheduled-parent") {
            if (caseName == L"scheduled-session") {
              const auto attemptBefore = preferences->Load().lastAttempt;
              ports.checkSession = [] { throw Failure("OWNER_OTHER_LOGON"); };
              Require(!run() && !source.calls && !process.calls && preferences->Load().lastAttempt == attemptBefore,
                "an inactive session started a scheduled network attempt");
            }
            int checks = 0;
            ports.checkSession = [&] {
              if (++checks != 3) return;
              if (caseName == L"scheduled-session") throw Failure("OWNER_OTHER_LOGON");
              auto changed = WithUpdateMode(preferences->Load(), UpdateMode::manual);
              preferences->Save(WithUpdateMode(changed, UpdateMode::automatic));
            };
            Require(!run() && source.calls == 1 && checks == 3 && !process.calls,
              "scheduled parent spawned a helper after session or policy generation changed");
            const auto outcome = OutcomeStore(automaticPaths).ReadCheck();
            Require(outcome && outcome->pendingId == selected.consent.id && outcome->stage == CheckStage::handoff &&
              outcome->code == (caseName == L"scheduled-session" ? "OWNER_OTHER_LOGON" : "CANCELLED"),
              "scheduled parent lost the exact failed admission outcome");
            continue;
          }
          int admissionChecks = 0;
          ports.checkSession = [&] { ++admissionChecks; };
          { sd::install::Lease owned(automaticPaths, true); Require(!run() && !source.calls && !process.calls, "scheduled parent competed with owner"); }
          sd::install::ResumeStore resumes(automaticPaths);
          sd::install::ResumeMarker marker{*registration.record, {2, 0xFEDCBA9876543210ULL}, {utc, ticks},
            sd::install::ResumeMode::visibleSkip, sd::Utf8(sd::Uuid()), {}, selected.consent};
          {
            sd::install::Lease reservation(automaticPaths, true);
            sd::install::Executor resumeExecutor(automaticFiles, reservation, registration, validator);
            marker.commit = resumeExecutor.CurrentCommitId(marker.installed);
            resumes.Publish(reservation, marker);
            const auto active = resumes.ReadActive(reservation, {utc + 119, ticks + 119999}).active;
            Require(active && active->skip && active->session == marker.session && active->mode == marker.mode &&
              EncodePending(*active->skip) == EncodePending(selected.consent), "one-shot resume did not preserve the exact consent");
            auto other = marker;
            other.attempt = sd::Utf8(sd::Uuid());
            Reject([&] { resumes.Publish(reservation, other); }, "BUSY");
            Require(!resumes.Remove(reservation, other) && resumes.ReadActive(reservation, {utc, ticks}).active,
              "wrong attempt removed the resume marker");
            auto later = marker;
            later.created = {utc + 30, ticks + 30000};
            resumes.Publish(reservation, later);
            const auto retry = resumes.ReadActive(reservation, {utc + 31, ticks + 31000}).active;
            Require(retry && retry->created.utc == utc, "resuming an active marker extended its lifetime");
            Require(!resumes.ReadActive(reservation, {utc + 1, ticks + 120000}).active, "monotonic expiry was not enforced");
            resumes.Publish(reservation, marker);
            Require(!resumes.ReadActive(reservation, {utc + 120, ticks + 1}).active, "UTC expiry was not enforced");
            resumes.Publish(reservation, marker);
            Require(!resumes.ReadActive(reservation, {utc - 1, ticks + 1}).active, "UTC rollback did not expire the marker");
            resumes.Publish(reservation, marker);
            Require(!resumes.ReadActive(reservation, {utc, ticks - 1}).active, "uptime rollback did not expire the marker");
            auto manualMarker = marker;
            manualMarker.skip->policyGeneration.reset();
            Reject([&] { resumes.Publish(reservation, manualMarker); }, "RECOVERY_REQUIRED");
            auto opened = marker;
            opened.mode = sd::install::ResumeMode::visibleOpen;
            opened.skip.reset();
            opened.attempt = opened.commit;
            resumes.Publish(reservation, opened);
            auto foreignBytes = automaticFiles.ReadRecord(L"update-resume.v1");
            const auto sidPosition = foreignBytes.find(opened.installed.sid);
            Require(sidPosition != std::string::npos, "installed SID missing from resume fixture");
            foreignBytes.replace(sidPosition, opened.installed.sid.size(), "S-1-5-21-1-2-3-111");
            Require(resumes.Remove(reservation, opened) && !resumes.Remove(reservation, opened),
              "visible resume marker was not one-shot");
            automaticFiles.WriteRecord(L"update-resume.v1", foreignBytes);
            Require(resumes.ReadActive(reservation, {utc, ticks}).discarded && !automaticFiles.Exists(L"update-resume.v1"),
              "mismatched SID was not discarded from the current user's resume path");
            {
              std::ofstream oversized(automaticFiles.Path(L"update-resume.v1"), std::ios::binary);
              oversized << std::string(sd::install::kRecordLimit + 1, 'x');
            }
            Require(resumes.ReadActive(reservation, {utc, ticks}).discarded && !automaticFiles.Exists(L"update-resume.v1"),
              "oversized resume file was left blocking progress");
            automaticFiles.WriteRecord(L"update-resume.v1", "unknown resume format");
            Reject([&] { resumes.Publish(reservation, marker); }, "RECOVERY_REQUIRED");
            Require(!automaticFiles.Exists(L"update-resume.v1"), "publisher granted a new resume while clearing an invalid record");
            resumes.Publish(reservation, marker);
          }
          auto visibleOpen = marker;
          visibleOpen.mode = sd::install::ResumeMode::visibleOpen;
          visibleOpen.attempt = visibleOpen.commit;
          visibleOpen.skip.reset();
          for (const auto* reservation : {&marker, &visibleOpen}) {
            {
              sd::install::Lease publisher(automaticPaths, true);
              resumes.Remove(publisher, marker);
              resumes.Publish(publisher, *reservation);
            }
            const auto priorMarker = automaticFiles.ReadRecord(L"update-resume.v1");
            Require(!run() && admissionChecks == 0 && !source.calls && !process.calls &&
              automaticFiles.ReadRecord(L"update-resume.v1") == priorMarker,
              "scheduled parent changed the intact opening reservation from another session");
          }
          {
            sd::install::Lease publisher(automaticPaths, true);
            Require(resumes.Remove(publisher, visibleOpen), "scheduled parent lost the visibleOpen marker");
            resumes.Publish(publisher, marker);
          }
          OutcomeStore scheduledOutcomes(automaticPaths);
          Require(!scheduledOutcomes.ReadCheck(), "a live resume marker created a scheduled attempt");
          std::string lastStorageAttempt;
          const auto verifyStorageFailure = [&] {
            Require(!run() && !source.calls && !process.calls, "scheduled parent worked through resume storage failure");
            const auto outcome = scheduledOutcomes.ReadCheck();
            Require(outcome && outcome->code == "STORAGE_IO" && outcome->state == CheckState::failed &&
              outcome->stage == CheckStage::handoff && outcome->attempt != lastStorageAttempt,
              "resume storage failure lost its fresh diagnostic");
            lastStorageAttempt = outcome->attempt;
          };
          {
            const sd::Handle locked(CreateFileW(automaticFiles.Path(L"update-resume.v1").c_str(), GENERIC_READ, 0,
              nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(locked.valid(), "could not lock the active resume file");
            verifyStorageFailure();
          }
          {
            sd::install::Lease reservation(automaticPaths, true);
            Require(resumes.Remove(reservation, marker), "failed read removed the active marker");
          }
          {
            std::ofstream oversized(automaticFiles.Path(L"update-resume.v1"), std::ios::binary);
            oversized << std::string(sd::install::kRecordLimit + 1, 'x');
          }
          {
            const sd::Handle locked(CreateFileW(automaticFiles.Path(L"update-resume.v1").c_str(), GENERIC_READ, FILE_SHARE_DELETE,
              nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            Require(locked.valid(), "could not deny content open on the oversized resume file");
            verifyStorageFailure();
          }
          {
            const sd::Handle locked(CreateFileW(automaticFiles.Path(L"update-resume.v1").c_str(), GENERIC_READ,
              FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
            OVERLAPPED range{};
            range.Offset = static_cast<DWORD>(sd::install::kRecordLimit);
            Require(locked.valid() && LockFileEx(locked.get(), LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY,
              0, 1, 0, &range), "could not lock the oversized resume tail");
            verifyStorageFailure();
            Require(UnlockFileEx(locked.get(), 0, 1, 0, &range) != FALSE, "could not unlock the oversized resume tail");
          }
          Require(automaticFiles.Exists(L"update-resume.v1") && !run() && !source.calls && !process.calls &&
            !automaticFiles.Exists(L"update-resume.v1"), "oversized file was removed before it could be read");
          {
            sd::install::Lease reservation(automaticPaths, true);
            automaticFiles.WriteRecord(L"update-resume.v1", "damaged record");
          }
          Require(!run() && !source.calls && !process.calls && !automaticFiles.Exists(L"update-resume.v1"),
            "scheduled parent applied a release while discarding malformed launch data");
          {
            sd::install::Lease reservation(automaticPaths, true);
            resumes.Publish(reservation, marker);
          }
          ticks += 120000;
          process.beforeReady = [&] { ticks += 45 * 60 * 1000; };
          Require(!run() && source.calls == 1 && process.calls == 1 &&
            WaitForSingleObject(process.permit->get(), 0) == WAIT_TIMEOUT, "budget expired after ACK but before permit");
          const auto timedOut = OutcomeStore(automaticPaths).ReadCheck();
          Require(timedOut && timedOut->code == "TIMEOUT" && timedOut->pendingId == selected.consent.id &&
            timedOut->target == modern.version && timedOut->stage == CheckStage::handoff, "silent timeout lost exact diagnostic");
          utc += 59;
          Require(!run() && source.calls == 1 && process.calls == 1, "scheduled parent ignored durable minute cooldown");
          ++utc;
          process.beforeReady = {};
          Require(run() && source.calls == 2 && process.calls == 2 &&
            process.arguments.find(L" --apply-pending-auto-silent ") != std::wstring::npos &&
            WaitForSingleObject(process.permit->get(), 0) == WAIT_OBJECT_0 &&
            !std::filesystem::exists(automaticPaths.data / L"owner.json") && automaticFiles.Inspect(L"ServerDeck.exe") == filesBefore,
            "scheduled parent entered UI ownership or modified files instead of transferring authority");
          continue;
        }
        sd::install::Lease lease(automaticPaths, true);
        OutcomeStore outcomes(automaticPaths);
        sd::install::Executor executor(automaticFiles, lease, registration, validator, [&](const char* point) {
          if (std::string(point) != "journal") return;
          const auto intent = outcomes.ReadApply();
          const auto journal = sd::install::DecodeJournal(automaticFiles.ReadRecord(L"journal.v1"));
          Require(intent && intent->state == ApplyState::applying && intent->attempt == journal.id && intent->consentId == selected.consent.id,
            "prepared was written without matching durable admission");
        });
        Source source; source.bytes = modernCatalog;
        Reject([&] { sd::install::ApplySelectedPending(executor, automaticPending, lease, selected.consent, offered, policy, source); }, "SOURCE_CHANGED");
        Require(source.calls == 0 && !outcomes.ReadApply(), "manual helper accepted automatic consent");
        if (revoke) source.duringFetch = [&] { preferences->Save(WithUpdateMode(preferences->Load(), UpdateMode::manual)); };
        int sessionChecks = 0;
        const bool applied = sd::install::ApplySelectedPending(executor, automaticPending, lease, selected.consent, offered, policy, source,
          [] { return 100000; }, {}, sd::install::PendingHandoffMode::automaticSilent, [&] {
            if (++sessionChecks == 2 && logoff) throw Failure("OWNER_OTHER_LOGON");
          });
        const auto durable = outcomes.ReadApply();
        Require(applied == (!revoke && !logoff) && source.calls == 1 && sessionChecks == 2 && durable && durable->consentId == selected.consent.id &&
          durable->target == modern.version && durable->app == selected.consent.app && durable->setup == selected.consent.setup &&
          !automaticFiles.Exists(L"pending/defer-once.v1"), "silent update lost exact result or used manual deferral");
        if (revoke || logoff) {
          Require(durable->state == ApplyState::failed && durable->code == (revoke ? "CANCELLED" : "OWNER_OTHER_LOGON") && executor.Current()->version == before.version &&
            !automaticFiles.Exists(L"journal.v1") && automaticPending.Read(lease)->consent.id == selected.consent.id,
            "revoked policy reached prepared or retired unmodified consent");
        } else {
          const auto proof = automaticFiles.ReadRecord(L"commit.v1");
          Require(durable->state == ApplyState::installed && proof.find("SDCOMMIT001\n" + durable->attempt + '\n') == 0 &&
            executor.Current()->version == modern.version && !automaticPending.Read(lease), "silent update did not commit the admitted transaction");
        }
      }
    }
    for (const auto* stop : {"none", "pending-owner", "pending-setup", "pending-catalog", "pending-verified", "pending-committed"}) {
      const auto scenario = root / sd::Wide(stop); sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      sd::SecureDirectory(paths.data); { std::ofstream sentinel(paths.data / L"keep"); sentinel << "retain"; }
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      auto first = store.Download(old, oldCatalog, 100000, transport, cancel, commit);
      const auto manual = EncodePending(first.consent);
      Require(manual.rfind("SDPENDING001\n", 0) == 0 && !DecodePending(manual).policyGeneration &&
        DecodePending(manual).setup == first.consent.setup, "manual pending codec");
      auto automatic = first.consent;
      automatic.policyGeneration = 42;
      const auto v2 = EncodePending(automatic);
      Require(v2.rfind("SDPENDING002\n", 0) == 0 && DecodePending(v2).policyGeneration == 42 &&
        EncodePending(DecodePending(v2)) == v2, "automatic pending lost authority");
      Reject([&] { DecodePending("SDPENDING001" + v2.substr(12)); }, "RECOVERY_REQUIRED");
      automatic.policyGeneration = 0;
      Reject([&] { EncodePending(automatic); }, "RECOVERY_REQUIRED");
      Reject([&] { DecodePending(EncodePending(first.consent) + "x"); }, "RECOVERY_REQUIRED");
      {
        sd::install::Lease maintenance(paths, false); Require(store.Read(maintenance)->release.version == old.version, "initial ready");
        Reject([&] { store.CleanupInactive(maintenance, first.consent.slot); }, "BUSY");
      }
      PendingStore injected(paths, policy, validator, [&](const char* point) { if (std::string(stop) == point) throw Interrupted{}; });
      transport.body = newBytes;
      bool preferenceWritten = false;
      try { injected.Download(next, newCatalog, 100000, transport, cancel, commit, [&](uint64_t, std::optional<uint64_t>) {
        if (!preferenceWritten) {
          auto prefs = MakeFilePreferenceStore(paths); Preferences value; value.mode = UpdateMode::manual;
          prefs->Save(value); preferenceWritten = true;
        }
      }); } catch (const Interrupted&) {}
      {
        sd::install::Lease maintenance(paths, false);
        const auto active = store.Read(maintenance); const bool committed = std::string(stop) == "none" || std::string(stop) == "pending-committed";
        Require(active && active->release.version == (committed ? next.version : old.version), "interruption lost ready");
      }
      store.Download(next, newCatalog, 100000, transport, cancel, commit);
      {
        sd::install::Lease maintenance(paths, false); Require(store.Read(maintenance)->release.version == next.version, "replacement retry");
      }
      Require(std::filesystem::file_size(paths.data / L"keep") == 6, "data sentinel changed");
      if (std::string(stop) != "pending-owner") Require(preferenceWritten, "download blocked preferences");
    }
    {
      const auto scenario = root / L"published-cleanup-fault"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      std::unique_ptr<sd::Handle> blocker; bool notified = false;
      const PendingCommit fault = [&](const PendingConsent&, const PendingWrite& write) {
        write([&] {
          notified = true;
          // A synthetic open file denies deletion of the already-flushed marker
          // after pointer rename, exercising the actual adapter failure boundary.
          blocker = std::make_unique<sd::Handle>(CreateFileW(sd::ExtendedPath(paths.install / L".stage-owner.v1").c_str(),
            GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr));
          Require(blocker->valid(), "marker blocker");
        });
      };
      const auto ready = store.Download(old, oldCatalog, 100000, transport, cancel, fault);
      Require(notified && blocker && blocker->valid() && std::filesystem::exists(paths.install / L".stage-owner.v1"), "post-publish cleanup fault not injected");
      blocker.reset();
      sd::install::Lease maintenance(paths, false);
      Require(store.Read(maintenance)->consent.id == ready.consent.id, "published pointer lost after cleanup failure");
      sd::install::Files files(paths); files.CleanupStaging();
      Require(!std::filesystem::exists(paths.install / L".stage-owner.v1"), "committed stage could not be reclaimed");
    }
    {
      const auto scenario = root / L"cancel-and-trust"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto first = store.Download(old, oldCatalog, 100000, transport, cancel, commit);
      transport.body = newBytes;
      Reject([&] { store.Download(next, newCatalog, 100000, transport, cancel, commit, [&](uint64_t bytes, std::optional<uint64_t>) { if (bytes) cancel = true; }); }, "CANCELLED");
      cancel = false;
      const PendingCommit cancelGate = [&](const PendingConsent&, const PendingWrite&) { cancel = true; throw Failure("CANCELLED"); };
      Reject([&] { store.Download(next, newCatalog, 100000, transport, cancel, cancelGate); }, "CANCELLED"); cancel = false;
      Reject([&] { store.Download(next, oldCatalog, 100000, transport, cancel, commit); }, "RECOVERY_REQUIRED");
#ifndef SERVERDECK_PQ_TEST_CATALOG
      const auto requests = transport.requests;
      Reject([&] { store.Download(next, newCatalog, 100101, transport, cancel, commit); }, "SOURCE_EXPIRED");
      Require(requests == transport.requests, "expired consent downloaded");
#endif
      sd::install::Files files(paths); const auto inactive = 1 - first.consent.slot;
      const std::string foreign = "foreign bytes"; bool inserted = false;
      Reject([&] { store.Download(next, newCatalog, 100000, transport, cancel, commit, [&](uint64_t bytes, std::optional<uint64_t>) {
        if (bytes && !inserted) {
          files.WriteArtifact(PendingPath(inactive, L"ServerDeckSetup.exe"), reinterpret_cast<const uint8_t*>(foreign.data()), foreign.size()); inserted = true;
        }
      }); }, "RECOVERY_REQUIRED");
      sd::install::Lease maintenance(paths, false); Require(store.Read(maintenance)->consent.id == first.consent.id, "cancel replaced prior ready");
      Reject([&] { store.CleanupInactive(maintenance, inactive); }, "RECOVERY_REQUIRED");
      Require(files.Inspect(PendingPath(inactive, L"ServerDeckSetup.exe")).size == foreign.size(), "foreign file deleted");
    }
    {
      const auto scenario = root / L"verified-retire"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      sd::install::Files files(paths);
      PendingStore store(paths, policy, validator, [&](const char* stage) {
        if (std::string(stage) == "pending-retired") throw Failure("STORAGE_IO");
      });
      Transport transport; transport.body = newBytes; std::atomic<bool> cancel{false};
      const auto ready = store.Download(next, newCatalog, 100000, transport, cancel, commit);
      auto different = ready.consent;
      different.id = sd::Utf8(sd::Uuid());
      Reject([&] { store.RetireVerified(different, RetirementReason::revoked, commit); }, "SOURCE_CHANGED");
      Require(!files.Exists(kVerifiedRetirementPath) && store.Restore()->consent.id == ready.consent.id,
        "retiring a stale consent changed the active slot");
      Reject([&] { store.RetireVerified(ready.consent, RetirementReason::revoked, commit); }, "STORAGE_IO");
      const auto proof = files.ReadRecord(kVerifiedRetirementPath);
      Require(DecodeVerifiedRetirement(proof).consent.id == ready.consent.id && !files.Exists(L"pending/tombstone.v1"),
        "verified retirement changed the shared 006 tombstone");
      Reject([&] { DecodeRetirement(proof); }, "RECOVERY_REQUIRED");
      {
        sd::install::Lease maintenance(paths, false);
        Require(files.Exists(L"pending/consent.v1") && !store.Read(maintenance) &&
          store.Notice().code == "RELEASE_REVOKED", "durable retirement did not hide the exact active pointer");
      }
      PendingStore reopened(paths, policy, validator);
      Require(!reopened.Restore() && reopened.Notice().code == "RELEASE_REVOKED" &&
        !files.Exists(L"pending/consent.v1") && !files.Exists(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe")),
        "next owner did not resume retirement cleanup");
      transport.body = oldBytes;
      const auto replacement = reopened.Download(old, oldCatalog, 100000, transport, cancel, commit);
      Require(reopened.Restore()->consent.id == replacement.consent.id && reopened.Notice().code.empty() &&
        !files.Exists(L"pending/tombstone.v1") && reopened.RetiredNotice().version == ready.release.version.text &&
        reopened.RetiredNotice().code == "RELEASE_REVOKED",
        "slot reuse lost the retirement or affected replacement consent");
      {
        sd::install::Lease lease(paths, true);
        const sd::install::Installation installed{replacement.consent.sid, replacement.consent.version,
          replacement.consent.app, replacement.consent.setup, {}, {}};
        Require(installed.version < ready.release.version && !reopened.PrepareStartup(lease, installed) &&
          !files.Exists(L"pending/tombstone.v1") && !files.Exists(L"pending/consent.v1") &&
          reopened.RetiredNotice().version == ready.release.version.text,
          "consuming older B overwrote the independent retirement of A");
      }
    }
    for (const auto* mode : {"consumed", "superseded", "changed"}) {
      const auto scenario = root / sd::Wide(std::string("retire-") + mode); sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto ready = store.Download(old, oldCatalog, 100000, transport, cancel, commit);
      sd::install::Installation installed{ready.consent.sid, ready.consent.version, ready.consent.app, ready.consent.setup, {}, {}};
      if (std::string(mode) == "superseded") installed.version = next.version;
      if (std::string(mode) == "changed") installed.setup.hash.assign(64, 'c');
      sd::install::Files files(paths);
      {
        sd::Handle mapped(CreateFileW(sd::ExtendedPath(files.Path(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe"))).c_str(),
          GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
        Require(mapped.valid(), "mapped helper fixture"); sd::install::Lease lease(paths, true);
        Require(!store.PrepareStartup(lease, installed) && !files.Exists(L"pending/consent.v1") && files.Exists(L"pending/tombstone.v1"),
          "mapped retired helper remained eligible");
        Require(!store.Read(lease), "retired pointer restored ready");
        Require(store.Notice().code == (std::string(mode) == "changed" ? "SOURCE_CHANGED" : ""), "retirement notice");
        Require(!store.CleanupRetired(lease), "mapped helper falsely cleaned");
      }
      {
        sd::install::Lease lease(paths, true);
        Require(store.CleanupRetired(lease) && !files.Exists(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe")), "retired helper not reclaimed after exit");
        if (std::string(mode) == "changed") {
          installed.version = next.version;
          Require(!store.PrepareStartup(lease, installed) && store.Notice().code.empty() && !files.Exists(L"pending/tombstone.v1"),
            "newer manual install retained old same-version mismatch");
        }
      }
      transport.body = newBytes; const auto newer = store.Download(next, newCatalog, 100000, transport, cancel, commit);
      {
        sd::install::Lease lease(paths, false);
        files.WriteRecord(L"pending/tombstone.v1", EncodeRetirement({ready.consent, mode}));
        Require(store.CleanupRetired(lease) && store.Read(lease)->consent.id == newer.consent.id && store.Notice().code.empty(),
          "stale retirement deleted/suppressed new pending identity");
      }
    }
    for (const auto* point : {"pending-retired", "retired-detached", "retired-files-cleaned"}) {
      const auto scenario = root / sd::Wide(point); sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto ready = store.Download(old, oldCatalog, 100000, transport, cancel, commit);
      const sd::install::Installation installed{ready.consent.sid, ready.consent.version, ready.consent.app, ready.consent.setup, {}, {}};
      sd::install::Lease lease(paths, true); sd::install::Files files(paths);
      files.WriteRecord(L"installation.v1", sd::install::EncodeInstallation(installed)); files.WriteRecord(L"commit.v1", "unchanged proof sentinel\n");
      PendingStore injected(paths, policy, validator, [&](const char* stage) { if (std::string(stage) == point) throw Interrupted{}; });
      bool interrupted = false; try { injected.PrepareStartup(lease, installed); } catch (const Interrupted&) { interrupted = true; }
      Require(interrupted && !store.Read(lease), "interruption restored retired readiness");
      Require(!store.PrepareStartup(lease, installed) && !files.Exists(L"pending/consent.v1") &&
        files.ReadRecord(L"installation.v1") == sd::install::EncodeInstallation(installed) && files.ReadRecord(L"commit.v1") == "unchanged proof sentinel\n",
        "retirement recovery changed installation/commit");
    }
    {
      const auto scenario = root / L"defer-once"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto ready = store.Download(old, oldCatalog, 100000, transport, cancel, commit); const auto attempt = sd::Utf8(sd::Uuid());
      {
        sd::install::Lease lease(paths, true); sd::install::Files files(paths);
        store.DeferOnce(lease, ready.consent, "NETWORK_UNAVAILABLE", attempt);
        const auto encoded = files.ReadRecord(L"pending/defer-once.v1");
        Require(DecodeDeferral(encoded).attempt == attempt && !DecodeDeferral(encoded).consumed, "deferral codec");
        Reject([&] { DecodeDeferral(encoded + "extra\n"); }, "RECOVERY_REQUIRED");
        Reject([&] { EncodeDeferral({ready.consent, attempt, "secret arbitrary text", false}); }, "RECOVERY_REQUIRED");
        int latches = 0;
        Require(store.ConsumeDeferOnce(lease, [&](const std::string& code) { Require(code == "NETWORK_UNAVAILABLE", "code"); ++latches; }), "deferral not consumed");
        Require(!store.ConsumeDeferOnce(lease, [&](const std::string&) { ++latches; }) && latches == 1, "deferral repeated across invocations");
        Require(store.Read(lease)->consent.id == ready.consent.id && store.Notice().code == "NETWORK_UNAVAILABLE", "fallback lost ready bytes/status");
        store.DeferOnce(lease, ready.consent, "TIMEOUT", attempt); bool invocationDeferred = false;
        PendingStore injected(paths, policy, validator, [](const char* stage) { if (std::string(stage) == "defer-consumed") throw Interrupted{}; });
        try { injected.ConsumeDeferOnce(lease, [&](const std::string&) { invocationDeferred = true; }); } catch (const Interrupted&) {}
        Require(invocationDeferred && !store.ConsumeDeferOnce(lease, [](const std::string&) {}), "startup retry lost invocation defer latch");
        auto unrelated = ready.consent; unrelated.id = sd::Utf8(sd::Uuid());
        Reject([&] { store.DeferOnce(lease, unrelated, "TIMEOUT", attempt); }, "SOURCE_CHANGED");
        store.DeferOnce(lease, ready.consent, "TIMEOUT", attempt);
      }
      transport.body = newBytes; const auto newer = store.Download(next, newCatalog, 100000, transport, cancel, commit);
      {
        sd::install::Lease lease(paths, true); bool skipped = false;
        Require(!store.ConsumeDeferOnce(lease, [&](const std::string&) { skipped = true; }) && !skipped &&
          store.Read(lease)->consent.id == newer.consent.id && store.Notice().code.empty(), "old fallback skipped replacement consent");
        sd::install::Files files(paths); auto foreign = ready.consent; foreign.sid = "S-1-5-18";
        files.WriteRecord(L"pending/defer-once.v1", EncodeDeferral({foreign, attempt, "TIMEOUT", false}));
        Reject([&] { store.Read(lease); }, "RECOVERY_REQUIRED");
      }
    }
    {
      const auto scenario = root / L"retirement-owner-mismatch"; sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      PendingStore store(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto ready = store.Download(old, oldCatalog, 100000, transport, cancel, commit);
      const sd::install::Installation installed{ready.consent.sid, ready.consent.version, ready.consent.app, ready.consent.setup, {}, {}};
      sd::install::Lease lease(paths, true); sd::install::Files files(paths); auto foreign = ready.consent; foreign.id = sd::Utf8(sd::Uuid());
      files.WriteRecord(PendingPath(ready.consent.slot, L"owner.v1"), EncodePending(foreign));
      Reject([&] { store.PrepareStartup(lease, installed); }, "RECOVERY_REQUIRED");
      Require(files.ReadRecord(L"pending/consent.v1") == EncodePending(ready.consent) && !files.Exists(L"pending/tombstone.v1") &&
        files.Exists(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe")), "invalid owner retired consent or deleted files");
      const auto retirement = EncodeRetirement({ready.consent, "consumed"});
      Require(DecodeRetirement(retirement).consent.id == ready.consent.id, "retirement codec");
      Reject([&] { DecodeRetirement(retirement + "\n"); }, "RECOVERY_REQUIRED");
      Reject([&] { EncodeRetirement({ready.consent, "unknown"}); }, "RECOVERY_REQUIRED");
    }
    Require(sd::install::DecodeBuildVersion("SDBUILD001\n0.2.0\n").text == "0.2.0", "mapped build version codec");
    Require(sd::install::ReadBuildVersion(GetModuleHandleW(nullptr)).text == "9.8.12" &&
      sd::install::ReadFileBuildVersion(sd::install::ModuleFile()).text == "9.8.12" &&
      !sd::install::ReadEmbeddedPolicy(GetModuleHandleW(nullptr)), "resource-only build identity mapping");
    const auto image = ResourceFixture();
    Require(sd::install::ParseRawResource(image.data(), image.size(), L"SERVERDECK_BUILD_V1", 128) == std::optional<std::string>{"SDBUILD001\n0.2.0\n"} &&
      !sd::install::ParseRawResource(image.data(), image.size(), L"SERVERDECK_TRUST_V1", 8192), "raw resource fixture");
    for (const auto offset : {size_t(0), size_t(60), size_t(132), size_t(152), size_t(212), size_t(260), size_t(280), size_t(524), size_t(560), size_t(608)}) {
      auto bad = image; std::fill(bad.begin() + offset, bad.begin() + offset + 4, uint8_t{255});
      Reject([&] { sd::install::ParseRawResource(bad.data(), bad.size(), L"SERVERDECK_BUILD_V1", 128); }, "INVALID_ARTIFACT");
    }
    Reject([&] { sd::install::ParseRawResource(image.data(), 64, L"SERVERDECK_BUILD_V1", 128); }, "INVALID_ARTIFACT");
    Require(sd::install::DecodeBuildVersion("SDBUILD001\n0.1.1\n").text == "0.1.1", "stable mapped build codec");
    for (const auto* invalid : {"SDBUILD001\n0.2\n", "SDBUILD001\n0.2.0\nextra\n", "SDBUILD001\n0.2.0\r\n"})
      Reject([&] { sd::install::DecodeBuildVersion(invalid); }, "INVALID_ARTIFACT");
    for (const auto* scenarioName : {"restart-ready", "restart-timeout", "restart-invalid", "gui-ready", "gui-unconfigured", "gui-timeout", "gui-timeout-defer-io", "gui-timeout-defer-checkpoint", "gui-bad-cache", "helper-offline", "helper-invalid",
        "helper-success", "helper-stale", "helper-outcome-io", "helper-admitted", "helper-registered", "helper-committed"
#ifdef SERVERDECK_PQ_TEST_CATALOG
        , "helper-pq-invalid-source", "helper-pq-legacy-source"
#endif
        }) {
      const auto scenario = root / sd::Wide(scenarioName); sd::SecureDirectory(scenario);
      const sd::install::Paths paths{scenario / L"install", scenario / L"data", scenario / L"programs", sd::UserSid()};
      const std::string app = "synthetic app", initialSetup = "initial installed setup";
      const sd::install::Package baseline{ParseVersion("0.1.0"), {reinterpret_cast<const uint8_t*>(app.data()), app.size()},
        {reinterpret_cast<const uint8_t*>(initialSetup.data()), initialSetup.size()}};
      const sd::install::Package candidate{old.version, baseline.app, {reinterpret_cast<const uint8_t*>(oldBytes.data()), oldBytes.size()}};
      Registration registration; sd::install::Files files(paths);
      { sd::install::Lease lease(paths, true); sd::install::Executor executor(files, lease, registration, validator); executor.Apply(baseline, true); }
      { std::ofstream data(paths.data / L"startup-data-sentinel", std::ios::binary); data << "unchanged user data"; }
      PendingStore pending(paths, policy, validator); Transport transport; transport.body = oldBytes; std::atomic<bool> cancel{false};
      const auto ready = pending.Download(old, oldCatalog, 100000, transport, cancel, commit);
      const std::string mode(scenarioName);
      const auto replacement = mode == "restart-ready"
        ? std::optional<PendingUpdate>{pending.Download(old, oldCatalog, 100000, transport, cancel, commit)}
        : std::nullopt;
      sd::install::Lease lease(paths, true); sd::install::Executor executor(files, lease, registration, validator);
      Launch process; sd::install::StartupInvocation invocation;
      const auto restart = [&](const PendingUpdate& target) {
        sd::install::PrepareUpdateRestart(executor, pending, lease, paths, baseline.version, process,
          target.release.version, target.consent.id);
      };
      if (replacement) {
        Require(replacement->release.version == ready.release.version &&
          replacement->consent.id != ready.consent.id, "same-version replacement fixture");
        Reject([&] { restart(ready); }, "SOURCE_CHANGED");
        Require(!process.calls && lease.Owns(paths, true) &&
          pending.Read(lease)->consent.id == replacement->consent.id, "stale restart modified or handed off replacement");
        restart(*replacement);
        Require(process.calls == 1 && executor.Current()->version == baseline.version &&
          lease.Owns(paths, true), "exact restart changed installation or lost owner");
      } else if (mode == "restart-timeout" || mode == "restart-invalid") {
        if (mode == "restart-invalid") {
          files.WriteRecord(PendingPath(ready.consent.slot, L"owner.v1"), "invalid ownership\n");
          Reject([&] { restart(ready); }, "RECOVERY_REQUIRED");
          Require(!process.calls, "invalid restart spawned helper");
        } else {
          if (mode == "restart-timeout") {
            process.result = WAIT_TIMEOUT;
            Reject([&] { restart(ready); }, "TIMEOUT");
            Require(lease.Owns(paths, true) && files.Exists(L"pending/consent.v1"), "restart failure lost owner/consent");
            process.result = WAIT_OBJECT_0;
          }
          const auto before = process.calls;
          restart(ready);
          Require(process.calls == before + 1 && executor.Current()->version == baseline.version && lease.Owns(paths, true), "restart mutated installation or lost owner");
        }
      } else if (mode == "gui-ready") {
        Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::handedOff &&
          process.calls == 1 && executor.Current()->version == baseline.version, "parent entered host or mutated before helper");
      } else if (mode == "gui-unconfigured") {
        PendingStore unconfigured(paths, Policy{}, validator);
        Require(sd::install::PrepareGuiStartup(executor, unconfigured, lease, paths, baseline.version, invocation, process, false) == sd::install::StartupAction::host &&
          !process.calls && files.Exists(L"pending/consent.v1"), "unconfigured build tried pending helper/network or lost consent");
      } else if (mode == "gui-bad-cache") {
        files.WriteRecord(PendingPath(ready.consent.slot, L"owner.v1"), "invalid ownership\n");
        Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::host &&
          invocation.deferred && invocation.code == "RECOVERY_REQUIRED" && !process.calls && executor.Current()->version == baseline.version &&
          files.Exists(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe")), "optional cache corruption blocked verified app or erased unknown bytes");
      } else if (mode == "gui-timeout-defer-io" || mode == "gui-timeout-defer-checkpoint") {
        process.result = WAIT_TIMEOUT;
        const auto defer = L"pending/defer-once.v1";
        files.WriteRecord(defer, EncodeDeferral({ready.consent, sd::Utf8(sd::Uuid()), "TIMEOUT", true}));
        std::unique_ptr<sd::Handle> locked;
        if (mode == "gui-timeout-defer-io") {
          locked = std::make_unique<sd::Handle>(CreateFileW(sd::ExtendedPath(files.Path(defer)).c_str(), GENERIC_READ,
            FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr)); Require(locked->valid(), "defer IO fixture");
        }
        int faults = 0;
        PendingStore failing(paths, policy, validator, [&](const char* stage) {
          if (mode == "gui-timeout-defer-checkpoint" && std::string(stage) == "defer-written") { ++faults; throw Failure("STORAGE_IO"); }
        });
        for (int attempt = 0; attempt < 2; ++attempt)
          Require(sd::install::PrepareGuiStartup(executor, failing, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::host &&
            invocation.deferred && process.calls == 1 && executor.Current()->version == baseline.version,
            "optional deferral failure blocked verified GUI or repeated helper");
        Require(mode != "gui-timeout-defer-checkpoint" || faults == 1, "deferral checkpoint not exercised");
      } else if (mode == "gui-timeout") {
        process.result = WAIT_TIMEOUT;
        Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::host &&
          invocation.deferred && pending.Read(lease) && pending.Notice().code == "TIMEOUT", "timeout did not fall back to old installation");
        Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::host &&
          process.calls == 1, "startup retry repeated failed handoff");
      } else {
        Source source; source.bytes = signer.Catalog(old, true);
        std::vector<sd::install::MaintenanceStage> stages;
        const auto report = [&](sd::install::MaintenanceStage stage) { stages.push_back(stage); };
#ifdef SERVERDECK_PQ_TEST_CATALOG
        if (mode == "helper-pq-invalid-source" || mode == "helper-pq-legacy-source") {
          if (mode == "helper-pq-invalid-source") source.bytes.back() = 'x';
          else { LegacySigner legacy; source.bytes = legacy.Catalog(old, true); }
          const auto beforeConsent = files.ReadRecord(L"pending/consent.v1");
          const auto before = *executor.Current();
          Require(!sd::install::ApplySelectedPending(executor, pending, lease, ready.consent, candidate, policy, source, {}, report),
            "untrusted fresh source applied");
          Require(source.calls == 1 && executor.Current()->version == before.version && executor.Current()->app == before.app &&
            executor.Current()->setup == before.setup && executor.Current()->consumedVersion.empty() &&
            files.ReadRecord(L"pending/consent.v1") == beforeConsent && pending.Read(lease)->consent.id == ready.consent.id &&
            files.Inspect(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe")) == ready.consent.setup,
            "untrusted fresh003/legacy002 changed installation or consent bytes");
        } else
#endif
        if (mode == "helper-offline") {
          source.failure = "NETWORK_UNAVAILABLE";
          Require(!sd::install::ApplySelectedPending(executor, pending, lease, ready.consent, candidate, policy, source, {}, report) &&
            executor.Current()->version == baseline.version && source.calls == 1, "offline helper changed installation");
          Require(stages == std::vector<sd::install::MaintenanceStage>{sd::install::MaintenanceStage::recovering,
            sd::install::MaintenanceStage::revalidating, sd::install::MaintenanceStage::recovering}, "offline helper falsely reported applying");
          Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::host &&
            invocation.deferred && !process.calls && pending.Read(lease), "fallback invocation looped or lost consent");
          sd::install::StartupInvocation ordinaryLaunch;
          Require(sd::install::PrepareGuiStartup(executor, pending, lease, paths, baseline.version, ordinaryLaunch, process) == sd::install::StartupAction::handedOff &&
            process.calls == 1, "next ordinary launch could not retry");
        } else if (mode == "helper-invalid") {
          const Failure error("INVALID_ARTIFACT");
          Require(!sd::install::ResolvePendingFailure(executor, pending, lease, ready.consent, error) &&
            executor.Current()->version == baseline.version && pending.Read(lease) && pending.Notice().code == "INVALID_ARTIFACT",
            "post-parent validation failure failed to preserve old install/status");
        } else if (mode == "helper-outcome-io") {
          OutcomeStore outcomes(paths);
          const ApplyOutcome prior{sd::Utf8(sd::Uuid()), ready.consent.id, ready.consent.version, ready.consent.app, ready.consent.setup,
            99999, ApplyState::failed, "NETWORK_UNAVAILABLE"};
          outcomes.Save(prior, lease);
          const sd::Handle locked(CreateFileW(sd::ExtendedPath(files.Path(L"update-apply-outcome.v1")).c_str(), GENERIC_READ,
            FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
          Require(locked.valid(), "locked apply record fixture");
          Reject([&] { sd::install::ApplySelectedPending(executor, pending, lease, ready.consent, candidate, policy, source); }, "STORAGE_IO");
          const auto stored = outcomes.ReadApply();
          Require(source.calls == 1 && stored && stored->attempt == prior.attempt && !files.Exists(L"journal.v1") &&
            executor.Current()->version == baseline.version && pending.Read(lease)->consent.id == ready.consent.id,
            "outcome IO failure reached prepared or changed installed bytes");
        } else if (mode == "helper-admitted" || mode == "helper-registered" || mode == "helper-committed") {
          const bool admittedOnly = mode == "helper-admitted";
          const auto point = admittedOnly ? "update-admitted" : mode == "helper-registered" ? "registered" : "committed";
          sd::install::Executor interrupted(files, lease, registration, validator, [&](const char* stage) { if (std::string(stage) == point) throw Interrupted{}; });
          bool stopped = false;
          try { sd::install::ApplySelectedPending(interrupted, pending, lease, ready.consent, candidate, policy, source); } catch (const Interrupted&) { stopped = true; }
          OutcomeStore outcomes(paths);
          const auto previous = outcomes.ReadApply();
          Require(stopped && previous && previous->state == ApplyState::applying && previous->consentId == ready.consent.id &&
            files.Exists(L"journal.v1") != admittedOnly, "wrong transaction phase at interruption");
          const auto recovered = executor.PrepareStartup();
          const auto final = outcomes.ReadApply();
          Require(final && final->attempt == previous->attempt && source.calls == 1, "recovery lost admitted update identity");
          if (admittedOnly) {
            Require(final->state == ApplyState::failed && final->code == "UPDATE_INTERRUPTED" && recovered.version == baseline.version &&
              pending.PrepareStartup(lease, recovered)->consent.id == ready.consent.id, "admission without journal failed to preserve old install");
          } else {
            const auto proof = files.ReadRecord(L"commit.v1");
            Require(final->state == ApplyState::installed && proof.find("SDCOMMIT001\n" + previous->attempt + '\n') == 0 &&
              recovered.version == old.version && recovered.consumedVersion == old.version.text && recovered.consumedSetupHash == old.setupHash &&
              !pending.PrepareStartup(lease, recovered), "interrupted committed apply lost consumption or rolled back");
          }
        } else if (mode == "helper-stale") {
          auto stale = ready.consent; stale.id = sd::Utf8(sd::Uuid());
          Reject([&] { sd::install::ApplySelectedPending(executor, pending, lease, stale, candidate, policy, source); }, "SOURCE_CHANGED");
          Require(!source.calls && executor.Current()->version == baseline.version && pending.Read(lease)->consent.id == ready.consent.id, "stale helper retargeted consent");
        } else {
          {
            sd::Handle mapped(CreateFileW(sd::ExtendedPath(files.Path(PendingPath(ready.consent.slot, L"ServerDeckSetup.exe"))).c_str(),
              GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
            Require(mapped.valid(), "mapped apply fixture");
            Require(sd::install::ApplySelectedPending(executor, pending, lease, ready.consent, candidate, policy, source, {}, report) && source.calls == 1 &&
              executor.Current()->consumedVersion == old.version.text && executor.Current()->consumedSetupHash == old.setupHash && !pending.Read(lease),
              "successful apply lost durable consumption or repeated freshness");
            Require(stages == std::vector<sd::install::MaintenanceStage>{sd::install::MaintenanceStage::recovering,
              sd::install::MaintenanceStage::revalidating, sd::install::MaintenanceStage::applying, sd::install::MaintenanceStage::recovering} &&
              std::wstring(sd::install::MaintenanceText(sd::install::MaintenanceStage::applying)) == L"Применяем обновление ServerDeck…",
              "helper status omitted applying or used wrong data");
          }
          PendingStore rotated(paths, Policy{}, validator);
          Require(!rotated.PrepareStartup(lease, *executor.Current()), "consumed cleanup required retired signing root");
          Require(sd::install::PrepareGuiStartup(executor, rotated, lease, paths, baseline.version, invocation, process) == sd::install::StartupAction::relaunch &&
            sd::install::PrepareGuiStartup(executor, rotated, lease, paths, old.version, invocation, process) == sd::install::StartupAction::host && !process.calls,
            "recovery used old mapped payload or reapplied consumed target");
        }
      }
      std::ifstream data(paths.data / L"startup-data-sentinel", std::ios::binary);
      Require(std::string((std::istreambuf_iterator<char>(data)), std::istreambuf_iterator<char>()) == "unchanged user data", "startup/apply changed user data");
    }
    std::filesystem::remove_all(root); root.clear(); std::cout << "pending update synthetic unit checks passed\n"; return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n'; if (!root.empty()) std::filesystem::remove_all(root); return 1;
  }
}
