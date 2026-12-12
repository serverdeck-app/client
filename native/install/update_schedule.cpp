#include "update_schedule.h"

#include <sddl.h>
#include <taskschd.h>
#include <wrl/client.h>
#include <array>
#include <limits>

namespace sd::install {
namespace {
using Microsoft::WRL::ComPtr;
constexpr wchar_t kArguments[] = L"--auto-update";
constexpr wchar_t kRepeat[] = L"PT1H";
constexpr wchar_t kUnlimited[] = L"PT0S";
constexpr uint64_t kMinute = 60 * 10000000ull;

[[noreturn]] void Unavailable() { throw updates::Failure("SCHEDULER_UNAVAILABLE"); }
void Require(HRESULT result) { if (FAILED(result)) Unavailable(); }

class Apartment {
 public:
  Apartment() { if (result_ != RPC_E_CHANGED_MODE) Require(result_); }
  ~Apartment() { if (SUCCEEDED(result_)) CoUninitialize(); }
 private:
  HRESULT result_ = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
};

class TaskString {
 public:
  explicit TaskString(const std::wstring& value) : value_(SysAllocString(value.c_str())) {
    if (!value_) Unavailable();
  }
  TaskString() = default;
  TaskString(const TaskString&) = delete;
  ~TaskString() { SysFreeString(value_); }
  BSTR get() const { return value_; }
  BSTR* receive() { return &value_; }
  std::wstring str() const { return value_ ? std::wstring(value_, SysStringLen(value_)) : std::wstring{}; }
 private:
  BSTR value_ = nullptr;
};

template<class Interface, class Value>
Value Get(Interface* object, HRESULT (STDMETHODCALLTYPE Interface::*read)(Value*)) {
  Value value{};
  Require((object->*read)(&value));
  return value;
}

template<class Interface, class Value>
ComPtr<Value> Get(Interface* object, HRESULT (STDMETHODCALLTYPE Interface::*read)(Value**)) {
  ComPtr<Value> value;
  Require((object->*read)(value.GetAddressOf()));
  if (!value) Unavailable();
  return value;
}

template<class Interface>
std::wstring Text(Interface* object, HRESULT (STDMETHODCALLTYPE Interface::*read)(BSTR*)) {
  TaskString value;
  Require((object->*read)(value.receive()));
  return value.str();
}

bool SameAccount(const std::wstring& account, const std::wstring& sid) {
  if (account == sid) return true;
  if (account.empty() || account.size() > 256 || account.find(L'\0') != std::wstring::npos) return false;
  PSID expected = nullptr;
  if (!ConvertStringSidToSidW(sid.c_str(), &expected)) return false;
  std::array<BYTE, SECURITY_MAX_SID_SIZE> resolved{};
  std::array<wchar_t, 256> domain{};
  DWORD sidSize = static_cast<DWORD>(resolved.size()), domainSize = static_cast<DWORD>(domain.size());
  SID_NAME_USE kind{};
  const bool match = LookupAccountNameW(nullptr, account.c_str(), resolved.data(), &sidSize, domain.data(), &domainSize, &kind) &&
    kind == SidTypeUser && EqualSid(expected, resolved.data());
  LocalFree(expected);
  return match;
}

bool SamePath(const std::wstring& stored, const std::filesystem::path& expected) {
  const auto& canonical = expected.native();
  return stored.size() == canonical.size() &&
    CompareStringOrdinal(stored.c_str(), static_cast<int>(stored.size()), canonical.c_str(), static_cast<int>(canonical.size()), TRUE) == CSTR_EQUAL;
}

bool OwnsTask(ITaskDefinition* definition, const UpdateTask& task) {
  auto principal = Get(definition, &ITaskDefinition::get_Principal);
  const bool ownPrincipal = SameAccount(Text(principal.Get(), &IPrincipal::get_UserId), task.sid) &&
    Get(principal.Get(), &IPrincipal::get_LogonType) == TASK_LOGON_INTERACTIVE_TOKEN &&
    Get(principal.Get(), &IPrincipal::get_RunLevel) == TASK_RUNLEVEL_LUA;
  if (!ownPrincipal) return false;
  auto actions = Get(definition, &ITaskDefinition::get_Actions);
  if (Get(actions.Get(), &IActionCollection::get_Count) != 1) return false;
  ComPtr<IAction> action;
  Require(actions->get_Item(1, &action));
  if (Get(action.Get(), &IAction::get_Type) != TASK_ACTION_EXEC) return false;
  ComPtr<IExecAction> exec;
  Require(action.As(&exec));
  return SamePath(Text(exec.Get(), &IExecAction::get_Path), task.executable) &&
    SamePath(Text(exec.Get(), &IExecAction::get_WorkingDirectory), task.directory) &&
    Text(exec.Get(), &IExecAction::get_Arguments) == kArguments;
}

bool ZeroDuration(const std::wstring& duration) {
  // The scheduler has already validated the grammar of these ISO durations.
  return duration.find(L'0') != std::wstring::npos && duration.find_first_of(L"123456789") == std::wstring::npos;
}
bool MatchesSchedule(ITaskDefinition* definition, const UpdateTask& task, UpdateTaskTimes& times) {
  auto settings = Get(definition, &ITaskDefinition::get_Settings);
  if (Get(settings.Get(), &ITaskSettings::get_MultipleInstances) != TASK_INSTANCES_IGNORE_NEW ||
      Get(settings.Get(), &ITaskSettings::get_Enabled) != VARIANT_TRUE ||
      Get(settings.Get(), &ITaskSettings::get_StartWhenAvailable) != VARIANT_TRUE ||
      Get(settings.Get(), &ITaskSettings::get_WakeToRun) != VARIANT_FALSE ||
      Get(settings.Get(), &ITaskSettings::get_RunOnlyIfIdle) != VARIANT_FALSE ||
      Get(settings.Get(), &ITaskSettings::get_RunOnlyIfNetworkAvailable) != VARIANT_FALSE ||
      Get(settings.Get(), &ITaskSettings::get_AllowHardTerminate) != VARIANT_FALSE ||
      Get(settings.Get(), &ITaskSettings::get_DisallowStartIfOnBatteries) != VARIANT_FALSE ||
      Get(settings.Get(), &ITaskSettings::get_StopIfGoingOnBatteries) != VARIANT_FALSE ||
      !ZeroDuration(Text(settings.Get(), &ITaskSettings::get_ExecutionTimeLimit))) return false;
  auto triggers = Get(definition, &ITaskDefinition::get_Triggers);
  if (Get(triggers.Get(), &ITriggerCollection::get_Count) != 2) return false;
  const auto noDelay = [](const std::wstring& delay) { return delay.empty() || ZeroDuration(delay); };
  bool logon = false, time = false;
  for (LONG index = 1; index <= 2; ++index) {
    ComPtr<ITrigger> trigger;
    Require(triggers->get_Item(index, &trigger));
    if (Get(trigger.Get(), &ITrigger::get_Enabled) != VARIANT_TRUE ||
        !ZeroDuration(Text(trigger.Get(), &ITrigger::get_ExecutionTimeLimit)) ||
        !Text(trigger.Get(), &ITrigger::get_EndBoundary).empty()) return false;
    auto repetition = Get(trigger.Get(), &ITrigger::get_Repetition);
    const auto interval = Text(repetition.Get(), &IRepetitionPattern::get_Interval);
    if (!Text(repetition.Get(), &IRepetitionPattern::get_Duration).empty() ||
        Get(repetition.Get(), &IRepetitionPattern::get_StopAtDurationEnd) != VARIANT_FALSE) return false;
    const auto kind = Get(trigger.Get(), &ITrigger::get_Type);
    if (kind == TASK_TRIGGER_LOGON) {
      ComPtr<ILogonTrigger> login;
      Require(trigger.As(&login));
      logon = interval.empty() && SameAccount(Text(login.Get(), &ILogonTrigger::get_UserId), task.sid) &&
        Text(trigger.Get(), &ITrigger::get_StartBoundary).empty() && noDelay(Text(login.Get(), &ILogonTrigger::get_Delay));
    } else if (kind == TASK_TRIGGER_TIME) {
      ComPtr<ITimeTrigger> timed;
      Require(trigger.As(&timed));
      times.firstRunUtc = Text(trigger.Get(), &ITrigger::get_StartBoundary);
      time = interval == kRepeat && !times.firstRunUtc.empty() &&
        noDelay(Text(timed.Get(), &ITimeTrigger::get_RandomDelay));
    }
  }
  auto registration = Get(definition, &ITaskDefinition::get_RegistrationInfo);
  times.registeredUtc = Text(registration.Get(), &IRegistrationInfo::get_Date);
  return logon && time && ValidUpdateTaskTimes(times);
}

std::wstring EscapeXml(const std::wstring& input) {
  std::wstring escaped;
  for (const wchar_t c : input) {
    switch (c) {
      case L'&': escaped += L"&amp;"; break;
      case L'<': escaped += L"&lt;"; break;
      case L'>': escaped += L"&gt;"; break;
      default: escaped += c;
    }
  }
  return escaped;
}

bool MissingTask(HRESULT result) { return result == HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND); }

class WindowsScheduler final : public UpdateTaskScheduler {
 public:
  WindowsScheduler() {
    ComPtr<ITaskService> scheduler;
    Require(CoCreateInstance(CLSID_TaskScheduler, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&scheduler)));
    const VARIANT empty{};
    Require(scheduler->Connect(empty, empty, empty, empty));
    Require(scheduler->GetFolder(TaskString(L"\\").get(), &folder_));
  }

