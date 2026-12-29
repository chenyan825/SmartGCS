#pragma once

#include <QtQml/QQmlAbstractUrlInterceptor>

#include "QGCCorePlugin.h"

class McpBridgeManager;
class SmartGCSAiSettings;
class AiChatManager;
class VoiceInputManager;
class SimulationManager;
class McpSettings;
class QQmlApplicationEngine;

class SmartGCSOverrideInterceptor : public QQmlAbstractUrlInterceptor
{
public:
    SmartGCSOverrideInterceptor() = default;

    QUrl intercept(const QUrl &url, QQmlAbstractUrlInterceptor::DataType type) final;
};

class SmartGCSPlugin : public QGCCorePlugin
{
    Q_OBJECT

public:
    explicit SmartGCSPlugin(QObject *parent = nullptr);
    ~SmartGCSPlugin() override;

    static QGCCorePlugin *instance();

    void paletteOverride(const QString& colorName, QGCPalette::PaletteColorInfo_t& colorInfo) override;
    QQmlApplicationEngine *createQmlApplicationEngine(QObject *parent) final;
    void destroyQmlApplicationEngine(QQmlApplicationEngine *qmlEngine) final;

private:
    McpSettings *_mcpSettings = nullptr;
    SmartGCSAiSettings *_aiSettings = nullptr;
    AiChatManager *_aiChat = nullptr;
    VoiceInputManager *_voiceInput = nullptr;
    SimulationManager *_simulationManager = nullptr;
    McpBridgeManager *_mcpBridge = nullptr;
    QQmlApplicationEngine *_qmlEngine = nullptr;
    SmartGCSOverrideInterceptor *_urlInterceptor = nullptr;
};

