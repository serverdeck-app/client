#include "update_service.h"
#include "artifact_transfer.h"
#include "github_releases.h"
#include "mcp_json.h"
#include "security.h"
#include <algorithm>
#include <chrono>
#include <limits>
#include <string_view>
#include <winhttp.h>

namespace sd::updates {
namespace {
constexpr uint64_t kCheckIntervalSeconds = 60;
constexpr uint64_t kHourSeconds = 3600;
constexpr auto kMaxTimestamp = static_cast<uint64_t>(std::numeric_limits<int64_t>::max());
uint64_t Now() {
  return static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::seconds>(
    std::chrono::system_clock::now().time_since_epoch()).count());
}
void Timestamp(const std::optional<uint64_t>& value) {
  if (value && *value > kMaxTimestamp) throw Failure("RECOVERY_REQUIRED");
}
uint64_t Deadline(uint64_t at, uint64_t interval) {
  return at + std::min(interval, kMaxTimestamp - at);
}
void Put(mcp::Json::Object& object, const char* key, const std::optional<uint64_t>& value) {
  Timestamp(value); if (value) object.emplace(key, static_cast<int64_t>(*value));
}
bool ValidArtifact(const install::Identity& artifact) {
  return artifact.size > 0 && artifact.size <= kArtifactLimit && artifact.hash.size() == 64 &&
    artifact.hash.find_first_not_of("0123456789abcdef") == std::string::npos;
}
mcp::Json EncodeUnsupportedSetup(const UnsupportedSetup& setup) {
  if (!(ParseVersion(setup.version.text) == setup.version) || !ValidArtifact(setup.app) || !ValidArtifact(setup.setup))
    throw Failure("RECOVERY_REQUIRED");
  return mcp::Json::Object{{"version", setup.version.text},
    {"appSize", static_cast<int64_t>(setup.app.size)}, {"appHash", setup.app.hash},
    {"setupSize", static_cast<int64_t>(setup.setup.size)}, {"setupHash", setup.setup.hash}};
}
UnsupportedSetup DecodeUnsupportedSetup(const mcp::Json& value) {
  const auto appSize = value.at("appSize").integer(), setupSize = value.at("setupSize").integer();
  if (appSize <= 0 || setupSize <= 0) throw Failure("RECOVERY_REQUIRED");
  return {ParseVersion(value.at("version").string()),
    {static_cast<uint64_t>(appSize), value.at("appHash").string()},
    {static_cast<uint64_t>(setupSize), value.at("setupHash").string()}};
}
UnsupportedSetup SetupIdentity(const Release& release) {
  return {release.version, {release.appSize, release.appHash}, {release.setupSize, release.setupHash}};
}
bool KnownUnsupported(const Preferences& preferences, const Release& release) {
  const auto& known = preferences.unsupportedAutomaticSetup;
  const auto target = SetupIdentity(release);
  return known && known->version == target.version && known->app == target.app && known->setup == target.setup;
}
bool HasAuthority(const Preferences& preferences, std::optional<int64_t> automatic) {
  return !automatic || (preferences.mode == UpdateMode::automatic && preferences.policyGeneration == *automatic);
}
void ShowOffer(Snapshot& snapshot, std::optional<Release> offer) {
  if (!offer) snapshot.offerId.clear();
  else if (!snapshot.offer || !SameIdentity(*snapshot.offer, *offer)) snapshot.offerId = Utf8(Uuid());
  snapshot.offer = std::move(offer);
}
std::string SafeCode(const std::exception& error, const char* fallback = "NETWORK_UNAVAILABLE") {
  const std::string value(error.what());
  if (value.rfind("STORAGE_IO:", 0) == 0) return "STORAGE_IO";
  for (const auto* code : {"UPDATE_NOT_CONFIGURED", "NETWORK_UNAVAILABLE", "TIMEOUT", "CANCELLED", "SOURCE_UNTRUSTED",
      "SOURCE_EXPIRED", "SOURCE_CHANGED", "RELEASE_REVOKED", "RELEASE_INCOMPATIBLE", "INVALID_CATALOG",
      "INVALID_ARTIFACT", "DISK_SPACE", "OWNER_RUNNING", "BUSY", "STORAGE_IO", "RECOVERY_REQUIRED", "UNINSTALL_PARTIAL",
      "MANUAL_PENDING", "AUTO_HELPER_UNSUPPORTED", "LEGACY_HELPER_UNSUPPORTED"})
    if (value == code) return value;
  return fallback;
}
[[noreturn]] void NetworkFailure(DWORD error) {
  if (error == ERROR_WINHTTP_TIMEOUT) throw Failure("TIMEOUT");
  if (error == ERROR_WINHTTP_SECURE_FAILURE || error == ERROR_WINHTTP_CLIENT_AUTH_CERT_NEEDED) throw Failure("SOURCE_UNTRUSTED");
  throw Failure("NETWORK_UNAVAILABLE");
}
class FilePreferenceStore final : public PreferenceStore {
 public:
  explicit FilePreferenceStore(const install::Paths& paths) : files_(paths) {}
  Preferences Load() override {
    return files_.Exists(L"data/update-preferences.v1") ? DecodePreferences(files_.ReadRecord(L"data/update-preferences.v1")) : Preferences{};
  }
  void Save(const Preferences& value) override {
    bool published = false;
    try { files_.WriteRecord(L"data/update-preferences.v1", EncodePreferences(value), [&] { published = true; }); }
    catch (...) { if (!published) throw; }
  }
 private:
  install::Files files_;
};
struct Internet {
  HINTERNET value = nullptr;
  ~Internet() { if (value) WinHttpCloseHandle(value); }
};
struct Completion {
  sd::Handle event{CreateEventW(nullptr, FALSE, FALSE, nullptr)};
  sd::Handle closed{CreateEventW(nullptr, TRUE, FALSE, nullptr)};
  std::mutex mutex;
  DWORD status = 0, error = 0, count = 0;
  static void CALLBACK Notify(HINTERNET, DWORD_PTR context, DWORD status, void* info, DWORD length) {
    auto* self = reinterpret_cast<Completion*>(context); if (!self) return;
    if (status == WINHTTP_CALLBACK_STATUS_HANDLE_CLOSING) { SetEvent(self->closed.get()); return; }
    if (status != WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE && status != WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE &&
        status != WINHTTP_CALLBACK_STATUS_READ_COMPLETE && status != WINHTTP_CALLBACK_STATUS_REQUEST_ERROR) return;
    {
      std::lock_guard<std::mutex> lock(self->mutex);
      self->status = status; self->count = length;
      if (status == WINHTTP_CALLBACK_STATUS_REQUEST_ERROR && info && length == sizeof(WINHTTP_ASYNC_RESULT))
        self->error = static_cast<WINHTTP_ASYNC_RESULT*>(info)->dwError;
    }
    SetEvent(self->event.get());
  }
  DWORD Await(DWORD expected, ULONGLONG deadline, const std::atomic<bool>& cancelled) {
    for (;;) {
      if (cancelled.load()) throw Failure("CANCELLED");
      if (GetTickCount64() >= deadline) throw Failure("TIMEOUT");
      const auto result = WaitForSingleObject(event.get(), 25);
      if (result == WAIT_TIMEOUT) continue;
      if (result != WAIT_OBJECT_0) throw Failure("NETWORK_UNAVAILABLE");
      std::lock_guard<std::mutex> lock(mutex);
      if (status == WINHTTP_CALLBACK_STATUS_REQUEST_ERROR) {
        NetworkFailure(error);
      }
      if (status != expected) throw Failure("NETWORK_UNAVAILABLE");
      return count;
    }
  }
};
class AsyncRequest {
 public:
  AsyncRequest(HINTERNET connection, const std::wstring& path) {
    if (!completion_.event.valid() || !completion_.closed.valid()) throw Failure("NETWORK_UNAVAILABLE");
    request_ = WinHttpOpenRequest(connection, L"GET", path.c_str(), nullptr, WINHTTP_NO_REFERER,
      WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE);
    if (!request_) throw Failure("NETWORK_UNAVAILABLE");
    DWORD_PTR context = reinterpret_cast<DWORD_PTR>(&completion_);
    if (!WinHttpSetOption(request_, WINHTTP_OPTION_CONTEXT_VALUE, &context, sizeof(context)) ||
        WinHttpSetStatusCallback(request_, Completion::Notify, WINHTTP_CALLBACK_FLAG_ALL_COMPLETIONS |
          WINHTTP_CALLBACK_FLAG_HANDLES, 0) == WINHTTP_INVALID_STATUS_CALLBACK) {
      WinHttpCloseHandle(request_); request_ = nullptr; throw Failure("NETWORK_UNAVAILABLE");
    }
    bound_ = true;
    DWORD disable = WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_COOKIES | WINHTTP_DISABLE_AUTHENTICATION;
    DWORD logon = WINHTTP_AUTOLOGON_SECURITY_LEVEL_HIGH;
    if (!WinHttpSetOption(request_, WINHTTP_OPTION_DISABLE_FEATURE, &disable, sizeof(disable)) ||
        !WinHttpSetOption(request_, WINHTTP_OPTION_AUTOLOGON_POLICY, &logon, sizeof(logon))) {
      Close(); throw Failure("NETWORK_UNAVAILABLE");
    }
  }
  ~AsyncRequest() { Close(); }
  void Start(ULONGLONG deadline, const std::atomic<bool>& cancel, const std::wstring& headers = {}) {
    if (cancel.load()) throw Failure("CANCELLED");
    if (GetTickCount64() >= deadline) throw Failure("TIMEOUT");
    const BOOL result = WinHttpSendRequest(request_, headers.empty() ? WINHTTP_NO_ADDITIONAL_HEADERS : headers.c_str(),
      static_cast<DWORD>(headers.size()), WINHTTP_NO_REQUEST_DATA,
      0, 0, reinterpret_cast<DWORD_PTR>(&completion_));
    Pending(result); completion_.Await(WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE, deadline, cancel);
    Pending(WinHttpReceiveResponse(request_, nullptr));
    completion_.Await(WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE, deadline, cancel);
  }
  DWORD Read(uint8_t* bytes, DWORD maximum, ULONGLONG deadline, const std::atomic<bool>& cancel) {
    if (cancel.load()) throw Failure("CANCELLED");
    if (GetTickCount64() >= deadline) throw Failure("TIMEOUT");
    Pending(WinHttpReadData(request_, bytes, maximum, nullptr));
    return completion_.Await(WINHTTP_CALLBACK_STATUS_READ_COMPLETE, deadline, cancel);
  }
  HINTERNET get() const { return request_; }
 private:
  static void Pending(BOOL result) { if (!result) { const auto error = GetLastError(); if (error != ERROR_IO_PENDING) NetworkFailure(error); } }
  void Close() {
    if (!request_) return;
    const auto handle = request_; request_ = nullptr;
    WinHttpCloseHandle(handle);
    // Context and read buffers outlive the final callback; never abandon them
    // just because request cancellation raced with successful completion.
    if (bound_) WaitForSingleObject(completion_.closed.get(), INFINITE);
  }
  Completion completion_;
  HINTERNET request_ = nullptr;
  bool bound_ = false;
};
std::optional<std::wstring> Header(HINTERNET request, DWORD query) {
  std::array<wchar_t, 2049> text{}; DWORD size = static_cast<DWORD>(sizeof(text));
  if (!WinHttpQueryHeaders(request, query, WINHTTP_HEADER_NAME_BY_INDEX, text.data(), &size, WINHTTP_NO_HEADER_INDEX)) {
    if (GetLastError() == ERROR_WINHTTP_HEADER_NOT_FOUND) return {};
    throw Failure("INVALID_ARTIFACT");
  }
  if (size % sizeof(wchar_t) || size >= sizeof(text)) throw Failure("INVALID_ARTIFACT");
  return std::wstring(text.data());
}
class WinHttpMetadataTransport final : public MetadataTransport {
 public:
  explicit WinHttpMetadataTransport(const Version& current) : agent_(sd::Wide("ServerDeck/" + current.text + " (windows-x64)")) {}
  MetadataResponse Get(const MetadataRequest& input, const std::atomic<bool>& cancelled) override {
    if (cancelled.load()) throw Failure("CANCELLED");
    if (GetTickCount64() >= input.deadline) throw Failure("TIMEOUT");
    if (!input.limit || input.limit > 512 * 1024) throw Failure("INVALID_CATALOG");
    HttpsHost(input.url);
    const auto url = sd::Wide(input.url);
    URL_COMPONENTS parts{}; parts.dwStructSize = sizeof(parts);
    parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength = std::numeric_limits<DWORD>::max();
    if (!WinHttpCrackUrl(url.c_str(), static_cast<DWORD>(url.size()), 0, &parts)) throw Failure("SOURCE_UNTRUSTED");
    Internet session{WinHttpOpen(agent_.c_str(), WINHTTP_ACCESS_TYPE_NO_PROXY,
      WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, WINHTTP_FLAG_ASYNC)};
    if (!session.value || !WinHttpSetTimeouts(session.value, 30000, 30000, 30000, 30000)) throw Failure("NETWORK_UNAVAILABLE");
    const std::wstring host(parts.lpszHostName, parts.dwHostNameLength);
    Internet connection{WinHttpConnect(session.value, host.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0)};
    if (!connection.value) throw Failure("NETWORK_UNAVAILABLE");
    std::wstring path(parts.lpszUrlPath, parts.dwUrlPathLength); if (path.empty()) path = L"/";
    if (parts.dwExtraInfoLength) path.append(parts.lpszExtraInfo, parts.dwExtraInfoLength);
    // Buffer must outlive AsyncRequest, which drains the closing callback.
    std::array<uint8_t, 65536> chunk{};
    AsyncRequest request(connection.value, path); request.Start(input.deadline, cancelled, sd::Wide(input.headers));
    MetadataResponse result; DWORD status = 0, length = sizeof(status);
    if (!WinHttpQueryHeaders(request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
        WINHTTP_HEADER_NAME_BY_INDEX, &status, &length, WINHTTP_NO_HEADER_INDEX)) throw Failure("NETWORK_UNAVAILABLE");
    result.status = status;
    if (status != 200) {
      if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308) {
        const auto location = Header(request.get(), WINHTTP_QUERY_LOCATION);
        if (location) result.location = sd::Utf8(*location);
      }
      return result;
    }
    const auto size = Header(request.get(), WINHTTP_QUERY_CONTENT_LENGTH);
    std::optional<uint64_t> expected;
    if (size) {
      const auto text = sd::Utf8(*size); uint64_t count = 0;
      const auto parsed = std::from_chars(text.data(), text.data() + text.size(), count);
      if (parsed.ec != std::errc() || parsed.ptr != text.data() + text.size() || count > input.limit)
        throw Failure("INVALID_CATALOG");
      expected = count;
    }
    for (;;) {
      const auto count = request.Read(chunk.data(), static_cast<DWORD>(chunk.size()), input.deadline, cancelled);
      if (!count) break;
      if (count > input.limit - result.body.size()) throw Failure("INVALID_CATALOG");
      result.body.append(reinterpret_cast<const char*>(chunk.data()), count);
    }
    if (expected && *expected != result.body.size()) throw Failure("INVALID_CATALOG");
    return result;
  }
 private:
  std::wstring agent_;
};
class WinHttpArtifactRequest final : public ArtifactRequest {
 public:
  WinHttpArtifactRequest(const std::string& url, const std::wstring& agent) {
    const auto address = sd::Wide(url);
    URL_COMPONENTS parts{}; parts.dwStructSize = sizeof(parts);
    parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength = std::numeric_limits<DWORD>::max();
    if (!WinHttpCrackUrl(address.c_str(), static_cast<DWORD>(address.size()), 0, &parts)) throw Failure("SOURCE_UNTRUSTED");
    session_.value = WinHttpOpen(agent.c_str(), WINHTTP_ACCESS_TYPE_NO_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, WINHTTP_FLAG_ASYNC);
    if (!session_.value || !WinHttpSetTimeouts(session_.value, 30000, 30000, 30000, 60000)) throw Failure("NETWORK_UNAVAILABLE");
    const std::wstring host(parts.lpszHostName, parts.dwHostNameLength);
    connection_.value = WinHttpConnect(session_.value, host.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0);
    if (!connection_.value) throw Failure("NETWORK_UNAVAILABLE");
    std::wstring path(parts.lpszUrlPath, parts.dwUrlPathLength); if (path.empty()) path = L"/";
    if (parts.dwExtraInfoLength) path.append(parts.lpszExtraInfo, parts.dwExtraInfoLength);
    request_ = std::make_unique<AsyncRequest>(connection_.value, path);
  }
  ArtifactHeaders Start(uint64_t deadline, const std::atomic<bool>& cancel) override {
    request_->Start(deadline, cancel);
    ArtifactHeaders result; DWORD status = 0, size = sizeof(status);
    if (!WinHttpQueryHeaders(request_->get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
        WINHTTP_HEADER_NAME_BY_INDEX, &status, &size, WINHTTP_NO_HEADER_INDEX)) throw Failure("NETWORK_UNAVAILABLE");
    result.status = status;
    if (status == 200) {
      if (const auto length = Header(request_->get(), WINHTTP_QUERY_CONTENT_LENGTH)) {
        if (length->empty() || length->size() > 20 || length->find_first_not_of(L"0123456789") != std::wstring::npos)
          throw Failure("INVALID_ARTIFACT");
        try { result.length = std::stoull(*length); } catch (...) { throw Failure("INVALID_ARTIFACT"); }
      }
    } else if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308) {
      if (const auto location = Header(request_->get(), WINHTTP_QUERY_LOCATION)) result.location = sd::Utf8(*location);
    }
    return result;
  }
  size_t Read(uint8_t* bytes, size_t maximum, uint64_t deadline, const std::atomic<bool>& cancel) override {
    if (maximum > 65536) throw Failure("INVALID_ARTIFACT");
    return request_->Read(bytes, static_cast<DWORD>(maximum), deadline, cancel);
  }
 private:
  Internet session_, connection_;
  std::unique_ptr<AsyncRequest> request_;
};
class WinHttpArtifactTransport final : public ArtifactTransport {
 public:
  WinHttpArtifactTransport(Policy policy, const Version& current) : policy_(std::move(policy)) {
    if (!(ParseVersion(current.text) == current)) throw Failure("INVALID_ARTIFACT");
    agent_ = sd::Wide("ServerDeck/" + current.text + " (windows-x64)");
  }
  std::unique_ptr<ArtifactRequest> Open(const std::string& url) override {
    RequireDownloadUrl(policy_, url);
    return std::make_unique<WinHttpArtifactRequest>(url, agent_);
  }
 private:
  Policy policy_;
  std::wstring agent_;
};
}

