#include "startup_update.h"
#include "update_opening_prompt.h"
#include <chrono>
#include <exception>

namespace sd::install {
namespace {
std::string Code(const std::exception& error) {
  const std::string value(error.what());
  for (const auto* code : {"UPDATE_NOT_CONFIGURED", "NETWORK_UNAVAILABLE", "TIMEOUT", "CANCELLED", "SOURCE_UNTRUSTED",
      "SOURCE_EXPIRED", "SOURCE_CHANGED", "RELEASE_REVOKED", "RELEASE_INCOMPATIBLE", "INVALID_CATALOG", "INVALID_ARTIFACT",
      "DISK_SPACE", "OWNER_RUNNING", "OWNER_OTHER_LOGON", "BUSY", "STORAGE_IO", "RECOVERY_REQUIRED", "AUTO_HELPER_UNSUPPORTED",
      "LEGACY_HELPER_UNSUPPORTED",
      "UPDATE_INTERRUPTED", "HANDOFF_FAILED", "GUI_LAUNCH_FAILED", "INSTALL_REQUIRED"}) if (value == code) return value;
  return "STORAGE_IO";
}
uint64_t ApplyTime(const updates::UpdateService::Clock& clock) {
  return clock ? clock() : static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::seconds>(
    std::chrono::system_clock::now().time_since_epoch()).count());
}
updates::ApplyOutcome OutcomeFor(const updates::PendingConsent& consent, const updates::UpdateService::Clock& clock) {
  return {Utf8(Uuid()), consent.id, consent.version, consent.app, consent.setup, ApplyTime(clock), updates::ApplyState::applying, {}};
}
Installation RecoverPendingInstallation(Executor& executor, const updates::PendingConsent& consent,
    const updates::UpdateService::Clock& clock, bool retryVisibleIo = false) {
  try { return executor.PrepareStartup(); }
  catch (const std::exception& error) {
    if (retryVisibleIo && Code(error) == "STORAGE_IO") {
      // Current refuses an unresolved journal or a disproved artifact. A
      // transient read failure here permits rechecking, never opening.
      bool retry = false;
      try { retry = executor.Current().has_value(); }
      catch (const std::exception& currentError) { retry = Code(currentError) == "STORAGE_IO"; }
      if (retry) throw updates::Failure("STORAGE_IO");
    }
    try {
      updates::OutcomeStore(executor.roots()).Save({Utf8(Uuid()), ApplyTime(clock), updates::CheckStage::handoff,
        updates::CheckState::failed, "RECOVERY_REQUIRED", consent.version, consent.id});
    } catch (const std::exception&) { /* Retain the uncertain transaction for recovery. */ }
    throw updates::Failure("RECOVERY_REQUIRED");
  }
}
struct VerifiedInvalidation : updates::Failure {
  VerifiedInvalidation(updates::RetirementReason result, bool needsModern)
      : updates::Failure(updates::RetirementCode(result)), reason(result), requiresModernSetup(needsModern) {}
  updates::RetirementReason reason;
  bool requiresModernSetup;
};
struct AutomaticOutcomePending : updates::Failure {
  AutomaticOutcomePending(updates::ApplyOutcome value, const std::exception& error)
      : updates::Failure("STORAGE_IO"), attempt(std::move(value)), cause(Code(error)) {
    if (const auto* verified = dynamic_cast<const VerifiedInvalidation*>(&error)) invalidation = *verified;
  }
  updates::ApplyOutcome attempt;
  std::string cause;
  std::optional<VerifiedInvalidation> invalidation;
};
template<class Action>
auto RetryVisibleOpeningIo(Executor& executor, const updates::PendingConsent& consent,
    const std::function<bool(const std::string&)>& retryOpening, Action action) -> std::optional<decltype(action())> {
  for (;;) {
    try { return action(); }
    catch (const std::exception& failure) {
      if (Code(failure) != "STORAGE_IO") throw;
      if (!retryOpening || !retryOpening("STORAGE_IO")) {
        try { RecordHandoffFailure(executor.roots(), consent, failure); }
        catch (const std::exception&) { /* Outcome storage is still unavailable. */ }
        return std::nullopt;
      }
    }
  }
}
void RequireApplyAuthority(const Paths& paths, const updates::PendingConsent& consent, PendingHandoffMode mode) {
  if ((mode != PendingHandoffMode::manual) != consent.policyGeneration.has_value()) throw updates::Failure("SOURCE_CHANGED");
  if (!consent.policyGeneration) return;
  const auto preference = updates::MakeFilePreferenceStore(paths)->Load();
  if (preference.mode != updates::UpdateMode::automatic || preference.policyGeneration != *consent.policyGeneration)
    throw updates::Failure("CANCELLED");
}
updates::Release RevalidatePending(const updates::PendingUpdate& candidate, const std::string& retiredVersion,
    const updates::Policy& policy, updates::CatalogSource& source, const updates::UpdateService::Clock& clock) {
  const std::atomic<bool> cancel{false};
  if (!candidate.consent.policyGeneration)
    return updates::Revalidate(source, policy, candidate.release, cancel, clock, retiredVersion);
  const auto fetched = source.FetchWithPending(candidate.release, cancel, retiredVersion);
  if (!fetched.pending.unconfirmedCode.empty()) throw updates::Failure(fetched.pending.unconfirmedCode.c_str());
  const auto catalog = updates::ParseCatalog(fetched.bytes, policy, ApplyTime(clock));
  if (fetched.pending.invalidated) throw VerifiedInvalidation(*fetched.pending.invalidated, fetched.missingLatestSetup.has_value());
  return *updates::FindConsented(catalog, candidate.release, policy);
}
void FinalizeVerifiedInvalidation(const Paths& paths, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const VerifiedInvalidation& verdict,
    PendingHandoffMode mode, const std::function<void()>& checkSession) {
  if (!checkSession) throw updates::Failure("OWNER_OTHER_LOGON");
  checkSession();
  RequireApplyAuthority(paths, expected, mode);
  pending.RetireVerifiedAutomatic(lease, expected, verdict.reason, verdict.requiresModernSetup);
}
bool ExactInstall(const Installation& current, const updates::ApplyOutcome& attempt) {
  return current.version == attempt.target && current.app == attempt.app && current.setup == attempt.setup;
}
void CleanConsumed(updates::PendingStore& pending, Lease& lease, const Installation& current) {
  try { pending.PrepareStartup(lease, current); }
  catch (const std::exception&) { /* Verified commit is independent of optional cache cleanup. */ }
}
bool MatchesRequest(GuiLaunch launch, ResumeMode mode) {
  return launch == GuiLaunch::ordinary || (launch == GuiLaunch::resumeTray) == (mode == ResumeMode::tray);
}
void RequireResumeSession(const GuiResumeRequest& request, const UpdateSession& expected) {
  const auto active = request.activeSession();
  if (!active || !(*active == expected)) throw updates::Failure("BUSY");
}
bool FinishFailedApply(const Installation& current, updates::PendingStore& pending, Lease& lease, updates::OutcomeStore& store,
    const updates::PendingConsent& expected, updates::ApplyOutcome outcome, const std::exception& error,
    PendingHandoffMode mode, const updates::UpdateService::Clock& clock) {
  const auto stored = store.ReadApply();
  if (stored && stored->attempt == outcome.attempt && stored->state == updates::ApplyState::installed && ExactInstall(current, outcome)) {
    CleanConsumed(pending, lease, current); return true;
  }
  outcome.state = updates::ApplyState::failed;
  outcome.code = Code(error);
  outcome.utc = ApplyTime(clock);
  store.Save(outcome, lease);
  if (mode == PendingHandoffMode::manual && current.version < expected.version)
    pending.DeferOnce(lease, expected, outcome.code, outcome.attempt);
  return false;
}
}
StartupAction PrepareGuiStartup(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const Paths& paths, const updates::Version& mappedVersion, StartupInvocation& invocation, HandoffPort& process, bool configured,
    const GuiResumeRequest* resume) {
  ResumeStore resumes(paths);
  const bool internal = resume && resume->launch != GuiLaunch::ordinary;
  std::optional<ResumeMarker> marker;
  const auto readResume = [&]() {
    try { return resumes.ReadActive(lease, resume->now()); }
    catch (const std::exception&) {
      if (internal) throw;
      invocation.skipAutomatic = true;
      invocation.code = "STORAGE_IO";
      return ResumeRead{};
    }
  };
  if (resume) {
    if (!resume->now || !resume->activeSession) throw updates::Failure("RECOVERY_REQUIRED");
    const auto read = readResume();
    invocation.skipAutomatic = invocation.skipAutomatic || read.discarded;
    marker = read.active;
    if (internal && (!marker || marker->attempt != resume->expectedAttempt || !MatchesRequest(resume->launch, marker->mode)))
      throw updates::Failure("SOURCE_CHANGED");
    if (marker) RequireResumeSession(*resume, marker->session);
  }
  const auto installed = executor.PrepareStartup();
  if (!(mappedVersion == installed.version)) {
    if (internal) throw updates::Failure("SOURCE_CHANGED");
    return StartupAction::relaunch;
  }
  if (marker) {
    RequireResumeSession(*resume, marker->session);
    const auto current = readResume();
    if (!current.active) {
      if (internal) throw updates::Failure("SOURCE_CHANGED");
      invocation.skipAutomatic = invocation.skipAutomatic || current.discarded;
    } else {
      const bool committed = marker->mode == ResumeMode::visibleOpen ||
        (marker->mode == ResumeMode::tray && !marker->skip);
      const bool matches = EncodeInstallation(installed) == EncodeInstallation(marker->installed) &&
        executor.CurrentCommitId(installed) == marker->commit;
      if (!matches && internal) throw updates::Failure("SOURCE_CHANGED");
      bool consumed = false;
      try { consumed = resumes.Remove(lease, *marker); }
      catch (const std::exception&) {
        if (internal) throw;
        invocation.code = "STORAGE_IO";
      }
      if (!consumed && internal) throw updates::Failure("BUSY");
      if (consumed && matches) {
        invocation.tray = resume->launch == GuiLaunch::resumeTray;
        invocation.openCommitted = committed;
        invocation.skip = marker->skip;
      } else {
        invocation.skipAutomatic = true;
      }
    }
  }
  if (internal || invocation.openCommitted) return StartupAction::host;
  std::optional<updates::PendingUpdate> candidate;
  try {
    candidate = pending.PrepareStartup(lease, installed, configured);
    if (!configured) return StartupAction::host;
    if (!invocation.deferred) pending.ConsumeDeferOnce(lease, [&](const std::string& code) { invocation.deferred = true; invocation.code = code; });
  } catch (const std::exception& error) {
    // A verified complete canonical installation remains usable when only its
    // optional update cache is damaged. The live service reports cache failure;
    // never execute or delete ambiguous pending bytes.
    invocation.deferred = true; invocation.code = Code(error); return StartupAction::host;
  }
  if (!candidate || invocation.deferred || invocation.tray) return StartupAction::host;
  if (candidate->consent.policyGeneration) {
    if (!resume || invocation.skipAutomatic ||
        (invocation.skip && updates::EncodePending(*invocation.skip) == updates::EncodePending(candidate->consent)))
      return StartupAction::host;
    try {
      // Opening the app is not a request to retry a failed automatic install.
      // Keep the staged package for scheduled maintenance or explicit retry.
      const auto prior = updates::OutcomeStore(paths).ReadApply();
      const auto& consent = candidate->consent;
      if (prior && prior->state == updates::ApplyState::failed && prior->consentId == consent.id &&
          prior->target == consent.version && prior->app == consent.app && prior->setup == consent.setup)
        return StartupAction::host;
      if (!resume->activeSession()) throw updates::Failure("OWNER_OTHER_LOGON");
      RequireApplyAuthority(paths, candidate->consent, PendingHandoffMode::automaticVisible);
      StartPendingHandoff(lease, paths, candidate->consent.slot, process, PendingHandoffMode::automaticVisible);
      return StartupAction::handedOff;
    } catch (const std::exception& error) {
      invocation.skip = candidate->consent;
      invocation.code = Code(error);
      try {
        updates::OutcomeStore(paths).Save({Utf8(Uuid()), ApplyTime({}), updates::CheckStage::handoff,
          updates::CheckState::failed, invocation.code, candidate->consent.version, candidate->consent.id});
      } catch (const std::exception&) { /* The verified GUI can still open. */ }
      return StartupAction::host;
    }
  }
  try {
    pending.RequireSupportedSetup(lease, candidate->consent);
    StartPendingHandoff(lease, paths, candidate->consent.slot, process);
    return StartupAction::handedOff;
  }
  catch (const std::exception& error) {
    invocation.deferred = true; invocation.code = Code(error);
    try {
      pending.DeferOnce(lease, candidate->consent, invocation.code, Utf8(Uuid()));
      pending.ConsumeDeferOnce(lease, [&](const std::string& code) { invocation.code = code; });
    } catch (const std::exception&) {
      // This parent is still alive and its invocation latch already prevents
      // another handoff. Optional-cache IO must not block the verified GUI.
      // A new helper invocation still requires durable deferral before relaunch.
    }
    return StartupAction::host;
  }
}
void PrepareUpdateRestart(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const Paths& paths, const updates::Version& mappedVersion, HandoffPort& process,
    const updates::Version& targetVersion, const std::string& preparedId,
    const updates::PendingConsent* automatic, const std::function<void()>& checkSession, bool tray) {
  const auto installed = executor.PrepareStartup();
  if (!(installed.version == mappedVersion)) throw updates::Failure("RECOVERY_REQUIRED");
  const auto candidate = pending.PrepareStartup(lease, installed);
  if (!candidate || !(installed.version < candidate->release.version) ||
      !(candidate->release.version == targetVersion) || candidate->consent.id != preparedId ||
      candidate->consent.policyGeneration.has_value() != (automatic != nullptr) ||
      (automatic && updates::EncodePending(*automatic) != updates::EncodePending(candidate->consent)))
    throw updates::Failure("SOURCE_CHANGED");
  const auto mode = !automatic ? PendingHandoffMode::manual :
    tray ? PendingHandoffMode::automaticTray : PendingHandoffMode::automaticVisible;
  const auto checkAuthority = [&] {
    if (!checkSession) throw updates::Failure("OWNER_OTHER_LOGON");
    checkSession();
    RequireApplyAuthority(paths, candidate->consent, mode);
  };
  if (automatic) checkAuthority();
  pending.RequireSupportedSetup(lease, candidate->consent);
  StartPendingHandoff(lease, paths, candidate->consent.slot, process, mode,
    automatic ? std::function<void()>{checkAuthority} : std::function<void()>{});
}
updates::CheckOutcome HandoffFailureOutcome(const updates::PendingConsent& consent, const std::exception& error) {
  return {Utf8(Uuid()), ApplyTime({}), updates::CheckStage::handoff, updates::CheckState::failed,
    Code(error), consent.version, consent.id};
}
bool PersistHandoffFailure(const Paths& paths, const updates::CheckOutcome& failure,
    const std::function<bool()>& retry) {
  for (;;) {
    try { updates::OutcomeStore(paths).Save(failure); return true; }
    catch (const std::exception& error) {
      if (Code(error) != "STORAGE_IO" || !retry || !retry()) return false;
    }
  }
}
std::unique_ptr<Lease> ResumeFailedUpdateOpening(const Paths& paths, std::unique_ptr<Handle>& owner,
    const updates::CheckOutcome& failure, DWORD timeoutMs) {
  if (!owner) throw updates::Failure("RECOVERY_REQUIRED");
  ValidateLeaseHandle(owner->get(), paths.data / L"owner.lock");
  PersistHandoffFailure(paths, failure);
  return Lease::Resume(paths, owner, timeoutMs);
}
void RecordHandoffFailure(const Paths& paths, const updates::PendingConsent& consent, const std::exception& error) {
  updates::OutcomeStore(paths).Save(HandoffFailureOutcome(consent, error));
}
namespace {
ResumeMarker PrepareUpdateRestartResume(Executor& executor, const Installation& current, const updates::Version& mappedVersion,
    const updates::PendingConsent& consent, const std::string& attempt, UpdateSession session, ResumeTime now, bool tray) {
  if (!(mappedVersion == current.version)) throw updates::Failure("RECOVERY_REQUIRED");
  const auto commit = executor.CurrentCommitId(current);
  return {current, session, now, tray ? ResumeMode::tray : ResumeMode::visibleSkip, attempt, commit, consent};
}
}
ResumeMarker PrepareUpdateRestartFallback(Executor& executor, const updates::Version& mappedVersion,
    const updates::PendingConsent& consent, const updates::CheckOutcome& failure, UpdateSession session, ResumeTime now, bool tray) {
  if (!consent.policyGeneration || consent.sid != Utf8(executor.roots().sid) || failure.pendingId != consent.id ||
      !(failure.target == consent.version) || failure.stage != updates::CheckStage::handoff || failure.state != updates::CheckState::failed)
    throw updates::Failure("SOURCE_CHANGED");
  updates::OutcomeStore(executor.roots()).Save(failure);
  const auto current = RecoverPendingInstallation(executor, consent, {}, !tray);
  return PrepareUpdateRestartResume(executor, current, mappedVersion, consent, failure.attempt, session, now, tray);
}
ResumeMarker PrepareUpdateRestartReopen(Executor& executor, const updates::Version& mappedVersion,
    const updates::PendingConsent& consent, const std::string& attempt, UpdateSession session, ResumeTime now) {
  if (!consent.policyGeneration || consent.sid != Utf8(executor.roots().sid)) throw updates::Failure("SOURCE_CHANGED");
  return PrepareUpdateRestartResume(executor, executor.VerifyStartup(), mappedVersion, consent, attempt, session, now, false);
}
bool ApplySelectedPending(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const Package& package, const updates::Policy& policy,
    updates::CatalogSource& source, updates::UpdateService::Clock clock, MaintenanceReporter report, PendingHandoffMode mode,
    const std::function<void()>& checkSession) {
  if (report) report(MaintenanceStage::recovering);
  const bool visible = mode == PendingHandoffMode::automaticVisible;
  const auto candidate = pending.PrepareStartup(lease, RecoverPendingInstallation(executor, expected, clock, visible));
  if (!candidate || (mode != PendingHandoffMode::manual) != expected.policyGeneration.has_value() ||
      updates::EncodePending(candidate->consent) != updates::EncodePending(expected))
    throw updates::Failure("SOURCE_CHANGED");
  if (mode != PendingHandoffMode::manual && !checkSession) throw updates::Failure("OWNER_OTHER_LOGON");
  updates::OutcomeStore outcomes(executor.roots());
  auto outcome = OutcomeFor(expected, clock);
  try {
    if (checkSession) checkSession();
    RequireApplyAuthority(executor.roots(), expected, mode);
    if (report) report(MaintenanceStage::revalidating);
    pending.RequireSupportedSetup(lease, candidate->consent);
    const auto release = RevalidatePending(*candidate, pending.RetiredNotice().version, policy, source, clock);
    if (report) report(MaintenanceStage::applying);
    const UpdateAdmission admission{outcome.attempt, [&] {
      if (checkSession) checkSession();
      RequireApplyAuthority(executor.roots(), expected, mode);
      outcome.utc = ApplyTime(clock);
      outcomes.Save(outcome, lease);
    }};
    executor.Apply(package, true, &release, &admission);
    if (report) report(MaintenanceStage::recovering);
    const auto current = executor.PrepareStartup();
    const auto installed = outcomes.ReadApply();
    if (!installed || installed->attempt != outcome.attempt || installed->state != updates::ApplyState::installed || !ExactInstall(current, outcome))
      throw updates::Failure("UPDATE_INTERRUPTED");
    CleanConsumed(pending, lease, current);
    return true;
  } catch (const std::exception& error) {
    if (report) report(MaintenanceStage::recovering);
    try {
      if (const auto* verdict = dynamic_cast<const VerifiedInvalidation*>(&error))
        FinalizeVerifiedInvalidation(executor.roots(), pending, lease, expected, *verdict, mode, checkSession);
      return FinishFailedApply(RecoverPendingInstallation(executor, expected, clock, visible), pending, lease, outcomes,
        expected, outcome, error, mode, clock);
    } catch (const std::exception& finalization) {
      if (expected.policyGeneration && Code(finalization) == "STORAGE_IO")
        throw AutomaticOutcomePending(std::move(outcome), error);
      throw;
    }
  }
}
bool ResolvePendingFailure(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const std::exception& error, PendingHandoffMode mode,
    const std::function<void()>& checkSession) {
  const auto current = RecoverPendingInstallation(executor, expected, {}, mode == PendingHandoffMode::automaticVisible);
  updates::OutcomeStore outcomes(executor.roots());
  if (const auto prior = outcomes.ReadApply(); prior && prior->consentId == expected.id && prior->target == expected.version &&
      prior->app == expected.app && prior->setup == expected.setup && prior->state == updates::ApplyState::installed && ExactInstall(current, *prior)) {
    CleanConsumed(pending, lease, current); return true;
  }
  if (const auto* interrupted = dynamic_cast<const AutomaticOutcomePending*>(&error)) {
    if (interrupted->invalidation)
      FinalizeVerifiedInvalidation(executor.roots(), pending, lease, expected, *interrupted->invalidation, mode, checkSession);
    return FinishFailedApply(current, pending, lease, outcomes, expected, interrupted->attempt,
      updates::Failure(interrupted->cause.c_str()), mode, {});
  }
  return FinishFailedApply(current, pending, lease, outcomes, expected, OutcomeFor(expected, {}), error, mode, {});
}
std::optional<bool> ResolveVisiblePendingFailure(Executor& executor, updates::PendingStore& pending, Lease& lease,
    const updates::PendingConsent& expected, const std::exception& error,
    const std::function<bool(const std::string&)>& retryOpening, const std::function<void()>& checkSession) {
  const auto* interrupted = dynamic_cast<const AutomaticOutcomePending*>(&error);
  const auto outcome = interrupted ? *interrupted : AutomaticOutcomePending(OutcomeFor(expected, {}), error);
  return RetryVisibleOpeningIo(executor, expected, retryOpening, [&] {
    return ResolvePendingFailure(executor, pending, lease, expected, outcome, PendingHandoffMode::automaticVisible, checkSession);
  });
}
ResumeMarker PrepareResumeAfterApply(Executor& executor, const updates::PendingConsent& consent,
    PendingHandoffMode mode, bool applied, UpdateSession session, ResumeTime now) {
  if (!consent.policyGeneration || (mode != PendingHandoffMode::automaticTray && mode != PendingHandoffMode::automaticVisible))
    throw updates::Failure("SOURCE_CHANGED");
  const auto current = RecoverPendingInstallation(executor, consent, {}, mode == PendingHandoffMode::automaticVisible);
  const auto commit = executor.CurrentCommitId(current);
  const auto outcome = updates::OutcomeStore(executor.roots()).ReadApply();
  const auto expectedState = applied ? updates::ApplyState::installed : updates::ApplyState::failed;
  if (!outcome || outcome->state != expectedState || outcome->consentId != consent.id ||
      !(outcome->target == consent.version) || !(outcome->app == consent.app) || !(outcome->setup == consent.setup) ||
      (applied && (!ExactInstall(current, *outcome) || commit != outcome->attempt)))
    throw updates::Failure("RECOVERY_REQUIRED");
  const auto resumeMode = mode == PendingHandoffMode::automaticTray ? ResumeMode::tray :
    applied ? ResumeMode::visibleOpen : ResumeMode::visibleSkip;
  return {current, session, now, resumeMode, outcome->attempt, commit,
    applied ? std::nullopt : std::optional<updates::PendingConsent>{consent}};
}
std::optional<ResumeMarker> PrepareVisibleResumeAfterApply(Executor& executor, const updates::PendingConsent& consent,
    bool applied, UpdateSession session, const std::function<ResumeTime()>& now,
    const std::function<bool(const std::string&)>& retryOpening) {
  return RetryVisibleOpeningIo(executor, consent, retryOpening, [&] {
    return PrepareResumeAfterApply(executor, consent, PendingHandoffMode::automaticVisible, applied, session, now());
  });
}
bool RelaunchAfterUpdate(Files& files, SetupValidator validate,
    std::unique_ptr<Lease> lease, ResumeMarker marker, const updates::PendingConsent& consent, const GuiRelaunchPorts& ports) {
  const auto& paths = files.roots();
  if (!lease || !lease->Owns(paths, true) || !validate || !ports.now || !ports.activeSession || !ports.launch)
    throw updates::Failure("RECOVERY_REQUIRED");
  const bool tray = marker.mode == ResumeMode::tray;
  const auto launch = tray ? GuiLaunch::resumeTray : GuiLaunch::resumeVisible;
  constexpr auto checkPath = L"data/update-check-outcome.v1";
  const auto readCheck = [&] { return files.Exists(checkPath) ? files.ReadRecord(checkPath) : std::string{}; };
  std::optional<std::string> priorCheck;
  try { priorCheck = readCheck(); } catch (const std::exception&) {}
  const auto sameSession = [&] {
    try {
      const auto active = ports.activeSession();
      return active && *active == marker.session;
    } catch (const std::exception&) { return false; }
  };
  ResumeStore resumes(paths);
  const auto checkInstallation = [&] {
    const auto current = ReadCommittedInstallation(files);
    if (!current) throw updates::Failure("INSTALL_REQUIRED");
    if (current->commit != marker.commit || EncodeInstallation(current->installed) != EncodeInstallation(marker.installed))
      throw updates::Failure("SOURCE_CHANGED");
    if (!files.MatchesInstalledArtifacts(marker.installed)) throw updates::Failure("SOURCE_CHANGED");
  };
  bool trayRetried = false;
  bool launchAttempted = false;
  bool launchFailed = false;
  for (;;) {
    if (!sameSession()) break;
    try {
      if (!lease) lease = std::make_unique<Lease>(paths, true, 0);
      checkInstallation();
      validate(files.Path(L"ServerDeckSetup.exe"), marker.installed.version, marker.installed.app);
      if (!sameSession()) break;
      marker.created = ports.now();
      resumes.Publish(*lease, marker);
      lease.reset();
      if (!sameSession()) break;
      launchAttempted = true;
      ports.launch(launch, marker.attempt);
      return true;
    } catch (const std::exception& error) {
      auto code = Code(error);
      launchFailed = code == "GUI_LAUNCH_FAILED";
      if (!tray && code == "OWNER_RUNNING" && ports.activate && sameSession()) {
        try {
          Lease maintenance(paths, false, 0);
          checkInstallation();
          if (sameSession() && ports.activate()) return true;
          code = "BUSY";
        } catch (const std::exception& activation) {
          code = Code(activation);
          if (CanRetryGuiOpening(code)) code = "BUSY";
        }
      }
      if (!sameSession()) break;
      if (!CanRetryGuiOpening(code)) {
        if (!tray && ports.retryVisible) ports.retryVisible(code);
        break;
      }
      if (tray) {
        if (trayRetried || !launchAttempted) break;
        trayRetried = true;
      } else if (!ports.retryVisible || !ports.retryVisible(code == "OWNER_RUNNING" ? "BUSY" : code)) {
        break;
      }
    }
  }
  try {
    if (!lease) lease = std::make_unique<Lease>(paths, true, 0);
    const auto record = resumes.ReadActive(*lease, ports.now()).active;
    if (record && record->attempt == marker.attempt && record->commit == marker.commit && record->mode == marker.mode &&
        record->session == marker.session && EncodeInstallation(record->installed) == EncodeInstallation(marker.installed) &&
        record->skip.has_value() == marker.skip.has_value() &&
        (!record->skip || updates::EncodePending(*record->skip) == updates::EncodePending(*marker.skip))) {
      resumes.Remove(*lease, *record);
    }
    if (launchFailed && priorCheck && readCheck() == *priorCheck) {
      checkInstallation();
      updates::OutcomeStore(paths).Save({Utf8(Uuid()), ports.now().utc, updates::CheckStage::handoff,
        updates::CheckState::failed, "GUI_LAUNCH_FAILED", consent.version, consent.id});
    }
  } catch (const std::exception&) { /* Another owner or an inaccessible path keeps its record. */ }
  return false;
}
}
