import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// Sleek amber-accented floating simulation control capsule.
/// Appears only while SmartGCS Simulation Mode is active so normal flight chrome stays clean.
Item {
    id: root
    objectName: "smartSimControlPill"

    property var simManager: typeof simulationManager !== "undefined" ? simulationManager : null
    property var planController: null
    property bool inPlanView: false
    signal switchToFlyRequested()

    readonly property bool _active: simManager !== null && simManager.active
    readonly property bool _running: simManager !== null && simManager.running
    readonly property bool _paused: simManager !== null && simManager.paused
    readonly property string _phase: simManager ? simManager.phase : "off"
    readonly property double _timeScale: simManager ? simManager.timeScale : 1.0
    readonly property string _statusText: simManager ? simManager.statusText : ""
    readonly property string _lastError: simManager ? simManager.lastError : ""

    readonly property color _amber: qgcPal.warningText

    visible: opacity > 0.01
    opacity: _active ? 1.0 : 0.0
    scale: _active ? 1.0 : 0.96
    implicitWidth: Math.max(pillCard.implicitWidth, errChip.visible ? errChip.implicitWidth : 0)
    implicitHeight: pillCard.implicitHeight + (errChip.visible ? errChip.implicitHeight + 6 : 0)
    width: implicitWidth
    height: implicitHeight

    Behavior on opacity { NumberAnimation { duration: root._active ? ScreenTools.motionDuration : ScreenTools.motionDurationExit; easing.type: root._active ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit } }
    Behavior on scale { NumberAnimation { duration: root._active ? ScreenTools.motionDuration : ScreenTools.motionDurationExit; easing.type: root._active ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit } }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    Timer {
        id: errClearTimer
        interval: 4500
        onTriggered: if (root.simManager) root.simManager.clearError()
    }

    on_LastErrorChanged: {
        if (_lastError.length > 0) errClearTimer.restart()
    }

    component PillActionBtn: Rectangle {
        property string label: ""
        property bool accent: false
        property bool danger: false
        signal clicked()

        implicitWidth: lbl.implicitWidth + 14
        implicitHeight: 24
        radius: 12
        color: danger
               ? (m.containsMouse ? Qt.rgba(qgcPal.colorRed.r, qgcPal.colorRed.g, qgcPal.colorRed.b, 0.28) : Qt.rgba(qgcPal.colorRed.r, qgcPal.colorRed.g, qgcPal.colorRed.b, 0.14))
               : (accent
                  ? (m.containsMouse ? Qt.lighter(root._amber, 1.12) : root._amber)
                  : (m.containsMouse ? qgcPal.accentSubtle : Qt.rgba(qgcPal.windowCard.r, qgcPal.windowCard.g, qgcPal.windowCard.b, 0.85)))
        border.width: accent ? 0 : 1
        border.color: danger ? Qt.rgba(qgcPal.colorRed.r, qgcPal.colorRed.g, qgcPal.colorRed.b, 0.55) : qgcPal.borderSubtle
        scale: m.pressed ? 0.95 : 1.0
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

        QGCLabel {
            id: lbl
            anchors.centerIn: parent
            text: parent.label
            font.pointSize: ScreenTools.smallFontPointSize
            font.bold: parent.accent
            color: parent.accent ? "#0B111B" : (parent.danger ? qgcPal.errorText : qgcPal.textPrimary)
        }

        MouseArea {
            id: m
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    // Main floating glass pill
    Rectangle {
        id: pillCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        implicitWidth: pillRow.implicitWidth + 18
        implicitHeight: Math.max(34, Math.round(ScreenTools.defaultFontPixelHeight * 2.05))
        radius: height / 2
        color: qgcPal.windowTransparent
        border.width: 1
        border.color: Qt.rgba(root._amber.r, root._amber.g, root._amber.b, 0.6)

        DeadMouseArea { anchors.fill: parent }

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8

            // Pulsing amber SIM badge
            RowLayout {
                spacing: 5
                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: root._amber
                    SequentialAnimation on opacity {
                        running: root.visible && root._active && root._running && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                    }
                }
                QGCLabel {
                    text: qsTr("SIM")
                    font.pointSize: ScreenTools.smallFontPointSize
                    font.bold: true
                    color: root._amber
                }
            }

            QGCLabel {
                text: root._statusText
                font.pointSize: ScreenTools.smallFontPointSize
                color: qgcPal.textPrimary
                Layout.maximumWidth: ScreenTools.defaultFontPixelWidth * 26
                elide: Text.ElideRight
            }

            // Hairline divider
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                color: qgcPal.borderSubtle
            }

            // Segmented speedup control (1x | 2x | 5x | 10x)
            Rectangle {
                implicitWidth: spdRow.implicitWidth + 4
                implicitHeight: 24
                radius: 12
                color: Qt.rgba(qgcPal.windowInset.r, qgcPal.windowInset.g, qgcPal.windowInset.b, 0.72)
                border.width: 1
                border.color: qgcPal.borderSubtle

                RowLayout {
                    id: spdRow
                    anchors.centerIn: parent
                    spacing: 1
                    Repeater {
                        model: [1, 2, 5, 10]
                        delegate: Rectangle {
                            required property int modelData
                            readonly property bool selected: Math.abs(root._timeScale - modelData) < 0.2
                            implicitWidth: spdLbl.implicitWidth + 10
                            implicitHeight: 20
                            radius: 10
                            color: selected ? root._amber : (spdMouse.containsMouse ? qgcPal.accentSubtle : "transparent")
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

                            QGCLabel {
                                id: spdLbl
                                anchors.centerIn: parent
                                text: modelData + "x"
                                font.pointSize: ScreenTools.smallFontPointSize
                                font.bold: selected
                                color: selected ? "#0B111B" : qgcPal.textSecondary
                            }
                            MouseArea {
                                id: spdMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.simManager) root.simManager.setTimeScale(modelData)
                            }
                        }
                    }
                }
            }

            // Primary Start / Pause / Resume action
            PillActionBtn {
                objectName: "smartSimPrimaryAction"
                accent: !root._running
                label: (root._running && !root._paused)
                       ? qsTr("暂停")
                       : (root._paused ? qsTr("继续") : qsTr("仿真起飞"))
                onClicked: {
                    if (!root.simManager) return
                    if (root._running || root._paused) {
                        root.simManager.pauseOrResume()
                    } else {
                        const ok = root.simManager.startMission(root.planController)
                        if (ok && root.inPlanView) {
                            root.switchToFlyRequested()
                        }
                    }
                }
            }

            PillActionBtn {
                objectName: "smartSimRtlButton"
                visible: root._running || root._paused || (root.simManager !== null && root.simManager.relAltM > 0.5)
                label: qsTr("返航")
                onClicked: if (root.simManager) root.simManager.returnToLaunch()
            }

            PillActionBtn {
                objectName: "smartSimResetButton"
                visible: root._running || root._paused || root._phase === "complete" || (root.simManager !== null && root.simManager.relAltM > 0.5)
                label: qsTr("复位")
                onClicked: if (root.simManager) root.simManager.resetToHome()
            }

            PillActionBtn {
                objectName: "smartSimExitButton"
                danger: true
                label: qsTr("退出")
                onClicked: if (root.simManager) root.simManager.stopSimulation()
            }
        }
    }

    // Quiet transient error pill below main control pill
    Rectangle {
        id: errChip
        visible: root._lastError.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: pillCard.bottom
        anchors.topMargin: 6
        implicitWidth: errLbl.implicitWidth + 20
        implicitHeight: Math.max(26, errLbl.implicitHeight + 8)
        radius: height / 2
        color: qgcPal.windowCard
        border.width: 1
        border.color: qgcPal.errorText

        QGCLabel {
            id: errLbl
            anchors.centerIn: parent
            text: root._lastError
            color: qgcPal.errorText
            font.pointSize: ScreenTools.smallFontPointSize
        }

        MouseArea {
            anchors.fill: parent
            onClicked: if (root.simManager) root.simManager.clearError()
        }
    }
}
