#include "McpControlService.h"

#include <QtPositioning/QGeoCoordinate>

#include "MultiVehicleManager.h"
#include "QGCMAVLink.h"
#include "Vehicle.h"

McpControlService::McpControlService(QObject *parent)
    : QObject(parent)
{
}

bool McpControlService::setFlightMode(const QString &mode, QJsonObject *resultOut, QString *errorOut) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle) {
        if (errorOut) *errorOut = QStringLiteral("No active vehicle connected");
        return false;
    }

    const QString trimmed = mode.trimmed();
    const QStringList modes = vehicle->flightModes();
    QString matched;
    for (const QString &m : modes) {
        if (m.compare(trimmed, Qt::CaseInsensitive) == 0) {
            matched = m;
            break;
        }
    }
    if (matched.isEmpty()) {
        if (errorOut) {
            *errorOut = QStringLiteral("Unsupported flight mode '%1'. Available: %2")
                            .arg(trimmed, modes.join(QStringLiteral(", ")));
        }
        return false;
    }

    const QString prevMode = vehicle->flightMode();
    vehicle->setFlightMode(matched);
    if (resultOut) {
        *resultOut = QJsonObject{
            {QStringLiteral("requestedMode"), matched},
            {QStringLiteral("previousMode"), prevMode},
        };
    }
    return true;
}

bool McpControlService::armDisarm(bool arm, bool force, QJsonObject *resultOut, QString *errorOut) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle) {
        if (errorOut) *errorOut = QStringLiteral("No active vehicle connected");
        return false;
    }

    if (force) {
        vehicle->sendMavCommand(
            vehicle->defaultComponentId(),
            MAV_CMD_COMPONENT_ARM_DISARM,
            true,
            arm ? 1.0f : 0.0f,
            21196.0f);
    } else {
        vehicle->setArmed(arm, true);
    }

    if (resultOut) {
        *resultOut = QJsonObject{
            {QStringLiteral("armRequested"), arm},
            {QStringLiteral("force"), force},
            {QStringLiteral("currentArmed"), vehicle->armed()},
        };
    }
    return true;
}

bool McpControlService::flightCommand(const QString &action,
                                      const QJsonObject &params,
                                      QJsonObject *resultOut,
                                      QString *errorOut) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle) {
        if (errorOut) *errorOut = QStringLiteral("No active vehicle connected");
        return false;
    }

    const QString act = action.trimmed().toLower();
    if (act == QLatin1String("takeoff")) {
        const double alt = params.value(QStringLiteral("altitude")).toDouble(10.0);
        if (alt <= 0.0 || alt > 500.0) {
            if (errorOut) *errorOut = QStringLiteral("Takeoff altitude must be within (0, 500] meters");
            return false;
        }
        vehicle->guidedModeTakeoff(alt);
        if (resultOut) *resultOut = QJsonObject{{QStringLiteral("action"), act}, {QStringLiteral("altitude"), alt}};
        return true;
    }

    if (act == QLatin1String("land")) {
        vehicle->guidedModeLand();
        if (resultOut) *resultOut = QJsonObject{{QStringLiteral("action"), act}};
        return true;
    }

    if (act == QLatin1String("rtl")) {
        const bool smart = params.value(QStringLiteral("smart")).toBool(false);
        vehicle->guidedModeRTL(smart);
        if (resultOut) *resultOut = QJsonObject{{QStringLiteral("action"), act}, {QStringLiteral("smart"), smart}};
        return true;
    }

    if (act == QLatin1String("pause")) {
        vehicle->pauseVehicle();
        if (resultOut) *resultOut = QJsonObject{{QStringLiteral("action"), act}};
        return true;
    }

    if (act == QLatin1String("goto")) {
        if (!params.contains(QStringLiteral("lat")) || !params.contains(QStringLiteral("lon"))) {
            if (errorOut) *errorOut = QStringLiteral("goto requires lat and lon");
            return false;
        }
        const double lat = params.value(QStringLiteral("lat")).toDouble();
        const double lon = params.value(QStringLiteral("lon")).toDouble();
        const double altAmsl = params.contains(QStringLiteral("altAmsl"))
            ? params.value(QStringLiteral("altAmsl")).toDouble()
            : qQNaN();

        QGeoCoordinate coord(lat, lon, qIsNaN(altAmsl) ? vehicle->altitudeAMSL()->rawValue().toDouble() : altAmsl);
        const bool ok = vehicle->guidedModeGotoLocation(coord);
        if (!ok) {
            if (errorOut) *errorOut = QStringLiteral("Failed to execute goto command");
            return false;
        }
        if (resultOut) {
            *resultOut = QJsonObject{
                {QStringLiteral("action"), act},
                {QStringLiteral("lat"), lat},
                {QStringLiteral("lon"), lon},
                {QStringLiteral("altAmsl"), altAmsl},
            };
        }
        return true;
    }

    if (act == QLatin1String("cancel_goto")) {
        vehicle->pauseVehicle();
        if (resultOut) *resultOut = QJsonObject{{QStringLiteral("action"), act}};
        return true;
    }

    if (errorOut) *errorOut = QStringLiteral("Unknown flight_command action: %1").arg(action);
    return false;
}

bool McpControlService::gimbalControl(const QString &target,
                                      const QString &action,
                                      const QJsonObject &params,
                                      QJsonObject *resultOut,
                                      QString *errorOut) const
{
    Q_UNUSED(target);
    Q_UNUSED(action);
    Q_UNUSED(params);
    Q_UNUSED(resultOut);
    if (errorOut) {
        *errorOut = QStringLiteral("当前 SmartGCS 版本未集成扩展云台控制模块（Yzc10Station / FlightControlManager）");
    }
    return false;
}
