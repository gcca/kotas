#include "ptth.h"

#include <stdio.h>
#include <string.h>

struct Capture {
  char method[16], url[64], version[16], names[64], values[64];
};

static enum Status append(char *dst, size_t capacity, const char *part, size_t len) {
  size_t used = strlen(dst);
  if (len >= capacity - used) return exhaust;
  memcpy(dst + used, part, len);
  dst[used + len] = '\0';
  return ok;
}

#define CAPTURE(field)                                                         \
  static enum Status field##_run(void *data, const char *part, size_t len) {   \
    struct Capture *c = data;                                                  \
    return append(c->field, sizeof c->field, part, len);                       \
  }                                                                            \
  static enum Status field##_end(void *data) { return field##_run(data, ".", 1); }

CAPTURE(method)
CAPTURE(url)
CAPTURE(version)
CAPTURE(names)
CAPTURE(values)

#define CHECK(expr)                                                            \
  do {                                                                         \
    if (!(expr)) {                                                             \
      fprintf(stderr, "Line %d failed: %s\n", __LINE__, #expr);                \
      return 1;                                                                \
    }                                                                          \
  } while (0)

int main(void) {
  struct Capture data = {0};
  struct Parser parser = ptth_make_parser();
  parser.data = &data;
  parser.on_method = (struct On){method_run, method_end};
  parser.on_url = (struct On){url_run, url_end};
  parser.on_version = (struct On){version_run, version_end};
  parser.on_header_name = (struct On){names_run, names_end};
  parser.on_header_value = (struct On){values_run, values_end};

  const char *parts[] = {"GE", "T /test?s=1%32 HTTP/1.1\r\n", "Content-Typ",
                         "e: text/plain\r\nAccept:", " */*\r\n", "\r", "\n"};
  for (size_t i = 0; i < sizeof parts / sizeof parts[0]; ++i)
    CHECK(ptth_parser_run(&parser, parts[i], strlen(parts[i])) == ok);

  CHECK(strcmp(data.method, "GET.") == 0);
  CHECK(strcmp(data.url, "/test?s=1%32.") == 0);
  CHECK(strcmp(data.version, "HTTP/1.1.") == 0);
  CHECK(strcmp(data.names, "Content-Type.Accept.") == 0);
  CHECK(strcmp(data.values, "text/plain.*/*.") == 0);
  puts("Parser.Parsing passed");
  return 0;
}
