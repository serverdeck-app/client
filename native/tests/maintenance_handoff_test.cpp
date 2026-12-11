#include "maintenance_handoff.h"
#include "update_session.h"
#include "update_opening_prompt.h"
#include <iostream>
#include <sstream>

namespace {
using namespace sd::install;
void Require(bool value, const char* reason) { if (!value) throw std::runtime_error(reason); }
template<class F> void Reject(F action, const char* code = "RECOVERY_REQUIRED") {
  try { action(); } catch (const sd::updates::Failure& error) { Require(std::string(error.what()) == code, error.what()); return; }
  throw std::runtime_error("invalid handoff accepted");
}
HANDLE Copy(HANDLE original, bool inheritable = true) {
  HANDLE copy = nullptr;
  Require(DuplicateHandle(GetCurrentProcess(), original, GetCurrentProcess(), &copy, 0, inheritable, DUPLICATE_SAME_ACCESS) != FALSE, "duplicate"); return copy;
}
HANDLE ReadPermit(HANDLE original) {
  HANDLE copy = nullptr;
  Require(DuplicateHandle(GetCurrentProcess(), original, GetCurrentProcess(), &copy, SYNCHRONIZE, TRUE, 0) != FALSE, "read-only permit"); return copy;
}
struct ProcessPort : HandoffPort {
  DWORD result = WAIT_OBJECT_0; int calls = 0;
  std::wstring expectedMode = L" --apply-pending ";
  HANDLE originalMaintenance = nullptr, originalOwner = nullptr, syntheticChild = nullptr;
  bool completeOnPermit = false;
  std::unique_ptr<sd::Handle> childReady, childPermit;
  std::unique_ptr<sd::Handle> Spawn(const std::filesystem::path& executable, const std::wstring& command, const std::array<HANDLE, 5>& handles) override {
    ++calls; childReady = std::make_unique<sd::Handle>(Copy(handles[3])); childPermit = std::make_unique<sd::Handle>(Copy(handles[4]));
    Require(!SetEvent(childPermit->get()) && GetLastError() == ERROR_ACCESS_DENIED, "child can self-authorize");
    Require(executable.filename() == L"ServerDeckSetup.exe" && executable.parent_path().filename() == L"slot1", "arbitrary executable");
    const auto mode = command.find(expectedMode); Require(mode != std::wstring::npos, "mode");
    std::vector<std::wstring> arguments; std::wistringstream input(command.substr(mode + expectedMode.size())); std::wstring item;
    while (input >> item) arguments.push_back(item);
    const auto decoded = ParseTransfer(arguments);
    Require(decoded.maintenance == handles[0] && decoded.owner == handles[1] && decoded.parent == handles[2] && decoded.ready == handles[3] && decoded.permit == handles[4], "argv handles");
    Require(handles[0] != originalMaintenance && handles[1] != originalOwner, "parent originals marked inheritable");
    for (const auto handle : handles) { DWORD flags = 0; Require(GetHandleInformation(handle, &flags) && (flags & HANDLE_FLAG_INHERIT), "not inheritable"); }
    return std::make_unique<sd::Handle>(Copy(syntheticChild ? syntheticChild : GetCurrentProcess(), false));
  }
  DWORD WaitReady(HANDLE ready, HANDLE, DWORD timeout) override {
    Require(timeout == 3000, "readiness deadline");
    if (result == WAIT_OBJECT_0)
      Require(SetEvent(ready) != FALSE && WaitForSingleObject(ready, 0) == WAIT_OBJECT_0, "ack");
    return result;
  }
  bool GrantPermit(HANDLE signal) override {
    if (!HandoffPort::GrantPermit(signal)) return false;
    if (completeOnPermit) Require(SetEvent(syntheticChild) != FALSE, "synthetic child could not exit after permit");
    return true;
  }
};
}
int main() {
  std::filesystem::path root;
  try {
    std::vector<std::wstring> arguments{L"--maintenance-handle", L"12", L"--owner-handle", L"16", L"--parent-handle", L"20", L"--ready-handle", L"24", L"--permit-handle", L"28"};
    Require(ParseTransfer(arguments).ready == reinterpret_cast<HANDLE>(24), "parse");
    Require(ParsePendingHandoffMode(L"--apply-pending") == PendingHandoffMode::manual &&
      ParsePendingHandoffMode(L"--apply-pending-auto-silent") == PendingHandoffMode::automaticSilent &&
      ParsePendingHandoffMode(L"--apply-pending-auto-tray") == PendingHandoffMode::automaticTray &&
      ParsePendingHandoffMode(L"--apply-pending-auto-visible") == PendingHandoffMode::automaticVisible &&
      !ParsePendingHandoffMode(L"--apply-pending-auto") && !ParsePendingHandoffMode(L"--apply-pending-auto-silent=x"), "helper mode must be exact");
    {
      sd::Handle ready(CreateEventW(nullptr, TRUE, FALSE, nullptr)), exited(CreateEventW(nullptr, TRUE, FALSE, nullptr));
      Require(ready.valid() && exited.valid(), "GUI acknowledgement fixtures");
      Reject([&] { WaitForGuiResume(ready.get(), exited.get(), 0); }, "GUI_LAUNCH_FAILED");
      Require(SetEvent(exited.get()) != FALSE, "synthetic GUI process exit");
      Reject([&] { WaitForGuiResume(ready.get(), exited.get(), 0); }, "GUI_LAUNCH_FAILED");
      Require(ResetEvent(exited.get()) != FALSE, "synthetic live GUI process");
      sd::Handle overprivileged(Copy(ready.get()));
      Reject([&] { AdoptGuiResumeEvent(std::to_wstring(reinterpret_cast<uintptr_t>(overprivileged.get()))); });
      HANDLE signal = nullptr;
      Require(DuplicateHandle(GetCurrentProcess(), ready.get(), GetCurrentProcess(), &signal,
        EVENT_MODIFY_STATE, TRUE, 0) != FALSE, "limited GUI acknowledgement");
      const auto accepted = AdoptGuiResumeEvent(std::to_wstring(reinterpret_cast<uintptr_t>(signal)));
      DWORD flags = 0;
      Require(GetHandleInformation(accepted->get(), &flags) && !(flags & HANDLE_FLAG_INHERIT) &&
        WaitForSingleObject(accepted->get(), 0) == WAIT_FAILED && SetEvent(accepted->get()) != FALSE,
        "accepted GUI event must be signal-only and non-inheritable");
      WaitForGuiResume(ready.get(), exited.get(), 0);
    }
    const std::wstring ownerSid = L"S-1-5-21-1-2-3-1000", otherSid = L"S-1-5-21-1-2-3-1001";
    Require(AllowsScheduledSession(1, ownerSid, {{1, ownerSid}, {3, otherSid}}) &&
      !AllowsScheduledSession(1, ownerSid, {{1, ownerSid}, {3, ownerSid}}) &&
      !AllowsScheduledSession(1, ownerSid, {{1, ownerSid}, {3, std::nullopt}}) &&
      !AllowsScheduledSession(1, ownerSid, {{2, ownerSid}}) &&
      !AllowsScheduledSession(1, ownerSid, {{1, otherSid}}) &&
      !AllowsScheduledSession(0, ownerSid, {{0, ownerSid}}), "ambiguous or wrong session received automatic authority");
    for (const auto* bad : {L"0", L"01", L"-1", L"1x", L"18446744073709551616", L"18446744073709551615", L" 12", L"12\n"}) {
      auto changed = arguments; changed[1] = bad; Reject([&] { ParseTransfer(changed); });
    }
    auto changed = arguments; changed.push_back(L"extra"); Reject([&] { ParseTransfer(changed); });
    changed = arguments; changed.resize(8); Reject([&] { ParseTransfer(changed); });
    changed = arguments; changed[1] = L"16"; Reject([&] { ParseTransfer(changed); });
    changed = arguments; changed[0] = L"--path"; Reject([&] { ParseTransfer(changed); });
    wchar_t temporary[32768]{}; Require(GetTempPathW(32768, temporary) != 0, "temp");
    root = std::filesystem::path(temporary) / (L"ServerDeckHandoffUnit-" + sd::Uuid()); sd::SecureDirectory(root);
    const Paths paths{root / L"install", root / L"data", root / L"programs", sd::UserSid()};
    {
      Lease original(paths, true);
      ValidateLeaseHandle(original.maintenance(), paths.data / L"maintenance.lock");
      ValidateLeaseHandle(original.owner(), paths.data / L"owner.lock");
      // A fixed logical path can resolve to a different physical spelling (for
      // example packaged desktop LocalCache). Match the object, retaining locks.
      const auto alias = paths.data / L"owner-alias.lock";
      Require(CreateHardLinkW(sd::ExtendedPath(alias).c_str(),
        sd::ExtendedPath(paths.data / L"owner.lock").c_str(), nullptr) != FALSE, "lock alias fixture");
      ValidateLeaseHandle(original.owner(), alias);
      Reject([&] { ValidateLeaseHandle(original.owner(), paths.data / L"maintenance.lock"); });
      sd::Handle event(CreateEventW(nullptr, TRUE, FALSE, nullptr)), permit(CreateEventW(nullptr, TRUE, FALSE, nullptr));
      Reject([&] { ValidateLeaseHandle(event.get(), paths.data / L"owner.lock"); });
      Reject([&] { ValidateParent(GetCurrentProcess(), paths); });
      Reject([&] { AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()), Copy(event.get()), ReadPermit(permit.get())}); });
      Require(original.Owns(paths, true), "invalid parent destroyed original authority");
      bool checkedParent = false;
      auto accepted = AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()), Copy(event.get()), ReadPermit(permit.get())},
        [&](HANDLE parent, const Paths& actual) { checkedParent = GetProcessId(parent) == GetCurrentProcessId() && actual.sid == paths.sid; });
      Require(checkedParent && accepted.lease->Owns(paths, true) && original.Owns(paths, true), "leases not continuously held");
      DWORD flags = HANDLE_FLAG_INHERIT;
      Require(GetHandleInformation(accepted.lease->owner(), &flags) && !(flags & HANDLE_FLAG_INHERIT), "child inheritance not cleared");
      accepted.Acknowledge(); Require(WaitForSingleObject(event.get(), 0) == WAIT_OBJECT_0, "ready not signaled");
      Reject([&] { AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()), Copy(event.get()), ReadPermit(permit.get())},
        [](HANDLE, const Paths&) {}); });
      Reject([&] { AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()), Copy(original.owner()), ReadPermit(permit.get())},
        [](HANDLE, const Paths&) {}); });
      Require(original.Owns(paths, true), "invalid event destroyed original authority");
      bool waitedForParent = false, admittedTransfer = false;
      Reject([&] { accepted.AwaitParent([&](HANDLE, DWORD) { waitedForParent = true; return WAIT_OBJECT_0; },
        [](HANDLE, HANDLE, DWORD timeout) { Require(timeout == 3000, "permission deadline"); return WAIT_TIMEOUT; },
        [&] { admittedTransfer = true; }); }, "TIMEOUT");
      Reject([&] { accepted.AwaitParent([&](HANDLE, DWORD) { waitedForParent = true; return WAIT_OBJECT_0; },
        [](HANDLE, HANDLE, DWORD) { return WAIT_OBJECT_0 + 1; }); });
      Require(!waitedForParent && !admittedTransfer, "late ACK/parent exit bypassed permission");
      {
        sd::Handle different(CreateEventW(nullptr, TRUE, FALSE, nullptr));
        Reject([&] { AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()),
          Copy(different.get()), ReadPermit(different.get())}, [](HANDLE, const Paths&) {}); });
        Reject([&] { AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()),
          Copy(different.get()), Copy(permit.get())}, [](HANDLE, const Paths&) {}); });
      }
      Require(SetEvent(permit.get()) != FALSE, "parent permission");
      accepted.AwaitParent([](HANDLE, DWORD timeout) { Require(timeout == 10000, "parent wait deadline"); return WAIT_OBJECT_0; });
      Reject([&] { accepted.AwaitParent([&](HANDLE, DWORD) {
        Require(admittedTransfer, "parent exit was awaited before transfer ownership was recorded");
        return WAIT_TIMEOUT;
      }, {}, [&] { admittedTransfer = true; }); }, "TIMEOUT");
      Reject([&] { accepted.AwaitParent([](HANDLE, DWORD) { return WAIT_FAILED; }); });
      Require(accepted.lease->Owns(paths, true), "wait failure released leases");
      for (const auto* decision : {"withdrawn", "granted", "cancelled"}) {
        const std::string action(decision);
        sd::Handle claim(CreateEventW(nullptr, FALSE, FALSE, nullptr)), approval(CreateEventW(nullptr, TRUE, FALSE, nullptr));
        auto helper = AcceptTransfer(paths, {Copy(original.maintenance()), Copy(original.owner()), Copy(GetCurrentProcess()),
          Copy(claim.get()), ReadPermit(approval.get())}, [](HANDLE, const Paths&) {});
        helper.Acknowledge();
        if (action != "withdrawn")
          Require(WaitForSingleObject(claim.get(), 0) == WAIT_OBJECT_0, "parent did not consume ACK");
        bool decided = false, admitted = false;
        const auto await = [&] {
          helper.AwaitParent([&](HANDLE, DWORD) {
            Require(admitted, "parent wait preceded permission");
            return WAIT_OBJECT_0;
          }, [](HANDLE, HANDLE, DWORD) { return WAIT_TIMEOUT; }, [&] { admitted = true; }, true,
          [&](HANDLE signal, HANDLE cancel, HANDLE parent) {
            decided = true;
            Require(WaitForSingleObject(cancel, 0) == WAIT_TIMEOUT, "claimed readiness remained available");
            Require(SetEvent(action == "granted" ? approval.get() : claim.get()) != FALSE, "test could not dispatch decision");
            const HANDLE choices[]{signal, cancel, parent};
            return WaitForMultipleObjects(3, choices, FALSE, 0);
          });
        };
        if (action == "granted") await();
        else Reject(await, action == "withdrawn" ? "TIMEOUT" : "CANCELLED");
        Require(decided == (action != "withdrawn") && admitted == (action == "granted") &&
          WaitForSingleObject(claim.get(), 0) == WAIT_TIMEOUT,
          "withdrawn acknowledgement could be granted, or a claimed acknowledgement lost its decision");
      }
      ProcessPort process; process.originalMaintenance = original.maintenance(); process.originalOwner = original.owner();
      for (const auto status : std::array<DWORD, 4>{WAIT_OBJECT_0, WAIT_OBJECT_0 + 1, WAIT_TIMEOUT, WAIT_FAILED}) {
        process.result = status;
        if (status == WAIT_OBJECT_0) StartPendingHandoff(original, paths, 1, process);
        else Reject([&] { StartPendingHandoff(original, paths, 1, process); }, status == WAIT_TIMEOUT ? "TIMEOUT" : "RECOVERY_REQUIRED");
        Require(original.Owns(paths, true), "parent failed handoff dropped original authority");
        Require(SetEvent(process.childReady->get()) != FALSE, "late child ACK");
        Require(WaitForSingleObject(process.childPermit->get(), 0) == (status == WAIT_OBJECT_0 ? WAIT_OBJECT_0 : WAIT_TIMEOUT), "failed handoff granted late permission");
      }
      DWORD parentFlags = 0;
      Require(GetHandleInformation(original.owner(), &parentFlags) && !(parentFlags & HANDLE_FLAG_INHERIT), "original owner became inheritable");
      Reject([&] { StartPendingHandoff(original, paths, 2, process); });
      Require(process.calls == 4, "invalid slot spawned");
      process.result = WAIT_OBJECT_0; process.expectedMode = L" --apply-pending-auto-silent ";
      Reject([&] { StartPendingHandoff(original, paths, 1, process, PendingHandoffMode::automaticSilent, [&] {
        Require(WaitForSingleObject(process.childReady->get(), 0) == WAIT_TIMEOUT &&
          WaitForSingleObject(process.childPermit->get(), 0) == WAIT_TIMEOUT, "budget callback ran outside ACK/permit boundary");
        throw sd::updates::Failure("TIMEOUT");
      }); }, "TIMEOUT");
      Require(WaitForSingleObject(process.childPermit->get(), 0) == WAIT_TIMEOUT &&
        WaitForSingleObject(process.childReady->get(), 0) == WAIT_OBJECT_0 && original.Owns(paths, true),
        "expired parent did not cancel its claim or authorized silent apply");
      StartPendingHandoff(original, paths, 1, process, PendingHandoffMode::automaticSilent);
      Require(WaitForSingleObject(process.childPermit->get(), 0) == WAIT_OBJECT_0, "silent helper did not receive permit");
      sd::Handle exited(CreateEventW(nullptr, TRUE, FALSE, nullptr));
      Require(exited.valid(), "synthetic child wait object");
      process.syntheticChild = exited.get();
      Reject([&] { StartPendingHandoff(original, paths, 1, process, PendingHandoffMode::automaticSilent, [&] {
        Require(SetEvent(exited.get()) != FALSE, "complete synthetic child during permit validation");
      }); }, "HANDOFF_FAILED");
      Require(WaitForSingleObject(process.childPermit->get(), 0) == WAIT_TIMEOUT && original.Owns(paths, true),
        "completed child received a permit or released the owner's original lease");
      Require(ResetEvent(exited.get()) != FALSE, "reset synthetic child exit");
      process.completeOnPermit = true;
      StartPendingHandoff(original, paths, 1, process, PendingHandoffMode::automaticSilent);
      Require(WaitForSingleObject(exited.get(), 0) == WAIT_OBJECT_0 &&
        WaitForSingleObject(process.childPermit->get(), 0) == WAIT_OBJECT_0 && original.Owns(paths, true),
        "helper exit after permit returned authority to the parent");
    }
    // Broadly shared files and attribute-only handles cannot pose as owner locks.
    sd::SecureDirectory(paths.data);
    const auto loose = paths.data / L"loose.lock";
    for (DWORD sharing = 1; sharing <= 7; ++sharing) {
      sd::Handle shared(CreateFileW(sd::ExtendedPath(loose).c_str(), GENERIC_READ | GENERIC_WRITE | WRITE_DAC,
        sharing, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr));
      Require(shared.valid(), "shared fixture"); Reject([&] { ValidateLeaseHandle(shared.get(), loose); });
    }
    {
      sd::Handle attributes(CreateFileW(sd::ExtendedPath(loose).c_str(), FILE_READ_ATTRIBUTES, 0, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
      Require(attributes.valid(), "attribute fixture"); Reject([&] { ValidateLeaseHandle(attributes.get(), loose); });
    }
    {
      Lease onlyMaintenance(paths, false);
      sd::Handle sharedOwner(CreateFileW(sd::ExtendedPath(paths.data / L"owner.lock").c_str(),
        GENERIC_READ | GENERIC_WRITE | WRITE_DAC, FILE_SHARE_READ | FILE_SHARE_DELETE,
        nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr));
      sd::Handle ready(CreateEventW(nullptr, TRUE, FALSE, nullptr)), permit(CreateEventW(nullptr, TRUE, FALSE, nullptr));
      Require(sharedOwner.valid() && ready.valid(), "partial sharing fixture");
      Reject([&] { AcceptTransfer(paths, {Copy(onlyMaintenance.maintenance()), Copy(sharedOwner.get()),
        Copy(GetCurrentProcess()), Copy(ready.get()), ReadPermit(permit.get())}, [](HANDLE, const Paths&) {}); });
      Require(WaitForSingleObject(ready.get(), 0) == WAIT_TIMEOUT && onlyMaintenance.Owns(paths, false),
        "partial sharing acknowledged or dropped parent lease");
    }
    {
      const UpdateSession original{4, 701};
      auto session = std::optional<UpdateSession>{original};
      std::optional<UpdateSession> admitted;
      const auto sameSession = [&] { return admitted && session == admitted; };
      bool prompted = false;
      const auto showWarning = [&](const auto&) { prompted = true; return false; };
      Require(!RunOpeningPrompt(sameSession, showWarning) && !prompted,
        "helper prompted before the parent admitted transfer");
      admitted = original;
      session = UpdateSession{4, 702};
      Require(!RunOpeningPrompt(sameSession, showWarning) && !prompted,
        "helper warning crossed the original logon");
      session = original;
      Require(!RunOpeningPrompt(sameSession, showWarning) && prompted, "active terminal warning was not delivered");
      auto lease = std::make_unique<Lease>(paths, true, 0);
      bool reopened = false;
      if (RunOpeningPrompt(sameSession, [&](const std::function<bool()>& allowed) {
            Require(allowed() && lease->Owns(paths, true), "lost owner before the retry prompt");
            session.reset();
            Require(!allowed(), "open prompt missed loss of the active logon");
            session = original;
            Require(!allowed(), "reconnect revived a cancelled retry");
            return true;
          })) reopened = true;
      lease.reset();
      Lease nextOwner(paths, true, 0);
      Require(!reopened && nextOwner.Owns(paths, true), "lost session retried opening or retained both locks");
      Require(RunOpeningPrompt(sameSession, [](const auto& allowed) { return allowed(); }), "active retry was rejected");
      Require(!RunOpeningPrompt(sameSession, [&](const auto&) { session = UpdateSession{4, 702}; return true; }),
        "retry was accepted after logon changed at the button");
    }
    std::filesystem::remove_all(root); root.clear(); std::cout << "maintenance handoff unit checks passed\n"; return 0;
  } catch (const std::exception& error) { std::cerr << error.what() << '\n'; if (!root.empty()) std::filesystem::remove_all(root); return 1; }
}
