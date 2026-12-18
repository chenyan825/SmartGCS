#include "SmartGCSPlugin.h"

#include <QtCore/QApplicationStatic>
#include <QtCore/QFile>
#include <QtCore/QTimer>
#include <QtQml/QQmlApplicationEngine>
#include <QtQml/QQmlContext>

#include "McpBridgeManager.h"
#include "McpSettings.h"

Q_APPLICATION_STATIC(SmartGCSPlugin, _smartGCSPluginInstance);

SmartGCSPlugin::SmartGCSPlugin(QObject *parent)
    : QGCCorePlugin(parent)
{
    _mcpSettings = new McpSettings(this);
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

QQmlApplicationEngine *SmartGCSPlugin::createQmlApplicationEngine(QObject *parent)
{
    _qmlEngine = QGCCorePlugin::createQmlApplicationEngine(parent);
    if (_qmlEngine) {
        _urlInterceptor = new SmartGCSOverrideInterceptor();
        _qmlEngine->addUrlInterceptor(_urlInterceptor);

        if (QQmlContext *ctx = _qmlEngine->rootContext()) {
            ctx->setContextProperty(QStringLiteral("mcpSettings"), _mcpSettings);
            ctx->setContextProperty(QStringLiteral("mcpBridge"), _mcpBridge);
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
