#pragma once
#include <stdint.h>
#include <windows.h>

enum ServerDeckHostLaunchV1 : uint32_t {
  SD_HOST_OPEN_WINDOW = 0,
  SD_HOST_RESUME_TRAY = 1,
};

// Borrowed strings and handles remain valid for the complete RunMain call.
// No allocation, STL object or exception crosses this ABI.
typedef struct ServerDeckHostArgsV1 {
  uint32_t structSize;
  uint32_t abiVersion;
  const wchar_t* runtimeDirectory;
  const wchar_t* dataRoot;
  const wchar_t* exePath;
  const wchar_t* ownerEpoch;
  HANDLE singletonMutex;
  HANDLE activationPipe;
  uint32_t launchMode;
} ServerDeckHostArgsV1;

typedef int(WINAPI* ServerDeckRunMainV1Fn)(const ServerDeckHostArgsV1*);
typedef int(WINAPI* ServerDeckRunResumeV1Fn)(const ServerDeckHostArgsV1*, HANDLE);
// Caller-owned output. Only a completed update restart may return a target.
typedef struct ServerDeckHostUpdateTargetV1 {
  char version[33];
  char preparedId[37];
} ServerDeckHostUpdateTargetV1;
typedef int(WINAPI* ServerDeckRunOwnerV1Fn)(const ServerDeckHostArgsV1*, HANDLE, ServerDeckHostUpdateTargetV1*);
typedef struct ServerDeckHostUpdateTargetV2 {
  ServerDeckHostUpdateTargetV1 selection;
  // Canonical automatic consent, empty for an explicit restart with manual consent.
  char automaticConsent[8193];
} ServerDeckHostUpdateTargetV2;
typedef int(WINAPI* ServerDeckRunOwnerV2Fn)(const ServerDeckHostArgsV1*, HANDLE, ServerDeckHostUpdateTargetV2*);
enum ServerDeckHostRestartV3 : uint32_t {
  SD_HOST_RESTART_EXPLICIT = 0,
  SD_HOST_RESTART_AUTOMATIC_TRAY = 1,
  SD_HOST_RESTART_REOPEN = 2,
};
typedef struct ServerDeckHostUpdateTargetV3 {
  ServerDeckHostUpdateTargetV2 target;
  uint32_t intent;
} ServerDeckHostUpdateTargetV3;
// The borrowed skip is null for normal admission, empty to suppress every
// automatic restart, or the canonical consent to suppress for this invocation.
typedef int(WINAPI* ServerDeckRunOwnerV3Fn)(const ServerDeckHostArgsV1*, HANDLE, const char*, ServerDeckHostUpdateTargetV3*);
inline bool ServerDeckAcknowledgeResumeV1(HANDLE ready, bool surfaceReady) {
  return ready && surfaceReady && SetEvent(ready) != FALSE;
}
// Borrowed event. The child can signal it, but only the parent's handle can wait on it.
class ServerDeckVisibleResume {
 public:
  explicit ServerDeckVisibleResume(HANDLE ready) : ready_(ready) {}
  void Observe(bool presented) {
    if (ServerDeckAcknowledgeResumeV1(ready_, presented)) ready_ = nullptr;
  }
  bool pending() const { return ready_ != nullptr; }
 private:
  HANDLE ready_;
};

enum ServerDeckHostResultV1 {
  SD_HOST_OK = 0,
  SD_HOST_INVALID_ARGS = 2,
  SD_HOST_COM_FAILED = 3,
  SD_HOST_WINDOW_FAILED = 4,
  SD_HOST_MESSAGE_LOOP_FAILED = 5,
  SD_HOST_INITIALIZATION_FAILED = 6,
  SD_HOST_RUNTIME_FAILED = 7,
  SD_HOST_UPDATE_RESTART = 8
};

enum class ServerDeckHostDisposition { clean, startupFailure, runtimeFailure, updateRestart };
inline ServerDeckHostDisposition ServerDeckClassifyHostResultV1(int result) {
  switch (result) {
    case SD_HOST_UPDATE_RESTART: return ServerDeckHostDisposition::updateRestart;
    case SD_HOST_OK: return ServerDeckHostDisposition::clean;
    case SD_HOST_INVALID_ARGS: case SD_HOST_COM_FAILED:
    case SD_HOST_WINDOW_FAILED: case SD_HOST_INITIALIZATION_FAILED:
      return ServerDeckHostDisposition::startupFailure;
    default: return ServerDeckHostDisposition::runtimeFailure;
  }
}
inline int ServerDeckReportVisibleHostResult(int result, const ServerDeckVisibleResume& resume) {
  if (resume.pending() && ServerDeckClassifyHostResultV1(result) == ServerDeckHostDisposition::runtimeFailure)
    return SD_HOST_INITIALIZATION_FAILED;
  return result;
}

// An explicit pump quit leaves the native window alive until scope teardown.
// Disable its normal WM_DESTROY quit before destruction so native retry UI can
// run on this thread without inheriting a second WM_QUIT.
template<class Window>
int ServerDeckFinishHostPumpV1(int status, WPARAM quitCode, Window& window) {
  if (status == -1) return SD_HOST_MESSAGE_LOOP_FAILED;
  if (quitCode == SD_HOST_UPDATE_RESTART) {
    window.SetQuitOnClose(false);
    return SD_HOST_UPDATE_RESTART;
  }
  return SD_HOST_OK;
}

#ifdef SERVERDECK_HOST_EXPORTS
extern "C" __declspec(dllexport) int WINAPI
ServerDeckRunMainV1(const ServerDeckHostArgsV1* args);
extern "C" __declspec(dllexport) int WINAPI
ServerDeckRunResumeV1(const ServerDeckHostArgsV1* args, HANDLE ready);
extern "C" __declspec(dllexport) int WINAPI
ServerDeckRunOwnerV1(const ServerDeckHostArgsV1* args, HANDLE ready, ServerDeckHostUpdateTargetV1* update);
extern "C" __declspec(dllexport) int WINAPI
ServerDeckRunOwnerV2(const ServerDeckHostArgsV1* args, HANDLE ready, ServerDeckHostUpdateTargetV2* update);
extern "C" __declspec(dllexport) int WINAPI
ServerDeckRunOwnerV3(const ServerDeckHostArgsV1* args, HANDLE ready, const char* automaticSkip, ServerDeckHostUpdateTargetV3* update);
#endif
