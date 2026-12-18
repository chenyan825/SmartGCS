#pragma once

#include <QtCore/QHash>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QTimer>
#include <QtHttpServer/QHttpServer>
#include <QtHttpServer/QHttpServerResponder>
#include <QtHttpServer/QHttpServerResponse>
#include <QtNetwork/QTcpServer>
#include <memory>

class McpProtocolRouter;
class McpUiAutomation;

/// Hosts local MCP endpoints: Streamable HTTP (/mcp), Legacy HTTP+SSE (/sse, /messages), /ui/*, and /health.
class McpHttpServer : public QObject
{
    Q_OBJECT

public:
    explicit McpHttpServer(McpProtocolRouter *router, McpUiAutomation *uiAutomation, QObject *parent = nullptr);
    ~McpHttpServer() override;

    bool start(const QString &host,
               quint16 port,
               const QString &token,
               bool requireAuthOnLoopback,
               QString *errorOut = nullptr);
    void stop();

    bool isRunning() const;
    QString listenHost() const { return _host; }
    quint16 listenPort() const { return _port; }
    void setToken(const QString &token) { _token = token; }
    void setRequireAuthOnLoopback(bool required) { _requireAuthOnLoopback = required; }
    bool authEnforced() const;

signals:
    void requestHandled();

private:
    bool _isLoopbackBind() const;
    bool _isAuthorized(const QHttpServerRequest &request) const;
    bool _isAllowedOrigin(const QHttpServerRequest &request) const;
    QHttpServerResponse _jsonResponse(const QJsonObject &obj,
                                      QHttpServerResponder::StatusCode status = QHttpServerResponder::StatusCode::Ok) const;
    void _registerRoutes();
    void _sendSseKeepAlive();

    McpProtocolRouter *_router = nullptr;
    McpUiAutomation *_uiAutomation = nullptr;
    QHttpServer _httpServer;
    QTcpServer *_tcpServer = nullptr;
    QTimer _sseHeartbeatTimer;
    QHash<QString, std::shared_ptr<QHttpServerResponder>> _sseSessions;
    QStringList _sseSessionOrder;
    QString _host = QStringLiteral("127.0.0.1");
    quint16 _port = 19100;
    QString _token;
    bool _requireAuthOnLoopback = false;
    bool _routesRegistered = false;
    static constexpr int kMaxSseSessions = 8;
};
