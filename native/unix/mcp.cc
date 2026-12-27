// No Flutter or database in the stdio process. Share the Windows protocol,
// session history, cancellation, parking and bounded recovery implementation.
#include "mcp_idle_bridge.h"
#include "vault_flight.h"
#include <cerrno>
#include <csignal>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>
#include <fcntl.h>
#include <filesystem>
#include <future>
#include <poll.h>
#include <sys/socket.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#ifdef __APPLE__
#include <libproc.h>
#include <sys/ucred.h>
#endif

namespace {
using namespace sd::mcp;
namespace fs = std::filesystem;
uint64_t Now() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::steady_clock::now().time_since_epoch()).count();
}

fs::path Executable(pid_t pid) {
#ifdef __APPLE__
  char path[PROC_PIDPATHINFO_MAXSIZE];
  if (proc_pidpath(pid, path, sizeof(path)) <= 0) throw BoundaryFailure{21};
  return fs::canonical(path);
#else
  return fs::canonical("/proc/" + std::to_string(pid) + "/exe");
#endif
}

void VerifyPeer(int fd, const fs::path& home) {
#ifdef __APPLE__
  pid_t pid = 0;
  socklen_t len = sizeof(pid);
  uid_t uid;
  gid_t gid;
  if (getpeereid(fd, &uid, &gid) || uid != geteuid() ||
      getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &len)) throw BoundaryFailure{21};
  auto app = home.parent_path().parent_path() / "MacOS/ServerDeck";
#else
  struct ucred info{};
  socklen_t len = sizeof(info);
  if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &info, &len) || info.uid != geteuid())
    throw BoundaryFailure{21};
  pid_t pid = info.pid;
  auto app = home / "serverdeck";
#endif
  std::error_code ec;
  if (!fs::equivalent(app, Executable(pid), ec) || ec) throw BoundaryFailure{21};
}

constexpr int VaultFailure(bool restoring, bool timeout) {
  return restoring && timeout ? 20 : 22;
}
static_assert(VaultFailure(true, true) == 20 && VaultFailure(true, false) == 22);

constexpr int AuthEof(bool restoring) { return restoring ? 20 : 23; }
static_assert(AuthEof(false) == 23 && AuthEof(true) == 20);

constexpr int Unavailable(bool opened, bool acquired) {
  return opened && acquired ? 25 : 20;
}
static_assert(Unavailable(true, false) == 20 && Unavailable(false, false) == 20 &&
              Unavailable(true, true) == 25);

