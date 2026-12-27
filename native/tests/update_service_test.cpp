#include "update_service.h"
#include "update_records.h"
#include "security.h"
#include <bcrypt.h>
#include "pq_unit_signer.h"
#include <condition_variable>
#include <future>
#include <iostream>
#include <limits>

namespace {
void Require(bool condition, const char* message) { if (!condition) throw std::runtime_error(message); }
struct LegacySigner {
  BCRYPT_ALG_HANDLE algorithm = nullptr;
  BCRYPT_KEY_HANDLE key = nullptr;
  LegacySigner() {
    Require(BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_ECDSA_P256_ALGORITHM, nullptr, 0) >= 0, "algorithm");
    Require(BCryptGenerateKeyPair(algorithm, &key, 256, 0) >= 0 && BCryptFinalizeKeyPair(key, 0) >= 0, "key");
  }
  ~LegacySigner() { if (key) BCryptDestroyKey(key); if (algorithm) BCryptCloseAlgorithmProvider(algorithm, 0); }
  static std::string Hex(const uint8_t* bytes, size_t length) {
    std::string result; constexpr char hex[] = "0123456789abcdef";
    for (size_t i = 0; i < length; ++i) { result += hex[bytes[i] >> 4]; result += hex[bytes[i] & 15]; }
    return result;
  }
  sd::updates::Policy Policy() {
    uint8_t blob[72]{}; ULONG length = 0;
    Require(BCryptExportKey(key, nullptr, BCRYPT_ECCPUBLIC_BLOB, blob, sizeof(blob), &length, 0) >= 0 && length == 72, "export");
    return sd::updates::ParseLegacyPolicy("{\"schema\":1,\"endpoint\":\"https://updates.example/stable\",\"downloadHosts\":[\"assets.example\"],"
      "\"storeFormat\":2,\"keys\":[{\"id\":\"unit\",\"p256\":\"" + Hex(blob + 8, 64) + "\"}]}");
  }
  std::string Catalog(const std::string& records, int count = 1, uint64_t checkTime = 100000) {
    const std::string bytes = "SDRELEASES001\n" + std::to_string(checkTime - 10) + '\n' + std::to_string(checkTime + 100) + '\n' +
      std::to_string(count) + '\n' + records;
    const auto hash = sd::Sha256(reinterpret_cast<const uint8_t*>(bytes.data()), bytes.size());
    uint8_t digest[32]{}; for (size_t i = 0; i < 32; ++i) digest[i] = static_cast<uint8_t>(std::stoul(hash.substr(i * 2, 2), nullptr, 16));
    uint8_t signature[64]{}; ULONG length = 0;
    Require(BCryptSignHash(key, nullptr, digest, 32, signature, 64, &length, 0) >= 0 && length == 64, "sign");
    return "SDCATALOG001\nunit\n" + Hex(signature, 64) + '\n' + bytes;
  }
};

