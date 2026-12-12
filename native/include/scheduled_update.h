#pragma once

#include "startup_update.h"

namespace sd::install {

struct ScheduledUpdatePorts {
  SetupValidator validateSetup;
  std::function<std::optional<updates::Policy>(const Installation&)> loadPolicy;
  std::function<void()> checkSession;
  updates::UpdateService::Clock uptime;
  updates::UpdateService::Clock utc;
  std::optional<uint64_t> startedAt;
  updates::CatalogSource* source = nullptr;
  updates::ArtifactTransport* artifacts = nullptr;
};

// A false result means this invocation did not permit a helper to apply files.
bool RunScheduledUpdate(const Paths& paths, const updates::Version& mapped, Registration& registration,
                        HandoffPort& handoff, const ScheduledUpdatePorts& ports);

}  // namespace sd::install
