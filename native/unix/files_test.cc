#include "../tests/files_port_cases.h"

int main() {
  using namespace file_tests;
  TemporaryDirectory temp;
  Core(temp.root);
  Cancellation(temp.root);
  const auto file = temp.root / "file";
  const auto link = temp.root / "link";
  const auto fifo = temp.root / "fifo";
  Replace(file, 'a');
  fs::create_symlink(file, link);
  Check(mkfifo(fifo.c_str(), 0600) == 0);
  for (const auto& path : {link, fifo}) {
    Fails("UNSUPPORTED_TYPE", [&] { Transfer<>(true).Select(path, Active); });
    Transfer<> destination(false);
    destination.Select(path, Active);
    Fails("CONFLICT", [&] { destination.Run(Command(Method::finish), Active); });
  }
  // Replacement after verification must neither redirect a read nor allow
  // the old descriptor to make publication succeed.
  {
    Transfer<> held(true);
    held.Select(file, Active);
    held.Run(Command(Method::verify), Active);
    fs::rename(file, temp.root / "original");
    Replace(file, 'b');
    Check(held.Run(Command(Method::read), Active).bytes == std::vector<uint8_t>{'a'});
    Check(held.Run(Command(Method::read, 1), Active).bytes.empty());
    Fails("CONFLICT", [&] { held.Run(Command(Method::finish), Active); });
  }
  // The final cancellation check runs after opening and validating the
  // directory but before openat can create even an empty file.
  {
    const auto target = temp.root / "cancel-before-create";
    Transfer<> output(false);
    output.Select(target, Active);
    int calls = 0;
    Fails("STALE", [&] {
      output.Run(Command(Method::finish), [&] { if (++calls == 2) throw Failure{"STALE"}; });
    });
    Check(calls == 2 && !fs::exists(target));
  }
  Transfer<> source(true);
  source.Select(file, Active);
  fs::rename(file, temp.root / "same");
  fs::create_symlink(temp.root / "same", file);
  Fails("CONFLICT", [&] { source.Run(Command(Method::verify), Active); });
  return 0;
}
