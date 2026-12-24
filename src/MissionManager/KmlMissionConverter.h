#pragma once

#include <QtCore/QByteArray>
#include <QtCore/QJsonDocument>
#include <QtCore/QList>
#include <QtCore/QString>

#include "QGCMAVLink.h"

class MissionItem;
class Vehicle;

/// Converts between KML route files (both lossless SmartGCS/QGC embedded-plan KML
/// and plain Point/LineString Placemark KML) and native QGC Plan JSON documents.
namespace KmlMissionConverter {

inline constexpr const char* kKmlNamespace = "http://www.opengis.net/kml/2.2";
inline constexpr const char* kPlanDataName = "qgc_plan";

/// Parses KML bytes into a native QGC Plan JSON document.
/// - Restores embedded `qgc_plan` ExtendedData losslessly when present.
/// - Otherwise converts `<Point>` placemarks (preferred) or `<LineString>` placemarks
///   into a Plan JSON object with mission items and plannedHomePosition.
/// - Accepts `command`/`cmd`/`mav_cmd`, `hover_time`, `param2`/`speed`, `param4` ExtendedData.
bool readPlanFromBytes(const QByteArray& bytes,
                       MAV_AUTOPILOT firmwareType,
                       MAV_TYPE vehicleType,
                       double defaultAltitudeMeters,
                       QJsonDocument& jsonDoc,
                       QString& errorString);

/// Writes a lossless, interoperable point-based KML route file atomically via QSaveFile.
/// Embeds `qgc_plan` in Document ExtendedData and writes one `<Placemark><Point>` per
/// mission item (without a duplicate Flight Path LineString).
bool writePlanToFile(const QString& filename,
                     const QJsonDocument& planJson,
                     Vehicle* vehicle,
                     const QList<MissionItem*>& items,
                     QString& errorString);

} // namespace KmlMissionConverter
