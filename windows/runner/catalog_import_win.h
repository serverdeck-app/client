#pragma once

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shobjidl.h>
#include <wrl/client.h>
#include <algorithm>
#include <atomic>
#include <memory>
#include <thread>
#include "../../native/include/catalog_import.h"
#include "../../native/include/security.h"

constexpr UINT kCatalogImportReady = WM_APP + 46;

// Exactly one owner-side operation. The picker never sends its path to Dart.
// A worker may post a readiness signal but never invokes a Flutter callback.
class CatalogImportJob {
  using V = flutter::EncodableValue;
  using Result = flutter::MethodResult<V>;
  using Failure = sd::catalog::Failure;
  using FilePurpose = sd::catalog::FilePurpose;
  using Key = std::unique_ptr<std::remove_pointer_t<HKEY>, decltype(&RegCloseKey)>;

 public:
  CatalogImportJob(std::string request, FilePurpose purpose)
      : request_(std::move(request)), purpose_(purpose) {}
  ~CatalogImportJob() {
    Stop();
    if (worker_.joinable()) worker_.join();
    if (auto* bytes = std::get_if<std::vector<uint8_t>>(&value_)) {
      SecureZeroMemory(bytes->data(), bytes->size());
    }
  }
  bool Matches(const std::string& id, FilePurpose purpose) const {
    return id == request_ && purpose == purpose_;
  }
  bool Ready() const { return ready_.load(); }
  bool Picking() const { return picker_ != nullptr; }
  bool Running() const { return worker_.joinable(); }

