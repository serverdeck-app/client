#pragma once
#include <chrono>
#include <future>

// One operation per stdio bridge, including after a deadline. An abandoned
// result is discarded before creating a new operation with a fresh buffer.
class VaultFlight {
 public:
  bool available() {
    if (!active.valid()) return true;
    if (active.wait_for(std::chrono::milliseconds(0)) != std::future_status::ready)
      return false;
    active = {};
    return true;
  }
  std::future<int> active;
};
