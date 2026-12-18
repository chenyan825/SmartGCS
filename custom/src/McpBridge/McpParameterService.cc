#include "McpParameterService.h"

#include <QtCore/QJsonArray>
#include <QtCore/QMetaObject>
#include <QtCore/QPointer>
#include <QtCore/QTimer>

#include "Fact.h"
#include "FactMetaData.h"
#include "MultiVehicleManager.h"
#include "ParameterManager.h"
#include "Vehicle.h"

McpParameterService::McpParameterService(QObject *parent)
    : QObject(parent)
{
}

QString McpParameterService::_valueTypeName(int valueType)
{
    switch (static_cast<FactMetaData::ValueType_t>(valueType)) {
    case FactMetaData::valueTypeUint8: return QStringLiteral("uint8");
    case FactMetaData::valueTypeInt8: return QStringLiteral("int8");
    case FactMetaData::valueTypeUint16: return QStringLiteral("uint16");
    case FactMetaData::valueTypeInt16: return QStringLiteral("int16");
    case FactMetaData::valueTypeUint32: return QStringLiteral("uint32");
    case FactMetaData::valueTypeInt32: return QStringLiteral("int32");
    case FactMetaData::valueTypeUint64: return QStringLiteral("uint64");
    case FactMetaData::valueTypeInt64: return QStringLiteral("int64");
    case FactMetaData::valueTypeFloat: return QStringLiteral("float");
    case FactMetaData::valueTypeDouble: return QStringLiteral("double");
    case FactMetaData::valueTypeString: return QStringLiteral("string");
    case FactMetaData::valueTypeBool: return QStringLiteral("bool");
    case FactMetaData::valueTypeElapsedTimeInSeconds: return QStringLiteral("elapsed_seconds");
    case FactMetaData::valueTypeCustom: return QStringLiteral("custom");
    default: return QStringLiteral("unknown");
    }
}

QJsonObject McpParameterService::_serializeFactSummary(Fact *fact)
{
    QJsonObject obj;
    if (!fact) {
        return obj;
    }
    obj.insert(QStringLiteral("name"), fact->name());
    obj.insert(QStringLiteral("componentId"), fact->componentId());
    obj.insert(QStringLiteral("group"), fact->group());
    obj.insert(QStringLiteral("type"), _valueTypeName(fact->type()));
    obj.insert(QStringLiteral("value"), QJsonValue::fromVariant(fact->cookedValue()));
    obj.insert(QStringLiteral("rawValue"), QJsonValue::fromVariant(fact->rawValue()));
    obj.insert(QStringLiteral("display"), fact->enumOrValueString());
    if (fact->defaultValueAvailable()) {
        obj.insert(QStringLiteral("defaultValue"), QJsonValue::fromVariant(fact->cookedDefaultValue()));
        obj.insert(QStringLiteral("valueEqualsDefault"), fact->valueEqualsDefault());
    }
    if (!fact->cookedUnits().isEmpty()) {
        obj.insert(QStringLiteral("units"), fact->cookedUnits());
    }
    if (!fact->shortDescription().isEmpty()) {
        obj.insert(QStringLiteral("shortDescription"), fact->shortDescription());
    }
    if (fact->readOnly()) {
        obj.insert(QStringLiteral("readOnly"), true);
    }
    return obj;
}

QJsonObject McpParameterService::_serializeFactDetail(Fact *fact)
{
    QJsonObject obj = _serializeFactSummary(fact);
    if (!fact) {
        return obj;
    }
    obj.insert(QStringLiteral("category"), fact->category());
    obj.insert(QStringLiteral("longDescription"), fact->longDescription());
    obj.insert(QStringLiteral("decimalPlaces"), fact->decimalPlaces());
    obj.insert(QStringLiteral("vehicleRebootRequired"), fact->vehicleRebootRequired());
    obj.insert(QStringLiteral("qgcRebootRequired"), fact->qgcRebootRequired());

    if (!fact->minIsDefaultForType()) {
        obj.insert(QStringLiteral("min"), QJsonValue::fromVariant(fact->cookedMin()));
    }
    if (!fact->maxIsDefaultForType()) {
        obj.insert(QStringLiteral("max"), QJsonValue::fromVariant(fact->cookedMax()));
    }
    if (!fact->enumStrings().isEmpty()) {
        QJsonArray enumArr;
        const QStringList strs = fact->enumStrings();
        const QVariantList vals = fact->enumValues();
        for (int i = 0; i < strs.size(); ++i) {
            QJsonObject item{{QStringLiteral("label"), strs.at(i)}};
            if (i < vals.size()) {
                item.insert(QStringLiteral("value"), QJsonValue::fromVariant(vals.at(i)));
            }
            enumArr.append(item);
        }
        obj.insert(QStringLiteral("enums"), enumArr);
    }
    return obj;
}

