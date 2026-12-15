#include <gtest/gtest.h>
#include <string>

#include "ptth.hpp"

TEST(Parser, Parsing) {
  std::string method, url, version, names, values;
  auto capture = [](std::string &out) -> ptth::On {
    return {[&out](void *, std::string_view part) {
              out.append(part);
              return ptth::ok;
            },
            [&out](void *) {
              out += '.';
              return ptth::ok;
            }};
  };

  ptth::Parser parser;
  parser.on_method = capture(method);
  parser.on_url = capture(url);
  parser.on_version = capture(version);
  parser.on_header_name = capture(names);
  parser.on_header_value = capture(values);

  ASSERT_EQ(parser.Run("GE"), ptth::ok);
  ASSERT_EQ(parser.Run("T /test?s=1%32 HTTP/1.1\r\n"), ptth::ok);
  ASSERT_EQ(parser.Run("Content-Typ"), ptth::ok);
  ASSERT_EQ(parser.Run("e: text/plain\r\nAccept:"), ptth::ok);
  ASSERT_EQ(parser.Run(" */*\r\n"), ptth::ok);

  ASSERT_EQ(method, "GET.");
  ASSERT_EQ(url, "/test?s=1%32.");
  ASSERT_EQ(version, "HTTP/1.1.");
  ASSERT_EQ(names, "Content-Type.Accept.");
  ASSERT_EQ(values, "text/plain.*/*.");
}
