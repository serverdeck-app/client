#pragma once
#include <functional>
#include <string>
#include <string_view>

namespace sd::install {
inline bool CanRetryGuiOpening(std::string_view code) {
  return code != "RECOVERY_REQUIRED" && code != "INVALID_ARTIFACT" &&
    code != "SOURCE_CHANGED" && code != "INSTALL_REQUIRED";
}

// A transient loss during a native prompt is terminal even if the session returns
// before the dialog has finished closing. The driver polls while a prompt is open.
template<class Driver>
bool RunOpeningPrompt(const std::function<bool()>& sameSession, Driver driver) {
  bool active = true;
  const std::function<bool()> allowed = [&] {
    if (active) {
      try { active = sameSession && sameSession(); }
      catch (...) { active = false; }
    }
    return active;
  };
  return allowed() && driver(allowed) && allowed();
}

bool PromptGuiOpeningFailure(const std::wstring& message, bool retry, const std::function<bool()>& sameSession,
    const wchar_t* retryLabel = L"Повторить открытие");
}
