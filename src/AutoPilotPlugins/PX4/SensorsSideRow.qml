import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

import "PX4SensorsOrientation.js" as Orientation

/// One side of an orientation calibration in the list beside the stage: a small picture of the vehicle on it, its name, and
/// where the calibration is with it.
Rectangle {
    id: control

    required property string side

    /// SensorsComponentController.SideCalState
    property int    calState:           0
    property bool   suggested:          false
    property bool   card:               false

    readonly property bool _done:   calState === 3
    readonly property bool _active: calState === 2

    Layout.fillWidth:   true
    implicitHeight:     rowLayout.implicitHeight + ScreenTools.defaultFontPixelHeight * 1.1
    radius:             ScreenTools.cardBorderRadius
    color:              _done ? Qt.tint(qgcPal.windowCard, Qt.alpha(qgcPal.colorGreen, 0.14)) :
                                _active ? qgcPal.accentSubtle :
                                suggested ? Qt.tint(qgcPal.windowCard, Qt.alpha(qgcPal.brandAccent, 0.08)) :
                                qgcPal.windowCard
    border.width:       (_done || _active || suggested) ? 2 : 1
    border.color:       _done ? qgcPal.colorGreen : (_active || suggested) ? qgcPal.brandAccent : qgcPal.borderSubtle

    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

    QGCPalette { id: qgcPal }

    ColumnLayout {
        id:                 rowLayout
        anchors.fill:       parent
        anchors.margins:    ScreenTools.defaultFontPixelWidth * 1.1
        spacing:            ScreenTools.defaultFontPixelHeight * 0.55

        RowLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelWidth * 0.6

            QGCLabel {
                Layout.fillWidth:   true
                text:               Orientation.sideName(control.side)
                font.pointSize:     ScreenTools.mediumFontPointSize
                font.bold:          true
                elide:              Text.ElideRight
            }

            Rectangle {
                implicitWidth:  statusPillLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.1
                implicitHeight: statusPillLabel.implicitHeight + 6
                radius:         height / 2
                color:          control._done ? Qt.rgba(qgcPal.successText.r, qgcPal.successText.g, qgcPal.successText.b, 0.16) :
                                (control._active || control.suggested) ? qgcPal.accentSubtle : qgcPal.windowInset
                border.width:   1
                border.color:   control._done ? qgcPal.successText :
                                (control._active || control.suggested) ? qgcPal.brandAccent : qgcPal.borderSubtle

                QGCLabel {
                    id:                 statusPillLabel
                    anchors.centerIn:   parent
                    text:               control._done ? (qsTr("Done") + " ✓") :
                                        control._active ? qsTr("Detected") :
                                        control.suggested ? qsTr("Suggested") : qsTr("Waiting")
                    font.pointSize:     ScreenTools.smallFontPointSize
                    font.bold:          control._done || control._active || control.suggested
                    color:              control._done ? qgcPal.successText :
                                        (control._active || control.suggested) ? qgcPal.brandAccent : qgcPal.textSecondary
                }
            }
        }

        // Large inset stage well for unmistakable silhouette clarity from workbench distance
        Rectangle {
            Layout.fillWidth:       true
            Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * (control.card ? 9.8 : 4.2)
            radius:                 ScreenTools.defaultBorderRadius * 1.5
            color:                  qgcPal.windowInset
            border.width:           1
            border.color:           qgcPal.borderSubtle

            Image {
                anchors.fill:       parent
                anchors.margins:    ScreenTools.defaultFontPixelWidth * 0.8
                source:             Orientation.imageSource(control.side, false)
                fillMode:           Image.PreserveAspectFit
                smooth:             true
                mipmap:             true
                opacity:            control._done ? 0.52 : 1.0
            }
        }
    }
}
