#pragma once
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <atomic>
#include <deque>
#include <thread>
#include <functional>
#include "../../native/include/serverdeck_host.h"
#include "../../native/include/instance.h"
#include "../../native/include/security.h"
#include "../../native/include/mcp_pipe.h"
#include <shellapi.h>
#include "update_runtime.h"
#include "../../native/include/update_restart.h"

class CatalogImportJob;
class FilesChannel;
struct PlatformChannelHooks {
  std::function<HANDLE()> createEvent = [] { return CreateEventW(nullptr, TRUE, FALSE, nullptr); };
  std::function<std::thread(std::function<void()>)> startWorker =
    [](std::function<void()> work) { return std::thread(std::move(work)); };
  // Empty registration override means use the real host resource/shell path.
  std::function<bool(HWND)> createTray;
  std::function<UINT(HWND)> selectTrayCommand;
  std::function<bool(HWND)> isTrayAvailable = [](HWND window) {
    NOTIFYICONDATAW icon{};
    icon.cbSize = sizeof(icon); icon.hWnd = window; icon.uID = 1;
    // Flags zero: probe the registered identity without changing its fields.
    return Shell_NotifyIconW(NIM_MODIFY, &icon) != FALSE;
  };
  std::function<UINT_PTR(HWND, UINT_PTR, UINT)> startTrayMonitor =
    [](HWND window, UINT_PTR id, UINT interval) { return SetTimer(window, id, interval, nullptr); };
  std::function<void(HWND, UINT_PTR)> stopTrayMonitor =
    [](HWND window, UINT_PTR id) { KillTimer(window, id); };
  std::function<void()> focusRestoredChild;
  std::function<void(HWND)> restoreWindow = [](HWND window) {
    ShowWindow(window, SW_RESTORE);
    SetForegroundWindow(window);
  };
  std::function<bool(HWND)> isWindowPresented = [](HWND window) {
    return IsWindowVisible(window) != FALSE && !IsIconic(window);
  };
  std::function<DWORD(HANDLE, HANDLE, DWORD)> waitForActivation = [](HANDLE stop, HANDLE complete, DWORD timeout) {
    const HANDLE handles[]{stop, complete};
    return WaitForMultipleObjects(2, handles, FALSE, timeout);
  };
  std::function<std::unique_ptr<UpdateRuntime>()> createUpdates;
  std::function<bool(const std::string&, const std::string&, std::string&)> acceptUpdateRestart;
  std::function<std::optional<sd::updates::PendingConsent>(
    const std::string&, const std::string&, int64_t)> reserveAutomaticRestart;
  std::function<bool()> unambiguousUpdateSession;
};
flutter::EncodableMap EncodeUpdateSnapshot(const sd::updates::Snapshot& snapshot);

constexpr UINT kTrayCallback = WM_APP + 41;
constexpr UINT kActivationMessage = WM_APP + 42;
constexpr UINT kMcpMessage = WM_APP + 45;
constexpr UINT_PTR kTrayMonitorTimer = 0x53445452;
constexpr UINT kTrayMonitorIntervalMs = 500;

class PlatformChannel {
 public:
  PlatformChannel(HWND window, flutter::BinaryMessenger* messenger,
                  const ServerDeckHostArgsV1& args, PlatformChannelHooks hooks = {}, ServerDeckVisibleResume* visibleResume = nullptr,
                  const char* automaticSkip = nullptr);
  ~PlatformChannel();
  bool OnMessage(UINT message, WPARAM wparam, LPARAM lparam, LRESULT* result);
  bool ShouldShowFirstFrame() const { return !hidden_ && !IsIconic(window_); }
  bool ObserveFirstFrame();
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV1& target) const { return restart_.Export(target); }
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV2& target) const { return restart_.Export(target); }
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV3& target) const {
    if (trayRestart_.finished()) return trayRestart_.Export(target);
    target = {};
    return restart_.Export(target.target);
  }
  bool CanActivate(uint32_t version) const {
    return version == sd::kActivationVersion || (version == sd::kReadyActivationVersion && visibleFrame_.load());
  }
  WPARAM BeginActivationDispatch();
  void EndActivationDispatch();
  bool WaitActivationDispatch(WPARAM dispatch);
  uint32_t ActivationStatusAfterDispatch(uint32_t version, WPARAM dispatch) const;
 private:
  void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void Emit(const std::string& type);
  bool Tray(bool restoreOnFailure = true);
  bool CheckTray();
  void StopTrayMonitor();
  enum class RestoreReason { system, opening, shutdownFailure };
  bool Restore(RestoreReason reason = RestoreReason::system);
  bool HasUnambiguousUpdateSession() const;
  bool CheckAutomaticSession();
  bool CanObserveAutomaticSession() const;
  void ObserveAutomaticSession();
  bool ObservePresentedFrame();
  void CloseActivation();
  void CancelCatalogImport();
  void ServeActivation();
  flutter::EncodableMap Snapshot() const;
  sd::updates::UpdateService& Updates();
  HWND window_;
  ServerDeckHostArgsV1 args_;
  PlatformChannelHooks hooks_;
  ServerDeckVisibleResume* visibleResume_;
  const char* automaticSkip_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::deque<flutter::EncodableMap> pending_;
  uint64_t seq_ = 0;
  UINT taskbarCreated_;
  UINT_PTR trayMonitor_ = 0;
  bool ready_ = false, tray_ = false, hidden_ = false, osEnding_ = false;
  bool firstFrameRendered_ = false;
  bool exitRequested_ = false, activationClosed_ = false;
  bool sessionNotifications_ = false;
  std::optional<bool> automaticSession_;
  uint64_t updateSessionRevision_ = 0;
  ULONGLONG nextSessionProbe_ = 0;
  sd::updates::RestartIntent restart_;
  sd::updates::TrayRestartIntent trayRestart_;
  std::atomic<bool> stopping_{false};
  std::atomic<bool> visibleFrame_{false};
  std::atomic<bool> activationPresented_{false};
  WPARAM nextActivation_ = 0;
  std::atomic<WPARAM> pendingActivation_{0}, completedActivation_{0};
  std::atomic<uint32_t> activationStatus_{1};
  std::atomic<uint32_t> completedActivationStatus_{2};
  sd::Handle stopEvent_;
  sd::Handle activationAckEvent_;
  sd::Handle activationIoEvent_;
  std::thread activationThread_;
  std::unique_ptr<sd::mcp::Broker> mcp_;
  std::unique_ptr<CatalogImportJob> catalogImport_;
  std::unique_ptr<FilesChannel> files_;
  bool updatesStopped_ = false;
  std::unique_ptr<UpdateRuntime> updates_;
};
