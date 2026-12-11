#pragma once

#include "pending_update.h"
#include "update_session.h"

namespace sd::install {

enum class ResumeMode { tray, visibleOpen, visibleSkip };

struct ResumeTime {
  uint64_t utc;
  uint64_t uptime;
};
ResumeTime CurrentResumeTime();

struct ResumeMarker {
  Installation installed;
  UpdateSession session;
  ResumeTime created;
  ResumeMode mode;
  std::string attempt, commit;
  std::optional<updates::PendingConsent> skip;
};

struct ResumeRead {
  std::optional<ResumeMarker> active;
  bool discarded = false;
};

class ResumeStore {
 public:
  explicit ResumeStore(const Paths& paths);
  // Retire expired and malformed records under both leases. A live marker has
  // priority regardless of the observing process's current logon session.
  ResumeRead ReadActive(Lease& lease, ResumeTime now);
  // Publish a new marker or retry publication of the same intent. A retry
  // keeps the original lifetime if the existing marker has not expired.
  void Publish(Lease& lease, const ResumeMarker& marker);
  // Only the reader that has checked the intent, installation and session
  // may remove the record. An exact match prevents removing another intent.
  bool Remove(Lease& lease, const ResumeMarker& marker);

 private:
  void Guard(Lease& lease) const;
  std::optional<ResumeMarker> Read() const;
  Files files_;
};

}  // namespace sd::install
