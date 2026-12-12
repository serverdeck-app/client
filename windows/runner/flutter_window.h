#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "win32_window.h"
#include "platform_channel.h"
#include "../../native/include/runtime_owners.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  FlutterWindow(const flutter::DartProject& project, const ServerDeckHostArgsV1& args,
                ServerDeckVisibleResume* visibleResume, const char* automaticSkip);
  virtual ~FlutterWindow();
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV1& target) const;
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV2& target) const;
  bool ExportUpdateTarget(ServerDeckHostUpdateTargetV3& target) const;

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;
  ServerDeckHostArgsV1 args_;
  ServerDeckVisibleResume* visibleResume_;
  const char* automaticSkip_;

  sd::RuntimeOwners<flutter::FlutterViewController, PlatformChannel> runtime_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
