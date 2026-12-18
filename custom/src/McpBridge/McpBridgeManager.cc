#include "McpBridgeManager.h"

#include <QtCore/QJsonArray>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>
#include <QtGui/QClipboard>
#include <QtGui/QGuiApplication>

#include "McpControlService.h"
#include "McpHttpServer.h"
#include "McpParameterService.h"
#include "McpProtocolRouter.h"
#include "McpSettings.h"
#include "McpTelemetryReader.h"
#include "McpUiAutomation.h"
#include "McpUiNotifier.h"

McpBridgeManager::McpBridgeManager(McpSettings *settings,
                                   QObject *parent)
    : QObject(parent)
    , _settings(settings)
{
    _telemetry = new McpTelemetryReader(this);
    _params = new McpParameterService(this);
    _control = new McpControlService(this);
    _uiNotifier = new McpUiNotifier(this);
    _uiAutomation = new McpUiAutomation(this);
    _router = new McpProtocolRouter(_telemetry, _params, _control, _uiNotifier, this);
    _httpServer = new McpHttpServer(_router, _uiAutomation, this);

    connect(_uiNotifier, &McpUiNotifier::messagesChanged, this, &McpBridgeManager::messagesChanged);
    connect(_uiNotifier, &McpUiNotifier::pendingApprovalsChanged, this, &McpBridgeManager::pendingApprovalsChanged);
    connect(_httpServer, &McpHttpServer::requestHandled, this, [this]() {
        ++_requestCount;
        emit requestCountChanged();
    });

    if (_settings) {
        connect(_settings, &McpSettings::mcpConfigChanged, this, &McpBridgeManager::applySettings);
    }
}

McpBridgeManager::~McpBridgeManager()
{
    stop();
}

void McpBridgeManager::attachQmlEngine(QQmlApplicationEngine *engine)
{
    if (_uiAutomation) {
        _uiAutomation->attachEngine(engine);
    }
}

void McpBridgeManager::applyHeadlessModeIfRequested()
{
    if (_uiAutomation) {
        _uiAutomation->applyHeadlessWindowModeIfRequested();
    }
}

void McpBridgeManager::startDeferred()
{
    if (_activated) {
        return;
    }
    _activated = true;
    applyHeadlessModeIfRequested();
    applySettings();
}

void McpBridgeManager::stop()
{
    if (_httpServer && _httpServer->isRunning()) {
        _httpServer->stop();
        emit stateChanged();
    }
}

bool McpBridgeManager::running() const
{
    return _httpServer && _httpServer->isRunning();
}

bool McpBridgeManager::authEnforced() const
{
    if (_httpServer) {
        return _httpServer->authEnforced();
    }
    return _settings && (_settings->mcpRequireAuthOnLoopback()
                         || (_settings->mcpHost() != QLatin1String("127.0.0.1")
                             && _settings->mcpHost().compare(QLatin1String("localhost"), Qt::CaseInsensitive) != 0));
}

QString McpBridgeManager::endpointUrl() const
{
    if (!_settings) {
        return QStringLiteral("http://127.0.0.1:19100/mcp");
    }
    const QString host = _httpServer && _httpServer->isRunning() ? _httpServer->listenHost() : _settings->mcpHost();
    const quint16 port = _httpServer && _httpServer->isRunning() ? _httpServer->listenPort() : _settings->mcpPort();
    return QStringLiteral("http://%1:%2/mcp").arg(host).arg(port);
}

QString McpBridgeManager::sseEndpointUrl() const
{
    if (!_settings) {
        return QStringLiteral("http://127.0.0.1:19100/sse");
    }
    const QString host = _httpServer && _httpServer->isRunning() ? _httpServer->listenHost() : _settings->mcpHost();
    const quint16 port = _httpServer && _httpServer->isRunning() ? _httpServer->listenPort() : _settings->mcpPort();
    return QStringLiteral("http://%1:%2/sse").arg(host).arg(port);
}

QVariantList McpBridgeManager::messages() const
{
    return _uiNotifier ? _uiNotifier->messages() : QVariantList{};
}

QVariantList McpBridgeManager::pendingApprovals() const
{
    return _uiNotifier ? _uiNotifier->pendingApprovals() : QVariantList{};
}

