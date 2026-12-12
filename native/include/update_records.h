#pragma once

#include "installation.h"

namespace sd::updates {

enum class CheckStage { check, download, verify, handoff };
enum class CheckState { ok, waiting, failed };
enum class ApplyState { waiting, applying, installed, failed };

struct CheckOutcome {
  std::string attempt;
  uint64_t utc;
  CheckStage stage;
  CheckState state;
  std::string code;
  std::optional<Version> target;
  std::optional<std::string> pendingId;
};

struct ApplyOutcome {
  std::string attempt, consentId;
  Version target;
  install::Identity app, setup;
  uint64_t utc;
  ApplyState state;
  std::string code;
};

// Check outcomes use the current owner's lock. Transaction outcomes are only
// written while the caller also holds maintenance.
class OutcomeStore {
 public:
  explicit OutcomeStore(const install::Paths& paths);
  std::optional<CheckOutcome> ReadCheck() const;
  std::optional<ApplyOutcome> ReadApply() const;
  void Save(const CheckOutcome& value);
  void Save(const ApplyOutcome& value, install::Lease& lease);

 private:
  install::Files files_;
};

}  // namespace sd::updates
