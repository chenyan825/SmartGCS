#include "McpHttpServer.h"

#include <QtCore/QFuture>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>
#include <QtCore/QJsonParseError>
#include <QtCore/QPromise>
#include <QtCore/QUrlQuery>
#include <QtCore/QUuid>
#include <QtHttpServer/QHttpServerRequest>
#include <QtHttpServer/QHttpServerResponder>
#include <QtHttpServer/QHttpServerResponse>
#include <QtNetwork/QHostAddress>
#include <QtNetwork/QHttpHeaders>

#include "McpProtocolRouter.h"
#include "McpUiAutomation.h"
#include "QGCLoggingCategory.h"

QGC_LOGGING_CATEGORY(McpHttpServerLog, "McpBridge.HttpServer")

McpHttpServer::McpHttpServer(McpProtocolRouter *router, McpUiAutomation *uiAutomation, QObject *parent)
    : QObject(parent)
    , _router(router)
    , _uiAutomation(uiAutomation)
{
    _sseHeartbeatTimer.setInterval(15000);
    connect(&_sseHeartbeatTimer, &QTimer::timeout, this, &McpHttpServer::_sendSseKeepAlive);
}

McpHttpServer::~McpHttpServer()
{
    stop();
}

bool McpHttpServer::start(const QString &host,
                          quint16 port,
                          const QString &token,
                          bool requireAuthOnLoopback,
                          QString *errorOut)
{
    stop();

    _host = host.trimmed().isEmpty() ? QStringLiteral("127.0.0.1") : host.trimmed();
    _port = port == 0 ? 19100 : port;
    _token = token;
    _requireAuthOnLoopback = requireAuthOnLoopback;

    if (!_routesRegistered) {
        _registerRoutes();
        _routesRegistered = true;
    }

    QHostAddress addr;
    if (_host.compare(QStringLiteral("localhost"), Qt::CaseInsensitive) == 0) {
        addr = QHostAddress::LocalHost;
    } else if (!addr.setAddress(_host)) {
        if (errorOut) *errorOut = QStringLiteral("Invalid bind address: %1").arg(_host);
        return false;
    }

    _tcpServer = new QTcpServer(this);
    if (!_tcpServer->listen(addr, _port)) {
        const QString err = _tcpServer->errorString();
        delete _tcpServer;
        _tcpServer = nullptr;
        if (errorOut) *errorOut = QStringLiteral("Failed to listen on %1:%2 (%3)").arg(_host).arg(_port).arg(err);
        qCWarning(McpHttpServerLog) << "Listen failed:" << _host << _port << err;
        return false;
    }

    if (!_httpServer.bind(_tcpServer)) {
        delete _tcpServer;
        _tcpServer = nullptr;
        if (errorOut) *errorOut = QStringLiteral("Failed to bind QHttpServer");
        return false;
    }

    _port = _tcpServer->serverPort();
    _sseHeartbeatTimer.start();
    qCInfo(McpHttpServerLog) << "MCP HTTP server listening on" << _host << _port
                             << "authEnforced=" << authEnforced();
    return true;
}

void McpHttpServer::stop()
{
    _sseHeartbeatTimer.stop();
    _sseSessions.clear();
    _sseSessionOrder.clear();
    if (_tcpServer) {
        if (_tcpServer->isListening()) {
            _tcpServer->close();
        }
        _tcpServer->deleteLater();
        _tcpServer = nullptr;
    }
}

bool McpHttpServer::isRunning() const
{
    return _tcpServer && _tcpServer->isListening();
}

bool McpHttpServer::_isLoopbackBind() const
{
    return _host == QLatin1String("127.0.0.1")
        || _host.compare(QLatin1String("localhost"), Qt::CaseInsensitive) == 0
        || _host == QLatin1String("::1");
}

bool McpHttpServer::authEnforced() const
{
    if (_token.isEmpty()) {
        return false;
    }
    return !_isLoopbackBind() || _requireAuthOnLoopback;
}

