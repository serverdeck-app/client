#include "scheduled_update.h"
#include "update_resume.h"

#include <chrono>

namespace sd::install {
namespace {
constexpr uint64_t kBudgetMilliseconds = 45 * 60 * 1000;

uint64_t UtcNow() {
  return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::seconds>(
    std::chrono::system_clock::now().time_since_epoch()).count());
}

void WaitForWorker(updates::UpdateService& service, const std::function<void()>& checkBudget) {
  try {
    while (!service.TryDrain()) {
      checkBudget();
      Sleep(25);
    }
    checkBudget();
  } catch (...) {
    service.StopAdmission();
    service.Drain();
    throw;
  }
}

std::string HandoffCode(const std::exception& error) {
  const std::string code = error.what();
  if (code.rfind("STORAGE_IO:", 0) == 0) return "STORAGE_IO";
  for (const auto* known : {"TIMEOUT", "BUSY", "OWNER_OTHER_LOGON", "CANCELLED", "RECOVERY_REQUIRED",
      "SOURCE_CHANGED", "INVALID_ARTIFACT", "AUTO_HELPER_UNSUPPORTED", "STORAGE_IO"})
    if (code == known) return code;
  return "HANDOFF_FAILED";
}
std::optional<updates::CheckOutcome> ReadLastCheck(updates::OutcomeStore& store) {
  try { return store.ReadCheck(); }
  catch (const std::exception&) { return {}; }
}
}  // namespace

bool RunScheduledUpdate(const Paths& paths, const updates::Version& mapped, Registration& registration,
    HandoffPort& handoff, const ScheduledUpdatePorts& ports) {
  if (!ports.validateSetup || !ports.checkSession || !ports.loadPolicy) throw updates::Failure("RECOVERY_REQUIRED");
  const auto uptime = ports.uptime ? ports.uptime : updates::UpdateService::Clock{[] { return GetTickCount64(); }};
  const auto utc = ports.utc ? ports.utc : updates::UpdateService::Clock{UtcNow};
  const auto start = ports.startedAt ? *ports.startedAt : uptime();
  const auto checkBudget = [&] {
    const auto now = uptime();
    if (now < start || now - start >= kBudgetMilliseconds) throw updates::Failure("TIMEOUT");
  };
  std::unique_ptr<Lease> lease;
  try { lease = std::make_unique<Lease>(paths, true, 0); }
  catch (const updates::Failure& error) {
    const std::string code = error.what();
    if (code == "BUSY" || code == "OWNER_RUNNING") return false;
    throw;
  }
  Files files(paths);
  ResumeStore resumes(paths);
  auto preferenceStore = updates::MakeFilePreferenceStore(paths);
  const auto resumeHasPriority = [&] {
    const auto state = resumes.ReadActive(*lease, {utc(), uptime()});
    return state.active.has_value() || state.discarded;
  };
  updates::OutcomeStore outcomes(paths);
  std::unique_ptr<sd::Handle> owner;
  std::optional<updates::PendingConsent> chosen;
  std::optional<updates::CheckOutcome> previousOutcome;
  try {
    if (resumeHasPriority() || preferenceStore->Load().mode != updates::UpdateMode::automatic) return false;
    previousOutcome = ReadLastCheck(outcomes);
    checkBudget();
    ports.checkSession();
    Executor initial(files, *lease, registration, ports.validateSetup);
    const auto installed = initial.PrepareStartup();
    if (!(installed.version == mapped)) throw updates::Failure("RECOVERY_REQUIRED");
    const auto policy = ports.loadPolicy(installed);
    if (!policy) return false;
    updates::PendingStore pending(paths, *policy, ports.validateSetup);
    checkBudget();
    owner = lease->TakeOwner();
    lease.reset();
    updates::Snapshot ready;
    {
      updates::UpdateService service(*policy, mapped, *preferenceStore, ports.source, utc, &pending,
        ports.artifacts, installed, &outcomes);
      WaitForWorker(service, checkBudget);
      ports.checkSession();
      checkBudget();
      if (!service.Check(updates::CheckOrigin::scheduled)) return false;
      WaitForWorker(service, checkBudget);
      ready = service.Read();
    }
    if (ready.state != "ready" || !ready.offer || !ready.preparedCode.empty()) return false;

    lease = Lease::Resume(paths, owner, 0);
    if (resumeHasPriority()) return false;
    Executor executor(files, *lease, registration, ports.validateSetup);
    const auto current = executor.PrepareStartup();
    if (!(current.version == mapped)) throw updates::Failure("RECOVERY_REQUIRED");
    const auto selected = pending.PrepareStartup(*lease, current);
    if (!selected || !selected->consent.policyGeneration || !updates::SameIdentity(selected->release, *ready.offer)) return false;
    chosen = selected->consent;
    const auto confirm = [&] {
      checkBudget();
      ports.checkSession();
      const auto preferences = preferenceStore->Load();
      if (preferences.mode != updates::UpdateMode::automatic || preferences.policyGeneration != *chosen->policyGeneration)
        throw updates::Failure("CANCELLED");
      checkBudget();
    };
    confirm();
    // ACK starts the helper's short permit wait. Complete the OS and disk
    // checks before spawning. The helper rechecks them before prepared.
    StartPendingHandoff(*lease, paths, chosen->slot, handoff, PendingHandoffMode::automaticSilent, checkBudget);
    return true;
  } catch (const std::exception& error) {
    const auto code = HandoffCode(error);
    auto latest = ReadLastCheck(outcomes);
    if (code == "TIMEOUT" && latest && latest->code == "CANCELLED" && (!previousOutcome || latest->attempt != previousOutcome->attempt)) {
      latest->code = code;
      latest->utc = utc();
      outcomes.Save(*latest);
    } else {
      outcomes.Save({Utf8(Uuid()), utc(), updates::CheckStage::handoff, updates::CheckState::failed, code,
        chosen ? std::optional<updates::Version>{chosen->version} : std::nullopt,
        chosen ? std::optional<std::string>{chosen->id} : std::nullopt});
    }
    return false;
  }
}

}  // namespace sd::install
