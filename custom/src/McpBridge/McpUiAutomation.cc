#include "McpUiAutomation.h"

#include <QtCore/QBuffer>
#include <QtCore/QCoreApplication>
#include <QtCore/QDir>
#include <QtCore/QElapsedTimer>
#include <QtCore/QFileInfo>
#include <QtCore/QTimer>
#include <QtGui/QEnterEvent>
#include <QtGui/QImage>
#include <QtGui/QKeyEvent>
#include <QtGui/QMouseEvent>
#include <QtQml/QQmlApplicationEngine>
#include <QtQuick/QQuickWindow>

#include "QGCLoggingCategory.h"

QGC_LOGGING_CATEGORY(McpUiAutomationLog, "McpBridge.UiAutomation")

McpUiAutomation::McpUiAutomation(QObject *parent)
    : QObject(parent)
{
}

void McpUiAutomation::attachEngine(QQmlApplicationEngine *engine)
{
    _engine = engine;
}

QQuickWindow *McpUiAutomation::_mainWindow() const
{
    if (!_engine) {
        return nullptr;
    }
    const QList<QObject *> roots = _engine->rootObjects();
    for (QObject *obj : roots) {
        if (auto *win = qobject_cast<QQuickWindow *>(obj)) {
            return win;
        }
    }
    return nullptr;
}

void McpUiAutomation::applyHeadlessWindowModeIfRequested()
{
    QQuickWindow *win = _mainWindow();
    if (!win) {
        return;
    }

    if (qEnvironmentVariableIntValue("SMARTGCS_UI_HEADLESS") != 1) {
        // Guard against previously saved off-screen coordinates from headless test runs
        if (win->x() < -1000 || win->y() < -1000) {
            win->setPosition(80, 60);
            qCInfo(McpUiAutomationLog) << "Restored off-screen window back to primary display (80, 60)";
        }
        return;
    }

    if (_headlessApplied) {
        return;
    }
    _headlessApplied = true;

    const int width = qEnvironmentVariableIntValue("SMARTGCS_UI_WIDTH") > 0
        ? qEnvironmentVariableIntValue("SMARTGCS_UI_WIDTH")
        : 1600;
    const int height = qEnvironmentVariableIntValue("SMARTGCS_UI_HEIGHT") > 0
        ? qEnvironmentVariableIntValue("SMARTGCS_UI_HEIGHT")
        : 960;

    // Keep native Windows D3D/system font rendering while preventing focus steal and desktop clutter.
    win->setFlags(win->flags() | Qt::WindowDoesNotAcceptFocus);
    win->setFlag(Qt::Tool, true);
    win->resize(width, height);
    win->setPosition(-3200, -3200);
    win->show();
    qCInfo(McpUiAutomationLog) << "Applied non-intrusive off-screen UI mode:" << width << "x" << height;
}

QJsonObject McpUiAutomation::windowInfo() const
{
    QQuickWindow *win = _mainWindow();
    if (!win) {
        return QJsonObject{{QStringLiteral("available"), false}};
    }
    return QJsonObject{
        {QStringLiteral("available"), true},
        {QStringLiteral("width"), win->width()},
        {QStringLiteral("height"), win->height()},
        {QStringLiteral("x"), win->x()},
        {QStringLiteral("y"), win->y()},
        {QStringLiteral("devicePixelRatio"), win->devicePixelRatio()},
        {QStringLiteral("visible"), win->isVisible()},
        {QStringLiteral("headless"), _headlessApplied},
    };
}

