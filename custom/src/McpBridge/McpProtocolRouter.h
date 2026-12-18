#pragma once

#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <functional>

class McpControlService;
class McpParameterService;
class McpTelemetryReader;
class McpUiNotifier;

/// Routes MCP JSON-RPC 2.0 requests (initialize, resources/*, tools/*) to GCS services.
class McpProtocolRouter : public QObject
{
    Q_OBJECT

public:
    using ResponseCallback = std::function<void(const QJsonObject &jsonRpcResponse)>;

    explicit McpProtocolRouter(McpTelemetryReader *telemetry,
                               McpParameterService *params,
                               McpControlService *control,
                               McpUiNotifier *uiNotifier,
                               QObject *parent = nullptr);

    void setSafetyMode(const QString &mode);
    QString safetyMode() const { return _safetyMode; }

    void handleMessage(const QJsonObject &request, ResponseCallback respond);

private:
    static QString _skillText();
    QJsonObject _buildInitializeResult() const;
    QJsonObject _buildResourcesList() const;
    QJsonObject _readResource(const QString &uri, QString *errorOut) const;
    QJsonObject _buildToolsList() const;
    void _callTool(const QString &name, const QJsonObject &args, std::function<void(const QJsonObject &result)> done);

    static QJsonObject _toolSuccess(const QJsonObject &data);
    static QJsonObject _toolError(const QString &message);
    static QJsonObject _jsonRpcResult(const QJsonValue &id, const QJsonObject &result);
    static QJsonObject _jsonRpcError(const QJsonValue &id, int code, const QString &message);
    static QJsonObject _makeToolDef(const QString &name, const QString &description, const QJsonObject &properties, const QStringList &required = {});

    McpTelemetryReader *_telemetry = nullptr;
    McpParameterService *_params = nullptr;
    McpControlService *_control = nullptr;
    McpUiNotifier *_uiNotifier = nullptr;
    QString _safetyMode = QStringLiteral("confirm_write");
};
