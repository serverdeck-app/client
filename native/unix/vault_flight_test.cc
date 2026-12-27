#include "vault_flight.h"
int main() {
  VaultFlight flight;
  std::promise<int> old;
  flight.active = old.get_future();
  for (int i = 0; i < 100; ++i)
    if (flight.available()) return 1;
  old.set_value(0);
  if (!flight.available() || flight.active.valid()) return 2;
  std::promise<int> current;
  flight.active = current.get_future();
  current.set_value(-1);
  return flight.active.get() == -1 ? 0 : 3;
}