#ifdef SERVERDECK_PQ_TEST_CATALOG
using Signer = sd::test::PqUnitSigner;
#else
using Signer = LegacySigner;
#endif
std::string Record(const char* version = "0.2.0", const char* abi = "1") {
  return std::string(version) + "\nwindows-x64\n" + abi + "\n2\n99900\n12\n" + std::string(64, 'a') +
    "\n10\n" + std::string(64, 'b') + "\nhttps://assets.example/setup.exe\n0KLQtdGB0YI=\n";
}
struct Store : sd::updates::PreferenceStore {
  sd::updates::Preferences value;
  bool fail = false, failAfterSave = false, failLoad = false;
  sd::updates::Preferences Load() override { if (failLoad) throw sd::updates::Failure("STORAGE_IO"); return value; }
  void Save(const sd::updates::Preferences& next) override {
    if (fail) throw sd::updates::Failure("STORAGE_IO");
    value = next;
    if (failAfterSave) throw sd::updates::Failure("STORAGE_IO");
  }
};
struct Source : sd::updates::CatalogSource {
  std::string bytes, failure, validatedVersion, excludedVersion;
  sd::updates::PendingValidation pendingValidation;
  std::optional<sd::updates::Version> incompatibleLatest;
  std::optional<sd::updates::Version> missingLatestSetup;
  bool block = false, ignoreCancel = false, entered = false, released = false;
  int requests = 0;
  std::function<void()> beforeReturn;
  std::string FetchFor(const sd::updates::Release& consent, const std::atomic<bool>& cancelled) override {
    validatedVersion = consent.version.text; return Fetch(cancelled);
  }
  sd::updates::CatalogWithPendingValidation FetchWithPending(const sd::updates::Release& consent,
      const std::atomic<bool>& cancelled, const std::string&) override {
    return {FetchFor(consent, cancelled), pendingValidation, incompatibleLatest, missingLatestSetup};
  }
  sd::updates::CatalogWithPendingValidation FetchExcluding(const std::string& retiredVersion,
      const std::atomic<bool>& cancelled) override {
    excludedVersion = retiredVersion;
    return {Fetch(cancelled), {}, incompatibleLatest, missingLatestSetup};
  }
  std::mutex mutex;
  std::condition_variable changed;
  std::string Fetch(const std::atomic<bool>& cancelled) override {
    std::unique_lock<std::mutex> lock(mutex); ++requests; entered = true; changed.notify_all();
    if (block) changed.wait(lock, [&] { return released || (!ignoreCancel && cancelled.load()); });
    if (!failure.empty()) throw sd::updates::Failure(failure.c_str());
    if (beforeReturn) beforeReturn();
    return bytes;
  }
  void Entered() { std::unique_lock<std::mutex> lock(mutex); Require(changed.wait_for(lock, std::chrono::seconds(2), [&] { return entered; }), "source not entered"); }
  void Release() { std::lock_guard<std::mutex> lock(mutex); released = true; changed.notify_all(); }
};
sd::updates::PendingUpdate Pending(const sd::updates::Release& release, const std::string& catalog, uint64_t at = 100000) {
  sd::updates::PendingConsent consent{sd::Utf8(sd::Uuid()), sd::Utf8(sd::UserSid()), 0, release.version,
    {release.appSize, release.appHash}, {release.setupSize, release.setupHash},
    sd::Sha256(reinterpret_cast<const uint8_t*>(catalog.data()), catalog.size()), at};
  return {consent, release, catalog};
}
struct Artifacts : sd::updates::ArtifactTransport {
  std::unique_ptr<sd::updates::ArtifactRequest> Open(const std::string&) override { throw std::runtime_error("unexpected real transfer in service unit"); }
};
struct Backend : sd::updates::PendingPersistence {
  sd::updates::PendingNotice notice;
  sd::updates::PendingNotice Notice() const override { return notice; }
  sd::updates::PendingNotice retiredNotice;
  sd::updates::PendingNotice RetiredNotice() const override { return retiredNotice; }
  std::optional<sd::updates::PendingUpdate> persisted;
  int downloads = 0, restores = 0;
  int retirements = 0;
  bool legacySetup = false, requiresModernSetup = false;
  std::function<void()> beforeReconcile, afterReconcile;
  bool beforeCommit = false, afterCommit = false, blockRestore = false;
  bool ignoreCancel = false, failRestore = false;
  bool noticedCancellation = false;
  bool cleanupFailure = false, failAfterCommitRead = false;
  std::string downloadFailure, restartValidationFailure;
  bool enteredDownload = false, enteredRestore = false, released = false;
  std::mutex mutex; std::condition_variable changed;
  std::optional<sd::updates::PendingUpdate> Restore() override {
    std::unique_lock<std::mutex> lock(mutex); ++restores; enteredRestore = true; changed.notify_all();
    if (blockRestore) changed.wait(lock, [&] { return released; });
    if (failRestore) throw std::runtime_error("synthetic local access failure");
    return persisted;
  }
  bool RetireVerified(const sd::updates::PendingConsent& consent, sd::updates::RetirementReason reason,
      const sd::updates::PendingCommit& commit, bool needsModernSetup) override {
    if (!persisted || sd::updates::EncodePending(persisted->consent) != sd::updates::EncodePending(consent))
      throw sd::updates::Failure("SOURCE_CHANGED");
    commit(consent, [&](const std::function<void()>& published) {
      ++retirements;
      persisted.reset();
      notice = {consent.version.text, sd::updates::RetirementCode(reason)};
      retiredNotice = notice;
      requiresModernSetup = needsModernSetup;
      published();
    });
    return true;
  }
  void ReconcileRetiredSetup(const std::string&, bool needsModernSetup, const sd::updates::PendingConsent* prepared,
      const sd::updates::PendingSetupCommit& commit) override {
    if (beforeReconcile) beforeReconcile();
    commit(prepared && legacySetup && needsModernSetup ? "LEGACY_HELPER_UNSUPPORTED" : "",
      [&](const std::function<void()>& published) {
        requiresModernSetup = needsModernSetup;
        published();
      });
    if (afterReconcile) afterReconcile();
  }
  void ValidateSupportedSetup(const sd::updates::PendingConsent&) override {
    if (!restartValidationFailure.empty()) throw sd::updates::Failure(restartValidationFailure.c_str());
    if (legacySetup && requiresModernSetup) throw sd::updates::Failure("LEGACY_HELPER_UNSUPPORTED");
  }
  sd::updates::PendingUpdate Download(const sd::updates::Release& release, const std::string& catalog, uint64_t at,
      sd::updates::ArtifactTransport&, const std::atomic<bool>& cancel, const sd::updates::PendingCommit& commit,
      sd::updates::ArtifactProgress progress, std::optional<int64_t> automatic) override {
    std::unique_lock<std::mutex> lock(mutex); ++downloads;
    if (!downloadFailure.empty()) throw sd::updates::Failure(downloadFailure.c_str());
    auto candidate = Pending(release, catalog, at); candidate.consent.slot = persisted ? 1 - persisted->consent.slot : 0;
    candidate.consent.policyGeneration = automatic;
    progress(0, {}); progress(release.setupSize, {});
    enteredDownload = true; changed.notify_all();
    if (beforeCommit) changed.wait(lock, [&] { return released; });
    noticedCancellation = cancel.load();
    if (noticedCancellation && !ignoreCancel) throw sd::updates::Failure("CANCELLED");
    bool published = false;
    try {
      commit(candidate.consent, [&](const std::function<void()>& onPublished) {
        persisted = candidate; onPublished(); published = true;
        if (cleanupFailure) throw sd::updates::Failure("STORAGE_IO");
      });
    } catch (const sd::updates::Failure&) { if (!published) throw; }
    if (afterCommit) changed.wait(lock, [&] { return released; });
    if (failAfterCommitRead) throw sd::updates::Failure("STORAGE_IO");
    return candidate;
  }
  void Entered(bool restore = false) {
    std::unique_lock<std::mutex> lock(mutex);
    Require(changed.wait_for(lock, std::chrono::seconds(2), [&] { return restore ? enteredRestore : enteredDownload; }), "backend not entered");
  }
  void Release() { std::lock_guard<std::mutex> lock(mutex); released = true; changed.notify_all(); }
};
template<class F> void Reject(F action, const char* code) {
  try { action(); } catch (const sd::updates::Failure& error) { Require(std::string(error.what()) == code, "wrong code"); return; }
  throw std::runtime_error(std::string("operation accepted; expected ") + code);
}
}
int main() {
  using namespace sd::updates;
  try {
    Store store;
    Signer signer; const auto policy = signer.Policy();
    const auto current = ParseVersion("0.1.0");
    std::atomic<uint64_t> now{100000}; const auto clock = [&] { return now.load(); };
    Preferences pref;
    pref.mode = UpdateMode::manual;
    pref.lastAttempt = 10;
    pref.lastSuccess = 20;
    pref.deferredUntil = 30;
    const auto encoded = EncodePreferences(pref);
    Require(DecodePreferences(encoded).lastSuccess == 20 && DecodePreferences(encoded).mode == UpdateMode::manual,
      "preference roundtrip");
    const auto legacy = DecodePreferences("SDUPREF001\n{\"enabled\":true,\"lastAttempt\":10,\"deferredUntil\":30}\n");
    Require(legacy.mode == UpdateMode::notify && legacy.policyGeneration == 0 &&
      legacy.lastAttempt == 10 && legacy.deferredUntil == 30, "legacy mode or history changed");
    Require(DecodePreferences("SDUPREF001\n{\"enabled\":false}\n").mode == UpdateMode::manual,
      "legacy off must remain manual");
    auto automatic = WithUpdateMode(pref, UpdateMode::automatic);
    automatic.lastObservedUtc = 40;
    automatic.clockRecoveryUntil = 3640;
    automatic.schedulerCode = "SCHEDULER_UNAVAILABLE";
    automatic.unsupportedAutomaticSetup = UnsupportedSetup{ParseVersion("0.2.0"), {3, std::string(64, 'a')},
      {7, std::string(64, 'b')}};
    const auto restoredAuto = DecodePreferences(EncodePreferences(automatic));
    Require(restoredAuto.mode == UpdateMode::automatic && restoredAuto.policyGeneration == 1 &&
      restoredAuto.lastObservedUtc == 40 && restoredAuto.clockRecoveryUntil == 3640 &&
      restoredAuto.schedulerCode == automatic.schedulerCode && restoredAuto.unsupportedAutomaticSetup &&
      restoredAuto.unsupportedAutomaticSetup->version == automatic.unsupportedAutomaticSetup->version &&
      restoredAuto.unsupportedAutomaticSetup->app == automatic.unsupportedAutomaticSetup->app &&
      restoredAuto.unsupportedAutomaticSetup->setup == automatic.unsupportedAutomaticSetup->setup,
      "automatic preferences changed on read");
    Require(WithUpdateMode(automatic, UpdateMode::automatic).policyGeneration == 1, "same mode must not consume a generation");
    const auto off = WithUpdateMode(automatic, UpdateMode::notify);
    Require(off.policyGeneration == 1 && off.schedulerCode.empty() &&
      WithUpdateMode(off, UpdateMode::automatic).policyGeneration == 2, "stale authority can regain effect");
    automatic.policyGeneration = (std::numeric_limits<int64_t>::max)();
    const auto disabledAtLimit = WithUpdateMode(DecodePreferences(EncodePreferences(automatic)), UpdateMode::manual);
    Require(disabledAtLimit.mode == UpdateMode::manual && disabledAtLimit.policyGeneration == automatic.policyGeneration,
      "final generation refused revocation");
    Reject([&] { WithUpdateMode(disabledAtLimit, UpdateMode::automatic); }, "RECOVERY_REQUIRED");
    for (const auto& invalid : {std::string(), encoded + "x", std::string("SDUPREF001\n{\"enabled\":true,\"other\":1}\n"),
        std::string("SDUPREF001\n{\"enabled\":true,\"lastAttempt\":-1}\n"), std::string("SDUPREF001\n{\"enabled\":false,\"enabled\":true}\n"),
        std::string("SDUPREF002\n{\"mode\":\"automatic\",\"policyGeneration\":0}\n"),
        std::string("SDUPREF002\n{\"mode\":\"manual\",\"policyGeneration\":9223372036854775808}\n")})
      Reject([&] { DecodePreferences(invalid); }, "RECOVERY_REQUIRED");
    {
      wchar_t temp[32768]{}; Require(GetTempPathW(32768, temp) != 0, "temp");
      const auto root = std::filesystem::path(temp) / (L"ServerDeckUpdatePrefUnit-" + sd::Uuid());
      sd::SecureDirectory(root);
      try {
        const sd::install::Paths paths{root / L"install", root / L"data", root / L"programs", sd::UserSid()};
        auto persisted = MakeFilePreferenceStore(paths);
        Require(persisted->Load().mode == UpdateMode::notify, "missing preference default");
        persisted->Save(pref);
        Require(std::filesystem::exists(paths.data / L"update-preferences.v1") &&
          !std::filesystem::exists(paths.install / L"data"), "preference wrong root");
        auto reopened = MakeFilePreferenceStore(paths);
        Require(reopened->Load().mode == UpdateMode::manual && reopened->Load().lastAttempt == 10, "preference persistence");
        sd::install::Files files(paths); files.WriteRecord(L"data/update-preferences.v1", "corrupt");
        Reject([&] { reopened->Load(); }, "RECOVERY_REQUIRED");
        Require(files.ReadRecord(L"data/update-preferences.v1") == "corrupt", "invalid preference silently reset");
        OutcomeStore outcomes(paths);
        Require(!outcomes.ReadCheck() && !outcomes.ReadApply(), "empty outcome store");
        const auto attempt = sd::Utf8(sd::Uuid());
        outcomes.Save(CheckOutcome{attempt, now, CheckStage::check, CheckState::failed,
          "NETWORK_UNAVAILABLE", {}, {}});
        const auto fromDisk = OutcomeStore(paths).ReadCheck();
        Require(fromDisk && fromDisk->attempt == attempt && fromDisk->stage == CheckStage::check &&
          fromDisk->state == CheckState::failed && fromDisk->code == "NETWORK_UNAVAILABLE" &&
          !fromDisk->target && !fromDisk->pendingId, "failure without an offer lost on reopen");
        Reject([&] { outcomes.Save(CheckOutcome{attempt, now, CheckStage::check, CheckState::failed,
          "untrusted upstream text", {}, {}}); }, "RECOVERY_REQUIRED");
        Require(outcomes.ReadCheck()->code == "NETWORK_UNAVAILABLE", "invalid outcome replaced a valid failure");
        const ApplyOutcome applying{attempt, sd::Utf8(sd::Uuid()), ParseVersion("0.2.0"),
          {3, std::string(64, 'a')}, {7, std::string(64, 'b')}, now, ApplyState::applying, {}};
        {
          sd::install::Lease maintenance(paths, false);
          Reject([&] { outcomes.Save(applying, maintenance); }, "BUSY");
        }
        {
          sd::install::Lease vacantOwner(paths, true);
          outcomes.Save(applying, vacantOwner);
        }
        const auto transaction = OutcomeStore(paths).ReadApply();
        Require(transaction && transaction->attempt == attempt && transaction->consentId == applying.consentId &&
          transaction->target == applying.target && transaction->app == applying.app &&
          transaction->setup == applying.setup && transaction->state == ApplyState::applying,
          "transaction identity changed on reopen");
        Require(OutcomeStore(paths).ReadCheck()->attempt == attempt, "apply overwrote check record");
        Source offline;
        offline.failure = "NETWORK_UNAVAILABLE";
        Store separatePrefs;
        {
          UpdateService running(policy, current, separatePrefs, &offline, clock, nullptr, nullptr, {}, &outcomes);
          Require(running.Check(), "offline check not accepted");
          running.Drain();
          const auto failed = running.Read().lastCheckOutcome;
          Require(failed && failed->attempt != attempt && failed->code == "NETWORK_UNAVAILABLE" && !failed->target,
            "service did not persist the check failure");
        }
        {
          OutcomeStore reopenedOutcomes(paths);
          UpdateService reopenedService(policy, current, separatePrefs, &offline, clock, nullptr, nullptr, {}, &reopenedOutcomes);
          const auto result = reopenedService.Read().lastCheckOutcome;
          Require(offline.requests == 1 && result && result->code == "NETWORK_UNAVAILABLE",
            "new update owner lost the failure or made a network request");
        }
        files.WriteRecord(L"data/update-check-outcome.v1", "corrupt");
        Source stalled;
        stalled.block = true;
        stalled.ignoreCancel = true;
        stalled.bytes = signer.Catalog(Record());
        std::string cancelledAttempt;
        {
          UpdateService retry(policy, current, separatePrefs, &stalled, clock, nullptr, nullptr, {}, &outcomes);
          Require(retry.Read().code == "STORAGE_IO" && retry.Check(), "diagnostic record prevented manual retry");
          stalled.Entered();
          retry.Cancel();
          const auto cancelled = outcomes.ReadCheck();
          Require(cancelled && cancelled->state == CheckState::failed && cancelled->code == "CANCELLED" &&
            cancelled->stage == CheckStage::check && !cancelled->target, "cancellation did not replace invalid diagnostic");
          cancelledAttempt = cancelled->attempt;
          stalled.Release();
          retry.Drain();
        }
        {
          UpdateService reopenedService(policy, current, separatePrefs, &stalled, clock, nullptr, nullptr, {}, &outcomes);
          const auto result = reopenedService.Read().lastCheckOutcome;
          Require(result && result->attempt == cancelledAttempt && result->code == "CANCELLED",
            "late completion overwrote durable cancellation");
        }
        Source retiring;
        retiring.bytes = signer.Catalog(Record());
        retiring.block = true;
        retiring.ignoreCancel = true;
        {
          UpdateService running(policy, current, separatePrefs, &retiring, clock, nullptr, nullptr, {}, &outcomes);
          Require(running.Check(), "check before shutdown not accepted");
          retiring.Entered();
          running.StopAdmission();
          running.Cancel();
          retiring.Release();
          running.Drain();
          const auto result = OutcomeStore(paths).ReadCheck();
          Require(result && result->code == "CANCELLED" && result->attempt != cancelledAttempt,
            "shutdown did not persist the retired check");
        }
        Source incompatible;
        incompatible.bytes = signer.Catalog(Record("0.3.0", "2"));
        {
          UpdateService checking(policy, current, separatePrefs, &incompatible, clock, nullptr, nullptr, {}, &outcomes);
          Require(checking.Check(), "incompatible check not accepted");
          checking.Drain();
        }
        const auto rejected = OutcomeStore(paths).ReadCheck();
        Require(rejected && rejected->code == "RELEASE_INCOMPATIBLE" && rejected->target == ParseVersion("0.3.0"),
          "incompatible release lost its known version on reopen");
        Source locked;
        locked.bytes = signer.Catalog(Record());
        locked.block = true;
        locked.ignoreCancel = true;
        {
          UpdateService running(policy, current, separatePrefs, &locked, clock, nullptr, nullptr, {}, &outcomes);
          Require(running.Check(), "check before publishing lock not accepted");
          locked.Entered();
          {
            sd::Handle stage(CreateFileW((paths.install / L".stage.lock").c_str(), GENERIC_READ, 0,
              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
            Require(stage.valid(), "stage lock fixture");
            running.Cancel();
            Require(OutcomeStore(paths).ReadCheck()->attempt == rejected->attempt,
              "cancellation overwrote diagnostics without the staging lock");
          }
          locked.Release();
          running.Drain();
          const auto cancelled = OutcomeStore(paths).ReadCheck();
          Require(cancelled && cancelled->attempt != rejected->attempt && cancelled->code == "CANCELLED",
            "cancellation was not retried after the staging lock was released");
        }
        Source recoverable;
        recoverable.bytes = signer.Catalog(Record());
        int launchAttempts = 0;
        {
          UpdateService running(policy, current, separatePrefs, &recoverable, clock, nullptr, nullptr, {}, &outcomes,
            [&](std::function<void()> work) {
              if (++launchAttempts == 1) throw std::bad_alloc();
              return std::thread(std::move(work));
            });
          Reject([&] { running.Check(); }, "STORAGE_IO");
          const auto failed = OutcomeStore(paths).ReadCheck();
          Require(failed && failed->code == "STORAGE_IO" && recoverable.requests == 0,
            "worker launch failure did not persist its terminal outcome");
          Require(running.Check(), "worker launch failure left service busy");
          running.Drain();
          Require(recoverable.requests == 1 && running.Read().state == "available", "worker launch failure did not recover");
        }
        {
          Source source;
          source.bytes = signer.Catalog(Record());
          const auto release = ParseCatalog(source.bytes, policy, now).releases.front();
          Backend backend;
          backend.persisted = Pending(release, source.bytes, now);
          const auto pendingId = backend.persisted->consent.id;
          Artifacts artifacts;
          UpdateService running(policy, current, separatePrefs, &source, clock, &backend, &artifacts, {}, &outcomes);
          running.Drain();
          Require(running.Check(), "prepared release baseline check not accepted");
          running.Drain();
          auto changed = Record();
          changed.replace(changed.find(std::string(64, 'a')), 64, std::string(64, 'c'));
          source.bytes = signer.Catalog(changed);
          Require(running.Check(), "prepared release conflict check not accepted");
          running.Drain();
          const auto result = OutcomeStore(paths).ReadCheck();
          Require(result && result->code == "SOURCE_CHANGED" && result->target == release.version &&
            result->pendingId == pendingId, "signed conflict lost the prepared consent identity");
          source.bytes = signer.Catalog(Record("0.3.0") + changed, 2);
          UpdateService reopenedOwner(policy, current, separatePrefs, &source, clock, &backend, &artifacts, {}, &outcomes);
          reopenedOwner.Drain();
          Require(reopenedOwner.Check(), "reopened owner did not check both versions");
          reopenedOwner.Drain();
          const auto concurrentOffer = reopenedOwner.Read();
          const auto durableConflict = OutcomeStore(paths).ReadCheck();
          Require(concurrentOffer.state == "available" && concurrentOffer.offer && concurrentOffer.offer->version.text == "0.3.0" &&
            durableConflict && durableConflict->attempt != result->attempt && durableConflict->utc == now &&
            durableConflict->stage == CheckStage::check && durableConflict->state == CheckState::failed &&
            durableConflict->code == "SOURCE_CHANGED" && durableConflict->target == release.version &&
            durableConflict->pendingId == pendingId, "newer offer hid the prepared release conflict");
        }
      } catch (...) { std::filesystem::remove_all(root); throw; }
      std::filesystem::remove_all(root);
    }
    {
      Source source; UpdateService service({}, current, store, &source, clock);
      Require(!service.Check() && service.Read().code == "UPDATE_NOT_CONFIGURED" && source.requests == 0, "missing policy network");
    }
    {
      Store scheduled;
      scheduled.value.lastAttempt = 98000;
      scheduled.value.lastObservedUtc = 99000;
      scheduled.value.deferredUntil = 128000;
      Source source;
      UpdateService owner(policy, current, scheduled, &source, clock);
      Require(!owner.Check(CheckOrigin::clockRollback) && source.requests == 0 &&
        scheduled.value.lastAttempt == 98000 && scheduled.value.clockRecoveryUntil == 103600 &&
        scheduled.value.deferredUntil == 128000,
        "owner rollback report performed network work or changed its history and deferral");
    }
    {
      Store scheduled;
      scheduled.value.lastAttempt = 110000;
      scheduled.value.lastObservedUtc = 110000;
      Source source;
      source.failure = "NETWORK_UNAVAILABLE";
      uint64_t wallTime = 100000;
      uint64_t uptime = 1000;
      UpdateService owner(policy, current, scheduled, &source, [&] { return wallTime; },
        nullptr, nullptr, {}, nullptr, {}, {}, [&] { return uptime; });
      Require(!owner.Check(CheckOrigin::scheduled) && scheduled.value.clockRecoveryUntil == 103600,
        "native owner did not record the rollback");
      wallTime = 120000;
      uptime += 3599999;
      Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 0,
        "UTC jump ended the live recovery interval early");
      ++uptime;
      Require(owner.Check(CheckOrigin::scheduled), "elapsed recovery interval blocked a due check");
      owner.Drain();
      Require(source.requests == 1 && !scheduled.value.clockRecoveryUntil,
        "admitted check did not clear recovery");
    }
    {
      Store scheduled;
      scheduled.value.lastAttempt = 110000;
      scheduled.value.lastObservedUtc = 110000;
      Source source;
      source.failure = "NETWORK_UNAVAILABLE";
      uint64_t wallTime = 100000;
      const auto wallClock = [&] { return wallTime; };
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        scheduled.fail = true;
        bool writeFailed = false;
        try { owner.Check(CheckOrigin::scheduled); }
        catch (const Failure& error) { writeFailed = std::string(error.what()) == "STORAGE_IO"; }
        Require(writeFailed && source.requests == 0 && !scheduled.value.clockRecoveryUntil,
          "rollback persistence fixture did not fail before writing");
        wallTime = 120000;
        scheduled.fail = false;
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 0 &&
          scheduled.value.lastAttempt == 110000 && scheduled.value.clockRecoveryUntil == 123600,
          "scheduled retry lost the rollback after a UTC jump");
      }
      UpdateService reopenedOwner(policy, current, scheduled, &source, wallClock);
      wallTime = 123599;
      Require(!reopenedOwner.Check(CheckOrigin::scheduled) && source.requests == 0,
        "new process ignored the recovered rollback deadline");
      ++wallTime;
      Require(reopenedOwner.Check(CheckOrigin::scheduled), "recovered deadline blocked the next due check");
      reopenedOwner.Drain();
      Require(source.requests == 1, "new process did not consult the source at the recovered deadline");
    }
    {
      Store scheduled;
      scheduled.value.lastAttempt = 110000;
      scheduled.value.lastObservedUtc = 110000;
      scheduled.value.deferredUntil = 113600;
      Source source;
      source.failure = "NETWORK_UNAVAILABLE";
      uint64_t wallTime = 100000;
      const auto wallClock = [&] { return wallTime; };
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 0 &&
          scheduled.value.lastAttempt == 110000 && scheduled.value.clockRecoveryUntil == 103600 &&
          scheduled.value.deferredUntil == 113600, "rollback changed the saved deferral");
      }
      wallTime = 103599;
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 0 &&
          scheduled.value.clockRecoveryUntil == 103600 && scheduled.value.lastObservedUtc == 103599,
          "reopen restarted recovery or lost the latest observation");
      }
      wallTime = 103600;
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 0 &&
          scheduled.value.deferredUntil == 113600, "recovery deadline shortened the saved deferral");
      }
      wallTime = 100001;
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        Require(!owner.Check(CheckOrigin::scheduled) && scheduled.value.clockRecoveryUntil == 103601 &&
          source.requests == 0, "second rollback did not restart recovery");
        owner.Defer();
        Require(scheduled.value.deferredUntil == 103601, "defer resurrected the stale future attempt");
      }
      wallTime = 103601;
      {
        UpdateService owner(policy, current, scheduled, &source, wallClock);
        Require(owner.Check(CheckOrigin::scheduled), "deadline did not admit scheduled check");
        owner.Drain();
        Require(source.requests == 1 && scheduled.value.lastAttempt == wallTime &&
          !scheduled.value.clockRecoveryUntil && !scheduled.value.deferredUntil, "new check did not clear recovery");
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 1, "scheduled check ran twice in one minute");
        owner.SetMode(UpdateMode::manual);
        wallTime += 7200;
        Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 1, "manual mode admitted schedule");
        Require(owner.Check(), "manual check not admitted");
        owner.Drain();
        Require(source.requests == 2, "manual check did not consult source");
      }
    }
    {
      Store scheduled;
      Source source;
      source.failure = "NETWORK_UNAVAILABLE";
      uint64_t wallTime = static_cast<uint64_t>(std::numeric_limits<int64_t>::max()) - 10;
      const auto wallClock = [&] { return wallTime; };
      UpdateService owner(policy, current, scheduled, &source, wallClock);
      Require(owner.Check(CheckOrigin::scheduled), "last representable hour refused the initial check");
      owner.Drain();
      owner.Defer();
      Require(DecodePreferences(EncodePreferences(scheduled.value)).deferredUntil == wallTime + 10,
        "deferred deadline did not saturate");
      wallTime += 10;
      Require(owner.Check(CheckOrigin::scheduled), "saturated deadline did not admit its final check");
      owner.Drain();
      Require(!owner.Check(CheckOrigin::scheduled) && source.requests == 2, "timestamp ceiling allowed repeated checks");
    }
    {
      Source source; source.bytes = signer.Catalog(Record());
      UpdateService service(policy, current, store, &source, clock);
      service.SetMode(UpdateMode::manual); Require(service.Check(), "manual disabled refused"); service.Drain();
      auto result = service.Read();
      Require(result.state == "available" && result.offer && result.offer->version.text == "0.2.0", "offer");
      Require(result.preferences.mode == UpdateMode::manual && result.preferences.lastAttempt == now &&
        result.preferences.lastSuccess == now, "manual changes mode/timestamps");
      Require(result.offer->published == 99900 && result.offer->setupSize == 12 && result.offer->platform == "windows-x64" &&
        result.offer->bootstrapAbi == 1 && result.offer->storeFormat == 2 && !result.total && result.bytes == 0, "signed offer fields");
      service.Defer(); Require(service.Read().state == "idle" && service.Read().preferences.deferredUntil == 103600, "defer");
      // Manual checks bypass both lastAttempt and deferral without changing enabled.
      Require(service.Check(), "manual deferral refused"); service.Drain();
      source.bytes = signer.Catalog("", 0); Require(service.Check(), "empty request"); service.Drain();
      Require(service.Read().state == "current" && !service.Read().offer, "signed empty not current");
      ++now; source.bytes = signer.Catalog(Record("0.3.0", "2")); service.Check(); service.Drain();
      Require(service.Read().code == "RELEASE_INCOMPATIBLE" && !service.Read().offer &&
        service.Read().preferences.lastSuccess == 100000 && store.value.lastSuccess == 100000, "incompatible changed last success");
      source.bytes = "malformed response"; ++now; service.Check(); service.Drain();
      Require(service.Read().state == "failed" && service.Read().preferences.lastSuccess == 100000 && service.Read().preferences.lastAttempt == 100002, "failure overwrote success");
      store.fail = true; Reject([&] { service.SetMode(UpdateMode::notify); }, "STORAGE_IO");
      Require(service.Read().preferences.mode == UpdateMode::manual, "failed setting changed memory"); store.fail = false;
      service.StopAdmission(); Reject([&] { service.Check(); }, "CANCELLED");
    }
    {
      Source source; source.bytes = signer.Catalog(Record()); source.block = true; source.ignoreCancel = true;
      UpdateService service(policy, current, store, &source, clock); service.Check(); source.Entered();
      Reject([&] { service.Check(); }, "BUSY"); service.Cancel();
      Require(service.Read().code == "CANCELLED", "cancel snapshot");
      source.Release(); service.Drain();
      Require(service.Read().code == "CANCELLED" && !service.Read().offer, "late reply resurrected offer");
      source.block = false; service.Check(); service.Drain(); Require(service.Read().offer.has_value(), "post cancel retry");
    }
    {
      Source source; source.bytes = signer.Catalog(Record()); std::atomic<bool> cancelled{false};
      const auto consent = ParseCatalog(source.bytes, policy, now).releases.front();
      Require(Revalidate(source, policy, consent, cancelled, clock).version == consent.version && source.requests == 1 &&
        source.validatedVersion == consent.version.text, "fresh exact-target apply request missing");
      source.bytes = signer.Catalog("", 0); Reject([&] { Revalidate(source, policy, consent, cancelled, clock); }, "RELEASE_REVOKED");
      source.bytes = signer.Catalog(Record("0.3.0") + Record(), 2);
      Require(Revalidate(source, policy, consent, cancelled, clock).version == consent.version, "consent retargeted");
      source.beforeReturn = [&] { now = 100101; };
#ifdef SERVERDECK_PQ_TEST_CATALOG
      Require(Revalidate(source, policy, consent, cancelled, clock).version == consent.version,
        "static003 freshness incorrectly inherited legacy001 expiry");
#else
      Reject([&] { Revalidate(source, policy, consent, cancelled, clock); }, "SOURCE_EXPIRED");
#endif
      source.beforeReturn = {}; now = 100001;
      source.failure = "NETWORK_UNAVAILABLE"; Reject([&] { Revalidate(source, policy, consent, cancelled, clock); }, "NETWORK_UNAVAILABLE");
    }
    const auto oldCatalog = signer.Catalog(Record()), newCatalog = signer.Catalog(Record("0.3.0") + Record(), 2);
    const auto oldRelease = ParseCatalog(oldCatalog, policy, now).releases.front();
    {
      Store restartStore; restartStore.value = WithUpdateMode(restartStore.value, UpdateMode::automatic);
      Backend backend; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, restartStore, &source, clock, &backend, &artifacts); service.Drain();
      Reject([&] { service.Check(CheckOrigin::restart); }, "SOURCE_CHANGED");
      Require(service.Check(CheckOrigin::scheduled), "first automatic check"); service.Drain();
      const auto first = service.Read();
      source.bytes = newCatalog;
      Require(!service.Check(CheckOrigin::scheduled), "scheduled interval bypassed");
      Require(service.Check(CheckOrigin::restart), "explicit restart check was throttled"); service.Drain();
      const auto latest = service.Read();
      Require(latest.state == "ready" && latest.preparedVersion == "0.3.0" &&
        latest.preparedId != first.preparedId && latest.preparedAutomatic && backend.downloads == 2,
        "restart did not supersede the prepared automatic release");
      std::string proof;
      Reject([&] { service.AcceptRestart(first.preparedVersion, first.preparedId, &proof); }, "SOURCE_CHANGED");
      Require(service.Check(CheckOrigin::restart), "same release preflight"); service.Drain();
      Require(service.Read().preparedId == latest.preparedId && backend.downloads == 2, "duplicate download");
      source.bytes = oldCatalog;
      now = 100061;
      Require(service.Check(CheckOrigin::scheduled), "scheduled recovery not admitted"); service.Drain();
      Require(service.Read().preparedVersion == oldRelease.version.text && backend.downloads == 3 &&
        service.Read().state == "ready", "revoked pending blocked scheduled recovery");
      now = 100001;
    }
    {
      Store restartStore; Backend backend; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, restartStore, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Check(), "manual check"); service.Drain();
      Require(service.Download(oldRelease.version.text, service.Read().offerId), "manual download"); service.Drain();
      const auto first = service.Read();
      source.bytes = newCatalog;
      Require(service.Check(CheckOrigin::restart), "manual restart check"); service.Drain();
      const auto offer = service.Read();
      Require(offer.state == "available" && offer.offer && offer.offer->version.text == "0.3.0" &&
        first.preparedId == offer.preparedId && backend.downloads == 1, "manual package replaced without consent");
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      std::atomic<uint64_t> utc{100000}; const auto autoClock = [&] { return utc.load(); };
      {
        UpdateService service(policy, current, autoStore, &source, autoClock, &backend, &artifacts); service.Drain();
        Require(service.Check(CheckOrigin::scheduled), "automatic scheduled check not admitted");
        service.Drain();
        const auto ready = service.Read();
        Require(backend.downloads == 1 && backend.persisted && backend.persisted->consent.policyGeneration == 1 &&
          ready.state == "ready" && ready.lastCheckOutcome && ready.lastCheckOutcome->stage == CheckStage::verify &&
          ready.lastCheckOutcome->pendingId == backend.persisted->consent.id, "scheduled check failed to stage with exact automatic authority");
      }
      for (const auto* failure : {"BUSY", "SOURCE_CHANGED", "STORAGE_IO", "AUTO_HELPER_UNSUPPORTED"}) {
        UpdateService refusing(policy, current, autoStore, &source, autoClock, &backend, &artifacts); refusing.Drain();
        const auto id = refusing.Read().preparedId;
        const auto restoresBefore = backend.restores;
        backend.restartValidationFailure = failure;
        std::string authenticated;
        Reject([&] { refusing.AcceptRestart(oldRelease.version.text, id, &authenticated); }, failure);
        const auto after = refusing.ReadAuthoritative();
        Require(authenticated.empty() && backend.persisted->consent.id == id, "refusal changed persistent authority");
        backend.restartValidationFailure.clear();
        if (std::string_view(failure) == "BUSY") {
          Require(after.state == "ready" && after.preparedId == id && after.code.empty(),
            "temporary maintenance contention hid the prepared package");
        } else {
          Require(after.state == "failed" && after.preparedId.empty() && !after.offer && after.code == failure,
            "authoritative snapshot still presented a package after validation failed");
          Require(refusing.Check(), "revalidation did not admit another check");
          refusing.Drain();
          Require(backend.restores == restoresBefore + 1 && refusing.Read().preparedId == id &&
            refusing.Read().state == "ready", "new check reused stale authority or failed to restore a valid package");
        }
      }
      {
        UpdateService accepting(policy, current, autoStore, &source, autoClock, &backend, &artifacts); accepting.Drain();
        const auto id = accepting.Read().preparedId;
        const auto reserved = accepting.ReserveAutomaticRestart(oldRelease.version.text, id, 1);
        Require(reserved && EncodePending(*reserved) == EncodePending(backend.persisted->consent) &&
          !accepting.ReserveAutomaticRestart(oldRelease.version.text, id, 2), "tray reservation lost or changed exact authority");
        Reject([&] { accepting.ReserveAutomaticRestart(oldRelease.version.text, sd::Utf8(sd::Uuid()), 1); },
          "SOURCE_CHANGED");
        std::string authenticated;
        Reject([&] { accepting.AcceptRestart(oldRelease.version.text, sd::Utf8(sd::Uuid()), &authenticated); }, "SOURCE_CHANGED");
        Require(authenticated.empty() && accepting.AcceptRestart(oldRelease.version.text, id, &authenticated) &&
          authenticated == EncodePending(backend.persisted->consent), "explicit restart lost exact automatic authority");
      }
      UpdateService restored(policy, current, autoStore, &source, autoClock, &backend, &artifacts); restored.Drain();
      Require(restored.Read().state == "ready", "current automatic consent did not restore");
      const auto revokedSelection = restored.Read().preparedId;
      autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::notify);
      std::string revokedConsent;
      Require(!restored.ReserveAutomaticRestart(oldRelease.version.text, revokedSelection, 1) &&
        !restored.AcceptRestart(oldRelease.version.text, revokedSelection, &revokedConsent) && revokedConsent.empty(),
        "explicit restart trusted a stale automatic projection");
      restored.SetMode(UpdateMode::notify);
      const auto revoked = restored.Read();
      Require(revoked.state == "idle" && revoked.preparedVersion.empty() && !revoked.offer &&
        !restored.AcceptRestart(oldRelease.version.text, restored.Read().preparedId), "revoked automatic consent remained actionable");
      UpdateService reopened(policy, current, autoStore, &source, autoClock, &backend, &artifacts); reopened.Drain();
      Require(reopened.Read().state == "idle" && reopened.Read().preparedVersion.empty(), "revoked authority returned on restore");
      const auto revokedId = backend.persisted->consent.id;
      reopened.SetMode(UpdateMode::automatic);
      utc += 3600;