QJsonObject McpParameterService::listParameters(const QString &query,
                                                const QString &group,
                                                int componentId,
                                                bool changedOnly,
                                                int limit,
                                                int offset) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle || !vehicle->parameterManager()) {
        return QJsonObject{
            {QStringLiteral("ready"), false},
            {QStringLiteral("error"), QStringLiteral("No active vehicle connected")},
        };
    }

    ParameterManager *pm = vehicle->parameterManager();
    if (!pm->parametersReady()) {
        return QJsonObject{
            {QStringLiteral("ready"), false},
            {QStringLiteral("loadProgress"), pm->loadProgress()},
            {QStringLiteral("error"), QStringLiteral("Parameters are still loading")},
        };
    }

    const int effectiveLimit = qBound(1, limit, 200);
    const int effectiveOffset = qMax(0, offset);
    const QString queryLower = query.trimmed().toLower();
    const QString groupLower = group.trimmed().toLower();

    QList<int> targetComps;
    if (componentId > 0) {
        targetComps.append(componentId);
    } else {
        targetComps = pm->componentIds();
    }

    QJsonArray items;
    int totalMatched = 0;
    QStringList groupSet;

    for (const int cid : targetComps) {
        const QStringList names = pm->parameterNames(cid);
        for (const QString &name : names) {
            Fact *fact = pm->getParameter(cid, name);
            if (!fact) {
                continue;
            }
            if (!fact->group().isEmpty() && !groupSet.contains(fact->group())) {
                groupSet.append(fact->group());
            }
            if (!groupLower.isEmpty() && fact->group().toLower() != groupLower) {
                continue;
            }
            if (changedOnly && fact->defaultValueAvailable() && fact->valueEqualsDefault()) {
                continue;
            }
            if (!queryLower.isEmpty()) {
                const bool matchName = fact->name().toLower().contains(queryLower);
                const bool matchDesc = fact->shortDescription().toLower().contains(queryLower);
                const bool matchGroup = fact->group().toLower().contains(queryLower);
                if (!matchName && !matchDesc && !matchGroup) {
                    continue;
                }
            }

            if (totalMatched >= effectiveOffset && items.size() < effectiveLimit) {
                items.append(_serializeFactSummary(fact));
            }
            ++totalMatched;
        }
    }

    groupSet.sort();
    return QJsonObject{
        {QStringLiteral("ready"), true},
        {QStringLiteral("totalMatched"), totalMatched},
        {QStringLiteral("limit"), effectiveLimit},
        {QStringLiteral("offset"), effectiveOffset},
        {QStringLiteral("availableGroups"), QJsonArray::fromStringList(groupSet)},
        {QStringLiteral("items"), items},
    };
}

QJsonObject McpParameterService::getParameterDetail(const QString &name, int componentId) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle || !vehicle->parameterManager()) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("No active vehicle connected")}};
    }

    ParameterManager *pm = vehicle->parameterManager();
    if (!pm->parametersReady()) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("Parameters not ready")}};
    }

    const int cid = componentId > 0 ? componentId : ParameterManager::defaultComponentId;
    if (!pm->parameterExists(cid, name)) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("Parameter not found: %1").arg(name)}};
    }

    Fact *fact = pm->getParameter(cid, name);
    if (!fact) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("Failed to load parameter: %1").arg(name)}};
    }

    return _serializeFactDetail(fact);
}

