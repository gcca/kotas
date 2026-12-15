module ptth;

enum Status : int
{
  OK, ERROR, STOP
}

alias HandlerPart = fn Status(Parser*, char*, usz);
alias HandlerEnd = fn Status(Parser*);

enum Phase : char
{
  METHOD, URL, VERSION, HEADER_NAME, HEADER_VALUE, HEADER_VALUE_LF, BODY, COMPLETE, ERROR,
}

struct Parser
{
  void* data;
  Phase phase;

  HandlerPart on_method_part;
  HandlerEnd on_method_end;

  HandlerPart on_url_part;
  HandlerEnd on_url_end;

  HandlerPart on_version_part;
  HandlerEnd on_version_end;

  HandlerPart on_header_name_part;
  HandlerEnd on_header_name_end;

  HandlerPart on_header_value_part;
  HandlerEnd on_header_value_end;
}

fn Status Parser.run(&self, char* bptr, usz blen) @export("ptth_parser_run")
{
  if (blen == 0 || bptr == null)
  {
    return STOP;
  }

  switch (self.phase)
  {
    case METHOD:
      return self.parse_method(bptr, blen);
    case URL:
      return self.parse_url(bptr, blen);
    case VERSION:
      return self.parse_version(bptr, blen);
    case HEADER_NAME:
      return self.parse_header_name(bptr, blen);
    case HEADER_VALUE:
    case HEADER_VALUE_LF:
      return self.parse_header_value(bptr, blen);
    case BODY:
      return OK;
    case COMPLETE:
      return OK;
    default:
      unreachable("Unsupporter phase");
  }
}

fn Status Parser.parse_method(&self, char* bptr, usz blen)
{
  return parse1(self, bptr, blen, ' ', self.on_method_part, self.on_method_end, Phase.URL, &Parser.parse_url);
}

fn Status Parser.parse_url(&self, char* bptr, usz blen)
{
  return parse1(self, bptr, blen, ' ', self.on_url_part, self.on_url_end, Phase.VERSION, &Parser.parse_version);
}

fn Status Parser.parse_version(&self, char* bptr, usz blen)
{
  return parse2(self, bptr, blen, '\r', self.on_version_part, self.on_version_end, Phase.HEADER_NAME, &Parser.parse_header_name);
}

fn Status Parser.parse_header_name(&self, char* bptr, usz blen)
{
  return parse1(self, bptr, blen, ':', self.on_header_name_part, self.on_header_name_end, Phase.HEADER_VALUE, &Parser.parse_header_value);
}

fn Status Parser.parse_header_value(&self, char* bptr, usz blen)
{
  if (@skip_lf(bptr, blen)) return OK;

  String buf = (String)bptr[:blen];
  usz end = (usz)(buf.index_of_char('\r') ?? (sz)blen);

  if (self.phase == HEADER_VALUE_LF)
  {
    if (bptr[0] != '\r')
    {
      self.phase = HEADER_NAME;
      return self.parse_header_name(bptr, blen);
    }

    self.phase = BODY;
    return OK;
  }

  if (self.on_header_value_part)
  {
    Status s = self.on_header_value_part(self, bptr, end);
    if (s != OK) return s;
  }

  if (end == blen) return OK;

  if (self.on_header_value_end)
  {
    Status s = self.on_header_value_end(self);
    if (s != OK) return s;
  }

  if (self.phase == HEADER_VALUE)
  {
    if (end + 2 < blen && buf[end + 2] == '\r')
    {
      self.phase = BODY;
      return OK;
    }

    self.phase = HEADER_VALUE_LF;
    return OK;
  }

  self.phase = HEADER_NAME;

  usz nlen = blen - end;

  if (nlen <= 2)
  {
    return OK;
  }

  return self.parse_header_name(bptr + end + 2, nlen - 2);
}

macro Status parse1(Parser* self, char* bptr, usz blen, char c, HandlerPart on_part, HandlerEnd on_end, Phase nxphase, HandlerPart $nxparse)
{
  if (@skip_lf(bptr, blen)) return OK;

  String buf = (String)bptr[:blen];
  usz end = (usz)(buf.index_of_char(c) ?? (sz)blen);

  if (on_part)
  {
    Status s = on_part(self, bptr, end);
    if (s != OK) return s;
  }

  if (end == blen) return OK;

  if (on_end)
  {
    Status s = on_end(self);
    if (s != OK) return s;
  }

  self.phase = nxphase;

  usz nlen = blen - end;

  if (nlen <= 1)
  {
    return OK;
  }

  return $nxparse(self, bptr + end + 1, nlen - 1);
}