int McpBridgeManager::pendingCount() const
{
    return _uiNotifier ? _uiNotifier->pendingCount() : 0;
}

QString McpBridgeManager::latestSummary() const
{
    return _uiNotifier ? _uiNotifier->latestSummary() : QString();
}

void McpBridgeManager::applySettings()
{
    if (!_activated || !_settings || !_httpServer || !_router) {
        return;
    }

    _router->setSafetyMode(_settings->mcpSafetyMode());
    _httpServer->setToken(_settings->mcpToken());
    _httpServer->setRequireAuthOnLoopback(_settings->mcpRequireAuthOnLoopback());

    if (!_settings->mcpEnabled()) {
        _httpServer->stop();
        _lastError.clear();
        emit stateChanged();
        return;
    }

    QString err;
    if (!_httpServer->start(_settings->mcpHost(),
                            _settings->mcpPort(),
                            _settings->mcpToken(),
                            _settings->mcpRequireAuthOnLoopback(),
                            &err)) {
        _lastError = err;
    } else {
        _lastError.clear();
    }
    emit stateChanged();
}

void McpBridgeManager::restartServer()
{
    if (!_settings || !_httpServer || !_router) {
        return;
    }
    _activated = true;
    _httpServer->stop();
    _lastError.clear();
    applySettings();
}

void McpBridgeManager::approveAction(const QString &approvalId)
{
    if (_uiNotifier) {
        _uiNotifier->approveAction(approvalId);
    }
}

void McpBridgeManager::rejectAction(const QString &approvalId, const QString &reason)
{
    if (_uiNotifier) {
        _uiNotifier->rejectAction(approvalId, reason);
    }
}

void McpBridgeManager::dismissMessage(const QString &msgId)
{
    if (_uiNotifier) {
        _uiNotifier->dismissMessage(msgId);
    }
}

void McpBridgeManager::clearMessages()
{
    if (_uiNotifier) {
        _uiNotifier->clearMessages();
    }
}

QString McpBridgeManager::clientConfigJson() const
{
    QJsonObject headers;
    if (authEnforced() && _settings && !_settings->mcpToken().isEmpty()) {
        headers.insert(QStringLiteral("Authorization"), QStringLiteral("Bearer %1").arg(_settings->mcpToken()));
    }

    QJsonObject serverEntry{
        {QStringLiteral("url"), endpointUrl()},
    };
    if (!headers.isEmpty()) {
        serverEntry.insert(QStringLiteral("headers"), headers);
    }

    QJsonObject root{
        {QStringLiteral("mcpServers"), QJsonObject{
            {QStringLiteral("smartgcs"), serverEntry},
        }},
    };
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Indented));
}

QString McpBridgeManager::sseConfigJson() const
{
    QJsonObject headers;
    if (authEnforced() && _settings && !_settings->mcpToken().isEmpty()) {
        headers.insert(QStringLiteral("Authorization"), QStringLiteral("Bearer %1").arg(_settings->mcpToken()));
    }

    QJsonObject serverEntry{
        {QStringLiteral("url"), sseEndpointUrl()},
    };
    if (!headers.isEmpty()) {
        serverEntry.insert(QStringLiteral("headers"), headers);
    }

    QJsonObject root{
        {QStringLiteral("mcpServers"), QJsonObject{
            {QStringLiteral("smartgcs"), serverEntry},
        }},
    };
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Indented));
}

QString McpBridgeManager::stdioConfigJson() const
{
    QJsonArray args{
        QStringLiteral("custom/tools/mcp_stdio_proxy.py"),
        QStringLiteral("--url"),
        endpointUrl(),
    };
    if (authEnforced() && _settings && !_settings->mcpToken().isEmpty()) {
        args.append(QStringLiteral("--token"));
        args.append(_settings->mcpToken());
    }

    QJsonObject root{
        {QStringLiteral("mcpServers"), QJsonObject{
            {QStringLiteral("smartgcs"), QJsonObject{
                {QStringLiteral("command"), QStringLiteral("python")},
                {QStringLiteral("args"), args},
            }},
        }},
    };
    return QString::fromUtf8(QJsonDocument(root).toJson(QJsonDocument::Indented));
}

void McpBridgeManager::copyClientConfig() const
{
    copyText(clientConfigJson());
}

void McpBridgeManager::copyText(const QString &text) const
{
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}
