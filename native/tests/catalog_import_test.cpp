#include "catalog_import.h"

#include <cstring>
#include <fstream>
#include <iostream>
#include <map>
#include <stdexcept>

namespace {
using namespace sd::catalog;
void Require(bool condition) {
  if (!condition) throw std::runtime_error("catalog assertion");
}
void CheckLocalFile() {
  wchar_t dir[MAX_PATH]{};
  const DWORD size = GetTempPathW(MAX_PATH, dir);
  Require(size && size < MAX_PATH);
  const auto file = std::filesystem::path(dir) / (L"serverdeck-import-" + sd::Uuid() + L".csv");
  struct Cleanup {
    std::filesystem::path path;
    ~Cleanup() { DeleteFileW(path.c_str()); }
  } cleanup{file};
  const auto write = [&](const std::string& value) {
    std::ofstream out(file, std::ios::binary | std::ios::trunc);
    out << value;
    Require(out.good());
  };
  std::vector<uint8_t> bytes;
  int32_t line = 0;
  const auto read = [&] { ReadLocalFile(file.wstring(), bytes, line, [] {}); };
  write("");
  read();
  Require(bytes.empty());
  const auto readKey = [&] {
    ReadLocalFile(file.wstring(), bytes, line, [] {}, FilePurpose::privateKey);
  };
  try { readKey(); Require(false); }
  catch (Failure e) { Require(e == Failure::bytes); }
  write(std::string(kMaxBytes, static_cast<char>(0xff)));
  readKey();
  Require(bytes.size() == kMaxBytes && bytes.back() == 0xff);
  write(std::string(kMaxRowBytes, 'a') + "\r\n");
  read();
  Require(bytes.size() == kMaxRowBytes + 2 && line == 2);
  write("b\n" + std::string(kMaxRowBytes + 1, 'a'));
  try { read(); Require(false); }
  catch (Failure e) { Require(e == Failure::lineBytes && line == 2); }
  write(std::string(kMaxBytes + 1, '\n'));
  try { read(); Require(false); }
  catch (Failure e) { Require(e == Failure::bytes); }
  try { readKey(); Require(false); }
  catch (Failure e) { Require(e == Failure::bytes); }
  write(std::string(kMaxBytes, '\n'));
  read();
  Require(bytes.size() == kMaxBytes);
  int checks = 0;
  try {
    ReadLocalFile(file.wstring(), bytes, line, [&] {
      if (++checks > 2) throw Failure::stopped;
    });
    Require(false);
  } catch (Failure e) { Require(e == Failure::stopped); }
  Require(DeleteFileW(file.c_str()) != 0);
  try { read(); Require(false); }
  catch (Failure e) { Require(e == Failure::io); }
}
struct Value {
  DWORD type;
  std::vector<BYTE> bytes;
};
Value Text(const std::wstring& text) {
  const auto* begin = reinterpret_cast<const BYTE*>(text.c_str());
  return {REG_SZ, {begin, begin + (text.size() + 1) * sizeof(wchar_t)}};
}
Value Number(BYTE n) { return {REG_DWORD, {n, 0, 0, 0}}; }

struct Input {
  std::map<std::wstring, Value> data{
    {L"Protocol", Text(L"ssh")}, {L"HostName", Text(L"web.example")},
    {L"PortNumber", Number(22)}, {L"ProxyMethod", Number(0)}, {L"AddressFamily", Number(0)}
  };
  std::wstring watched;
  int reads = 0;
  bool deny = false;
  std::optional<Value> changed;
  LSTATUS operator()(const wchar_t* name, DWORD* type, BYTE* bytes, DWORD* count) {
    if (deny) return ERROR_ACCESS_DENIED;
    if (!data.count(name)) {
      Require(std::wstring(name) == L"LogHost" || std::wstring(name) == L"PreConnectCommand" ||
              std::wstring(name) == L"UserName");
      return ERROR_FILE_NOT_FOUND;
    }
    const auto& value = bytes && changed && watched == name ? *changed : data.at(name);
    *type = value.type;
    const auto capacity = *count;
    *count = static_cast<DWORD>(value.bytes.size());
    if (bytes) {
      if (watched == name) {
        Require(capacity == sizeof(wchar_t));
        ++reads;
      }
      if (capacity < *count) return ERROR_MORE_DATA;
      if (*count) std::memcpy(bytes, value.bytes.data(), *count);
    }
    return ERROR_SUCCESS;
  }
};

void CheckStrictEmpty(const wchar_t* field) {
  Input input;
  input.watched = field;
  const auto check = [&](bool allowed, int reads) {
    input.reads = 0;
    Budget budget;
    const auto row = ReadSession(L"Dev%20Box", input, budget);
    Require(row.displayName == L"Dev Box" && row.protocol == L"ssh" && row.port == 22u &&
        row.username == L"" && row.host == L"web.example" && row.proxyMethod == 0u &&
        row.addressFamily == 0u);
    Require((input.watched == L"LogHost" ? row.logHostEmpty : row.preConnectEmpty) == allowed);
    Require(input.reads == reads);
  };
  check(true, 0);
  input.data[field] = Number(0);
  check(false, 0);
  input.data[field] = {REG_BINARY, {0,0}};
  check(false, 0);
  input.data[field] = Text(L"forbidden-value");
  check(false, 0);
  input.data[field] = {REG_SZ, {1,2}};
  check(false, 1);
  input.data[field] = {REG_SZ, {0,1}};
  check(false, 1);
  input.data[field] = Text(L"");
  check(true, 1);
  input.changed = Value{REG_BINARY, {0,0}};
  check(false, 1);
  input.changed = Text(L"grew");
  check(false, 1);
  input.changed = Value{REG_SZ, {0}};
  check(false, 1);
  input.changed = Value{REG_SZ, {1,0}};
  check(false, 1);
}
}

