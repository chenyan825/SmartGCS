#include "KmlMissionConverter.h"

#include <QtCore/QCoreApplication>
#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QJsonParseError>
#include <QtCore/QRegularExpression>
#include <QtCore/QSaveFile>
#include <QtCore/QXmlStreamReader>
#include <QtCore/QXmlStreamWriter>
#include <QtPositioning/QGeoCoordinate>
#include <QtXml/QDomDocument>

#include <cmath>

#include "JsonParsing.h"
#include "MissionCommandTree.h"
#include "MissionCommandUIInfo.h"
#include "MissionItem.h"
#include "PlanMasterController.h"
#include "Vehicle.h"

namespace {

constexpr qint64 kMaxKmlBytes = 20 * 1024 * 1024;
constexpr int kMaxMissionItems = 10000;

QString trKml(const char* sourceText)
{
    return QCoreApplication::translate("KmlMissionConverter", sourceText);
}

QDomElement kmlChild(const QDomElement& parent, const QString& localName)
{
    for (QDomElement child = parent.firstChildElement(); !child.isNull(); child = child.nextSiblingElement()) {
        if (child.localName() == localName && child.namespaceURI() == parent.namespaceURI()) {
            return child;
        }
    }
    return {};
}

QDomElement kmlDataElement(const QDomElement& owner, const QString& name)
{
    const QDomElement extended = kmlChild(owner, QStringLiteral("ExtendedData"));
    if (extended.isNull()) {
        return {};
    }
    const QDomNodeList entries = extended.elementsByTagNameNS(owner.namespaceURI(), QStringLiteral("Data"));
    for (int i = 0; i < entries.size(); ++i) {
        const QDomElement entry = entries.at(i).toElement();
        if (entry.attribute(QStringLiteral("name")) == name) {
            return entry;
        }
    }
    return {};
}

QString kmlDataText(const QDomElement& owner, const QString& name)
{
    const QDomElement data = kmlDataElement(owner, name);
    return data.isNull() ? QString() : kmlChild(data, QStringLiteral("value")).text().trimmed();
}

QString kmlDataTextAny(const QDomElement& owner, std::initializer_list<const char*> names)
{
    for (const char* name : names) {
        const QString val = kmlDataText(owner, QString::fromLatin1(name));
        if (!val.isEmpty()) {
            return val;
        }
    }
    return {};
}

void writeKmlData(QXmlStreamWriter& writer, const QString& name, const QString& value)
{
    writer.writeStartElement(QStringLiteral("Data"));
    writer.writeAttribute(QStringLiteral("name"), name);
    writer.writeTextElement(QStringLiteral("value"), value);
    writer.writeEndElement();
}

bool isRelativeKmlAltitude(MAV_FRAME frame)
{
    return frame == MAV_FRAME_GLOBAL_RELATIVE_ALT || frame == MAV_FRAME_GLOBAL_RELATIVE_ALT_INT ||
           frame == MAV_FRAME_GLOBAL_TERRAIN_ALT || frame == MAV_FRAME_GLOBAL_TERRAIN_ALT_INT;
}

bool hasXmlDtd(const QByteArray& bytes)
{
    QXmlStreamReader reader(bytes);
    while (!reader.atEnd()) {
        if (reader.readNext() == QXmlStreamReader::DTD) {
            return true;
        }
    }
    return false;
}

QJsonObject buildPlanObject(MAV_AUTOPILOT firmwareType,
                            MAV_TYPE vehicleType,
                            const QJsonArray& home,
                            const QJsonArray& items)
{
    QJsonObject plan;
    JsonParsing::saveQGCJsonFileHeader(plan, PlanMasterController::kPlanFileType, PlanMasterController::kPlanFileVersion);
    plan[PlanMasterController::kJsonMissionObjectKey] = QJsonObject{
        {QStringLiteral("plannedHomePosition"), home},
        {QStringLiteral("firmwareType"), static_cast<int>(firmwareType)},
        {QStringLiteral("vehicleType"), static_cast<int>(vehicleType)},
        {QStringLiteral("version"), 2},
        {QStringLiteral("items"), items},
    };
    plan[PlanMasterController::kJsonGeoFenceObjectKey] = QJsonObject{};
    plan[PlanMasterController::kJsonRallyPointsObjectKey] = QJsonObject{
        {JsonParsing::jsonVersionKey, 2},
        {QStringLiteral("points"), QJsonArray{}},
    };
    return plan;
}

void writeKmlPoint(QXmlStreamWriter& writer, const MissionItem& item)
{
    const QGeoCoordinate coordinate = item.coordinate();
    QString coordinates = QStringLiteral("%1,%2").arg(QString::number(coordinate.longitude(), 'g', 17),
                                                      QString::number(coordinate.latitude(), 'g', 17));
    if (std::isfinite(coordinate.altitude())) {
        coordinates += QLatin1Char(',') + QString::number(coordinate.altitude(), 'g', 17);
    }

    writer.writeStartElement(QStringLiteral("Point"));
    writer.writeTextElement(QStringLiteral("altitudeMode"),
                            isRelativeKmlAltitude(item.frame()) ? QStringLiteral("relativeToGround")
                                                                : QStringLiteral("absolute"));
    writer.writeTextElement(QStringLiteral("coordinates"), coordinates);
    writer.writeEndElement();
}

} // namespace

