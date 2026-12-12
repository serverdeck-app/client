#include "update_session.h"

#include <sddl.h>
#include <wtsapi32.h>
#include <array>
#include <cstring>
#include <memory>

namespace sd::install {
namespace {
struct FreeWts { void operator()(void* value) const { WTSFreeMemory(value); } };

std::optional<std::wstring> SessionText(DWORD id, WTS_INFO_CLASS field) {
  LPWSTR raw = nullptr;
  DWORD bytes = 0;
  if (!WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, id, field, &raw, &bytes)) return {};
  const std::unique_ptr<wchar_t, FreeWts> data(raw);
  if (!data || bytes < sizeof(wchar_t) || bytes > 1024 * sizeof(wchar_t) || bytes % sizeof(wchar_t)) return {};
  const auto count = bytes / sizeof(wchar_t);
  if (raw[count - 1] != L'\0') return {};
  std::wstring value(raw, count - 1);
  if (value.find(L'\0') != std::wstring::npos) return {};
  return value;
}

std::optional<std::wstring> SessionUser(DWORD id) {
  const auto user = SessionText(id, WTSUserName);
  const auto domain = SessionText(id, WTSDomainName);
  if (!user || user->empty() || !domain) return {};
  const auto account = domain->empty() ? *user : *domain + L"\\" + *user;
  std::array<BYTE, SECURITY_MAX_SID_SIZE> sid{};
  std::array<wchar_t, 256> referencedDomain{};
  auto sidSize = static_cast<DWORD>(sid.size());
  auto domainSize = static_cast<DWORD>(referencedDomain.size());
  SID_NAME_USE kind{};
  if (!LookupAccountNameW(nullptr, account.c_str(), sid.data(), &sidSize, referencedDomain.data(), &domainSize, &kind) ||
      kind != SidTypeUser) return {};
  LPWSTR value = nullptr;
  if (!ConvertSidToStringSidW(sid.data(), &value)) return {};
  const std::unique_ptr<wchar_t, decltype(&LocalFree)> held(value, LocalFree);
  return std::wstring(held.get());
}

bool IsActive(DWORD session) {
  LPWSTR raw = nullptr;
  DWORD bytes = 0;
  if (!WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, session, WTSConnectState, &raw, &bytes)) return false;
  const std::unique_ptr<wchar_t, FreeWts> data(raw);
  if (!data || bytes != sizeof(WTS_CONNECTSTATE_CLASS)) return false;
  WTS_CONNECTSTATE_CLASS state{};
  std::memcpy(&state, data.get(), sizeof(state));
  return state == WTSActive;
}
}  // namespace

bool AllowsScheduledSession(DWORD current, const std::wstring& ownerSid, const std::vector<ActiveSession>& active) {
  if (!current || ownerSid.empty()) return false;
  bool found = false;
  for (const auto& session : active) {
    if (!session.id) continue;
    if (!session.userSid || session.userSid->empty()) return false;
    if (session.id == current) {
      if (found || *session.userSid != ownerSid) return false;
      found = true;
    } else if (*session.userSid == ownerSid) return false;
  }
  return found;
}

std::optional<UpdateSession> CurrentInteractiveUpdateSession(const std::wstring& ownerSid) {
  DWORD id = 0;
  if (!ProcessIdToSessionId(GetCurrentProcessId(), &id) || !id || UserSid() != ownerSid || !IsActive(id)) return {};
  HANDLE rawToken = nullptr;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &rawToken)) return {};
  const Handle token(rawToken);
  TOKEN_STATISTICS statistics{};
  DWORD bytes = 0;
  if (!GetTokenInformation(token.get(), TokenStatistics, &statistics, sizeof(statistics), &bytes) || bytes != sizeof(statistics)) return {};
  const auto logon = (static_cast<uint64_t>(static_cast<uint32_t>(statistics.AuthenticationId.HighPart)) << 32) |
    statistics.AuthenticationId.LowPart;
  if (!logon || !IsActive(id)) return {};
  return UpdateSession{id, logon};
}

std::optional<UpdateSession> CurrentUnambiguousUpdateSession(const std::wstring& ownerSid) {
  const auto current = CurrentInteractiveUpdateSession(ownerSid);
  if (!current) return {};
  PWTS_SESSION_INFOW rawSessions = nullptr;
  DWORD count = 0;
  if (!WTSEnumerateSessionsW(WTS_CURRENT_SERVER_HANDLE, 0, 1, &rawSessions, &count)) return {};
  const std::unique_ptr<WTS_SESSION_INFOW, FreeWts> sessions(rawSessions);
  if (!sessions) return {};
  std::vector<ActiveSession> active;
  for (DWORD i = 0; i < count; ++i) {
    const auto& session = sessions.get()[i];
    if (session.SessionId && session.State == WTSActive) active.push_back({session.SessionId, SessionUser(session.SessionId)});
  }
  if (!AllowsScheduledSession(current->id, ownerSid, active) || !IsActive(current->id)) return {};
  return current;
}

}  // namespace sd::install
