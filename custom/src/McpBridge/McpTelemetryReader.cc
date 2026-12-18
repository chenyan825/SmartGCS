#include "McpTelemetryReader.h"

#include <QtCore/QDateTime>
#include <QtCore/QMetaObject>
#include <QtPositioning/QGeoCoordinate>

#include "Fact.h"
#include "FactGroup.h"
#include "LinkInterface.h"
#include "MissionItem.h"
#include "MissionManager.h"
#include "MultiVehicleManager.h"
#include "ParameterManager.h"
#include "QGCMAVLink.h"
#include "QmlObjectListModel.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"

McpTelemetryReader::McpTelemetryReader(QObject *parent)
    : QObject(parent)
{
    if (MultiVehicleManager *mvm = MultiVehicleManager::instance()) {
        connect(mvm, &MultiVehicleManager::activeVehicleChanged,
                this, &McpTelemetryReader::_onActiveVehicleChanged, Qt::UniqueConnection);
        attachVehicleSignals(mvm->activeVehicle());
    }
}

void McpTelemetryReader::attachVehicleSignals(Vehicle *vehicle)
{
    if (_boundVehicle == vehicle) {
        return;
    }
    if (_boundVehicle) {
        disconnect(_boundVehicle, nullptr, this, nullptr);
    }
    _boundVehicle = vehicle;
    if (_boundVehicle) {
        connect(_boundVehicle, &Vehicle::textMessageReceived,
                this, &McpTelemetryReader::_onTextMessageReceived, Qt::UniqueConnection);
    }
}

void McpTelemetryReader::_onActiveVehicleChanged(Vehicle *vehicle)
{
    attachVehicleSignals(vehicle);
}

void McpTelemetryReader::_onTextMessageReceived(quint32 sysid, int componentid, int severity,
                                                const QString &text, const QString &description)
{
    AlertEntry entry;
    entry.timestampMs = QDateTime::currentMSecsSinceEpoch();
    entry.sysid = static_cast<int>(sysid);
    entry.componentId = componentid;
    entry.severity = severity;
    entry.severityName = _severityToString(severity);
    entry.text = text;
    entry.description = description;

    _alertRing.prepend(entry);
    while (_alertRing.size() > kMaxAlertEntries) {
        _alertRing.removeLast();
    }
}

QString McpTelemetryReader::_severityToString(int severity)
{
    switch (severity) {
    case MAV_SEVERITY_EMERGENCY:
        return QStringLiteral("emergency");
    case MAV_SEVERITY_ALERT:
        return QStringLiteral("alert");
    case MAV_SEVERITY_CRITICAL:
        return QStringLiteral("critical");
    case MAV_SEVERITY_ERROR:
        return QStringLiteral("error");
    case MAV_SEVERITY_WARNING:
        return QStringLiteral("warning");
    case MAV_SEVERITY_NOTICE:
        return QStringLiteral("notice");
    case MAV_SEVERITY_INFO:
        return QStringLiteral("info");
    case MAV_SEVERITY_DEBUG:
        return QStringLiteral("debug");
    default:
        return QStringLiteral("unknown");
    }
}

int McpTelemetryReader::_severityFromString(const QString &name)
{
    const QString lower = name.trimmed().toLower();
    if (lower == QLatin1String("emergency")) return MAV_SEVERITY_EMERGENCY;
    if (lower == QLatin1String("alert")) return MAV_SEVERITY_ALERT;
    if (lower == QLatin1String("critical")) return MAV_SEVERITY_CRITICAL;
    if (lower == QLatin1String("error")) return MAV_SEVERITY_ERROR;
    if (lower == QLatin1String("warning")) return MAV_SEVERITY_WARNING;
    if (lower == QLatin1String("notice")) return MAV_SEVERITY_NOTICE;
    if (lower == QLatin1String("info")) return MAV_SEVERITY_INFO;
    if (lower == QLatin1String("debug")) return MAV_SEVERITY_DEBUG;
    return MAV_SEVERITY_DEBUG;
}

