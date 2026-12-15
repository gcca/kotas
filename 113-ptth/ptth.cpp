#include "ptth.hpp"

using namespace ptth;

namespace {

template <Step Next> Status SkipSpaces(Parser &p, std::string_view &buf) {
  while (buf.starts_with(' ')) buf.remove_prefix(1);

  if (!buf.empty()) p.step = Next;

  return need_more;
}

template <char c, On Parser::*Field, Step step>
inline Status Parse1(Parser &p, std::string_view &buf) {
  const auto pos = buf.find(c);
  auto part = buf.substr(0, pos);
  const auto len = part.size();

  const auto &on = p.*Field;

  if (on.run && len > 0)
    if (auto s = on.run(p.data, part); s != ok) return s;

  buf.remove_prefix(len);

  if (pos == std::string_view::npos) return ok;

  if (on.end)
    if (auto s = on.end(p.data); s != ok) return s;

  buf.remove_prefix(1);
  p.step = step;

  return need_more;
}

Status Done(Parser &, std::string_view &) { return stop; }

Status ParseBody(Parser &p, std::string_view &buf) {
  auto part = buf.substr(0, p.remaining);
  const auto n = part.size();

  if (n && p.on_body.run)
    if (auto s = p.on_body.run(p.data, part); s != ok) return s;

  buf.remove_prefix(n);
  p.remaining -= n;

  if (p.remaining) return ok;

  p.step = Done;

  return p.on_body.end ? p.on_body.end(p.data) : ok;
}

Status ParseHeadersEnd(Parser &p, std::string_view &buf) {
  if (buf.front() != '\n') return invalid;

  buf.remove_prefix(1);
  p.step = ParseBody;

  return ParseBody(p, buf);
}

Status ParseHeaderCrlf(Parser &, std::string_view &) noexcept;

Status ParseHeaderValue(Parser &p, std::string_view &buf) noexcept {
  return Parse1<'\r', &Parser::on_header_value, ParseHeaderCrlf>(p, buf);
}

Status ParseHeaderName(Parser &p, std::string_view &buf) noexcept {
  return Parse1<':', &Parser::on_header_name, SkipSpaces<ParseHeaderValue>>(
      p, buf);
}

Status StartHeader(Parser &p, std::string_view &buf) noexcept {
  if (buf.front() == '\r') {
    buf.remove_prefix(1);
    p.step = ParseHeadersEnd;
  } else {
    p.step = ParseHeaderName;
  }

  return need_more;
}

Status ParseHeaderCrlf(Parser &p, std::string_view &buf) noexcept {
  if (buf.front() != '\n') return invalid;

  buf.remove_prefix(1);
  p.step = StartHeader;

  return need_more;
}

Status ParseVersion(Parser &p, std::string_view &buf) noexcept {
  return Parse1<'\r', &Parser::on_version, ParseHeaderCrlf>(p, buf);
}

Status ParseUrl(Parser &p, std::string_view &buf) noexcept {
  return Parse1<' ', &Parser::on_url, ParseVersion>(p, buf);
}

Status ParseMethod(Parser &p, std::string_view &buf) noexcept {
  return Parse1<' ', &Parser::on_method, ParseUrl>(p, buf);
}

Status ParseStart(Parser &p, std::string_view &buf) noexcept {
  while ((not buf.empty()) and (buf.front() == ' ' or buf.front() == '\n'))
    buf.remove_prefix(1);
  if (not buf.empty()) p.step = ParseMethod;
  return need_more;
}

} // namespace

Parser::Parser() : step{ParseStart} {}

Status Parser::Run(std::string_view buf) {
  while (!buf.empty())
    if (auto s = step(*this, buf); s != need_more) return s;
  return ok;
}
