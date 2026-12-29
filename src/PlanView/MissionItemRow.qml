import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// One row of the mission item list
Rectangle {
    id: root

    required property var object    ///< VisualMissionItem

    signal clicked

    readonly property bool _routeColumns: root.width >= ScreenTools.defaultFontPixelWidth * 31 && !ScreenTools.isMobile
    readonly property bool _hasLeg: object.sequenceNumber > 0 && object.specifiesCoordinate && !object.isStandaloneCoordinate && object.distance > 0 && !isNaN(object.azimuth)
    readonly property bool _ready:      object.readyForSaveState === VisualMissionItem.ReadyForSave
    readonly property bool _current:    object.isCurrentItem
    readonly property real _badgeSize:  ScreenTools.defaultFontPixelHeight * 1.5

    objectName:     "planPanel_missionRow_" + object.sequenceNumber
    implicitHeight: Math.max(ScreenTools.defaultFontPixelHeight * 2.2, ScreenTools.isMobile ? ScreenTools.minTouchPixels : 0)
    radius:         ScreenTools.defaultBorderRadius
    color:          _current ? qgcPal.accentSubtle : (rowMouse.containsMouse ? qgcPal.windowCard : "transparent")
    border.width:   1
    border.color:   _current ? qgcPal.accent : "transparent"
    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

    QGCPalette { id: qgcPal }

    RowLayout {
        anchors.fill:       parent
        anchors.leftMargin: ScreenTools.defaultFontPixelWidth * 0.65
        anchors.rightMargin: ScreenTools.defaultFontPixelWidth * 0.65
        spacing:            ScreenTools.defaultFontPixelWidth * 0.5

        Rectangle {
            objectName:             "planPanel_missionRowIndex_" + root.object.sequenceNumber
            Layout.preferredWidth:  root._badgeSize
            Layout.preferredHeight: root._badgeSize
            radius:                 width / 2
            color:                  root._current ? qgcPal.accent : "transparent"
            border.width:           2
            border.color:           root._ready ? (root._current ? qgcPal.accent : qgcPal.textPrimary) : qgcPal.warningText

            property string text: root._ready ? (root.object.homePosition ? "H" : String(root.object.sequenceNumber)) : "?"

            QGCLabel {
                anchors.centerIn:   parent
                text:               parent.text
                font.pointSize:     ScreenTools.smallFontPointSize
                font.bold:          true
                color:              root._current ? qgcPal.accentText : (root._ready ? qgcPal.textPrimary : qgcPal.warningText)
            }
        }

        QGCLabel {
            Layout.fillWidth:   true
            text:               root.object.commandName
            elide:              Text.ElideRight
        }

        QGCLabel {
            visible: root._routeColumns
            Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 4.2
            text: root._hasLeg ? Math.round(root.object.azimuth) % 360 + "°" : "–"
            color: qgcPal.textSecondary
            horizontalAlignment: Text.AlignRight
            font.pointSize: ScreenTools.smallFontPointSize
        }

        QGCLabel {
            visible: root._routeColumns
            Layout.preferredWidth: ScreenTools.defaultFontPixelWidth * 5.8
            text: root._hasLeg ? QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnitsString(root.object.distance) : "–"
            color: qgcPal.textSecondary
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            font.pointSize: ScreenTools.smallFontPointSize
        }

        QGCLabel {
            objectName:         "planPanel_missionRowMeta"
            text:               root._meta()
            color:              root._ready ? qgcPal.textSecondary : qgcPal.warningText
            font.pointSize:     ScreenTools.smallFontPointSize
            Layout.preferredWidth: root._routeColumns ? ScreenTools.defaultFontPixelWidth * 5.8 : implicitWidth
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            visible:            text !== "" || root._routeColumns
        }
    }

    function _meta() {
        if (!_ready) {
            return qsTr("Incomplete")
        }
        if (object.isSimpleItem && object.specifiesAltitude) {
            return object.altitude.valueString + " " + object.altitude.units
        }
        return ""
    }

    MouseArea {
        id:             rowMouse
        anchors.fill:   parent
        hoverEnabled:   !ScreenTools.isMobile
        onClicked:      root.clicked()
    }
}
