#include "mcp_idle_bridge.h"
#include <deque>
#include <iostream>
#include <future>

using namespace sd::mcp;
namespace {
void Check(bool value) { if (!value) throw std::runtime_error("idle bridge unit assertion"); }
std::string Wrap(const std::string& payload) { return Encode(Json::Object{{"kind","mcp"},{"payload",Decode(payload)}}); }
const std::string init = Wrap(R"({"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"synthetic","version":"1"}}})");
const std::string initialized = Wrap(R"({"jsonrpc":"2.0","method":"notifications/initialized"})");
const std::string initializedResult = Wrap(R"({"jsonrpc":"2.0","id":0,"result":{"protocolVersion":"2025-11-25","capabilities":{"tools":{"listChanged":false}}}})");
const std::string call = Wrap(R"({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"synthetic.mutation","arguments":{}}})");
struct Fixture {
  uint64_t now = 0, sendCost = 0;
  int connects = 0, disconnects = 0;
  bool deny = false, failSend = false;
  int64_t version = 1;
  int unavailable = 0, unavailableCode = 20;
  bool recovering = false, cancelled = false;
  BridgeFrames queued;
  std::vector<std::string> sent, output;
  std::deque<std::string> replies;
  IdleBridge bridge;
  Fixture() : bridge(IdleBridgePorts{
    [&] {
      ++connects;
      if (deny) throw BoundaryFailure{22};
      if (unavailable > 0) { --unavailable; throw BoundaryFailure{unavailableCode}; }
      return version;
    },
    [&] { ++disconnects; },
    [&](const std::string& value) { if (failSend) throw EndOfStream{}; sent.push_back(value); now += sendCost; },
    [&](const std::string& value) { output.push_back(value); },
    [&] { if (replies.empty()) throw EndOfStream{}; auto result = replies.front(); replies.pop_front(); return result; },
    [&] { return now; },
    [&](const Json& id) { return cancelled || queued.Cancelled(id); },
    [&](bool active) { recovering = active; },
    [&](uint32_t delay) { Check(recovering); now += delay; return true; }}) {}
  void Start(const std::string& response = initializedResult) { bridge.Connect(); bridge.Input(init); bridge.Output(response); bridge.Input(initialized); }
  void Park() { now += IdleBridge::idleMs; Check(bridge.Park()); Check(!bridge.connected()); }
};
template<class F> void Reject(F run) { bool rejected = false; try { run(); } catch (...) { rejected = true; } Check(rejected); }
void QueueUnits() {
  BridgeOutcome eof; eof.Finish(0); eof.Finish(23); eof.Finish(22); Check(eof.code() == 0);
  BridgeOutcome failure; failure.Finish(21); failure.Finish(0); failure.Finish(23); Check(failure.code() == 21);
  BridgeFrames frames;
  for (int n = 0; n < 16; ++n) frames.Push("{}");
  Reject([&] { frames.Push("{}"); });
  Check(frames.Pop() == "{}"); frames.Push("{}"); frames.Clear(); Check(frames.empty());
  frames.Push(std::string(kFrameBytes - 1, 'x'));
  Reject([&] { frames.Push("x"); }); frames.Pop(); frames.Push("{}");
  OutputFrames output;
  std::promise<void> entered, cancelled;
  auto unblocked = cancelled.get_future().share();
  int writes = 0;
  output.Push("first"); output.Push("discard on EOF");
  auto writer = std::async(std::launch::async, [&] {
    output.Run([&](const std::string& frame) { Check(frame == "first"); ++writes; entered.set_value(); unblocked.wait(); });
  });
  entered.get_future().wait();
  // EOF can stop the queue while its writer is externally blocked. The owned
  // worker cancellation hook then interrupts that writer (synthetic IO here).
  output.Stop(); output.Push("after stop"); cancelled.set_value(); writer.get(); Check(writes == 1);
  OutputFrames idle;
  auto waiting = std::async(std::launch::async, [&] { idle.Run([](const std::string&) { Check(false); }); });
  idle.Stop(); waiting.get();
  for (const auto& item : std::vector<std::pair<int, std::string>>{{20,"APP_UNAVAILABLE\n"},{21,"PEER_REJECTED\n"},{22,"AUTH_REQUIRED\n"},{23,"MCP_PROTOCOL\n"}})
    Check(BridgeFailureMessage(item.first) == item.second);
}
std::string Release(const std::string& version, int contract = 6, bool changed = false,
                    const std::string& name = "ServerDeck") {
  return Encode(Json::Object{{"kind","mcp"},{"payload",Json::Object{{"jsonrpc","2.0"},{"id",0},
    {"result",Json::Object{{"protocolVersion","2025-11-25"},
      {"serverInfo",Json::Object{{"name",name},{"version",version}}},
      {"_meta",Json::Object{{"serverdeck/contractVersion",contract}}},
      {"capabilities",Json::Object{{"tools",Json::Object{{"listChanged",changed}}}}}}}}}});
}
void UpdateUnits() {
  const auto read = Wrap(R"({"jsonrpc":"2.0","id":2,"method":"ping"})");
  const auto before = Release("0.3.9"), after = Release("0.3.10");
  { Fixture f; f.Start(before); f.Park(); f.unavailable = 2;
    f.replies.push_back(after); f.bridge.Input(call);
    Check(f.output.size() == 1 && f.sent.size() == 5 && f.sent.back() == call);
    Check(f.connects == 4 && f.now == IdleBridge::idleMs + 400 && !f.recovering);
    f.bridge.Recover(); f.replies.push_back(before);
    Reject([&] { f.bridge.Input(read); });
    Check(Decode(f.output.back()).at("error").at("message").string() == "REINITIALIZE_REQUIRED"); }
  { Fixture f; f.Start(before); f.bridge.Input(read); f.bridge.Input(call);
    f.unavailableCode = 25; f.unavailable = 1;
    f.replies.push_back(after); f.bridge.Recover();
    Check(f.sent.back() == read && std::count(f.sent.begin(), f.sent.end(), read) == 2);
    Check(std::count(f.sent.begin(), f.sent.end(), call) == 1 && f.output.size() == 2);
    Check(Decode(f.output.back()).at("error").at("message").string() == "REQUEST_OUTCOME_UNKNOWN"); }
  for (int code : {20,25}) {
    Fixture f; f.Start(before); f.bridge.Recover(); f.unavailableCode = code; f.unavailable = 30;
    f.bridge.Input(call);
    Check(f.now == 5000 && !f.recovering && !f.bridge.connected() && f.sent.size() == 2);
    Check(Decode(f.output.back()).at("error").at("message").string() ==
          (code == 25 ? "APP_NOT_RUNNING" : "APP_UNAVAILABLE"));
    f.bridge.Input(call); Check(Decode(f.output.back()).at("error").at("code").integer() == -32600);
    f.unavailable = 0; f.replies.push_back(after); f.bridge.Input(read);
    Check(f.bridge.connected() && f.sent.size() == 5 && f.sent.back() == read);
  }
  { Fixture f; f.Start(before); f.Park(); f.replies.push_back(after); f.cancelled = true;
    f.bridge.Input(call); Check(f.sent.size() == 4 && Decode(f.output.back()).at("error").at("code").integer() == -32800); }
  for (bool pending : {false,true}) {
    Fixture f; f.Start(before);
    if (pending) f.bridge.Input(read); else f.Park();
    f.queued.Push(call);
    f.queued.Push(Wrap(R"({"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}})"));
    f.replies.push_back(after);
    if (pending) f.bridge.Recover(); else f.bridge.Input(read);
    Check(f.bridge.connected() && f.sent.back() == read);
    f.bridge.Input(f.queued.Pop());
    const auto cancelled = Decode(f.output.back());
    Check(cancelled.at("id").integer() == 1 && cancelled.at("error").at("code").integer() == -32800);
    Check(cancelled.at("error").at("message").string() == "REQUEST_CANCELLED");
    f.bridge.Input(f.queued.Pop());
    f.bridge.Input(call);
    Check(Decode(f.output.back()).at("error").at("code").integer() == -32600);
    Check(std::count(f.sent.begin(), f.sent.end(), call) == 0);
  }
  const auto result = Encode(Decode(after).at("payload").at("result"));
  for (const auto& invalid : {std::string("{"), std::string("{}"),
       Wrap(R"({"id":0,"result":)" + result + "}"),
       Wrap(R"({"jsonrpc":"1.0","id":0,"result":)" + result + "}"),
       Wrap(R"({"jsonrpc":"2.0","result":)" + result + "}"),
       Wrap(R"({"jsonrpc":"2.0","id":9,"result":)" + result + "}"),
       Wrap(R"({"jsonrpc":"2.0","id":0,"error":{},"result":)" + result + "}"),
       Wrap(R"({"jsonrpc":"2.0","id":0,"result":null})")}) {
    for (bool pending : {false,true}) {
      Fixture f; f.Start(before);
      if (pending) f.bridge.Input(read); else f.Park();
      f.replies.push_back(invalid);
      int exitCode = 0;
      try { if (pending) f.bridge.Recover(); else f.bridge.Input(call); }
      catch (const BoundaryFailure& failure) { exitCode = failure.code; }
      Check(exitCode == 23 && f.connects == 2 && f.sent.back() == init);
      Check(f.sent.size() == (pending ? size_t{4} : size_t{3}));
      const auto error = Decode(f.output.back());
      Check(error.at("id").integer() == (pending ? 2 : 1));
      Check(error.at("error").at("message").string() == "MCP_PROTOCOL");
    }
  }
  for (const auto& incompatible : {Release("0.3.10",7), Release("0.3.10",6,true),
       Release("0.3.10",6,false,"other"), Release("bad"), initializedResult}) {
    Fixture f; f.Start(before); f.Park(); f.replies.push_back(incompatible);
    Reject([&] { f.bridge.Input(call); });
    Check(f.sent.size() == 3 && Decode(f.output.back()).at("error").at("message").string() == "REINITIALIZE_REQUIRED");
  }
}
void Units() {
  QueueUnits();
  UpdateUnits();
  { // A page of twenty 8 KiB instruction fields fits only with Dart's short escapes.
    Check(Encode(Json("\n\t\r\b\f\x01")) == R"("\n\t\r\b\f\u0001")");
    Fixture f; f.Start(); f.bridge.Input(call);
    Json::Array rows;
    const std::string controls = "\n\t\r\b\f";
    for (size_t i = 0; i < 20; ++i)
      rows.push_back(Json::Object{{"updateInstructions","x" + std::string(8191, controls[i % controls.size()])}});
    const Json structured = Json::Object{{"ok",true},{"value",Json::Object{{"items",rows}}}};
    const Json content = Json::Array{Json::Object{{"type","text"},{"text",Encode(structured)}}};
    const Json response = Json::Object{{"jsonrpc","2.0"},{"id",1},{"result",Json::Object{
      {"content",content},{"structuredContent",structured},{"isError",false}}}};
    f.bridge.Output(Encode(Json::Object{{"kind","mcp"},{"payload",response}}));
    Check(f.output.back().size() <= 1024 * 1024);
    const auto result = Decode(f.output.back()).at("result");
    const auto& text = std::get<Json::Array>(result.at("content").value).front().at("text").string();
    Check(text == Encode(structured) && text == Encode(result.at("structuredContent")));
  }
  { BridgeFrames queued;
    queued.Push(Wrap(R"({"jsonrpc":"2.0","method":"notifications/cancelled","extra":true,"params":{"requestId":1000000}})"));
    Check(!queued.Cancelled(Json(1000000)));
    queued.Push(Wrap(R"({"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1e6}})"));
    Check(queued.Cancelled(Json(1000000)));
    Check(!queued.Cancelled(Json("1000000"))); }
  { Fixture f; f.Start(); f.bridge.Input(call);
    f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}})"));
    f.bridge.Recover();
    Check(Decode(f.output.back()).at("error").at("message").string() == "REQUEST_OUTCOME_UNKNOWN");
    Check(std::count(f.sent.begin(), f.sent.end(), call) == 1); }
  const auto read = Wrap(R"({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"profiles.list","arguments":{}}})");
  { Fixture f; f.Start(); f.bridge.Input(read);
    f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","id":3,"method":"ping"})"));
    f.replies.push_back(initializedResult);
    f.sendCost = 1700; // 3400 ms to initialize, 5100 after first replay.
    f.bridge.Recover(); Check(!f.bridge.connected() && !f.recovering);
    Check(f.sent.size() == 7);
    Check(Decode(f.output.back()).at("error").at("message").string() == "APP_UNAVAILABLE"); }
  { Fixture f; f.Start();
    const auto largeRead = [](int id) {
      return Encode(Json::Object{{"kind","mcp"},{"payload",Json::Object{
        {"jsonrpc","2.0"},{"id",id},{"method","ping"},
        {"params",Json::Object{{"_meta",Json::Object{{"data",std::string(1100000, 'x')}}}}}}}});
    };
    const auto first = largeRead(1), second = largeRead(2);
    f.bridge.Input(first); f.bridge.Input(second);
    f.replies.push_back(initializedResult); f.bridge.Recover();
    Check(f.sent.size() == 8 && f.sent[6] == first && f.sent[7] == second);
    Check(f.output.size() == 1); }
  { Fixture f; f.Start(); f.now = 3600000; Check(f.bridge.Park());
    f.replies.push_back(initializedResult); f.bridge.Input(read);
    Check(f.sent.back() == read && f.connects == 2); }
  { Fixture f; f.Start(); f.bridge.Input(call); f.bridge.Input(read);
    f.replies.push_back(initializedResult); f.bridge.Recover();
    Check(f.connects == 2 && f.sent.back() == read);
    Check(std::count(f.sent.begin(), f.sent.end(), call) == 1);
    Check(Decode(f.output.back()).at("id").integer() == 1);
    Check(Decode(f.output.back()).at("error").at("message").string() == "REQUEST_OUTCOME_UNKNOWN");
    f.bridge.Recover();
    Check(f.connects == 2 && Decode(f.output.back()).at("error").at("message").string() == "APP_UNAVAILABLE"); }
  { Fixture f; f.Start(); f.bridge.Input(read);
    f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":2}})"));
    f.bridge.Recover(); Check(std::count(f.sent.begin(), f.sent.end(), read) == 1); }
  { Fixture f; f.Start(); f.bridge.Input(read);
    f.replies.push_back(Wrap(R"({"jsonrpc":"2.0","id":0,"result":{"protocolVersion":"2025-11-25","capabilities":{"tools":{"listChanged":false}},"serverInfo":{"version":"new"}}})"));
    Reject([&] { f.bridge.Recover(); });
    Check(Decode(f.output.back()).at("error").at("message").string() == "REINITIALIZE_REQUIRED"); }
  { Fixture f; f.Start();
    const auto large = std::string(1100000, 'x');
    const auto candidate = [&](int id) { return Encode(Json::Object{{"kind","mcp"},{"payload",Json::Object{
      {"jsonrpc","2.0"},{"id",id},{"method","initialize"},{"params",Json::Object{
        {"protocolVersion","2025-11-25"},{"capabilities",Json::Object{}},{"clientInfo",Json::Object{{"name",large}}}}}}}}); };
    f.bridge.Input(candidate(2)); Reject([&] { f.bridge.Input(candidate(3)); }); Check(f.sent.size() == 3);
  }
  { Fixture f; f.Start();
    const auto next = Wrap(R"({"jsonrpc":"2.0","id":2,"method":"initialize","params":{}})");
    f.bridge.Input(next); f.bridge.Output(Wrap(R"({"jsonrpc":"2.0","id":2,"error":{"code":-32602,"message":"INVALID_PARAMS"}})"));
    f.Park(); f.replies.push_back(initializedResult); f.bridge.Input(call); Check(f.sent[3] == init);
  }
  { Fixture f; f.Start(); f.now = 299999; Check(!f.bridge.Park()); ++f.now; Check(f.bridge.Park()); Check(f.disconnects == 1); Check(!f.bridge.Park()); }
  { Fixture f; f.Start(); f.now = 299999; f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","method":"synthetic.notification"})"));
    ++f.now; Check(!f.bridge.Park()); f.now += 299999; Check(f.bridge.Park()); }
  { Fixture f; f.Start(); f.bridge.Input(call); f.now = 900000; Check(!f.bridge.Park());
    f.bridge.Output(Wrap(R"({"jsonrpc":"2.0","id":1,"result":{}})")); f.now += 299999; Check(!f.bridge.Park()); ++f.now; Check(f.bridge.Park()); }
  { Fixture f; f.Start(); f.Park(); const auto visible = f.output.size(); f.replies.push_back(initializedResult); f.bridge.Input(call);
    Check(f.connects == 2); Check(f.output.size() == visible); Check(f.sent.size() == 5);
    Check(f.sent[2] == init && f.sent[3] == initialized && f.sent[4] == call);
    f.bridge.Output(Wrap(R"({"jsonrpc":"2.0","id":1,"result":{}})")); f.Park();
    // Duplicate IDs remain invalid across fresh server sessions, with no wake.
    f.bridge.Input(call); Check(f.connects == 2); Check(Decode(f.output.back()).at("error").at("code").integer() == -32600);
  }
  { Fixture f; f.Start(); f.Park(); f.version = 2; Reject([&] { f.bridge.Input(call); }); Check(f.sent.size() == 2); }
  { Fixture f; f.Start(); f.Park(); f.deny = true; Reject([&] { f.bridge.Input(call); }); Check(f.sent.size() == 2); }
  { Fixture f; f.Start(); f.Park(); f.replies.push_back(Wrap(R"({"jsonrpc":"2.0","id":0,"result":{"protocolVersion":"different","capabilities":{}}})"));
    Reject([&] { f.bridge.Input(call); }); Check(f.sent.size() == 3); }
  { Fixture f; f.Start(); f.Park(); f.replies.push_back(initializedResult); f.failSend = true;
    f.bridge.Input(call); Check(!f.bridge.connected() && f.sent.size() == 2); }
  { Fixture f; f.Start(); f.Park(); f.bridge.Input(call);
    Check(!f.bridge.connected() && !f.recovering && f.now == IdleBridge::idleMs + 5000); }
  { Fixture f; f.bridge.Connect(); f.now = 300000; Reject([&] { f.bridge.Park(); }); }
  { Fixture f; f.Start(); f.bridge.Input(call); f.now = 300000; Check(!f.bridge.Park());
    f.bridge.Output(Wrap(R"({"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"INVALID_PARAMS"}})")); f.Park(); }
  // Integer and floating representations of an ID identify the same request.
  { Fixture f; f.Start(); f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","id":1.0,"method":"ping"})"));
    f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","id":1,"method":"ping"})")); Check(f.sent.size() == 3); }
  { Fixture f; f.Start(); for (int n = 1; n <= 16; ++n) f.bridge.Input(Wrap("{\"jsonrpc\":\"2.0\",\"id\":" + std::to_string(n) + ",\"method\":\"ping\"}"));
    Reject([&] { f.bridge.Input(Wrap(R"({"jsonrpc":"2.0","id":17,"method":"ping"})")); });
    f.replies.push_back(initializedResult); f.bridge.Recover();
    Check(f.sent.size() == 36 && f.sent[19] == initialized);
    for (int n = 1; n <= 16; ++n) Check(std::count(f.sent.begin(), f.sent.end(), f.sent[n+1]) == 2); }
}
}
int main() {
  try { Units(); std::cout << "Idle bridge synthetic units passed; no processes, pipes, DPAPI or product launched.\n"; return 0; }
  catch (...) { std::cerr << "Idle bridge unit failure\n"; return 1; }
}
