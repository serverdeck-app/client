#include "update_records.h"
#include "mcp_json.h"
#include <limits>
#include <string_view>

namespace sd::updates {
namespace {
constexpr auto kCheckRecord = L"data/update-check-outcome.v1";
constexpr auto kApplyRecord = L"update-apply-outcome.v1";
constexpr std::string_view kCheckPrefix = "SDCHECK001\n";
constexpr std::string_view kApplyPrefix = "SDAPPLY001\n";

[[noreturn]] void Invalid() { throw Failure("RECOVERY_REQUIRED"); }

template <typename Enum>
struct ValueName { Enum value; const char* text; };
constexpr ValueName<CheckStage> kCheckStages[]{
  {CheckStage::check, "check"}, {CheckStage::download, "download"},
  {CheckStage::verify, "verify"}, {CheckStage::handoff, "handoff"},
};
constexpr ValueName<CheckState> kCheckStates[]{
  {CheckState::ok, "ok"}, {CheckState::waiting, "waiting"}, {CheckState::failed, "failed"},
};
constexpr ValueName<ApplyState> kApplyStates[]{
  {ApplyState::waiting, "waiting"}, {ApplyState::applying, "applying"},
  {ApplyState::installed, "installed"}, {ApplyState::failed, "failed"},
};

template <typename Enum, size_t N>
const char* Name(Enum value, const ValueName<Enum> (&names)[N]) {
  for (const auto& entry : names) if (entry.value == value) return entry.text;
  Invalid();
}

template <typename Enum, size_t N>
Enum ParseName(const std::string& value, const ValueName<Enum> (&names)[N]) {
  for (const auto& entry : names) if (entry.text == value) return entry.value;
  Invalid();
}

void ValidateCode(const std::string& code, bool required, bool allowed) {
  if (code.empty()) {
    if (required) Invalid();
    return;
  }
  if (!allowed) Invalid();
  for (const auto* known : {"UPDATE_NOT_CONFIGURED", "NETWORK_UNAVAILABLE", "TIMEOUT", "CANCELLED",
      "SOURCE_UNTRUSTED", "SOURCE_EXPIRED", "SOURCE_CHANGED", "RELEASE_REVOKED",
      "RELEASE_INCOMPATIBLE", "INVALID_CATALOG", "INVALID_ARTIFACT", "DISK_SPACE", "OWNER_RUNNING",
      "OWNER_OTHER_LOGON", "BUSY", "STORAGE_IO", "RECOVERY_REQUIRED", "UNINSTALL_PARTIAL",
      "SCHEDULER_UNAVAILABLE", "AUTO_HELPER_UNSUPPORTED", "LEGACY_HELPER_UNSUPPORTED", "UPDATE_INTERRUPTED",
      "MANUAL_PENDING", "HANDOFF_FAILED", "GUI_LAUNCH_FAILED"}) {
    if (code == known) return;
  }
  Invalid();
}

int64_t Number(uint64_t number) {
  if (number > static_cast<uint64_t>(std::numeric_limits<int64_t>::max())) Invalid();
  return static_cast<int64_t>(number);
}

uint64_t Unsigned(const mcp::Json& number) {
  const auto value = number.integer();
  if (value < 0) Invalid();
  return static_cast<uint64_t>(value);
}

mcp::Json Body(const std::string& bytes, std::string_view prefix) {
  if (bytes.size() > install::kRecordLimit || bytes.size() <= prefix.size() || bytes.compare(0, prefix.size(), prefix) ||
      bytes.back() != '\n' || bytes.find('\r') != std::string::npos || bytes.find('\0') != std::string::npos) Invalid();
  return mcp::Decode(bytes.substr(prefix.size(), bytes.size() - prefix.size() - 1));
}

std::string OptionalString(const mcp::Json::Object& object, const char* name) {
  const auto entry = object.find(name);
  return entry == object.end() ? std::string() : entry->second.string();
}

std::string Encode(const CheckOutcome& value) {
  if (!mcp::CanonicalUuid(value.attempt) ||
      (value.target && !(ParseVersion(value.target->text) == *value.target)) ||
      (value.pendingId && (!value.target || !mcp::CanonicalUuid(*value.pendingId)))) Invalid();
  ValidateCode(value.code, value.state == CheckState::failed, value.state != CheckState::ok);
  mcp::Json::Object fields{{"attempt", value.attempt}, {"utc", Number(value.utc)},
    {"stage", Name(value.stage, kCheckStages)}, {"state", Name(value.state, kCheckStates)}};
  if (!value.code.empty()) fields.emplace("code", value.code);
  if (value.target) fields.emplace("version", value.target->text);
  if (value.pendingId) fields.emplace("pendingId", *value.pendingId);
  return std::string(kCheckPrefix) + mcp::Encode(fields) + '\n';
}

CheckOutcome DecodeCheck(const std::string& bytes) {
  try {
    const auto body = Body(bytes, kCheckPrefix);
    CheckOutcome value{body.at("attempt").string(), Unsigned(body.at("utc")),
      ParseName(body.at("stage").string(), kCheckStages), ParseName(body.at("state").string(), kCheckStates),
      OptionalString(body.object(), "code"), {}, {}};
    if (const auto version = OptionalString(body.object(), "version"); !version.empty()) value.target = ParseVersion(version);
    if (const auto id = OptionalString(body.object(), "pendingId"); !id.empty()) value.pendingId = id;
    if (Encode(value) != bytes) Invalid();
    return value;
  } catch (...) { Invalid(); }
}

std::string Encode(const ApplyOutcome& value, const std::string& sid) {
  install::EncodeInstallation({sid, value.target, value.app, value.setup, {}, {}});
  if (!mcp::CanonicalUuid(value.attempt) || !mcp::CanonicalUuid(value.consentId)) Invalid();
  ValidateCode(value.code, value.state == ApplyState::failed,
    value.state == ApplyState::failed || value.state == ApplyState::waiting);
  mcp::Json::Object fields{
    {"attempt", value.attempt}, {"consentId", value.consentId}, {"version", value.target.text},
    {"appSize", Number(value.app.size)}, {"appHash", value.app.hash},
    {"setupSize", Number(value.setup.size)}, {"setupHash", value.setup.hash},
    {"utc", Number(value.utc)}, {"state", Name(value.state, kApplyStates)}};
  if (!value.code.empty()) fields.emplace("code", value.code);
  return std::string(kApplyPrefix) + mcp::Encode(fields) + '\n';
}

ApplyOutcome DecodeApply(const std::string& bytes, const std::string& sid) {
  try {
    const auto body = Body(bytes, kApplyPrefix);
    ApplyOutcome value{body.at("attempt").string(), body.at("consentId").string(),
      ParseVersion(body.at("version").string()),
      {Unsigned(body.at("appSize")), body.at("appHash").string()},
      {Unsigned(body.at("setupSize")), body.at("setupHash").string()},
      Unsigned(body.at("utc")), ParseName(body.at("state").string(), kApplyStates), OptionalString(body.object(), "code")};
    if (Encode(value, sid) != bytes) Invalid();
    return value;
  } catch (...) { Invalid(); }
}
}  // namespace

OutcomeStore::OutcomeStore(const install::Paths& paths) : files_(paths) {}

std::optional<CheckOutcome> OutcomeStore::ReadCheck() const {
  if (!files_.Exists(kCheckRecord)) return {};
  return DecodeCheck(files_.ReadRecord(kCheckRecord));
}

std::optional<ApplyOutcome> OutcomeStore::ReadApply() const {
  if (!files_.Exists(kApplyRecord)) return {};
  return DecodeApply(files_.ReadRecord(kApplyRecord), Utf8(files_.roots().sid));
}

void OutcomeStore::Save(const CheckOutcome& value) {
  files_.WriteRecord(kCheckRecord, Encode(value));
}

void OutcomeStore::Save(const ApplyOutcome& value, install::Lease& lease) {
  if (!lease.Owns(files_.roots(), true)) throw Failure("BUSY");
  files_.WriteRecord(kApplyRecord, Encode(value, Utf8(files_.roots().sid)));
}

}  // namespace sd::updates
