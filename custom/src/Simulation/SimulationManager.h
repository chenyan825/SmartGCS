#pragma once

#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QString>
#include <QtCore/QTimer>

#include <memory>

class MockLink;
class PlanMasterController;
class SmartGCSAiSettings;
class Vehicle;

/// Manages SmartGCS's built-in PX4 2D-pointer Simulation Mode with strict mutual exclusion
/// against real vehicles, memory-only AutoConnect suppression, and safe AI mode rollback.
class SimulationManager : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY stateChanged)
    Q_PROPERTY(double timeScale READ timeScale WRITE setTimeScale NOTIFY timeScaleChanged)
    Q_PROPERTY(QString phase READ phase NOTIFY stateChanged)
    Q_PROPERTY(int currentSeq READ currentSeq NOTIFY stateChanged)
    Q_PROPERTY(int totalItems READ totalItems NOTIFY stateChanged)
    Q_PROPERTY(double speedMs READ speedMs NOTIFY stateChanged)
    Q_PROPERTY(double relAltM READ relAltM NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    explicit SimulationManager(SmartGCSAiSettings *aiSettings, QObject *parent = nullptr);
    ~SimulationManager() override;

    bool active() const { return _active; }
    bool running() const;
    bool paused() const { return _phase == QStringLiteral("paused"); }
    double timeScale() const { return _timeScale; }
    QString phase() const { return _phase; }
    int currentSeq() const { return _currentSeq; }
    int totalItems() const { return _totalItems; }
    double speedMs() const { return _speedMs; }
    double relAltM() const { return _relAltM; }
    QString statusText() const { return _statusText; }
    QString lastError() const { return _lastError; }

    Q_INVOKABLE bool startSimulation(double lat = 0.0, double lon = 0.0, double alt = 20.0);
    Q_INVOKABLE void stopSimulation();
    Q_INVOKABLE bool toggleSimulation(double lat = 0.0, double lon = 0.0, double alt = 20.0);

    /// Uploads current plan (if provided and non-empty) and begins 2D pointer flight.
    Q_INVOKABLE bool startMission(QObject *planMasterController = nullptr);
    Q_INVOKABLE void pauseOrResume();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void resume();
    Q_INVOKABLE void returnToLaunch();
    Q_INVOKABLE void land();
    Q_INVOKABLE void resetToHome();
    Q_INVOKABLE void setTimeScale(double scale);
    Q_INVOKABLE void clearError();

signals:
    void stateChanged();
    void timeScaleChanged();
    void lastErrorChanged();

private slots:
    void _pollSimState();
    void _checkPendingMissionStart();
    void _onVehicleAdded(Vehicle *vehicle);

private:
    static bool _isMockVehicle(Vehicle *vehicle);
    void _setLastError(const QString &error);
    void _updateStatusText();
    MockLink *_mockLink() const;

    QPointer<SmartGCSAiSettings> _aiSettings;
    std::weak_ptr<MockLink> _simLink;
    QTimer _pollTimer;
    QTimer _uploadWaitTimer;
    QPointer<PlanMasterController> _pendingPlanController;
    int _uploadWaitTicks = 0;

    bool _active = false;
    bool _hasSavedSafetyMode = false;
    QString _savedSafetyMode;
    double _timeScale = 1.0;
    QString _phase = QStringLiteral("off");
    int _currentSeq = 0;
    int _totalItems = 0;
    double _speedMs = 0.0;
    double _relAltM = 0.0;
    QString _statusText;
    QString _lastError;
};
