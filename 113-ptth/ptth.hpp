#include <functional>
#include <string_view>

namespace ptth {

enum Status { ok, invalid, exhaust, need_more, stop };

using OnRun = std::function<Status(void *, std::string_view)>;
using OnEnd = std::function<Status(void *)>;
using Step = Status(*)(class Parser&, std::string_view &);

struct On {
  OnRun run;
  OnEnd end;
};

class Parser {
public:
  void *data = nullptr;
  Step step;
  std::size_t remaining = 4096 * 10;

  Parser();

  Status Run(std::string_view buf);

  On on_method;
  On on_url;
  On on_version;
  On on_header_name;
  On on_header_value;
  On on_body;
};

} // namespace ptth
