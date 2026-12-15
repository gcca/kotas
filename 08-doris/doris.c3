import std::io;
import std::net::os;

alias OnConnect = fn void(void*, CInt);
alias OnClose = fn void(void*);
alias OnWrite = fn void(void*, CInt);
alias OnResolved = fn void(void*, CInt, AddrInfo*);
alias OnTimer = fn void(void*);

extern fn void* uv_default_loop();
extern fn CInt uv_run(void*, CInt);
extern fn CInt uv_loop_close(void*);
extern fn void uv_close(void*, OnClose);
extern fn CInt uv_write(void*, void*, UvBuf*, CUInt, OnWrite);

extern fn usz uv_handle_size(CInt);
extern fn usz uv_req_size(CInt);

extern fn void uv_req_set_data(void*, void*);
extern fn void* uv_req_get_data(void*);

extern fn CInt uv_tcp_init(void*, void*);
extern fn CInt uv_tcp_connect(void*, void*, void*, OnConnect);
extern fn CInt uv_fileno(void* handle, NativeSocket* fd);

struct Linger
{
  CInt onoff;
  CInt seconds;
}

extern fn CInt uv_getaddrinfo(void*, void*, OnResolved, ZString, ZString, AddrInfo*);
extern fn void uv_freeaddrinfo(AddrInfo*);

extern fn CInt uv_timer_init(void*, void*);
extern fn CInt uv_timer_start(void*, OnTimer, ulong, ulong);

struct UvBuf
{
  char* ptr;
  usz len;
}

fn void main(String[] vargs)
{
  if (vargs.len < 4)
  {
    io::eprintn("Usage: ");
    return;
  }

  Args args = {
    .host = vargs[1],
    .port = vargs[2],
    .path = vargs[3],
  };

  foreach (arg : vargs[4..])
  {
    switch (arg)
    {
      case "--tls":
        args.tls = true;
      case "--help":
      case "-h":
        io::printn("Usage: ");
        return;
      default:
        io::printfn("Unknown argument: %s", arg);
        return;
    }
  }

  void* loop = uv_default_loop();
  if (!loop)
  {
    io::eprintn("Error creating loop");
    return;
  }
  defer uv_loop_close(loop);

  void* timer = malloc((sz)uv_handle_size(13));
  defer free(timer);

  if (uv_timer_init(loop, timer) < 0)
  {
    io::eprintfn("Error timer");
    return;
  }

  for (;;)
  {
    for (usz i = 0; i < 3; i++) work(loop, &args);

    if (uv_timer_start(timer, &on_timer, 2000, 0) < 0) break;

    uv_run(loop, 0);
  }

  uv_close(timer, null);
  uv_run(loop, 0);
}

fn void work(void* loop, Args* args)
{
  void* tcp = malloc((sz)uv_handle_size(12));
  defer free(tcp);

  void* req = malloc((sz)uv_req_size(2));
  defer free(req);

  void* dns = malloc((sz)uv_req_size(8));
  defer free(dns);

  if (uv_tcp_init(loop, tcp) < 0)
  {
    io::eprintn("Failed tcp init");
    return;
  }

  String http = string::format(mem,
    "GET %s HTTP/1.1\r\nHost: %s:%s\r\nConnection: close\r\n\r\n",
    args.path, args.host, args.port);
  defer free(http.ptr);

  void* wr = malloc((sz)uv_req_size(3));
  defer free(wr);

  Client client = { tcp, req, args, wr, { http.ptr, http.len } };

  uv_req_set_data(dns, &client);
  uv_req_set_data(req, &client);

  AddrInfo hints = { .ai_socktype = os::SOCK_STREAM };

  CInt rc = uv_getaddrinfo(loop, dns, &on_resolved, (ZString)args.host.ptr, (ZString)args.port.ptr, &hints);

  if (rc < 0)
  {
    io::printfn("Lookup error (%d)", rc);
  } else
  {
    uv_run(loop, 0);
  }

  uv_close(tcp, null);
  uv_run(loop, 0);
}

fn void on_timer(void*){
  io::printn("Time");
}

struct Client
{
  void* tcp;
  void* req;
  Args* args;
  void* wr;
  UvBuf buf;
}

struct Args
{
  String host;
  String port;
  String path;
  bool tls;
}

fn void on_resolved(void* req, CInt status, AddrInfo* res)
{
  if (status < 0)
  {
    io::printfn("Lookup failed (%d)", status);
    return;
  }

  defer uv_freeaddrinfo(res);

  io::printn("Host resolved");

  Client* c = uv_req_get_data(req);

  CInt rc = uv_tcp_connect(c.req, c.tcp, (void*)res.ai_addr, &on_conn);

  if (rc < 0) io::printfn("Connect error (%d)", rc);
}

fn void on_conn(void* req, CInt status)
{
  if (status < 0)
  {
    io::eprintfn("Connection failed (%d)", status);
    return;
  }

  io::printn("Connected");

  Client* c = uv_req_get_data(req);

  NativeSocket fd;
  if (uv_fileno(c.tcp, &fd) < 0)
  {
    io::eprintn("Error fileno");
    return;
  }
  Linger linger = { 1, 0 };
  CInt size = 64 * 1024;
  if (os::setsockopt(fd, os::SOL_SOCKET, os::SO_LINGER,
      &linger, Linger::size) < 0)
  {
    io::eprintn("SO_LINGER failed");
    return;
  }
  if (os::setsockopt(fd, os::SOL_SOCKET, os::SO_RCVBUF,
      &size, CInt::size) < 0)
  {
    io::eprintn("SO_RCVBUF failed");
    return;
  }

  CInt rc = uv_write(c.wr, c.tcp, &c.buf, 1, &on_write);

  if (rc < 0) io::eprintfn("Write error (%d)", rc);
}

fn void on_write(void* req, CInt status)
{
  if (status < 0)
  {
    io::printfn("Write faile (%d)", status);
    return;
  }

  io::printn("Request sent");
}