const char* UpdateModeName(UpdateMode mode) {
  switch (mode) {
    case UpdateMode::manual: return "manual";
    case UpdateMode::notify: return "notify";
    case UpdateMode::automatic: return "automatic";
  }
  throw Failure("RECOVERY_REQUIRED");
}
UpdateMode ParseUpdateMode(const std::string& mode) {
  if (mode == "manual") return UpdateMode::manual;
  if (mode == "notify") return UpdateMode::notify;
  if (mode == "automatic") return UpdateMode::automatic;
  throw Failure("RECOVERY_REQUIRED");
}
Preferences WithUpdateMode(Preferences value, UpdateMode mode) {
  if (value.mode == mode) return value;
  if (mode == UpdateMode::automatic) {
    if (value.policyGeneration == std::numeric_limits<int64_t>::max()) throw Failure("RECOVERY_REQUIRED");
    ++value.policyGeneration;
  }
  value.mode = mode;
  value.schedulerCode.clear();
  return value;
}
std::string EncodePreferences(const Preferences& value) {
  if (value.policyGeneration < 0 || (value.mode == UpdateMode::automatic && value.policyGeneration == 0) ||
      (!value.schedulerCode.empty() && (!value.policyGeneration || value.schedulerCode != "SCHEDULER_UNAVAILABLE")) ||
      (value.clockRecoveryUntil && !value.lastObservedUtc))
    throw Failure("RECOVERY_REQUIRED");
  mcp::Json::Object fields{{"mode", UpdateModeName(value.mode)}, {"policyGeneration", value.policyGeneration}};
  Put(fields, "lastAttempt", value.lastAttempt); Put(fields, "lastSuccess", value.lastSuccess); Put(fields, "deferredUntil", value.deferredUntil);
  Put(fields, "lastObservedUtc", value.lastObservedUtc);
  Put(fields, "clockRecoveryUntil", value.clockRecoveryUntil);
  if (!value.schedulerCode.empty()) fields.emplace("schedulerCode", value.schedulerCode);
  if (value.unsupportedAutomaticSetup)
    fields.emplace("unsupportedAutomaticSetup", EncodeUnsupportedSetup(*value.unsupportedAutomaticSetup));
  return "SDUPREF002\n" + mcp::Encode(mcp::Json(fields)) + '\n';
}
Preferences DecodePreferences(const std::string& bytes) {
  try {
    constexpr size_t prefix = 11;
    const bool legacy = bytes.compare(0, prefix, "SDUPREF001\n") == 0;
    if (bytes.size() > install::kRecordLimit || bytes.size() <= prefix ||
        (!legacy && bytes.compare(0, prefix, "SDUPREF002\n")) || bytes.back() != '\n' ||
        bytes.find('\0') != std::string::npos || bytes.find('\r') != std::string::npos) throw Failure("RECOVERY_REQUIRED");
    const auto parsed = mcp::Decode(bytes.substr(prefix)); const auto& fields = parsed.object();
    Preferences value;
    if (legacy) {
      value.mode = std::get<bool>(fields.at("enabled").value) ? UpdateMode::notify : UpdateMode::manual;
    } else {
      value.mode = ParseUpdateMode(fields.at("mode").string());
      value.policyGeneration = fields.at("policyGeneration").integer();
    }
    for (const auto& [key, item] : fields) {
      if (legacy && key == "enabled") continue;
      if (!legacy && (key == "mode" || key == "policyGeneration")) continue;
      if (!legacy && key == "schedulerCode") { value.schedulerCode = item.string(); continue; }
      if (!legacy && key == "unsupportedAutomaticSetup") {
        value.unsupportedAutomaticSetup = DecodeUnsupportedSetup(item);
        continue;
      }
      const auto count = item.integer(); if (count < 0) throw Failure("RECOVERY_REQUIRED");
      if (key == "lastAttempt") value.lastAttempt = static_cast<uint64_t>(count);
      else if (key == "lastSuccess") value.lastSuccess = static_cast<uint64_t>(count);
      else if (key == "deferredUntil") value.deferredUntil = static_cast<uint64_t>(count);
      else if (!legacy && key == "lastObservedUtc") value.lastObservedUtc = static_cast<uint64_t>(count);
      else if (!legacy && key == "clockRecoveryUntil") value.clockRecoveryUntil = static_cast<uint64_t>(count);
      else throw Failure("RECOVERY_REQUIRED");
    }
    if (const auto canonical = EncodePreferences(value); !legacy && canonical != bytes) throw Failure("RECOVERY_REQUIRED");
    return value;
  } catch (...) { throw Failure("RECOVERY_REQUIRED"); }
}
std::unique_ptr<CatalogSource> MakeWinHttpCatalogSource(const Policy& policy, const Version& current) {
  return std::make_unique<GitHubReleaseSource>(policy, current, MakeWinHttpMetadataTransport(current));
}
std::unique_ptr<MetadataTransport> MakeWinHttpMetadataTransport(const Version& current) {
  return std::make_unique<WinHttpMetadataTransport>(current);
}
std::unique_ptr<ArtifactTransport> MakeWinHttpArtifactTransport(const Policy& policy, const Version& current) {
  return std::make_unique<WinHttpArtifactTransport>(policy, current);
}
std::unique_ptr<PreferenceStore> MakeFilePreferenceStore(const install::Paths& paths) { return std::make_unique<FilePreferenceStore>(paths); }
UpdateService::UpdateService(std::optional<Policy> policy, Version current, PreferenceStore& store,
    CatalogSource* source, Clock clock, PendingPersistence* pending, ArtifactTransport* artifacts,
    std::optional<install::Installation> installed, OutcomeStore* outcomes, WorkerLauncher launchWorker,
    ScheduleReconcile schedule, Clock uptime)
    : policy_(std::move(policy)), store_(store), source_(source),
    clock_(clock ? std::move(clock) : Now), uptime_(uptime ? std::move(uptime) : GetTickCount64),
    pending_(pending), artifacts_(artifacts), installed_(std::move(installed)),
    outcomes_(outcomes), launchWorker_(std::move(launchWorker)), schedule_(std::move(schedule)) {
  if (!(ParseVersion(current.text) == current)) throw Failure("INVALID_ARTIFACT");
  snapshot_.current = std::move(current); snapshot_.preferences = store_.Load(); EncodePreferences(snapshot_.preferences);
  if (outcomes_) {
    try { snapshot_.lastCheckOutcome = outcomes_->ReadCheck(); }
    catch (const std::exception&) {
      checkOutcomeReadFailed_ = true;
      snapshot_.code = "STORAGE_IO";
    }
    snapshot_.lastOutcome = outcomes_->ReadApply();
  }
  if (policy_ && !source_) { ownedSource_ = MakeWinHttpCatalogSource(*policy_, snapshot_.current); source_ = ownedSource_.get(); }
  if (installed_) {
    install::EncodeInstallation(*installed_);
    if (!(installed_->version == snapshot_.current) || installed_->sid != sd::Utf8(sd::UserSid())) throw Failure("INVALID_ARTIFACT");
  }
  if (!policy_) { snapshot_.state = "failed"; snapshot_.code = "UPDATE_NOT_CONFIGURED"; }
  else if (pending_) {
    if (!artifacts_) { ownedArtifacts_ = MakeWinHttpArtifactTransport(*policy_, snapshot_.current); artifacts_ = ownedArtifacts_.get(); }
    restored_ = false; busy_ = true; snapshot_.state = "checking";
    const auto generation = ++generation_; Launch([this, generation] { RestoreWorker(generation); });
  }
}
UpdateService::~UpdateService() { StopAdmission(); Cancel(); Drain(); }
Snapshot UpdateService::Read() const {
  std::lock_guard<std::mutex> lock(mutex_);
  auto observed = snapshot_;
  if (!policyKnown_) observed.code = "STORAGE_IO";
  return observed;
}
Snapshot UpdateService::ReadAuthoritative() {
  std::lock_guard<std::mutex> lock(mutex_);
  if (!policyKnown_) RefreshPolicy();
  return snapshot_;
}
bool UpdateService::Check(CheckOrigin origin) {
  std::lock_guard<std::mutex> command(command_);
  uint64_t generation;
  std::string attempt;
  std::optional<int64_t> automatic;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (stopped_) throw Failure("CANCELLED");
    if (busy_) throw Failure("BUSY");
    if (!policyKnown_) RefreshPolicy();
    auto preferences = snapshot_.preferences;
    const auto now = clock_();
    Timestamp(now);
    if (origin == CheckOrigin::restart) {
      // A user action, not a scheduled tick. Only an existing automatic
      // package under the same live policy can be superseded silently.
      RefreshPolicy();
      preferences = snapshot_.preferences;
      if (!restored_ || !prepared_ || snapshot_.preparedId.empty() ||
          !snapshot_.preparedCode.empty()) throw Failure("SOURCE_CHANGED");
      automatic = prepared_->consent.policyGeneration;
      if (automatic && !HasAuthority(preferences, automatic)) throw Failure("CANCELLED");
    } else if (origin != CheckOrigin::manual) {
      if (preferences.mode == UpdateMode::manual) return false;
      if (preferences.mode == UpdateMode::automatic) automatic = preferences.policyGeneration;
      const auto uptime = uptime_();
      const auto lastObservedUtc = unsavedRollbackUtc_.value_or(preferences.lastObservedUtc.value_or(0));
      const bool clockMovedBack = now < lastObservedUtc ||
        (!unsavedRollbackUtc_ && !preferences.clockRecoveryUntil && now < preferences.lastAttempt.value_or(0));
      if (clockMovedBack || origin == CheckOrigin::clockRollback || unsavedRollbackUtc_) {
        if (clockMovedBack || !unsavedRollbackUtc_) rollbackObservedUptime_ = uptime;
        unsavedRollbackUtc_ = now;
        preferences.lastObservedUtc = now;
        preferences.clockRecoveryUntil = Deadline(now, kHourSeconds);
        store_.Save(preferences);
        snapshot_.preferences = preferences;
        unsavedRollbackUtc_.reset();
        return false;
      }
      const bool tooSoon = preferences.clockRecoveryUntil
        ? now < *preferences.clockRecoveryUntil
        : preferences.lastAttempt &&
          (now == *preferences.lastAttempt || now < Deadline(*preferences.lastAttempt, kCheckIntervalSeconds));
      const bool monotonicRecovery = rollbackObservedUptime_ &&
        (uptime < *rollbackObservedUptime_ || uptime - *rollbackObservedUptime_ < kHourSeconds * 1000);
      if (tooSoon || monotonicRecovery || now < preferences.deferredUntil.value_or(0)) {
        if (preferences.lastObservedUtc != now) {
          preferences.lastObservedUtc = now;
          store_.Save(preferences);
          snapshot_.preferences = preferences;
        }
        return false;
      }
    }
    attempt = Utf8(Uuid());
    auto activeAttempt = attempt;
    preferences.lastAttempt = now;
    preferences.lastObservedUtc = now;
    preferences.clockRecoveryUntil.reset();
    preferences.deferredUntil.reset();
    store_.Save(preferences); snapshot_.preferences = std::move(preferences);
    rollbackObservedUptime_.reset();
    unsavedRollbackUtc_.reset();
    snapshot_.code.clear(); ShowOffer(snapshot_, {}); snapshot_.bytes = 0; snapshot_.total.reset();
    if (!policy_) {
      snapshot_.state = "failed"; snapshot_.code = "UPDATE_NOT_CONFIGURED";
      RecordCheck(snapshot_, {attempt, now, CheckStage::check, CheckState::failed, snapshot_.code, {}, {}});
      return false;
    }
    snapshot_.state = "checking"; busy_ = true; committed_ = false; cancelled_.store(false); generation = ++generation_;
    activeAttempt_ = std::move(activeAttempt);
    activePolicyGeneration_ = automatic;
  }
  Launch([this, generation, automatic, origin, attempt = std::move(attempt)] { Run(generation, attempt, automatic, origin); }); return true;
}
void UpdateService::StartWorker(std::function<void()> work) {
  if (worker_.joinable()) worker_.join();
  worker_ = launchWorker_ ? launchWorker_(std::move(work)) : std::thread(std::move(work));
  if (!worker_.joinable()) throw Failure("STORAGE_IO");
}
void UpdateService::RejectWorkerLaunch() {
  std::lock_guard<std::mutex> lock(mutex_);
  FailActiveAttempt("STORAGE_IO", false);
  activePolicyGeneration_.reset();
  busy_ = false;
  throw Failure("STORAGE_IO");
}
void UpdateService::ProjectPrepared() {
  const bool eligible = prepared_ && Compatible(prepared_->release, *policy_) && (!prepared_->consent.policyGeneration ||
    (policyKnown_ && HasAuthority(snapshot_.preferences, prepared_->consent.policyGeneration)));
  snapshot_.preparedVersion = eligible ? prepared_->release.version.text : "";
  snapshot_.preparedId = eligible ? prepared_->consent.id : "";
  snapshot_.preparedAutomatic = eligible && prepared_->consent.policyGeneration.has_value();
  projectedPolicyGeneration_ = eligible ? prepared_->consent.policyGeneration : std::nullopt;
  if (!eligible) snapshot_.preparedCode.clear();
}
void UpdateService::LoadPrepared(uint64_t generation, bool verifyManual) {
  if (!pending_ || restored_) return;
  std::optional<PendingUpdate> restored;
  try { restored = pending_->Restore(); }
  catch (const std::exception& error) { throw Failure(SafeCode(error, "STORAGE_IO").c_str()); }
  if (restored && !Compatible(restored->release, *policy_) &&
      (!verifyManual || restored->consent.policyGeneration)) throw Failure("RELEASE_INCOMPATIBLE");
  auto notice = pending_->Notice();
  if (restored && !restored->consent.policyGeneration) {
    try {
      pending_->ValidateSupportedSetup(restored->consent);
      if (notice.code == "LEGACY_HELPER_UNSUPPORTED" && notice.version == restored->release.version.text)
        notice = {};
    }
    catch (const Failure& error) {
      if (std::string_view(error.what()) != "LEGACY_HELPER_UNSUPPORTED") throw;
      notice = {restored->release.version.text, error.what()};
    }
  }
  std::lock_guard<std::mutex> lock(mutex_);
  if (stopped_ || cancelled_.load() || generation != generation_) throw Failure("CANCELLED");
  // Bootstrap handles durable consumed/superseded cleanup before host. A stale
  // target must still never become an eligible ready offer in the live service.
  prepared_ = restored && snapshot_.current < restored->release.version ? std::move(restored) : std::nullopt;
  restored_ = true; snapshot_.preparedCode.clear(); ProjectPrepared();
  startupNotice_ = std::move(notice);
  retiredNotice_ = pending_->RetiredNotice();
  if (!startupNotice_.code.empty()) {
    const Failure noticeError(startupNotice_.code.c_str()); startupNotice_.code = SafeCode(noticeError, "STORAGE_IO");
    if (!snapshot_.preparedVersion.empty() && startupNotice_.version == snapshot_.preparedVersion)
      snapshot_.preparedCode = startupNotice_.code;
  }
}
void UpdateService::RestoreWorker(uint64_t generation) {
  try {
    LoadPrepared(generation);
    Finish(generation, [&](Snapshot& snapshot) {
      snapshot.state = !startupNotice_.code.empty() ? "failed" : !snapshot.preparedVersion.empty() ? "ready" : "idle";
      snapshot.code = startupNotice_.code;
      if (snapshot.code.empty() && checkOutcomeReadFailed_) snapshot.code = "STORAGE_IO";
      if (!snapshot.preparedVersion.empty()) ShowOffer(snapshot, prepared_->release);
    });
  } catch (const std::exception& error) {
    const auto code = SafeCode(error, "STORAGE_IO");
    Finish(generation, [&](Snapshot& snapshot) { snapshot.state = "failed"; snapshot.code = code; });
  }
}
void UpdateService::Finish(uint64_t generation, const std::function<void(Snapshot&)>& change,
    const CheckOutcome* committedOutcome) {
  std::lock_guard<std::mutex> lock(mutex_);
  if (generation == generation_ && !stopped_ && !cancelled_.load()) change(snapshot_);
  else if (stopped_ && committed_ && committedOutcome && activeAttempt_ == committedOutcome->attempt)
    RecordCheck(snapshot_, *committedOutcome);
  if (deferredOutcome_) {
    auto outcome = std::move(*deferredOutcome_);
    deferredOutcome_.reset();
    RecordCheck(snapshot_, std::move(outcome));
  }
  activeAttempt_.reset();
  activePolicyGeneration_.reset();
  busy_ = false;
}
void UpdateService::RecordCheck(Snapshot& snapshot, CheckOutcome value, bool deferWhenBusy) {
  try {
    if (outcomes_) outcomes_->Save(value);
    snapshot.lastCheckOutcome = std::move(value);
    checkOutcomeReadFailed_ = false;
  } catch (const Failure& error) {
    if (deferWhenBusy && std::string_view(error.what()) == "BUSY") {
      // The cancelled worker may still be publishing or cleaning its slot.
      // Finish flushes this outcome before it admits another attempt.
      deferredOutcome_ = std::move(value);
      return;
    }
    snapshot.code = "STORAGE_IO";
  } catch (const std::exception&) {
    snapshot.code = "STORAGE_IO";
  }
}
void UpdateService::Run(uint64_t generation, const std::string& attempt, std::optional<int64_t> automatic, CheckOrigin origin) {
  std::optional<Version> conflictingVersion;
  bool preparedSetupPublished = false;
  try {
    LoadPrepared(generation, automatic.has_value());
    const bool verifyManual = automatic && prepared_ && !prepared_->consent.policyGeneration;
    const auto fetched = verifyManual ? source_->FetchWithPending(prepared_->release, cancelled_, retiredNotice_.version)
      : source_->FetchExcluding(retiredNotice_.version, cancelled_);
    const auto& bytes = fetched.bytes;
    if (cancelled_.load()) throw Failure("CANCELLED");
    if (verifyManual && bytes.empty() && !fetched.pending.unconfirmedCode.empty())
      throw Failure(fetched.pending.unconfirmedCode.c_str());
    const auto now = clock_(); const auto catalog = ParseCatalog(bytes, *policy_, now);
    const auto sameFiles = [](const Release& a, uint64_t appSize, const std::string& appHash, uint64_t setupSize, const std::string& setupHash) {
      return a.appSize == appSize && a.appHash == appHash && a.setupSize == setupSize && a.setupHash == setupHash;
    };
    for (const auto& release : catalog.releases) {
      if (installed_ && release.version == installed_->version &&
          !sameFiles(release, installed_->app.size, installed_->app.hash, installed_->setup.size, installed_->setup.hash)) {
        conflictingVersion = release.version;
        throw Failure("SOURCE_CHANGED");
      }
      if (verifyManual && fetched.pending.invalidated && release.version == prepared_->release.version) continue;
      if (catalog_) for (const auto& known : catalog_->releases) {
        if (release.version == known.version &&
            !sameFiles(release, known.appSize, known.appHash, known.setupSize, known.setupHash)) {
          conflictingVersion = release.version;
          throw Failure("SOURCE_CHANGED");
        }
      }
    }
    std::string preparedCode;
    if (verifyManual && fetched.pending.invalidated) {
      const auto target = prepared_->consent;
      const auto reason = *fetched.pending.invalidated;
      const auto code = RetirementCode(reason);
      conflictingVersion = target.version;
      const bool cleaned = pending_->RetireVerified(target, reason, [&](const PendingConsent& exact, const PendingWrite& write) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (stopped_ || cancelled_.load() || generation != generation_ || !policyKnown_ ||
            !HasAuthority(snapshot_.preferences, automatic)) throw Failure("CANCELLED");
        if (!prepared_ || EncodePending(prepared_->consent) != EncodePending(exact) ||
            EncodePending(exact) != EncodePending(target)) throw Failure("SOURCE_CHANGED");
        write([&] {
          prepared_.reset();
          restored_ = false;
          ProjectPrepared();
          retiredNotice_ = {target.version.text, code};
        });
      }, fetched.missingLatestSetup == target.version);
      if (!cleaned) throw Failure("STORAGE_IO");
      { std::lock_guard<std::mutex> lock(mutex_); restored_ = true; }
      conflictingVersion.reset();
    } else if (verifyManual) {
      preparedCode = fetched.pending.unconfirmedCode;
    } else if (prepared_) try { FindConsented(catalog, prepared_->release, *policy_); }
      catch (const Failure& error) { preparedCode = SafeCode(error); }
    const auto& retiredVersion = retiredNotice_.version;
    if (fetched.missingLatestSetup && fetched.missingLatestSetup->text != retiredVersion) {
      conflictingVersion = fetched.missingLatestSetup;
      throw Failure("INVALID_CATALOG");
    }
    const auto* manual = prepared_ && !prepared_->consent.policyGeneration ? &prepared_->consent : nullptr;
    if (!retiredVersion.empty()) {
      pending_->ReconcileRetiredSetup(retiredVersion, fetched.missingLatestSetup.has_value(), manual,
        [&](const std::string& code, const PendingWrite& write) {
          std::lock_guard<std::mutex> lock(mutex_);
          if (stopped_ || cancelled_.load() || generation != generation_) throw Failure("CANCELLED");
          if (!code.empty()) preparedCode = code;
          write([&] {
            if (manual && snapshot_.preparedId == manual->id) {
              snapshot_.preparedCode = preparedCode;
              preparedSetupPublished = true;
            }
          });
        });
    } else if (manual && preparedCode.empty()) {
      try { pending_->ValidateSupportedSetup(prepared_->consent); }
      catch (const Failure& error) {
        if (std::string_view(error.what()) != "LEGACY_HELPER_UNSUPPORTED") throw;
        preparedCode = error.what();
      }
    }
    const bool visibleRetirement = !prepared_ && !retiredVersion.empty();
    const bool incompatibleLatest = fetched.incompatibleLatest && fetched.incompatibleLatest->text != retiredVersion;
    const auto* offered = incompatibleLatest ? nullptr : LatestCompatible(catalog, *policy_, snapshot_.current, retiredVersion);
    const Release* incompatible = nullptr;
    if (!offered) {
      for (const auto& release : catalog.releases) {
        if (release.version.text != retiredVersion && snapshot_.current < release.version && !Compatible(release, *policy_) &&
            (!incompatible || incompatible->version < release.version)) incompatible = &release;
      }
    }
    bool stageAutomatic = false;
    if (automatic && offered && pending_ && artifacts_) {
      std::lock_guard<std::mutex> lock(mutex_);
      // Scheduled recovery can replace a withdrawn package with another
      // compatible release above the installed version.
      const bool mayReplace = !prepared_ || (prepared_->consent.policyGeneration &&
        (origin == CheckOrigin::restart ? prepared_->release.version < offered->version
                                        : !(prepared_->release.version == offered->version)));
      if (!stopped_ && !cancelled_.load() && generation == generation_ && policyKnown_ && HasAuthority(snapshot_.preferences, automatic) &&
          mayReplace && !KnownUnsupported(snapshot_.preferences, *offered)) {
        auto preferences = snapshot_.preferences;
        preferences.lastSuccess = now;
        store_.Save(preferences);
        snapshot_.preferences = std::move(preferences);
        ShowOffer(snapshot_, *offered);
        snapshot_.state = "downloading";
        catalog_ = catalog;
        stageAutomatic = true;
      }
    }
    if (stageAutomatic) {
      DownloadWorker(generation, *offered, bytes, attempt, automatic);
      return;
    }
    Finish(generation, [&](Snapshot& snapshot) {
      if (!policyKnown_) RefreshPolicy();
      ProjectPrepared();
      const auto* prepared = !snapshot.preparedVersion.empty() && prepared_ ? &*prepared_ : nullptr;
      const bool preparedFailure = prepared && !preparedCode.empty() && (!offered || offered->version == prepared->release.version);
      if (!incompatible && !preparedFailure) {
        auto preferences = snapshot.preferences; preferences.lastSuccess = now; store_.Save(preferences);
        snapshot.preferences = preferences;
      }
      snapshot.state = offered ? "available" : incompatible ? "failed" : "current";
      snapshot.code = incompatible ? "RELEASE_INCOMPATIBLE" : "";
      if (!offered && !incompatible && visibleRetirement) {
        snapshot.state = "failed";
        snapshot.code = retiredNotice_.code;
      }
      if (offered) ShowOffer(snapshot, *offered);
      catalog_ = catalog; snapshot.preparedCode = prepared ? preparedCode : "";
      if (prepared && offered && offered->version == prepared->release.version) {
        snapshot.state = preparedCode.empty() ? "ready" : "failed";
        snapshot.code = preparedCode;
        ShowOffer(snapshot, preparedCode.empty() ? std::optional<Release>{prepared->release} : std::nullopt);
      } else if (prepared && !offered && !preparedCode.empty()) {
        snapshot.state = "failed"; snapshot.code = preparedCode;
      }
      if (prepared && !preparedCode.empty()) {
        RecordCheck(snapshot, {attempt, now, CheckStage::check, CheckState::failed, preparedCode,
          prepared->release.version, prepared->consent.id});
        return;
      }
      if (verifyManual && prepared_ && !preparedCode.empty()) {
        snapshot.code = preparedCode;
        if (!offered) snapshot.state = "failed";
        RecordCheck(snapshot, {attempt, now, CheckStage::check, CheckState::failed, preparedCode,
          prepared_->release.version, prepared_->consent.id});
        return;
      }
      if (automatic && HasAuthority(snapshot.preferences, automatic) && offered &&
          (snapshot.state == "available" || snapshot.state == "ready")) {
        if (prepared && !prepared->consent.policyGeneration) {
          snapshot.code = "MANUAL_PENDING";
          RecordCheck(snapshot, {attempt, now, CheckStage::check, CheckState::waiting, snapshot.code,
            prepared->release.version, prepared->consent.id});
          return;
        }
        if (snapshot.state == "available" && KnownUnsupported(snapshot.preferences, *offered)) {
          snapshot.code = fetched.missingLatestSetup ? "LEGACY_HELPER_UNSUPPORTED" : "AUTO_HELPER_UNSUPPORTED";
          RecordCheck(snapshot, {attempt, now, CheckStage::check, CheckState::waiting, snapshot.code, offered->version, {}});
          return;
        }
      }
      const auto state = snapshot.code.empty() ? CheckState::ok : CheckState::failed;
      const auto target = offered ? std::optional<Version>{offered->version}
        : incompatible ? std::optional<Version>{incompatible->version}
        : prepared ? std::optional<Version>{prepared->release.version}
        : visibleRetirement ? std::optional<Version>{ParseVersion(retiredVersion)} : std::nullopt;
      const auto preparedId = prepared && target == prepared->release.version
        ? std::optional<std::string>{prepared->consent.id} : std::nullopt;
      RecordCheck(snapshot, {attempt, now, CheckStage::check, state, snapshot.code,
        target, preparedId});
    });
  } catch (const std::exception& error) {
    const auto code = SafeCode(error);
    Finish(generation, [&](Snapshot& snapshot) {
      snapshot.state = "failed"; snapshot.code = code; ShowOffer(snapshot, {});
      const auto* prepared = !snapshot.preparedVersion.empty() && prepared_ ? &*prepared_ : nullptr;
      if (prepared && !preparedSetupPublished) snapshot.preparedCode = code;
      RecordCheck(snapshot, {attempt, clock_(), CheckStage::check, CheckState::failed, code,
        conflictingVersion ? conflictingVersion
          : prepared ? std::optional<Version>{prepared->release.version} : std::nullopt,
        prepared && (!conflictingVersion || *conflictingVersion == prepared->release.version)
          ? std::optional<std::string>{prepared->consent.id} : std::nullopt});
    });
  }
}
bool UpdateService::Download(const std::string& version, const std::string& offerId) {
  const auto requested = ParseVersion(version);
  std::lock_guard<std::mutex> command(command_);
  Release release; std::string bytes, attempt; uint64_t generation;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (stopped_) throw Failure("CANCELLED");
    if (busy_) throw Failure("BUSY");
    if (!policy_) throw Failure("UPDATE_NOT_CONFIGURED");
    if (snapshot_.code == "LEGACY_HELPER_UNSUPPORTED") throw Failure("LEGACY_HELPER_UNSUPPORTED");
    if (!pending_ || !artifacts_) throw Failure("STORAGE_IO");
    if (!restored_ || !catalog_ || snapshot_.state != "available" || !snapshot_.offer ||
        !(snapshot_.offer->version == requested) || snapshot_.offerId != offerId || offerId.empty())
      throw Failure("SOURCE_CHANGED");
    attempt = Utf8(Uuid());
    auto activeAttempt = attempt;
    release = *snapshot_.offer; bytes = catalog_->signedBytes;
    snapshot_.state = "downloading"; snapshot_.code.clear(); snapshot_.bytes = 0; snapshot_.total.reset();
    busy_ = true; committed_ = false; cancelled_.store(false); generation = ++generation_;
    activeAttempt_ = std::move(activeAttempt);
  }
  Launch([this, generation, release = std::move(release), bytes = std::move(bytes), attempt = std::move(attempt)]() mutable {
    DownloadWorker(generation, std::move(release), bytes, attempt);
  });
  return true;
}
void UpdateService::DownloadWorker(uint64_t generation, Release release, const std::string& catalog,
    const std::string& attempt, std::optional<int64_t> automatic) {
  try {
    const auto requireAuthority = [&] {
      if (stopped_ || cancelled_.load() || generation != generation_ ||
          (automatic && (!policyKnown_ || !HasAuthority(snapshot_.preferences, automatic))))
        throw Failure("CANCELLED");
    };
    { std::lock_guard<std::mutex> lock(mutex_); requireAuthority(); }
    const auto consentAt = clock_();
    const auto verified = ParseCatalog(catalog, *policy_, consentAt);
    FindConsented(verified, release, *policy_);
    const auto ready = pending_->Download(release, catalog, consentAt, *artifacts_, cancelled_, [&](const PendingConsent& consent, const PendingWrite& write) {
      std::lock_guard<std::mutex> lock(mutex_);
      if (automatic && !stopped_ && !cancelled_.load() && generation == generation_) RefreshPolicy();
      requireAuthority();
      write([&] {
        committed_ = true; snapshot_.state = "ready"; snapshot_.code.clear();
        snapshot_.bytes = release.setupSize; snapshot_.preparedVersion = release.version.text; snapshot_.preparedCode.clear();
        snapshot_.preparedId = consent.id; snapshot_.preparedAutomatic = automatic.has_value();
        projectedPolicyGeneration_ = automatic;
      });
    }, [&](uint64_t count, std::optional<uint64_t> total) {
      std::lock_guard<std::mutex> lock(mutex_);
      requireAuthority();
      if (count > release.setupSize || (total && *total != release.setupSize)) throw Failure("INVALID_ARTIFACT");
      snapshot_.bytes = count; snapshot_.total = total; snapshot_.state = count == release.setupSize ? "verifying" : "downloading";
    }, automatic);
    const CheckOutcome outcome{attempt, clock_(), CheckStage::verify, CheckState::ok, {}, release.version, ready.consent.id};
    Finish(generation, [&](Snapshot& snapshot) {
      prepared_ = ready; restored_ = true; ProjectPrepared();
      RestoreSuspendedPreparation();
      RecordCheck(snapshot, outcome);
    }, &outcome);
  } catch (const std::exception& error) {
    const auto code = SafeCode(error, "STORAGE_IO");
    const CheckOutcome outcome{attempt, clock_(), CheckStage::verify, CheckState::failed, code, release.version, {}};
    Finish(generation, [&](Snapshot& snapshot) {
      auto failed = outcome;
      if (!committed_ && snapshot.state != "verifying") failed.stage = CheckStage::download;
      if (committed_) {
        restored_ = false;
        prepared_.reset();
        suspendedPreparation_.reset();
        if (!snapshot.preparedId.empty()) snapshot.preparedCode = code;
      }
      if (!committed_ && (code == "LEGACY_HELPER_UNSUPPORTED" || (automatic && code == "AUTO_HELPER_UNSUPPORTED"))) {
        snapshot.state = "available";
        snapshot.code = code;
        try {
          if (!policyKnown_) RefreshPolicy();
          auto preferences = snapshot.preferences;
          preferences.unsupportedAutomaticSetup = SetupIdentity(release);
          store_.Save(preferences); snapshot.preferences = std::move(preferences);
        }
        catch (const std::exception&) { failed.code = "STORAGE_IO"; snapshot.code = failed.code; }
        RecordCheck(snapshot, std::move(failed));
        return;
      }
      snapshot.state = "failed"; snapshot.code = code;
      RecordCheck(snapshot, std::move(failed));
      // Keep a trusted offer available for presentation, never as a ready state.
    }, &outcome);
  }
}
void UpdateService::Cancel() {
  std::lock_guard<std::mutex> command(command_);
  std::lock_guard<std::mutex> lock(mutex_);
  if (!busy_ || committed_ || cancelled_.load()) return;
  cancelled_.store(true); ++generation_;
  FailActiveAttempt("CANCELLED", true);
}
void UpdateService::FailActiveAttempt(const char* code, bool deferWhenBusy) {
  const bool checking = snapshot_.state == "checking";
  const auto stage = checking ? CheckStage::check
    : snapshot_.state == "verifying" ? CheckStage::verify : CheckStage::download;
  const auto target = snapshot_.offer ? std::optional<Version>{snapshot_.offer->version}
    : checking && prepared_ && !snapshot_.preparedVersion.empty() ? std::optional<Version>{prepared_->release.version} : std::nullopt;
  const auto pendingId = prepared_ && !snapshot_.preparedVersion.empty() && target == prepared_->release.version
    ? std::optional<std::string>{prepared_->consent.id} : std::nullopt;
  snapshot_.state = "failed"; snapshot_.code = code; ShowOffer(snapshot_, {});
  if (activeAttempt_) {
    RecordCheck(snapshot_, {*activeAttempt_, clock_(), stage, CheckState::failed, code, target, pendingId}, deferWhenBusy);
    activeAttempt_.reset();
  }
}
void UpdateService::SetMode(UpdateMode mode) {
  std::lock_guard<std::mutex> command(command_);
  std::unique_lock<std::mutex> lock(mutex_);
  if (stopped_) throw Failure("CANCELLED");
  if (mode == UpdateMode::automatic && !policy_) throw Failure("UPDATE_NOT_CONFIGURED");
  if (!policyKnown_) RefreshPolicy();
  const bool enabling = mode == UpdateMode::automatic && snapshot_.preferences.mode != mode;
  const bool reconcile = mode == UpdateMode::automatic || snapshot_.preferences.policyGeneration > 0;
  auto preferences = WithUpdateMode(snapshot_.preferences, mode);
  if (schedule_ && reconcile && (enabling || mode != UpdateMode::automatic))
    preferences.schedulerCode = "SCHEDULER_UNAVAILABLE";
  try { store_.Save(preferences); }
  catch (...) { RefreshPolicy(); throw; }
  ProjectPolicy(std::move(preferences));
  lock.unlock();
  if (schedule_ && reconcile) ReconcileSchedule(mode, enabling);
}
void UpdateService::RetrySchedule() {
  std::lock_guard<std::mutex> command(command_);
  UpdateMode mode;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (stopped_) throw Failure("CANCELLED");
    if (!policyKnown_) RefreshPolicy();
    mode = snapshot_.preferences.mode;
    if (mode != UpdateMode::automatic && snapshot_.preferences.schedulerCode.empty()) throw Failure("SOURCE_CHANGED");
  }
  if (!schedule_) throw Failure("SCHEDULER_UNAVAILABLE");
  ReconcileSchedule(mode, true);
}
void UpdateService::ReconcileSchedule(UpdateMode mode, bool confirmExisting) {
  const bool enabled = mode == UpdateMode::automatic;
  const auto setCode = [&](const char* code) {
    auto preferences = snapshot_.preferences;
    if (preferences.schedulerCode == code) return;
    preferences.schedulerCode = code;
    try { store_.Save(preferences); }
    catch (...) { RefreshPolicy(); throw; }
    snapshot_.preferences = std::move(preferences);
  };
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!policyKnown_) RefreshPolicy();
    if (snapshot_.preferences.mode != mode) return;
    confirmExisting = confirmExisting || !snapshot_.preferences.schedulerCode.empty();
    // The request can leave a matching XML definition without a successful
    // registration. Keep that uncertainty durable across shutdown or a failed write.
    setCode("SCHEDULER_UNAVAILABLE");
  }
  try { schedule_(enabled, enabled && confirmExisting); }
  catch (const std::exception&) { return; }
  std::lock_guard<std::mutex> lock(mutex_);
  if (!policyKnown_) RefreshPolicy();
  if (snapshot_.preferences.mode == mode) setCode("");
}
void UpdateService::RefreshPolicy() {
  std::optional<Preferences> preferences;
  try { preferences = store_.Load(); EncodePreferences(*preferences); }
  catch (...) {
    ProjectPolicy({});
    throw Failure("STORAGE_IO");
  }
  ProjectPolicy(std::move(preferences));
}
void UpdateService::ProjectPolicy(std::optional<Preferences> preferences) {
  policyKnown_ = preferences.has_value();
  if (preferences) snapshot_.preferences = std::move(*preferences);
  const auto authorized = [&](std::optional<int64_t> generation) {
    return !generation || (policyKnown_ && HasAuthority(snapshot_.preferences, generation));
  };
  if (busy_ && !committed_ && !cancelled_.load() && !authorized(activePolicyGeneration_)) {
    cancelled_.store(true); ++generation_;
    FailActiveAttempt(policyKnown_ ? "CANCELLED" : "STORAGE_IO", true);
  }
  if (!authorized(projectedPolicyGeneration_)) {
    if (!policyKnown_)
      suspendedPreparation_ = SuspendedPreparation{snapshot_.preparedId, snapshot_.preparedCode, snapshot_.code,
        *projectedPolicyGeneration_, snapshot_.state == "ready"};
    projectedPolicyGeneration_.reset();
    snapshot_.preparedVersion.clear(); snapshot_.preparedCode.clear(); snapshot_.preparedId.clear();
    snapshot_.preparedAutomatic = false;
    if (snapshot_.state == "ready") {
      snapshot_.state = "idle"; snapshot_.code.clear(); ShowOffer(snapshot_, {});
    }
  }
  RestoreSuspendedPreparation();
}
void UpdateService::RestoreSuspendedPreparation() {
  if (!policyKnown_ || !suspendedPreparation_) return;
  const auto& suspended = *suspendedPreparation_;
  if (!HasAuthority(snapshot_.preferences, suspended.policyGeneration)) {
    suspendedPreparation_.reset();
    return;
  }
  if (!prepared_ || prepared_->consent.id != suspended.id) {
    // The durable publication can precede the worker returning its package.
    if (!busy_ || !committed_) suspendedPreparation_.reset();
    return;
  }
  ProjectPrepared();
  if (snapshot_.preparedId == suspended.id) {
    snapshot_.preparedCode = suspended.preparedCode;
    if (suspended.wasReady && snapshot_.state == "idle") {
      snapshot_.state = "ready";
      snapshot_.code = suspended.readyCode;
      ShowOffer(snapshot_, prepared_->release);
    }
  }
  suspendedPreparation_.reset();
}
void UpdateService::Defer() {
  std::lock_guard<std::mutex> command(command_);
  std::lock_guard<std::mutex> lock(mutex_);
  if (stopped_) throw Failure("CANCELLED");
  if (busy_) throw Failure("BUSY");
  if (!policyKnown_) RefreshPolicy();
  const auto now = clock_(); Timestamp(now);
  auto preferences = snapshot_.preferences;
  const auto scheduled = preferences.clockRecoveryUntil.value_or(
    preferences.lastAttempt ? Deadline(*preferences.lastAttempt, kHourSeconds) : 0);
  preferences.deferredUntil = scheduled > now ? scheduled : Deadline(now, kHourSeconds);
  store_.Save(preferences); snapshot_.preferences = preferences;
  snapshot_.state = "idle"; snapshot_.code.clear(); ShowOffer(snapshot_, {});
}
bool UpdateService::AcceptRestart(const std::string& version, const std::string& preparedId, std::string* automaticConsent) {
  return ValidateRestart(version, preparedId, automaticConsent, {}, nullptr);
}
std::optional<PendingConsent> UpdateService::ReserveAutomaticRestart(
    const std::string& version, const std::string& preparedId, int64_t policyGeneration) {
  PendingConsent consent{};
  if (!ValidateRestart(version, preparedId, nullptr, policyGeneration, &consent)) return std::nullopt;
  return consent;
}
bool UpdateService::ValidateRestart(const std::string& version, const std::string& preparedId,
    std::string* automaticConsent, std::optional<int64_t> policyGeneration, PendingConsent* selected) {
  const auto target = ParseVersion(version);
  std::lock_guard<std::mutex> command(command_);
  std::unique_lock<std::mutex> lock(mutex_);
  if (stopped_ || busy_ || !restored_ || !prepared_ || !snapshot_.preparedCode.empty() ||
      !(snapshot_.current < prepared_->release.version)) return false;
  if (policyGeneration && prepared_->consent.policyGeneration != policyGeneration) return false;
  if (prepared_->consent.policyGeneration) {
    if (!automaticConsent && !selected) return false;
    RefreshPolicy();
    if (!HasAuthority(snapshot_.preferences, prepared_->consent.policyGeneration) || !snapshot_.preparedCode.empty()) return false;
  }
  if (!(prepared_->release.version == target) ||
      prepared_->consent.id != preparedId || preparedId.empty())
    throw Failure("SOURCE_CHANGED");
  const auto consent = prepared_->consent;
  lock.unlock();
  try { pending_->ValidateSupportedSetup(consent); }
  catch (const std::exception& error) {
    const auto code = SafeCode(error, "STORAGE_IO");
    lock.lock();
    if (code == "LEGACY_HELPER_UNSUPPORTED" && !consent.policyGeneration) {
      snapshot_.preparedCode = code;
    } else if (consent.policyGeneration && code != "BUSY") {
      prepared_.reset();
      restored_ = false;
      suspendedPreparation_.reset();
      ProjectPrepared();
      snapshot_.code = code;
      if (snapshot_.state == "ready") {
        snapshot_.state = "failed";
        ShowOffer(snapshot_, {});
      }
    }
    throw;
  }
  lock.lock();
  if (stopped_) return false;
  if (selected) { *selected = consent; return true; }
  if (automaticConsent) *automaticConsent = consent.policyGeneration ? EncodePending(consent) : std::string{};
  stopped_ = true; ++generation_; return true;
}
void UpdateService::StopAdmission() {
  std::lock_guard<std::mutex> lock(mutex_);
  if (stopped_) return;
  stopped_ = true; ++generation_;
  if (busy_ && !committed_ && !cancelled_.load()) {
    cancelled_.store(true);
    FailActiveAttempt("CANCELLED", true);
  }
}
void UpdateService::Drain() { std::lock_guard<std::mutex> command(command_); if (worker_.joinable()) worker_.join(); }
bool UpdateService::TryDrain() {
  std::unique_lock<std::mutex> command(command_, std::try_to_lock); if (!command.owns_lock()) return false;
  if (worker_.joinable() && WaitForSingleObject(worker_.native_handle(), 0) != WAIT_OBJECT_0) return false;
  if (worker_.joinable()) worker_.join(); return true;
}
Release Revalidate(CatalogSource& source, const Policy& policy, const Release& consent, const std::atomic<bool>& cancelled,
    UpdateService::Clock clock, const std::string& retiredVersion) {
  const auto bytes = retiredVersion.empty() ? source.FetchFor(consent, cancelled)
    : source.FetchForExcluding(consent, retiredVersion, cancelled);
  if (cancelled.load()) throw Failure("CANCELLED");
  const auto catalog = ParseCatalog(bytes, policy, clock ? clock() : Now());
  return *FindConsented(catalog, consent, policy);
}
}  // namespace sd::updates
