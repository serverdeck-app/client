#pragma once

#include "security.h"
#include <optional>

namespace sd::install {

struct UpdateSession {
  DWORD id;
  uint64_t logon;
  bool operator==(const UpdateSession& other) const { return id == other.id && logon == other.logon; }
};

struct ActiveSession {
  DWORD id;
  std::optional<std::wstring> userSid;
};

bool AllowsScheduledSession(DWORD current, const std::wstring& ownerSid, const std::vector<ActiveSession>& active);
std::optional<UpdateSession> CurrentInteractiveUpdateSession(const std::wstring& ownerSid);
std::optional<UpdateSession> CurrentUnambiguousUpdateSession(const std::wstring& ownerSid);

}  // namespace sd::install
