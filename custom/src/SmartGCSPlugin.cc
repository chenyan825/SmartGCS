#include "SmartGCSPlugin.h"

#include <QtCore/QApplicationStatic>
#include <QtCore/QCoreApplication>
#include <QtCore/QDateTime>
#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QStandardPaths>
#include <QtCore/QTimer>
#include <QtQml/QQmlApplicationEngine>
#include <QtQml/QQmlContext>

#include "McpBridgeManager.h"
#include "McpSettings.h"
#include "SmartGCSAiSettings.h"
#include "AiAssistant/AiChatManager.h"
#include "AiAssistant/VoiceInputManager.h"
#include "Simulation/SimulationManager.h"

Q_APPLICATION_STATIC(SmartGCSPlugin, _smartGCSPluginInstance);

SmartGCSPlugin::SmartGCSPlugin(QObject *parent)
    : QGCCorePlugin(parent)
{
    _mcpSettings = new McpSettings(this);
    _aiSettings = new SmartGCSAiSettings(this);
    _aiChat = new AiChatManager(_aiSettings, this);
    _voiceInput = new VoiceInputManager(_aiSettings, this);
    _simulationManager = new SimulationManager(_aiSettings, this);
    _aiChat->setSimulationManager(_simulationManager);
    _mcpBridge = new McpBridgeManager(_mcpSettings, this);
}

SmartGCSPlugin::~SmartGCSPlugin()
{
    if (_simulationManager) {
        _simulationManager->stopSimulation();
    }
    if (_voiceInput) {
        _voiceInput->cancelRecording();
    }
    if (_mcpBridge) {
        _mcpBridge->stop();
    }
}

QGCCorePlugin *SmartGCSPlugin::instance()
{
    return _smartGCSPluginInstance();
}

void SmartGCSPlugin::paletteOverride(const QString& colorName, QGCPalette::PaletteColorInfo_t& colorInfo)
{
    // Minimalist cyan-obsidian palette derived from the SmartGCS navigation-arrow icon
    const QColor space(QStringLiteral("#0B111B"));
    const QColor panel(QStringLiteral("#101724"));
    const QColor card(QStringLiteral("#141D2E"));
    const QColor border(QStringLiteral("#223047"));
    const QColor white(QStringLiteral("#FFFFFF"));
    const QColor lightBg(QStringLiteral("#F4F8FB"));
    const QColor lightCard(QStringLiteral("#FFFFFF"));
    const QColor lightBorder(QStringLiteral("#CBD8E6"));
    const QColor cyan(QStringLiteral("#0BB4D3"));
    const QColor cyanBright(QStringLiteral("#22D3EE"));
    const QColor textLight(QStringLiteral("#F1F5F9"));
    const QColor textMuted(QStringLiteral("#94A3B8"));
    const auto mix = [](const QColor& background, const QColor& foreground, float amount) {
        return QColor::fromRgbF(background.redF() + (foreground.redF() - background.redF()) * amount,
                                background.greenF() + (foreground.greenF() - background.greenF()) * amount,
                                background.blueF() + (foreground.blueF() - background.blueF()) * amount);
    };
    const auto translucent = [](QColor color, float alpha = 0.92F) {
        color.setAlphaF(alpha);
        return color;
    };
    struct ColorOverride
    {
        const char* name;
        QColor light;
        QColor dark;
    };
    const ColorOverride colors[] = {
        {"window", lightBg, space},
        {"windowTransparent", translucent(lightBg, 0.92F), translucent(space, 0.90F)},
        {"windowPanel", lightCard, panel},
        {"windowCard", lightCard, card},
        {"windowInset", mix(lightBg, space, 0.03F), QColor(QStringLiteral("#080D16"))},
        {"borderSubtle", lightBorder, border},
        {"textPrimary", space, textLight},
        {"textSecondary", QColor(QStringLiteral("#475569")), textMuted},
        {"accent", cyan, cyan},
        {"accentSubtle", mix(white, cyan, 0.14F), mix(space, cyan, 0.18F)},
        {"accentText", white, white},
        {"brandPrimary", cyan, cyan},
        {"brandAccent", cyanBright, cyanBright},
        {"successText", QColor(QStringLiteral("#047857")), QColor(QStringLiteral("#34D399"))},
        {"successIndicator", QColor(QStringLiteral("#059669")), QColor(QStringLiteral("#10B981"))},
        {"colorGreen", QColor(QStringLiteral("#059669")), QColor(QStringLiteral("#10B981"))},
        {"colorYellowGreen", QColor(QStringLiteral("#10B981")), QColor(QStringLiteral("#34D399"))},
        {"colorBlue", QColor(QStringLiteral("#0284C7")), QColor(QStringLiteral("#38BDF8"))},
        {"mapButton", QColor(QStringLiteral("#0E1522")), QColor(QStringLiteral("#0E1522"))},
        {"mapButtonHighlight", cyan, cyan},
        {"mapIndicator", cyan, cyan},
        {"mapIndicatorChild", cyanBright, cyanBright},
        {"mapMissionTrajectory", cyan, cyan},
        {"surveyPolygonInterior", cyan, cyan},
        {"missionItemEditor", mix(white, cyan, 0.10F), mix(space, cyan, 0.18F)},
        {"toolStripHoverColor", mix(white, cyan, 0.12F), mix(space, cyan, 0.22F)},
        {"hoverColor", mix(white, cyan, 0.14F), mix(space, cyan, 0.22F)},
        {"modifiedParamValue", cyan, cyanBright},
        {"primaryButton", cyan, cyan},
        {"primaryButtonText", white, white},
        {"button", lightCard, card},
        {"buttonHighlight", cyan, cyan},
        {"buttonHighlightText", white, white},
        {"mapWidgetBorderLight", lightBorder, border},
        {"mapWidgetBorderDark", space, space},
    };
    for (const auto& entry : colors) {
        if (colorName == QLatin1StringView(entry.name)) {
            colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = entry.light;
            colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = entry.light;
            colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = entry.dark;
            colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = entry.dark;
            if (colorName == QStringLiteral("textPrimary") || colorName == QStringLiteral("textSecondary") ||
                colorName == QStringLiteral("accent") || colorName == QStringLiteral("accentText") ||
                colorName == QStringLiteral("primaryButtonText")) {
                colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = mix(lightBg, entry.light, 0.42F);
                colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = mix(space, entry.dark, 0.42F);
            }
            return;
        }
    }
    // Alarm colors retain their upstream meanings for faults, limits and collisions.
}