#ifndef SERVERDECK_PQ_TEST_CATALOG
      source.bytes = signer.Catalog(Record(), 1, utc);
#endif
      Require(reopened.Check(CheckOrigin::scheduled), "next generation scheduled check not admitted"); reopened.Drain();
      Require(reopened.Read().state == "available" && backend.downloads == 1 && backend.persisted->consent.id == revokedId &&
        autoStore.value.policyGeneration == 2, "scheduled check reauthorized a revoked package for the same release");
      reopened.Download(oldRelease.version.text, reopened.Read().offerId); reopened.Drain();
      Require(backend.persisted && !backend.persisted->consent.policyGeneration && reopened.Read().state == "ready",
        "explicit download did not create manual consent");
    }
    for (const bool reopenOwner : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      backend.persisted->consent.policyGeneration = autoStore.value.policyGeneration;
      const auto revoked = backend.persisted->consent.id;
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      const auto open = [&] {
        return std::make_unique<UpdateService>(policy, current, autoStore, &source, clock, &backend, &artifacts);
      };
      auto owner = open(); owner->Drain();
      Require(owner->Read().preparedId == revoked, "missing original automatic consent");
      owner->SetMode(UpdateMode::manual);
      if (reopenOwner) { owner.reset(); owner = open(); owner->Drain(); }
      Require(owner->ReadAuthoritative().preparedId.empty() && source.requests == 0,
        "revoked preparation remained ready or triggered a background check");
      Require(owner->Check(CheckOrigin::manual), "explicit check did not start after revocation");
      owner->Drain();
      const auto offer = owner->Read();
      Require(offer.state == "available" && offer.offer && offer.offer->version == oldRelease.version &&
        !offer.offerId.empty() && source.requests == 1 && backend.downloads == 0,
        "fresh catalog did not offer the same release for manual download");
      Require(owner->Download(oldRelease.version.text, offer.offerId), "explicit download did not start");
      owner->Drain();
      Require(owner->Read().state == "ready" && backend.persisted && backend.persisted->consent.id != revoked &&
        !backend.persisted->consent.policyGeneration && backend.downloads == 1,
        "manual download reused revoked automatic consent");
    }
    for (const bool modeWasSaved : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.afterCommit = true;
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); backend.Entered();
      { std::unique_lock<std::mutex> committed(backend.mutex); }
      const auto published = service.ReadAuthoritative();
      Require(published.state == "ready" && !published.preparedId.empty(), "missing published automatic preparation");
      autoStore.fail = !modeWasSaved;
      autoStore.failAfterSave = modeWasSaved;
      autoStore.failLoad = true;
      Reject([&] { service.SetMode(UpdateMode::manual); }, "STORAGE_IO");
      Reject([&] { service.ReadAuthoritative(); }, "STORAGE_IO");
      autoStore.failLoad = false;
      const auto recovered = service.ReadAuthoritative();
      Require(recovered.preparedId.empty() && recovered.preferences.mode ==
        (modeWasSaved ? UpdateMode::manual : UpdateMode::automatic), "recovery exposed a package before the worker returned it");
      backend.Release(); service.Drain();
      const auto finished = service.ReadAuthoritative();
      Require(source.requests == 1 && finished.preparedId == (modeWasSaved ? "" : published.preparedId) &&
        finished.state == (modeWasSaved ? "idle" : "ready") && finished.offer.has_value() == !modeWasSaved,
        "worker completion lost ready phase or restored revoked authority");
    }
    for (const bool modeWasSaved : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      backend.persisted->consent.policyGeneration = autoStore.value.policyGeneration;
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      const auto original = service.ReadAuthoritative();
      Require(original.state == "ready" && !original.preparedId.empty(), "missing original automatic preparation");
      autoStore.fail = !modeWasSaved;
      autoStore.failAfterSave = modeWasSaved;
      autoStore.failLoad = true;
      Reject([&] { service.SetMode(UpdateMode::manual); }, "STORAGE_IO");
      Reject([&] { service.ReadAuthoritative(); }, "STORAGE_IO");
      Require(service.Read().preparedId.empty(), "unreadable policy exposed automatic preparation");
      autoStore.failLoad = false;
      const auto recovered = service.ReadAuthoritative();
      Require(!source.requests && recovered.preferences.mode == (modeWasSaved ? UpdateMode::manual : UpdateMode::automatic) &&
        recovered.preparedId == (modeWasSaved ? "" : original.preparedId) &&
        recovered.state == (modeWasSaved ? "idle" : "ready"), "policy snapshot did not recover exact authority locally");
    }
    for (const bool uncertainRead : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.beforeCommit = true; backend.ignoreCancel = true;
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); backend.Entered();
      autoStore.failAfterSave = true; autoStore.failLoad = uncertainRead;
      Reject([&] { service.SetMode(UpdateMode::manual); }, "STORAGE_IO");
      Require(autoStore.value.mode == UpdateMode::manual && service.Read().preparedVersion.empty(), "post-commit failure did not revoke eligibility");
      autoStore.failAfterSave = false; autoStore.failLoad = false;
      service.SetMode(UpdateMode::automatic);
      backend.Release(); service.Drain();
      Require(backend.noticedCancellation && !backend.persisted && service.Read().code == (uncertainRead ? "STORAGE_IO" : "CANCELLED") &&
        autoStore.value.policyGeneration == 2,
        "publication accepted automatic authority from a revoked generation");
    }
    for (const bool failAfterCommitRead : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.afterCommit = true; backend.failAfterCommitRead = failAfterCommitRead;
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); backend.Entered();
      { std::unique_lock<std::mutex> committed(backend.mutex); }
      Require(service.Read().state == "ready", "automatic commit did not project readiness");
      autoStore.failAfterSave = true;
      Reject([&] { service.SetMode(UpdateMode::manual); }, "STORAGE_IO");
      autoStore.failAfterSave = false;
      Require(service.Read().preparedVersion.empty() && service.Read().state == "idle" && service.Read().preferences.mode == UpdateMode::manual,
        "durable revocation left a just-published package ready after a cleanup error");
      backend.Release(); service.Drain();
      const auto finished = service.Read();
      Require(backend.persisted && backend.persisted->consent.policyGeneration == 1 &&
        finished.preferences.mode == UpdateMode::manual && finished.preparedVersion.empty() &&
        finished.preparedId.empty() && finished.preparedCode.empty() && !finished.preparedAutomatic &&
        finished.state == (failAfterCommitRead ? "failed" : "idle"), "worker completion restored revoked preparedness");
      if (failAfterCommitRead)
        Require(finished.code == "STORAGE_IO" && finished.lastCheckOutcome &&
          finished.lastCheckOutcome->stage == CheckStage::verify && finished.lastCheckOutcome->state == CheckState::failed &&
          finished.lastCheckOutcome->code == "STORAGE_IO", "post-publication failure lost its check outcome");
    }
    for (const auto mode : {UpdateMode::notify, UpdateMode::automatic}) {
      Store modes; modes.value = WithUpdateMode(modes.value, mode);
      Backend backend; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, modes, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(mode == UpdateMode::notify ? CheckOrigin::scheduled : CheckOrigin::manual); service.Drain();
      Require(service.Read().state == "available" && backend.downloads == 0, "notification or manual check downloaded automatically");
    }
    {
      Store scheduled; Source source; source.bytes = oldCatalog;
      bool blocked = true;
      std::vector<std::pair<bool, bool>> requests;
      UpdateService service(policy, current, scheduled, &source, clock, nullptr, nullptr, {}, nullptr, {}, [&](bool enabled, bool revalidate) {
        requests.emplace_back(enabled, revalidate);
        Require((scheduled.value.mode == UpdateMode::automatic) == enabled, "scheduler changed before policy was durable");
        if (blocked) throw Failure("SCHEDULER_UNAVAILABLE");
      });
      service.SetMode(UpdateMode::automatic);
      Require(scheduled.value.mode == UpdateMode::automatic && scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE",
        "scheduler failure lost the opted-in mode or its diagnostic");
      service.RetrySchedule();
      Require(scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE", "unconfirmed repair cleared scheduler failure");
      blocked = false;
      service.RetrySchedule();
      Require(scheduled.value.policyGeneration == 1 && scheduled.value.schedulerCode.empty(), "retry did not clear scheduler failure at same generation");
      blocked = true;
      service.SetMode(UpdateMode::notify);
      Require(scheduled.value.mode == UpdateMode::notify && scheduled.value.policyGeneration == 1 &&
        DecodePreferences(EncodePreferences(scheduled.value)).schedulerCode == "SCHEDULER_UNAVAILABLE",
        "scheduler failure rolled back durable revocation or lost its diagnostic");
      service.RetrySchedule();
      Require(scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE", "failed deletion retry lost its warning");
      blocked = false;
      service.RetrySchedule();
      Require(requests == std::vector<std::pair<bool, bool>>{{true, true}, {true, true}, {true, true}, {false, false}, {false, false}, {false, false}} &&
        scheduled.value.schedulerCode.empty(), "scheduler was not removed on revocation retry");
      Reject([&] { service.RetrySchedule(); }, "SOURCE_CHANGED");
    }
    {
      Store scheduled; Source source; source.bytes = oldCatalog;
      int confirmations = 0;
      bool failClearing = true, failRemoval = true;
      const auto reconcile = [&](bool enabled, bool revalidate) {
        if (!enabled) {
          if (failRemoval) throw Failure("SCHEDULER_UNAVAILABLE");
          return;
        }
        Require(revalidate && scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE", "task health was not marked uncertain before registration");
        ++confirmations;
        scheduled.fail = failClearing;
      };
      {
        UpdateService service(policy, current, scheduled, &source, clock, nullptr, nullptr, {}, nullptr, {}, reconcile);
        Reject([&] { service.SetMode(UpdateMode::automatic); }, "STORAGE_IO");
        Require(confirmations == 1 && scheduled.value.mode == UpdateMode::automatic &&
          scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE", "failed result write lost the unconfirmed scheduler state");
      }
      scheduled.fail = false; failClearing = false;
      UpdateService service(policy, current, scheduled, &source, clock, nullptr, nullptr, {}, nullptr, {}, reconcile);
      service.RetrySchedule();
      Require(confirmations == 2 && scheduled.value.schedulerCode.empty(), "restart and retry did not confirm the registered task");
      service.SetMode(UpdateMode::notify);
      Require(scheduled.value.mode == UpdateMode::notify && scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE",
        "failed removal hid durable revocation or its retry diagnostic");
      service.SetMode(UpdateMode::automatic);
      Require(confirmations == 3 && scheduled.value.policyGeneration == 2, "new automatic authority accepted a leftover task without confirmation");
    }
    {
      Store scheduled; Source source; source.bytes = oldCatalog;
      int confirmations = 0;
      const auto reconcile = [&](bool enabled, bool revalidate) {
        Require(enabled && revalidate, "reopened automatic mode trusted an unconfirmed task");
        ++confirmations;
      };
      {
        UpdateService service(policy, current, scheduled, &source, clock, nullptr, nullptr, {}, nullptr, {}, reconcile);
        scheduled.failAfterSave = true;
        Reject([&] { service.SetMode(UpdateMode::automatic); }, "STORAGE_IO");
        Require(confirmations == 0 && scheduled.value.mode == UpdateMode::automatic && scheduled.value.policyGeneration == 1 &&
          scheduled.value.schedulerCode == "SCHEDULER_UNAVAILABLE", "automatic authority became durable without its scheduler state");
      }
      scheduled.failAfterSave = false;
      UpdateService service(policy, current, scheduled, &source, clock, nullptr, nullptr, {}, nullptr, {}, reconcile);
      service.SetMode(UpdateMode::automatic);
      Require(confirmations == 1 && scheduled.value.policyGeneration == 1 && scheduled.value.schedulerCode.empty(),
        "repeating a saved automatic mode did not verify registered task health");
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.downloadFailure = "AUTO_HELPER_UNSUPPORTED";
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      std::atomic<uint64_t> utc{100000}; const auto autoClock = [&] { return utc.load(); };
      {
        UpdateService service(policy, current, autoStore, &source, autoClock, &backend, &artifacts); service.Drain();
        service.Check(CheckOrigin::scheduled); service.Drain();
        Require(service.Read().state == "available" && service.Read().code == "AUTO_HELPER_UNSUPPORTED" &&
          autoStore.value.unsupportedAutomaticSetup && !backend.persisted, "unsupported helper failed to preserve manual offer and exclusion");
      }
      utc += 3600;
#ifndef SERVERDECK_PQ_TEST_CATALOG
      source.bytes = signer.Catalog(Record(), 1, utc);
#endif
      backend.downloadFailure.clear();
      UpdateService service(policy, current, autoStore, &source, autoClock, &backend, &artifacts); service.Drain();
      Require(service.Check(CheckOrigin::scheduled), "due check not admitted after reopening");
      service.Drain();
      Require(service.Read().state == "available" && service.Read().code == "AUTO_HELPER_UNSUPPORTED" && backend.downloads == 1,
        "unsupported package downloaded again on the next schedule");
      service.Download(oldRelease.version.text, service.Read().offerId); service.Drain();
      Require(backend.downloads == 2 && backend.persisted && !backend.persisted->consent.policyGeneration,
        "automatic exclusion blocked explicit manual consent");
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); service.Drain();
      Require(service.Read().state == "available" && service.Read().code == "MANUAL_PENDING" && backend.downloads == 0 &&
        service.Read().lastCheckOutcome->pendingId == backend.persisted->consent.id && service.AcceptRestart(oldRelease.version.text, service.Read().preparedId),
        "automatic check displaced or blocked valid manual consent");
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      Artifacts artifacts; Source source;
      source.bytes = signer.Catalog(Record("0.4.0", "2") + Record("0.3.0") + Record(), 3);
      source.incompatibleLatest = ParseVersion("0.4.0");
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); service.Drain();
      const auto rejected = service.Read();
      Require(rejected.state == "failed" && rejected.code == "RELEASE_INCOMPATIBLE" && !rejected.offer &&
        rejected.preparedId == backend.persisted->consent.id && rejected.preparedCode.empty() && !backend.downloads,
        "compatible C was offered behind an incompatible latest or the validated B was blocked");
    }
    for (const bool confirmed : {false, true}) {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      const auto originalId = backend.persisted->consent.id;
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      if (confirmed) source.pendingValidation.invalidated = RetirementReason::revoked;
      else source.pendingValidation.unconfirmedCode = "SOURCE_CHANGED";
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Check(CheckOrigin::scheduled), "scheduled retirement check not admitted");
      service.Drain();
      const auto checked = service.Read();
      Require(source.requests == 1 && source.validatedVersion == oldRelease.version.text && backend.persisted,
        "scheduler did not check the exact manual pending target");
      if (confirmed) {
        Require(backend.retirements == 1 && backend.downloads == 1 && checked.state == "ready" &&
          backend.persisted->consent.version.text == "0.3.0" && backend.persisted->consent.policyGeneration == 1 &&
          checked.preparedId != originalId, "verified retirement did not make way for automatic B");
        source.bytes = oldCatalog;
        service.Check(); service.Drain();
        Require(backend.downloads == 1 && !service.Read().offer && service.Read().preparedId == checked.preparedId,
          "after staging B, a later check reoffered the previously retired A");
      } else {
        Require(!backend.retirements && !backend.downloads && checked.preparedId == originalId &&
          checked.preparedCode == "SOURCE_CHANGED" && checked.lastCheckOutcome->pendingId == originalId,
          "unconfirmed source change altered the manual package");
      }
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      source.pendingValidation.invalidated = RetirementReason::revoked;
      {
        UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
        service.Check(CheckOrigin::scheduled); service.Drain();
        const auto rejected = service.Read();
        Require(backend.retirements == 1 && !backend.downloads && !backend.persisted &&
          !rejected.offer && rejected.code == "RELEASE_REVOKED", "retirement immediately reoffered its own release");
      }
      UpdateService reopened(policy, current, autoStore, &source, clock, &backend, &artifacts); reopened.Drain();
      reopened.Check(); reopened.Drain();
      Require(!reopened.Read().offer && reopened.Read().code == "RELEASE_REVOKED",
        "a fresh owner reoffered the retired release while latest still advertised it");
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      const auto both = ParseCatalog(newCatalog, policy, now);
      const auto newest = LatestCompatible(both, policy, current);
      Require(newest && oldRelease.version < newest->version, "retired A must be newer than B");
      Backend backend; backend.persisted = Pending(*newest, newCatalog);
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      source.pendingValidation.invalidated = RetirementReason::revoked;
      {
        UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
        service.Check(CheckOrigin::scheduled); service.Drain();
        Require(backend.persisted && backend.persisted->release.version == oldRelease.version &&
          backend.retirements == 1 && backend.downloads == 1, "retirement did not select compatible B below withdrawn A");
      }
      backend.persisted.reset(); // The installed B consumed its own pointer.
      UpdateService installedB(policy, oldRelease.version, autoStore, &source, clock, &backend, &artifacts);
      installedB.Drain(); installedB.Check(); installedB.Drain();
      Require(!installedB.Read().offer && installedB.Read().code == "RELEASE_REVOKED" && backend.downloads == 1 &&
        source.excludedVersion == newest->version.text,
        "after B was installed the next owner reoffered the previously retired A");
    }
    {
      Store scheduled;
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      backend.retiredNotice = {"0.3.0", "RELEASE_REVOKED"}; backend.legacySetup = true;
      const auto preparedId = backend.persisted->consent.id;
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      UpdateService service(policy, current, scheduled, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Read().preparedCode.empty(), "legacy setup failed with normal latest");
      source.missingLatestSetup = ParseVersion("0.3.0");
      service.Check(); service.Drain();
      Require(service.Read().preparedCode == "LEGACY_HELPER_UNSUPPORTED" && service.Read().preparedId == preparedId &&
        !service.AcceptRestart(oldRelease.version.text, preparedId), "legacy handoff was allowed after latest lost setup");
      source.missingLatestSetup.reset();
      service.Check(); service.Drain();
      Require(service.Read().preparedCode.empty() && service.Read().preparedId == preparedId &&
        service.AcceptRestart(oldRelease.version.text, preparedId), "restored latest did not admit the retained legacy setup");
    }
    for (const bool initialRequirement : {false, true}) {
      for (const bool afterPublication : {false, true}) {
        for (const bool changeMode : {false, true}) {
          Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
          Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
          backend.retiredNotice = {"0.3.0", "RELEASE_REVOKED"};
          backend.legacySetup = true;
          backend.requiresModernSetup = initialRequirement;
          const auto id = backend.persisted->consent.id;
          Artifacts artifacts; Source source; source.bytes = newCatalog;
          if (!initialRequirement) source.missingLatestSetup = ParseVersion("0.3.0");
          UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
          std::promise<void> stopped;
          auto observed = stopped.get_future();
          auto& checkpoint = afterPublication ? backend.afterReconcile : backend.beforeReconcile;
          checkpoint = [&] {
            if (changeMode) service.SetMode(UpdateMode::manual);
            else service.Cancel();
            stopped.set_value();
          };
          service.Check(CheckOrigin::scheduled);
          Require(observed.wait_for(std::chrono::seconds(2)) == std::future_status::ready, "reconciliation fixture did not run");
          service.Drain();
          const bool required = afterPublication ? !initialRequirement : initialRequirement;
          const auto snapshot = service.Read();
          Require(backend.requiresModernSetup == required && snapshot.preparedId == id &&
            snapshot.preparedCode == (required ? "LEGACY_HELPER_UNSUPPORTED" : "") &&
            service.AcceptRestart(oldRelease.version.text, id) == !required,
            "cancellation or mode change separated the durable setup flag and restart state");
        }
      }
    }
    for (const bool initialRequirement : {false, true}) {
      for (const bool afterPublication : {false, true}) {
        Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
        Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
        backend.retiredNotice = {"0.3.0", "RELEASE_REVOKED"};
        backend.legacySetup = true;
        backend.requiresModernSetup = initialRequirement;
        const auto id = backend.persisted->consent.id;
        Artifacts artifacts; Source source; source.bytes = newCatalog;
        if (!initialRequirement) source.missingLatestSetup = ParseVersion("0.3.0");
        UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
        auto& checkpoint = afterPublication ? backend.afterReconcile : backend.beforeReconcile;
        checkpoint = [] { throw Failure("STORAGE_IO"); };
        service.Check(CheckOrigin::scheduled); service.Drain();
        const auto snapshot = service.Read();
        const bool required = afterPublication ? !initialRequirement : initialRequirement;
        const auto preparedCode = afterPublication ? required ? "LEGACY_HELPER_UNSUPPORTED" : "" : "STORAGE_IO";
        Require(backend.requiresModernSetup == required && snapshot.preparedId == id &&
          snapshot.preparedCode == preparedCode && snapshot.code == "STORAGE_IO" &&
          snapshot.lastCheckOutcome && snapshot.lastCheckOutcome->code == "STORAGE_IO" &&
          service.AcceptRestart(oldRelease.version.text, id) == (afterPublication && !required),
          "storage failure did not respect the setup restriction publication boundary");
      }
    }
    {
      Store autoStore; autoStore.value = WithUpdateMode(autoStore.value, UpdateMode::automatic);
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog);
      backend.retiredNotice = {"0.4.0", "RELEASE_REVOKED"};
      Artifacts artifacts; Source source;
      source.bytes = signer.Catalog(Record("0.4.0", "2") + Record("0.3.0") + Record(), 3);
      source.missingLatestSetup = ParseVersion("0.4.0");
      source.incompatibleLatest = source.missingLatestSetup;
      source.pendingValidation.invalidated = RetirementReason::revoked;
      UpdateService service(policy, current, autoStore, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(CheckOrigin::scheduled); service.Drain();
      Require(backend.retirements == 1 && !backend.persisted && !backend.downloads && !service.Read().offer &&
        service.Read().code == "INVALID_CATALOG", "the old exclusion survived retirement of the exact B");
    }
    {
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog); backend.notice = {oldRelease.version.text, "NETWORK_UNAVAILABLE"};
      Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Read().state == "failed" && service.Read().code == "NETWORK_UNAVAILABLE" &&
        service.Read().preparedVersion == oldRelease.version.text && service.Read().preparedCode == "NETWORK_UNAVAILABLE" && !source.requests,
        "fallback falsely restored ready or lost prepared identity");
      Require(!service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "startup failed prepared restart accepted");
      service.Check(); service.Drain(); Require(service.Read().state == "ready" && service.Read().preparedCode.empty(), "fresh check did not clear startup failure");
      const auto ready = service.Read().lastCheckOutcome;
      Require(ready && ready->target == oldRelease.version && ready->pendingId == backend.persisted->consent.id,
        "ready outcome lost its package identity");
      source.bytes = signer.Catalog("", 0);
      service.Check(); service.Drain();
      const auto rejected = service.Read().lastCheckOutcome;
      Require(rejected && rejected->state == CheckState::failed && rejected->code == "RELEASE_REVOKED" &&
        rejected->target == oldRelease.version && rejected->pendingId == backend.persisted->consent.id,
        "rejected published package lost its identity");
    }
    {
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog); backend.beforeCommit = true; backend.ignoreCancel = true;
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Read().state == "ready" && source.requests == 0 && backend.downloads == 0, "restore started network/download");
      service.Check(); service.Drain();
      Require(service.Read().offer->version.text == "0.3.0" && service.Read().preparedVersion == oldRelease.version.text && backend.downloads == 0,
        "check lost prior ready or downloaded without consent");
      Reject([&] { service.Download("0.4.0", service.Read().offerId); }, "SOURCE_CHANGED");
      Reject([&] { service.Download("0.3.0", sd::Utf8(sd::Uuid())); }, "SOURCE_CHANGED");
      Require(backend.downloads == 0, "stale offer ID transferred bytes");
      service.Download("0.3.0", service.Read().offerId); backend.Entered();
      Require(!service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "restart during active replacement");
      Require(service.Read().state == "verifying" && !service.Read().total && !service.TryDrain(), "progress/drain state");
      Reject([&] { service.Check(); }, "BUSY");
      service.Cancel(); backend.Release(); service.Drain();
      Require(service.Read().code == "CANCELLED" && backend.persisted->release.version == oldRelease.version &&
        service.Read().preparedVersion == oldRelease.version.text && backend.downloads == 1, "cancel consumed prior readiness");
      const auto cancelled = service.Read().lastCheckOutcome;
      Require(cancelled && cancelled->code == "CANCELLED" && cancelled->stage == CheckStage::verify &&
        cancelled->target == ParseVersion("0.3.0") && !cancelled->pendingId, "cancelled download lost its target");
      Reject([&] { service.AcceptRestart("0.4.0", service.Read().preparedId); }, "SOURCE_CHANGED");
      Reject([&] { service.AcceptRestart(oldRelease.version.text, sd::Utf8(sd::Uuid())); }, "SOURCE_CHANGED");
      Require(service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "cancelled replacement blocked retained ready");
      Require(!service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "stopped service accepted again");
      Reject([&] { service.Check(); }, "CANCELLED");
    }
    {
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog); backend.downloadFailure = "NETWORK_UNAVAILABLE";
      Artifacts artifacts; Source source; source.bytes = newCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(); service.Drain(); service.Download("0.3.0", service.Read().offerId); service.Drain();
      Require(service.Read().state == "failed" && service.Read().code == "NETWORK_UNAVAILABLE" &&
        service.Read().preparedCode.empty() && service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "failed replacement blocked retained ready");
    }
    for (const bool cleanupFailure : {false, true}) {
      Backend backend; backend.afterCommit = true; backend.cleanupFailure = cleanupFailure; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(); service.Drain(); service.Download(oldRelease.version.text, service.Read().offerId); backend.Entered();
      // Wait for the commit callback to complete, not merely progress publication.
      { std::unique_lock<std::mutex> lock(backend.mutex); }
      Require(service.Read().state == "ready" && !service.TryDrain(), "committed ready not published atomically");
      if (cleanupFailure) service.StopAdmission();
      service.Cancel(); Require(service.Read().state == "ready" && service.Read().code.empty(), "late cancel undid ready");
      backend.Release(); service.Drain(); Require(service.TryDrain(), "completed worker not drained");
      const auto outcome = service.Read().lastCheckOutcome;
      Require(outcome && outcome->state == CheckState::ok && outcome->stage == CheckStage::verify &&
        outcome->pendingId == backend.persisted->consent.id, "shutdown lost a committed download outcome");
    }
    {
      Backend backend; backend.cleanupFailure = true; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(); service.Drain(); service.Download(oldRelease.version.text, service.Read().offerId); service.Drain();
      Require(service.Read().state == "ready" && service.Read().preparedVersion == oldRelease.version.text &&
        service.Read().code.empty() && backend.persisted.has_value(), "write-then-cleanup-failure left verifying");
    }
    {
      Backend backend; backend.persisted = Pending(oldRelease, oldCatalog); Artifacts artifacts;
      Source source; source.bytes = signer.Catalog(Record("0.3.0"));
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      service.Check(); service.Drain();
      Require(service.Read().state == "available" && service.Read().preparedCode == "RELEASE_REVOKED", "replacement hid revocation");
      Require(!service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "revoked prepared restart accepted");
      const auto success = service.Read().preferences.lastSuccess;
      ++now; source.bytes = signer.Catalog("", 0); service.Check(); service.Drain();
      Require(service.Read().state == "failed" && service.Read().code == "RELEASE_REVOKED" && service.Read().preferences.lastSuccess == success &&
        service.Read().preparedVersion == oldRelease.version.text, "revocation became current/success or lost pending");
      source.failure = "NETWORK_UNAVAILABLE"; service.Check(); service.Drain();
      Require(service.Read().preparedCode == "NETWORK_UNAVAILABLE" && backend.persisted.has_value(), "offline check deleted pending");
    }
    {
      Backend backend; backend.blockRestore = true; backend.persisted = Pending(oldRelease, oldCatalog); Artifacts artifacts; Source source;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); backend.Entered(true);
      Require(!service.TryDrain(), "live restore treated as drained"); service.Cancel(); backend.Release(); service.Drain();
      Require(service.Read().code == "CANCELLED" && service.Read().preparedVersion.empty(), "late restore resurrected readiness");
      Require(!service.AcceptRestart(oldRelease.version.text, service.Read().preparedId), "unrestored restart accepted");
    }
    {
      Backend backend; backend.failRestore = true; Artifacts artifacts; Source source; source.bytes = oldCatalog;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain();
      Require(service.Read().code == "STORAGE_IO" && source.requests == 0, "local restore mislabeled as network/current");
      backend.failRestore = false; service.Check(); service.Drain();
      Require(service.Read().state == "available", "restore failure not retryable");
    }