bool McpParameterService::validateWrite(const QString &name,
                                        const QJsonValue &value,
                                        int componentId,
                                        QString *errorOut,
                                        QVariant *rawValueOut,
                                        QJsonObject *previewOut,
                                        bool skipRangeCheck) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    if (!vehicle || !vehicle->parameterManager()) {
        if (errorOut) *errorOut = QStringLiteral("No active vehicle connected");
        return false;
    }

    ParameterManager *pm = vehicle->parameterManager();
    if (!pm->parametersReady()) {
        if (errorOut) *errorOut = QStringLiteral("Parameters not ready");
        return false;
    }

    const int cid = componentId > 0 ? componentId : ParameterManager::defaultComponentId;
    if (!pm->parameterExists(cid, name)) {
        if (errorOut) *errorOut = QStringLiteral("Parameter not found: %1").arg(name);
        return false;
    }

    Fact *fact = pm->getParameter(cid, name);
    if (!fact) {
        if (errorOut) *errorOut = QStringLiteral("Parameter object null: %1").arg(name);
        return false;
    }
    if (fact->readOnly()) {
        if (errorOut) *errorOut = QStringLiteral("Parameter is read-only: %1").arg(name);
        return false;
    }

    QVariant candidateVariant = value.toVariant();
    if (!candidateVariant.isValid()) {
        if (errorOut) *errorOut = QStringLiteral("Invalid parameter value");
        return false;
    }

    // Allow callers to pass an enum label string (e.g. "Enabled") as well as numeric values
    if (value.isString() && !fact->enumStrings().isEmpty()) {
        const int enumIdx = fact->valueIndex(value.toString().trimmed());
        if (enumIdx >= 0 && enumIdx < fact->enumValues().size()) {
            candidateVariant = fact->enumValues().at(enumIdx);
        }
    }

    const QString validateText = candidateVariant.toString();
    const QString validationError = fact->validate(validateText, skipRangeCheck);
    if (!validationError.isEmpty()) {
        if (errorOut) *errorOut = validationError;
        return false;
    }

    // Convert cooked string representation into raw QVariant according to Fact type
    QVariant coerced;
    switch (fact->type()) {
    case FactMetaData::valueTypeBool:
        if (value.isBool()) {
            coerced = value.toBool() ? 1 : 0;
        } else {
            coerced = (candidateVariant.toInt() != 0) ? 1 : 0;
        }
        break;
    case FactMetaData::valueTypeInt8:
    case FactMetaData::valueTypeInt16:
    case FactMetaData::valueTypeInt32:
    case FactMetaData::valueTypeInt64:
        coerced = candidateVariant.toLongLong();
        break;
    case FactMetaData::valueTypeUint8:
    case FactMetaData::valueTypeUint16:
    case FactMetaData::valueTypeUint32:
    case FactMetaData::valueTypeUint64:
        coerced = candidateVariant.toULongLong();
        break;
    case FactMetaData::valueTypeFloat:
    case FactMetaData::valueTypeDouble:
    case FactMetaData::valueTypeElapsedTimeInSeconds:
        coerced = candidateVariant.toDouble();
        break;
    case FactMetaData::valueTypeString:
    default:
        coerced = candidateVariant.toString();
        break;
    }

    if (rawValueOut) {
        *rawValueOut = coerced;
    }
    if (previewOut) {
        *previewOut = QJsonObject{
            {QStringLiteral("name"), fact->name()},
            {QStringLiteral("componentId"), fact->componentId()},
            {QStringLiteral("oldValue"), QJsonValue::fromVariant(fact->cookedValue())},
            {QStringLiteral("oldDisplay"), fact->enumOrValueString()},
            {QStringLiteral("newRawValue"), QJsonValue::fromVariant(coerced)},
            {QStringLiteral("vehicleRebootRequired"), fact->vehicleRebootRequired()},
            {QStringLiteral("armed"), vehicle->armed()},
            {QStringLiteral("flying"), vehicle->underway()},
        };
    }
    return true;
}