int OwnerStatus(const fs::path& root) {
  int probe = open((root / "owner.lock").c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
  if (probe < 0) return Unavailable(false, false);
  struct stat st{};
  bool acquired = !fstat(probe, &st) && S_ISREG(st.st_mode) && st.st_uid == geteuid() &&
                  st.st_nlink == 1 && flock(probe, LOCK_SH | LOCK_NB) == 0;
  close(probe);
  return Unavailable(true, acquired);
}

struct Grant {
  uint8_t bytes[40]{};
  ~Grant() { volatile uint8_t* p = bytes; for (int i = 0; i < 40; ++i) p[i] = 0; }
};

class Connection {
 public:
  explicit Connection(const std::string& id) : client(id) {
    auto base = getenv("HOME");
    if (!base || base[0] != '/') throw BoundaryFailure{21};
    root = fs::path(base) / ".serverdeck-preview";
    if (!fs::exists(root)) root = fs::path(base) / ".serverdeck";
#ifdef __APPLE__
    auto lib = home.parent_path().parent_path() / "Frameworks/libserverdeck_crypto.dylib";
#else
    auto lib = home / "lib/libserverdeck_crypto.so";
#endif
    void* handle = dlopen(lib.c_str(), RTLD_NOW | RTLD_LOCAL);
    if (!handle || !(load = reinterpret_cast<Loader>(dlsym(handle, "sd_grant"))))
      throw BoundaryFailure{22};
  }
  ~Connection() { Close(); }
  void Close() {
    if (fd >= 0) close(fd);
    fd = -1;
    frames = FrameReader(Now);
  }
  bool Available() {
    pollfd event{fd, POLLIN, 0};
    return frames.HasFrame() || poll(&event, 1, 0) > 0;
  }
  void Recovering(bool enabled) { deadline = enabled ? Now() + 5000 : 0; }
  void Send(const std::string& line) {
    auto until = deadline ? deadline : Now() + 5000;
    WriteFrame(line, [&](const char* buf, size_t n) {
      Wait(POLLOUT, until);
      auto count = send(fd, buf, n, 0);
      if (count <= 0) throw EndOfStream{};
      return static_cast<size_t>(count);
    });
  }
  std::string Receive() {
    auto until = deadline ? deadline : Now() + 5000;
    return frames.Read([&](char* buf, size_t n, uint32_t) {
      Wait(POLLIN, until);
      auto count = recv(fd, buf, n, 0);
      if (count <= 0) throw EndOfStream{};
      return static_cast<size_t>(count);
    });
  }
  int64_t Connect() {
    Close();
    const bool first = deadline == 0;
    if (first) deadline = Now() + 5000;
    struct stat status{};
    if (lstat(root.c_str(), &status)) throw BoundaryFailure{20};
    if (!S_ISDIR(status.st_mode) || status.st_uid != geteuid() || (status.st_mode & 077))
      throw BoundaryFailure{21};
    sockaddr_un addr{};
    addr.sun_family = AF_UNIX;
    auto path = (root / "mcp.sock").string();
    if (path.size() >= sizeof(addr.sun_path)) throw BoundaryFailure{20};
    memcpy(addr.sun_path, path.c_str(), path.size() + 1);
    fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0 || fcntl(fd, F_SETFL, O_NONBLOCK)) throw BoundaryFailure{20};
    if (connect(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) < 0) {
      if (errno == ENOENT || errno == ECONNREFUSED) throw BoundaryFailure{OwnerStatus(root)};
      if (errno != EINPROGRESS) throw BoundaryFailure{20};
      Wait(POLLOUT, deadline);
    }
    VerifyPeer(fd, home);
    auto handshake = [&] {
      try { return Receive(); }
      catch (const EndOfStream&) { throw BoundaryFailure{AuthEof(!first)}; }
    };
    auto hello = handshake();
    if (!CanonicalUuid(hello)) {
      const auto denial = Decode(hello);
      if (denial.object().size() == 2 && denial.at("kind").string() == "error" &&
          denial.at("code").string() == "MCP_SESSION_LIMIT") {
        try { Send(R"({"kind":"authDeniedAcknowledged","version":1})"); } catch (...) {}
        throw BoundaryFailure{24};
      }
      throw BoundaryFailure{23};
    }
    // A locked vault cannot extend the shared five-second wake deadline.
    if (!vault.available()) throw BoundaryFailure{VaultFailure(!first, true)};
    auto data = std::make_shared<Grant>();
    std::packaged_task<int()> task([fn = load, id = client, data] {
      return fn(id.c_str(), data->bytes, 0);
    });
    auto& future = vault.active;
    future = task.get_future();
    std::thread(std::move(task)).detach();
    auto now = Now();
    if (now >= deadline || future.wait_for(std::chrono::milliseconds(deadline - now)) !=
        std::future_status::ready) throw BoundaryFailure{VaultFailure(!first, true)};
    if (future.get()) throw BoundaryFailure{VaultFailure(!first, false)};
    uint64_t version = 0;
    for (int i = 0; i < 8; ++i) version = (version << 8) | data->bytes[i];
    if (!version || version > 9007199254740991ULL || (expected && expected != version))
      throw BoundaryFailure{22};
    Json::Object auth{{"kind","auth"},{"version",1},{"clientId",client},{"ownerEpoch",hello},
      {"grantVersion",static_cast<int64_t>(version)},{"secret",EncodeBase64(data->bytes+8,32,true)}};
    auto line = Encode(auth);
    Wipe(std::get<std::string>(auth.at("secret").value));
    try { Send(line); } catch (...) { Wipe(line); throw; }
    Wipe(line);
    auto result = Decode(handshake());
    if (result.at("kind").string() == "error") {
      const auto code = result.at("code").string();
      if (result.object().size() != 2 || (code != "AUTH_REQUIRED" && code != "MCP_SESSION_LIMIT"))
        throw BoundaryFailure{23};
      try { Send(R"({"kind":"authDeniedAcknowledged","version":1})"); } catch (...) {}
      throw BoundaryFailure{code == "MCP_SESSION_LIMIT" ? 24 : 22};
    }
    if (result.at("kind").string() != "authorized" || result.at("version").integer() != 1 ||
        result.at("expiresAt").integer() <= 0 || result.at("grantVersion").integer() != static_cast<int64_t>(version))
      throw BoundaryFailure{22};
    expected = version;
    if (first) deadline = 0;
    return static_cast<int64_t>(version);
  }
 private:
  void Wait(short events, uint64_t until) {
    pollfd event{fd, events, 0};
    auto now = Now();
    if (now >= until || poll(&event, 1, static_cast<int>(until-now)) <= 0)
      throw BoundaryFailure{deadline ? 20 : 23};
  }
  using Loader = int(*)(const char*,uint8_t*,int);
  VaultFlight vault;
  Loader load = nullptr;
  fs::path root, home = Executable(getpid()).parent_path();
  std::string client;
  uint64_t deadline = 0, expected = 0;
  int fd = -1;
  FrameReader frames{Now};
};