QJsonObject McpUiAutomation::captureWindow(const QString &outputPath, bool includeBase64) const
{
    QQuickWindow *win = _mainWindow();
    if (!win) {
        return QJsonObject{
            {QStringLiteral("ok"), false},
            {QStringLiteral("error"), QStringLiteral("Main QQuickWindow not available")},
        };
    }

    const QImage img = win->grabWindow();
    if (img.isNull()) {
        return QJsonObject{
            {QStringLiteral("ok"), false},
            {QStringLiteral("error"), QStringLiteral("grabWindow() returned null image")},
        };
    }

    QJsonObject out{
        {QStringLiteral("ok"), true},
        {QStringLiteral("pixelWidth"), img.width()},
        {QStringLiteral("pixelHeight"), img.height()},
        {QStringLiteral("logicalWidth"), win->width()},
        {QStringLiteral("logicalHeight"), win->height()},
        {QStringLiteral("devicePixelRatio"), win->devicePixelRatio()},
    };

    if (!outputPath.trimmed().isEmpty()) {
        const QFileInfo fi(outputPath);
        QDir().mkpath(fi.absolutePath());
        if (!img.save(outputPath, "PNG")) {
            return QJsonObject{
                {QStringLiteral("ok"), false},
                {QStringLiteral("error"), QStringLiteral("Failed to save PNG to %1").arg(outputPath)},
            };
        }
        out.insert(QStringLiteral("path"), fi.absoluteFilePath());
    }

    if (includeBase64) {
        QByteArray bytes;
        QBuffer buf(&bytes);
        buf.open(QIODevice::WriteOnly);
        img.save(&buf, "PNG");
        out.insert(QStringLiteral("base64Png"), QString::fromLatin1(bytes.toBase64()));
    }

    return out;
}

QJsonObject McpUiAutomation::injectClick(double x, double y, int delayReleaseMs)
{
    QQuickWindow *win = _mainWindow();
    if (!win) {
        return QJsonObject{
            {QStringLiteral("ok"), false},
            {QStringLiteral("error"), QStringLiteral("Main QQuickWindow not available")},
        };
    }

    const QPointF localPos(x, y);
    const QPointF globalPos = win->mapToGlobal(localPos);
    QElapsedTimer eventClock;
    eventClock.start();
    const auto timestamp = static_cast<ulong>(eventClock.msecsSinceReference());

    // An off-screen native window never receives the platform's pointer-enter event.
    QCoreApplication::postEvent(win, new QEnterEvent(localPos, localPos, globalPos));

    auto* moveEv = new QMouseEvent(QEvent::MouseMove, localPos, globalPos, Qt::NoButton, Qt::NoButton, Qt::NoModifier);
    auto* pressEv = new QMouseEvent(QEvent::MouseButtonPress, localPos, globalPos, Qt::LeftButton, Qt::LeftButton, Qt::NoModifier);
    moveEv->setTimestamp(timestamp);
    pressEv->setTimestamp(timestamp + 1);
    QCoreApplication::postEvent(win, moveEv);
    QCoreApplication::postEvent(win, pressEv);

    QPointer<QQuickWindow> winPtr(win);
    const int releaseDelay = qBound(10, delayReleaseMs, 500);
    QTimer::singleShot(releaseDelay, this, [winPtr, localPos, globalPos, timestamp, releaseDelay]() {
        if (!winPtr) {
            return;
        }
        auto* releaseEv = new QMouseEvent(QEvent::MouseButtonRelease, localPos, globalPos, Qt::LeftButton, Qt::NoButton, Qt::NoModifier);
        releaseEv->setTimestamp(timestamp + static_cast<ulong>(releaseDelay) + 1);
        QCoreApplication::postEvent(winPtr, releaseEv);
    });

    return QJsonObject{
        {QStringLiteral("ok"), true},
        {QStringLiteral("x"), x},
        {QStringLiteral("y"), y},
    };
}

QJsonObject McpUiAutomation::injectText(const QString &text)
{
    QQuickWindow *win = _mainWindow();
    if (!win) {
        return QJsonObject{
            {QStringLiteral("ok"), false},
            {QStringLiteral("error"), QStringLiteral("Main QQuickWindow not available")},
        };
    }

    for (const QChar ch : text) {
        const QString s(ch);
        auto *press = new QKeyEvent(QEvent::KeyPress, 0, Qt::NoModifier, s);
        auto *release = new QKeyEvent(QEvent::KeyRelease, 0, Qt::NoModifier, s);
        QCoreApplication::postEvent(win, press);
        QCoreApplication::postEvent(win, release);
    }

    return QJsonObject{
        {QStringLiteral("ok"), true},
        {QStringLiteral("length"), text.size()},
    };
}
