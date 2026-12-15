#include <drogon/HttpClient.h>
#include <drogon/drogon.h>

using Handler = void (*)(const drogon::HttpRequest *, drogon::HttpResponse *);

extern "C" {
drogon::HttpRequestPtr *drogon_req_init() {
  try {
    return new drogon::HttpRequestPtr(drogon::HttpRequest::newHttpRequest());
  } catch (...) {
    return nullptr;
  }
}

void drogon_req_deinit(drogon::HttpRequestPtr *r) { delete r; }

void drogon_req_setMethod(drogon::HttpRequestPtr *r, drogon::HttpMethod m) {
  (*r)->setMethod(m);
}

void drogon_req_setPath(drogon::HttpRequestPtr *r, const char *p) {
  (*r)->setPath(p);
}

const void *drogon_req_getRoutingParameter(const drogon::HttpRequest *req,
                                           std::size_t i, std::size_t *len) {
  const auto &params = req->getRoutingParameters();
  if (i >= params.size())
    return nullptr;
  *len = params[i].size();
  return params[i].data();
}

void drogon_res_setContentTypeCode(drogon::HttpResponse *r,
                                   drogon::ContentType c) {
  r->setContentTypeCode(c);
}

void drogon_res_setBody(drogon::HttpResponse *r, const char *data,
                        std::size_t len) {
  r->setBody(std::string(data, len));
}

void drogon_registerHandler(const char *path, Handler handler) {
  drogon::app().registerHandler(
      path,
      [handler](const drogon::HttpRequestPtr &req,
                std::function<void(const drogon::HttpResponsePtr &)> &&reply) {
        auto res = drogon::HttpResponse::newHttpResponse();
        res->setContentTypeCode(drogon::CT_TEXT_PLAIN);
        handler(req.get(), res.get());
        reply(res);
      },
      {drogon::Get});
}

void drogon_run() { drogon::app().addListener("0.0.0.0", 8000).run(); }

void drogon_log(int level, const char *data, std::size_t len, const char *file,
                int line) {
  using L = trantor::Logger;

  if (level < L::logLevel() || level > L::kFatal)
    return;

  L(L::SourceFile(file), line, static_cast<L::LogLevel>(level))
      .stream()
      .append(data, len);
}

drogon::HttpClientPtr *drogon_client_init(const char *origin) noexcept {
  try {
    auto c = drogon::HttpClient::newHttpClient(origin);
    return c ? new drogon::HttpClientPtr(c) : nullptr;
  } catch (...) {
    return nullptr;
  }
}

void drogon_client_deinit(drogon::HttpClientPtr *c) { delete c; }
}