  bool Pick(HWND window) {
    using Microsoft::WRL::ComPtr;
    ComPtr<IFileOpenDialog> dialog;
    DWORD options = 0;
    if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog))) ||
        FAILED(dialog->GetOptions(&options)) ||
        FAILED(dialog->SetOptions(options | FOS_FILEMUSTEXIST | FOS_PATHMUSTEXIST |
            FOS_FORCEFILESYSTEM | FOS_DONTADDTORECENT | FOS_NODEREFERENCELINKS)) ||
        FAILED(dialog->SetTitle(purpose_ == FilePurpose::privateKey ?
            L"Выберите приватный ключ SSH" : L"Выберите файл серверов"))) throw Failure::io;
    picker_ = dialog.Get();
    const auto shown = picker_->Show(window);
    picker_ = nullptr;
    if (stopped_ || shown == HRESULT_FROM_WIN32(ERROR_CANCELLED)) return false;
    ComPtr<IShellItem> item;
    PWSTR path = nullptr;
    if (FAILED(shown) || FAILED(dialog->GetResult(&item)) ||
        FAILED(item->GetDisplayName(SIGDN_FILESYSPATH, &path))) throw Failure::io;
    const std::unique_ptr<WCHAR, decltype(&CoTaskMemFree)> release(path, CoTaskMemFree);
    selected_ = path;
    return !stopped_;
  }

  void Start(HWND window, bool putty, std::unique_ptr<Result>& result) {
    if (!window || Picking() || Running() || stopped_ || putty != selected_.empty() ||
        (putty && purpose_ != FilePurpose::source)) throw Failure::io;
    const auto started = GetTickCount64();
    worker_ = std::thread([this, window, started, putty] {
      const auto check = [this, started] {
        if (stopped_) throw Failure::stopped;
        if (GetTickCount64() - started >= 30000) throw Failure::timeout;
      };
      try {
        check();
        if (putty) ReadPutty(check);
        else {
          value_ = V(std::vector<uint8_t>{});
          sd::catalog::ReadLocalFile(selected_, std::get<std::vector<uint8_t>>(value_), line_, check, purpose_);
        }
        check();
      } catch (Failure error) {
        failure_ = error;
      } catch (...) {
        failure_ = Failure::io;
      }
      ready_ = true;
      PostMessageW(window, kCatalogImportReady, 0, 0);
    });
    result_ = std::move(result);
  }

  void Stop() {
    stopped_ = true;
    if (picker_) picker_->Close(HRESULT_FROM_WIN32(ERROR_CANCELLED));
    if (worker_.joinable() && !ready_) CancelSynchronousIo(worker_.native_handle());
  }

  void Reply() {
    if (!result_) return;
    if (worker_.joinable()) worker_.join();
    auto result = std::move(result_);
    if (stopped_) {
      result->Error("CANCELLED", "Операция отменена");
    } else if (failure_ && purpose_ == FilePurpose::privateKey) {
      result->Error("KEY_PICKER_FAILED", "Не удалось прочитать приватный ключ SSH");
    } else if (failure_) {
      const char* code = "IMPORT_READ";
      switch (*failure_) {
        case Failure::lineBytes: code = "IMPORT_LINE"; break;
        case Failure::bytes: code = "IMPORT_BYTES"; break;
        case Failure::rows: code = "IMPORT_ROWS"; break;
        case Failure::timeout: code = "IMPORT_TIMEOUT"; break;
        default: break;
      }
      result->Error(code, "Не удалось прочитать источник", V(line_));
    } else {
      result->Success(value_);
    }
  }

 private:
  static V Field(const std::optional<std::wstring>& value) {
    return value ? V(sd::Utf8(*value)) : V();
  }
  static V Field(const std::optional<DWORD>& value) {
    return value ? V(static_cast<int64_t>(*value)) : V();
  }

  template <typename Check>
  void ReadPutty(const Check& check) {
    using namespace sd::catalog;
    value_ = V(flutter::EncodableList{});
    auto& rows = std::get<flutter::EncodableList>(value_);
    // Resolve only one component per call. REG_OPTION_OPEN_LINK applies to
    // the final component of RegOpenKeyExW, not intervening path components.
    Key parent(nullptr, RegCloseKey);
    for (const auto* part : {L"Software", L"SimonTatham", L"PuTTY", L"Sessions"}) {
      check();
      HKEY next = nullptr;
      const auto status = RegOpenKeyExW(parent ? parent.get() : HKEY_CURRENT_USER, part,
        REG_OPTION_OPEN_LINK, KEY_ENUMERATE_SUB_KEYS, &next);
      if (status == ERROR_FILE_NOT_FOUND || status == ERROR_PATH_NOT_FOUND) return;
      if (status != ERROR_SUCCESS) throw Failure::io;
      parent.reset(next);
    }
    std::vector<std::wstring> keys;
    for (DWORD i = 0;; ++i) {
      check();
      WCHAR name[256]{};
      DWORD size = static_cast<DWORD>(std::size(name));
      const auto status = RegEnumKeyExW(parent.get(), i, name, &size, nullptr, nullptr, nullptr, nullptr);
      if (status == ERROR_NO_MORE_ITEMS) break;
      if (status != ERROR_SUCCESS || !size) throw Failure::io;
      const std::wstring key(name, size);
      if (DefaultSession(key)) continue;
      if (keys.size() == kMaxRows) throw Failure::rows;
      keys.push_back(key);
    }
    std::sort(keys.begin(), keys.end());
    Budget budget;
    for (const auto& key : keys) {
      check();
      ++line_;
      HKEY child = nullptr;
      if (RegOpenKeyExW(parent.get(), key.c_str(), REG_OPTION_OPEN_LINK, KEY_QUERY_VALUE, &child)
          != ERROR_SUCCESS) throw Failure::io;
      Key session(child, RegCloseKey);
      const auto query = [&](const wchar_t* name, DWORD* type, BYTE* bytes, DWORD* count) {
        check();
        return RegQueryValueExW(session.get(), name, nullptr, type, bytes, count);
      };
      const auto row = ReadSession(key, query, budget);
      rows.emplace_back(flutter::EncodableMap{
        {V("displayName"), Field(row.displayName)}, {V("protocol"), Field(row.protocol)},
        {V("host"), Field(row.host)}, {V("port"), Field(row.port)}, {V("username"), Field(row.username)},
        {V("proxyMethod"), Field(row.proxyMethod)}, {V("addressFamily"), Field(row.addressFamily)},
        {V("logHostEmpty"), V(row.logHostEmpty)}, {V("preConnectEmpty"), V(row.preConnectEmpty)}});
    }
  }

  std::string request_;
  const FilePurpose purpose_;
  IFileDialog* picker_ = nullptr;
  std::wstring selected_;
  std::thread worker_;
  std::atomic<bool> stopped_{false}, ready_{false};
  std::unique_ptr<Result> result_;
  V value_;
  std::optional<Failure> failure_;
  int32_t line_ = 0;
};
