#include "SimulationManager.h"

#include <cmath>

#include <QtPositioning/QGeoCoordinate>

#include "LinkConfiguration.h"
#include "LinkManager.h"
#include "MockConfiguration.h"
#include "MockLink.h"
#include "MultiVehicleManager.h"
#include "PlanMasterController.h"
#include "QmlObjectListModel.h"
#include "SmartGCSAiSettings.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"

SimulationManager::SimulationManager(SmartGCSAiSettings *aiSettings, QObject *parent)
    : QObject(parent)
    , _aiSettings(aiSettings)
{
    _pollTimer.setInterval(200);
    connect(&_pollTimer, &QTimer::timeout, this, &SimulationManager::_pollSimState);

    _uploadWaitTimer.setInterval(120);
    connect(&_uploadWaitTimer, &QTimer::timeout, this, &SimulationManager::_checkPendingMissionStart);

    if (MultiVehicleManager *mvm = MultiVehicleManager::instance()) {
        connect(mvm, &MultiVehicleManager::vehicleAdded, this, &SimulationManager::_onVehicleAdded);
    }
}

SimulationManager::~SimulationManager()
{
    if (_active) {
        stopSimulation();
    }
}

bool SimulationManager::running() const
{
    return _phase == QStringLiteral("takeoff")
        || _phase == QStringLiteral("mission")
        || _phase == QStringLiteral("rtl")
        || _phase == QStringLiteral("land")
        || _phase == QStringLiteral("goto")
        || _phase == QStringLiteral("orbit");
}

bool SimulationManager::_isMockVehicle(Vehicle *vehicle)
{
    if (!vehicle || !vehicle->vehicleLinkManager()) {
        return false;
    }
    const SharedLinkInterfacePtr primary = vehicle->vehicleLinkManager()->primaryLink().lock();
    return primary && primary->linkConfiguration() && primary->linkConfiguration()->type() == LinkConfiguration::TypeMock;
}

MockLink *SimulationManager::_mockLink() const
{
    const std::shared_ptr<MockLink> locked = _simLink.lock();
    return locked.get();
}

void SimulationManager::_setLastError(const QString &error)
{
    if (_lastError != error) {
        _lastError = error;
        emit lastErrorChanged();
    }
}

void SimulationManager::clearError()
{
    _setLastError(QString());
}

bool SimulationManager::startSimulation(double lat, double lon, double alt)
{
    if (_active) {
        return true;
    }

    _setLastError(QString());

    LinkManager *lm = LinkManager::instance();
    MultiVehicleManager *mvm = MultiVehicleManager::instance();
    if (!lm || !mvm) {
        _setLastError(tr("通信管理器未就绪"));
        return false;
    }

    // Strict mutual exclusion: refuse to interrupt an armed real vehicle
    bool hasRealVehicle = false;
    if (QmlObjectListModel *vehicles = mvm->vehicles()) {
        for (int i = 0; i < vehicles->count(); ++i) {
            Vehicle *v = qobject_cast<Vehicle *>(vehicles->get(i));
            if (v && !_isMockVehicle(v)) {
                if (v->armed()) {
                    _setLastError(tr("真实载具已解锁，请先降落并上锁后再进入仿真模式"));
                    return false;
                }
                hasRealVehicle = true;
            }
        }
    }

    // Disconnect any disarmed real links cleanly before starting simulation
    if (hasRealVehicle || !lm->links().isEmpty()) {
        lm->disconnectAll();
    }

    // Suppress serial/UDP AutoConnect in memory only (never persisted to QSettings)
    lm->setConnectionsSuspended(tr("仿真模式运行中，已屏蔽真实设备连接"));

    if (_aiSettings && !_hasSavedSafetyMode) {
        _savedSafetyMode = _aiSettings->aiSafetyMode();
        _hasSavedSafetyMode = true;
    }

    auto *rawCfg = new MockConfiguration(tr("PX4 仿真器"));
    rawCfg->setFirmwareType(MAV_AUTOPILOT_PX4);
    rawCfg->setVehicleType(MAV_TYPE_QUADROTOR);
    rawCfg->setMissionPointerSim(true);
    rawCfg->setSimTimeScale(_timeScale);
    rawCfg->setSendStatusText(false);
    rawCfg->setEnableCamera(false);
    rawCfg->setEnableGimbal(false);
    rawCfg->setEnableProximity(false);
    rawCfg->setSendRadioStatus(true);

    const bool validCoord = std::isfinite(lat) && std::isfinite(lon)
                         && std::abs(lat) > 0.001 && std::abs(lon) > 0.001
                         && std::abs(lat) <= 90.0 && std::abs(lon) <= 180.0;
    const double homeAlt = (std::isfinite(alt) && alt > -200.0 && alt < 9000.0) ? alt : 20.0;
    const QGeoCoordinate home = validCoord
                                    ? QGeoCoordinate(lat, lon, homeAlt)
                                    : QGeoCoordinate(23.0125, 113.4325, homeAlt);
    rawCfg->setCustomHomeCoordinate(home);

    // Ephemeral config: NOT added to LinkManager's saved configuration list
    SharedLinkConfigurationPtr sharedCfg(rawCfg);
    if (!lm->createConnectedLink(sharedCfg)) {
        lm->setConnectionsAllowed();
        _setLastError(tr("启动 PX4 仿真链路失败"));
        return false;
    }

    const QList<SharedLinkInterfacePtr> createdLinks = lm->links();
    for (const SharedLinkInterfacePtr &link : createdLinks) {
        if (link && link.get() == sharedCfg->link()) {
            _simLink = std::dynamic_pointer_cast<MockLink>(link);
            break;
        }
    }
    _active = true;
    _phase = QStringLiteral("ready");
    _currentSeq = 0;
    _totalItems = 0;
    _speedMs = 0.0;
    _relAltM = 0.0;
    _updateStatusText();
    _pollTimer.start();
    emit stateChanged();
    return true;
}