QJsonObject McpTelemetryReader::_serializeFactGroup(const FactGroup *group, bool includeMetadata)
{
    QJsonObject result;
    if (!group) {
        return result;
    }

    result.insert(QStringLiteral("telemetryAvailable"), group->telemetryAvailable());
    QJsonObject factsObj;
    const QStringList names = group->factNames();
    for (const QString &name : names) {
        Fact *fact = group->getFact(name);
        if (!fact) {
            continue;
        }
        QJsonObject fObj;
        fObj.insert(QStringLiteral("value"), QJsonValue::fromVariant(fact->cookedValue()));
        fObj.insert(QStringLiteral("display"), fact->enumOrValueString());
        const QString units = fact->cookedUnits();
        if (!units.isEmpty()) {
            fObj.insert(QStringLiteral("units"), units);
        }
        if (includeMetadata) {
            fObj.insert(QStringLiteral("rawValue"), QJsonValue::fromVariant(fact->rawValue()));
            if (!fact->shortDescription().isEmpty()) {
                fObj.insert(QStringLiteral("description"), fact->shortDescription());
            }
        }
        factsObj.insert(name, fObj);
    }
    result.insert(QStringLiteral("facts"), factsObj);
    return result;
}

QJsonObject McpTelemetryReader::gcsStatus() const
{
    QJsonObject out;
    out.insert(QStringLiteral("timestampMs"), QDateTime::currentMSecsSinceEpoch());

    MultiVehicleManager *mvm = MultiVehicleManager::instance();
    Vehicle *vehicle = mvm ? mvm->activeVehicle() : nullptr;
    out.insert(QStringLiteral("vehicleCount"), mvm && mvm->vehicles() ? mvm->vehicles()->count() : 0);
    out.insert(QStringLiteral("hasActiveVehicle"), vehicle != nullptr);

    if (!vehicle) {
        return out;
    }

    QJsonObject vObj;
    vObj.insert(QStringLiteral("id"), static_cast<qint64>(vehicle->id()));
    vObj.insert(QStringLiteral("vehicleType"), vehicle->vehicleTypeString());
    vObj.insert(QStringLiteral("firmwareType"), vehicle->firmwareTypeString());
    vObj.insert(QStringLiteral("armed"), vehicle->armed());
    vObj.insert(QStringLiteral("flying"), vehicle->underway());
    vObj.insert(QStringLiteral("guidedMode"), vehicle->guidedMode());
    vObj.insert(QStringLiteral("flightMode"), vehicle->flightMode());
    vObj.insert(QStringLiteral("flightModes"), QJsonArray::fromStringList(vehicle->flightModes()));
    vObj.insert(QStringLiteral("initialConnectComplete"), vehicle->isInitialConnectComplete());
    vObj.insert(QStringLiteral("prearmError"), vehicle->prearmError());
    bool hasErrorMessages = false;
    bool hasWarningMessages = false;
    for (const AlertEntry &entry : _alertRing) {
        if (entry.severity <= MAV_SEVERITY_ERROR) {
            hasErrorMessages = true;
        } else if (entry.severity == MAV_SEVERITY_WARNING) {
            hasWarningMessages = true;
        }
    }
    vObj.insert(QStringLiteral("messageCount"), static_cast<qint64>(_alertRing.size()));
    vObj.insert(QStringLiteral("hasErrorMessages"), hasErrorMessages);
    vObj.insert(QStringLiteral("hasWarningMessages"), hasWarningMessages);

    const QGeoCoordinate coord = vehicle->coordinate();
    if (coord.isValid()) {
        vObj.insert(QStringLiteral("coordinate"), QJsonObject{
            {QStringLiteral("lat"), coord.latitude()},
            {QStringLiteral("lon"), coord.longitude()},
            {QStringLiteral("altAmsl"), coord.altitude()},
        });
    }

    const QGeoCoordinate home = vehicle->homePosition();
    if (home.isValid()) {
        vObj.insert(QStringLiteral("homePosition"), QJsonObject{
            {QStringLiteral("lat"), home.latitude()},
            {QStringLiteral("lon"), home.longitude()},
            {QStringLiteral("altAmsl"), home.altitude()},
        });
    }

    if (ParameterManager *pm = vehicle->parameterManager()) {
        vObj.insert(QStringLiteral("parameters"), QJsonObject{
            {QStringLiteral("ready"), pm->parametersReady()},
            {QStringLiteral("missing"), pm->missingParameters()},
            {QStringLiteral("loadProgress"), pm->loadProgress()},
            {QStringLiteral("pendingWrites"), pm->pendingWrites()},
            {QStringLiteral("skipped"), pm->parameterDownloadSkipped()},
            {QStringLiteral("componentIds"), [&pm]() {
                QJsonArray arr;
                for (const int cid : pm->componentIds()) {
                    arr.append(cid);
                }
                return arr;
            }()},
        });
    }

    if (VehicleLinkManager *vlm = vehicle->vehicleLinkManager()) {
        vObj.insert(QStringLiteral("communicationLost"), vlm->communicationLost());
        vObj.insert(QStringLiteral("primaryLink"), vlm->primaryLinkName());
        vObj.insert(QStringLiteral("linkNames"), QJsonArray::fromStringList(vlm->linkNames()));
        vObj.insert(QStringLiteral("linkStatuses"), QJsonArray::fromStringList(vlm->linkStatuses()));
    }

    if (QmlObjectListModel *battModel = vehicle->batteries()) {
        QJsonArray batts;
        for (int i = 0; i < battModel->count(); ++i) {
            if (auto *fg = qobject_cast<FactGroup *>(battModel->get(i))) {
                batts.append(_serializeFactGroup(fg, false));
            }
        }
        vObj.insert(QStringLiteral("batteries"), batts);
    }

    out.insert(QStringLiteral("vehicle"), vObj);
    return out;
}

