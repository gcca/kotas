import std::io;

enum Status : CInt
{
  OK, ERROR, EXHAUST, NEED_MORE, STOP
}

struct On
{
  OnRun run;
  OnEnd end;
}

alias OnRun = fn Status(void*, String buf);
alias OnEnd = fn Status(void*);
alias Step = fn Status(Parser*, String*);

struct Parser
{
  void* data;
  Step step;
  usz remaining;

  On on_method;
  On on_url;
  On on_version;
  On on_header_name;
  On on_header_value;
  On on_body;
}

fn Parser make_parser() @export("ptth_make_parser") =>
{
  .step = &Parser.parse_start,
  .remaining = 4096 * 10,
};

fn Status Parser.run(&self, String buf) @export("ptth_parser_run")
{
  if (!buf.ptr) return ERROR;
  if (!buf.len) return NEED_MORE;

  while (buf.len > 0)
  {
    if (Status s = self.step(self, &buf), s != NEED_MORE) return s;
  }

  return OK;
}

fn Status Parser.parse_start(&self, String* buf) @inline
{
  *buf = buf.trim_left(" \n");

  if (buf.len > 0)
  {
    self.step = &Parser.parse_method;
    return NEED_MORE;
  }
  return OK;
}

fn Status Parser.parse_method(&self, String* buf) @inline
{
  return self.parse1(buf, ' ', "on_method", skip_spaces(&Parser.parse_url));
}

fn Status Parser.parse_url(&self, String* buf) @inline
{
  *buf = buf.trim_left(" ");
  if (!buf.len) return NEED_MORE;
  return self.parse1(buf, ' ', "on_url", &Parser.parse_version);
}

fn Status Parser.parse_version(&self, String* buf) @inline
{
  return self.parse1(buf, '\r', "on_version", &Parser.parse_header_crlf);
}

fn Status Parser.parse_header_name(&self, String* buf) @inline
{
  *buf = buf.trim_left("\n");
  return self.parse1(buf, ':', "on_header_name", skip_spaces(&Parser.parse_header_value));
}

fn Status Parser.parse_header_value(&self, String* buf) @inline
{
  *buf = buf.trim_left(" ");
  return self.parse1(buf, '\r', "on_header_value", &Parser.parse_header_crlf);
}

fn Status Parser.parse_header_crlf(&self, String* buf) @inline
{
  *buf = buf.trim_left("\n");

  if (!buf.len) return OK;

  if ((*buf)[0] != '\r')
  {
    self.step = &Parser.parse_header_name;
    return NEED_MORE;
  }

  * buf = (*buf)[1..];

  self.step = &Parser.parse_headers_end;
  return NEED_MORE;
}

fn Status Parser.parse_headers_end(&self, String* buf) @inline
{
  if ((*buf)[0] != '\n') return ERROR;

  *buf = (*buf)[1..];

  self.step = &Parser.parse_body;
  return self.parse_body(buf);
}

fn Status Parser.parse_body(&self, String* buf) @inline
{
  usz n = min((usz)buf.len, self.remaining);

  if (n)
  {
    if (self.on_body.run)
    {
      if (Status s = self.on_body.run(self.data, (*buf)[:n]), s != OK) return s;
    }

    * buf = (*buf)[n..];
    self.remaining -= n;
  }

  if (self.remaining) return OK;

  self.step = &Parser.parse_done;

  if (self.on_body.end) return self.on_body.end(self.data);

  return OK;
}

fn Status Parser.parse_done(&self, String*) @inline
{
  return STOP;
}

macro Status Parser.parse1(&self, String* buf, char $br, String $on, Step $step)
{
  if (try pos = buf.index_of_char($br))
  {
    usz len = (usz)pos;

    if (self.$eval($on).run)
    {
      if (Status s = self.$eval($on).run(self.data, (*buf)[:len]), s != OK) return s;
    }

    if (self.$eval($on).end)
    {
      if (Status s = self.$eval($on).end(self.data), s != OK) return s;
    }

    self.step = $step;
    *buf = (*buf)[len + 1..];

    return NEED_MORE;
  }

  if (self.$eval($on).run)
  {
    if (Status s = self.$eval($on).run(self.data, *buf), s != OK) return s;
  }

  return OK;
}

macro Step skip_spaces(Step $next)
{
  return fn Status(Parser* p, String* b)
  {
    while (b.len && (*b)[0] == ' ') * b = (*b)[1..];

    if (b.len) p.step = $next;

    return NEED_MORE;
  };
}

// Tests

struct TestData
{
  DString method;
  DString url;
  DString version;
  DString header_name;
  DString header_value;
  DString body;
}

fn void test_parsing() @test
{
  TestData testdata;

  Parser parser = make_parser();
  parser.data = &testdata;

  parser.on_method = test_on("method");
  parser.on_url = test_on("url");
  parser.on_version = test_on("version");
  parser.on_header_name = test_on("header_name");
  parser.on_header_value = test_on("header_value");

  parser.assert_run("GET /");
  parser.assert_run("test.com/?s=1%023 HTT");
  parser.assert_run("P/1.1\r\nContent-Type: text/plain\r\n");
  parser.assert_run("Accep");
  parser.assert_run("t:*/*\r\n");
  parser.assert_run("Host: test\r\n\r\n");

  testdata.assert_on("method", "GET.");
  testdata.assert_on("url", "/test.com/?s=1%023.");
  testdata.assert_on("version", "HTTP/1.1.");
  testdata.assert_on("header_name", "Content-Type.Accept.Host.");
  testdata.assert_on("header_value", "text/plain.*/*.test.");
}

macro Parser.assert_run(&self, String $buf, Status $status = OK)
{
  assert(self.run($buf) == $status);
}

macro TestData.assert_on(&self, String $field, String $buf)
{
  String result = self.$eval($field).str_view();
  assert(result == $buf, "Assert On[%s]: `%s`:%d == `%s`:%s", $field, result, result.len, $buf, $buf.len);
}

macro On test_on(String $field)
{
  return { test_on_run($field), test_on_end($field) };
}

macro OnRun test_on_run(String $field)
{
  return fn Status(void* d, String buf)
  {
    TestData* data = d;
    data.$eval($field).append_string(buf);
    return OK;
  };
}

macro OnEnd test_on_end(String $field)
{
  return fn Status(void* d)
  {
    return test_on_run($field)(d, ".");
  };
}

fn void test_method() @test
{
  Parser parser = make_parser();

  DString result;
  parser.data = &result;

  parser.on_method.run = fn Status(void* d, String buf)
  {
    ((DString*)d).append_string(buf);
    return OK;
  };

  parser.on_method.end = fn Status(void* d)
  {
    ((DString*)d).append_char('.');
    return OK;
  };

  parser.assert_advance("   ", "");
  parser.assert_advance("GE", "GE");

  parser.step = &Parser.parse_method;
  result.clear();

  parser.assert_advance("GET /pa", "GET.");

  parser.step = &Parser.parse_method;
  result.clear();

  parser.assert_advance("D", "D");
  parser.assert_advance("ELE", "DELE");
  parser.assert_advance("TE /test", "DELETE.");

  parser.step = &Parser.parse_method;
  result.clear();

  parser.assert_advance("PO", "PO");
  parser.assert_advance("S", "POS");
  parser.assert_advance("T", "POST");
  parser.assert_advance(" ", "POST.");
}

macro Parser.assert_advance(&self, String s, String $expected)
{
  self.run(s);
  String result = ((DString*)self.data).str_view();
  assert(result == $expected, "Assert advance [`%s`]: result=`%s` != expected=`%s`", s, result, $expected);
}
