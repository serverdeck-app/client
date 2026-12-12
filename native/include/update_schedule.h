#pragma once

#include "installation.h"

namespace sd::install {

struct UpdateTask {
  std::wstring name, sid;
  std::filesystem::path executable, directory;
};

enum class UpdateTaskState { missing, foreign, owned, matching };

struct UpdateTaskTimes { std::wstring registeredUtc, firstRunUtc; };
struct ObservedUpdateTask {
  UpdateTaskState state = UpdateTaskState::missing;
  UpdateTaskTimes times;
};

struct UpdateTaskScheduler {
  virtual ~UpdateTaskScheduler() = default;
  virtual ObservedUpdateTask Inspect(const UpdateTask& task) = 0;
  virtual void Register(const UpdateTask& task, const UpdateTaskTimes& times, bool replace) = 0;
  virtual void Remove(const UpdateTask& task) = 0;
};

std::wstring EncodeUpdateTask(const UpdateTask& task, const UpdateTaskTimes& times);
bool ValidUpdateTaskTimes(const UpdateTaskTimes& times);
void ReconcileUpdateTask(const Paths& paths, bool enabled, UpdateTaskScheduler& scheduler, FILETIME now, bool revalidate = false);
void ReconcileWindowsUpdateTask(const Paths& paths, bool enabled, bool revalidate = false);

}  // namespace sd::install
