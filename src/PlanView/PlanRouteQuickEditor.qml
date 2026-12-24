import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtPositioning

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id: root

    required property var missionController
    property int shapeSides: 0
    property bool canInsert: false
    property real maxHeight: 500
    property bool coordinateMode: false

    signal closeRequested()
    signal addRequested(var coordinates, real altitude)

    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    readonly property var _defaultAltitude: QGroundControl.settingsManager.appSettings.defaultMissionItemAltitude
    readonly property var _selectedItem: missionController.currentPlanViewItem
    readonly property var _base: _selectedItem && _selectedItem.specifiesCoordinate && _selectedItem.coordinate.isValid
                                 ? _selectedItem.coordinate : missionController.plannedHomePosition
    readonly property bool _shapeMode: shapeSides >= 3
    readonly property bool _altitudeValid: altitudeField.text.length > 0 && _defaultAltitude.validate(altitudeField.text, false) === ""
    readonly property bool _inputValid: _shapeMode ? distanceField.acceptableInput && headingField.acceptableInput && _base.isValid
        : coordinateMode ? latitudeField.acceptableInput && longitudeField.acceptableInput
        : distanceField.acceptableInput && headingField.acceptableInput && _base.isValid

    function _coordinates() {
        const result = []
        if (_shapeMode) {
            const radius = Number(distanceField.text) / (2 * Math.sin(Math.PI / shapeSides))
            const center = _base
            const direction = clockwise.checked ? 1 : -1
            const heading = Number(headingField.text)
            for (let i = 0; i < shapeSides; i++) {
                const bearing = (heading + direction * i * 360 / shapeSides + 360) % 360
                result.push(center.atDistanceAndAzimuth(radius, bearing))
            }
            if (closedLoop.checked) {
                result.push(result[0])
            }
        } else if (coordinateMode) {
            result.push(QtPositioning.coordinate(Number(latitudeField.text), Number(longitudeField.text)))
        } else {
            result.push(_base.atDistanceAndAzimuth(Number(distanceField.text), Number(headingField.text)))
        }
        return result
    }

    objectName: "smartPlanQuickEditor"
    height: Math.min(maxHeight, form.implicitHeight + _unit)
    radius: ScreenTools.cardBorderRadius
    color: qgcPal.windowTransparent
    border.color: qgcPal.borderSubtle

    QGCPalette { id: qgcPal }
    DeadMouseArea { anchors.fill: parent }

    Flickable {
        anchors.fill: parent
        anchors.margins: _unit * 0.5
        contentWidth: width
        contentHeight: form.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        ColumnLayout {
            id: form
            width: parent.width
            spacing: _unit * 0.4

            Item {
                Layout.fillWidth: true
                implicitHeight: quickHeader.implicitHeight

                RowLayout {
                    id: quickHeader
                    anchors.fill: parent
                    QGCLabel {
                        Layout.fillWidth: true
                        text: root._shapeMode ? qsTr("Route pattern") : qsTr("Quick point")
                        font.bold: true
                    }
                    QGCButton {
                        objectName: "smartPlanQuickClose"
                        small: true
                        text: "×"
                        pointSize: ScreenTools.mediumFontPointSize
                        Layout.preferredWidth: _unit * 1.9
                        onClicked: root.closeRequested()
                    }
                }

                MouseArea {
                    id: quickDrag
                    anchors.fill: parent
                    anchors.rightMargin: _unit * 2.2
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real _sx: 0; property real _sy: 0; property real _ox: 0; property real _oy: 0
                    onPressed: (mouse) => {
                        const pt = mapToItem(root.parent, mouse.x, mouse.y)
                        _sx = pt.x; _sy = pt.y; _ox = root.x; _oy = root.y
                        root.anchors.left = undefined
                        root.anchors.bottom = undefined
                    }
                    onPositionChanged: (mouse) => {
                        if (!pressed) return
                        const pt = mapToItem(root.parent, mouse.x, mouse.y)
                        root.x = Math.max(0, Math.min(root.parent.width - root.width, _ox + pt.x - _sx))
                        root.y = Math.max(0, Math.min(root.parent.height - root.height, _oy + pt.y - _sy))
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !root._shapeMode
                QGCButton {
                    small: true
                    Layout.fillWidth: true
                    text: qsTr("Bearing / distance")
                    backgroundColor: !root.coordinateMode ? qgcPal.accentSubtle : qgcPal.windowCard
                    onClicked: root.coordinateMode = false
                }
                QGCButton {
                    small: true
                    Layout.fillWidth: true
                    text: qsTr("Coordinates")
                    backgroundColor: root.coordinateMode ? qgcPal.accentSubtle : qgcPal.windowCard
                    onClicked: {
                        root.coordinateMode = true
                        latitudeField.text = root._base.isValid ? root._base.latitude.toFixed(7) : ""
                        longitudeField.text = root._base.isValid ? root._base.longitude.toFixed(7) : ""
                    }
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: qgcPal.textSecondary
                text: root._shapeMode ? qsTr("Center: %1 · %2 vertices").arg(root._selectedItem && root._selectedItem.sequenceNumber > 0 && root._selectedItem.specifiesCoordinate
                                                                        ? root._selectedItem.sequenceNumber : qsTr("Home")).arg(root.shapeSides)
                      : root.coordinateMode ? qsTr("WGS84 latitude and longitude")
                      : qsTr("Reference: %1").arg(root._selectedItem && root._selectedItem.sequenceNumber > 0 && root._selectedItem.specifiesCoordinate
                                                     ? root._selectedItem.sequenceNumber : qsTr("Home"))
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: _unit * 0.3
                columnSpacing: ScreenTools.defaultFontPixelWidth

                QGCLabel { visible: root._shapeMode || !root.coordinateMode; text: qsTr("Bearing (°)"); color: qgcPal.textSecondary }
                QGCTextField {
                    id: headingField
                    objectName: "smartPlanHeading"
                    visible: root._shapeMode || !root.coordinateMode
                    Layout.fillWidth: true
                    text: "0"
                    numericValuesOnly: true
                    validator: DoubleValidator { bottom: 0; top: 360; decimals: 2; locale: "C" }
                }
                QGCLabel { visible: root._shapeMode || !root.coordinateMode; text: root._shapeMode ? qsTr("Side length (m)") : qsTr("Distance (m)"); color: qgcPal.textSecondary }
                QGCTextField {
                    id: distanceField
                    objectName: "smartPlanDistance"
                    visible: root._shapeMode || !root.coordinateMode
                    Layout.fillWidth: true
                    text: "200"
                    numericValuesOnly: true
                    validator: DoubleValidator { bottom: 1; top: 100000; decimals: 2; locale: "C" }
                }
                QGCLabel { visible: !root._shapeMode && root.coordinateMode; text: qsTr("Latitude"); color: qgcPal.textSecondary }
                QGCTextField {
                    id: latitudeField
                    objectName: "smartPlanLatitude"
                    visible: !root._shapeMode && root.coordinateMode
                    Layout.fillWidth: true
                    numericValuesOnly: true
                    validator: DoubleValidator { bottom: -90; top: 90; decimals: 8; locale: "C" }
                }
                QGCLabel { visible: !root._shapeMode && root.coordinateMode; text: qsTr("Longitude"); color: qgcPal.textSecondary }
                QGCTextField {
                    id: longitudeField
                    objectName: "smartPlanLongitude"
                    visible: !root._shapeMode && root.coordinateMode
                    Layout.fillWidth: true
                    numericValuesOnly: true
                    validator: DoubleValidator { bottom: -180; top: 180; decimals: 8; locale: "C" }
                }
                QGCLabel { text: qsTr("Altitude"); color: qgcPal.textSecondary }
                QGCTextField {
                    id: altitudeField
                    objectName: "smartPlanAltitude"
                    Layout.fillWidth: true
                    text: root._defaultAltitude.valueString
                    numericValuesOnly: true
                    showUnits: true
                    unitsLabel: root._defaultAltitude.units
                }
            }
            QGCLabel {
                Layout.fillWidth: true
                text: QGroundControl.altitudeFrameExtraUnits(root.missionController.globalAltitudeFrame)
                font.pointSize: ScreenTools.smallFontPointSize
                color: qgcPal.textSecondary
                elide: Text.ElideRight
            }
            RowLayout {
                visible: root._shapeMode
                Layout.fillWidth: true
                QGCCheckBox { id: clockwise; text: qsTr("Clockwise"); checked: true }
                QGCCheckBox { id: closedLoop; text: qsTr("Close loop"); checked: true }
            }
            QGCButton {
                objectName: "smartPlanQuickAdd"
                Layout.fillWidth: true
                primary: true
                text: root._shapeMode ? qsTr("Add route") : qsTr("Add waypoint")
                enabled: root.canInsert && root._inputValid && root._altitudeValid
                onClicked: root.addRequested(root._coordinates(), Number.fromLocaleString(Qt.locale(), altitudeField.text))
            }
        }
    }
}