bool McpHttpServer::_isAuthorized(const QHttpServerRequest &request) const
{
    if (!authEnforced()) {
        return true;
    }
    const QByteArray auth = request.headers().combinedValue("Authorization");
    const QByteArray expected = QByteArrayLiteral("Bearer ") + _token.toUtf8();
    if (auth.trimmed() == expected) {
        return true;
    }
    const QUrlQuery query(request.url());
    const QString queryToken = query.queryItemValue(QStringLiteral("token"));
    return !queryToken.isEmpty() && queryToken == _token;
}

bool McpHttpServer::_isAllowedOrigin(const QHttpServerRequest &request) const
{
    const QByteArray origin = request.headers().combinedValue("Origin").trimmed();
    if (origin.isEmpty() || !_isLoopbackBind()) {
        return true;
    }
    const QString originStr = QString::fromUtf8(origin).toLower();
    return originStr.startsWith(QLatin1String("http://127.0.0.1"))
        || originStr.startsWith(QLatin1String("http://localhost"))
        || originStr.startsWith(QLatin1String("https://127.0.0.1"))
        || originStr.startsWith(QLatin1String("https://localhost"));
}

QHttpServerResponse McpHttpServer::_jsonResponse(const QJsonObject &obj,
                                                 QHttpServerResponder::StatusCode status) const
{
    return QHttpServerResponse(QByteArrayLiteral("application/json; charset=utf-8"),
                               QJsonDocument(obj).toJson(QJsonDocument::Compact),
                               status);
}

void McpHttpServer::_sendSseKeepAlive()
{
    for (auto it = _sseSessions.begin(); it != _sseSessions.end(); ++it) {
        if (it.value()) {
            it.value()->writeChunk(QByteArrayLiteral(": keepalive\n\n"));
        }
    }
}

