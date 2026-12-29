import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView

Item {
    required property var guidedValueSlider

    id:     control
    width:  parent.width
    height: compactChrome ? ScreenTools.defaultFontPixelHeight * 2.8 : ScreenTools.toolbarHeight

    property bool compactChrome: false
    property var simSpawnCenter: null
    readonly property var _sim: typeof simulationManager !== "undefined" ? simulationManager : null
    readonly property bool _simActive: _sim !== null && _sim.active
    readonly property real preferredWidth: leftPanel.width + rightPanel.width +
        (guidedActionConfirm.visible ? guidedActionConfirm.width : 0) + ScreenTools.defaultFontPixelWidth * 3

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _communicationLost: _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false
    property color  _mainStatusBGColor: qgcPal.brandPrimary
    property real   _leftRightMargin:   ScreenTools.defaultFontPixelWidth * 0.75
    property var    _guidedController:  globals.guidedControllerFlyView

    function dropMainStatusIndicatorTool(showMessages = false) {
        mainStatusIndicator.dropMainStatusIndicator(showMessages);
    }

    QGCPalette { id: qgcPal }

    Rectangle {
        anchors.fill: parent
        visible: control.compactChrome
        color: qgcPal.windowTransparent
        border.color: qgcPal.borderSubtle
        radius: ScreenTools.cardBorderRadius
    }

    QGCFlickable {
        id: toolbarFlickable
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        anchors.margins: control.compactChrome ? ScreenTools.defaultFontPixelWidth * 0.5 : 0
        anchors.fill:       parent
        contentWidth:       toolBarLayout.width
        flickableDirection: Flickable.HorizontalFlick

        Row {
            id:         toolBarLayout
            height:     parent.height
            spacing:    0

            Item {
                id:     leftPanel
                width:  leftPanelLayout.implicitWidth
                height: parent.height

                // Gradient background behind Q button and main status indicator
                Rectangle {
                    id:         gradientBackground
                    height:     parent.height
                    width:      mainStatusLayout.width
                    visible:    !control.compactChrome
                    opacity:    qgcPal.windowTransparent.a

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: _mainStatusBGColor }
                        //GradientStop { position: qgcButton.x + qgcButton.width; color: _mainStatusBGColor }
                        GradientStop { position: 1; color: qgcPal.window }
                    }
                }

                // Standard toolbar background to the right of the gradient
                Rectangle {
                    visible:        !control.compactChrome
                    anchors.left:   gradientBackground.right
                    anchors.right:  parent.right
                    height:         parent.height
                    color:          qgcPal.windowTransparent
                }

                RowLayout {
                    id:         leftPanelLayout
                    height:     parent.height
                    spacing:    ScreenTools.defaultFontPixelWidth * (control.compactChrome ? 1.3 : 2)

                    RowLayout {
                        id:         mainStatusLayout
                        height:     parent.height
                        spacing:    0

                        QGCToolBarButton {
                            id:                 qgcButton
                            objectName:         "toolbar_qgcLogo"
                            Layout.fillHeight:  true
                            icon.source:        "/res/AppLogo"
                            logo:               true
                            onClicked:          mainWindow.showToolSelectDialog()
                        }

                        MainStatusIndicator {
                            id:                 mainStatusIndicator
                            objectName:         "toolbar_mainStatusIndicator"
                            compactChrome:      control.compactChrome
                            Layout.fillHeight:  true
                        }
                    }

                    Rectangle {
                        id: simTogglePill
                        objectName: "toolbar_simToggle"
                        readonly property bool _canShow: control._sim !== null && (control._simActive || !control._activeVehicle || !control._activeVehicle.armed)
                        visible: _canShow
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: simPillRow.implicitWidth + 16
                        implicitHeight: Math.max(24, Math.round(ScreenTools.defaultFontPixelHeight * 1.6))
                        radius: height / 2
                        color: control._simActive
                               ? Qt.rgba(qgcPal.warningText.r, qgcPal.warningText.g, qgcPal.warningText.b, 0.22)
                               : (simPillMouse.containsMouse ? qgcPal.accentSubtle : Qt.rgba(qgcPal.windowCard.r, qgcPal.windowCard.g, qgcPal.windowCard.b, 0.72))
                        border.width: 1
                        border.color: control._simActive
                                      ? qgcPal.warningText
                                      : (simPillMouse.containsMouse ? qgcPal.brandAccent : qgcPal.borderSubtle)
                        scale: simPillMouse.pressed ? 0.95 : 1.0
                        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                        Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

                        RowLayout {
                            id: simPillRow
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: control._simActive ? qgcPal.warningText : qgcPal.brandAccent
                            }
                            QGCLabel {
                                text: control._simActive ? qsTr("仿真中") : qsTr("仿真")
                                font.pointSize: ScreenTools.smallFontPointSize
                                font.bold: control._simActive
                                color: control._simActive ? qgcPal.warningText : qgcPal.textPrimary
                            }
                        }

                        MouseArea {
                            id: simPillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!control._sim) return
                                const c = control.simSpawnCenter ? control.simSpawnCenter() : null
                                const lat = (c && c.isValid) ? c.latitude : 0
                                const lon = (c && c.isValid) ? c.longitude : 0
                                control._sim.toggleSimulation(lat, lon, 20)
                            }
                        }
                    }

                    QGCDelayButton {
                        id:             disconnectButton
                        text:           qsTr("Disconnect")
                        danger:         true
                        onActivated:    _activeVehicle.closeVehicle()
                        visible:        _activeVehicle && _communicationLost
                    }

                    QGCLabel {
                        visible: control.compactChrome && !!control._activeVehicle
                        text: control._activeVehicle ? qsTranslate("GeoMapVehicleItem", "Vehicle %1").arg(control._activeVehicle.id) : ""
                        color: qgcPal.textSecondary
                        font.bold: true
                    }

                    FlightModeIndicator {
                        objectName:         "toolbar_flightModeIndicator"
                        fontPointSize:      control.compactChrome ? ScreenTools.defaultFontPointSize : ScreenTools.largeFontPointSize
                        Layout.fillHeight:  true
                        visible:            _activeVehicle
                    }
                }
            }
            Item {
                id:     centerPanel
                // center panel takes up all remaining space in toolbar between left and right panels
                width:  Math.max(guidedActionConfirm.visible ? guidedActionConfirm.width : 0, toolbarFlickable.width - (leftPanel.width + rightPanel.width))
                height: parent.height

                Rectangle {
                    anchors.fill:   parent
                    visible:        !control.compactChrome
                    color:          qgcPal.windowTransparent
                }

                GuidedActionConfirm {
                    id:                         guidedActionConfirm
                    height:                     parent.height
                    anchors.horizontalCenter:   parent.horizontalCenter
                    guidedController:           control._guidedController
                    guidedValueSlider:          control.guidedValueSlider
                    messageDisplay:             guidedActionMessageDisplay
                }
            }

            Item {
                id:     rightPanel
                width:  flyViewIndicators.width
                height: parent.height

                Rectangle {
                    anchors.fill:   parent
                    visible:        !control.compactChrome
                    color:          qgcPal.windowTransparent
                }

                FlyViewToolBarIndicators {
                    id:     flyViewIndicators
                    height: parent.height
                }
            }
        }
    }

    // The guided action message display is outside of the GuidedActionConfirm control so that it doesn't end up as
    // part of the Flickable
    Rectangle {
        id:                         guidedActionMessageDisplay
        anchors.top:                control.bottom
        anchors.topMargin:          _margins
        x:                          control.mapFromItem(guidedActionConfirm.parent, guidedActionConfirm.x, 0).x + (guidedActionConfirm.width - guidedActionMessageDisplay.width) / 2
        width:                      messageLabel.contentWidth + (_margins * 2)
        height:                     messageLabel.contentHeight + (_margins * 2)
        color:                      qgcPal.windowTransparent
        radius:                     ScreenTools.defaultBorderRadius
        visible:                    guidedActionConfirm.visible && opacity > 0

        QGCLabel {
            id:         messageLabel
            x:          _margins
            y:          _margins
            width:      ScreenTools.defaultFontPixelWidth * 30
            wrapMode:   Text.WordWrap
            text:       guidedActionConfirm.message
        }

        PropertyAnimation {
            id:         messageOpacityAnimation
            target:     guidedActionMessageDisplay
            property:   "opacity"
            from:       1
            to:         0
            duration:   ScreenTools.motionDurationSlow
            easing.type: ScreenTools.motionEasingExit
        }

        Timer {
            id:             messageFadeTimer
            interval:       4000
            onTriggered:    messageOpacityAnimation.start()
        }
    }

    ParameterDownloadProgress {
        anchors.fill: parent
        anchors.leftMargin: control.compactChrome ? ScreenTools.cardBorderRadius : 0
        anchors.rightMargin: anchors.leftMargin
        anchors.bottomMargin: control.compactChrome ? 2 : 0
    }
}
