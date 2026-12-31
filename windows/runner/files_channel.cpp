#include "files_channel.h"

#include <shobjidl.h>
#include <wrl/client.h>

namespace {
using namespace sd::files;
using V = flutter::EncodableValue;
using Map = flutter::EncodableMap;

struct Arguments {
  const Map& values;
  size_t Size() const { return values.size(); }
  const V& Field(const char* key) const {
    const auto it = values.find(V(key));
    Require(it != values.end());
    return it->second;
  }
  std::string Text(const char* key) const {
    const auto* value = std::get_if<std::string>(&Field(key));
    Require(value != nullptr);
    return *value;
  }
  int64_t Int(const char* key) const {
    const auto& value = Field(key);
    if (const auto* n = std::get_if<int32_t>(&value)) return *n;
    const auto* n = std::get_if<int64_t>(&value);
    Require(n != nullptr);
    return *n;
  }
  std::pair<const uint8_t*, size_t> Bytes() const {
    const auto* bytes = std::get_if<std::vector<uint8_t>>(&Field("bytes"));
    Require(bytes != nullptr);
    return {bytes->data(), bytes->size()};
  }
};

// IFileDialog has a nested modal pump. Run it on the ticket's STA so Flutter
// can continue accepting cancellation, timer and lifecycle events. Close the
// dialog only on its own apartment, without sharing a COM pointer with Flutter.
class DialogWatch {
 public:
  DialogWatch(IFileDialog* dialog, const std::atomic<bool>& stopped)
      : dialog_(dialog), stopped_(stopped), timer_(SetTimer(nullptr, 0, 100, &Poll)) {
    Require(timer_ != 0, "LOCAL_IO");
    current_ = this;
  }
  ~DialogWatch() {
    current_ = nullptr;
    KillTimer(nullptr, timer_);
  }

 private:
  static void CALLBACK Poll(HWND, UINT, UINT_PTR id, DWORD) {
    auto* watch = current_;
    if (watch && watch->timer_ == id && watch->stopped_)
      watch->dialog_->Close(HRESULT_FROM_WIN32(ERROR_CANCELLED));
  }
  static thread_local DialogWatch* current_;
  IFileDialog* dialog_;
  const std::atomic<bool>& stopped_;
  UINT_PTR timer_;
};
thread_local DialogWatch* DialogWatch::current_ = nullptr;

Path Pick(HWND window, bool upload, const std::atomic<bool>& stopped) {
  Require(SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)), "LOCAL_IO");
  struct Apartment { ~Apartment() { CoUninitialize(); } } apartment;
  Microsoft::WRL::ComPtr<IFileDialog> dialog;
  Require(SUCCEEDED(CoCreateInstance(upload ? CLSID_FileOpenDialog : CLSID_FileSaveDialog,
          nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog))), "LOCAL_IO");
  DWORD flags = 0;
  Require(SUCCEEDED(dialog->GetOptions(&flags)), "LOCAL_IO");
  flags |= FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_DONTADDTORECENT |
           FOS_NODEREFERENCELINKS | FOS_NOCHANGEDIR | FOS_NOTESTFILECREATE;
  flags &= ~(FOS_ALLOWMULTISELECT | FOS_OVERWRITEPROMPT);
  if (upload) flags |= FOS_FILEMUSTEXIST;
  Require(SUCCEEDED(dialog->SetOptions(flags)), "LOCAL_IO");
  if (!upload) Require(SUCCEEDED(dialog->SetFileName(L"download.bin")), "LOCAL_IO");
  DialogWatch watch(dialog.Get(), stopped);
  Require(!stopped, "STALE");
  const auto status = dialog->Show(window);
  if (status == HRESULT_FROM_WIN32(ERROR_CANCELLED)) return {};
  Require(!stopped, "STALE");
  Microsoft::WRL::ComPtr<IShellItem> item;
  PWSTR name = nullptr;
  Require(SUCCEEDED(status) && SUCCEEDED(dialog->GetResult(&item)) &&
          SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &name)) && name, "LOCAL_IO");
  std::unique_ptr<WCHAR, decltype(&CoTaskMemFree)> release(name, CoTaskMemFree);
  return name;
}
}  // namespace

FilesChannel::FilesChannel(HWND window, flutter::BinaryMessenger* messenger, std::string epoch,
                           std::function<bool()> admitted)
    : window_(window), admitted_(std::move(admitted)), port_(std::move(epoch)),
      channel_(messenger, "serverdeck/files.v1", &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    Handle(call, std::move(result));
  });
}

FilesChannel::~FilesChannel() {
  channel_.SetMethodCallHandler(nullptr);
  Stop();
}

void FilesChannel::Stop() {
  port_.Stop();
  if (pending_) {
    auto result = std::move(pending_);
    result->Error("STALE");
  }
}

void FilesChannel::Handle(const flutter::MethodCall<Value>& call, std::unique_ptr<Result> result) {
  using namespace sd::files;
  try {
    const auto* map = call.arguments() ? std::get_if<Map>(call.arguments()) : nullptr;
    Require(map != nullptr);
    auto request = Decode(call.method_name(), Arguments{*map});
    if (request.method == Method::cancel) {
      port_.Cancel(request);
      result->Success(V(true));
      return;
    }
    Require(admitted_(), "SHUTTING_DOWN");
    if (request.method == Method::pick) {
      Require(window_ != nullptr, "LOCAL_IO");
      port_.Begin(request);
      port_.Selected([window = window_, upload = request.upload](const auto& stopped) {
        return Pick(window, upload, stopped);
      }, [window = window_] { PostMessageW(window, kFilesReady, 0, 0); });
    } else {
      port_.Submit(std::move(request));
    }
    pending_ = std::move(result);
  } catch (Failure failure) {
    result->Error(failure.code);
  } catch (...) {
    result->Error("LOCAL_IO");
  }
}

void FilesChannel::Drain() {
  auto reply = port_.Take();
  if (!reply || !pending_) return;
  auto result = std::move(pending_);
  if (reply->error) return result->Error(reply->error);
  switch (reply->method) {
    case Method::pick:
      if (reply->token.empty()) return result->Success();
      return result->Success(V(Map{{V("token"), V(reply->token)}, {V("name"), V(reply->name)},
                                   {V("size"), reply->size < 0 ? V() : V(reply->size)}}));
    case Method::verify:
      return result->Success(V(Map{{V("size"), V(reply->size)}}));
    case Method::read: {
      if (reply->bytes.empty()) return result->Success();
      V data(std::move(reply->bytes));
      result->Success(data);
      auto& bytes = std::get<std::vector<uint8_t>>(data);
      SecureZeroMemory(bytes.data(), bytes.size());
      return;
    }
    case Method::write: return result->Success(V(reply->size));
    case Method::finish: return result->Success(V(true));
    default: return result->Error("INVALID_RESPONSE");
  }
}