int main() {
  using namespace sd::catalog;
  try {
    CheckLocalFile();
    CheckStrictEmpty(L"LogHost");
    CheckStrictEmpty(L"PreConnectCommand");
    Require(DecodeSessionName(L"Dev%2520Box") == L"Dev%20Box");
    Require(!DecodeSessionName(L"x%") && !DecodeSessionName(L"%ZZ") &&
            !DecodeSessionName(L"bad%00name") && !DecodeSessionName(L"Я"));
    Require(DefaultSession(L"default%20SeTTings") && !DefaultSession(L"default%2520Settings"));
    for (const Value& bad : {Value{REG_SZ, {}}, Value{REG_SZ, {0}}, Value{REG_SZ, {1,0}},
          Value{REG_SZ, {0,0,0,0}}, Value{REG_SZ, {0,216,0,0}}, Value{REG_SZ, {0,220,0,0}},
          Value{REG_SZ, {0,0,1,0,0,0}}, Number(22)}) {
      Input input;
      input.data[L"UserName"] = bad;
      Budget budget;
      Require(!ReadSession(L"box", input, budget).username);
    }
    Input input;
    input.data[L"PortNumber"] = Text(L"22");
    input.data[L"UserName"] = Text(L"\U0001F600");
    Budget budget;
    const auto row = ReadSession(L"%XX", input, budget);
    Require(!row.displayName && !row.port && row.username == L"\U0001F600");
    input.deny = true;
    try { ReadSession(L"box", input, budget); return 2; }
    catch (const Failure& error) { Require(error == Failure::io); }
    // Subkey name "a" with terminating NUL = 4, strings 8 + 24 and three DWORDs = 44.
    Input exact;
    exact.data[L"UserName"] = Text(std::wstring((8192 - 48) / 2 - 1, L'a'));
    Budget total;
    for (int i = 0; i < 128; ++i) ReadSession(L"a", exact, total);
    try { ReadSession(L"b", exact, total); return 3; }
    catch (const Failure& error) { Require(error == Failure::bytes); }
    Budget next;
    try { ReadSession(L"ab", exact, next); return 4; }
    catch (const Failure& error) { Require(error == Failure::lineBytes); }
    return 0;
  } catch (...) {
    std::cerr << "Catalog import adapter rejected a synthetic test.\n";
    return 1;
  }
}
