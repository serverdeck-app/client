#include "files_port_cases.h"

int main() {
  using namespace file_tests;
  TemporaryDirectory temp;
  Core(temp.root);
  Cancellation(temp.root);
  for (const auto* name : {L"NUL.txt", L"coM1.log", L"AUX", L"conout$", L"LPT²"})
    Fails("UNSUPPORTED_TYPE", [&] { File().Select((temp.root / name).native()); });
  for (const auto* name : {L"doc.txt:stream", L"doc.txt::$DATA", L"..\\doc", L"file."})
    Fails("INVALID_PATH", [&] { File().Select((temp.root / name).native()); });
  Fails("INVALID_PATH", [] { File().Select(L"\\\\.\\PhysicalDrive0"); });
  Fails("INVALID_PATH", [] { File().Select(L"\\\\host\\share\\file.txt"); });
  return 0;
}
