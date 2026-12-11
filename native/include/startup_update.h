#pragma once
#include "maintenance_handoff.h"
#include "update_service.h"
#include "maintenance_status.h"
#include "update_resume.h"

namespace sd::install {
enum class StartupAction { host, handedOff, relaunch };
struct GuiResumeRequest {
  GuiLaunch launch;
  std::string expectedAttempt;
  std::function<ResumeTime()> now;
  std::function<std::optional<UpdateSession>()> activeSession;
};
struct StartupInvocation {
  bool deferred = false;
  std::string code;
  bool tray = false;
  bool openCommitted = false;
  bool skipAutomatic = false;
  std::optional<updates::PendingConsent> skip;
};
StartupAction PrepareGuiStartup(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const Paths& paths, const updates::Version& mappedVersion, StartupInvocation& invocation, HandoffPort& process,
    bool configured = true, const GuiResumeRequest* resume = nullptr);
// Post-host restart only. The automatic path requires the exact consent selected by the host.
void PrepareUpdateRestart(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const Paths& paths, const updates::Version& mappedVersion, HandoffPort& process,
    const updates::Version& targetVersion, const std::string& preparedId,
    const updates::PendingConsent* automatic = nullptr, const std::function<void()>& checkSession = {}, bool tray = false);
updates::CheckOutcome HandoffFailureOutcome(const updates::PendingConsent& consent, const std::exception& error);
bool PersistHandoffFailure(const Paths& paths, const updates::CheckOutcome& failure,
    const std::function<bool()>& retry = {});
std::unique_ptr<Lease> ResumeFailedUpdateOpening(const Paths& paths, std::unique_ptr<Handle>& owner,
    const updates::CheckOutcome& failure, DWORD timeoutMs = 3000);
void RecordHandoffFailure(const Paths& paths, const updates::PendingConsent& consent, const std::exception& error);
ResumeMarker PrepareUpdateRestartFallback(Executor& executor, const updates::Version& mappedVersion,
    const updates::PendingConsent& consent, const updates::CheckOutcome& failure, UpdateSession session, ResumeTime now,
    bool tray = false);
ResumeMarker PrepareUpdateRestartReopen(Executor& executor, const updates::Version& mappedVersion,
    const updates::PendingConsent& consent, const std::string& attempt, UpdateSession session, ResumeTime now);
// Called only after a validated helper has acknowledged readiness and observed
// its actual parent terminate. False means verified old installation + deferOnce.
bool ApplySelectedPending(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const Package& package, const updates::Policy& policy,
    updates::CatalogSource& source, updates::UpdateService::Clock clock = {}, MaintenanceReporter report = {},
    PendingHandoffMode mode = PendingHandoffMode::manual, const std::function<void()>& checkSession = {});
bool ResolvePendingFailure(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const std::exception& error, PendingHandoffMode mode = PendingHandoffMode::manual,
    const std::function<void()>& checkSession = {});
std::optional<bool> ResolveVisiblePendingFailure(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const std::exception& error,
    const std::function<bool(const std::string&)>& retryOpening, const std::function<void()>& checkSession = {});
ResumeMarker PrepareResumeAfterApply(Executor& executor, const updates::PendingConsent& consent,
    PendingHandoffMode mode, bool applied, UpdateSession session, ResumeTime now);
std::optional<ResumeMarker> PrepareVisibleResumeAfterApply(Executor& executor, const updates::PendingConsent& consent,
    bool applied, UpdateSession session, const std::function<ResumeTime()>& now,
    const std::function<bool(const std::string&)>& retryOpening);
struct GuiRelaunchPorts {
  std::function<ResumeTime()> now;
  std::function<std::optional<UpdateSession>()> activeSession;
  std::function<void(GuiLaunch, const std::string&)> launch;
  std::function<bool()> activate;
  std::function<bool(const std::string&)> retryVisible;
};
bool RelaunchAfterUpdate(Files& files, SetupValidator validate,
    std::unique_ptr<Lease> lease, ResumeMarker marker, const updates::PendingConsent& consent, const GuiRelaunchPorts& ports);
}