void SimulationManager::stopSimulation()
{
    _pollTimer.stop();
    _uploadWaitTimer.stop();
    _pendingPlanController = nullptr;
    _uploadWaitTicks = 0;

    LinkManager *lm = LinkManager::instance();
    if (lm) {
        if (const std::shared_ptr<MockLink> locked = _simLink.lock()) {
            lm->disconnectLink(locked.get());
        }
        // Clean up any stray mock links so state is deterministic
        const QList<SharedLinkInterfacePtr> activeLinks = lm->links();
        for (const SharedLinkInterfacePtr &link : activeLinks) {
            if (link && link->linkConfiguration() && link->linkConfiguration()->type() == LinkConfiguration::TypeMock) {
                lm->disconnectLink(link.get());
            }
        }
        lm->setConnectionsAllowed();
    }

    _simLink.reset();

    // Safety guard: roll back elevated AI auto/unrestricted modes changed during simulation
    if (_hasSavedSafetyMode && _aiSettings) {
        const QString curMode = _aiSettings->aiSafetyMode();
        if (curMode != _savedSafetyMode
            && (curMode == QStringLiteral("auto") || curMode == QStringLiteral("unrestricted"))) {
            _aiSettings->setAiSafetyMode(_savedSafetyMode);
        }
    }
    _hasSavedSafetyMode = false;
    _savedSafetyMode.clear();

    const bool changed = _active || _phase != QStringLiteral("off");
    _active = false;
    _phase = QStringLiteral("off");
    _currentSeq = 0;
    _totalItems = 0;
    _speedMs = 0.0;
    _relAltM = 0.0;
    _statusText.clear();
    if (_timeScale != 1.0) {
        _timeScale = 1.0;
        emit timeScaleChanged();
    }
    if (changed) {
        emit stateChanged();
    }
}

bool SimulationManager::toggleSimulation(double lat, double lon, double alt)
{
    if (_active) {
        stopSimulation();
        return true;
    }
    return startSimulation(lat, lon, alt);
}

bool SimulationManager::startMission(QObject *planMasterController)
{
    MockLink *ml = _mockLink();
    if (!_active || !ml) {
        _setLastError(tr("请先开启仿真模式"));
        return false;
    }

    _setLastError(QString());

    auto *pmc = qobject_cast<PlanMasterController *>(planMasterController);
    if (pmc && pmc->containsItems()) {
        _pendingPlanController = pmc;
        _uploadWaitTicks = 0;
        pmc->sendToVehicle();
        _uploadWaitTimer.start();
        return true;
    }

    if (ml->simFlightState().totalItems <= 0) {
        _setLastError(tr("当前还没有航线，请先在「规划」中绘制航点"));
        return false;
    }

    ml->requestSimCommand(MockLink::SimCmdStartMission);
    return true;
}