int Run(const std::string& client) {
  Connection conn(client);
  BridgeOutcome outcome;
  BridgeFrames input;
  OutputFrames output;
  std::mutex mutex;
  std::condition_variable ready;
  auto stop = [&] { return outcome.code() >= 0; };
  auto finish = [&](int code) {
    outcome.Finish(code);
    output.Stop();
    std::lock_guard<std::mutex> guard(mutex);
    ready.notify_all();
  };
  auto writeOutput = [&](const std::string& frame) { output.Push(frame); };
  IdleBridge bridge({
    [&] { return conn.Connect(); }, [&] { conn.Close(); },
    [&](const std::string& line) { conn.Send(line); }, writeOutput,
    [&] { return conn.Receive(); }, Now,
    [&](const Json& id) { std::lock_guard<std::mutex> lock(mutex); return input.Cancelled(id); },
    [&](bool active) { conn.Recovering(active); },
    [&](uint32_t ms) {
      std::unique_lock<std::mutex> lock(mutex);
      return !ready.wait_for(lock, std::chrono::milliseconds(ms), stop);
    }
  });
  bridge.Connect();
  for (int fd : {0,1}) {
    if (fcntl(fd, F_SETFL, fcntl(fd,F_GETFL) | O_NONBLOCK) < 0) throw BoundaryFailure{23};
  }
  OwnedIoWorkers workers([&] { finish(0); }, [] {});
  workers.Start([&] {
    try {
      PumpStdioInput([&](char* data, size_t n, uint32_t) {
        while (!stop()) {
          pollfd event{0,POLLIN,0};
          if (poll(&event,1,25) == 0) continue;
          auto size = read(0,data,n);
          if (size >= 0) return static_cast<size_t>(size);
          if (errno != EINTR && errno != EAGAIN) throw BoundaryFailure{23};
        }
        return size_t{0};
      }, [&](const std::string& frame) {
        std::lock_guard<std::mutex> lock(mutex);
        input.Push(frame);
        ready.notify_one();
      }, writeOutput, stop);
      finish(0);
    } catch (...) { finish(23); }
  }, [&] {
    try {
      output.Run([&](const std::string& line) {
        WriteFrame(line, [&](const char* data, size_t n) {
          while (!stop()) {
            pollfd event{1,POLLOUT,0};
            if (poll(&event,1,25) == 0) continue;
            auto size = write(1,data,n);
            if (size > 0) return static_cast<size_t>(size);
            if (errno != EAGAIN && errno != EINTR) break;
          }
          throw EndOfStream{};
        });
      });
    } catch (...) { finish(23); }
  });
  try {
    while (!stop()) {
      if (bridge.connected() && conn.Available()) {
        try { bridge.Output(conn.Receive()); } catch (const EndOfStream&) { bridge.Recover(); }
        continue;
      }
      std::string frame;
      {
        std::unique_lock<std::mutex> lock(mutex);
        if (input.empty()) {
          bridge.Park();
          if (bridge.connected()) ready.wait_for(lock, std::chrono::milliseconds(25));
          else ready.wait(lock, [&] { return !input.empty() || stop(); });
        }
        if (!input.empty()) frame = input.Pop();
      }
      if (!frame.empty() && !stop()) bridge.Input(frame);
    }
  } catch (const BoundaryFailure& failure) { output.Drain(); finish(failure.code); }
  catch (...) { finish(23); }
  workers.Close();
  return outcome.code();
}
}

int main(int argc, char** argv) {
  if (argc != 4 || std::string(argv[1]) != "--mcp-stdio" || std::string(argv[2]) != "--client" ||
      !sd::mcp::CanonicalUuid(argv[3])) return 2;
  signal(SIGPIPE, SIG_IGN);
  int code = 23;
  try { code = Run(argv[3]); }
  catch (const sd::mcp::BoundaryFailure& error) { code = error.code; }
  catch (const sd::mcp::EndOfStream&) { code = AuthEof(false); }
  catch (...) {}
  if (code) fputs(sd::mcp::BridgeFailureMessage(code), stderr);
  return code;
}