macro Status parse2(Parser* self, char* bptr, usz blen, char c, HandlerPart on_part, HandlerEnd on_end, Phase nxphase, HandlerPart $nxparse)
{
  if (@skip_lf(bptr, blen)) return OK;

  String buf = (String)bptr[:blen];
  usz end = (usz)(buf.index_of_char(c) ?? (sz)blen);

  if (on_part)
  {
    Status s = on_part(self, bptr, end);
    if (s != OK) return s;
  }

  if (end == blen) return OK;

  if (on_end)
  {
    Status s = on_end(self);
    if (s != OK) return s;
  }

  self.phase = nxphase;

  usz nlen = blen - end;

  if (nlen <= 2)
  {
    return OK;
  }

  return $nxparse(self, bptr + end + 2, nlen - 2);
}

macro bool @skip_lf(#p, #l)
{
  while (#l > 0 && (*#p == '\n' || *#p == ' '))
  {
    ++#p;
    --#l;
  }

  return #l == 0;
}

// tests

fn void test_pass_data() @test
{
  char[] test = "test";
  bool called = false;
  void*[] data = {&test, &called };

  Parser parser = {
    .data = data,
    .on_method_part = fn(Parser* p, char*, usz)
    {
      void** data = p.data;
      char[] * s = data[0];
      bool* flag = data[1];

      assert(*s == "test");
      assert(!* flag);

      *flag = true;

      return OK;
    },
    .on_method_end = fn(Parser*)
    {
      unreachable("Unexpected method end");
    },
  };

  assert(!parser.run("test", 4));
  assert(called);
}

fn void test_parse_method_partial() @test
{
  Parser parser = {
    .on_method_part = fn(Parser*, char* s, usz l)
    {
      assert(s[:l] == "GE");
      return OK;
    }
    ,
    .on_method_end = fn(Parser*)
    {
      unreachable("Unexpected method end");
    },
  };

  String r = "GE";
  assert(!parser.run(r.ptr, r.len));
}

import std::collections::list;
import std::core::array;

struct TestData
{
  usz step;
  DString all;
  DString part;

  String method;
  String url;
  String version;
  List{String} header_names;
  List{String} header_values;
}

fn void test_parse_all() @test
{
  TestData data;

  defer data.all.free();
  defer data.part.free();

  Parser parser = {
    .data = &data,
    .on_method_part = fn(Parser* p, char* s, usz l)
    {
      TestData* data = p.data;

      switch (data.step)
      {
        case 0:
          assert(data.part.str_view() == "");
          assert(s[:l] == "GE");
          ++data.step;
        case 1:
          assert(data.part.str_view() == "GE");
          assert(s[:l] == "T");
          ++data.step;
      }

      data.all.append_bytes(s[:l]);
      data.part.append_bytes(s[:l]);

      return OK;
    }
    , .on_method_end = fn(Parser* p)
    {
      TestData* data = p.data;

      assert(data.part.str_view() == "GET");
      assert(data.step == 2);

      data.method = data.part.tcopy_str();
      data.part.clear();
      ++data.step;

      return OK;
    }
    ,
    .on_url_part = fn(Parser* p, char* s, usz l)
    {
      TestData* data = p.data;

      switch (data.step)
      {
        case 3:
          assert(data.part.str_view() == "");
          assert(s[:l] == "/test");
        case 4:
          assert(data.part.str_view() == "/test");
          assert(s[:l] == "/part?v");
        case 5:
          assert(data.part.str_view() == "/test/part?v");
          assert(s[:l] == "ar=123");
        case 6:
          assert(data.part.str_view() == "/test/part?var=123");
          assert(s[:l] == "&demo");
        default:
          unreachable("Invalid url step %s", data.step);
      }

      data.all.append_bytes(s[:l]);
      data.part.append_bytes(s[:l]);
      ++data.step;

      return OK;
    }
    ,
    .on_url_end = fn(Parser* p)
    {
      TestData* data = p.data;

      assert(data.part.str_view() == "/test/part?var=123&demo");
      assert(data.step == 7);

      data.url = data.part.tcopy_str();
      data.part.clear();
      ++data.step;

      return OK;
    }
    ,
    .on_version_part = fn(Parser* p, char* s, usz l)
    {
      TestData* data = p.data;

      switch (data.step)
      {
        case 8:
          assert(data.part.str_view() == "");
          assert(s[:l] == "HTT");
        case 9:
          assert(data.part.str_view() == "HTT");
          assert(s[:l] == "P/1.1");
        default:
          unreachable("Invalid version step %s", data.step);
      }

      data.all.append_bytes(s[:l]);
      data.part.append_bytes(s[:l]);
      ++data.step;

      return OK;
    }
    ,
    .on_version_end = fn(Parser* p)
    {
      TestData* data = p.data;

      assert(data.part.str_view() == "HTTP/1.1");
      assert(data.step == 10);

      data.version = data.part.tcopy_str();
      data.part.clear();
      ++data.step;

      return OK;
    }
    ,
    .on_header_name_part = fn(Parser* p, char* s, usz l)
    {
      TestData* data = p.data;
      String ch = (String)s[:l];

      assert(array::contains((String[]){ "", "User-Agen" }, data.part.str_view()));

      assert(array::contains((String[]){ "Host", "User-Agen", "t", "Accept" }, ch));

      data.all.append_bytes(ch);
      data.part.append_bytes(ch);
      ++data.step;

      return OK;
    }
    ,
    .on_header_name_end = fn(Parser* p)
    {
      TestData* data = p.data;

      String part = data.part.str_view();
      assert(array::contains((String[]){ "Host", "User-Agent", "Accept" }, part));

      data.all.append_char('=');
      data.header_names.push(data.part.tcopy_str());
      data.part.clear();
      ++data.step;

      return OK;
    }
    ,
    .on_header_value_part = fn(Parser* p, char* s, usz l)
    {
      TestData* data = p.data;
      String ch = (String)s[:l];

      assert(array::contains((String[]){ "", "here", "ptth" }, data.part.str_view()));

      assert(array::contains((String[]){ "here", "ptth", "", "*/*" }, ch));

      data.all.append_bytes(ch);
      data.part.append_bytes(ch);
      ++data.step;

      return OK;
    }
    ,
    .on_header_value_end = fn(Parser* p)
    {
      TestData* data = p.data;

      assert(array::contains((String[]){ "here", "ptth", "*/*" }, data.part.str_view()));

      data.header_values.push(data.part.tcopy_str());
      data.part.clear();
      ++data.step;

      return OK;
    }
  };

  parser.assertPart(1, "GE");
  parser.assertPart(4, "T /test");
  parser.assertPart(5, "/part?v");
  parser.assertPart(6, "ar=123");
  parser.assertPart(9, "&demo HTT");
  parser.assertPart(15, "P/1.1\r\nHost: here\r");
  parser.assertPart(16, "\nUser-Agen");
  parser.assertPart(19, "t: ptth");
  parser.assertPart(21, "\r\n");
  parser.assertPart(25, "Accept:*/*\r\n\r\n");

  assert(data.all.str_view() ==
  "GET"
  "/test/part?var=123&demo"
  "HTTP/1.1"
  "Host=here"
  "User-Agent=ptth"
  "Accept=*/*"
  );

  assert(data.method == "GET");
  assert(data.url == "/test/part?var=123&demo");
  assert(data.version == "HTTP/1.1");

  assert(data.header_names.len() == 3);
  assert(data.header_values.len() == 3);

  parser.assertHeader(0, "Host", "here");
  parser.assertHeader(1, "User-Agent", "ptth");
  parser.assertHeader(2, "Accept", "*/*");
}

macro Parser.assertPart(&self, usz $step, String $part)
{
  TestData* data = self.data;
  Status s = self.run($part.ptr, $part.len);
  assert(s == OK || s == STOP);
  assert(data.step == $step, "Assert [data.step == $step] [%d] [%d]", data.step, $step);
}

macro Parser.assertHeader(&self, usz $i, String $name, String $value)
{
  TestData* data = self.data;
  assert(data.header_names[$i], $name);
  assert(data.header_values[$i], $value);
}