  ObservedUpdateTask Inspect(const UpdateTask& task) override {
    ComPtr<IRegisteredTask> current;
    const auto result = folder_->GetTask(TaskString(task.name).get(), &current);
    if (MissingTask(result)) return {};
    Require(result);
    ComPtr<ITaskDefinition> definition;
    Require(current->get_Definition(&definition));
    if (!OwnsTask(definition.Get(), task)) return {UpdateTaskState::foreign, {}};
    UpdateTaskTimes times;
    const auto state = MatchesSchedule(definition.Get(), task, times) ? UpdateTaskState::matching : UpdateTaskState::owned;
    return {state, std::move(times)};
  }

  void Register(const UpdateTask& task, const UpdateTaskTimes& times, bool replace) override {
    const VARIANT empty{};
    const TaskString sid(task.sid);
    VARIANT user{};
    user.vt = VT_BSTR;
    user.bstrVal = sid.get();
    ComPtr<IRegisteredTask> registered;
    const auto result = folder_->RegisterTask(TaskString(task.name).get(), TaskString(EncodeUpdateTask(task, times)).get(),
      replace ? TASK_UPDATE : TASK_CREATE, user, empty, TASK_LOGON_INTERACTIVE_TOKEN, empty, &registered);
    // Positive scheduler codes can report a partially registered task.
    if (result != S_OK) Unavailable();
  }

