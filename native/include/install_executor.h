#pragma once
#include "installation.h"

namespace sd::install {
struct Bytes { const uint8_t* data = nullptr; size_t size = 0; };
struct Package { updates::Version version; Bytes app, setup; };
struct Registration {
  virtual ~Registration() = default;
  virtual void CheckOwnership() = 0;
  virtual void SetRecoveryLink() = 0;
  virtual void Set(const Installation& record) = 0;
  virtual bool Matches(const Installation& record) = 0;
  virtual void CheckStartup() = 0;
  virtual void SetStartup() = 0;
  virtual bool StartupMatches() = 0;
  virtual void RemoveStartup() = 0;
  virtual void SetUpdateSchedule(bool enabled, bool revalidate = false) = 0;
  virtual void Remove() = 0;
  virtual void RemoveRecoveryLink() = 0;
};
enum class InstallResult { cancelled, installed, repaired };
// Empty app identity requests internal resource validation of a recovery image
// whose complete setup identity was already checked against its SID-bound marker.
using SetupValidator = std::function<void(const std::filesystem::path&, const updates::Version&, const Identity&)>;
using Checkpoint = std::function<void(const char*)>;
struct UpdateAdmission {
  std::string attempt;
  std::function<void()> beforePrepared;
};
struct CommittedInstallation {
  Installation installed;
  std::string commit;
};
// Caller holds maintenance. Validates canonical metadata without modifying the
// installation and distinguishes absence from corruption and transient I/O.
std::optional<CommittedInstallation> ReadCommittedInstallation(const Files& files);
class Executor {
 public:
  Executor(Files& files, Lease& lease, Registration& registration, SetupValidator validateSetup, Checkpoint checkpoint = {});
  std::optional<Installation> Current();
  // Before GUI owner publication/payload extraction: recover the transaction,
  // reject ambiguous staging, verify canonical files/commit and setup resources.
  Installation PrepareStartup();
  // Verify a complete canonical installation without recovery or cleanup.
  Installation VerifyStartup();
  std::string CurrentCommitId(const Installation& record);
  void Recover();
  InstallResult Repair();
  InstallResult Apply(const Package& package, bool confirmed, const updates::Release* consented = nullptr,
                      const UpdateAdmission* admission = nullptr);
  const Paths& roots() const { return files_.roots(); }
 private:
  void Guard() const;
  void Point(const char* stage) const;
  void CheckSid(const Installation& record) const;
  bool Matches(const std::wstring& path, const Identity& identity);
  bool Committed(const Installation& record, const std::string& transaction = {});
  std::optional<std::string> VerifiedCommitId(const Installation& record);
  void Commit(const Installation& record, const std::string& id);
  void RecoverJournal();
  void ReconcileApplyOutcome();
  void ReconcileUpdateSchedule(const Journal& journal);
  void CleanupTransaction();
  void PrepareRecovery(const std::optional<Installation>& previous, const Package& package, const Installation& target);
  Files& files_;
  Lease& lease_;
  Registration& registration_;
  SetupValidator validateSetup_;
  Checkpoint checkpoint_;
};
}  // namespace sd::install
