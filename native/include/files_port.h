#pragma once

#include "files_protocol.h"
#ifdef _WIN32
#include "../../windows/runner/files_handle.h"
#else
#include "../unix/files_handle.h"
#endif

#include <atomic>
#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <thread>

namespace sd::files {

// The only object that ever touches the path or file. All its methods and its
// destructor run on the same worker, never on a Flutter platform thread.
template <class Handle = File>
class Transfer {
 public:
  explicit Transfer(bool upload) : upload_(upload) {}

  template <class Check>
  Response Select(const Path& path, const Check& check) {
    Response reply;
    if (path.empty()) return reply;  // picker dismissed
    check();
    reply.name = file_.Select(path);
    if (upload_) {
      size_ = file_.OpenSource();
      Require(size_ >= 0, "UNSUPPORTED");
      Require(size_ <= kLimit, "LIMIT");
      reply.size = size_;
    }
    reply.token = NewToken();
    return reply;
  }

  template <class Check>
  Response Run(const Request& call, const Check& check) {
    Response reply;
    reply.method = call.method;
    check();
    switch (call.method) {
      case Method::verify:
        Require(upload_ && !verified_);
        file_.Verify();
        verified_ = true;
        reply.size = size_;
        break;
      case Method::read: {
        Require(upload_ && verified_ && !eof_ && offset_ == call.offset);
        Require(call.count > 0 && call.count <= kChunk);
        Require(call.count <= (offset_ == kLimit ? 1 : kLimit - offset_), "LIMIT");
        reply.bytes.resize(static_cast<size_t>(call.count));
        const auto read = file_.Read(reply.bytes.data(), reply.bytes.size());
        Require(read <= reply.bytes.size(), "LOCAL_IO");
        offset_ += static_cast<int64_t>(read);
        Require(offset_ <= kLimit, "LIMIT");
        eof_ = read == 0;
        Require(offset_ <= size_ && (!eof_ || offset_ == size_), "CONFLICT");
        reply.bytes.resize(read);
        break;
      }
      case Method::write: {
        Require(!upload_ && offset_ == call.offset && !call.bytes.empty() &&
                call.bytes.size() <= static_cast<size_t>(kChunk));
        Require(call.bytes.size() <= static_cast<size_t>(kLimit - offset_), "LIMIT");
        if (!offset_) file_.Create(check);
        size_t written = 0;
        while (written < call.bytes.size()) {
          check();
          const auto left = call.bytes.size() - written;
          const auto n = file_.Write(call.bytes.data() + written, left);
          Require(n > 0 && n <= left, "LOCAL_IO");
          written += n;
        }
        reply.size = static_cast<int64_t>(written);
        offset_ += reply.size;
        break;
      }
      case Method::finish:
        if (upload_) {
          Require(verified_ && eof_ && offset_ == size_);
          file_.Verify();
        } else if (!offset_) {
          file_.Create(check);
        }
        file_.Close();
        break;
      default: throw Failure{"INVALID_RESPONSE"};
    }
    return reply;
  }

 private:
  Handle file_;
  const bool upload_;
  bool verified_ = false, eof_ = false;
  int64_t size_ = -1, offset_ = 0;
};

// One worker per ticket and one command in flight. All ownership of Flutter
// calls stays on the UI thread. A stopped worker may finish an OS call, but
// cannot accept further work, deliver its data or free the quota early.
class Worker {
 public:
  using Picker = std::function<Path(const std::atomic<bool>&)>;
  using Notify = std::function<void()>;

  Worker(bool upload, Picker pick, Notify notify)
      : upload_(upload), pick_(std::move(pick)), notify_(std::move(notify)) {}

  static std::shared_ptr<Worker> Start(bool upload, Picker pick, Notify notify) {
    auto worker = std::make_shared<Worker>(upload, std::move(pick), std::move(notify));
#ifdef _WIN32
    // The bootstrap may unload the host DLL while a device is still stalled.
    // Keep an independent module reference until this thread has returned.
    auto context = std::make_unique<std::shared_ptr<Worker>>(worker);
    Require(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
            reinterpret_cast<LPCWSTR>(&Entry), &worker->module_) != FALSE, "LOCAL_IO");
    worker->thread_ = CreateThread(nullptr, 0, &Entry, context.get(), 0, nullptr);
    if (!worker->thread_) {
      FreeLibrary(worker->module_);
      throw Failure{"LOCAL_IO"};
    }
    context.release();
#else
    std::thread([worker] { worker->Loop(); }).detach();
#endif
    return worker;
  }

  ~Worker() {
#ifdef _WIN32
    if (thread_) CloseHandle(thread_);
#endif
  }

