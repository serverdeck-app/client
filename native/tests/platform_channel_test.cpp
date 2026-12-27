#include "../../windows/runner/platform_channel.h"
#include <shellapi.h>
#include <wincrypt.h>
#include <iostream>
#include <stdexcept>

namespace {
using V = flutter::EncodableValue;
using M = flutter::EncodableMap;
struct Outcome { V value; std::string error; bool replied = false; };
class Capture : public flutter::MethodResult<V> {
 public:
  explicit Capture(Outcome& outcome) : outcome_(outcome) {}
 protected:
  void SuccessInternal(const V* value) override { outcome_.replied = true; if (value) outcome_.value = *value; }
  void ErrorInternal(const std::string& code, const std::string&, const V*) override {
    outcome_.replied = true; outcome_.error = code;
  }
  void NotImplementedInternal() override { outcome_.replied = true; outcome_.error = "NOT_IMPLEMENTED"; }
 private:
  Outcome& outcome_;
};
class Messenger : public flutter::BinaryMessenger {
 public:
  bool registered = false;
  flutter::BinaryMessageHandler incoming;
  mutable std::vector<M> events;
  void Send(const std::string&, const uint8_t* bytes, size_t size,
            flutter::BinaryReply = nullptr) const override {
    const auto call = flutter::StandardMethodCodec::GetInstance().DecodeMethodCall(bytes, size);
    if (call && call->method_name() == "platform.event") events.push_back(std::get<M>(*call->arguments()));
  }
  void SetMessageHandler(const std::string&, flutter::BinaryMessageHandler handler) override {
    registered = static_cast<bool>(handler);
    incoming = std::move(handler);
  }
  Outcome Call(const std::string& name, M arguments) {
    const auto& codec = flutter::StandardMethodCodec::GetInstance();
    const auto bytes = codec.EncodeMethodCall(flutter::MethodCall<V>(name, std::make_unique<V>(arguments)));
    Outcome outcome;
    Capture capture(outcome);
    incoming(bytes->data(), bytes->size(), [&](const uint8_t* reply, size_t size) {
      if (!codec.DecodeAndProcessResponseEnvelope(reply, size, &capture))
        throw std::runtime_error("Invalid reply codec");
    });
    if (!outcome.replied) throw std::runtime_error("Missing native reply");
    return outcome;
  }
};
DWORD HandleCount() {
  DWORD count = 0;
  if (!GetProcessHandleCount(GetCurrentProcess(), &count)) throw std::runtime_error("Handle count");
  return count;
}
struct UpdatePreferences : sd::updates::PreferenceStore {
  sd::updates::Preferences value;
  sd::updates::Preferences Load() override { return value; }
  void Save(const sd::updates::Preferences& next) override { value = next; }
};
}
int main() {
  wchar_t temp[MAX_PATH]{};
  if (!GetTempPathW(MAX_PATH, temp)) return 1;
  const auto root = std::filesystem::path(temp) / (L"ServerDeckPlatformTest-" + sd::Uuid());
  sd::SecureDirectory(root);
  const auto rootText = root.wstring();
  ServerDeckHostArgsV1 args{sizeof(ServerDeckHostArgsV1), 1, L"C:\\synthetic",
    rootText.c_str(), L"C:\\synthetic\\ServerDeck.exe", L"12345678-1234-4234-8234-123456789abc",
    nullptr, nullptr, 0};
  // Warm system libraries before measuring only this object's HANDLE lifetime.
  NOTIFYICONDATAW icon{}; icon.cbSize = sizeof(icon);
  Shell_NotifyIconW(NIM_DELETE, &icon);
  LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(101));
  RegisterWindowMessageW(L"TaskbarCreated");
  try {
    for (int failure = 1; failure <= 3; ++failure) {
      Messenger messenger;
      int events = 0;
      PlatformChannelHooks hooks;
      hooks.createEvent = [&] {
        return ++events == failure ? static_cast<HANDLE>(nullptr) : CreateEventW(nullptr, TRUE, FALSE, nullptr);
      };
      const DWORD before = HandleCount();
      bool rejected = false;
      try { PlatformChannel channel(nullptr, &messenger, args, hooks); }
      catch (...) { rejected = true; }
      if (!rejected || messenger.registered || HandleCount() != before) return 2;
    }
    Messenger messenger;
    PlatformChannelHooks hooks;
    hooks.startWorker = [](std::function<void()>) -> std::thread {
      throw std::runtime_error("Injected thread startup failure");
    };
    const DWORD before = HandleCount();
    bool rejected = false;
    try { PlatformChannel channel(nullptr, &messenger, args, hooks); }
    catch (...) { rejected = true; }
    if (!rejected || messenger.registered || HandleCount() != before) return 3;
    hooks.startWorker = [](std::function<void()>) { return std::thread{}; };
    {
      PlatformChannel channel(nullptr, &messenger, args, hooks);
      if (!messenger.registered) return 4;
      const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
      const auto freeSpace = messenger.Call("storage.availableBytes", epoch);
      if (!freeSpace.error.empty() || !std::holds_alternative<int64_t>(freeSpace.value) ||
          std::get<int64_t>(freeSpace.value) < 0 || std::get<int64_t>(freeSpace.value) > 9007199254740991LL) return 50;
      M browser = epoch;
      browser[V("origin")] = V("https://sync.test");
      browser[V("page")] = V("https://other.test/devices");
      if (messenger.Call("browser.openServicePage", browser).error != "INVALID_ARGUMENT") return 51;
      LRESULT result = 0;
      for (int i = 0; i < 40; ++i) {
        if (i % 2) {
          channel.OnMessage(kActivationMessage, channel.BeginActivationDispatch(), 0, &result);
          channel.EndActivationDispatch();
        } else channel.OnMessage(WM_CLOSE, 0, 0, &result);
      }
      channel.OnMessage(WM_QUERYENDSESSION, 1, 0, &result);
      if (!result || !messenger.events.empty()) return 7;
      const auto snapshot = messenger.Call("runtime.snapshot", epoch);
      const auto& facts = std::get<M>(snapshot.value);
      if (!snapshot.error.empty() || !std::get<bool>(facts.at(V("exitRequested"))) ||
          !std::get<bool>(facts.at(V("osEnding"))) || messenger.events.size() != 32) return 8;
      browser[V("page")] = V("https://sync.test/devices");
      if (messenger.Call("browser.openServicePage", browser).error != "CANCELLED") return 52;
      int64_t previous = 0;
      for (const auto& event : messenger.events) {
        const auto seq = std::get<int64_t>(event.at(V("seq")));
        if (seq <= previous || std::get<std::string>(event.at(V("ownerEpoch"))) != sd::Utf8(args.ownerEpoch)) return 9;
        previous = seq;
      }
      const auto stale = messenger.Call("window.restore", {{V("ownerEpoch"), V("old-owner")}});
      if (stale.error != "STALE_EPOCH") return 10;
      // Staging flush must precede verification and must not publish CURRENT.
      const std::string storeId = "12345678-1234-4234-8234-123456789abc";
      const auto stage = root / (L"data/staging-" + sd::Wide(storeId));
      sd::SecureDirectory(root / L"data");
      sd::SecureDirectory(stage);
      sd::AtomicFile(stage / L"synthetic.db", {1, 2, 3});
      M flush = epoch;
      flush[V("path")] = V("data/flush/" + storeId);
      flush[V("bytes")] = V(std::vector<uint8_t>{});
      if (!messenger.Call("file.flushAtomic", flush).error.empty() ||
          std::filesystem::exists(root / L"data/CURRENT.json") || !std::filesystem::exists(stage)) return 25;
      flush[V("bytes")] = V(std::vector<uint8_t>{1});
      if (messenger.Call("file.flushAtomic", flush).error != "INVALID_ARGUMENT") return 26;
      flush[V("bytes")] = V(std::vector<uint8_t>{});
      flush[V("path")] = V("data/flush/------------------------------------");
      if (messenger.Call("file.flushAtomic", flush).error != "INVALID_ARGUMENT") return 27;
      flush[V("path")] = V("data/publish/" + storeId);
      flush[V("bytes")] = V(std::vector<uint8_t>{9});
      if (!messenger.Call("file.flushAtomic", flush).error.empty()) return 28;
      flush[V("path")] = V("data/flush/" + storeId);
      flush[V("bytes")] = V(std::vector<uint8_t>{});
      if (messenger.Call("file.flushAtomic", flush).error != "STORAGE_IO") return 29;
      M secret = epoch;
      secret[V("bytes")] = V(std::vector<uint8_t>{1, 2, 3, 4});
      secret[V("purpose")] = V("synthetic-test");
      const auto protectedValue = messenger.Call("secret.protect", secret);
      if (!protectedValue.error.empty()) return 11;
      secret[V("bytes")] = protectedValue.value;
      const auto plaintext = messenger.Call("secret.unprotect", secret);
      if (!plaintext.error.empty() || std::get<std::vector<uint8_t>>(plaintext.value) !=
          std::vector<uint8_t>{1,2,3,4}) return 12;
      secret[V("purpose")] = V("wrong-domain");
      if (messenger.Call("secret.unprotect", secret).error != "PROTECTION_UNAVAILABLE") return 13;
      // DPAPI adds overhead: a valid maximum-size plaintext exceeds 1 MiB encrypted.
      const std::vector<uint8_t> maximum(1024 * 1024, 0x53);
      secret[V("purpose")] = V("synthetic-test");
      secret[V("bytes")] = V(maximum);
      const auto maximumProtected = messenger.Call("secret.protect", secret);
      if (!maximumProtected.error.empty() ||
          std::get<std::vector<uint8_t>>(maximumProtected.value).size() <= maximum.size()) return 30;
      secret[V("bytes")] = maximumProtected.value;
      const auto maximumPlain = messenger.Call("secret.unprotect", secret);
      if (!maximumPlain.error.empty() || std::get<std::vector<uint8_t>>(maximumPlain.value) != maximum) return 31;
      secret[V("bytes")] = V(std::vector<uint8_t>(1024 * 1024 + 1, 0x53));
      if (messenger.Call("secret.protect", secret).error != "INVALID_ARGUMENT") return 32;
      secret[V("bytes")] = V(std::vector<uint8_t>(2 * 1024 * 1024 + 1, 0x53));
      if (messenger.Call("secret.unprotect", secret).error != "INVALID_ARGUMENT") return 33;
      // A foreign DPAPI blob may decode above the application's plaintext bound.
      std::vector<uint8_t> oversized(1024 * 1024 + 1, 0x53);
      std::string domain = "synthetic-test";
      DATA_BLOB data{static_cast<DWORD>(oversized.size()), oversized.data()};
      DATA_BLOB entropy{static_cast<DWORD>(domain.size()), reinterpret_cast<BYTE*>(domain.data())};
      DATA_BLOB output{};
      if (!CryptProtectData(&data, nullptr, &entropy, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &output)) return 34;
      secret[V("bytes")] = V(std::vector<uint8_t>(output.pbData, output.pbData + output.cbData));
      SecureZeroMemory(output.pbData, output.cbData); LocalFree(output.pbData);
      if (messenger.Call("secret.unprotect", secret).error != "PROTECTION_UNAVAILABLE") return 35;
    }
    // DPAPI can retain process-wide system caches. Partial-startup cases above
    // measure HANDLE deltas before using DPAPI; here check borrowed callback cleanup.
    if (messenger.registered) return 5;
    // Loss can precede TaskbarCreated: cached registration must never permit
    // another hide, and the native monitor restores without waiting for Dart.
    {
      Messenger shell;
      bool available = true;
      int starts = 0, stops = 0, probes = 0;
      PlatformChannelHooks monitored;
      monitored.startWorker = [](std::function<void()>) { return std::thread{}; };
      monitored.createTray = [](HWND) { return true; };
      monitored.isTrayAvailable = [&](HWND) { ++probes; return available; };
      monitored.startTrayMonitor = [&](HWND, UINT_PTR id, UINT interval) {
        if (id != kTrayMonitorTimer || interval != kTrayMonitorIntervalMs) return UINT_PTR{0};
        ++starts; return id;
      };
      monitored.stopTrayMonitor = [&](HWND, UINT_PTR id) { if (id == kTrayMonitorTimer) ++stops; };
      const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
      {
        PlatformChannel channel(nullptr, &shell, args, monitored);
        shell.Call("runtime.snapshot", epoch);
        if (!std::get<bool>(shell.Call("window.hideToTray", epoch).value) || channel.ShouldShowFirstFrame()) return 14;
        LRESULT result = 0;
        const auto beforeProbes = probes;
        if (channel.OnMessage(WM_TIMER, kTrayMonitorTimer + 1, 0, &result) || probes != beforeProbes) return 15;
        shell.events.clear();
        available = false;
        if (!channel.OnMessage(WM_TIMER, kTrayMonitorTimer, 0, &result) || !channel.ShouldShowFirstFrame() ||
            shell.events.size() != 1 || std::get<std::string>(shell.events.back().at(V("type"))) != "trayLost") return 16;
        channel.OnMessage(WM_TIMER, kTrayMonitorTimer, 0, &result);
        if (shell.events.size() != 1 || std::get<bool>(shell.Call("window.hideToTray", epoch).value)) return 17;
        const auto snapshot = shell.Call("runtime.snapshot", epoch);
        const auto& facts = std::get<M>(snapshot.value);
        if (std::get<bool>(facts.at(V("trayAvailable"))) ||
            std::get<std::string>(facts.at(V("windowState"))) != "visible") return 18;
        available = true;
        if (!std::get<bool>(shell.Call("tray.retry", epoch).value)) return 19;
        channel.OnMessage(WM_CLOSE, 0, 0, &result);
        if (channel.ShouldShowFirstFrame()) return 20;
        available = false;
        channel.OnMessage(WM_CLOSE, 0, 0, &result);
        if (!channel.ShouldShowFirstFrame()) return 21;
      }
      if (starts != 1 || stops != 1 || shell.registered) return 22;
      monitored.startTrayMonitor = [](HWND, UINT_PTR, UINT) { return UINT_PTR{0}; };
      int workers = 0;
      monitored.startWorker = [&](std::function<void()>) { ++workers; return std::thread{}; };
      bool failed = false;
      const auto beforeHandles = HandleCount();
      try { PlatformChannel channel(nullptr, &shell, args, monitored); }
      catch (const std::runtime_error&) { failed = true; }
      if (!failed || workers || shell.registered || stops != 1 || HandleCount() != beforeHandles) return 23;
      monitored.startTrayMonitor = [&](HWND, UINT_PTR id, UINT) { ++starts; return id; };
      monitored.startWorker = [](std::function<void()>) -> std::thread { throw std::runtime_error("worker failed"); };
      failed = false;
      try { PlatformChannel channel(nullptr, &shell, args, monitored); }
      catch (const std::runtime_error&) { failed = true; }
      if (!failed || starts != 2 || stops != 2 || shell.registered || HandleCount() != beforeHandles) return 24;
    }
    // Exit still requires a closed activation gate and a shutdown request.
    {
      Messenger marker;
      PlatformChannelHooks isolated;
      isolated.startWorker = [](std::function<void()>) { return std::thread{}; };
      isolated.createTray = [](HWND) { return true; };
      isolated.startTrayMonitor = [](HWND, UINT_PTR id, UINT) { return id; };
      isolated.stopTrayMonitor = [](HWND, UINT_PTR) {};
      PlatformChannel channel(nullptr, &marker, args, isolated);
      const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
      auto finish = epoch;
      finish[V("shutdownComplete")] = V(true);
      if (marker.Call("runtime.finishExit", finish).error != "INVALID_ARGUMENT") return 39;
      LRESULT result = 0;
      channel.OnMessage(WM_QUERYENDSESSION, 1, 0, &result);
      if (marker.Call("runtime.finishExit", finish).error != "INVALID_ARGUMENT") return 40;
      if (!marker.Call("runtime.closeActivation", epoch).error.empty()) return 41;
      if (!marker.Call("runtime.finishExit", finish).error.empty()) return 43;
    }
    // Update channel validates before lazy factory side effects; cleanup never
    // creates a service, and stop remains latched across subsequent calls.
    {
      Messenger marker; int factories = 0;
      PlatformChannelHooks isolated;
      isolated.startWorker = [](std::function<void()>) { return std::thread{}; };
      isolated.createTray = [](HWND) { return true; };
      isolated.startTrayMonitor = [](HWND, UINT_PTR id, UINT) { return id; };
      isolated.stopTrayMonitor = [](HWND, UINT_PTR) {};
      isolated.createUpdates = [&] {
        ++factories; auto runtime = std::make_unique<UpdateRuntime>();
        runtime->preferences = std::make_unique<UpdatePreferences>();
        runtime->service = std::make_unique<sd::updates::UpdateService>(std::nullopt,
          sd::updates::ParseVersion("0.1.0"), *runtime->preferences);
        return runtime;
      };
      const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
      const auto updateId = sd::Utf8(sd::Uuid());
      auto check = epoch; check[V("origin")] = V("manual");
      {
        PlatformChannel channel(nullptr, &marker, args, isolated);
        if (marker.Call("updates.check", {{V("ownerEpoch"), V("stale")}}).error != "STALE_EPOCH") return 44;
        M restart = epoch; restart.emplace(V("version"), V("0.2.0")); restart.emplace(V("preparedId"), V(updateId));
        if (std::get<bool>(marker.Call("runtime.requestUpdateRestart", restart).value) || factories) return 57;
        restart.emplace(V("path"), V("foreign.exe"));
        if (marker.Call("runtime.requestUpdateRestart", restart).error != "INVALID_ARGUMENT") return 58;
        if (marker.Call("runtime.requestUpdateRestart", {{V("ownerEpoch"), V("stale")}, {V("version"), V("0.2.0")}}).error != "STALE_EPOCH") return 59;
        auto extra = epoch; extra[V("url")] = V("https://other.test");
        if (marker.Call("updates.snapshot", extra).error != "INVALID_ARGUMENT") return 45;
        auto setting = epoch; setting[V("mode")] = V(1);
        if (marker.Call("updates.setMode", setting).error != "INVALID_ARGUMENT") return 46;
        auto download = epoch; download[V("version")] = V("0.2"); download[V("offerId")] = V(updateId);
        if (marker.Call("updates.download", download).error != "INVALID_ARGUMENT" || factories) return 47;
        if (!marker.Call("updates.cancel", epoch).error.empty() || !std::get<bool>(marker.Call("updates.drained", epoch).value) || factories) return 48;
        auto running = epoch; running[V("runtimeState")] = V("running"); marker.Call("runtime.snapshot", running);
        const auto snapshot = marker.Call("updates.snapshot", epoch);
        if (!snapshot.error.empty() || factories != 1 ||
            std::get<std::string>(std::get<M>(snapshot.value).at(V("code"))) != "UPDATE_NOT_CONFIGURED" ||
            std::get<bool>(marker.Call("updates.check", check).value)) return 49;
        setting[V("mode")] = V("manual");
        const auto changedMode = marker.Call("updates.setMode", setting);
        if (!changedMode.error.empty() || std::get<std::string>(std::get<M>(changedMode.value).at(V("mode"))) != "manual") return 50;
        auto scheduled = epoch; scheduled[V("origin")] = V("scheduled");
        if (std::get<bool>(marker.Call("updates.check", scheduled).value)) return 70;
        if (!marker.Call("updates.stopAdmission", epoch).error.empty() || marker.Call("updates.check", check).error != "CANCELLED" ||
            !marker.Call("updates.cancel", epoch).error.empty() || !std::get<bool>(marker.Call("updates.drained", epoch).value)) return 51;
      }
      {
        PlatformChannel channel(nullptr, &marker, args, isolated);
        if (!marker.Call("updates.stopAdmission", epoch).error.empty()) return 52;
        const auto stopped = marker.Call("updates.snapshot", epoch);
        if (!stopped.error.empty() || factories != 1 ||
            std::get<std::string>(std::get<M>(stopped.value).at(V("code"))) != "CANCELLED" ||
            marker.Call("updates.check", check).error != "CANCELLED") return 53;
      }
      sd::updates::Snapshot snapshot; snapshot.current = sd::updates::ParseVersion("0.1.0"); snapshot.state = "available";
      sd::updates::Release release; release.version = sd::updates::ParseVersion("0.2.0");
      release.platform = "windows-x64"; release.bootstrapAbi = 1; release.storeFormat = 2; release.published = 123;
      release.setupSize = 456; release.notes = "signed notes"; release.url = "https://private-source.example/setup";
      release.setupHash.assign(64, 'a'); release.appHash.assign(64, 'b'); snapshot.offer = release;
      snapshot.offerId = updateId;
      snapshot.preparedId = sd::Utf8(sd::Uuid());
      snapshot.preparedVersion = "0.1.1"; snapshot.preparedCode = "RELEASE_REVOKED";
      const auto encoded = EncodeUpdateSnapshot(snapshot);
      if (std::get<int64_t>(encoded.at(V("setupSize"))) != 456 || std::get<int64_t>(encoded.at(V("publishedUTC"))) != 123 ||
          std::get<int64_t>(encoded.at(V("bootstrapAbi"))) != 1 || std::get<int64_t>(encoded.at(V("storeFormat"))) != 2 ||
          std::get<std::string>(encoded.at(V("compatibility"))) != "compatible" || encoded.count(V("total")) ||
          encoded.count(V("url")) || encoded.count(V("setupHash")) || encoded.count(V("appHash"))) return 54;
      snapshot.total = 400; if (std::get<int64_t>(EncodeUpdateSnapshot(snapshot).at(V("total"))) != 400) return 55;
      snapshot.offer.reset(); bool missingRejected = false;
      try { EncodeUpdateSnapshot(snapshot); } catch (const sd::updates::Failure&) { missingRejected = true; }
      if (!missingRejected) return 56;
    }
    {
      Messenger shell;
      PlatformChannelHooks resumeHooks;
      resumeHooks.startWorker = [](std::function<void()>) { return std::thread{}; };
      resumeHooks.createTray = [](HWND) { return true; };
      resumeHooks.startTrayMonitor = [](HWND, UINT_PTR id, UINT) { return id; };
      resumeHooks.stopTrayMonitor = [](HWND, UINT_PTR) {};
      int restorations = 0;
      bool visible = false;
      bool minimized = false;
      bool restoreWorks = false;
      resumeHooks.restoreWindow = [&](HWND) {
        ++restorations;
        if (restoreWorks) { visible = true; minimized = false; }
      };
      int visibleFocusChecks = 0;
      resumeHooks.focusRestoredChild = [&]() {
        if (visible && !minimized) ++visibleFocusChecks;
      };
      resumeHooks.isWindowPresented = [&](HWND) { return visible && !minimized; };
      auto trayArgs = args;
      trayArgs.launchMode = SD_HOST_RESUME_TRAY;
      {
        PlatformChannel channel(nullptr, &shell, trayArgs, resumeHooks);
        const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
        const auto snapshot = shell.Call("runtime.snapshot", epoch);
        if (channel.ShouldShowFirstFrame() || !snapshot.error.empty() ||
            std::get<std::string>(std::get<M>(snapshot.value).at(V("windowState"))) != "trayHidden") return 57;
        if (!channel.CanActivate(sd::kActivationVersion) || channel.CanActivate(sd::kReadyActivationVersion)) return 60;
        if (channel.ObserveFirstFrame() || channel.CanActivate(sd::kReadyActivationVersion)) return 61;
        LRESULT result{};
        const auto first = channel.BeginActivationDispatch();
        channel.OnMessage(kActivationMessage, first, 0, &result);
        channel.EndActivationDispatch();
        if (channel.CanActivate(sd::kReadyActivationVersion) || channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, first) != 2)
          return 58;
        restoreWorks = true;
        const auto expired = channel.BeginActivationDispatch();
        channel.EndActivationDispatch();
        const auto current = channel.BeginActivationDispatch();
        channel.OnMessage(kActivationMessage, expired, 0, &result);
        if (restorations != 1 || channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, current) != 2) return 67;
        channel.OnMessage(kActivationMessage, current, 0, &result);
        channel.EndActivationDispatch();
        // No activation message from the synthetic window during restore.
        if (visibleFocusChecks != 1) return 101;
        if (!channel.ShouldShowFirstFrame() || restorations != 2 || !channel.CanActivate(sd::kReadyActivationVersion) ||
            channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, current) != 1 ||
            channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, expired) != 2) return 62;
        restoreWorks = false;
        minimized = true;
        const auto minimizedDispatch = channel.BeginActivationDispatch();
        channel.OnMessage(kActivationMessage, minimizedDispatch, 0, &result);
        channel.EndActivationDispatch();
        if (channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, minimizedDispatch) != 2 ||
            channel.ActivationStatusAfterDispatch(sd::kActivationVersion, minimizedDispatch) != 1) return 63;
      }
      {
        sd::Handle rendered(CreateEventW(nullptr, TRUE, FALSE, nullptr));
        if (!rendered.valid()) return 71;
        ServerDeckVisibleResume visibleResume(rendered.get());
        PlatformChannel channel(nullptr, &shell, args, resumeHooks, &visibleResume);
        if (channel.ObserveFirstFrame() || channel.CanActivate(sd::kReadyActivationVersion)) return 64;
        if (WaitForSingleObject(rendered.get(), 0) != WAIT_TIMEOUT) return 72;
        minimized = false;
        LRESULT result{};
        channel.OnMessage(WM_SIZE, SIZE_RESTORED, 0, &result);
        if (!channel.CanActivate(sd::kReadyActivationVersion)) return 65;
        if (WaitForSingleObject(rendered.get(), 0) != WAIT_OBJECT_0 || !ResetEvent(rendered.get())) return 73;
        channel.OnMessage(WM_SIZE, SIZE_RESTORED, 0, &result);
        if (WaitForSingleObject(rendered.get(), 0) != WAIT_TIMEOUT) return 74;
      }
      {
        PlatformChannel channel(nullptr, &shell, args, resumeHooks);
        if (!channel.ObserveFirstFrame() || !channel.CanActivate(sd::kReadyActivationVersion)) return 66;
      }
      {
        PlatformChannel* receiving = nullptr;
        WPARAM expired = 0;
        WPARAM current = 0;
        int waits = 0;
        auto lateHooks = resumeHooks;
        lateHooks.restoreWindow = [&](HWND) {
          if (!current) {
            if (receiving->WaitActivationDispatch(expired)) throw std::runtime_error("expired activation was acknowledged");
            receiving->EndActivationDispatch();
            current = receiving->BeginActivationDispatch();
          }
        };
        lateHooks.waitForActivation = [&](HANDLE, HANDLE complete, DWORD) {
          ++waits;
          if (waits == 1) return static_cast<DWORD>(WAIT_TIMEOUT);
          if (waits == 3 && WaitForSingleObject(complete, 0) == WAIT_TIMEOUT) {
            LRESULT output{};
            receiving->OnMessage(kActivationMessage, current, 0, &output);
          }
          return WaitForSingleObject(complete, 0) == WAIT_OBJECT_0 ? WAIT_OBJECT_0 + 1 : static_cast<DWORD>(WAIT_TIMEOUT);
        };
        PlatformChannel channel(nullptr, &shell, args, lateHooks);
        receiving = &channel;
        if (!channel.ObserveFirstFrame()) return 68;
        expired = channel.BeginActivationDispatch();
        LRESULT result{};
        // A enters Restore, its deadline expires and B starts waiting before
        // A returns and signals the shared event.
        channel.OnMessage(kActivationMessage, expired, 0, &result);
        if (!current || channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, current) != 2 ||
            !channel.WaitActivationDispatch(current) || waits != 3 ||
            channel.ActivationStatusAfterDispatch(sd::kReadyActivationVersion, current) != 1) return 69;
        channel.EndActivationDispatch();
      }
      resumeHooks.createTray = [](HWND) { return false; };
      bool rejectedResume = false;
      try { PlatformChannel channel(nullptr, &shell, trayArgs, resumeHooks); }
      catch (const std::runtime_error& error) { rejectedResume = std::string(error.what()) == "TRAY_UNAVAILABLE"; }
      if (!rejectedResume || shell.registered || restorations != 3) return 59;
    }
    {
      PlatformChannelHooks isolated;
      isolated.startWorker = [](std::function<void()>) { return std::thread{}; };
      isolated.createTray = [](HWND) { return true; };
      isolated.isTrayAvailable = [](HWND) { return true; };
      isolated.startTrayMonitor = [](HWND, UINT_PTR id, UINT) { return id; };
      isolated.stopTrayMonitor = [](HWND, UINT_PTR) {};
      int restorations = 0, authorizations = 0;
      bool unambiguousSession = true;
      isolated.unambiguousUpdateSession = [&] { return unambiguousSession; };
      isolated.restoreWindow = [&](HWND) { ++restorations; };
      const auto targetVersion = sd::updates::ParseVersion("0.2.0");
      const sd::updates::PendingConsent consent{sd::Utf8(sd::Uuid()), sd::Utf8(sd::UserSid()), 0, targetVersion,
        {50, std::string(64, 'a')}, {75, std::string(64, 'b')}, std::string(64, 'c'), 100, 1};
      isolated.reserveAutomaticRestart = [&](const std::string& version, const std::string&, int64_t generation)
          -> std::optional<sd::updates::PendingConsent> {
        ++authorizations;
        if (version == targetVersion.text && generation == 1) return consent;
        return std::nullopt;
      };
      const M epoch{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))}};
      auto restart = epoch;
      restart[V("version")] = V(targetVersion.text);
      restart[V("preparedId")] = V(consent.id);
      restart[V("policyGeneration")] = V(1);
      const auto reserve = [&](Messenger& shell) {
        return std::get<bool>(shell.Call("runtime.requestAutomaticUpdateRestart", restart).value);
      };
      const auto begin = [&](Messenger& shell) {
        return std::get<bool>(shell.Call("runtime.beginAutomaticUpdateShutdown", epoch).value);
      };
      auto running = epoch;
      running[V("runtimeState")] = V("running");
      auto resumeCancel = epoch;
      resumeCancel[V("resumeOwner")] = V(true);
      auto restoreAfterFailure = epoch;
      restoreAfterFailure[V("afterShutdownFailure")] = V(true);
      auto completedCleanup = epoch;
      completedCleanup[V("shutdownComplete")] = V(true);
      {
        Messenger shell;
        PlatformChannel channel(nullptr, &shell, args, isolated);
        shell.Call("runtime.snapshot", running);
        if (reserve(shell) || authorizations) return 80;
        auto stale = restart; stale[V("ownerEpoch")] = V("stale");
        if (shell.Call("runtime.requestAutomaticUpdateRestart", stale).error != "STALE_EPOCH") return 81;
        auto invalid = restart; invalid[V("policyGeneration")] = V(0);
        if (shell.Call("runtime.requestAutomaticUpdateRestart", invalid).error != "INVALID_ARGUMENT") return 82;
        shell.Call("window.hideToTray", epoch);
        unambiguousSession = false;
        if (reserve(shell) || authorizations) return 94;
        unambiguousSession = true;
        const auto eventsBeforeSession = shell.events.size();
        LRESULT result{};
        channel.OnMessage(WM_WTSSESSION_CHANGE, 0, 0, &result);
        channel.OnMessage(WM_WTSSESSION_CHANGE, 0, 0, &result);
        if (shell.events.size() != eventsBeforeSession + 1 ||
            std::get<std::string>(shell.events.back().at(V("type"))) != "updateSessionChanged") return 97;
        const auto sessionFacts = std::get<M>(shell.Call("runtime.snapshot", running).value);
        if (std::get<int64_t>(sessionFacts.at(V("updateSessionRevision"))) !=
            std::get<int64_t>(shell.events.back().at(V("seq")))) return 98;
        auto different = restart; different[V("policyGeneration")] = V(int64_t{4294967296});
        if (std::get<bool>(shell.Call("runtime.requestAutomaticUpdateRestart", different).value) || authorizations != 1) return 83;
        auto staleId = restart; staleId[V("preparedId")] = V(sd::Utf8(sd::Uuid()));
        if (std::get<bool>(shell.Call("runtime.requestAutomaticUpdateRestart", staleId).value)) return 99;
        if (!reserve(shell)) return 84;
        unambiguousSession = false;
        if (begin(shell)) return 95;
        unambiguousSession = true;
        if (begin(shell) || !reserve(shell)) return 96;
        channel.OnMessage(kTrayCallback, 0, WM_LBUTTONDBLCLK, &result);
        if (restorations != 1 || begin(shell)) return 85;
        shell.Call("window.hideToTray", epoch);
        if (!reserve(shell) || !begin(shell)) return 86;
        auto shuttingDown = epoch; shuttingDown[V("runtimeState")] = V("shuttingDown");
        shell.Call("runtime.snapshot", shuttingDown);
        const auto first = channel.BeginActivationDispatch();
        channel.OnMessage(kActivationMessage, first, 0, &result);
        channel.EndActivationDispatch();
        if (restorations != 1 || channel.ActivationStatusAfterDispatch(sd::kActivationVersion, first) != 1 ||
            !shell.Call("runtime.closeActivation", epoch).error.empty()) return 87;
        const auto later = channel.BeginActivationDispatch();
        channel.OnMessage(kActivationMessage, later, 0, &result);
        channel.EndActivationDispatch();
        ServerDeckHostUpdateTargetV3 target{};
        if (channel.ActivationStatusAfterDispatch(sd::kActivationVersion, later) != 2 ||
            !channel.ExportUpdateTarget(target) || target.intent != SD_HOST_RESTART_REOPEN ||
            target.target.automaticConsent != sd::updates::EncodePending(consent)) return 88;
        if (!shell.Call("runtime.cancelAutomaticUpdateRestart", epoch).error.empty() || channel.ExportUpdateTarget(target)) return 89;
        shell.Call("window.restore", restoreAfterFailure);
        if (restorations != 2) return 90;
      }
      for (const bool cleanupStarted : {false, true}) {
        Messenger shell;
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        bool trayAvailable = true;
        auto losingTray = isolated;
        losingTray.createTray = [&](HWND) { return trayAvailable; };
        losingTray.isTrayAvailable = [&](HWND) { return trayAvailable; };
        PlatformChannel channel(nullptr, &shell, trayArgs, losingTray);
        shell.Call("runtime.snapshot", running);
        if (!reserve(shell) || (cleanupStarted && !begin(shell))) return 100;
        auto restoreCount = restorations;
        trayAvailable = false;
        LRESULT result{};
        channel.OnMessage(RegisterWindowMessageW(L"TaskbarCreated"), 0, 0, &result);
        const auto interrupted = std::get<M>(shell.Call("runtime.snapshot", epoch).value);
        if (!cleanupStarted) {
          if (std::get<bool>(interrupted.at(V("trayAvailable"))) || std::get<bool>(interrupted.at(V("exitRequested"))) ||
              std::get<std::string>(interrupted.at(V("windowState"))) != "visible" ||
              restorations != restoreCount + 1 || begin(shell)) return 112;
          continue;
        }
        if (std::get<bool>(interrupted.at(V("trayAvailable"))) || !std::get<bool>(interrupted.at(V("automaticUpdateShutdown"))) ||
            std::get<bool>(shell.Call("window.restore", epoch).value) || restorations != restoreCount) return 101;
        if (!shell.Call("runtime.closeActivation", epoch).error.empty()) return 102;
        ServerDeckHostUpdateTargetV3 target{};
        if (!channel.ExportUpdateTarget(target) || target.intent != SD_HOST_RESTART_AUTOMATIC_TRAY ||
            shell.Call("runtime.cancelAutomaticUpdateRestart", resumeCancel).error != "BUSY") return 105;
        const auto recovered = shell.Call("runtime.recoverAutomaticUpdateShutdown", epoch);
        if (!recovered.error.empty() || !std::get<bool>(recovered.value) || restorations != restoreCount + 1) return 103;
        const auto after = std::get<M>(shell.Call("runtime.snapshot", epoch).value);
        if (channel.ExportUpdateTarget(target) || std::get<bool>(after.at(V("automaticUpdateShutdown"))) ||
            std::get<std::string>(after.at(V("windowState"))) != "visible") return 104;
      }
      for (const bool useTimer : {false, true}) {
        Messenger shell;
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        PlatformChannel channel(nullptr, &shell, trayArgs, isolated);
        shell.Call("runtime.snapshot", running);
        if (!reserve(shell) || !begin(shell)) return 113;
        const auto beforeChange = shell.events.size();
        unambiguousSession = false;
        LRESULT result{};
        channel.OnMessage(useTimer ? WM_TIMER : WM_WTSSESSION_CHANGE,
          useTimer ? kTrayMonitorTimer : 0, 0, &result);
        const auto sessionFacts = std::get<M>(shell.Call("runtime.snapshot", epoch).value);
        if (shell.events.size() != beforeChange + 1 ||
            std::get<std::string>(shell.events.back().at(V("type"))) != "updateSessionChanged" ||
            std::get<int64_t>(shell.events.back().at(V("seq"))) != std::get<int64_t>(sessionFacts.at(V("updateSessionRevision"))))
          return 114;
        if (!shell.Call("updates.stopAdmission", epoch).error.empty()) return 115;
        unambiguousSession = true;
        channel.OnMessage(WM_WTSSESSION_CHANGE, 0, 0, &result);
        if (shell.events.size() != beforeChange + 1) return 116;
      }
      for (const bool opened : {false, true}) {
        Messenger shell;
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        PlatformChannel channel(nullptr, &shell, trayArgs, isolated);
        shell.Call("runtime.snapshot", running);
        if (!reserve(shell) || !begin(shell)) return 106;
        const auto restoreCount = restorations;
        if (opened) {
          LRESULT result{};
          channel.OnMessage(kTrayCallback, 0, WM_LBUTTONDBLCLK, &result);
          if (restorations != restoreCount) return 107;
        }
        if (!shell.Call("runtime.cancelAutomaticUpdateRestart", resumeCancel).error.empty()) return 108;
        const auto resumed = std::get<M>(shell.Call("runtime.snapshot", running).value);
        if (std::get<bool>(resumed.at(V("exitRequested"))) || restorations != restoreCount + (opened ? 1 : 0) ||
            std::get<std::string>(resumed.at(V("windowState"))) != (opened ? "visible" : "trayHidden") ||
            reserve(shell) == opened) return 109;
      }
      for (const bool ending : {false, true}) {
        Messenger shell;
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        PlatformChannel channel(nullptr, &shell, trayArgs, isolated);
        shell.Call("runtime.snapshot", running);
        if (!reserve(shell) || !begin(shell)) return 91;
        if (ending) {
          LRESULT result{};
          channel.OnMessage(WM_QUERYENDSESSION, 0, 0, &result);
          if (!shell.Call("runtime.cancelAutomaticUpdateRestart", resumeCancel).error.empty()) return 110;
          const auto endingFacts = std::get<M>(shell.Call("runtime.snapshot", epoch).value);
          if (!std::get<bool>(endingFacts.at(V("exitRequested"))) || !std::get<bool>(endingFacts.at(V("osEnding"))))
            return 111;
        }
        shell.Call("runtime.closeActivation", epoch);
        if (!shell.Call("runtime.finishExit", completedCleanup).error.empty()) return 121;
        ServerDeckHostUpdateTargetV3 target{};
        if (channel.ExportUpdateTarget(target) == ending ||
            (!ending && target.intent != SD_HOST_RESTART_AUTOMATIC_TRAY)) return 92;
      }
      for (const bool ending : {false, true}) {
        for (const bool explorerRestart : {false, true}) {
          Messenger shell;
          auto trayArgs = args;
          trayArgs.launchMode = SD_HOST_RESUME_TRAY;
          bool trayAvailable = true;
          auto losingTray = isolated;
          losingTray.createTray = [&](HWND) { return trayAvailable; };
          losingTray.isTrayAvailable = [&](HWND) { return trayAvailable; };
          losingTray.selectTrayCommand = [](HWND) { return 2U; };
          PlatformChannel channel(nullptr, &shell, trayArgs, losingTray);
          shell.Call("runtime.snapshot", running);
          if (!reserve(shell) || !begin(shell)) return 117;
          const auto restoreCount = restorations;
          LRESULT result{};
          if (ending) channel.OnMessage(WM_QUERYENDSESSION, 0, 0, &result);
          else channel.OnMessage(kTrayCallback, 0, WM_RBUTTONUP, &result);
          trayAvailable = false;
          if (explorerRestart) channel.OnMessage(RegisterWindowMessageW(L"TaskbarCreated"), 0, 0, &result);
          else channel.OnMessage(WM_TIMER, kTrayMonitorTimer, 0, &result);
          const auto interrupted = std::get<M>(shell.Call("runtime.snapshot", epoch).value);
          if (!std::get<bool>(interrupted.at(V("exitRequested"))) ||
              std::get<bool>(interrupted.at(V("osEnding"))) != ending ||
              std::get<bool>(interrupted.at(V("trayAvailable"))) || std::get<bool>(interrupted.at(V("automaticUpdateShutdown"))) ||
              std::get<std::string>(interrupted.at(V("windowState"))) != "trayHidden" || restorations != restoreCount ||
              std::get<bool>(shell.Call("window.restore", epoch).value)) return 118;
          if (std::get<bool>(shell.Call("window.restore", restoreAfterFailure).value) == ending ||
              restorations != restoreCount + (ending ? 0 : 1)) return 119;
          shell.Call("runtime.closeActivation", epoch);
          if (!shell.Call("runtime.finishExit", completedCleanup).error.empty()) return 122;
          ServerDeckHostUpdateTargetV3 target{};
          if (channel.ExportUpdateTarget(target)) return 120;
        }
      }
      for (const auto scenario : {std::string_view{"reserved"}, std::string_view{"cancelled"}, std::string_view{"explicit"}}) {
        Messenger shell;
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        auto gates = isolated;
        gates.acceptUpdateRestart = [&](const std::string& version, const std::string& preparedId, std::string&) {
          return version == targetVersion.text && preparedId == consent.id;
        };
        PlatformChannel channel(nullptr, &shell, trayArgs, gates);
        shell.Call("runtime.snapshot", running);
        const bool explicitRestart = scenario == "explicit";
        if (explicitRestart) {
          M request{{V("ownerEpoch"), V(sd::Utf8(args.ownerEpoch))},
            {V("version"), V(targetVersion.text)}, {V("preparedId"), V(consent.id)}};
          if (!std::get<bool>(shell.Call("runtime.requestUpdateRestart", request).value)) return 123;
        } else {
          if (!reserve(shell)) return 124;
          if (scenario == "cancelled" && (!begin(shell) ||
              !shell.Call("runtime.cancelAutomaticUpdateRestart", resumeCancel).error.empty())) return 125;
        }
        if (shell.Call("runtime.finishExit", completedCleanup).error != "INVALID_ARGUMENT" ||
            !shell.Call("runtime.closeActivation", epoch).error.empty()) return 126;
        if (explicitRestart != shell.Call("runtime.finishExit", completedCleanup).error.empty()) return 127;
      }
      {
        auto trayArgs = args;
        trayArgs.launchMode = SD_HOST_RESUME_TRAY;
        auto previous = consent;
        previous.id = sd::Utf8(sd::Uuid());
        const auto exactSkip = sd::updates::EncodePending(consent);
        const auto earlierSkip = sd::updates::EncodePending(previous);
        for (const auto* skip : {exactSkip.c_str(), earlierSkip.c_str(), ""}) {
          Messenger shell;
          PlatformChannel channel(nullptr, &shell, trayArgs, isolated, nullptr, skip);
          shell.Call("runtime.snapshot", running);
          if (reserve(shell) != (skip == earlierSkip.c_str())) return 93;
        }
      }
    }
    std::filesystem::remove_all(root);
    return 0;
  } catch (const std::exception& error) { std::cerr << error.what(); return 6; }
}
