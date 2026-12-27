#pragma once
#include "release_catalog.h"
#include "installation.h"
#include "pending_update.h"
#include "update_records.h"
#include <atomic>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <thread>
#include <utility>

namespace sd::updates {
enum class UpdateMode { manual, notify, automatic };
enum class CheckOrigin { manual, scheduled, clockRollback, restart };
const char* UpdateModeName(UpdateMode mode);
UpdateMode ParseUpdateMode(const std::string& mode);

struct UnsupportedSetup {
  Version version;
  install::Identity app, setup;
};

struct Preferences {
  UpdateMode mode = UpdateMode::notify;
  std::optional<uint64_t> lastAttempt, lastSuccess, deferredUntil;
  int64_t policyGeneration = 0;
  std::optional<uint64_t> lastObservedUtc, clockRecoveryUntil;
  std::string schedulerCode;
  std::optional<UnsupportedSetup> unsupportedAutomaticSetup;
};
Preferences WithUpdateMode(Preferences value, UpdateMode mode);
std::string EncodePreferences(const Preferences& value);
Preferences DecodePreferences(const std::string& bytes);
struct PreferenceStore {
  virtual ~PreferenceStore() = default;
  virtual Preferences Load() = 0;
  virtual void Save(const Preferences& value) = 0;
};
std::unique_ptr<PreferenceStore> MakeFilePreferenceStore(const install::Paths& paths);
struct Snapshot {
  std::string state = "idle", code;
  Version current;
  std::optional<Release> offer;
  std::string offerId;
  uint64_t bytes = 0;
  std::optional<uint64_t> total;
  Preferences preferences;
  std::string preparedVersion, preparedCode, preparedId;
  bool preparedAutomatic = false;
  std::optional<CheckOutcome> lastCheckOutcome;
  std::optional<ApplyOutcome> lastOutcome;
};
struct PendingValidation {
  std::optional<RetirementReason> invalidated;
  std::string unconfirmedCode;
};
struct CatalogWithPendingValidation {
  std::string bytes;
  PendingValidation pending;
  std::optional<Version> incompatibleLatest;
  std::optional<Version> missingLatestSetup;
};
// Private native transport; no caller-supplied URL is exposed by the platform API.
struct CatalogSource {
  virtual ~CatalogSource() = default;
  virtual std::string Fetch(const std::atomic<bool>& cancelled) = 0;
  virtual CatalogWithPendingValidation FetchExcluding(const std::string&, const std::atomic<bool>& cancelled) {
    return {Fetch(cancelled), {}, {}, {}};
  }
  virtual std::string FetchFor(const Release&, const std::atomic<bool>& cancelled) { return Fetch(cancelled); }
  virtual std::string FetchForExcluding(const Release& release, const std::string&, const std::atomic<bool>& cancelled) {
    return FetchFor(release, cancelled);
  }
  virtual CatalogWithPendingValidation FetchWithPending(const Release&, const std::atomic<bool>& cancelled,
      const std::string& = {}) {
    return {Fetch(cancelled), {{}, "SOURCE_UNTRUSTED"}, {}, {}};
  }
};
std::unique_ptr<CatalogSource> MakeWinHttpCatalogSource(const Policy& policy, const Version& current);

class UpdateService {
 public:
  using Clock = std::function<uint64_t()>;
  using WorkerLauncher = std::function<std::thread(std::function<void()>)>;
  using ScheduleReconcile = std::function<void(bool enabled, bool revalidate)>;
  UpdateService(std::optional<Policy> policy, Version current, PreferenceStore& store,
                CatalogSource* source = nullptr, Clock clock = {}, PendingPersistence* pending = nullptr,
                ArtifactTransport* artifacts = nullptr, std::optional<install::Installation> installed = {},
                OutcomeStore* outcomes = nullptr, WorkerLauncher launchWorker = {}, ScheduleReconcile schedule = {},
                Clock uptime = {});
  ~UpdateService();
  Snapshot Read() const;
  Snapshot ReadAuthoritative();
  bool Check(CheckOrigin origin = CheckOrigin::manual);
  bool Download(const std::string& version, const std::string& offerId);
  void Cancel();
  void SetMode(UpdateMode mode);
  void RetrySchedule();
  void Defer();
  bool AcceptRestart(const std::string& version, const std::string& preparedId, std::string* automaticConsent = nullptr);
  std::optional<PendingConsent> ReserveAutomaticRestart(
    const std::string& version, const std::string& preparedId, int64_t policyGeneration);
  void StopAdmission();
  void Drain();
  bool TryDrain(); // Window-thread safe poll; joins only an already terminated worker.
 private:
  bool ValidateRestart(const std::string& version, const std::string& preparedId, std::string* automaticConsent,
                       std::optional<int64_t> policyGeneration, PendingConsent* selected);
  void Run(uint64_t generation, const std::string& attempt, std::optional<int64_t> automatic, CheckOrigin origin);
  void RestoreWorker(uint64_t generation);
  void LoadPrepared(uint64_t generation, bool verifyManual = false);
  void DownloadWorker(uint64_t generation, Release release, const std::string& catalog, const std::string& attempt,
                      std::optional<int64_t> automatic = {});
  template <typename Work>
  void Launch(Work work) {
    try { StartWorker(std::move(work)); }
    catch (...) { RejectWorkerLaunch(); }
  }
  void StartWorker(std::function<void()> work);
  [[noreturn]] void RejectWorkerLaunch();
  void ProjectPrepared(); // mutex held
  void RestoreSuspendedPreparation(); // mutex held
  void ProjectPolicy(std::optional<Preferences> preferences); // mutex held
  void RefreshPolicy(); // mutex held
  void ReconcileSchedule(UpdateMode mode, bool confirmExisting); // command held, service mutex released
  void RecordCheck(Snapshot& snapshot, CheckOutcome value, bool deferWhenBusy = false);
  void FailActiveAttempt(const char* code, bool deferWhenBusy); // mutex held
  void Finish(uint64_t generation, const std::function<void(Snapshot&)>& change,
              const CheckOutcome* committedOutcome = nullptr);
  std::optional<Policy> policy_;
  PreferenceStore& store_;
  std::unique_ptr<CatalogSource> ownedSource_;
  CatalogSource* source_ = nullptr;
  Clock clock_;
  Clock uptime_;
  std::optional<uint64_t> rollbackObservedUptime_;
  std::optional<uint64_t> unsavedRollbackUtc_;
  PendingPersistence* pending_ = nullptr;
  std::unique_ptr<ArtifactTransport> ownedArtifacts_;
  ArtifactTransport* artifacts_ = nullptr;
  std::optional<install::Installation> installed_;
  OutcomeStore* outcomes_;
  WorkerLauncher launchWorker_;
  ScheduleReconcile schedule_;
  std::optional<PendingUpdate> prepared_;
  struct SuspendedPreparation {
    std::string id, preparedCode, readyCode;
    int64_t policyGeneration;
    bool wasReady;
  };
  std::optional<SuspendedPreparation> suspendedPreparation_;
  std::optional<int64_t> projectedPolicyGeneration_;
  std::optional<int64_t> activePolicyGeneration_;
  PendingNotice startupNotice_;
  PendingNotice retiredNotice_;
  std::optional<std::string> activeAttempt_;
  std::optional<CheckOutcome> deferredOutcome_;
  std::optional<Catalog> catalog_;
  bool restored_ = true, committed_ = false, checkOutcomeReadFailed_ = false;
  bool policyKnown_ = true;
  mutable std::mutex mutex_;
  std::mutex command_;
  Snapshot snapshot_;
  std::thread worker_;
  std::atomic<bool> cancelled_{false};
  bool stopped_ = false, busy_ = false;
  uint64_t generation_ = 0;
};
// A successful fresh request is mandatory for each apply attempt; cached signed
// metadata authenticates consent, but never supplies freshness at this boundary.
Release Revalidate(CatalogSource& source, const Policy& policy, const Release& consent,
                   const std::atomic<bool>& cancelled, UpdateService::Clock clock = {},
                   const std::string& retiredVersion = {});
}  // namespace sd::updates
