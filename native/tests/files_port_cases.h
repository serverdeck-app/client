#pragma once

#include "../include/files_port.h"

#include <chrono>
#include <filesystem>
#include <fstream>
#include <future>
#include <stdexcept>

namespace file_tests {
namespace fs = std::filesystem;
using namespace sd::files;
using namespace std::chrono_literals;

inline void Check(bool success) {
  if (!success) throw std::runtime_error("local file adapter assertion");
}
template <class Run>
void Fails(const char* code, Run run) {
  try {
    run();
  } catch (Failure e) {
    Check(std::string(e.code) == code);
    return;
  }
  throw std::runtime_error("expected file adapter failure");
}

struct TemporaryDirectory {
  const fs::path root = fs::temp_directory_path() / ("sd-files-" + NewToken());
  TemporaryDirectory() { Check(fs::create_directory(root)); }
  ~TemporaryDirectory() {
    std::error_code ignored;
    fs::remove_all(root, ignored);
  }
};

inline void Active() {}
inline void Replace(const fs::path& path, char c) {
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  out.put(c);
  out.close();
  Check(out.good());
}

inline Request Command(Method method, int64_t offset = 0, int64_t count = 1) {
  Request request;
  request.method = method;
  request.offset = offset;
  request.count = count;
  return request;
}

inline void RoundTrip(const fs::path& path, int64_t length) {
  auto output = Transfer<>(false);
  auto pick = output.Select(path.native(), Active);
  Check(pick.size == -1 && pick.token.size() == 32 && !fs::exists(path));
  for (int64_t pos = 0; pos < length;) {
    auto write = Command(Method::write, pos);
    const auto count = std::min(length - pos, kChunk);
    for (int64_t i = 0; i < count; ++i) write.bytes.push_back(static_cast<uint8_t>((pos + i) % 251));
    Check(output.Run(write, Active).size == count);
    pos += count;
  }
  const auto finish = Command(Method::finish);
  output.Run(finish, Active);
  Check(fs::file_size(path) == static_cast<uintmax_t>(length));
#ifndef _WIN32
  Check((fs::status(path).permissions() & (fs::perms::group_all | fs::perms::others_all)) ==
        fs::perms::none);
#endif
  auto input = Transfer<>(true);
  const auto source = input.Select(path.native(), Active);
  Check(source.size == length && source.token.size() == 32 && source.token != pick.token);
  Fails("INVALID_RESPONSE", [&] { input.Run(Command(Method::read), Active); });
  Check(input.Run(Command(Method::verify), Active).size == length);
  Fails("INVALID_RESPONSE", [&] { input.Run(Command(Method::read, 1), Active); });
  Fails("INVALID_RESPONSE", [&] { input.Run(finish, Active); });
  int64_t pos = 0;
  while (pos < length) {
    auto result = input.Run(Command(Method::read, pos, std::min(kChunk, kLimit - pos)), Active);
    Check(!result.bytes.empty());
    for (uint8_t b : result.bytes) Check(b == (pos++ % 251));
  }
  Check(input.Run(Command(Method::read, pos), Active).bytes.empty());
  input.Run(finish, Active);
}

inline void Changed(const fs::path& path, bool replace, bool afterRead) {
  Replace(path, 'a');
  const auto time = fs::last_write_time(path);
  Transfer<> input(true);
  Check(input.Select(path.native(), Active).size == 1);
  if (afterRead) {
    input.Run(Command(Method::verify), Active);
    Check(input.Run(Command(Method::read), Active).bytes == std::vector<uint8_t>{'a'});
    Check(input.Run(Command(Method::read, 1), Active).bytes.empty());
  }
  if (replace) fs::rename(path, path.string() + ".old");
  Replace(path, 'b');
  fs::last_write_time(path, replace ? time : time - 2s);
  Fails("CONFLICT", [&] { input.Run(Command(afterRead ? Method::finish : Method::verify), Active); });
}

struct FailedClose : File {
  void Close() {
    File::Close();
    throw Failure{"LOCAL_IO"};
  }
};

inline void Core(const fs::path& root) {
  Check(DisplayName("а.bin") == "а.bin");
  for (const auto& name : {std::string("\xc1\x81"), std::string("\xed\xa0\x80"),
                           std::string("x\xe2\x80\xae"), std::string(256, 'x')})
    Check(DisplayName(name) == "Выбранный документ");

  for (auto size : {int64_t{0}, int64_t{1}, kChunk - 1, kChunk, kChunk + 1, kLimit})
    RoundTrip(root / std::to_string(size), size);

  const auto large = root / std::to_string(kLimit);
  fs::resize_file(large, kLimit + 1);
  Fails("LIMIT", [&] { Transfer<>(true).Select(large.native(), Active); });
  Fails("UNSUPPORTED_TYPE", [&] { Transfer<>(true).Select(root.native(), Active); });

  for (bool replace : {true, false})
    for (bool read : {false, true})
      Changed(root / NewToken(), replace, read);

  const auto path = root / "new.bin";
  const auto finish = Command(Method::finish);
  auto write = Command(Method::write);
  write.bytes = {3};
  {
    Transfer<> target(false);
    target.Select(path.native(), Active);
    Fails("STALE", [&] { target.Run(finish, [] { throw Failure{"STALE"}; }); });
    Check(!fs::exists(path));
    Fails("INVALID_RESPONSE", [&] { target.Run(Command(Method::write), Active); });
    Check(!fs::exists(path));
    Fails("INVALID_RESPONSE", [&] { target.Run(Command(Method::read), Active); });
    Replace(path, 's');
    Fails("CONFLICT", [&] { target.Run(finish, Active); });
    Fails("CONFLICT", [&] { target.Run(write, Active); });
    Check(fs::file_size(path) == 1 && std::ifstream(path).get() == 's');
  }
  {
    Transfer<> missing(false);
    missing.Select((root / "absent" / "new").native(), Active);
    Fails("NOT_FOUND", [&] { missing.Run(finish, Active); });
  }
  {
    Transfer<FailedClose> target(false);
    target.Select((root / "close").native(), Active);
    Fails("LOCAL_IO", [&] { target.Run(finish, Active); });
    Check(fs::file_size(root / "close") == 0);
  }
}

// Synthetic, delayed picker. No GUI, no engine and no OS dialog.
inline void Cancellation(const fs::path& root) {
  const auto target = root / "cancelled";
  Request pick, cancel;
  pick.action = cancel.action = "11111111-1111-4111-8111-111111111111";
  pick.epoch = cancel.epoch = "22222222-2222-4222-8222-222222222222";
  cancel.method = Method::cancel;
  Port port;
  port.Begin(pick);
  auto opened = std::make_shared<std::promise<void>>();
  auto signal = std::make_shared<std::promise<void>>();
  auto release = std::make_shared<std::promise<void>>();
  auto wait = release->get_future().share();
  port.Selected([target, opened, wait](const auto&) {
    opened->set_value();
    wait.wait();
    return target.native();
  }, [signal] { signal->set_value(); });
  Check(opened->get_future().wait_for(5s) == std::future_status::ready);
  Check(port.Cancel(cancel) && port.Cancel(cancel));
  Fails("BUSY", [&] { port.Begin(pick); });
  release->set_value();
  Check(signal->get_future().wait_for(5s) == std::future_status::ready);
  auto reply = port.Take();
  Check(reply && reply->error && std::string(reply->error) == "STALE");
  Check(!fs::exists(target) && !port.Take());
  pick.epoch = pick.action;
  Fails("STALE", [&] { port.Begin(pick); });
}
}  // namespace file_tests