bool KmlMissionConverter::readPlanFromBytes(const QByteArray& rawBytes,
                                            MAV_AUTOPILOT firmwareType,
                                            MAV_TYPE vehicleType,
                                            double defaultAltitudeMeters,
                                            QJsonDocument& jsonDoc,
                                            QString& errorString)
{
    if (rawBytes.size() > kMaxKmlBytes) {
        errorString = trKml("KML file exceeds the 20 MiB size limit.");
        return false;
    }

    QByteArray bytes = rawBytes.trimmed();
    if (bytes.startsWith("\xEF\xBB\xBF")) {
        bytes.remove(0, 3);
    }
    if (bytes.isEmpty()) {
        errorString = trKml("The KML file is empty.");
        return false;
    }
    if (hasXmlDtd(bytes)) {
        errorString = trKml("KML files with DTD declarations are not allowed.");
        return false;
    }

    QDomDocument kml;
    const auto parseResult = kml.setContent(bytes, QDomDocument::ParseOption::UseNamespaceProcessing);
    if (!parseResult) {
        errorString = trKml("Invalid KML on line %1: %2").arg(parseResult.errorLine).arg(parseResult.errorMessage);
        return false;
    }

    const QDomElement root = kml.documentElement();
    const QString ns = root.namespaceURI();
    if (root.localName() != QStringLiteral("kml") || (!ns.isEmpty() && ns != QLatin1String(kKmlNamespace))) {
        errorString = trKml("The file does not contain a KML document.");
        return false;
    }

    const QDomElement document = kmlChild(root, QStringLiteral("Document"));
    const QString planDataName = QString::fromLatin1(kPlanDataName);
    if (!document.isNull() && !kmlDataElement(document, planDataName).isNull()) {
        QJsonParseError jsonError;
        const QJsonDocument embedded = QJsonDocument::fromJson(kmlDataText(document, planDataName).toUtf8(), &jsonError);
        if (!embedded.isObject()) {
            errorString = trKml("Invalid SmartGCS plan data in KML: %1").arg(jsonError.errorString());
            return false;
        }
        jsonDoc = embedded;
        return true;
    }

    // Prefer <Point> placemarks when present so KML files carrying both waypoint markers
    // and a visual Flight Path <LineString> do not duplicate waypoints.
    const QDomNodeList placemarks = root.elementsByTagNameNS(ns, QStringLiteral("Placemark"));
    const QString shapeName = root.elementsByTagNameNS(ns, QStringLiteral("Point")).isEmpty()
        ? QStringLiteral("LineString")
        : QStringLiteral("Point");
    const bool relativeToHome = !document.isNull()
        && kmlDataText(document, QStringLiteral("height_mode")) == QStringLiteral("relativeToStartPoint");

    static const QRegularExpression whitespace(QStringLiteral("\\s+"));
    QJsonArray items;
    QJsonArray home;

    for (int i = 0; i < placemarks.size(); ++i) {
        const QDomElement placemark = placemarks.at(i).toElement();
        const QString commandText = kmlDataTextAny(placemark, {"command", "cmd", "mav_cmd"});
        bool commandOk = false;
        const auto command = commandText.isEmpty()
            ? MAV_CMD_NAV_WAYPOINT
            : static_cast<MAV_CMD>(commandText.toUShort(&commandOk));
        if (!commandText.isEmpty() && !commandOk) {
            errorString = trKml("KML item %1 has an invalid mission command.").arg(i + 1);
            return false;
        }

        const QString param1Text = kmlDataText(placemark, QStringLiteral("hover_time"));
        bool param1Ok = false;
        const double param1 = param1Text.isEmpty() ? 0.0 : param1Text.toDouble(&param1Ok);
        if (!param1Text.isEmpty() && (!param1Ok || !std::isfinite(param1))) {
            errorString = trKml("KML item %1 has an invalid hover time parameter.").arg(i + 1);
            return false;
        }

        if (command == MAV_CMD_DO_CHANGE_SPEED) {
            if (items.size() >= kMaxMissionItems) {
                errorString = trKml("KML route exceeds the maximum item limit (%1).").arg(kMaxMissionItems);
                return false;
            }
            const QString speedText = kmlDataTextAny(placemark, {"param2", "speed"});
            bool speedOk = false;
            const double speed = speedText.toDouble(&speedOk);
            if (speedText.isEmpty() || !speedOk || !std::isfinite(speed) || (speed < 0.0 && speed != -1.0 && speed != -2.0)) {
                errorString = trKml("KML item %1 is missing a valid speed. Re-export the route from its original Plan file.").arg(i + 1);
                return false;
            }
            MissionItem item(static_cast<int>(items.size()) + 1, command, MAV_FRAME_MISSION,
                             param1Ok ? param1 : SPEED_TYPE_GROUNDSPEED, speed, -1.0, 0.0, 0.0, 0.0, 0.0, true, false);
            QJsonObject saved;
            item.save(saved);
            items.append(saved);
            continue;
        }

        if (command == MAV_CMD_NAV_RETURN_TO_LAUNCH) {
            if (items.size() >= kMaxMissionItems) {
                errorString = trKml("KML route exceeds the maximum item limit (%1).").arg(kMaxMissionItems);
                return false;
            }
            MissionItem item(static_cast<int>(items.size()) + 1, command, MAV_FRAME_MISSION,
                             0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, false);
            QJsonObject saved;
            item.save(saved);
            items.append(saved);
            continue;
        }

        const QString yawText = kmlDataText(placemark, QStringLiteral("param4"));
        bool yawOk = false;
        const double yaw = yawText.isEmpty() ? qQNaN() : yawText.toDouble(&yawOk);
        if (!yawText.isEmpty() && (!yawOk || !std::isfinite(yaw))) {
            errorString = trKml("KML item %1 has an invalid heading.").arg(i + 1);
            return false;
        }

        const QDomNodeList shapes = placemark.elementsByTagNameNS(ns, shapeName);
        for (int j = 0; j < shapes.size(); ++j) {
            const QDomElement shape = shapes.at(j).toElement();
            const QString mode = kmlChild(shape, QStringLiteral("altitudeMode")).text().trimmed();
            const MAV_FRAME frame = mode == QStringLiteral("absolute")
                ? MAV_FRAME_GLOBAL
                : (mode == QStringLiteral("relativeToGround") && !relativeToHome
                       ? MAV_FRAME_GLOBAL_TERRAIN_ALT
                       : MAV_FRAME_GLOBAL_RELATIVE_ALT);

            const QStringList points = kmlChild(shape, QStringLiteral("coordinates")).text().split(whitespace, Qt::SkipEmptyParts);
            if (points.isEmpty() || (shapeName == QStringLiteral("Point") && points.size() != 1)) {
                errorString = trKml("KML item %1 has invalid coordinates.").arg(i + 1);
                return false;
            }

            for (const QString& point : points) {
                if (items.size() >= kMaxMissionItems) {
                    errorString = trKml("KML route exceeds the maximum item limit (%1).").arg(kMaxMissionItems);
                    return false;
                }
                const QStringList parts = point.split(QLatin1Char(','));
                bool lonOk = false;
                bool latOk = false;
                bool altOk = parts.size() == 2;
                const double lon = parts.value(0).toDouble(&lonOk);
                const double lat = parts.value(1).toDouble(&latOk);
                const double alt = parts.size() == 2 ? defaultAltitudeMeters : parts.value(2).toDouble(&altOk);
                if (parts.size() > 3 || !lonOk || !latOk || !altOk || !std::isfinite(alt) || !QGeoCoordinate(lat, lon).isValid()) {
                    errorString = trKml("KML item %1 has invalid coordinates.").arg(i + 1);
                    return false;
                }
                if (home.isEmpty()) {
                    home = QJsonArray{lat, lon, frame == MAV_FRAME_GLOBAL ? alt : 0.0};
                }
                MissionItem item(static_cast<int>(items.size()) + 1, command, frame,
                                 param1, 0.0, 0.0, yaw, lat, lon, alt, true, false);
                QJsonObject saved;
                item.save(saved);
                items.append(saved);
            }
        }
    }

    if (home.isEmpty()) {
        errorString = trKml("The KML file does not contain any route points.");
        return false;
    }

    jsonDoc.setObject(buildPlanObject(firmwareType, vehicleType, home, items));
    return true;
}

