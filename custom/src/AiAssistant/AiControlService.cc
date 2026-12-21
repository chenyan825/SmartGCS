#include "AiControlService.h"
#include <QtPositioning/QGeoCoordinate>
#include "MultiVehicleManager.h"
#include "QGCMAVLink.h"
#include "Vehicle.h"

AiControlService::AiControlService(QObject *parent) : QObject(parent) {}

bool AiControlService::setFlightMode(const QString &mode, QJsonObject *out, QString *err) const {
    auto *v=MultiVehicleManager::instance()?MultiVehicleManager::instance()->activeVehicle():nullptr;
    if(!v){if(err)*err=QStringLiteral("No active vehicle connected");return false;}
    QString matched; for(const auto &m:v->flightModes()) if(m.compare(mode.trimmed(),Qt::CaseInsensitive)==0){matched=m;break;}
    if(matched.isEmpty()){if(err)*err=QStringLiteral("Unsupported flight mode '%1'").arg(mode);return false;}
    v->setFlightMode(matched); if(out)*out=QJsonObject{{QStringLiteral("requestedMode"),matched}}; return true;
}
bool AiControlService::armDisarm(bool arm,bool force,QJsonObject *out,QString *err) const {
    auto *v=MultiVehicleManager::instance()?MultiVehicleManager::instance()->activeVehicle():nullptr;
    if(!v){if(err)*err=QStringLiteral("No active vehicle connected");return false;}
    if(force)v->sendMavCommand(v->defaultComponentId(),MAV_CMD_COMPONENT_ARM_DISARM,true,arm?1.0f:0.0f,21196.0f); else v->setArmed(arm,true);
    if(out)*out=QJsonObject{{QStringLiteral("armRequested"),arm},{QStringLiteral("force"),force}}; return true;
}
bool AiControlService::flightCommand(const QString &action,const QJsonObject &params,QJsonObject *out,QString *err) const {
    auto *v=MultiVehicleManager::instance()?MultiVehicleManager::instance()->activeVehicle():nullptr;
    if(!v){if(err)*err=QStringLiteral("No active vehicle connected");return false;}
    const auto a=action.trimmed().toLower();
    if(a==QLatin1String("takeoff")){double alt=params.value(QStringLiteral("altitude")).toDouble(10.0);if(alt<=0||alt>500){if(err)*err=QStringLiteral("Invalid takeoff altitude");return false;}v->guidedModeTakeoff(alt);}
    else if(a==QLatin1String("land"))v->guidedModeLand();
    else if(a==QLatin1String("rtl"))v->guidedModeRTL(params.value(QStringLiteral("smart")).toBool(false));
    else if(a==QLatin1String("pause"))v->pauseVehicle();
    else if(a==QLatin1String("goto")){if(!params.contains(QStringLiteral("lat"))||!params.contains(QStringLiteral("lon"))){if(err)*err=QStringLiteral("goto requires lat and lon");return false;} QGeoCoordinate c(params.value(QStringLiteral("lat")).toDouble(),params.value(QStringLiteral("lon")).toDouble()); if(!v->guidedModeGotoLocation(c)){if(err)*err=QStringLiteral("Failed to execute goto");return false;}}
    else {if(err)*err=QStringLiteral("Unknown flight_command action: %1").arg(action);return false;}
    if(out)*out=QJsonObject{{QStringLiteral("action"),a}}; return true;
}
bool AiControlService::gimbalControl(const QString &,const QString &,const QJsonObject &,QJsonObject *,QString *err) const { if(err)*err=QStringLiteral("Gimbal control is not available in this SmartGCS build"); return false; }