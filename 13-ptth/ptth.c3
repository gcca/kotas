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

alias OnRun = fn Status(Parser*, char*, usz);
alias OnEnd = fn Status(Parser*);
alias Step = fn Status(Parser*, char**, usz*);

struct Parser
{
  void* data;
  Step step;

  On on_method;
  On on_url;
  On on_version;
  On on_header_name;
  On on_header_value;
  On on_body;
}

fn Parser make_parser() @export("ptth_make_parser") =>
{
  .step = &Parser.parse_start
};

fn Status Parser.run(&self, char* bptr, usz blen) @export("ptth_parser_run")
{
  if (!bptr) return ERROR;
  if (!blen) return NEED_MORE;

  while (blen > 0)
  {
    if (Status s = self.step(self, &bptr, &blen), s != NEED_MORE) return s;
  }

  return OK;
}

fn Status Parser.parse_start(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;
  if (*blen > 0)
  {
    self.step = &Parser.parse_method;
    return NEED_MORE;
  }
  return OK;
}

fn Status Parser.parse_method(&self, char** bptr, usz* blen) @inline
{
  return self.parse1(bptr, blen, ' ', "on_method", &Parser.parse_url);
}

fn Status Parser.parse_url(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;
  return self.parse1(bptr, blen, ' ', "on_url", &Parser.parse_version);
}

fn Status Parser.parse_version(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;
  return self.parse2(bptr, blen, "on_version", &Parser.parse_header_crlf);
}

fn Status Parser.parse_header_name(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;
  return self.parse1(bptr, blen, ':', "on_header_name", &Parser.parse_header_value);
}

fn Status Parser.parse_header_value(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;
  return self.parse2(bptr, blen, "on_header_value", &Parser.parse_header_crlf);
}

fn Status Parser.parse_header_crlf(&self, char** bptr, usz* blen) @inline
{
  if (catch err = @skip_spc(*bptr, *blen)) return EXHAUST;

  if (!* blen) return OK;

  if (**bptr != '\r')
  {
    self.step = &Parser.parse_header_name;
    return NEED_MORE;
  }

  * bptr += 1;
  *blen -= 1;

  self.step = &Parser.parse_headers_end;
  return NEED_MORE;
}

fn Status Parser.parse_headers_end(&self, char** bptr, usz* blen) @inline
{
  if (**bptr != '\n') return ERROR;

  *bptr += 1;
  *blen -= 1;

  self.step = &Parser.parse_body;
  return NEED_MORE;
}

fn Status Parser.parse_body(&self, char** bptr, usz* blen) @inline
{
  return OK;
}

macro Status Parser.parse1(&self, char** bptr, usz* blen, char $br, String $on, Step $step)
{
  usz maxlen = 1024;
  String buf = (String)(*bptr)[:min(*blen, maxlen)];

  if (try pos = buf.index_of_char($br))
  {
    usz len = (usz)pos;

    if (self.$eval($on).run)
    {
      if (Status s = self.$eval($on).run(self, buf.ptr, len), s != OK) return s;
    }

    if (self.$eval($on).end)
    {
      if (Status s = self.$eval($on).end(self), s != OK) return s;
    }

    self.step = $step;
    *bptr += pos + 1;
    *blen -= len + 1;

    return NEED_MORE;
  }

  if (self.$eval($on).run)
  {
    if (Status s = self.$eval($on).run(self, buf.ptr, buf.len), s != OK) return s;
  }

  return OK;
}

macro Status Parser.parse2(&self, char** bptr, usz* blen, String $on, Step $step)
{
  usz maxlen = 1024;
  String buf = (String)(*bptr)[:min(*blen, maxlen)];

  if (try pos = buf.index_of_char('\r'))
  {
    usz len = (usz)pos;

    if (self.$eval($on).run)
    {
      if (Status s = self.$eval($on).run(self, buf.ptr, len), s != OK) return s;
    }

    if (self.$eval($on).end)
    {
      if (Status s = self.$eval($on).end(self), s != OK) return s;
    }

    self.step = $step;
    *bptr += pos + 1;
    *blen -= len + 1;

    return NEED_MORE;
  }

  if (self.$eval($on).run)
  {
    if (Status s = self.$eval($on).run(self, buf.ptr, buf.len), s != OK) return s;
  }

  return OK;
}

faultdef EXHAUST;

macro void? @skip_spc(#bptr, #blen)
{
  usz maxlen = 1024;
  while (#blen > 0 && (*#bptr == ' ' || *#bptr == '\n'))
  {
    if (!--maxlen) return EXHAUST~;
    ++#bptr;
    --#blen;
  }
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
  assert(self.run($buf.ptr, $buf.len) == $status);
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
  return fn Status(Parser* parser, char* bptr, usz blen)
  {
    TestData* data = parser.data;
    data.$eval($field).append_string((String)bptr[:blen]);
    return OK;
  };
}

macro OnEnd test_on_end(String $field)
{
  return fn Status(Parser* parser)
  {
    TestData* data = parser.data;
    data.$eval($field).append_char('.');
    return OK;
  };
}

fn void test_method() @test
{
  Parser parser = make_parser();

  DString result;
  parser.data = &result;

  parser.on_method.run = fn Status(Parser* parser, char* bptr, usz blen)
  {
    String buf = (String)bptr[:blen];
    ((DString*)parser.data).append_string(buf);
    return OK;
  };

  parser.on_method.end = fn Status(Parser* parser)
  {
    ((DString*)parser.data).append_char('.');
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

fn void test_url() @test
{
  Parser parser;
  DString result;

  parser.step = &Parser.parse_url;
  parser.data = &result;

  parser.on_url.run = fn Status(Parser* parser, char* bptr, usz blen)
  {
    String buf = (String)bptr[:blen];
    ((DString*)parser.data).append_string(buf);
    return OK;
  };

  parser.on_url.end = fn Status(Parser* parser)
  {
    ((DString*)parser.data).append_char('.');
    return OK;
  };
}

macro Parser.assert_advance(&self, String s, String $expected)
{
  self.run(s.ptr, s.len);
  String result = ((DString*)self.data).str_view();
  assert(result == $expected, "Assert advance [`%s`]: result=`%s` != expected=`%s`", s, result, $expected);
}