  void Submit(Request request) {
    std::lock_guard<std::mutex> guard(lock_);
    Require(!stopped_ && !command_ && !reply_, "BUSY");
    command_.emplace(std::move(request));
    ready_.notify_one();
  }
  std::optional<Response> Take() {
    std::lock_guard<std::mutex> guard(lock_);
    auto result = std::move(reply_);
    reply_.reset();
    return result;
  }
  void Stop() {
    {
      std::lock_guard<std::mutex> guard(lock_);
      stopped_ = true;
      command_.reset();
      ready_.notify_one();
    }
#ifdef _WIN32
    CancelSynchronousIo(thread_);
#endif
  }

 private:
#ifdef _WIN32
  static DWORD WINAPI Entry(void* data) {
    HMODULE module;
    {
      std::unique_ptr<std::shared_ptr<Worker>> worker(static_cast<std::shared_ptr<Worker>*>(data));
      module = (*worker)->module_;
      (*worker)->Loop();
    }
    FreeLibraryAndExitThread(module, 0);
  }
  HMODULE module_ = nullptr;
  HANDLE thread_ = nullptr;
#endif

  void Publish(Response reply) {
    {
      std::lock_guard<std::mutex> guard(lock_);
      reply_.emplace(std::move(reply));
    }
    notify_();
  }

  void Loop() {
    const auto check = [this] { Require(!stopped_, "STALE"); };
    std::optional<Response> last;
    try {
      Transfer<> transfer(upload_);
      check();
      auto selected = pick_(stopped_);
      pick_ = nullptr;
      last.emplace(transfer.Select(selected, check));
      while (!last->Terminal()) {
        check();
        Publish(std::move(*last));
        last.reset();
        std::unique_lock<std::mutex> guard(lock_);
        ready_.wait(guard, [this] { return stopped_ || command_; });
        check();
        auto request = std::move(*command_);
        command_.reset();
        guard.unlock();
        last.emplace(transfer.Run(request, check));
      }
    } catch (Failure failure) {
      last.emplace().error = failure.code;
    } catch (...) {
      last.emplace().error = "LOCAL_IO";
    }
    // Handles are closed before a terminal result makes the slot available.
    Publish(std::move(*last));
  }

  const bool upload_;
  Picker pick_;
  Notify notify_;
  std::atomic<bool> stopped_{false};
  std::mutex lock_;
  std::condition_variable ready_;
  std::optional<Request> command_;
  std::optional<Response> reply_;
};

// UI-thread state for a single engine. Unix binds its owner on first pick.
// A picker completion belongs to this exact operation, never a later ticket.
class Port {
 public:
  explicit Port(std::string epoch = {}) : epoch_(std::move(epoch)) {}
  ~Port() { if (worker_) worker_->Stop(); }
  Port(const Port&) = delete;

  void Begin(const Request& request) {
    Require(request.method == Method::pick);
    if (epoch_.empty()) epoch_ = request.epoch;
    Require(request.epoch == epoch_, "STALE");
    Require(action_.empty(), "BUSY");
    action_ = request.action;
    upload_ = request.upload;
    pending_ = true;
  }
  void Selected(Worker::Picker picker, Worker::Notify notify) {
    Require(pending_ && !worker_, "STALE");
    try {
      worker_ = Worker::Start(upload_, std::move(picker), std::move(notify));
    } catch (...) {
      Reset();
      throw;
    }
  }
  void Dismiss() {
    if (!worker_) Reset();
  }
  void Submit(Request request) {
    Require(request.epoch == epoch_ && request.action == action_ && !cancelled_, "STALE");
    Require(!pending_, "BUSY");
    Require(worker_ && request.token == token_, "STALE");
    worker_->Submit(std::move(request));
    pending_ = true;
  }
  bool Cancel(const Request& request) {
    Require(epoch_.empty() || request.epoch == epoch_, "STALE");
    if (action_ != request.action) return false;
    Stop();
    return true;
  }
  void Stop() {
    if (worker_) {
      cancelled_ = true;
      token_.clear();
      worker_->Stop();
    } else {
      Reset();
    }
  }
  std::optional<Response> Take() {
    if (!worker_) return {};
    auto reply = worker_->Take();
    if (!reply) return {};
    if (cancelled_ && !reply->Terminal()) return {};
    const bool waiting = pending_;
    pending_ = false;
    if (cancelled_) reply->error = "STALE";
    if (reply->Terminal()) Reset();
    else if (reply->method == Method::pick) token_ = reply->token;
    if (!waiting) return {};
    return reply;
  }

 private:
  void Reset() {
    worker_.reset();
    action_.clear();
    token_.clear();
    pending_ = cancelled_ = false;
  }

  std::string epoch_, action_, token_;
  bool upload_ = false, pending_ = false, cancelled_ = false;
  std::shared_ptr<Worker> worker_;
};
}  // namespace sd::files