QJsonObject McpTelemetryReader::telemetry(const QStringList &groups, bool includeMetadata) const
{
    QJsonObject out;
    out.insert(QStringLiteral("timestampMs"), QDateTime::currentMSecsSinceEpoch());

    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle) {
        out.insert(QStringLiteral("connected"), false);
        out.insert(QStringLiteral("error"), QStringLiteral("No active vehicle connected"));
        return out;
    }

    out.insert(QStringLiteral("connected"), true);
    out.insert(QStringLiteral("vehicleId"), static_cast<qint64>(vehicle->id()));
    out.insert(QStringLiteral("armed"), vehicle->armed());
    out.insert(QStringLiteral("flying"), vehicle->underway());
    out.insert(QStringLiteral("flightMode"), vehicle->flightMode());

    const QStringList availableGroups = vehicle->factGroupNames();
    out.insert(QStringLiteral("availableGroups"), QJsonArray::fromStringList(availableGroups));

    const bool includeRoot = groups.isEmpty() || groups.contains(QStringLiteral("vehicle"), Qt::CaseInsensitive);
    if (includeRoot) {
        out.insert(QStringLiteral("vehicle"), _serializeFactGroup(vehicle, includeMetadata));
    }

    QJsonObject groupsObj;
    const QStringList targetGroups = groups.isEmpty() ? availableGroups : groups;
    for (const QString &groupName : targetGroups) {
        if (groupName.compare(QStringLiteral("vehicle"), Qt::CaseInsensitive) == 0) {
            continue;
        }
        if (!availableGroups.contains(groupName)) {
            continue;
        }
        FactGroup *fg = vehicle->getFactGroup(groupName);
        if (fg) {
            groupsObj.insert(groupName, _serializeFactGroup(fg, includeMetadata));
        }
    }
    out.insert(QStringLiteral("groups"), groupsObj);

    const bool includeBatteries = groups.isEmpty() || groups.contains(QStringLiteral("battery"), Qt::CaseInsensitive)
        || groups.contains(QStringLiteral("batteries"), Qt::CaseInsensitive);
    if (includeBatteries) {
        if (QmlObjectListModel *battModel = vehicle->batteries()) {
            QJsonArray batts;
            for (int i = 0; i < battModel->count(); ++i) {
                if (auto *fg = qobject_cast<FactGroup *>(battModel->get(i))) {
                    batts.append(_serializeFactGroup(fg, includeMetadata));
                }
            }
            out.insert(QStringLiteral("batteries"), batts);
        }
    }

    return out;
}

