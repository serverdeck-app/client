#include "update_resume.h"
#include "mcp_json.h"

#include <chrono>
#include <limits>
#include <string_view>

namespace sd::install {
namespace {
constexpr auto kRecord = L"update-resume.v1";
constexpr std::string_view kPrefix = "SDRESUME001\n";

[[noreturn]] void Invalid() { throw updates::Failure("RECOVERY_REQUIRED"); }
struct InvalidResumeRecord {};

const char* ModeName(ResumeMode mode) {
  switch (mode) {
    case ResumeMode::tray: return "tray";
    case ResumeMode::visibleOpen: return "visibleOpen";
    case ResumeMode::visibleSkip: return "visibleSkip";
  }
  Invalid();
}

ResumeMode ParseMode(const std::string& name) {
  for (const auto mode : {ResumeMode::tray, ResumeMode::visibleOpen, ResumeMode::visibleSkip}) {
    if (name == ModeName(mode)) return mode;
  }
  Invalid();
}

uint64_t Number(const mcp::Json& encoded) {
  const auto& text = encoded.string();
  uint64_t number = 0;
  const auto result = std::from_chars(text.data(), text.data() + text.size(), number);
  if (result.ec != std::errc() || result.ptr != text.data() + text.size()) Invalid();
  return number;
}

std::string Encode(const ResumeMarker& marker) {
  if (!mcp::CanonicalUuid(marker.attempt) || !mcp::CanonicalUuid(marker.commit) ||
      (!marker.skip && marker.attempt != marker.commit) || !marker.session.id || !marker.session.logon ||
      (marker.mode == ResumeMode::visibleOpen && marker.skip) ||
      (marker.mode == ResumeMode::visibleSkip && !marker.skip)) Invalid();
  mcp::Json::Object body{{"installation", EncodeInstallation(marker.installed)},
    {"session", std::to_string(marker.session.id)}, {"logon", std::to_string(marker.session.logon)},
    {"utc", std::to_string(marker.created.utc)}, {"uptime", std::to_string(marker.created.uptime)},
    {"mode", ModeName(marker.mode)}, {"attempt", marker.attempt}, {"commit", marker.commit}};
  if (marker.skip) {
    if (!marker.skip->policyGeneration || marker.skip->sid != marker.installed.sid) Invalid();
    body.emplace("skip", updates::EncodePending(*marker.skip));
  }
  auto record = std::string(kPrefix) + mcp::Encode(body) + '\n';
  if (record.size() > kRecordLimit) Invalid();
  return record;
}

ResumeMarker Decode(const std::string& record) {
  try {
    if (record.size() > kRecordLimit || record.size() <= kPrefix.size() ||
        record.compare(0, kPrefix.size(), kPrefix) || record.back() != '\n') Invalid();
    const auto body = mcp::Decode(record.substr(kPrefix.size(), record.size() - kPrefix.size() - 1));
    const auto session = Number(body.at("session"));
    if (session > std::numeric_limits<DWORD>::max()) Invalid();
    ResumeMarker marker{DecodeInstallation(body.at("installation").string()),
      {static_cast<DWORD>(session), Number(body.at("logon"))},
      {Number(body.at("utc")), Number(body.at("uptime"))},
      ParseMode(body.at("mode").string()), body.at("attempt").string(), body.at("commit").string(), {}};
    const auto skip = body.object().find("skip");
    if (skip != body.object().end()) marker.skip = updates::DecodePending(skip->second.string());
    if (Encode(marker) != record) Invalid();
    return marker;
  } catch (const std::exception&) {
    throw InvalidResumeRecord{};
  }
}

bool Expired(const ResumeMarker& marker, ResumeTime now) {
  return now.utc < marker.created.utc || now.utc - marker.created.utc >= 120 ||
    now.uptime < marker.created.uptime || now.uptime - marker.created.uptime >= 120'000;
}
}  // namespace

ResumeTime CurrentResumeTime() {
  const auto utc = std::chrono::duration_cast<std::chrono::seconds>(
    std::chrono::system_clock::now().time_since_epoch()).count();
  return {static_cast<uint64_t>(utc), GetTickCount64()};
}

ResumeStore::ResumeStore(const Paths& paths) : files_(paths) {}

void ResumeStore::Guard(Lease& lease) const {
  if (!lease.Owns(files_.roots(), true)) throw updates::Failure("OWNER_RUNNING");
}

std::optional<ResumeMarker> ResumeStore::Read() const {
  if (!files_.Exists(kRecord)) return {};
  const auto record = files_.ReadBoundedRecord(kRecord);
  if (!record) throw InvalidResumeRecord{};
  auto marker = Decode(*record);
  if (marker.installed.sid != Utf8(files_.roots().sid)) throw InvalidResumeRecord{};
  return marker;
}

ResumeRead ResumeStore::ReadActive(Lease& lease, ResumeTime now) {
  Guard(lease);
  try {
    auto marker = Read();
    if (marker && Expired(*marker, now)) {
      files_.Remove(kRecord);
      return {};
    }
    return {std::move(marker), false};
  } catch (const InvalidResumeRecord&) {
    files_.Remove(kRecord);
    return {{}, true};
  }
}

void ResumeStore::Publish(Lease& lease, const ResumeMarker& marker) {
  Guard(lease);
  if (marker.installed.sid != Utf8(files_.roots().sid)) Invalid();
  const auto record = Encode(marker);
  try {
    if (auto existing = Read()) {
      const bool active = !Expired(*existing, marker.created);
      existing->created = marker.created;
      if (Encode(*existing) != record) throw updates::Failure("BUSY");
      if (active) return;
    }
  } catch (const InvalidResumeRecord&) {
    files_.Remove(kRecord);
    Invalid();
  }
  files_.WriteRecord(kRecord, record);
}

bool ResumeStore::Remove(Lease& lease, const ResumeMarker& marker) {
  Guard(lease);
  try {
    const auto existing = Read();
    if (!existing || Encode(*existing) != Encode(marker)) return false;
  } catch (const InvalidResumeRecord&) {
    return false;
  }
  files_.Remove(kRecord);
  return true;
}

}  // namespace sd::install
