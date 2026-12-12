#define SERVERDECK_HOST_EXPORTS
#include "../../native/include/serverdeck_host.h"
#include <flutter/dart_project.h>
#include <filesystem>
#include "flutter_window.h"
#include "../../native/include/security.h"

namespace {
template<class UpdateTarget>
int RunHost(const ServerDeckHostArgsV1* args, HANDLE ready, UpdateTarget* update, const char* automaticSkip = nullptr) {
  if (!args || args->structSize != sizeof(ServerDeckHostArgsV1) ||
      args->abiVersion != 1 || (args->launchMode != SD_HOST_OPEN_WINDOW && args->launchMode != SD_HOST_RESUME_TRAY) ||
      !args->runtimeDirectory || !args->dataRoot || !args->exePath ||
      !args->ownerEpoch) return 2;
  const HRESULT com = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  if (FAILED(com)) return 3;
  int result = 0;
  bool pumping = false;
  const bool resumeTray = args->launchMode == SD_HOST_RESUME_TRAY;
  ServerDeckVisibleResume visibleResume(resumeTray ? nullptr : ready);
  try {
    flutter::DartProject project(
        (std::filesystem::path(args->runtimeDirectory) / L"data").wstring());
    project.set_dart_entrypoint_arguments({sd::Utf8(args->ownerEpoch)});
    FlutterWindow window(project, *args, &visibleResume, automaticSkip);
    if (!window.Create(L"ServerDeck", {10, 10}, {1280, 720})) {
      result = 4;
    } else if (ready && resumeTray && !ServerDeckAcknowledgeResumeV1(ready, true)) {
      result = SD_HOST_INITIALIZATION_FAILED;
    } else {
      window.SetQuitOnClose(true);
      // After beginning to process engine/platform callbacks, failure must not
      // authorize bootstrap to start another engine in this process.
      pumping = true;
      MSG message{};
      BOOL status;
      while ((status = GetMessageW(&message, nullptr, 0, 0)) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
      }
      result = ServerDeckFinishHostPumpV1(status, message.wParam, window);
      if (result == SD_HOST_UPDATE_RESTART && update && !window.ExportUpdateTarget(*update))
        result = SD_HOST_RUNTIME_FAILED;
    }
  } catch (...) { result = pumping ? SD_HOST_RUNTIME_FAILED : SD_HOST_INITIALIZATION_FAILED; }
  CoUninitialize();
  return ServerDeckReportVisibleHostResult(result, visibleResume);
}
}

int WINAPI ServerDeckRunMainV1(const ServerDeckHostArgsV1* args) {
  return RunHost<ServerDeckHostUpdateTargetV1>(args, nullptr, nullptr);
}
int WINAPI ServerDeckRunResumeV1(const ServerDeckHostArgsV1* args, HANDLE ready) {
  if (!ready) return SD_HOST_INVALID_ARGS;
  return RunHost<ServerDeckHostUpdateTargetV1>(args, ready, nullptr);
}
int WINAPI ServerDeckRunOwnerV2(const ServerDeckHostArgsV1* args, HANDLE ready, ServerDeckHostUpdateTargetV2* update) {
  if (!update) return SD_HOST_INVALID_ARGS;
  *update = {};
  return RunHost(args, ready, update);
}
int WINAPI ServerDeckRunOwnerV3(const ServerDeckHostArgsV1* args, HANDLE ready, const char* automaticSkip, ServerDeckHostUpdateTargetV3* update) {
  if (!update) return SD_HOST_INVALID_ARGS;
  *update = {};
  return RunHost(args, ready, update, automaticSkip);
}
int WINAPI ServerDeckRunOwnerV1(const ServerDeckHostArgsV1* args, HANDLE ready, ServerDeckHostUpdateTargetV1* update) {
  if (!update) return SD_HOST_INVALID_ARGS;
  *update = {};
  return RunHost(args, ready, update);
}
