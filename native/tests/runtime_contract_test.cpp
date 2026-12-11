#include "serverdeck_host.h"
#include "runtime_text.h"
#include "update_restart.h"
#include <string_view>
#include <cstddef>
#include <type_traits>

static_assert(std::is_standard_layout_v<ServerDeckHostArgsV1>);
static_assert(std::is_trivial_v<ServerDeckHostArgsV1>);
static_assert(sizeof(ServerDeckHostArgsV1) == 64);
static_assert(offsetof(ServerDeckHostArgsV1, runtimeDirectory) == 8);
static_assert(offsetof(ServerDeckHostArgsV1, launchMode) == 56);
static_assert(sizeof(ServerDeckHostUpdateTargetV1) == 70);
static_assert(std::is_trivial_v<ServerDeckHostUpdateTargetV1>);
static_assert(sizeof(ServerDeckHostUpdateTargetV2) == 8263);
static_assert(std::is_trivial_v<ServerDeckHostUpdateTargetV2>);
static_assert(sizeof(ServerDeckHostUpdateTargetV3) == 8268);
static_assert(std::is_trivial_v<ServerDeckHostUpdateTargetV3>);
static_assert(std::wstring_view(sd::kTrayOpen) == L"\u041e\u0442\u043a\u0440\u044b\u0442\u044c",
              "Native tray text must retain its Unicode code points");
static_assert(std::wstring_view(sd::kTrayExit) == L"\u0412\u044b\u0445\u043e\u0434",
              "Native tray text must not depend on the build user's code page");

