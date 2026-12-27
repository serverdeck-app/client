#include "release_catalog.h"
#include <charconv>
namespace sd::updates {
Version ParseVersion(const std::string& value) {
  Version result;
  result.text = value;
  size_t start = 0;
  for (int i = 0; i < 3; ++i) {
    auto end = i == 2 ? value.size() : value.find('.', start);
    if (end == std::string::npos || end <= start || end - start > 5 ||
        (value[start] == '0' && end != start + 1)) throw Failure("INVALID_RELEASE");
    const auto parsed = std::from_chars(value.data() + start, value.data() + end, result.parts[i]);
    if (parsed.ec != std::errc() || parsed.ptr != value.data() + end) throw Failure("INVALID_RELEASE");
    start = end + 1;
  }
  return result;
}
}