QQmlApplicationEngine *SmartGCSPlugin::createQmlApplicationEngine(QObject *parent)
{
    // Upstream pins RCC timestamps, so cached QML must be separated across executable builds.
    if (!qEnvironmentVariableIsSet("QML_DISK_CACHE_PATH")) {
        const QFileInfo executable(QCoreApplication::applicationFilePath());
        const QString cacheRoot = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
        if (executable.isFile() && !cacheRoot.isEmpty()) {
            const QString buildCacheName = QStringLiteral("qmlcache/build-%1-%2").arg(executable.lastModified().toMSecsSinceEpoch()).arg(executable.size());
            const QString cachePath = QDir(cacheRoot).filePath(buildCacheName);
            if (QDir().mkpath(cachePath)) {
                qputenv("QML_DISK_CACHE_PATH", cachePath.toUtf8());
            }
        }
    }

    _qmlEngine = QGCCorePlugin::createQmlApplicationEngine(parent);
    if (_qmlEngine) {
        _urlInterceptor = new SmartGCSOverrideInterceptor();
        _qmlEngine->addUrlInterceptor(_urlInterceptor);

        if (QQmlContext *ctx = _qmlEngine->rootContext()) {
            ctx->setContextProperty(QStringLiteral("mcpSettings"), _mcpSettings);
            ctx->setContextProperty(QStringLiteral("mcpBridge"), _mcpBridge);
            ctx->setContextProperty(QStringLiteral("smartGCSAiSettings"), _aiSettings);
            ctx->setContextProperty(QStringLiteral("aiChatManager"), _aiChat);
            ctx->setContextProperty(QStringLiteral("voiceInput"), _voiceInput);
            ctx->setContextProperty(QStringLiteral("simulationManager"), _simulationManager);
        }

        if (_aiChat) {
            QTimer::singleShot(500, _aiChat, &AiChatManager::startDeferred);
        }

        if (_mcpBridge) {
            _mcpBridge->attachQmlEngine(_qmlEngine);
            QTimer::singleShot(500, _mcpBridge, &McpBridgeManager::startDeferred);
        }
    }
    return _qmlEngine;
}

void SmartGCSPlugin::destroyQmlApplicationEngine(QQmlApplicationEngine *qmlEngine)
{
    if (qmlEngine && (qmlEngine == _qmlEngine)) {
        if (_urlInterceptor) {
            qmlEngine->removeUrlInterceptor(_urlInterceptor);
            delete _urlInterceptor;
            _urlInterceptor = nullptr;
        }
        _qmlEngine = nullptr;
    }

    QGCCorePlugin::destroyQmlApplicationEngine(qmlEngine);
}

QUrl SmartGCSOverrideInterceptor::intercept(const QUrl &url, QQmlAbstractUrlInterceptor::DataType type)
{
    switch (type) {
    case QQmlAbstractUrlInterceptor::QmlFile:
    case QQmlAbstractUrlInterceptor::UrlString:
        if (url.scheme() == QStringLiteral("qrc")) {
            const QString origPath = url.path();
            const QString overrideRes = QStringLiteral(":/Custom%1").arg(origPath);
            if (QFile::exists(overrideRes)) {
                QUrl result;
                result.setScheme(QStringLiteral("qrc"));
                result.setPath(QStringLiteral("/Custom%1").arg(origPath));
                return result;
            }
        }
        break;
    default:
        break;
    }

    return url;
}

