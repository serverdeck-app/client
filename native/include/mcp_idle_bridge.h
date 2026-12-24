#pragma once
#include "mcp_boundary.h"
#include "release_catalog.h"
#include <algorithm>
#include <optional>
#include <set>
#include <condition_variable>
#include <deque>

namespace sd::mcp {
// Zero is a settled clean EOF, not the absence of a failure. Cancellation IO
// errors arriving after EOF must not overwrite that first termination reason.
class BridgeOutcome {
 public:
  void Finish(int code) { int expected = -1; code_.compare_exchange_strong(expected, code); }
  int code() const { return code_.load(); }
 private:
  std::atomic<int> code_{-1};
};
// The caller locks input queues; OutputFrames owns its own lock. Limits include
// the newline and apply to queued bytes, not just the number of frames.
struct BridgeIdentity {
  static std::optional<std::string> Id(const Json& id) {
    if (const auto* value = std::get_if<std::string>(&id.value)) {
      size_t units = 0;
      for (const auto c : *value) { const auto byte = static_cast<unsigned char>(c); if ((byte & 0xc0) != 0x80) units += byte >= 0xf0 ? 2 : 1; }
      if (units <= 128) return "s" + *value;
    }
    double number = 0;
    if (const auto* integer = std::get_if<int64_t>(&id.value)) number = static_cast<double>(*integer);
    else if (const auto* real = std::get_if<double>(&id.value)) number = *real;
    else return std::nullopt;
    if (std::isfinite(number) && std::abs(number) <= 9007199254740991.0 && std::trunc(number) == number)
      return "n" + std::to_string(static_cast<int64_t>(number));
    return std::nullopt;
  }
  static bool ValidFrame(const Json::Object& object) {
    if (!object.count("jsonrpc") || Encode(object.at("jsonrpc")) != "\"2.0\"" ||
        !object.count("method") || !std::holds_alternative<std::string>(object.at("method").value)) return false;
    for (const auto& [key, value] : object) {
      if (key != "jsonrpc" && key != "method" && key != "id" && key != "params") return false;
      if (key == "params" && !std::holds_alternative<Json::Object>(value.value)) return false;
    }
    return true;
  }
  static std::optional<std::string> Cancellation(const Json& msg) {
    const auto& object = msg.object();
    if (!ValidFrame(object) || object.count("id") ||
        msg.at("method").string() != "notifications/cancelled" || !object.count("params")) return std::nullopt;
    const auto& params = msg.at("params").object();
    return params.count("requestId") ? Id(params.at("requestId")) : std::nullopt;
  }
};
class BridgeFrames {
 public:
  bool empty() const { return frames_.empty(); }
  void Push(const std::string& frame) {
    if (frames_.size() >= 16 || frame.size() + 1 > kFrameBytes - bytes_) throw BoundaryFailure{23};
    frames_.push_back(frame); bytes_ += frame.size() + 1;
  }
  std::string Pop() {
    auto frame = std::move(frames_.front()); frames_.pop_front(); bytes_ -= frame.size() + 1; return frame;
  }
  void Clear() { frames_.clear(); bytes_ = 0; }
  bool Cancelled(const Json& id) const {
    for (const auto& frame : frames_) {
      try {
        const auto msg = Decode(frame).at("payload");
        const auto key = BridgeIdentity::Cancellation(msg);
        if (key && key == BridgeIdentity::Id(id)) return true;
      } catch (...) { /* Invalid requests are handled by the router. */ }
    }
    return false;
  }
 private:
  std::deque<std::string> frames_;
  size_t bytes_ = 0;
};
class OutputFrames {
 public:
  void Push(const std::string& frame) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (stopped_) return;
    frames_.Push(frame); ready_.notify_one();
  }
  void Stop() {
    std::lock_guard<std::mutex> lock(mutex_);
    stopped_ = true; frames_.Clear(); ready_.notify_all();
  }
  void Drain() {
    std::unique_lock<std::mutex> lock(mutex_);
    ready_.wait_for(lock, std::chrono::seconds(1), [&] { return stopped_ || (frames_.empty() && !writing_); });
  }
  void Run(const std::function<void(const std::string&)>& write) {
    for (;;) {
      std::string frame;
      {
        std::unique_lock<std::mutex> lock(mutex_);
        ready_.wait(lock, [&] { return stopped_ || !frames_.empty(); });
        if (stopped_) return;
        frame = frames_.Pop(); writing_ = true;
      }
      // Never hold the queue lock across externally blocked/cancellable IO.
      write(frame);
      { std::lock_guard<std::mutex> lock(mutex_); writing_ = false; ready_.notify_all(); }
    }
  }
 private:
  std::mutex mutex_;
  std::condition_variable ready_;
  BridgeFrames frames_;
  bool stopped_ = false, writing_ = false;
};
// Retain the initialization and bounded, explicitly replayable pending reads.
// Mutating requests retain only the public request ID.
struct IdleBridgePorts {
  std::function<int64_t()> connect;
  std::function<void()> disconnect;
  std::function<void(const std::string&)> send, output;
  std::function<std::string()> receive;
  std::function<uint64_t()> now;
  std::function<bool(const Json&)> cancelled = {};
  std::function<void(bool)> recovering = {};
  std::function<bool(uint32_t)> waitForOwner = {};
};
class IdleBridge : private BridgeIdentity {
 public:
  static constexpr uint64_t idleMs = 300000;
  explicit IdleBridge(IdleBridgePorts ports) : ports_(std::move(ports)) {}
  void Connect() {
    const auto version = ports_.connect();
    if (grantVersion_ && grantVersion_ != version) throw BoundaryFailure{22};
    grantVersion_ = version; connected_ = true; Touch();
  }
  bool connected() const { return connected_; }
  bool Park() {
    if (!connected_ || !pending_.empty() || ports_.now() - lastActivity_ < idleMs) return false;
    // A half-initialized client cannot be transparently resumed.
    if (!initialized_) throw BoundaryFailure{23};
    ports_.disconnect(); connected_ = false; return true;
  }
  void Input(const std::string& envelope) {
    Touch();
    if (envelope.size() >= kFrameBytes) throw BoundaryFailure{23};
    const auto payload = Decode(envelope).at("payload");
    const auto& object = payload.object();
    const auto request = Request(object);
    if (request && seen_.count(*request)) {
      ports_.output(Encode(Json::Object{{"jsonrpc","2.0"},{"id",object.at("id")},
        {"error",Json::Object{{"code",-32600},{"message","INVALID_REQUEST"}}}})); return;
    }
    if (request && seen_.size() >= 10000) {
      ports_.output(Encode(Json::Object{{"jsonrpc","2.0"},{"id",object.at("id")},
        {"error",Json::Object{{"code",-32000},{"message","SESSION_LIMIT"}}}})); throw BoundaryFailure{23};
    }
    if (!connected_) {
      try { Resume(); FinishRecovery(); }
      catch (const BoundaryFailure& failure) {
        if (request) {
          seen_.insert(*request);
          Error(object.at("id"), Failure(failure.code));
        }
        if (ParkUnavailable(failure.code)) return;
        throw;
      } catch (...) {
        if (request) Error(object.at("id"), "MCP_PROTOCOL");
        throw BoundaryFailure{23};
      }
    }
    if (request) {
      // The input worker may have queued both a request and its cancellation
      // while a different request was restoring the pipe.
      if (initialized_ && ports_.cancelled && ports_.cancelled(object.at("id"))) {
        seen_.insert(*request);
        Error(object.at("id"), "REQUEST_CANCELLED", -32800);
        return;
      }
      if (pending_.size() >= 16) throw BoundaryFailure{23};
      seen_.insert(*request);
      auto& item = pending_[*request];
      item.id = object.at("id");
      // Every admitted read is replayable. At most 16 pending frames of
      // 2 MiB each, separate from the bounded input/output queues.
      if (Replayable(payload)) item.read = envelope;
      if (object.at("method").string() == "initialize") {
        if (envelope.size() + 1 > kFrameBytes - initializationBytes_) throw BoundaryFailure{23};
        initializationRequests_[*request] = envelope; initializationBytes_ += envelope.size() + 1;
      }
    }
    if (const auto key = Cancellation(payload); key && pending_.count(*key)) {
      pending_.at(*key).cancelled = true;
    }
    try { ports_.send(envelope); }
    catch (const EndOfStream&) { Recover(); return; }
    if (ValidFrame(object) && !object.count("id") && object.count("method") &&
        std::holds_alternative<std::string>(object.at("method").value) &&
        object.at("method").string() == "notifications/initialized" && !initialization_.empty()) initialized_ = true;
  }
  void Output(const std::string& envelope) {
    Touch();
    const auto payload = Unwrap(envelope);
    const auto& object = payload.object();
    if (object.count("id")) {
      const auto key = Id(object.at("id"));
      if (key) {
        auto it = pending_.find(*key);
        if (it != pending_.end()) {
          if (object.count("error") && object.at("error").object().count("message") &&
              Encode(payload.at("error").at("message")) == "\"MCP_SESSION_EXPIRED\"") {
            Recover(); return;
          }
          Forget(it);
        }
        const auto init = initializationRequests_.find(*key);
        if (init != initializationRequests_.end()) {
          if (object.count("result")) {
            signature_ = Signature(payload); initialization_ = init->second;
          }
          initializationBytes_ -= init->second.size() + 1;
          initializationRequests_.erase(init);
        }
      }
    }
    ports_.output(Encode(payload));
  }
  void Recover() {
    if (!initialized_) throw BoundaryFailure{20};
    ports_.disconnect(); connected_ = false;
    for (auto it = pending_.begin(); it != pending_.end();) {
      auto& p = it->second;
      if (p.read.empty()) Error(p.id, "REQUEST_OUTCOME_UNKNOWN");
      else if (Cancelled(p)) Error(p.id, "REQUEST_CANCELLED", -32800);
      else if (p.retried) Error(p.id, "APP_UNAVAILABLE");
      else { ++it; continue; }
      Forget(it++);
    }
    initializationRequests_.clear(); initializationBytes_ = 0;
    if (pending_.empty()) return;
    try {
      Resume();
      for (auto it = pending_.begin(); it != pending_.end();) {
        auto& p = it->second;
        if (Cancelled(p)) {
          Error(p.id, "REQUEST_CANCELLED", -32800); Forget(it++); continue;
        }
        CheckRecoveryTime();
        p.retried = true;
        ports_.send(p.read);
        ++it;
      }
      FinishRecovery();
    } catch (const BoundaryFailure& failure) {
      FailReads(Failure(failure.code));
      if (!ParkUnavailable(failure.code)) throw;
    } catch (const EndOfStream&) {
      FailReads("APP_UNAVAILABLE");
      ParkUnavailable(20);
    } catch (...) {
      FailReads("MCP_PROTOCOL"); throw BoundaryFailure{23};
    }
  }
 private:
  struct Pending { Json id; std::string read; bool retried = false, cancelled = false; };
  using Requests = std::map<std::string, Pending>;
  Requests pending_;
  uint64_t recoveryStarted_ = 0;
  bool Cancelled(const Pending& p) const {
    return p.cancelled || (ports_.cancelled && ports_.cancelled(p.id));
  }
  void Forget(Requests::iterator it) {
    pending_.erase(it);
  }
  static const char* Failure(int code) {
    switch (code) {
      case 21: return "PEER_REJECTED";
      case 22: return "AUTH_REQUIRED";
      case 23: return "MCP_PROTOCOL";
      case 24: return "MCP_SESSION_LIMIT";
      case 25: return "APP_NOT_RUNNING";
      case 26: return "REINITIALIZE_REQUIRED";
      default: return "APP_UNAVAILABLE";
    }
  }
  void Error(const Json& id, const char* message, int code = -32000) {
    ports_.output(Encode(Json::Object{{"jsonrpc","2.0"},{"id",id},
      {"error",Json::Object{{"code",code},{"message",message}}}}));
  }
  void FailReads(const char* message) {
    while (!pending_.empty()) {
      Error(pending_.begin()->second.id, message); Forget(pending_.begin());
    }
  }
  static bool Replayable(const Json& payload) {
    const auto& method = payload.at("method").string();
    if (method == "ping") return true;
    if (method == "tools/list") return !payload.object().count("params") || !payload.at("params").object().count("cursor");
    if (method != "tools/call") return false;
    try {
      const auto& params = payload.at("params");
      const auto& name = params.at("name").string();
      static const std::set<std::string> reads{
        "profiles.list","profiles.get","connections.get","system.status","system.capabilities",
        "system.sessions","system.diagnostics","commands.get","commands.list","commands.output"};
      return reads.count(name) || (name == "fleet.snapshot" && !params.at("arguments").object().count("cursor"));
    } catch (...) { return false; }
  }
  IdleBridgePorts ports_;
  bool connected_ = false, initialized_ = false;
  uint64_t lastActivity_ = 0;
  int64_t grantVersion_ = 0;
  std::set<std::string> seen_;
  std::map<std::string, std::string> initializationRequests_;
  size_t initializationBytes_ = 0;
  std::string initialization_, signature_;
  void Touch() { lastActivity_ = ports_.now(); }
  static Json Unwrap(const std::string& envelope) {
    const auto frame = Decode(envelope);
    if (frame.object().size() != 2 || frame.at("kind").string() != "mcp") InvalidJson();
    frame.at("payload").object(); return frame.at("payload");
  }
  // Keep the entire negotiated result. Only the release may advance, and
  // only with an explicit, stable registry contract from ServerDeck.
  static std::string Signature(const Json& response) {
    const auto& result = response.at("result");
    if (!result.object().count("protocolVersion") || !result.object().count("capabilities")) InvalidJson();
    return Encode(result);
  }
  std::string RestoreResult(const std::string& envelope) const {
    try {
      const auto response = Unwrap(envelope);
      const auto& fields = response.object();
      if (fields.size() != 3 || response.at("jsonrpc").string() != "2.0" ||
          Encode(response.at("id")) != Encode(Decode(initialization_).at("payload").at("id")))
        InvalidJson();
      if (fields.count("error")) {
        const auto& error = response.at("error");
        if (!std::holds_alternative<int64_t>(error.at("code").value) ||
            !std::holds_alternative<std::string>(error.at("message").value)) InvalidJson();
        throw BoundaryFailure{26};
      }
      const auto& result = response.at("result");
      if (!std::holds_alternative<std::string>(result.at("protocolVersion").value) ||
          !std::holds_alternative<Json::Object>(result.at("capabilities").value)) InvalidJson();
      return Encode(result);
    } catch (const BoundaryFailure&) { throw; }
    catch (...) { throw BoundaryFailure{23}; }
  }
  bool Compatible(const std::string& next) const {
    if (next == signature_) return true;
    try {
      auto previous = Decode(signature_).object();
      auto current = Decode(next).object();
      if (current.at("protocolVersion").string() != "2025-11-25" ||
          current.at("_meta").at("serverdeck/contractVersion").integer() <= 0 ||
          current.at("serverInfo").at("name").string() != "ServerDeck") return false;
      const auto release = [](Json::Object& result) {
        auto& info = std::get<Json::Object>(result.at("serverInfo").value);
        auto version = updates::ParseVersion(info.at("version").string());
        info.erase("version");
        return version;
      };
      return release(previous) < release(current) && Encode(previous) == Encode(current);
    } catch (...) { return false; }
  }
  bool ParkUnavailable(int code) {
    if (code != 20 && code != 25) return false;
    ports_.disconnect(); connected_ = false;
    if (ports_.recovering) ports_.recovering(false);
    return true;
  }
  static std::optional<std::string> Request(const Json::Object& object) {
    if (!ValidFrame(object) || !object.count("id")) return std::nullopt;
    return Id(object.at("id"));
  }
  void Resume() {
    recoveryStarted_ = ports_.now();
    if (ports_.recovering) ports_.recovering(true);
    // Retry only the private handshake, never the outer request. All
    // attempts and any read replay share one deadline.
    for (;;) {
      int unavailable = 20;
      try {
        Connect();
        CheckRecoveryTime();
        ports_.send(initialization_);
        const auto next = RestoreResult(ports_.receive());
        if (!Compatible(next)) throw BoundaryFailure{26};
        ports_.send(Encode(Json::Object{{"kind","mcp"},{"payload",Json::Object{{"jsonrpc","2.0"},{"method","notifications/initialized"}}}}));
        CheckRecoveryTime();
        signature_ = next;
        return;
      } catch (const BoundaryFailure& failure) {
        if (failure.code != 20 && failure.code != 25) throw;
        unavailable = failure.code;
      } catch (const EndOfStream&) { /* Owner closed during initialization. */ }
      ports_.disconnect(); connected_ = false;
      const auto elapsed = ports_.now() - recoveryStarted_;
      if (elapsed >= 5000 || !ports_.waitForOwner ||
          !ports_.waitForOwner(static_cast<uint32_t>(std::min<uint64_t>(200, 5000 - elapsed))) ||
          ports_.now() - recoveryStarted_ >= 5000) throw BoundaryFailure{unavailable};
    }
  }
  void CheckRecoveryTime() const {
    if (ports_.now() - recoveryStarted_ >= 5000) throw BoundaryFailure{20};
  }
  void FinishRecovery() {
    CheckRecoveryTime();
    if (ports_.recovering) ports_.recovering(false);
  }
};
}  // namespace sd::mcp
