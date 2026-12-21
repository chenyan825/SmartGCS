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

Q_APPLICATION_STATIC(SmartGCSPlugin, _smartGCSPluginInstance);

SmartGCSPlugin::SmartGCSPlugin(QObject *parent)
    : QGCCorePlugin(parent)
{
    _mcpSettings = new McpSettings(this);
    _aiSettings = new SmartGCSAiSettings(this);
    _aiChat = new AiChatManager(_aiSettings, this);
    _mcpBridge = new McpBridgeManager(_mcpSettings, this);
}

SmartGCSPlugin::~SmartGCSPlugin()
{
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
    const QColor space(QStringLiteral("#0B1120"));
    const QColor white(QStringLiteral("#FFFFFF"));
    const QColor aviation(QStringLiteral("#2563EB"));
    const QColor intelligence(QStringLiteral("#06B6D4"));
    const auto mix = [](const QColor& background, const QColor& foreground, float amount) {
        return QColor::fromRgbF(background.redF() + (foreground.redF() - background.redF()) * amount, background.greenF() + (foreground.greenF() - background.greenF()) * amount,
                                background.blueF() + (foreground.blueF() - background.blueF()) * amount);
    };
    const auto translucent = [](QColor color) {
        color.setAlphaF(0.94F);
        return color;
    };
    struct ColorOverride
    {
        const char* name;
        QColor light;
        QColor dark;
    };
    const ColorOverride colors[] = {
        {"window", white, space},
        {"windowTransparent", translucent(white), translucent(space)},
        {"windowPanel", white, mix(space, white, 0.025F)},
        {"windowCard", mix(white, space, 0.025F), mix(space, white, 0.045F)},
        {"windowInset", mix(white, space, 0.04F), space},
        {"borderSubtle", mix(white, space, 0.17F), mix(space, white, 0.18F)},
        {"textPrimary", space, white},
        {"textSecondary", mix(white, space, 0.67F), mix(space, white, 0.67F)},
        {"accent", aviation, aviation},
        {"accentSubtle", mix(white, aviation, 0.10F), mix(space, aviation, 0.22F)},
        {"accentText", white, white},
        {"brandPrimary", aviation, aviation},
        {"brandAccent", intelligence, intelligence},
        {"successText", space, white},
        {"successIndicator", aviation, aviation},
        {"colorGreen", aviation, aviation},
        {"colorYellowGreen", aviation, aviation},
        {"colorBlue", aviation, aviation},
        {"mapButton", space, space},
        {"mapButtonHighlight", aviation, aviation},
        {"mapIndicator", aviation, aviation},
        {"mapIndicatorChild", mix(space, aviation, 0.5F), mix(space, aviation, 0.5F)},
        {"mapMissionTrajectory", aviation, aviation},
        {"surveyPolygonInterior", aviation, aviation},
        {"missionItemEditor", mix(white, aviation, 0.10F), mix(space, aviation, 0.22F)},
        {"toolStripHoverColor", mix(white, aviation, 0.10F), mix(space, aviation, 0.22F)},
        {"modifiedParamValue", aviation, white},
    };
    for (const auto& entry : colors) {
        if (colorName == QLatin1StringView(entry.name)) {
            colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = entry.light;
            colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = entry.light;
            colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = entry.dark;
            colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = entry.dark;
            if (colorName == QStringLiteral("textPrimary") || colorName == QStringLiteral("textSecondary") || colorName == QStringLiteral("accent") ||
                colorName == QStringLiteral("accentText")) {
                colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = mix(white, entry.light, 0.4F);
                colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = mix(space, entry.dark, 0.4F);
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

