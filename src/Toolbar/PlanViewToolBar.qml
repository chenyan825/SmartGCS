import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.PlanView

Rectangle {
    id: _root

    property var planMasterController
    property string statusHint: ""
    property bool floatingChrome: false
    property var simSpawnCenter: null
    readonly property var _sim: typeof simulationManager !== "undefined" ? simulationManager : null
    readonly property bool _simActive: _sim !== null && _sim.active
    readonly property real preferredWidth: qgcButton.width + toolIndicators.implicitWidth + (planSimToggle.visible ? planSimToggle.width + ScreenTools.defaultFontPixelWidth * 1.5 : 0) + ScreenTools.defaultFontPixelWidth * 2

    function savePlan() {
        toolbarButtonClicked()
        toolIndicators._saveButtonClicked()
    }

    function uploadPlan() {
        toolbarButtonClicked()
        toolIndicators._uploadClicked()
    }

    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property real _controllerProgressPct: planMasterController.missionController.progressPct

    signal toolbarButtonClicked()

    width: parent.width
    height: floatingChrome ? ScreenTools.defaultFontPixelHeight * 2.8 : ScreenTools.toolbarHeight
    color: floatingChrome ? qgcPal.windowTransparent : qgcPal.toolbarBackground
    radius: floatingChrome ? ScreenTools.cardBorderRadius : 0
    border.width: floatingChrome ? 1 : 0
    border.color: qgcPal.borderSubtle

    QGCPalette { id: qgcPal }

    DeadMouseArea {
        anchors.fill: parent
        visible: _root.floatingChrome
    }

    /// Bottom single pixel divider
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: "black"
        visible: !floatingChrome && qgcPal.globalTheme === QGCPalette.Light
    }

    QGCToolBarButton {
        id: qgcButton
        objectName: "toolbar_qgcLogo"
        height: parent.height
        icon.source: "/res/AppLogo"
        logo: true
        onClicked: mainWindow.showToolSelectDialog()
    }

    QGCFlickable {
        id: toolsFlickable
        anchors.bottomMargin: 1
        anchors.rightMargin: _root.floatingChrome ? ScreenTools.defaultFontPixelWidth * 0.6 : 0
        anchors.left: qgcButton.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: planSimToggle.visible ? planSimToggle.left : parent.right
        contentWidth: toolIndicators.width
        flickableDirection: Flickable.HorizontalFlick

        PlanToolBarIndicators {
            id: toolIndicators
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            planMasterController: _root.planMasterController
            statusHint: _root.statusHint
            compactPlanning: _root.floatingChrome
            onToolbarButtonClicked: _root.toolbarButtonClicked()
        }
    }

    Rectangle {
        id: planSimToggle
        objectName: "planToolbar_simToggle"
        visible: _root._sim !== null && (_root._simActive || !_root._activeVehicle || !_root._activeVehicle.armed)
        anchors.right: parent.right
        anchors.rightMargin: ScreenTools.defaultFontPixelWidth * 0.75
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: planSimRow.implicitWidth + 16
        implicitHeight: Math.max(24, Math.round(ScreenTools.defaultFontPixelHeight * 1.6))
        radius: height / 2
        color: _root._simActive
               ? Qt.rgba(qgcPal.warningText.r, qgcPal.warningText.g, qgcPal.warningText.b, 0.22)
               : (planSimMouse.containsMouse ? qgcPal.accentSubtle : Qt.rgba(qgcPal.windowCard.r, qgcPal.windowCard.g, qgcPal.windowCard.b, 0.72))
        border.width: 1
        border.color: _root._simActive
                      ? qgcPal.warningText
                      : (planSimMouse.containsMouse ? qgcPal.brandAccent : qgcPal.borderSubtle)
        scale: planSimMouse.pressed ? 0.95 : 1.0
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

        RowLayout {
            id: planSimRow
            anchors.centerIn: parent
            spacing: 5
            Rectangle {
                Layout.preferredWidth: 6
                Layout.preferredHeight: 6
                radius: 3
                color: _root._simActive ? qgcPal.warningText : qgcPal.brandAccent
            }
            QGCLabel {
                text: _root._simActive ? qsTr("仿真中") : qsTr("仿真")
                font.pointSize: ScreenTools.smallFontPointSize
                font.bold: _root._simActive
                color: _root._simActive ? qgcPal.warningText : qgcPal.textPrimary
            }
        }

        MouseArea {
            id: planSimMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!_root._sim) return
                const c = _root.simSpawnCenter ? _root.simSpawnCenter() : null
                const lat = (c && c.isValid) ? c.latitude : 0
                const lon = (c && c.isValid) ? c.longitude : 0
                _root._sim.toggleSimulation(lat, lon, 20)
            }
        }
    }

    // Small mission download progress bar
    Rectangle {
        id: progressBar
        anchors.left: parent.left
        anchors.leftMargin: _root.floatingChrome ? _root.radius : 0
        anchors.bottom: parent.bottom
        anchors.bottomMargin: _root.floatingChrome ? 2 : 0
        height: 3
        width: _controllerProgressPct * Math.max(0, parent.width - anchors.leftMargin * 2)
        color: qgcPal.colorGreen
        visible: false

        onVisibleChanged: {
            if (visible) {
                largeProgressBar._userHide = false
            }
        }
    }

    // Large mission download progress bar
    Rectangle {
        id: largeProgressBar

        property bool _userHide: false
        property bool _showLargeProgress: progressBar.visible && !_userHide && qgcPal.globalTheme === QGCPalette.Light

        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height
        color: qgcPal.window
        visible: _showLargeProgress

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: _controllerProgressPct * parent.width
            color: qgcPal.colorGreen
        }

        QGCLabel {
            anchors.centerIn: parent
            text: qsTr("Syncing Mission")
            font.pointSize: ScreenTools.largeFontPointSize
            visible: _controllerProgressPct !== 1
        }

        QGCLabel {
            anchors.centerIn: parent
            text: qsTr("Done")
            font.pointSize: ScreenTools.largeFontPointSize
            visible: _controllerProgressPct === 1
        }

        QGCLabel {
            property real _margin: ScreenTools.defaultFontPixelWidth / 2

            anchors.margins: _margin
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: qsTr("Click anywhere to hide")
        }

        MouseArea {
            anchors.fill: parent
            onClicked: largeProgressBar._userHide = true
        }

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) { largeProgressBar._userHide = false }
        }
    }

    Timer {
        id: resetProgressTimer
        interval: 3000
        onTriggered: progressBar.visible = false
    }

    // Progress bar
    Connections {
        target: planMasterController.missionController

        function onProgressPctChanged(progressPct) {
            if (progressPct === 1) {
                if (_root.visible) {
                    resetProgressTimer.start()
                } else {
                    progressBar.visible = false
                }
            } else if (progressPct > 0) {
                progressBar.visible = true
            }
        }
    }
}
