#pragma once
#include "serverdeck_host.h"
#include <algorithm>
#include <string>
#include <utility>
namespace sd::updates {
// Per-owner transient intent. Plain exit/session ending revoke it before final exit.
class RestartIntent {
 public:
  template<class Authorize> bool Request(const std::string& version, const std::string& preparedId, bool allowed, Authorize authorize) {
    if (requested()) return Matches(version, preparedId);
    std::string automaticConsent;
    if (!allowed || !authorize(automaticConsent)) return false;
    automaticConsent_ = std::move(automaticConsent);
    version_ = version; preparedId_ = preparedId; return true;
  }
  bool Matches(const std::string& version, const std::string& preparedId) const {
    return version_ == version && preparedId_ == preparedId;
  }
  void Cancel() { version_.clear(); preparedId_.clear(); automaticConsent_.clear(); }
  bool requested() const { return !version_.empty(); }
  bool Export(ServerDeckHostUpdateTargetV1& target) const {
    target = {};
    return automaticConsent_.empty() && ExportSelection(target);
  }
  bool Export(ServerDeckHostUpdateTargetV2& target) const {
    target = {};
    if (automaticConsent_.size() >= sizeof(target.automaticConsent) || !ExportSelection(target.selection)) return false;
    std::copy(automaticConsent_.begin(), automaticConsent_.end(), target.automaticConsent);
    return true;
  }
 private:
  bool ExportSelection(ServerDeckHostUpdateTargetV1& target) const {
    if (!requested() || version_.size() >= sizeof(target.version) ||
        preparedId_.size() != sizeof(target.preparedId) - 1) return false;
    std::copy(version_.begin(), version_.end(), target.version);
    std::copy(preparedId_.begin(), preparedId_.end(), target.preparedId);
    return true;
  }
  std::string version_, preparedId_, automaticConsent_;
};
// All transitions run on the window thread, including the activation cutoff.
class TrayRestartIntent {
 public:
  bool Reserve(const std::string& version, const std::string& preparedId, std::string consent) {
    if (phase_ != Phase::idle || consent.empty()) return false;
    if (!target_.Request(version, preparedId, true, [&](std::string& value) {
      value = std::move(consent);
      return true;
    })) return false;
    phase_ = Phase::reserved;
    return true;
  }
  bool Begin() {
    if (phase_ != Phase::reserved) return false;
    phase_ = Phase::cleaning;
    return true;
  }
  bool Open() {
    if (phase_ == Phase::reserved) Cancel();
    else if (phase_ == Phase::cleaning) phase_ = Phase::reopen;
    return phase_ == Phase::reopen;
  }
  bool RestoreWithoutOpening() {
    if (phase_ == Phase::reserved) Cancel();
    return phase_ == Phase::idle;
  }
  void CloseActivation() {
    if (phase_ == Phase::reserved) Cancel();
    else if (phase_ == Phase::cleaning) phase_ = Phase::trayFinal;
    else if (phase_ == Phase::reopen) phase_ = Phase::reopenFinal;
  }
  void Cancel() { phase_ = Phase::idle; target_.Cancel(); }
  bool pending() const { return phase_ != Phase::idle; }
  bool reopening() const { return phase_ == Phase::reopen; }
  bool finished() const { return phase_ == Phase::trayFinal || phase_ == Phase::reopenFinal; }
  bool Export(ServerDeckHostUpdateTargetV3& result) const {
    result = {};
    if (!finished() || !target_.Export(result.target)) return false;
    result.intent = phase_ == Phase::trayFinal ? SD_HOST_RESTART_AUTOMATIC_TRAY : SD_HOST_RESTART_REOPEN;
    return true;
  }
 private:
  enum class Phase { idle, reserved, cleaning, reopen, trayFinal, reopenFinal };
  Phase phase_ = Phase::idle;
  RestartIntent target_;
};
}