void SimulationManager::_checkPendingMissionStart()
{
    _uploadWaitTicks++;
    MockLink *ml = _mockLink();
    if (!_active || !ml) {
        _uploadWaitTimer.stop();
        _pendingPlanController = nullptr;
        return;
    }

    if (_pendingPlanController && _pendingPlanController->syncInProgress() && _uploadWaitTicks < 50) {
        return;
    }

    _uploadWaitTimer.stop();
    _pendingPlanController = nullptr;
    ml->requestSimCommand(MockLink::SimCmdStartMission);
}

void SimulationManager::pauseOrResume()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdTogglePause);
    }
}

void SimulationManager::pause()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdPause);
    }
}

void SimulationManager::resume()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdResume);
    }
}

void SimulationManager::returnToLaunch()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdRtl);
    }
}

void SimulationManager::land()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdLand);
    }
}

void SimulationManager::resetToHome()
{
    if (MockLink *ml = _mockLink()) {
        ml->requestSimCommand(MockLink::SimCmdResetHome);
    }
}

void SimulationManager::setTimeScale(double scale)
{
    const double clamped = qBound(1.0, scale, 10.0);
    if (qAbs(_timeScale - clamped) < 0.01) {
        return;
    }
    _timeScale = clamped;
    if (MockLink *ml = _mockLink()) {
        ml->setSimTimeScale(_timeScale);
    }
    emit timeScaleChanged();
    emit stateChanged();
}

void SimulationManager::_onVehicleAdded(Vehicle *vehicle)
{
    // Absolute backstop: if a real vehicle ever connects while sim is active, tear down sim immediately
    if (_active && vehicle && !_isMockVehicle(vehicle)) {
        stopSimulation();
    }
}

void SimulationManager::_pollSimState()
{
    MockLink *ml = _mockLink();
    if (!ml) {
        if (_active) {
            stopSimulation();
        }
        return;
    }

    const MockLink::SimFlightState st = ml->simFlightState();
    const bool changed = (_phase != st.phase)
                      || (_currentSeq != st.currentSeq)
                      || (_totalItems != st.totalItems)
                      || (qAbs(_speedMs - st.speedMs) > 0.05)
                      || (qAbs(_relAltM - st.relAltM) > 0.1);
    if (!changed) {
        return;
    }
    _phase = st.phase;
    _currentSeq = st.currentSeq;
    _totalItems = st.totalItems;
    _speedMs = st.speedMs;
    _relAltM = st.relAltM;
    _updateStatusText();
    emit stateChanged();
}

void SimulationManager::_updateStatusText()
{
    if (!_active) {
        _statusText.clear();
        return;
    }
    if (_phase == QStringLiteral("takeoff")) {
        _statusText = tr("起飞爬升 · %1 m").arg(qRound(_relAltM));
    } else if (_phase == QStringLiteral("mission")) {
        const int dispSeq = qMin(_currentSeq + 1, qMax(1, _totalItems));
        _statusText = tr("航点 %1/%2 · %3 m/s").arg(dispSeq).arg(qMax(1, _totalItems)).arg(_speedMs, 0, 'f', 1);
    } else if (_phase == QStringLiteral("paused")) {
        _statusText = tr("已暂停 · %1 m").arg(qRound(_relAltM));
    } else if (_phase == QStringLiteral("rtl")) {
        _statusText = tr("返航中 · %1 m").arg(qRound(_relAltM));
    } else if (_phase == QStringLiteral("land")) {
        _statusText = tr("降落中 · %1 m").arg(qRound(_relAltM));
    } else if (_phase == QStringLiteral("goto")) {
        _statusText = tr("飞往目标 · %1 m · %2 m/s").arg(qRound(_relAltM)).arg(_speedMs, 0, 'f', 1);
    } else if (_phase == QStringLiteral("orbit")) {
        _statusText = tr("盘旋中 · %1 m · %2 m/s").arg(qRound(_relAltM)).arg(_speedMs, 0, 'f', 1);
    } else if (_phase == QStringLiteral("manual")) {
        _statusText = tr("手动控制 · %1 m").arg(qRound(_relAltM));
    } else if (_phase == QStringLiteral("complete")) {
        _statusText = tr("任务完成");
    } else {
        _statusText = tr("PX4 仿真待命");
    }
}
