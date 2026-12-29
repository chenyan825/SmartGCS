import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView
import QGroundControl.Toolbar
import QGroundControl.Viewer3D

Item {
    id: _root

    readonly property bool _is3DMode:       QGCViewer3DManager.displayMode === QGCViewer3DManager.View3D
    readonly property bool _keepSceneAlive: QGroundControl.settingsManager.viewer3DSettings.keepSceneAlive.rawValue

    // These should only be used by MainRootWindow
    property var planController:    _planController
    property var guidedController:  _guidedController

    PlanMasterController {
        id:                     _planController
        flyView:                true
        Component.onCompleted:  start()
    }

    property bool   _mainWindowIsMap:       _mapControl ? _mapControl.pipState.state === _mapControl.pipState.fullState : true
    property bool   _isFullWindowItemDark:  _mainWindowIsMap ? (_mapControl ? _mapControl.isSatelliteMap : true) : true
    property var    _activeVehicle:         QGroundControl.multiVehicleManager.activeVehicle
    property var    _missionController:     _planController.missionController
    property var    _geoFenceController:    _planController.geoFenceController
    property var    _rallyPointController:  _planController.rallyPointController
    property real   _margins:               ScreenTools.defaultFontPixelWidth / 2
    property var    _guidedController:      guidedActionsController
    property var    _guidedValueSlider:     guidedValueSlider
    property var    _widgetLayer:           widgetLayer
    property real   _toolsMargin:           ScreenTools.defaultFontPixelWidth * 0.75
    property real   _rightPanelWidth:       ScreenTools.defaultFontPixelWidth * 30
    property var    _mapControl:            mapEngineLoader.item
    property real   _widgetMargin:          ScreenTools.defaultFontPixelWidth * 0.75
    property var    _layerOccluders:        widgetLayer.occluders
    property var    _mapOccluders:          _layerOccluders.all.concat(customOverlay.customOccluders)
        .map(r => Qt.rect(r.x + widgetLayer.x, r.y + widgetLayer.y, r.width, r.height))
        .concat(missionOverview.visible ? [Qt.rect(missionOverview.x, missionOverview.y, missionOverview.width, missionOverview.height)] : [])
        .concat(flightDashboard.visible ? [Qt.rect(flightDashboard.x, flightDashboard.y, flightDashboard.width, flightDashboard.height)] : [])

    property real   _fullItemZorder:    0
    property real   _pipItemZorder:     QGroundControl.zOrderWidgets
    readonly property bool _showFlightChrome: !QGroundControl.videoManager.fullScreen
    readonly property bool _desktopDashboard: !ScreenTools.isMobile && _showFlightChrome
    readonly property real _unit: ScreenTools.defaultFontPixelHeight
    readonly property real _dashboardHeight: _desktopDashboard ? flightDashboard.height + _toolsMargin : 0
    readonly property real _edgeInset: _desktopDashboard ? mainWindow.flyRightOverlayInset : 0
    readonly property bool _wideDashboard: flightDashboard.width >= ScreenTools.defaultFontPixelWidth * 112
    readonly property color _panelColor: qgcPal.windowTransparent
    property bool _showDetailedTelemetry: false

    QGCPalette { id: qgcPal }

    function factText(fact) {
        if (!fact || isNaN(fact.rawValue)) {
            return "--"
        }
        return fact.units === "deg" ? fact.valueString + "°" : fact.valueString + " " + fact.units
    }

    function dropMainStatusIndicatorTool(showMessages = false) {
        toolbar.dropMainStatusIndicatorTool(showMessages);
    }

    Item {
        id:                 mapHolder
        anchors.fill:       parent

        // The loaded item is positioned/reparented by its PipState, not the Loader.
        Loader {
            id: mapEngineLoader
            Component.onCompleted: sourceComponent = geoMapEngineComponent
        }

        Component {
            id: geoMapEngineComponent

            FlyViewGeoMapAdapter {
                objectName:             "flyViewGeoMapAdapter"
                planMasterController:   _planController
                rightPanelWidth:        ScreenTools.defaultFontPixelHeight * 9
                pipView:                _pipView
                pipMode:                !_mainWindowIsMap
                viewportRect:           Qt.rect(widgetLayer.x, widgetLayer.y, widgetLayer.width, widgetLayer.height)
                occluders:              _mapOccluders
                chromeTopMargin:        widgetLayer.y + _layerOccluders.topRight.y + _layerOccluders.topRight.height + _widgetMargin
                chromeBottomMargin:     mapHolder.height - widgetLayer.y - Math.min(_layerOccluders.pipView.y, _layerOccluders.virtualJoystickLeft.y) + ScreenTools.defaultFontPixelWidth / 2
                mapName:                "FlightDisplayView"
                enabled:                !_is3DMode
                visible:                !_is3DMode
            }
        }

        FlyViewVideo {
            id:         videoControl
            pipView:    _pipView
            topInset:   toolbar.y + toolbar.height
            rightInset: mapHolder.width - (widgetLayer.x + _layerOccluders.topRight.x)
        }

        PipView {
            id:                     _pipView
            objectName:             "flyViewPipView"
            anchors.left:           parent.left
            anchors.bottom:         parent.bottom
            anchors.margins:        _toolsMargin
            anchors.leftMargin:     _toolsMargin + (_desktopDashboard ? mainWindow.flyNavigationWidth : 0)
            anchors.bottomMargin:   _toolsMargin + _dashboardHeight
            item1IsFullSettingsKey: "MainFlyWindowIsMap"
            item1:                  _mapControl
            item2:                  QGroundControl.videoManager.hasVideo ? videoControl : null
            show:                   QGroundControl.videoManager.hasVideo && _showFlightChrome &&
                                        (videoControl.pipState.state === videoControl.pipState.pipState ||
                                         (_mapControl && _mapControl.pipState.state === _mapControl.pipState.pipState))
            z:                      QGroundControl.zOrderWidgets
        }

        FlyViewWidgetLayer {
            id:                     widgetLayer
            objectName:             "flyViewWidgetLayer"
            anchors.top:            parent.top
            anchors.bottom:         parent.bottom
            anchors.left:           parent.left
            anchors.right:          guidedValueSlider.visible ? guidedValueSlider.left : parent.right
            anchors.margins:        _widgetMargin
            anchors.topMargin:      toolbar.y + toolbar.height + _widgetMargin
            anchors.rightMargin:    _widgetMargin + _edgeInset
            anchors.leftMargin:     _widgetMargin + (_desktopDashboard ? mainWindow.flyNavigationWidth : 0)
            anchors.bottomMargin:   _widgetMargin + _dashboardHeight
            z:                      _fullItemZorder + 2
            pipViewRect:            _pipView.visible ? Qt.rect(_pipView.x + _pipView.occupiedRect.x - x, _pipView.y + _pipView.occupiedRect.y - y, _pipView.occupiedRect.width, _pipView.occupiedRect.height) : Qt.rect(0, height, 0, 0)
            mapControl:             _mapControl
            desktopDashboard:       _desktopDashboard
            showTelemetryBar:       !_desktopDashboard || _showDetailedTelemetry
            showVehicleInstruments: !_desktopDashboard || !!_activeVehicle
            viewer3DCameraController: viewer3DLoader.item ? viewer3DLoader.item.cameraController : null
            visible:                _showFlightChrome
        }

        FlyViewCustomLayer {
            id:                 customOverlay
            anchors.fill:       widgetLayer
            z:                  _fullItemZorder + 2
            occluders:          _layerOccluders
            mapControl:         _mapControl
            visible:            _showFlightChrome
        }

        // Development tool for visualizing the occluders, show if needed
        FlyViewOccluderViewer {
            id:                     occluderViewer
            anchors.fill:           widgetLayer
            z:                      widgetLayer.z + 1
            occluders:              _layerOccluders
            customOccluders:        customOverlay.customOccluders
            visible:                false
        }

        GuidedActionsController {
            id:                 guidedActionsController
            missionController:  _missionController
            guidedValueSlider:     _guidedValueSlider
        }

        //-- Guided value slider (e.g. altitude)
        GuidedValueSlider {
            id:                 guidedValueSlider
            objectName:         "guidedValueSlider"
            anchors.right:      parent.right
            anchors.rightMargin: _edgeInset
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            anchors.topMargin:  toolbar.y + toolbar.height
            z:                  QGroundControl.zOrderTopMost
            visible:            false
        }

        Loader {
            id:           viewer3DLoader
            z:            1
            anchors.fill: parent
            visible:      _is3DMode
        }

        Connections {
            target: QGCViewer3DManager
            function onDisplayModeChanged() {
                if (QGCViewer3DManager.displayMode === QGCViewer3DManager.View3D) {
                    if (!viewer3DLoader.item) {
                        viewer3DLoader.setSource("qrc:/qml/QGroundControl/Viewer3D/Models3D/Viewer3DModel.qml")
                    }
                } else if (!_keepSceneAlive) {
                    viewer3DLoader.source = ""
                }
            }
        }
    }

    Rectangle {
        id: missionOverview
        objectName: "smartMissionOverview"
        property bool expanded: true
        readonly property bool hasMission: _missionController.containsItems
        readonly property int currentSequence: _activeVehicle ? _missionController.currentMissionIndex : -1
        readonly property real availableHeight: Math.max(_unit * 2.5, flightDashboard.y - y - _toolsMargin * 2)
        visible: _desktopDashboard && _root.width >= ScreenTools.defaultFontPixelWidth * 100 && availableHeight >= _unit * 6
        anchors.right: parent.right
        anchors.rightMargin: _edgeInset + _toolsMargin * 2
        y: Math.max(toolbar.y + toolbar.height + _unit * 2,
                    widgetLayer.y + _layerOccluders.topRight.y + _layerOccluders.topRight.height + _toolsMargin)
        width: ScreenTools.defaultFontPixelWidth * (hasMission ? 35 : 27)
        height: Math.min(availableHeight, missionLayout.implicitHeight + _unit)
        radius: ScreenTools.cardBorderRadius
        color: _panelColor
        border.color: qgcPal.borderSubtle
        z: QGroundControl.zOrderWidgets + 1

        DeadMouseArea { anchors.fill: parent }

        ColumnLayout {
            id: missionLayout
            anchors.fill: parent
            anchors.margins: _unit * 0.5
            spacing: _unit * 0.45

            RowLayout {
                Layout.fillWidth: true
                spacing: ScreenTools.defaultFontPixelWidth

                QGCColoredImage {
                    source: "/qmlimages/Plan.svg"
                    color: qgcPal.accent
                    Layout.preferredWidth: _unit
                    Layout.preferredHeight: _unit
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("Mission Overview")
                    font.bold: true
                    elide: Text.ElideRight
                }
                Button {
                    objectName: "missionOverviewToggle"
                    Layout.preferredWidth: _unit * 1.5
                    Layout.preferredHeight: _unit * 1.5
                    text: missionOverview.expanded ? "−" : "+"
                    hoverEnabled: true
                    Accessible.name: qsTr("Mission Overview")
                    onClicked: missionOverview.expanded = !missionOverview.expanded
                    contentItem: QGCLabel {
                        text: parent.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: ScreenTools.defaultBorderRadius
                        color: parent.down || parent.hovered ? qgcPal.accentSubtle : "transparent"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                visible: missionOverview.expanded
                color: qgcPal.borderSubtle
            }

            QGCLabel {
                Layout.fillWidth: true
                visible: missionOverview.expanded && !missionOverview.hasMission
                text: qsTr("No mission loaded")
                color: qgcPal.textPrimary
                wrapMode: Text.WordWrap
            }

            QGCButton {
                objectName: "missionOpenPlan"
                Layout.fillWidth: true
                Layout.preferredHeight: _unit * 1.8
                visible: missionOverview.expanded && !missionOverview.hasMission
                text: qsTranslate("SelectViewDropdown", "Plan")
                backgroundColor: qgcPal.accentSubtle
                textColor: qgcPal.accent
                fontWeight: Font.DemiBold
                onClicked: {
                    if (mainWindow.allowViewSwitch()) {
                        mainWindow.closeIndicatorDrawer()
                        mainWindow.showPlanView()
                    }
                }
            }

            ListView {
                id: missionList
                visible: missionOverview.expanded && missionOverview.hasMission
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(_unit * 12, Math.max(_unit * 3, missionList.contentHeight))
                Layout.fillHeight: true
                clip: true
                spacing: _unit * 0.2
                model: _missionController.visualItems
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: Rectangle {
                    required property var object
                    required property int index
                    readonly property bool current: missionOverview.currentSequence >= object.sequenceNumber &&
                                                    missionOverview.currentSequence <= object.lastSequenceNumber
                    width: missionList.width
                    height: index === 0 ? 0 : _unit * 2.2
                    visible: index > 0
                    radius: ScreenTools.defaultBorderRadius
                    color: current ? qgcPal.accentSubtle : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: _unit * 0.25
                        spacing: ScreenTools.defaultFontPixelWidth
                        Rectangle {
                            Layout.preferredWidth: _unit * 0.35
                            Layout.preferredHeight: width
                            radius: width / 2
                            color: current ? qgcPal.accent : "transparent"
                            border.color: current ? qgcPal.accent : qgcPal.textSecondary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            QGCLabel {
                                Layout.fillWidth: true
                                text: object.sequenceNumber + "  " + object.commandName
                                font.bold: current
                                elide: Text.ElideRight
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                visible: object.specifiesCoordinate && !isNaN(object.distance)
                                text: QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnitsString(object.distance)
                                color: qgcPal.textSecondary
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: flightDashboard
        objectName: "smartFlightDashboard"
        visible: _desktopDashboard
        anchors.bottom: parent.bottom
        anchors.bottomMargin: _toolsMargin * 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: (mainWindow.flyNavigationWidth - _edgeInset) / 2
        width: Math.max(0, Math.min(_root.width - mainWindow.flyNavigationWidth - _edgeInset - _toolsMargin * 4,
                                    Math.max(ScreenTools.defaultFontPixelWidth * 100, _root.width * 0.70)))
        height: dashboardLayout.implicitHeight + _unit * 1.1
        radius: ScreenTools.cardBorderRadius
        color: _panelColor
        border.color: qgcPal.borderSubtle
        z: QGroundControl.zOrderWidgets + 1

        DeadMouseArea { anchors.fill: parent }

        GridLayout {
            id: dashboardLayout
            anchors.fill: parent
            anchors.margins: _unit * 0.55
            columns: _wideDashboard ? 2 : 1
            columnSpacing: _unit * 0.75
            rowSpacing: _unit * 0.4

            GridLayout {
                Layout.fillWidth: true
                columns: _wideDashboard || flightDashboard.width >= ScreenTools.defaultFontPixelWidth * 77 ? 6 : 3
                columnSpacing: _unit * 0.5
                rowSpacing: _unit * 0.35
                Repeater {
                    model: [
                        { title: qsTr("Altitude"), fact: _activeVehicle ? _activeVehicle.altitudeRelative : null },
                        { title: qsTr("Ground Speed"), fact: _activeVehicle ? _activeVehicle.groundSpeed : null },
                        { title: qsTr("Distance to Home"), fact: _activeVehicle ? _activeVehicle.distanceToHome : null },
                        { title: qsTr("Heading"), fact: _activeVehicle ? _activeVehicle.heading : null },
                        { title: qsTr("Pitch"), fact: _activeVehicle ? _activeVehicle.pitch : null },
                        { title: qsTr("Roll"), fact: _activeVehicle ? _activeVehicle.roll : null }
                    ]
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: ScreenTools.defaultFontPixelWidth * 5
                        spacing: _unit * 0.1
                        QGCLabel {
                            Layout.fillWidth: true
                            text: modelData.title
                            color: qgcPal.textSecondary
                            font.pointSize: ScreenTools.defaultFontPointSize
                            elide: Text.ElideRight
                        }
                        QGCLabel {
                            Layout.fillWidth: true
                            text: _root.factText(modelData.fact)
                            font.pointSize: ScreenTools.largeFontPointSize
                            font.bold: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            GridLayout {
                id: flightActions
                columns: flightDashboard.width < ScreenTools.defaultFontPixelWidth * 43 ? 2 : 4
                Layout.fillWidth: columns === 2
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                columnSpacing: ScreenTools.defaultFontPixelWidth * 0.65
                rowSpacing: _unit * 0.35
                Repeater {
                    model: [
                        { title: _guidedController.rtlTitle, icon: "/res/rtl.svg", available: _guidedController.showRTL, action: _guidedController.actionRTL, accent: qgcPal.warningText },
                        { title: _guidedController.landTitle, icon: "/res/land.svg", available: _guidedController.showLand, action: _guidedController.actionLand, accent: qgcPal.errorText },
                        { title: _guidedController.pauseTitle, icon: "/res/pause-mission.svg", available: _guidedController.showPause, action: _guidedController.actionPause, accent: qgcPal.textSecondary }
                    ]
                    delegate: Button {
                        id: actionButton
                        required property var modelData
                        text: modelData.title
                        enabled: modelData.available
                        hoverEnabled: true
                        leftPadding: _unit * 0.35
                        rightPadding: leftPadding
                        topPadding: _unit * 0.25
                        bottomPadding: topPadding
                        Layout.preferredHeight: _unit * 2.05
                        Layout.fillWidth: flightActions.columns === 2
                        contentItem: RowLayout {
                            spacing: ScreenTools.defaultFontPixelWidth * 0.5
                            QGCColoredImage {
                                Layout.preferredWidth: _unit * 0.85
                                Layout.preferredHeight: _unit * 0.85
                                source: modelData.icon
                                color: actionButton.enabled ? modelData.accent : qgcPal.textSecondary
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: actionButton.text
                                elide: Text.ElideRight
                                color: actionButton.enabled ? modelData.accent : qgcPal.textSecondary
                                font.bold: actionButton.enabled
                            }
                        }
                        background: Rectangle {
                            radius: ScreenTools.defaultBorderRadius
                            border.color: actionButton.enabled ? modelData.accent : qgcPal.borderSubtle
                            color: actionButton.enabled && (actionButton.hovered || actionButton.down) ? qgcPal.accentSubtle : qgcPal.windowPanel
                        }
                        onClicked: {
                            _guidedController.closeAll()
                            _guidedController.confirmAction(modelData.action)
                        }
                    }
                }
                Button {
                    objectName: "flightTelemetryToggle"
                    text: "⋯"
                    Accessible.name: qsTranslate("InstrumentValueEditDialog", "Telemetry")
                    Layout.preferredWidth: _unit * 2.05
                    Layout.preferredHeight: _unit * 2.05
                    Layout.fillWidth: flightActions.columns === 2
                    checkable: true
                    checked: _root._showDetailedTelemetry
                    hoverEnabled: true
                    onClicked: _root._showDetailedTelemetry = checked
                    ToolTip.visible: hovered
                    ToolTip.text: qsTranslate("InstrumentValueEditDialog", "Telemetry")
                    contentItem: QGCLabel {
                        text: parent.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.bold: true
                    }
                    background: Rectangle {
                        radius: ScreenTools.defaultBorderRadius
                        border.color: parent.checked ? qgcPal.accent : qgcPal.borderSubtle
                        color: parent.checked || parent.hovered ? qgcPal.accentSubtle : qgcPal.windowPanel
                    }
                }
            }
        }
    }

    FlyViewToolBar {
        id:                 toolbar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: _desktopDashboard ? (mainWindow.flyNavigationWidth - _edgeInset) / 2 : 0
        anchors.top:         parent.top
        anchors.topMargin:   _desktopDashboard ? _toolsMargin * 2 : 0
        compactChrome:       _desktopDashboard
        width:              _desktopDashboard ? Math.min(Math.max(0, parent.width - mainWindow.flyNavigationWidth - _edgeInset - _toolsMargin * 4), preferredWidth) : parent.width
        guidedValueSlider:  _guidedValueSlider
        simSpawnCenter:     function() { return (_mapControl && _mapControl.center) ? _mapControl.center : null }
        visible:            _showFlightChrome
    }

    Loader {
        id: flySimControlLoader
        active: typeof simulationManager !== "undefined" && simulationManager !== null
        source: "qrc:/Custom/qml/QGroundControl/Controls/SimControlPill.qml"
        anchors.top: toolbar.bottom
        anchors.topMargin: _toolsMargin
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: _desktopDashboard ? (mainWindow.flyNavigationWidth - _edgeInset) / 2 : 0
        z: QGroundControl.zOrderWidgets + 2
        onLoaded: {
            if (item) {
                item.inPlanView = false
                item.planController = null
            }
        }
    }
}