bool KmlMissionConverter::writePlanToFile(const QString& filename,
                                          const QJsonDocument& planJson,
                                          Vehicle* vehicle,
                                          const QList<MissionItem*>& items,
                                          QString& errorString)
{
    if (filename.isEmpty()) {
        errorString = trKml("Output filename is empty.");
        return false;
    }

    QSaveFile file(filename);
    if (!file.open(QIODevice::WriteOnly)) {
        errorString = file.errorString();
        return false;
    }

    QXmlStreamWriter writer(&file);
    writer.setAutoFormatting(true);
    writer.writeStartDocument();
    writer.writeStartElement(QStringLiteral("kml"));
    writer.writeDefaultNamespace(QLatin1String(kKmlNamespace));
    writer.writeStartElement(QStringLiteral("Document"));
    writer.writeStartElement(QStringLiteral("ExtendedData"));
    writeKmlData(writer, QString::fromLatin1(kPlanDataName), QString::fromUtf8(planJson.toJson(QJsonDocument::Compact)));
    writeKmlData(writer, QStringLiteral("height_mode"), QStringLiteral("relativeToStartPoint"));
    writer.writeEndElement(); // ExtendedData

    for (const MissionItem* item : items) {
        if (!item || item->sequenceNumber() == 0) {
            continue;
        }
        const MissionCommandUIInfo* info = MissionCommandTree::instance()->getUIInfo(
            vehicle, QGCMAVLink::VehicleClassGeneric, item->command());
        const bool hasPoint = info && info->specifiesCoordinate() && item->coordinate().isValid();

        writer.writeStartElement(QStringLiteral("Placemark"));
        writer.writeTextElement(QStringLiteral("name"), QString::number(item->sequenceNumber()));
        writer.writeStartElement(QStringLiteral("ExtendedData"));
        writeKmlData(writer, QStringLiteral("command"), QString::number(static_cast<int>(item->command())));
        if (item->command() == MAV_CMD_DO_CHANGE_SPEED) {
            writeKmlData(writer, QStringLiteral("param2"), QString::number(item->param2(), 'g', 17));
        } else if (hasPoint && std::isfinite(item->param1())) {
            writeKmlData(writer, QStringLiteral("hover_time"), QString::number(item->param1(), 'g', 17));
        }
        if (item->command() == MAV_CMD_NAV_WAYPOINT && std::isfinite(item->param4())) {
            writeKmlData(writer, QStringLiteral("param4"), QString::number(item->param4(), 'g', 17));
        }
        writer.writeEndElement(); // ExtendedData
        if (hasPoint) {
            writeKmlPoint(writer, *item);
        }
        writer.writeEndElement(); // Placemark
    }

    writer.writeEndElement(); // Document
    writer.writeEndElement(); // kml
    writer.writeEndDocument();

    if (writer.hasError() || !file.commit()) {
        errorString = file.errorString();
        return false;
    }
    return true;
}