  void Remove(const UpdateTask& task) override {
    const auto result = folder_->DeleteTask(TaskString(task.name).get(), 0);
    if (!MissingTask(result)) Require(result);
  }
 private:
  Apartment apartment_;
  ComPtr<ITaskFolder> folder_;
};

std::wstring UtcText(FILETIME now, uint64_t offset) {
  ULARGE_INTEGER ticks{};
  ticks.LowPart = now.dwLowDateTime;
  ticks.HighPart = now.dwHighDateTime;
  if (ticks.QuadPart > std::numeric_limits<uint64_t>::max() - offset) Unavailable();
  ticks.QuadPart += offset;
  const FILETIME first{ticks.LowPart, ticks.HighPart};
  SYSTEMTIME utc{};
  if (!FileTimeToSystemTime(&first, &utc) || utc.wYear > 9999) Unavailable();
  std::array<wchar_t, 21> formatted{};
  if (swprintf_s(formatted.data(), formatted.size(), L"%04u-%02u-%02uT%02u:%02u:%02uZ",
      static_cast<unsigned>(utc.wYear), static_cast<unsigned>(utc.wMonth), static_cast<unsigned>(utc.wDay),
      static_cast<unsigned>(utc.wHour), static_cast<unsigned>(utc.wMinute), static_cast<unsigned>(utc.wSecond)) != 20) Unavailable();
  return formatted.data();
}

struct UtcInstant { int64_t seconds; std::wstring fraction; };

std::optional<UtcInstant> ParseUtc(const std::wstring& text) {
  if (text.size() < 20 || text[4] != L'-' || text[7] != L'-' || text[10] != L'T' || text[13] != L':' || text[16] != L':') return {};
  size_t zone = 19;
  std::wstring fraction;
  if (text[19] == L'.') {
    zone = text.find_first_not_of(L"0123456789", 20);
    if (zone == std::wstring::npos || zone == 20) return {};
    fraction = text.substr(20, zone - 20);
    const auto significant = fraction.find_last_not_of(L'0');
    fraction.resize(significant == std::wstring::npos ? 0 : significant + 1);
  }
  const auto number = [&](size_t start, size_t count) -> WORD {
    unsigned value = 0;
    for (size_t i = start; i < start + count; ++i) {
      if (text[i] < L'0' || text[i] > L'9') return 0xffff;
      value = value * 10 + static_cast<unsigned>(text[i] - L'0');
    }
    return static_cast<WORD>(value);
  };
  int offsetSeconds = 0;
  if (text.substr(zone) != L"Z") {
    if (text.size() - zone != 6 || (text[zone] != L'+' && text[zone] != L'-') || text[zone + 3] != L':') return {};
    const auto hours = number(zone + 1, 2), minutes = number(zone + 4, 2);
    if (hours > 14 || minutes > 59 || (hours == 14 && minutes != 0)) return {};
    offsetSeconds = hours * 3600 + minutes * 60;
    if (text[zone] == L'-') offsetSeconds = -offsetSeconds;
  }
  const SYSTEMTIME utc{number(0, 4), number(5, 2), 0, number(8, 2), number(11, 2), number(14, 2), number(17, 2), 0};
  FILETIME encoded{};
  if (utc.wYear > 9999 || !SystemTimeToFileTime(&utc, &encoded)) return {};
  const auto ticks = (static_cast<uint64_t>(encoded.dwHighDateTime) << 32) | encoded.dwLowDateTime;
  return UtcInstant{static_cast<int64_t>(ticks / 10000000ull) - offsetSeconds, std::move(fraction)};
}
}  // namespace

