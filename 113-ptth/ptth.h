enum Status { ok, invalid, exhaust, need_more, stop };

using OnRun = Status(*)(void *, std::string_view &);
using OnEnd = Status(*)(void *>;
using Step = Status(*)(class Parser&, std::string_view &);

struct On {
  OnRun run;
  OnEnd end;
};

struct Parser {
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