void McpParameterService::setParameterAsync(const QString &name,
                                            const QVariant &rawValue,
                                            int componentId,
                                            const QString &reason,
                                            WriteCallback callback)
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    ParameterManager *pm = vehicle ? vehicle->parameterManager() : nullptr;
    if (!pm || !pm->parametersReady()) {
        callback(false, {}, QStringLiteral("Vehicle or parameters not ready"));
        return;
    }

    const int cid = componentId > 0 ? componentId : ParameterManager::defaultComponentId;
    if (!pm->parameterExists(cid, name)) {
        callback(false, {}, QStringLiteral("Parameter not found: %1").arg(name));
        return;
    }

    Fact *fact = pm->getParameter(cid, name);
    if (!fact) {
        callback(false, {}, QStringLiteral("Failed to access parameter: %1").arg(name));
        return;
    }

    const int resolvedCid = fact->componentId();
    const QString oldDisplay = fact->cookedValueString();
    const QVariant oldCooked = fact->cookedValue();

    // If cooked value is already identical, return success immediately
    if (oldCooked == rawValue) {
        callback(true, QJsonObject{
            {QStringLiteral("name"), fact->name()},
            {QStringLiteral("componentId"), resolvedCid},
            {QStringLiteral("unchanged"), true},
            {QStringLiteral("value"), QJsonValue::fromVariant(fact->cookedValue())},
            {QStringLiteral("display"), fact->enumOrValueString()},
        }, {});
        return;
    }

    auto state = std::make_shared<bool>(false);
    auto connSuccess = std::make_shared<QMetaObject::Connection>();
    auto connFailure = std::make_shared<QMetaObject::Connection>();
    QPointer<QTimer> timer = new QTimer(this);
    timer->setSingleShot(true);

    auto finish = [state, connSuccess, connFailure, timer, callback](bool ok, const QJsonObject &res, const QString &err) {
        if (*state) {
            return;
        }
        *state = true;
        QObject::disconnect(*connSuccess);
        QObject::disconnect(*connFailure);
        if (timer) {
            timer->stop();
            timer->deleteLater();
        }
        callback(ok, res, err);
    };

    QPointer<Fact> factPtr(fact);
    *connSuccess = connect(pm, &ParameterManager::_paramSetSuccess, this,
                           [this, finish, factPtr, resolvedCid, name, oldDisplay, reason](int ackCid, const QString &ackName) {
                               Q_UNUSED(this);
                               if (ackCid != resolvedCid || ackName != name) {
                                   return;
                               }
                               const QString newDisplay = factPtr ? factPtr->cookedValueString() : QString();
                               Q_UNUSED(reason);
                               QJsonObject out{
                                   {QStringLiteral("name"), name},
                                   {QStringLiteral("componentId"), resolvedCid},
                                   {QStringLiteral("oldDisplay"), oldDisplay},
                                   {QStringLiteral("newDisplay"), newDisplay},
                                   {QStringLiteral("value"), factPtr ? QJsonValue::fromVariant(factPtr->cookedValue()) : QJsonValue()},
                                   {QStringLiteral("vehicleRebootRequired"), factPtr ? factPtr->vehicleRebootRequired() : false},
                               };
                               finish(true, out, {});
                           });

    *connFailure = connect(pm, &ParameterManager::_paramSetFailure, this,
                           [finish, resolvedCid, name](int ackCid, const QString &ackName) {
                               if (ackCid != resolvedCid || ackName != name) {
                                   return;
                               }
                               finish(false, {}, QStringLiteral("Vehicle rejected or timed out updating %1").arg(name));
                           });

    connect(timer, &QTimer::timeout, this, [finish, factPtr, resolvedCid, name, oldDisplay, reason]() {
        if (factPtr) {
            finish(true, QJsonObject{
                {QStringLiteral("name"), name},
                {QStringLiteral("componentId"), resolvedCid},
                {QStringLiteral("oldDisplay"), oldDisplay},
                {QStringLiteral("newDisplay"), factPtr->cookedValueString()},
                {QStringLiteral("value"), QJsonValue::fromVariant(factPtr->cookedValue())},
                {QStringLiteral("note"), QStringLiteral("Write dispatched; vehicle ack timed out (local value updated)")},
            }, {});
        } else {
            finish(false, {}, QStringLiteral("Parameter write ack timeout for %1").arg(name));
        }
    });

    timer->start(2500);
    fact->setCookedValue(rawValue);
}

QJsonObject McpParameterService::refreshParameters(const QString &name, int componentId) const
{
    Vehicle *vehicle = MultiVehicleManager::instance() ? MultiVehicleManager::instance()->activeVehicle() : nullptr;
    ParameterManager *pm = vehicle ? vehicle->parameterManager() : nullptr;
    if (!pm) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("No active vehicle connected")}};
    }

    if (name.trimmed().isEmpty()) {
        pm->refreshAllParameters(componentId > 0 ? static_cast<uint8_t>(componentId) : static_cast<uint8_t>(MAV_COMP_ID_ALL));
        return QJsonObject{
            {QStringLiteral("requested"), QStringLiteral("all")},
            {QStringLiteral("componentId"), componentId},
        };
    }

    const int cid = componentId > 0 ? componentId : ParameterManager::defaultComponentId;
    if (!pm->parameterExists(cid, name)) {
        return QJsonObject{{QStringLiteral("error"), QStringLiteral("Parameter not found: %1").arg(name)}};
    }
    pm->refreshParameter(cid, name);
    return QJsonObject{
        {QStringLiteral("requested"), name},
        {QStringLiteral("componentId"), cid},
    };
}
