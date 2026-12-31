#pragma once

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include "../../native/include/files_port.h"

constexpr UINT kFilesReady = WM_APP + 47;

class FilesChannel {
 public:
  FilesChannel(HWND window, flutter::BinaryMessenger* messenger, std::string epoch,
               std::function<bool()> admitted);
  ~FilesChannel();
  void Stop();
  void Drain();

 private:
  using Value = flutter::EncodableValue;
  using Result = flutter::MethodResult<Value>;
  void Handle(const flutter::MethodCall<Value>& call, std::unique_ptr<Result> result);

  HWND window_;
  std::function<bool()> admitted_;
  sd::files::Port port_;
  flutter::MethodChannel<Value> channel_;
  std::unique_ptr<Result> pending_;
};