bool ValidUpdateTaskTimes(const UpdateTaskTimes& times) {
  const auto registered = ParseUtc(times.registeredUtc), starts = ParseUtc(times.firstRunUtc);
  return registered && starts && starts->seconds >= registered->seconds && starts->seconds - registered->seconds == 60 &&
    starts->fraction == registered->fraction;
}

std::wstring EncodeUpdateTask(const UpdateTask& task, const UpdateTaskTimes& times) {
  const auto sid = EscapeXml(task.sid);
  return L"<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">"
    L"<RegistrationInfo><Date>" + EscapeXml(times.registeredUtc) + L"</Date></RegistrationInfo>"
    L"<Triggers><LogonTrigger><ExecutionTimeLimit>" + kUnlimited + L"</ExecutionTimeLimit><UserId>" + sid + L"</UserId></LogonTrigger>"
    L"<TimeTrigger><Repetition><Interval>" + kRepeat + L"</Interval><StopAtDurationEnd>false</StopAtDurationEnd>"
    L"</Repetition><StartBoundary>" + EscapeXml(times.firstRunUtc) + L"</StartBoundary><ExecutionTimeLimit>" + kUnlimited +
    L"</ExecutionTimeLimit></TimeTrigger></Triggers>"
    L"<Principals><Principal id=\"Owner\"><UserId>" + sid + L"</UserId>"
    L"<LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>"
    L"<Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>"
    L"<DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>"
    L"<AllowHardTerminate>false</AllowHardTerminate><StartWhenAvailable>true</StartWhenAvailable>"
    L"<Enabled>true</Enabled><RunOnlyIfIdle>false</RunOnlyIfIdle><RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>"
    L"<WakeToRun>false</WakeToRun><ExecutionTimeLimit>" + kUnlimited + L"</ExecutionTimeLimit></Settings>"
    L"<Actions Context=\"Owner\"><Exec><Command>" + EscapeXml(task.executable.wstring()) + L"</Command><Arguments>" + kArguments +
    L"</Arguments><WorkingDirectory>" + EscapeXml(task.directory.wstring()) + L"</WorkingDirectory></Exec></Actions></Task>";
}

void ReconcileUpdateTask(const Paths& paths, bool enabled, UpdateTaskScheduler& scheduler, FILETIME now, bool revalidate) {
  paths.Validate();
  const UpdateTask task{L"ServerDeck AutoUpdate " + paths.sid, paths.sid, paths.install / L"ServerDeck.exe", paths.install};
  const auto current = scheduler.Inspect(task);
  if (current.state == UpdateTaskState::foreign) Unavailable();
  if (enabled) {
    if (current.state == UpdateTaskState::matching && !revalidate) return;
    const auto verified = scheduler.Inspect(task);
    if (verified.state == UpdateTaskState::foreign) Unavailable();
    if (verified.state == UpdateTaskState::matching && !revalidate) return;
    const auto times = verified.state == UpdateTaskState::matching ? verified.times : UpdateTaskTimes{UtcText(now, 0), UtcText(now, kMinute)};
    scheduler.Register(task, times, verified.state != UpdateTaskState::missing);
    if (scheduler.Inspect(task).state != UpdateTaskState::matching) Unavailable();
  } else {
    if (current.state == UpdateTaskState::missing) return;
    const auto verified = scheduler.Inspect(task).state;
    if (verified == UpdateTaskState::foreign) Unavailable();
    if (verified == UpdateTaskState::missing) return;
    scheduler.Remove(task);
    if (scheduler.Inspect(task).state != UpdateTaskState::missing) Unavailable();
  }
}

void ReconcileWindowsUpdateTask(const Paths& paths, bool enabled, bool revalidate) {
  WindowsScheduler scheduler;
  FILETIME now{};
  GetSystemTimeAsFileTime(&now);
  ReconcileUpdateTask(paths, enabled, scheduler, now, revalidate);
}

}  // namespace sd::install
