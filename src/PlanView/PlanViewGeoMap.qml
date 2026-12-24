import QtQuick
import QtPositioning

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlightMap
import QGroundControl.GeoMap

/// The Plan View map. GeoMapView provides the editorMap contract Plan View and its panels consume (center, zoomLevel,
/// toCoordinate/fromCoordinate, setVisibleRegion, mapClicked, ...).
/// The plan is displayed; the current simple mission item and its loiter radius, the points and loiter radius of the
/// current landing pattern, the home position (while it is selected, being placed, or the launch position of the
/// current takeoff) and the current rally point can be dragged, the current leg can be split, a fence is selected by
/// clicking it, and the selected fence and the breach return point can be edited. The area of the current Survey and
/// the structure polygon of the current Structure Scan are edited with the polygon tools and the centerline of the
/// current Corridor Scan with the polyline tools. Placing a landing pattern is not supported on this map yet.
/// The 2D/3D mode and the tilt the map is left in are saved as Plan View settings. The heading is shared with the other
/// views, like the position and zoom (see GeoMapView).
GeoMapView {
    id: root

    property var planMasterController
    property rect centerViewport: Qt.rect(0, 0, width, height) ///< Part of the map not covered by Plan View tools
    property real missionOpacity: 1                            ///< Dims the mission while another layer is edited
    property bool missionInteractive: false                    ///< The current mission item can be dragged on the map
    property bool homeInteractive: false                       ///< Home is being placed: its marker can be dragged
    property real rallyOpacity: 1                              ///< Dims the rally points while another layer is edited
    property bool rallyInteractive: false                      ///< Rally points can be selected and the current one dragged
    property real fenceOpacity: 1                              ///< Dims the fence while another layer is edited
    property bool fenceInteractive: false                      ///< The selected fence can be edited on the map

    /// How long the camera mode and tilt must be unchanged before they are saved. They change every frame of a gesture
    /// or animation; the delay matches the one for the shared map position, zoom and heading.
    readonly property int cameraViewSaveDelayMs: 1000

    /// A polygon or polyline of the current mission item is being traced: map clicks add its vertices and nothing else
    readonly property bool tracingMissionItemArea: missionInteractive && tracing

    // The clicks of a trace are the map's, also over a marker
    readonly property bool _missionPickable: missionInteractive && !tracingMissionItemArea

    readonly property var _missionController: planMasterController ? planMasterController.missionController : null
    readonly property var _rallyPointController: planMasterController ? planMasterController.rallyPointController : null
    readonly property var _geoFenceController: planMasterController ? planMasterController.geoFenceController : null
    readonly property var _planViewSettings: QGroundControl.settingsManager.planViewSettings
    readonly property var _settingsItem: _missionController && _missionController.visualItems.count > 0
                                         ? _missionController.visualItems.get(0) : null
    readonly property var _plannedHomePosition: _missionController ? _missionController.plannedHomePosition : QtPositioning.coordinate()
    readonly property var _currentItem: _missionController ? _missionController.currentPlanViewItem : null
    // A takeoff away from the launch position (the climb out point of a fixed wing) has the home marker as its launch
    // marker. One on the launch position moves it by its own marker.
    readonly property bool _currentTakeoffAwayFromLaunch: !!_currentItem && _currentItem.isTakeoffItem
                                                          && !_currentItem.launchTakeoffAtSameLocation
    readonly property bool _homeIsLaunchOfCurrentItem: (!!_settingsItem && _settingsItem.isCurrentItem)
                                                       || _currentTakeoffAwayFromLaunch

    property var _missionItemSelectionPanel: null

    /// A mission item marker was picked on the map
    signal itemSelected(int sequenceNumber)
    /// The split button of the current leg was clicked; coordinate is where a waypoint goes
    signal splitRequested(var coordinate)
    signal homeDragged(var coordinate)
    signal waypointDragged(var item, var coordinate, bool launchPosition)
    signal waypointDragFinished()
    /// The breach return point marker was picked on the map
    signal breachReturnPointSelected()
    /// A fence was picked on the map and is now the selected one
    signal fenceSelected()

    function _saveCameraView() {
        _planViewSettings.geoMapCameraMode.rawValue = camera.mode
        _planViewSettings.geoMapCameraTilt.rawValue = camera.tilt
    }

    // Saves a pending change now, at the pose its animations are heading for
    function _flushCameraViewSave() {
        if (cameraViewSaveTimer.running) {
            cameraViewSaveTimer.stop()
            completeCameraAnimations()
            _saveCameraView()
        }
    }

    function _closeMissionItemSelectionPanel() {
        if (_missionItemSelectionPanel) {
            _missionItemSelectionPanel.close()
        }
    }

    /// Makes the fence under a map click the selected one; the smallest when fences overlap, so a fence nested in
    /// another can be picked
    function _selectFenceAt(position) {
        const controller = _geoFenceController
        if (!controller) {
            return
        }
        const coordinate = toCoordinate(position, false /* clipToViewPort */)
        if (!coordinate.isValid) {
            return
        }
        let picked = null
        let pickedArea = Infinity
        for (let i = 0; i < controller.polygons.count; i++) {
            const polygon = controller.polygons.get(i)
            // Clicks while tracing add vertices to the traced polygon
            if (polygon.traceMode) {
                return
            }
            const area = Math.abs(polygon.area)
            if (area < pickedArea && polygon.containsCoordinate(coordinate)) {
                picked = polygon
                pickedArea = area
            }
        }
        for (let i = 0; i < controller.circles.count; i++) {
            const circle = controller.circles.get(i)
            const radius = circle.radius.rawValue
            const area = Math.PI * radius * radius
            if (area < pickedArea && circle.center.distanceTo(coordinate) <= radius) {
                picked = circle
                pickedArea = area
            }
        }
        if (picked && mainWindow.allowViewSwitch()) {
            if (!picked.interactive) {
                controller.clearAllInteractive()
                picked.interactive = true
            }
            fenceSelected()
        }
    }

    onMapClicked: (position) => {
        if (fenceInteractive) {
            _selectFenceAt(position)
        }
    }

    allowGCSLocationCenter: true
    allowVehicleLocationCenter: true
    // The plan is edited away from the vehicle: only the one-time centering applies
    followOffscreenVehicle: false
    showGCSLocation: false

    GeoMapPin {
        objectName: "planView_homeMarker"
        scene: root.scene
        surfaceModel: root.surfaceModel
        coordinate: root._plannedHomePosition
        visible: root._plannedHomePosition.isValid
        label: qsTr("H")
        pickable: root._missionPickable || root.homeInteractive
        draggable: !root._missionController.homePositionFromVehicle
                   && (root.homeInteractive || (root.missionInteractive && root._homeIsLaunchOfCurrentItem))

        // While home is being placed there is no mission item to select
        onClicked: {
            if (root.missionInteractive && root._settingsItem) {
                root.itemSelected(root._settingsItem.sequenceNumber)
            }
        }
        // The drag only moves home horizontally, keeping its altitude: the ground pick has none
        onDragged: (coordinate) => root.homeDragged(QtPositioning.coordinate(
                       coordinate.latitude, coordinate.longitude, root._plannedHomePosition.altitude))
        onDragFinished: root.waypointDragFinished()
    }

    GeoMapProjectedPath {
        id: homeHeadingPath
        scene: root.scene
        surfaceModel: root.surfaceModel
        coordinates: {
            const home = root._plannedHomePosition
            const heading = root._missionController ? root._missionController.plannedHomeHeading : NaN
            return home.isValid && isFinite(heading) ? [home, home.atDistanceAndAzimuth(25, heading)] : []
        }
    }

    GeoMapMissionArrow {
        id: homeHeadingArrow
        objectName: "planView_homeHeadingArrow"
        readonly property var points: homeHeadingPath.screenPoints
        readonly property real dx: points.length === 2 ? points[1].x - points[0].x : 0
        readonly property real dy: points.length === 2 ? points[1].y - points[0].y : 0
        readonly property real projectionLength: Math.hypot(dx, dy)
        readonly property real offset: ScreenTools.defaultFontPixelHeight * 2.6
        visible: homeHeadingPath.projected && projectionLength > 0.001
        screenPoint: visible ? Qt.point(points[0].x + dx * offset / projectionLength,
                                       points[0].y + dy * offset / projectionLength) : Qt.point(0, 0)
        heading: Math.atan2(dx, -dy) * 180 / Math.PI
    }

    Repeater {
        model: QGroundControl.multiVehicleManager.vehicles

        GeoMapVehicleItem {
            scene: root.scene
            surfaceModel: root.surfaceModel
            vehicle: object
        }
    }

    GeoMapMissionPath {
        objectName: "geoMapMissionPath"
        scene: root.scene
        surfaceModel: root.surfaceModel
        missionController: root._missionController
        vehicle: root.planMasterController ? root.planMasterController.controllerVehicle : null
        plannedHomePosition: root._plannedHomePosition
        opacity: root.missionOpacity
    }

    // Under the mission item markers, so that on a short leg the markers at its ends still take their clicks and drags
    GeoMapMissionSplitIndicator {
        scene: root.scene
        surfaceModel: root.surfaceModel
        // Only while the mission is being edited, and not over the clicks of a trace
        missionController: root._missionPickable ? root._missionController : null
        minimumLegLength: missionItems.groupingDistance * 2

        onClicked: (coordinate) => root.splitRequested(coordinate)
    }

    GeoMapMissionItems {
        id: missionItems
        scene: root.scene
        surfaceModel: root.surfaceModel
        missionController: root._missionController
        opacity: root.missionOpacity
        interactive: root.missionInteractive
        pickable: root._missionPickable
        mapView: root
        onItemClicked: (item) => root.itemSelected(item.sequenceNumber)
        onItemDragged: (item, coordinate) => root.waypointDragged(item, coordinate, false)
        onLaunchPositionDragged: (item, coordinate) => root.waypointDragged(item, coordinate, true)
        onItemDragFinished: root.waypointDragFinished()
        onGroupClicked: (items, marker) => {
            root._closeMissionItemSelectionPanel()
            const topLeft = marker.mapToItem(globals.parent, 0, 0)
            root._missionItemSelectionPanel = missionItemSelectionPanelComponent.createObject(mainWindow, {
                clickRect: Qt.rect(topLeft.x, topLeft.y, marker.width, marker.height),
                groupItems: items
            })
            if (root._missionItemSelectionPanel) {
                root._missionItemSelectionPanel.open()
            }
        }
        onGroupsInvalidated: root._closeMissionItemSelectionPanel()
    }

    // Show course and distance only on long enough, straight coordinate-to-coordinate legs in 2D.
    Repeater {
        model: root._missionController ? root._missionController.visualItems : 0

        GeoMapItem {
            id: legLabel
            required property var object
            required property int index
            readonly property var previousItem: index > 0 ? root._missionController.visualItems.get(index - 1) : null
            readonly property var startCoordinate: previousItem && previousItem.isSimpleItem && previousItem.specifiesCoordinate
                                                    ? previousItem.coordinate : QtPositioning.coordinate()
            readonly property var endCoordinate: object.coordinate
            readonly property real legDistance: startCoordinate.isValid && endCoordinate.isValid ? startCoordinate.distanceTo(endCoordinate) : 0
            readonly property real legBearing: legDistance > 0 ? startCoordinate.azimuthTo(endCoordinate) : NaN
            readonly property real legScreenLength: root.scene && root.scene.camera && legDistance > 0
                ? legDistance / Math.max(0.001, Math.cos(endCoordinate.latitude * Math.PI / 180) * root.scene.camera.distance * root.scene.camera.unitsPerPixelAtUnitDistance) : 0

            objectName: "smartPlanLegLabel_" + object.sequenceNumber
            scene: root.scene
            surfaceModel: root.surfaceModel
            coordinate: legDistance > 0 ? startCoordinate.atDistanceAndAzimuth(legDistance / 2, legBearing) : QtPositioning.coordinate()
            anchorPoint: Qt.point(width / 2, height / 2)
            width: legText.implicitWidth + ScreenTools.defaultFontPixelWidth
            height: legText.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.25
            visible: root.missionInteractive && !root.tracingMissionItemArea && root.camera.isTopDown && object.isSimpleItem &&
                     object.specifiesCoordinate && !object.isStandaloneCoordinate && !object.isTakeoffItem && !object.isLandCommand &&
                     !!previousItem && !previousItem.isStandaloneCoordinate && root._missionController.splinePathFrom(previousItem).length <= 1 &&
                     legDistance > 0 && legScreenLength > width * 1.5
            z: 1

            Rectangle {
                anchors.fill: parent
                color: QGroundControl.globalPalette.windowTransparent
                radius: ScreenTools.defaultBorderRadius * 0.5
                border.color: QGroundControl.globalPalette.borderSubtle
                QGCLabel {
                    id: legText
                    anchors.centerIn: parent
                    text: isNaN(legLabel.legBearing) ? "" : ("%1°  %2".arg(Math.round(legLabel.legBearing) % 360)
                        .arg(QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnitsString(legLabel.legDistance)))
                    font.pointSize: ScreenTools.smallFontPointSize
                }
            }
        }
    }

    GeoMapMissionDirectionArrows {
        scene: root.scene
        surfaceModel: root.surfaceModel
        missionController: root._missionController
        opacity: root.missionOpacity
    }

    GeoMapGeoFenceVisuals {
        objectName: "planView_geoFenceMapVisuals"
        scene: root.scene
        surfaceModel: root.surfaceModel
        geoFenceController: root._geoFenceController
        homePosition: root._plannedHomePosition
        opacity: root.fenceOpacity
        interactive: root.fenceInteractive
        mapView: root

        onBreachReturnPointClicked: root.breachReturnPointSelected()
        onFenceClicked: {
            if (mainWindow.allowViewSwitch()) {
                root.fenceSelected()
            }
        }
    }

    Repeater {
        model: root._rallyPointController ? root._rallyPointController.points : undefined

        GeoMapRallyPoint {
            scene: root.scene
            surfaceModel: root.surfaceModel
            rallyPoint: object
            vehicle: root.planMasterController ? root.planMasterController.controllerVehicle : null
            homeAltitude: root._plannedHomePosition.altitude
            checked: root.rallyInteractive && object === root._rallyPointController.currentRallyPoint
            opacity: root.rallyOpacity
            node3DOpacity: root.rallyOpacity
            pickable: root.rallyInteractive
            draggable: checked

            onClicked: {
                if (mainWindow.allowViewSwitch()) {
                    root._rallyPointController.currentRallyPoint = object
                }
            }
            // The drag only moves the point horizontally, keeping its altitude
            onDragged: (coordinate) => object.coordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, object.coordinate.altitude)
            // A PX4 AMSL altitude is the ground height under the point, so it is read again where the point lands
            onDragFinished: {
                const vehicle = root.planMasterController.controllerVehicle
                if (vehicle && vehicle.px4Firmware && object.altitudeFrame === QGroundControl.AltitudeFrameAbsolute) {
                    object.useTerrainAltitude()
                }
            }
        }
    }

    Component {
        id: missionItemSelectionPanelComponent

        MissionItemSelectionPanel {
            id: missionItemSelectionPanel

            onItemSelected: (sequenceNumber) => root.itemSelected(sequenceNumber)
            onClosed: {
                if (root._missionItemSelectionPanel === missionItemSelectionPanel) {
                    root._missionItemSelectionPanel = null
                }
                destroy()
            }
        }
    }

    // The picker lists the old mission's items: close it when the mission is replaced
    Connections {
        target: root._missionController

        function onVisualItemsReset() {
            root._closeMissionItemSelectionPanel()
        }
    }

    Timer {
        id: cameraViewSaveTimer
        interval: root.cameraViewSaveDelayMs
        onTriggered: root._saveCameraView()
    }

    Connections {
        target: root.camera

        function onModeChanged() {
            cameraViewSaveTimer.restart()
        }

        function onTiltChanged() {
            cameraViewSaveTimer.restart()
        }
    }

    Component.onCompleted: {
        // An unknown stored mode falls back to 2D, as in restoreCameraView
        const mode = (_planViewSettings.geoMapCameraMode.rawValue === GeoMapCamera.Mode3D)
                     ? GeoMapCamera.Mode3D : GeoMapCamera.Mode2D
        restoreCameraView(mode, QGroundControl.flightMapHeading, _planViewSettings.geoMapCameraTilt.rawValue)
        // Restoring is not a change to save
        cameraViewSaveTimer.stop()
    }

    Component.onDestruction: _flushCameraViewSave()
}