void McpHttpServer::_registerRoutes()
{
    _httpServer.route(QStringLiteral("/health"), QHttpServerRequest::Method::Get,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          return _jsonResponse(QJsonObject{
                              {QStringLiteral("ok"), true},
                              {QStringLiteral("server"), QStringLiteral("smartgcs-mcp")},
                              {QStringLiteral("running"), isRunning()},
                              {QStringLiteral("authEnforced"), authEnforced()},
                              {QStringLiteral("transports"), QJsonArray{
                                  QStringLiteral("streamable-http:/mcp"),
                                  QStringLiteral("legacy-sse:/sse"),
                              }},
                          });
                      });

    _httpServer.route(QStringLiteral("/mcp"), QHttpServerRequest::Method::Get,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          return QHttpServerResponse(QHttpServerResponder::StatusCode::MethodNotAllowed);
                      });

    _httpServer.route(QStringLiteral("/mcp"), QHttpServerRequest::Method::Delete,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          // Stateless Streamable HTTP: no shared session ID to rotate/invalidate across clients.
                          return QHttpServerResponse(QHttpServerResponder::StatusCode::NoContent);
                      });

    // Streamable HTTP endpoint (MCP 2025-03-26)
    _httpServer.route(QStringLiteral("/mcp"), QHttpServerRequest::Method::Post,
                      [this](const QHttpServerRequest &request) -> QFuture<QHttpServerResponse> {
                          QPromise<QHttpServerResponse> promise;
                          QFuture<QHttpServerResponse> future = promise.future();
                          promise.start();

                          if (!_isAllowedOrigin(request)) {
                              promise.addResult(_jsonResponse(
                                  QJsonObject{{QStringLiteral("error"), QStringLiteral("Forbidden origin")}},
                                  QHttpServerResponder::StatusCode::Forbidden));
                              promise.finish();
                              return future;
                          }

                          if (!_isAuthorized(request)) {
                              promise.addResult(_jsonResponse(
                                  QJsonObject{{QStringLiteral("error"), QStringLiteral("Unauthorized")}},
                                  QHttpServerResponder::StatusCode::Unauthorized));
                              promise.finish();
                              return future;
                          }

                          QJsonParseError parseErr;
                          const QJsonDocument doc = QJsonDocument::fromJson(request.body(), &parseErr);
                          if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
                              promise.addResult(_jsonResponse(
                                  QJsonObject{
                                      {QStringLiteral("jsonrpc"), QStringLiteral("2.0")},
                                      {QStringLiteral("id"), QJsonValue()},
                                      {QStringLiteral("error"), QJsonObject{
                                          {QStringLiteral("code"), -32700},
                                          {QStringLiteral("message"), QStringLiteral("Parse error: %1").arg(parseErr.errorString())},
                                      }},
                                  },
                                  QHttpServerResponder::StatusCode::BadRequest));
                              promise.finish();
                              return future;
                          }

                          if (!_router) {
                              promise.addResult(_jsonResponse(
                                  QJsonObject{{QStringLiteral("error"), QStringLiteral("Router unavailable")}},
                                  QHttpServerResponder::StatusCode::InternalServerError));
                              promise.finish();
                              return future;
                          }

                          emit requestHandled();

                          auto sharedPromise = std::make_shared<QPromise<QHttpServerResponse>>(std::move(promise));
                          _router->handleMessage(doc.object(), [this, sharedPromise](const QJsonObject &rpcResp) {
                              if (rpcResp.isEmpty()) {
                                  sharedPromise->addResult(QHttpServerResponse(QHttpServerResponder::StatusCode::Accepted));
                              } else {
                                  sharedPromise->addResult(_jsonResponse(rpcResp, QHttpServerResponder::StatusCode::Ok));
                              }
                              sharedPromise->finish();
                          });

                          return future;
                      });

    // Legacy HTTP+SSE endpoint (MCP 2024-11-05 compatibility)
    _httpServer.route(QStringLiteral("/sse"), QHttpServerRequest::Method::Get,
                      [this](const QHttpServerRequest &request, QHttpServerResponder &responder) {
                          if (!_isAllowedOrigin(request)) {
                              responder.write(QHttpServerResponder::StatusCode::Forbidden);
                              return;
                          }
                          if (!_isAuthorized(request)) {
                              responder.write(QHttpServerResponder::StatusCode::Unauthorized);
                              return;
                          }

                          const QString sid = QUuid::createUuid().toString(QUuid::WithoutBraces);
                          auto sharedResp = std::make_shared<QHttpServerResponder>(std::move(responder));

                          QHttpHeaders headers;
                          headers.append(QHttpHeaders::WellKnownHeader::ContentType, "text/event-stream; charset=utf-8");
                          headers.append(QHttpHeaders::WellKnownHeader::CacheControl, "no-cache");
                          headers.append(QHttpHeaders::WellKnownHeader::Connection, "keep-alive");
                          sharedResp->writeBeginChunked(headers, QHttpServerResponder::StatusCode::Ok);

                          QString endpointPath = QStringLiteral("/messages?sessionId=%1").arg(sid);
                          if (authEnforced()) {
                              endpointPath += QStringLiteral("&token=%1").arg(_token);
                          }
                          const QByteArray initEvt = QStringLiteral("event: endpoint\ndata: %1\n\n").arg(endpointPath).toUtf8();
                          sharedResp->writeChunk(initEvt);

                          _sseSessions.insert(sid, sharedResp);
                          _sseSessionOrder.append(sid);
                          while (_sseSessionOrder.size() > kMaxSseSessions) {
                              const QString oldest = _sseSessionOrder.takeFirst();
                              if (auto oldResp = _sseSessions.take(oldest)) {
                                  oldResp->writeEndChunked(QByteArray());
                              }
                          }
                          qCInfo(McpHttpServerLog) << "Legacy SSE session opened:" << sid;
                      });

    _httpServer.route(QStringLiteral("/messages"), QHttpServerRequest::Method::Post,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }

                          const QUrlQuery query(request.url());
                          const QString sid = query.queryItemValue(QStringLiteral("sessionId"));
                          auto responder = _sseSessions.value(sid);
                          if (!responder) {
                              return _jsonResponse(
                                  QJsonObject{{QStringLiteral("error"), QStringLiteral("Unknown or expired SSE sessionId")}},
                                  QHttpServerResponder::StatusCode::NotFound);
                          }

                          QJsonParseError parseErr;
                          const QJsonDocument doc = QJsonDocument::fromJson(request.body(), &parseErr);
                          if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
                              return _jsonResponse(
                                  QJsonObject{{QStringLiteral("error"), QStringLiteral("Invalid JSON-RPC payload")}},
                                  QHttpServerResponder::StatusCode::BadRequest);
                          }

                          emit requestHandled();

                          if (_router) {
                              _router->handleMessage(doc.object(), [this, sid](const QJsonObject &rpcResp) {
                                  if (rpcResp.isEmpty()) {
                                      return;
                                  }
                                  auto target = _sseSessions.value(sid);
                                  if (!target) {
                                      return;
                                  }
                                  const QByteArray jsonBytes = QJsonDocument(rpcResp).toJson(QJsonDocument::Compact);
                                  const QByteArray sseFrame = QByteArrayLiteral("event: message\ndata: ")
                                      + jsonBytes
                                      + QByteArrayLiteral("\n\n");
                                  target->writeChunk(sseFrame);
                              });
                          }

                          return QHttpServerResponse(QHttpServerResponder::StatusCode::Accepted);
                      });

    // Non-intrusive Qt6 UI inspection & internal event injection (never steals OS focus or mouse)
    _httpServer.route(QStringLiteral("/ui/info"), QHttpServerRequest::Method::Get,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          return _jsonResponse(_uiAutomation ? _uiAutomation->windowInfo() : QJsonObject{{QStringLiteral("available"), false}});
                      });

    _httpServer.route(QStringLiteral("/ui/screenshot"), QHttpServerRequest::Method::Post,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          const QJsonObject body = QJsonDocument::fromJson(request.body()).object();
                          const QString outPath = body.value(QStringLiteral("path")).toString();
                          const bool includeB64 = body.value(QStringLiteral("base64")).toBool(false);
                          return _jsonResponse(_uiAutomation
                              ? _uiAutomation->captureWindow(outPath, includeB64)
                              : QJsonObject{{QStringLiteral("ok"), false}, {QStringLiteral("error"), QStringLiteral("UiAutomation unavailable")}});
                      });

    _httpServer.route(QStringLiteral("/ui/click"), QHttpServerRequest::Method::Post,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          const QJsonObject body = QJsonDocument::fromJson(request.body()).object();
                          const double x = body.value(QStringLiteral("x")).toDouble();
                          const double y = body.value(QStringLiteral("y")).toDouble();
                          const int delayMs = body.value(QStringLiteral("delayReleaseMs")).toInt(40);
                          return _jsonResponse(_uiAutomation
                              ? _uiAutomation->injectClick(x, y, delayMs)
                              : QJsonObject{{QStringLiteral("ok"), false}});
                      });

    _httpServer.route(QStringLiteral("/ui/text"), QHttpServerRequest::Method::Post,
                      [this](const QHttpServerRequest &request) {
                          if (!_isAllowedOrigin(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Forbidden);
                          }
                          if (!_isAuthorized(request)) {
                              return QHttpServerResponse(QHttpServerResponder::StatusCode::Unauthorized);
                          }
                          const QJsonObject body = QJsonDocument::fromJson(request.body()).object();
                          const QString text = body.value(QStringLiteral("text")).toString();
                          return _jsonResponse(_uiAutomation
                              ? _uiAutomation->injectText(text)
                              : QJsonObject{{QStringLiteral("ok"), false}});
                      });
}
