#pragma once

#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariantList>

class McpControlService;
class McpHttpServer;
class McpParameterService;
class McpProtocolRouter;
class McpSettings;
class McpTelemetryReader;
class McpUiAutomation;
class McpUiNotifier;
class QQmlApplicationEngine;

/// Coordinates the in-process MCP server lifecycle and exposes state to QML UI.
class McpBridgeManager : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    Q_PROPERTY(bool authEnforced READ authEnforced NOTIFY stateChanged)
    Q_PROPERTY(QString endpointUrl READ endpointUrl NOTIFY stateChanged)
    Q_PROPERTY(QString sseEndpointUrl READ sseEndpointUrl NOTIFY stateChanged)
    Q_PROPERTY(QString clientConfigJson READ clientConfigJson NOTIFY stateChanged)
    Q_PROPERTY(QString sseConfigJson READ sseConfigJson NOTIFY stateChanged)
    Q_PROPERTY(QString stdioConfigJson READ stdioConfigJson NOTIFY stateChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY stateChanged)
    Q_PROPERTY(int requestCount READ requestCount NOTIFY requestCountChanged)
    Q_PROPERTY(QVariantList messages READ messages NOTIFY messagesChanged)
    Q_PROPERTY(QVariantList pendingApprovals READ pendingApprovals NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(int pendingCount READ pendingCount NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(QString latestSummary READ latestSummary NOTIFY messagesChanged)

public:
    explicit McpBridgeManager(McpSettings *settings,
                              QObject *parent = nullptr);
    ~McpBridgeManager() override;

    void attachQmlEngine(QQmlApplicationEngine *engine);
    void applyHeadlessModeIfRequested();
    void startDeferred();
    void stop();

    bool running() const;
    bool authEnforced() const;
    QString endpointUrl() const;
    QString sseEndpointUrl() const;
    QString lastError() const { return _lastError; }
    int requestCount() const { return _requestCount; }

    QVariantList messages() const;
    QVariantList pendingApprovals() const;
    int pendingCount() const;
    QString latestSummary() const;

    Q_INVOKABLE void applySettings();
    Q_INVOKABLE void restartServer();
    Q_INVOKABLE void approveAction(const QString &approvalId);
    Q_INVOKABLE void rejectAction(const QString &approvalId, const QString &reason = QString());
    Q_INVOKABLE void dismissMessage(const QString &msgId);
    Q_INVOKABLE void clearMessages();
    Q_INVOKABLE QString clientConfigJson() const;
    Q_INVOKABLE QString sseConfigJson() const;
    Q_INVOKABLE QString stdioConfigJson() const;
    Q_INVOKABLE void copyClientConfig() const;
    Q_INVOKABLE void copyText(const QString &text) const;

signals:
    void stateChanged();
    void requestCountChanged();
    void messagesChanged();
    void pendingApprovalsChanged();

private:
    McpSettings *_settings = nullptr;
    McpTelemetryReader *_telemetry = nullptr;
    McpParameterService *_params = nullptr;
    McpControlService *_control = nullptr;
    McpUiNotifier *_uiNotifier = nullptr;
    McpUiAutomation *_uiAutomation = nullptr;
    McpProtocolRouter *_router = nullptr;
    McpHttpServer *_httpServer = nullptr;

    bool _activated = false;
    QString _lastError;
    int _requestCount = 0;
};
