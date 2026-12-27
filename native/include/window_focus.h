#pragma once

namespace sd {
struct WindowFocus {
  bool has_child;
  bool active;
  bool visible;
  bool minimized;
  bool child_focused;

  constexpr bool ShouldForward() const {
    return has_child && active && visible && !minimized && !child_focused;
  }
};
}  // namespace sd
