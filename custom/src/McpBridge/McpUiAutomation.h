#pragma once

#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QString>

class QQmlApplicationEngine;
class QQuickWindow;

/// Non-intrusive Qt6 UI automation: offscreen no-focus window positioning,
/// QQuickWindow::grabWindow() screenshots, and internal QMouseEvent/QKeyEvent injection.
class McpUiAutomation : public QObject
{
    Q_OBJECT

public:
    explicit McpUiAutomation(QObject *parent = nullptr);

    void attachEngine(QQmlApplicationEngine *engine);
    void applyHeadlessWindowModeIfRequested();

    /// Captures the QQuickWindow via grabWindow() without stealing OS focus.
    QJsonObject captureWindow(const QString &outputPath, bool includeBase64 = false) const;

    /// Injects MouseButtonPress + MouseButtonRelease directly into Qt's event queue (never moves OS cursor).
    QJsonObject injectClick(double x, double y, int delayReleaseMs = 40);

    /// Injects text key events directly into the focused QQuickWindow item.
    QJsonObject injectText(const QString &text);

    /// Returns logical window size, DPR, and visibility state.
    QJsonObject windowInfo() const;

private:
    QQuickWindow *_mainWindow() const;

    QPointer<QQmlApplicationEngine> _engine;
    bool _headlessApplied = false;
};
