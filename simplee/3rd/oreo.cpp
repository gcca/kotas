#include <trantor/net/EventLoop.h>
#include <trantor/net/TcpServer.h>
#include <trantor/utils/Logger.h>

#include <llhttp.h>

namespace {
struct StringHash {
  static constexpr std::size_t fixedRandomNumber = 0xA7F3B291C84D6E05ULL;

  std::size_t operator()(const std::string_view &str) const noexcept {
    const std::size_t A = 6665339;
    const std::size_t B = 2534641;
    std::size_t h = fixedRandomNumber;
    for (char ch : str) h = (h * A) ^ (ch * B);
    return h;
  }
};
} // namespace

struct State;

extern "C" {
State *oreoStateCreate();
void oreoStateDestroy(State *);
void oreoSMethodSet(State *, const char *);
int oreoSUrlAppend(State *, const char *, std::size_t);
int oreoSHeaderAdd(State *, const char *, std::size_t, const char *,
                   std::size_t);
}

struct Session {
  llhttp_t parser;

  std::unique_ptr<State, decltype(&oreoStateDestroy)> state{oreoStateCreate(),
                                                            &oreoStateDestroy};

  std::string hfield, hvalue;
  std::size_t remaining = 16384;

  explicit Session() {
    static const auto settings = [] {
      llhttp_settings_t s{};

      s.on_method_complete = [](llhttp_t *p) -> int {
        auto &s = *static_cast<Session *>(p->data);

        const auto method = static_cast<llhttp_method_t>(llhttp_get_method(p));
        const char *name = llhttp_method_name(method);

        if (!name) return -1;

        oreoSMethodSet(s.state.get(), name);

        return 0;
      };

      s.on_url = [](llhttp_t *p, const char *data, std::size_t len) -> int {
        auto &s = *static_cast<Session *>(p->data);

        if (len > s.remaining) return -1;
        s.remaining -= len;

        return oreoSUrlAppend(s.state.get(), data, len);
      };

      s.on_header_field = appendHeader<&Session::hfield>;
      s.on_header_value = appendHeader<&Session::hvalue>;
      s.on_header_value_complete = [](llhttp_t *p) {
        if (p->flags & F_TRAILING) return 0;

        auto &s = *static_cast<Session *>(p->data);
        if (s.remaining < 2) return -1;
        s.remaining -= 2;

        std::transform(s.hfield.cbegin(), s.hfield.cend(), s.hfield.begin(),
                       [](std::uint8_t c) { return std::tolower(c); });

        const int res =
            oreoSHeaderAdd(s.state.get(), s.hfield.data(), s.hfield.size(),
                           s.hvalue.data(), s.hvalue.size());

        s.hfield.clear();
        s.hvalue.clear();

        return res;
      };

      s.on_message_complete = [](llhttp_t *) -> int { return HPE_PAUSED; };

      return s;
    }();

    llhttp_init(&parser, HTTP_REQUEST, &settings);
    parser.data = this;
  }

  template <std::string Session::*part>
  static int appendHeader(llhttp_t *p, const char *data, std::size_t len) {
    if (p->flags & F_TRAILING) return 0;

    auto &s = *static_cast<Session *>(p->data);
    if (len > s.remaining) return -1;
    s.remaining -= len;

    if (len) (s.*part).append(data, len);

    return 0;
  }
};

extern "C" {
void oreo_log(trantor::Logger::LogLevel level, const char *data,
              std::size_t len, const char *file, int line) {
  using L = trantor::Logger;
  L(L::SourceFile(file), line, level).stream().append(data, len);
}

void oreo_conn_send(trantor::TcpConnection *conn, const char *data,
                    std::size_t len) {
  conn->send(data, len);
}

void oreo_conn_shutdown(trantor::TcpConnection *conn) { conn->shutdown(); }

void oreo_listen(std::uint16_t port,
                 void (*HandleOk)(trantor::TcpConnection *, State *),
                 void (*HandleErr)(trantor::TcpConnection *)) {
  trantor::EventLoop loop;
  trantor::TcpServer server(&loop, trantor::InetAddress("0.0.0.0", port),
                            "oreo");

  server.setConnectionCallback([](const trantor::TcpConnectionPtr &conn) {
    if (!conn->connected()) return;

    auto s = std::make_shared<Session>();

    if (!s->state) {
      LOG_ERROR << "State allocation failed";
      conn->forceClose();
      return;
    }

    conn->setContext(std::move(s));
  });

  server.setRecvMessageCallback(
      [HandleOk, HandleErr](const trantor::TcpConnectionPtr &conn,
                            trantor::MsgBuffer *buf) {
        auto s = conn->getContext<Session>();
        if (!s) {
          buf->retrieveAll();
          return;
        }

        auto *p = &s->parser;

        if (llhttp_get_errno(p) != HPE_OK) {
          buf->retrieveAll();
          return;
        }

        const auto res = llhttp_execute(p, buf->peek(), buf->readableBytes());
        buf->retrieveAll();

        switch (res) {
        case HPE_OK:
          return;
        case HPE_PAUSED:
          HandleOk(conn.get(), s->state.get());
          return;
        default:
          HandleErr(conn.get());
        }
      });

  server.start();
  loop.loop();
}
}