#ifndef SERVERDECK_PQ_TEST_CATALOG
    {
      Backend backend; Artifacts artifacts; Source source; source.bytes = oldCatalog; now = 100000;
      UpdateService service(policy, current, store, &source, clock, &backend, &artifacts); service.Drain(); service.Check(); service.Drain();
      now = 100101; service.Download(oldRelease.version.text, service.Read().offerId); service.Drain();
      Require(service.Read().code == "SOURCE_EXPIRED" && backend.downloads == 0, "expired consent reached persistence"); now = 100001;
    }
#endif
    {
      Source source; source.bytes = oldCatalog; UpdateService service(policy, current, store, &source, clock);
      service.Check(); service.Drain();
      auto changed = Record(); changed.replace(changed.find(std::string(64, 'a')), 64, std::string(64, 'c'));
      source.bytes = signer.Catalog(changed); service.Check(); service.Drain();
      const auto conflict = service.Read();
      Require(conflict.code == "SOURCE_CHANGED" && conflict.lastCheckOutcome &&
        conflict.lastCheckOutcome->target == oldRelease.version && !conflict.lastCheckOutcome->pendingId,
        "same-version changed bytes accepted or lost its target");
    }
    {
      Source source; auto changed = Record(current.text.c_str()); changed.replace(changed.find(std::string(64, 'a')), 64, std::string(64, 'c'));
      source.bytes = signer.Catalog(changed);
      sd::install::Installation baseline{sd::Utf8(sd::UserSid()), current, {10, std::string(64, 'b')}, {12, std::string(64, 'a')}, {}, {}};
      UpdateService service(policy, current, store, &source, clock, nullptr, nullptr, baseline); service.Check(); service.Drain();
      Require(service.Read().code == "SOURCE_CHANGED", "installed identity conflict became current");
    }
    std::cout << "update service synthetic unit checks passed\n"; return 0;
  } catch (const std::exception& error) { std::cerr << error.what() << '\n'; return 1; }
}