namespace {
int WINAPI StartupFailure(const ServerDeckHostArgsV1*) { return SD_HOST_WINDOW_FAILED; }
int WINAPI RuntimeFailure(const ServerDeckHostArgsV1*) { return SD_HOST_MESSAGE_LOOP_FAILED; }
}
struct SyntheticWindow {
  bool quitOnClose = true;
  void SetQuitOnClose(bool value) { quitOnClose = value; }
  ~SyntheticWindow() { if (quitOnClose) PostQuitMessage(0); }
};
int main() {
  ServerDeckHostArgsV1 args{};
  const ServerDeckRunMainV1Fn failingHost = StartupFailure;
  if (ServerDeckClassifyHostResultV1(failingHost(&args)) !=
      ServerDeckHostDisposition::startupFailure) return 1;
  if (ServerDeckClassifyHostResultV1(RuntimeFailure(&args)) !=
      ServerDeckHostDisposition::runtimeFailure) return 2;
  if (ServerDeckClassifyHostResultV1(999) != ServerDeckHostDisposition::runtimeFailure) return 3;
  if (ServerDeckClassifyHostResultV1(SD_HOST_OK) != ServerDeckHostDisposition::clean) return 4;
  if (ServerDeckClassifyHostResultV1(SD_HOST_UPDATE_RESTART) != ServerDeckHostDisposition::updateRestart) return 5;
  sd::updates::RestartIntent restart; int authorizations = 0;
  const auto authorize = [&](std::string&) { ++authorizations; return true; };
  if (restart.Request("0.2.0", "prepared", false, authorize) || authorizations || restart.requested()) return 6;
  if (restart.Request("0.2.0", "prepared", true, [](std::string&) { return false; }) || restart.requested()) return 7;
  if (!restart.Request("0.2.0", "prepared", true, authorize) || !restart.requested() || authorizations != 1) return 8;
  if (!restart.Request("0.2.0", "prepared", false, authorize) || authorizations != 1 || restart.Request("0.3.0", "prepared", false, authorize)) return 9;
  for (const auto* cancellation : {"trayExit", "osSessionEnding"}) {
    (void)cancellation;
    restart.Cancel(); restart.Cancel();
    if (restart.requested() || restart.Request("0.2.0", "prepared", false, authorize)) return 10;
    if (!restart.Request("0.2.0", "prepared", true, authorize)) return 11;
  }
  ServerDeckHostUpdateTargetV1 target{};
  restart.Cancel();
  const std::string prepared = "20000000-0000-4000-8000-000000000001";
  if (!restart.Request("0.2.0", prepared, true, authorize) || !restart.Export(target) ||
      std::string_view(target.version) != "0.2.0" || target.preparedId != prepared) return 18;
  restart.Cancel();
  if (restart.Export(target) || target.version[0] || target.preparedId[0]) return 19;
  ServerDeckHostUpdateTargetV2 automatic{};
  if (!restart.Request("0.2.0", prepared, true, [](std::string& consent) { consent = "synthetic consent"; return true; }) ||
      restart.Export(target) || !restart.Export(automatic) || automatic.selection.preparedId != prepared ||
      std::string_view(automatic.automaticConsent) != "synthetic consent") return 20;
  restart.Cancel();
  if (restart.Export(automatic) || automatic.automaticConsent[0]) return 21;
  sd::updates::TrayRestartIntent tray;
  ServerDeckHostUpdateTargetV3 trayTarget{};
  const auto reserve = [&] { return tray.Reserve("0.2.0", prepared, "synthetic consent"); };
  if (!reserve() || tray.Export(trayTarget) || tray.Open() || tray.Begin() || tray.pending()) return 24;
  if (!reserve() || !tray.Begin() || !tray.Open() || tray.Export(trayTarget)) return 25;
  tray.CloseActivation();
  if (tray.Open() || !tray.Export(trayTarget) || trayTarget.intent != SD_HOST_RESTART_REOPEN ||
      trayTarget.target.selection.preparedId != prepared) return 26;
  tray.Cancel();
  if (!reserve() || !tray.Begin()) return 27;
  tray.CloseActivation();
  if (tray.Open() || !tray.Export(trayTarget) || trayTarget.intent != SD_HOST_RESTART_AUTOMATIC_TRAY) return 28;
  tray.Cancel();
  if (tray.Export(trayTarget) || trayTarget.target.selection.preparedId[0]) return 29;
  // Exercise the real thread queue with a synthetic native window teardown;
  // no product, engine, visible window, modal dialog or process is launched.
  {
    SyntheticWindow window;
    PostQuitMessage(SD_HOST_UPDATE_RESTART); MSG message{};
    const auto status = GetMessageW(&message, nullptr, 0, 0);
    if (status != 0 || ServerDeckFinishHostPumpV1(status, message.wParam, window) != SD_HOST_UPDATE_RESTART) return 12;
  }
  MSG remaining{};
  if (PeekMessageW(&remaining, nullptr, WM_QUIT, WM_QUIT, PM_REMOVE)) return 13;
  {
    SyntheticWindow ordinary;
    if (ServerDeckFinishHostPumpV1(-1, SD_HOST_UPDATE_RESTART, ordinary) != SD_HOST_MESSAGE_LOOP_FAILED || !ordinary.quitOnClose) return 14;
  }
  if (!PeekMessageW(&remaining, nullptr, WM_QUIT, WM_QUIT, PM_REMOVE) || remaining.wParam != 0) return 15;
  const auto ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!ready) return 16;
  const bool deferred = !ServerDeckAcknowledgeResumeV1(ready, false) && WaitForSingleObject(ready, 0) == WAIT_TIMEOUT;
  const bool accepted = ServerDeckAcknowledgeResumeV1(ready, true) && WaitForSingleObject(ready, 0) == WAIT_OBJECT_0;
  ResetEvent(ready);
  ServerDeckVisibleResume visible(ready), ordinary(nullptr);
  if (ServerDeckReportVisibleHostResult(SD_HOST_MESSAGE_LOOP_FAILED, visible) != SD_HOST_INITIALIZATION_FAILED ||
      ServerDeckReportVisibleHostResult(SD_HOST_MESSAGE_LOOP_FAILED, ordinary) != SD_HOST_MESSAGE_LOOP_FAILED ||
      WaitForSingleObject(ready, 0) != WAIT_TIMEOUT) { CloseHandle(ready); return 22; }
  visible.Observe(true);
  if (ServerDeckReportVisibleHostResult(SD_HOST_MESSAGE_LOOP_FAILED, visible) != SD_HOST_MESSAGE_LOOP_FAILED ||
      WaitForSingleObject(ready, 0) != WAIT_OBJECT_0) { CloseHandle(ready); return 23; }
  CloseHandle(ready);
  if (!deferred || !accepted) return 17;
  return 0;
}
