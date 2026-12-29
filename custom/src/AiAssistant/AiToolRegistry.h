#pragma once

#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QStringList>
#include <functional>

class AiControlService;
class AiParameterService;
class AiTelemetryReader;
class AiUiChoreographer;
class AiUiNotifier;
class SimulationManager;

/// Defines built-in GCS tools in OpenAI function-calling schema and dispatches tool executions.
class AiToolRegistry : public QObject
{
    Q_OBJECT

public:
    using ToolCallback = std::function<void(bool ok, const QString &jsonResult)>;

    explicit AiToolRegistry(AiTelemetryReader *telemetry,
                            AiParameterService *params,
                            AiControlService *control,
                            AiUiNotifier *uiNotifier,
                            AiUiChoreographer *uiChoreographer = nullptr,
                            QObject *parent = nullptr);

    void setSafetyMode(const QString &mode);
    void setSimulationManager(SimulationManager *simManager) { _simManager = simManager; }
    QString safetyMode() const { return _safetyMode; }

    /// Returns OpenAI-compatible `tools` array for `/chat/completions`.
    QJsonArray openAiToolsSchema() const;

    /// Returns human-readable summary list of all built-in tools (for Settings UI).
    static QVariantList toolCatalog();

    /// Executes a tool by name with JSON arguments. Always invokes callback exactly once.
    void executeTool(const QString &name, const QJsonObject &args, ToolCallback done);

private:
    static QJsonObject _makeOpenAiTool(const QString &name,
                                       const QString &description,
                                       const QJsonObject &properties,
                                       const QStringList &required = {});
    static QString _toJsonString(const QJsonObject &obj);

    AiTelemetryReader *_telemetry = nullptr;
    AiParameterService *_params = nullptr;
    AiControlService *_control = nullptr;
    AiUiNotifier *_uiNotifier = nullptr;
    AiUiChoreographer *_uiChoreographer = nullptr;
    SimulationManager *_simManager = nullptr;
    QString _safetyMode = QStringLiteral("confirm_write");
};