QJsonObject McpTelemetryReader::alerts(int limit, const QString &severityMin) const
{
    QJsonObject out;
    const int cappedLimit = qBound(1, limit, kMaxAlertEntries);
    const int minSeverityVal = _severityFromString(severityMin);

    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (vehicle) {
        bool hasError = false;
        bool hasWarning = false;
        for (const AlertEntry &entry : _alertRing) {
            if (entry.severity <= MAV_SEVERITY_ERROR) {
                hasError = true;
            } else if (entry.severity == MAV_SEVERITY_WARNING) {
                hasWarning = true;
            }
        }
        out.insert(QStringLiteral("vehicleId"), static_cast<qint64>(vehicle->id()));
        out.insert(QStringLiteral("prearmError"), vehicle->prearmError());
        out.insert(QStringLiteral("messageCount"), static_cast<qint64>(_alertRing.size()));
        out.insert(QStringLiteral("hasError"), hasError);
        out.insert(QStringLiteral("hasWarning"), hasWarning);
        out.insert(QStringLiteral("formattedMessages"), vehicle->formattedMessages());
    }

    QJsonArray items;
    for (const AlertEntry &entry : _alertRing) {
        // MAV_SEVERITY: smaller integer = higher severity (0=emergency .. 7=debug)
        if (entry.severity > minSeverityVal) {
            continue;
        }
        items.append(QJsonObject{
            {QStringLiteral("timestampMs"), entry.timestampMs},
            {QStringLiteral("sysid"), entry.sysid},
            {QStringLiteral("componentId"), entry.componentId},
            {QStringLiteral("severity"), entry.severityName},
            {QStringLiteral("severityCode"), entry.severity},
            {QStringLiteral("text"), entry.text},
            {QStringLiteral("description"), entry.description},
        });
        if (items.size() >= cappedLimit) {
            break;
        }
    }
    out.insert(QStringLiteral("items"), items);
    return out;
}

QJsonObject McpTelemetryReader::mission() const
{
    QJsonObject out;
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle || !vehicle->missionManager()) {
        out.insert(QStringLiteral("available"), false);
        return out;
    }

    MissionManager *mm = vehicle->missionManager();
    out.insert(QStringLiteral("available"), true);
    out.insert(QStringLiteral("inProgress"), mm->inProgress());
    out.insert(QStringLiteral("currentIndex"), mm->currentIndex());
    out.insert(QStringLiteral("lastCurrentIndex"), mm->lastCurrentIndex());

    QJsonArray items;
    for (MissionItem *item : mm->missionItems()) {
        if (!item) {
            continue;
        }
        const QGeoCoordinate c = item->coordinate();
        items.append(QJsonObject{
            {QStringLiteral("seq"), item->sequenceNumber()},
            {QStringLiteral("command"), static_cast<int>(item->command())},
            {QStringLiteral("frame"), static_cast<int>(item->frame())},
            {QStringLiteral("isCurrent"), item->isCurrentItem()},
            {QStringLiteral("autoContinue"), item->autoContinue()},
            {QStringLiteral("lat"), c.latitude()},
            {QStringLiteral("lon"), c.longitude()},
            {QStringLiteral("alt"), c.altitude()},
            {QStringLiteral("param1"), item->param1()},
            {QStringLiteral("param2"), item->param2()},
            {QStringLiteral("param3"), item->param3()},
            {QStringLiteral("param4"), item->param4()},
        });
    }
    out.insert(QStringLiteral("items"), items);
    return out;
}

QJsonObject McpTelemetryReader::gimbalStatus() const
{
    return QJsonObject{
        {QStringLiteral("available"), false},
        {QStringLiteral("note"), QStringLiteral("当前 SmartGCS 版本未集成扩展云台与推流中继模块")},
    };
}
