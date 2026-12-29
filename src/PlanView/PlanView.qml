import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import QtPositioning

import QGroundControl
import QGroundControl.FlightMap
import QGroundControl.Controls
import QGroundControl.Geo
import QGroundControl.Toolbar
import QGroundControl.PlanView

import "PlanPanelLogic.js" as Logic

Item {
    id: _root

    readonly property int   _decimalPlaces: 8
    readonly property real  _margin: ScreenTools.defaultFontPixelHeight * 0.5
    readonly property real  _toolsMargin: ScreenTools.defaultFontPixelWidth * 0.75
    readonly property bool  _floatingChrome: !ScreenTools.isMobile
    readonly property real  _unit: ScreenTools.defaultFontPixelHeight
    readonly property real  _navInset: _floatingChrome ? mainWindow.flyNavigationWidth : 0
    readonly property real  _edgeInset: _floatingChrome ? mainWindow.flyRightOverlayInset : 0
    readonly property real  _rightPanelWidth: _floatingChrome ? Math.min(Math.max(width * 0.40, ScreenTools.defaultFontPixelWidth * 29),
        Math.max(0, width - _navInset - _edgeInset - _toolsMargin * 4), ScreenTools.defaultFontPixelWidth * 36) : Math.min(width / 3, ScreenTools.defaultFontPixelWidth * 30)
    readonly property bool  _canInsert: _missionController.homePositionSet && _missionController.flyThroughCommandsAllowed && !_planMasterController.syncInProgress
    property bool _quickEditorOpen: false
    property int _shapeSides: 0
    property bool _showDetailedStats: false
    property var _routeUndo: []
    property bool _routeEditInProgress: false
    property var _dragEdit: null
    readonly property bool _canUndoRoute: _routeUndo.length > 0 && !_dragEdit && !_planMasterController.syncInProgress &&
                                          (_editingLayer === _layerMission || _editingLayer === _layerPlan)
    readonly property bool _textHasFocus: {
        const focus = mainWindow.activeFocusItem
        return !!focus && typeof focus.cursorPosition === "number" && typeof focus.text === "string"
    }

    QGCPalette { id: qgcPal }

    property var    _planMasterController: planMasterController
    property var    _missionController: _planMasterController.missionController
    property var    _geoFenceController: _planMasterController.geoFenceController
    property var    _rallyPointController: _planMasterController.rallyPointController
    property var    _visualItems: _missionController.visualItems
    property bool   _singleComplexItem: _missionController.complexMissionItems.length === 1
    property int    _editingLayer: _layerMission
    property var    _appSettings: QGroundControl.settingsManager.appSettings
    property var    _planViewSettings: QGroundControl.settingsManager.planViewSettings
    property bool   _addROIOnClick: false
    property bool   _addWaypointOnClick: false

    readonly property var   editorMap: geoMap
    readonly property real  _nonInteractiveOpacity: 0.5
    readonly property real  _leftToolWidth: _floatingChrome ? _navInset + (quickEditor.visible ? quickEditor.width + _toolsMargin : 0) : toolStrip.x + toolStrip.width
    readonly property real  _rightToolWidth: rightPanel.expanded && rightPanel.pinned ? rightPanel.width + rightPanel.edgeInset : rightPanel.toggleWidth + rightPanel.edgeInset
    readonly property real  _overlayTop: _floatingChrome ? routeToolbar.y + routeToolbar.height + _toolsMargin : _margin
    readonly property real  _overlayBottom: _floatingChrome ? (_showDetailedStats && missionStatus.visible ? missionStatus.y : summaryBar.y) : (missionStatus.visible ? missionStatus.y : mainPlanViewArea.height - _margin)
    readonly property rect  _centerViewport: Qt.rect(_leftToolWidth + _margin, _overlayTop,
        Math.max(1, mainPlanViewArea.width - _leftToolWidth - _rightToolWidth - _margin * 2),
        Math.max(1, _overlayBottom - _overlayTop - _margin))

    readonly property int _layerMission: PlanEditLayers.layerMission
    readonly property int _layerPlan: PlanEditLayers.layerPlan
    readonly property int _layerFence: PlanEditLayers.layerFence
    readonly property int _layerRally: PlanEditLayers.layerRally

    onVisibleChanged: {
        if (visible && editorMap) {
            editorMap.zoomLevel = QGroundControl.flightMapZoom
            editorMap.center    = QGroundControl.flightMapPosition
        }
    }

    Connections {
        target: planToolBar
        function onToolbarButtonClicked() {
            _addWaypointOnClick = false
            _addROIOnClick = false
            _quickEditorOpen = false
        }
    }

    Shortcut {
        objectName: "planUndoShortcut"
        sequences: [StandardKey.Undo]
        enabled: _root.visible && _root.enabled && _root._canUndoRoute && !_root._textHasFocus
        autoRepeat: false
        onActivated: _root._undoRouteEdit()
    }

    Connections {
        target: _visualItems
        function onCountChanged() {
            if (!_routeEditInProgress) {
                _routeUndo = []
                _dragEdit = null
            }
        }
    }

    Connections {
        target: _planMasterController
        function onManagerVehicleChanged() {
            _routeUndo = []
            _dragEdit = null
        }
    }

    function _rememberUndo(action) {
        _routeUndo = _routeUndo.slice(-49).concat([action])
    }

    function _undoRouteEdit() {
        if (!_canUndoRoute || !mainWindow.allowViewSwitch()) {
            return
        }
        const undo = _routeUndo[_routeUndo.length - 1]
        _routeUndo = _routeUndo.slice(0, -1)
        _routeEditInProgress = true
        try {
            undo()
        } finally {
            _routeEditInProgress = false
        }
    }

    function _samePosition(first, second) {
        return first.isValid && second.isValid ? first.latitude === second.latitude && first.longitude === second.longitude
                                              : first.isValid === second.isValid
    }

    function _recordInsertion(insert) {
        if (_planMasterController.syncInProgress) {
            return
        }
        const model = _visualItems
        const original = new Set()
        for (let i = 0; i < model.count; i++) {
            original.add(model.get(i))
        }
        const selection = _missionController.currentPlanViewItem
        const home = _copyPosition(_missionController.plannedHomePosition)
        _routeEditInProgress = true
        try {
            insert()
        } finally {
            _routeEditInProgress = false
        }
        if (model !== _visualItems) {
            return
        }
        const inserted = []
        for (let i = 1; i < model.count; i++) {
            const item = model.get(i)
            if (!original.has(item)) {
                inserted.push(item)
            }
        }
        if (inserted.length === 0) {
            return
        }
        const proposedHome = _copyPosition(_missionController.plannedHomePosition)
        _rememberUndo(() => {
            for (let i = inserted.length - 1; i >= 0; i--) {
                const index = inserted[i] ? _missionController.visualItemIndexForObject(inserted[i]) : -1
                if (index > 0) {
                    _missionController.removeVisualItem(index)
                }
            }
            if (!_samePosition(home, proposedHome) && _samePosition(_missionController.plannedHomePosition, proposedHome)) {
                _missionController.setHomePosition(home)
            }
            if (selection && _missionController.visualItemIndexForObject(selection) >= 0) {
                _missionController.setCurrentPlanViewSeqNum(selection.sequenceNumber, true)
            }
        })
    }

    function _copyPosition(coordinate) {
        // QML value-type properties can reference the live QObject property.
        return QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, coordinate.altitude)
    }

    function _applyPositionEdit(item, field, coordinate, previousAltitude, dragging) {
        if (_planMasterController.syncInProgress || !coordinate.isValid ||
                (item ? _missionController.visualItemIndexForObject(item) < 1 : _missionController.homePositionFromVehicle)) {
            return
        }
        const previous = _copyPosition(item ? item[field] : _missionController.plannedHomePosition)
        const altitude = item && item.isSimpleItem && item.specifiesAltitude ? item.altitude : null
        const altitudeChanged = altitude && isFinite(previousAltitude) && altitude.rawValue !== previousAltitude
        if (_samePosition(previous, coordinate) && !altitudeChanged) {
            return
        }
        const restore = () => {
            if (item && _missionController.visualItemIndexForObject(item) > 0) {
                item[field] = previous
                if (field === "launchCoordinate") {
                    _missionController.dirty = true
                }
                if (altitudeChanged) {
                    altitude.rawValue = previousAltitude
                }
            } else if (!item && field === "home") {
                _missionController.setHomePosition(previous)
            }
        }
        if (dragging) {
            if (!_dragEdit) {
                _dragEdit = { item: item, field: field, previous: previous, restore: restore }
            }
        } else {
            _rememberUndo(restore)
        }
        if (item) {
            item[field] = coordinate
            if (field === "launchCoordinate") {
                _missionController.dirty = true
            }
        } else {
            _missionController.setHomePosition(coordinate)
        }
    }

    function _finishPositionDrag() {
        const edit = _dragEdit
        _dragEdit = null
        if (edit && (edit.item || edit.field === "home")) {
            const current = edit.item ? edit.item[edit.field] : _missionController.plannedHomePosition
            if (!_samePosition(edit.previous, current)) {
                _rememberUndo(edit.restore)
            }
        }
    }

    function _activateMissionTool() {
        if (!_missionController.homePositionSet || !mainWindow.allowViewSwitch()) {
            return false
        }
        rightPanel.selectMissionTab()
        _planMasterController.userSelectedManualCreation = true
        return true
    }

    function _beginQuickRoute(sides) {
        if (_quickEditorOpen && _shapeSides === sides) {
            _quickEditorOpen = false
            return
        }
        if (!_canInsert || !_activateMissionTool()) {
            return
        }
        _addWaypointOnClick = false
        _addROIOnClick = false
        _shapeSides = sides
        _quickEditorOpen = true
        if (width < ScreenTools.defaultFontPixelWidth * 100) {
            rightPanel._closePanel()
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: _root.visible && (_addWaypointOnClick || _addROIOnClick || _quickEditorOpen)
        onActivated: {
            _addWaypointOnClick = false
            _addROIOnClick = false
            _quickEditorOpen = false
        }
    }

    function _insertQuickRoute(coordinates, altitude) {
        if (!_canInsert || !_activateMissionTool() || coordinates.length === 0) {
            return
        }
        for (const coordinate of coordinates) {
            if (!coordinate.isValid) {
                return
            }
        }
        _recordInsertion(() => {
            for (const coordinate of coordinates) {
                const item = _missionController.insertSimpleMissionItem(coordinate, _missionController.currentPlanViewVIIndex + 1, true)
                if (item && item.isSimpleItem && item.specifiesAltitude) {
                    item.altitude.value = altitude
                }
            }
        })
        _quickEditorOpen = false
        _planMasterController.fitViewportToItems()
    }

    function mapCenter() {
        var coordinate = editorMap.center
        coordinate.latitude  = coordinate.latitude.toFixed(_decimalPlaces)
        coordinate.longitude = coordinate.longitude.toFixed(_decimalPlaces)
        coordinate.altitude  = coordinate.altitude.toFixed(_decimalPlaces)
        return coordinate
    }

    function _onEditorMapClicked(mouse) {
        // In the floating layout, disabled controls or gaps must not place Home or a mission item.
        if (_floatingChrome) {
            const overlays = [planToolBar, routeToolbar, rightPanel.expanded ? rightPanel : null, quickEditor, summaryBar, missionStatus]
            for (const overlay of overlays) {
                if (overlay && overlay.visible) {
                    const point = overlay.mapFromItem(editorMap, mouse.x, mouse.y)
                    if (point.x >= 0 && point.y >= 0 && point.x < overlay.width && point.y < overlay.height) {
                        return
                    }
                }
            }
        }

        // Take focus to close any previous editing
        editorMap.focus = true

        if (!mainWindow.allowViewSwitch()) {
            return
        }
        var coordinate = editorMap.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
        if (!coordinate.isValid) {
            return
        }
        coordinate.latitude = coordinate.latitude.toFixed(_decimalPlaces)
        coordinate.longitude = coordinate.longitude.toFixed(_decimalPlaces)
        coordinate.altitude = coordinate.altitude.toFixed(_decimalPlaces)

        switch (_editingLayer) {
        case _layerPlan:
            planMasterController.editPlanHome(coordinate)
            break
        case _layerMission:
            if (_addROIOnClick) {
                _addROIOnClick = false
                if (_missionController.isROIActive) {
                    var pos = Qt.point(mouse.x, mouse.y)
                    // For some strange reason using mainWindow in mapToItem doesn't work, so we use globals.parent instead which also gets us mainWindow
                    pos = editorMap.mapToItem(globals.parent, pos)
                    var dropPanel = insertOrCancelROIDropPanelComponent.createObject(mainWindow, { mapClickCoord: coordinate, clickRect: Qt.rect(pos.x, pos.y, 0, 0) })
                    dropPanel.open()
                } else {
                    insertROIAfterCurrent(coordinate)
                }
            } else if (_addWaypointOnClick) {
                insertSimpleItemAfterCurrent(coordinate)
            }
            break
        case _layerRally:
            if (_rallyPointController.supported) {
                _rallyPointController.addPoint(coordinate)
            }
            break
        }
    }

    function _onMapItemSelected(sequenceNumber) {
        if (!mainWindow.allowViewSwitch()) {
            return
        }
        _missionController.setCurrentPlanViewSeqNum(sequenceNumber, false)
        rightPanel.showItemInspector()
    }

    MapFitFunctions {
        id: mapFitFunctions
        map: editorMap
        usePlannedHomePosition: true
        planMasterController: _planMasterController
    }

    PlanMasterController {
        id: planMasterController
        flyView: false

        function editPlanHome(coordinate) {
            const home = _missionController.plannedHomePosition
            _root._applyPositionEdit(null, "home", QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, home.altitude), NaN, false)
        }

        function editPlanCoordinate(item, coordinate, field, previousAltitude) {
            if (item) {
                _root._applyPositionEdit(item, field, coordinate, previousAltitude, false)
            }
        }

        function editPlanHomeHeading(heading) {
            const previous = _missionController.plannedHomeHeading
            _missionController.setPlannedHomeHeading(heading)
            if (!Object.is(previous, _missionController.plannedHomeHeading)) {
                _root._rememberUndo(() => _missionController.setPlannedHomeHeading(previous))
            }
        }

        Component.onCompleted: {
            _planMasterController.start()
            _missionController.setCurrentPlanViewSeqNum(0, true)
        }

        function waitingOnIncompleteDataMessage(save) {
            var saveOrUpload = save ? qsTr("Save") : qsTr("Upload")
            QGroundControl.showMessageDialog(_root, qsTr("Unable to %1").arg(saveOrUpload), qsTr("Plan has incomplete items. Complete all items and %1 again.").arg(saveOrUpload))
        }

        function waitingOnTerrainDataMessage(save) {
            var saveOrUpload = save ? qsTr("Save") : qsTr("Upload")
            QGroundControl.showMessageDialog(_root, qsTr("Unable to %1").arg(saveOrUpload), qsTr("Plan is waiting on terrain data from server for correct altitude values."))
        }

        function checkReadyForSaveUpload(save) {
            if (readyForSaveState() == VisualMissionItem.NotReadyForSaveData) {
                waitingOnIncompleteDataMessage(save)
                return false
            } else if (readyForSaveState() == VisualMissionItem.NotReadyForSaveTerrain) {
                waitingOnTerrainDataMessage(save)
                return false
            }
            return true
        }

        function upload() {
            if (!checkReadyForSaveUpload(false /* save */)) {
                return
            }
            switch (_missionController.sendToVehiclePreCheck()) {
                case MissionController.SendToVehiclePreCheckStateOk: sendToVehicle()
                    break
                case MissionController.SendToVehiclePreCheckStateActiveMission: QGroundControl.showMessageDialog(_root, qsTr("Send To Vehicle"), qsTr("Current mission must be paused prior to uploading a new Plan"))
                    break
                case MissionController.SendToVehiclePreCheckStateFirwmareVehicleMismatch: QGroundControl.showMessageDialog(_root, qsTr("Plan Upload"),
                                                 qsTr("This Plan was created for a different firmware or vehicle type than the firmware/vehicle type of vehicle you are uploading to. " +
                                                      "This can lead to errors or incorrect behavior. " +
                                                      "It is recommended to recreate the Plan for the correct firmware/vehicle type.\n\n" +
                                                      "Click 'Ok' to upload the Plan anyway."),
                                                 Dialog.Ok | Dialog.Cancel,
                                                 function() { _planMasterController.sendToVehicle() })
                    break
            }
        }

        function loadFromSelectedFile() {
            fileDialog.title =          qsTr("Select Plan File")
            fileDialog.planFiles =      true
            fileDialog.nameFilters =    _planMasterController.loadNameFilters
            fileDialog.openForLoad()
        }

        function importKmlFromSelectedFile() {
            fileDialog.title =          qsTr("Import KML Route")
            fileDialog.planFiles =      false
            fileDialog.nameFilters =    [qsTr("KML Files (*.kml)"), qsTr("All Files (*)")]
            fileDialog.openForLoad()
        }

        function saveToSelectedFile() {
            if (!checkReadyForSaveUpload(true /* save */)) {
                return
            }
            fileDialog.title =          qsTr("Save Plan")
            fileDialog.planFiles =      true
            fileDialog.nameFilters =    _planMasterController.saveNameFilters
            fileDialog.openForSave()
        }

        // Once the panel has moved to the tab of the new items, which it does later: the mission status of the
        // Mission tab takes part of the map
        function fitViewportToItems() {
            Qt.callLater(() => mapFitFunctions.fitMapViewportToMissionItems())
        }

        function saveKmlToSelectedFile() {
            if (!checkReadyForSaveUpload(true /* save */)) {
                return
            }
            fileDialog.title =          qsTr("Save KML")
            fileDialog.planFiles =      false
            fileDialog.nameFilters =    ShapeFileHelper.fileDialogKMLFilters
            fileDialog.openForSave()
        }
    }

    Connections {
        target: _missionController

        function onVisualItemsReset() {
            _routeUndo = []
            _dragEdit = null
        }

        function onNewItemsFromVehicle() {
            if (_visualItems && _visualItems.count !== 1) {
                _planMasterController.fitViewportToItems()
            }
            _missionController.setCurrentPlanViewSeqNum(0, true)
        }
    }

    function _splitCurrentLeg(coordinate) {
        if (!mainWindow.allowViewSwitch()) {
            return
        }
        _recordInsertion(() => _missionController.insertSimpleMissionItem(coordinate, _missionController.currentPlanViewVIIndex, true))
    }

    function insertSimpleItemAfterCurrent(coordinate) {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertSimpleMissionItem(coordinate, nextIndex, true))
    }

    function insertROIAfterCurrent(coordinate) {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertROIMissionItem(coordinate, nextIndex, true))
    }

    function insertCancelROIAfterCurrent() {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertCancelROIMissionItem(nextIndex, true))
    }

    function insertComplexItemAfterCurrent(complexItemName) {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertComplexMissionItem(complexItemName, mapCenter(), nextIndex, true))
    }

    function insertTakeoffItemAfterCurrent() {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertTakeoffItem(mapCenter(), nextIndex, true))
    }

    function insertVTOLMulticopterTakeoffItemAfterCurrent() {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertVTOLMulticopterTakeoffItem(mapCenter(), nextIndex, true))
    }

    function insertLandItemAfterCurrent() {
        var nextIndex = _missionController.currentPlanViewVIIndex + 1
        _recordInsertion(() => _missionController.insertLandItem(mapCenter(), nextIndex, true))
    }

    function _landButtonText() {
        // Must mirror MissionController::insertLandItem: only fixed-wing/VTOL get landing patterns
        if (!_planMasterController.controllerVehicle.fixedWing && !_planMasterController.controllerVehicle.vtol) {
            return qsTr("Return")
        }
        if (_missionController.isInsertLandValid && _missionController.hasLandItem) {
            return qsTr("Alt Land")
        }
        return qsTr("Land")
    }

    QGCFileDialog {
        id: fileDialog
        folder: _appSettings ? _appSettings.missionSavePath : ""

        property bool planFiles: true    ///< true: working with plan files, false: working with kml file

        onAcceptedForSave: (file) => {
            if (planFiles) {
                if (_planMasterController.saveToFile(file)) {
                    close()
                }
            } else {
                _planMasterController.saveToKml(file)
                close()
            }
        }

        onAcceptedForLoad: (file) => {
            _planMasterController.loadFromFile(file)
            _planMasterController.fitViewportToItems()
            _missionController.setCurrentPlanViewSeqNum(0, true)
            close()
        }
    }

    PlanViewToolBar {
        id: planToolBar
        anchors.top: parent.top
        anchors.topMargin: _floatingChrome ? _toolsMargin * 2 : 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: _floatingChrome ? (_navInset - _edgeInset) / 2 : 0
        width: _floatingChrome ? Math.min(Math.max(0, _root.width - _navInset - _edgeInset - _toolsMargin * 4), preferredWidth) : parent.width
        z: QGroundControl.zOrderWidgets + 2
        floatingChrome: _floatingChrome
        planMasterController: _planMasterController
        simSpawnCenter: function() { return (geoMap && geoMap.center) ? geoMap.center : null }
        statusHint: {
            if (_editingLayer === _layerPlan) {
                if (_missionController.homePositionFromVehicle) {
                    return qsTr("Home is set from the vehicle and can't be moved")
                }
                return _missionController.homePositionSet ? qsTr("Click in map to move Home") : qsTr("Click in map to set Home")
            }
            if (_editingLayer === _layerRally) {
                return qsTr("Click in map to add rally points")
            }
            return ""
        }
    }

    Item {
        id: mainPlanViewArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: _floatingChrome ? parent.top : planToolBar.bottom
        anchors.bottom: parent.bottom

        PlanViewGeoMap {
            id: geoMap
            objectName: "planView_map"
            anchors.fill: parent
            planMasterController: _root._planMasterController
            centerViewport: _root._centerViewport
            missionOpacity: _root._editingLayer == _root._layerMission ? 1 : _root._nonInteractiveOpacity
            missionInteractive: _root._editingLayer == _root._layerMission
            homeInteractive: _root._editingLayer == _root._layerPlan
            rallyOpacity: _root._editingLayer == _root._layerRally ? 1 : _root._nonInteractiveOpacity
            rallyInteractive: _root._editingLayer == _root._layerRally
            fenceOpacity: _root._editingLayer == _root._layerFence ? 1 : _root._nonInteractiveOpacity
            fenceInteractive: _root._editingLayer == _root._layerFence
            showControls: true
            showScale: true
            controlsLeftMargin: _floatingChrome ? _navInset + _toolsMargin : _root._leftToolWidth + _root._toolsMargin
            controlsTopMargin: _floatingChrome ? _overlayTop + _toolsMargin : _root._toolsMargin

            onMapClicked: (mouse) => {
                if (!geoMap.tracingMissionItemArea) {
                    _root._onEditorMapClicked(mouse)
                }
            }
            onItemSelected: (sequenceNumber) => _root._onMapItemSelected(sequenceNumber)
            onSplitRequested: (coordinate) => _root._splitCurrentLeg(coordinate)
            onHomeDragged: (coordinate) => _root._applyPositionEdit(null, "home", coordinate, NaN, true)
            onWaypointDragged: (item, coordinate, launchPosition) => {
                if (item) {
                    const field = launchPosition ? "launchCoordinate" : "coordinate"
                    const position = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, item[field].altitude)
                    _root._applyPositionEdit(item, field, position, NaN, true)
                }
            }
            onWaypointDragFinished: _root._finishPositionDrag()
            onBreachReturnPointSelected: rightPanel.showBreachReturnPoint()
            onFenceSelected: rightPanel.showFenceInspector()
        }

        //-----------------------------------------------------------
        // Left tool strip
        ToolStrip {
            id: toolStrip
            anchors.margins: _toolsMargin
            anchors.left: parent.left
            anchors.top: parent.top
            z: QGroundControl.zOrderWidgets
            maxHeight: parent.height - toolStrip.y
            visible: !_floatingChrome && _editingLayer == _layerMission

            property bool _isMissionLayer: _editingLayer == _layerMission

            Binding {
                target: waypointButton
                property: "checked"
                value: _addWaypointOnClick
            }

            Binding {
                target: roiButton
                property: "checked"
                value: _addROIOnClick
            }

            ToolStripActionList {
                id: toolStripActionList
                model: [
                    ToolStripAction {
                        objectName: "planToolStrip_takeoffButton"
                        text: qsTr("Takeoff")
                        iconSource: "/res/takeoff.svg"
                        enabled: _missionController.isInsertTakeoffValid
                        visible: toolStrip._isMissionLayer && !_planMasterController.controllerVehicle.rover
                        dropPanelComponent: _planMasterController.controllerVehicle.supports.vtolMulticopterTakeoff
                                            ? vtolTakeoffDropPanel
                                            : null
                        onTriggered: {
                            insertTakeoffItemAfterCurrent()
                        }
                    },
                    ToolStripAction {
                        objectName: "planToolStrip_patternButton"
                        text: _singleComplexItem ? _missionController.complexMissionItems[0].translatedName : qsTr("Pattern")
                        iconSource: "/qmlimages/MapDrawShape.svg"
                        enabled: _missionController.flyThroughCommandsAllowed
                        visible: toolStrip._isMissionLayer
                        dropPanelComponent: _singleComplexItem ? undefined : patternDropPanel
                        onTriggered: {
                            if (_singleComplexItem) {
                                insertComplexItemAfterCurrent(_missionController.complexMissionItems[0].canonicalName)
                            }
                        }
                    },
                    ToolStripAction {
                        id: waypointButton
                        objectName: "planToolStrip_waypointButton"
                        text: qsTr("Waypoint")
                        iconSource: "/res/waypoint.svg"
                        enabled: _missionController.flyThroughCommandsAllowed
                        visible: toolStrip._isMissionLayer
                        checkable: true
                        onTriggered: {
                            _addWaypointOnClick = !_addWaypointOnClick
                            if (_addWaypointOnClick) {
                                _addROIOnClick = false
                                // Arming an insert tool leaves template-creation mode, otherwise
                                // map clicks keep moving the home position instead of inserting
                                _planMasterController.userSelectedManualCreation = true
                            }
                        }
                    },
                    ToolStripAction {
                        id: roiButton
                        objectName: "planToolStrip_roiButton"
                        text: _missionController.isROIActive ? qsTr("Cancel ROI") : qsTr("ROI")
                        iconSource: "/qmlimages/roi.svg"
                        enabled: _missionController.isInsertROIValid
                        visible: toolStrip._isMissionLayer && _planMasterController.controllerVehicle.supports.roiMode
                        checkable: true
                        onTriggered: {
                            _addROIOnClick = !_addROIOnClick
                            if (_addROIOnClick) {
                                _addWaypointOnClick = false
                                _planMasterController.userSelectedManualCreation = true
                            }
                        }
                    },
                    ToolStripAction {
                        objectName: "planToolStrip_landButton"
                        text: _landButtonText()
                        iconSource: "/res/rtl.svg"
                        enabled: _missionController.isInsertLandValid
                        visible: toolStrip._isMissionLayer
                        onTriggered: {
                            insertLandItemAfterCurrent()
                        }
                    },
                    ToolStripAction {
                        text: qsTr("Stats")
                        iconSource: "/res/chevron-double-right.svg"
                        visible: missionStatus.hidden && QGroundControl.corePlugin.options.showMissionStatus
                        onTriggered: missionStatus.showMissionStatus()
                    }
                ]
            }

            model: _floatingChrome ? [] : toolStripActionList.model
        }

        Rectangle {
            id: routeToolbar
            objectName: "smartPlanRouteToolbar"
            anchors.top: parent.top
            anchors.topMargin: planToolBar.y + planToolBar.height + _toolsMargin
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: _floatingChrome ? (_navInset - _edgeInset) / 2 : 0
            visible: _floatingChrome
            z: QGroundControl.zOrderWidgets + 1
            width: Math.max(0, Math.min(routeActions.implicitWidth + _unit * 0.75, parent.width - _navInset - _edgeInset - _toolsMargin * 4))
            height: _unit * 3.15
            radius: ScreenTools.cardBorderRadius
            color: qgcPal.windowTransparent
            border.color: qgcPal.borderSubtle

            DeadMouseArea { anchors.fill: parent }

            Flickable {
                anchors.fill: parent
                anchors.margins: _unit * 0.3
                contentWidth: routeActions.implicitWidth
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                RowLayout {
                    id: routeActions
                    height: parent.height
                    spacing: ScreenTools.defaultFontPixelWidth * 0.35

                    PlanRouteButton {
                        objectName: "smartPlanHome"
                        label: qsTr("Home")
                        symbol: "H"
                        selected: _editingLayer === _layerPlan
                        onClicked: {
                            _quickEditorOpen = false
                            _addWaypointOnClick = false
                            _addROIOnClick = false
                            rightPanel.selectPlanTab()
                        }
                    }
                    PlanRouteButton {
                        objectName: "smartPlanMission"
                        visible: _editingLayer !== _layerMission
                        enabled: _missionController.homePositionSet
                        label: qsTranslate("PlanPanelTabBar", "Mission")
                        source: "/qmlimages/Plan.svg"
                        onClicked: _activateMissionTool()
                    }
                    PlanRouteButton {
                        objectName: "planToolStrip_waypointButton"
                        label: qsTr("Waypoint")
                        source: "/res/waypoint.svg"
                        enabled: _canInsert
                        selected: _addWaypointOnClick
                        onClicked: {
                            if (_activateMissionTool()) {
                                _quickEditorOpen = false
                                _addROIOnClick = false
                                _addWaypointOnClick = !_addWaypointOnClick
                            }
                        }
                    }
                    PlanRouteButton {
                        objectName: "smartPlanQuickPoint"
                        label: qsTr("Quick point")
                        symbol: "+"
                        enabled: _canInsert
                        selected: _quickEditorOpen && _shapeSides === 0
                        onClicked: _beginQuickRoute(0)
                    }
                    Repeater {
                        model: [ { sides: 3, symbol: "△", label: qsTr("Triangle") },
                                 { sides: 4, symbol: "□", label: qsTr("Rectangle") },
                                 { sides: 6, symbol: "⬡", label: qsTr("Hexagon") } ]
                        PlanRouteButton {
                            required property var modelData
                            objectName: "smartPlanShape_" + modelData.sides
                            enabled: _canInsert
                            label: modelData.label
                            symbol: modelData.symbol
                            selected: _quickEditorOpen && _shapeSides === modelData.sides
                            onClicked: _beginQuickRoute(modelData.sides)
                        }
                    }
                    Repeater {
                        model: toolStripActionList.model
                        PlanRouteButton {
                            required property var modelData
                            objectName: modelData.objectName
                            visible: modelData !== waypointButton && modelData.objectName !== "" && modelData.visible
                            enabled: modelData.enabled && !_planMasterController.syncInProgress
                            label: modelData.text
                            source: modelData.iconSource
                            selected: modelData.checked
                            onClicked: {
                                if (!mainWindow.allowViewSwitch()) {
                                    return
                                }
                                _quickEditorOpen = false
                                if (modelData !== roiButton) {
                                    _addWaypointOnClick = false
                                    _addROIOnClick = false
                                }
                                if (modelData.dropPanelComponent) {
                                    routePopupLoader.sourceComponent = modelData.dropPanelComponent
                                    routePopup.open()
                                } else {
                                    modelData.triggered(this)
                                }
                            }
                        }
                    }
                    PlanRouteButton {
                        objectName: "smartPlanUndo"
                        label: qsTr("Undo")
                        symbol: "↶"
                        enabled: _canUndoRoute
                        ToolTip.visible: hovered && enabled
                        ToolTip.text: qsTr("Undo (Ctrl+Z)")
                        onClicked: _undoRouteEdit()
                    }
                }
            }
        }

        Popup {
            id: routePopup
            parent: mainPlanViewArea
            x: Math.max(_toolsMargin, Math.min(routeToolbar.x + routeToolbar.width - width, parent.width - width - _toolsMargin))
            y: routeToolbar.y + routeToolbar.height + _toolsMargin
            modal: true
            focus: true
            padding: _unit * 0.5
            implicitWidth: routePopupLoader.item ? routePopupLoader.item.implicitWidth + padding * 2 : _unit * 10
            implicitHeight: routePopupLoader.item ? routePopupLoader.item.implicitHeight + padding * 2 : _unit * 3
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            function hide() { close() }
            background: Rectangle {
                radius: ScreenTools.cardBorderRadius
                color: qgcPal.windowCard
                border.color: qgcPal.borderSubtle
            }
            contentItem: Loader {
                id: routePopupLoader
                property var dropPanel: routePopup
            }
            onClosed: routePopupLoader.sourceComponent = undefined
        }

        PlanRouteQuickEditor {
            id: quickEditor
            anchors.left: parent.left
            anchors.leftMargin: _navInset + _toolsMargin * 2
            anchors.bottom: summaryBar.top
            anchors.bottomMargin: _toolsMargin
            width: Math.max(0, Math.min(ScreenTools.defaultFontPixelWidth * 35, parent.width - _navInset - _edgeInset - _toolsMargin * 4))
            maxHeight: Math.max(_unit * 4, summaryBar.y - _overlayTop - _toolsMargin * 2)
            visible: _floatingChrome && _quickEditorOpen && _editingLayer === _layerMission
            z: QGroundControl.zOrderWidgets + 1
            missionController: _root._missionController
            shapeSides: _root._shapeSides
            canInsert: _root._canInsert
            onCloseRequested: _quickEditorOpen = false
            onAddRequested: (coordinates, altitude) => _root._insertQuickRoute(coordinates, altitude)
        }

        Loader {
            id: planSimControlLoader
            active: _floatingChrome && typeof simulationManager !== "undefined" && simulationManager !== null
            source: "qrc:/Custom/qml/QGroundControl/Controls/SimControlPill.qml"
            anchors.top: routeToolbar.bottom
            anchors.topMargin: _toolsMargin
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: (_navInset - _edgeInset) / 2
            z: QGroundControl.zOrderWidgets + 2
            onLoaded: {
                if (item) {
                    item.inPlanView = true
                    item.planController = Qt.binding(() => _root._planMasterController)
                    item.switchToFlyRequested.connect(function() {
                        mainWindow.showFlyView()
                    })
                }
            }
        }

        PlanViewRightPanel {
            id: rightPanel
            parentWidth: parent.width
            parentHeight: parent.height
            defaultWidth: _rightPanelWidth
            defaultTop: _floatingChrome ? Math.max(_overlayTop + _toolsMargin, parent.height * 0.16) : 0
            safeLeft: _floatingChrome ? _navInset + _toolsMargin : 0
            safeTop: _floatingChrome ? _overlayTop + _toolsMargin : 0
            safeBottom: _floatingChrome ? Math.max(summaryBar.height + _toolsMargin * 3, parent.height * 0.10) : 0
            floatingChrome: _floatingChrome
            edgeInset: _floatingChrome ? _edgeInset + _toolsMargin * 2 : 0
            z: QGroundControl.zOrderWidgets
            planMasterController: _planMasterController
            editorMap: _root.editorMap
            onEditingLayerChangeRequested: (layer) => {
                _editingLayer = layer
                if (layer !== _layerMission) {
                    _quickEditorOpen = false
                    _addWaypointOnClick = false
                    _addROIOnClick = false
                }
            }
        }

        Rectangle {
            id: summaryBar
            objectName: "smartPlanSummaryBar"
            visible: _floatingChrome
            anchors.bottom: parent.bottom
            anchors.bottomMargin: _toolsMargin * 2
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: (_navInset - _edgeInset) / 2
            width: Math.max(0, Math.min(parent.width - _navInset - _edgeInset - _toolsMargin * 4, ScreenTools.defaultFontPixelWidth * 116))
            height: summaryLayout.implicitHeight + _unit * 0.8
            radius: ScreenTools.cardBorderRadius
            color: qgcPal.windowTransparent
            border.color: qgcPal.borderSubtle
            z: QGroundControl.zOrderWidgets + 1

            DeadMouseArea { anchors.fill: parent }

            GridLayout {
                id: summaryLayout
                anchors.fill: parent
                anchors.margins: _unit * 0.4
                columns: summaryBar.width >= ScreenTools.defaultFontPixelWidth * 92 ? 2 : 1
                columnSpacing: _unit * 0.6
                rowSpacing: _unit * 0.35

                GridLayout {
                    Layout.fillWidth: true
                    columns: summaryBar.width >= ScreenTools.defaultFontPixelWidth * 50 ? 4 : 2
                    columnSpacing: _unit * 0.5
                    rowSpacing: _unit * 0.3
                    Repeater {
                        model: [
                            { label: qsTr("Mission items"), value: String(Math.max(0, _visualItems.count - 1)) },
                            { label: qsTr("Total distance"), value: isNaN(_missionController.missionPlannedDistance) ? "--" : QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnitsString(_missionController.missionPlannedDistance) },
                            { label: qsTr("Estimated time"), value: Logic.formatDuration(_missionController.missionTime) },
                            { label: qsTr("Default altitude"), value: _appSettings.defaultMissionItemAltitude.valueString + " " + _appSettings.defaultMissionItemAltitude.units }
                        ]
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.minimumWidth: ScreenTools.defaultFontPixelWidth * 4
                            spacing: 1
                            QGCLabel { Layout.fillWidth: true; text: modelData.label; color: qgcPal.textSecondary; font.pointSize: ScreenTools.defaultFontPointSize; elide: Text.ElideRight }
                            QGCLabel { Layout.fillWidth: true; text: modelData.value; font.bold: true; elide: Text.ElideRight }
                        }
                    }
                }

                GridLayout {
                    columns: summaryBar.width >= ScreenTools.defaultFontPixelWidth * 50 ? 4 : 2
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    rowSpacing: _unit * 0.3
                    columnSpacing: ScreenTools.defaultFontPixelWidth * 0.5

                    QGCButton {
                        objectName: "smartPlanStatsToggle"
                        text: qsTr("Stats")
                        small: true
                        pointSize: ScreenTools.defaultFontPointSize
                        Layout.preferredHeight: _unit * 1.9
                        Layout.preferredWidth: Math.max(implicitWidth, ScreenTools.defaultFontPixelWidth * 8)
                        enabled: _missionController.containsItems
                        backgroundColor: _showDetailedStats ? qgcPal.accentSubtle : qgcPal.windowCard
                        onClicked: {
                            _showDetailedStats = !_showDetailedStats
                            if (_showDetailedStats) {
                                missionStatus.showMissionStatus()
                            }
                        }
                    }
                    QGCButton {
                        objectName: "planToolbar_saveButton"
                        small: true
                        pointSize: ScreenTools.defaultFontPointSize
                        Layout.preferredHeight: _unit * 1.9
                        Layout.preferredWidth: Math.max(implicitWidth, ScreenTools.defaultFontPixelWidth * 8)
                        text: qsTr("Save")
                        enabled: !_planMasterController.syncInProgress && (!_planMasterController.empty || (_missionController.homePositionSet &&
                            (isFinite(_missionController.plannedHomeHeading) || _planMasterController.currentPlanFile !== "")))
                        primary: _planMasterController.dirtyForSave
                        onClicked: planToolBar.savePlan()
                    }
                    QGCButton {
                        objectName: "smartPlanValidate"
                        small: true
                        pointSize: ScreenTools.defaultFontPointSize
                        Layout.preferredHeight: _unit * 1.9
                        Layout.preferredWidth: Math.max(implicitWidth, ScreenTools.defaultFontPixelWidth * 8)
                        text: qsTr("Validate")
                        enabled: !_planMasterController.empty && !_planMasterController.syncInProgress
                        onClicked: {
                            if (_planMasterController.checkReadyForSaveUpload(false)) {
                                QGroundControl.showMessageDialog(_root, qsTr("Validate"), qsTr("All mission items have the required planning data."))
                            }
                        }
                    }
                    QGCButton {
                        objectName: "planToolbar_uploadButton"
                        small: true
                        pointSize: ScreenTools.defaultFontPointSize
                        Layout.preferredHeight: _unit * 1.9
                        Layout.preferredWidth: Math.max(implicitWidth, ScreenTools.defaultFontPixelWidth * 8)
                        text: qsTr("Upload")
                        primary: true
                        enabled: !_planMasterController.offline && !_planMasterController.syncInProgress && !_planMasterController.empty
                        onClicked: planToolBar.uploadPlan()
                    }
                }
            }
        }

        RowLayout {
            id: missionStatus
            anchors.margins: _toolsMargin
            anchors.left: _calcLeftAnchor()
            anchors.right: rightPanel.pinned ? rightPanel.left : parent.right
            // Keeps clear of the panel's open/close button, which shares the bottom edge of the map
            anchors.rightMargin: rightPanel.pinned ? _toolsMargin + rightPanel.toggleWidth : _edgeInset + _toolsMargin * 2
            anchors.bottom: _floatingChrome ? summaryBar.top : parent.bottom
            anchors.leftMargin: _floatingChrome ? _navInset + _toolsMargin : _toolsMargin
            spacing: 0
            visible: (!_floatingChrome || _showDetailedStats) && !hidden && _editingLayer == _layerMission && QGroundControl.corePlugin.options.showMissionStatus

            readonly property bool hidden: _planViewSettings.showMissionItemStatus.rawValue ? false : true

            function showMissionStatus() {
                _planViewSettings.showMissionItemStatus.rawValue = true
            }

            function _calcLeftAnchor() {
                let bottomOfToolStrip = toolStrip.y + toolStrip.height
                let largestStatsHeight = Math.max(terrainStatus.height, missionStats.height)
                if (!_floatingChrome && bottomOfToolStrip + largestStatsHeight > parent.height - missionStatus.anchors.margins) {
                    return toolStrip.right
                }
                return parent.left
            }

            function _toggleMissionStatusVisibility() {
                const nextVisible = !_planViewSettings.showMissionItemStatus.rawValue
                _planViewSettings.showMissionItemStatus.rawValue = nextVisible
                if (!nextVisible) {
                    _showDetailedStats = false
                }
            }

            ColumnLayout {
                id: missionStatsButtonLayout
                Layout.alignment: Qt.AlignBottom
                spacing: 0

                property real _buttonImplicitWidth: ScreenTools.defaultFontPixelHeight * 1.5
                property real _buttonImageMargins: _buttonImplicitWidth * 0.15

                Rectangle {
                    id: terrainButton
                    implicitWidth: missionStatsButtonLayout._buttonImplicitWidth
                    implicitHeight: implicitWidth
                    color: checked ? QGroundControl.globalPalette.accent : QGroundControl.globalPalette.windowCard

                    property bool checked: true

                    QGCColoredImage {
                        anchors.margins: missionStatsButtonLayout._buttonImageMargins
                        anchors.fill: parent
                        source: "/res/terrain.svg"
                        color: parent.checked ? QGroundControl.globalPalette.accentText : QGroundControl.globalPalette.textPrimary
                    }

                    QGCMouseArea {
                        anchors.fill: parent
                        onClicked: {
                            terrainButton.checked = true
                            missionStatsButton.checked = false
                        }
                    }
                }

                Rectangle {
                    id: missionStatsButton
                    implicitWidth: missionStatsButtonLayout._buttonImplicitWidth
                    implicitHeight: implicitWidth
                    color: checked ? QGroundControl.globalPalette.accent : QGroundControl.globalPalette.windowCard

                    property bool checked: false

                    QGCColoredImage {
                        anchors.margins: missionStatsButtonLayout._buttonImageMargins
                        anchors.fill: parent
                        source: "/res/sliders.svg"
                        color: parent.checked ? QGroundControl.globalPalette.accentText : QGroundControl.globalPalette.textPrimary
                    }

                    QGCMouseArea {
                        anchors.fill: parent
                        onClicked: {
                            missionStatsButton.checked = true
                            terrainButton.checked = false
                        }
                    }
                }

                Rectangle {
                    id: bottomStatusOpenCloseButton
                    implicitWidth: missionStatsButtonLayout._buttonImplicitWidth
                    implicitHeight: implicitWidth
                    color: QGroundControl.globalPalette.windowCard

                    QGCColoredImage {
                        anchors.margins: missionStatsButtonLayout._buttonImageMargins
                        anchors.fill: parent
                        source: "/res/chevron-double-left.svg"
                        color: QGroundControl.globalPalette.textPrimary
                    }

                    QGCMouseArea {
                        anchors.fill: parent
                        onClicked: missionStatus._toggleMissionStatusVisibility()
                    }
                }
            }

            TerrainStatus {
                id: terrainStatus
                Layout.alignment: Qt.AlignBottom
                Layout.fillWidth: true
                height: ScreenTools.defaultFontPixelHeight * 7
                missionController: _missionController
                visible: terrainButton.checked
                onSetCurrentSeqNum: _missionController.setCurrentPlanViewSeqNum(seqNum, true)
            }

            MissionStats {
                id: missionStats
                Layout.alignment: Qt.AlignBottom
                Layout.fillWidth: true
                visible: missionStatsButton.checked
                planMasterController: _root._planMasterController
            }
        }
    }

    component PlanRouteButton: Button {
        id: routeButton
        property string label
        property string symbol: ""
        property url source
        property bool selected: false
        text: label
        hoverEnabled: true
        Layout.preferredWidth: Math.max(ScreenTools.defaultFontPixelWidth * 6, routeLabel.implicitWidth + ScreenTools.defaultFontPixelWidth)
        Layout.preferredHeight: _unit * 2.55
        padding: 0
        background: Rectangle {
            radius: ScreenTools.defaultBorderRadius
            color: routeButton.selected || routeButton.hovered || routeButton.down ? qgcPal.accentSubtle : "transparent"
            border.color: routeButton.selected ? qgcPal.accent : "transparent"
        }
        contentItem: Item {
            Column {
                anchors.centerIn: parent
                spacing: 2
                QGCColoredImage {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: _unit * 1.0
                    height: width
                    source: routeButton.source
                    color: routeButton.enabled ? (routeButton.selected ? qgcPal.accent : qgcPal.textPrimary) : qgcPal.textSecondary
                    visible: routeButton.symbol === ""
                }
                QGCLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: routeButton.symbol !== ""
                    text: routeButton.symbol
                    font.pointSize: ScreenTools.largeFontPointSize
                    color: routeButton.enabled ? qgcPal.textPrimary : qgcPal.textSecondary
                }
                QGCLabel {
                    id: routeLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: routeButton.label
                    font.pointSize: ScreenTools.smallFontPointSize
                    color: routeButton.enabled ? (routeButton.selected ? qgcPal.accent : qgcPal.textPrimary) : qgcPal.textSecondary
                }
            }
        }
    }

    // ToolStrip ToolStripDropPanel Components

    Component {
        id: patternDropPanel

        ColumnLayout {
            spacing: ScreenTools.defaultFontPixelWidth * 0.5

            QGCLabel { text: qsTr("Create complex pattern:") }

            Repeater {
                model: _missionController.complexMissionItems

                QGCButton {
                    text: modelData.translatedName
                    Layout.fillWidth: true

                    onClicked: {
                        insertComplexItemAfterCurrent(modelData.canonicalName)
                        dropPanel.hide()
                    }
                }
            }
        } // Column
    }

    Component {
        id: vtolTakeoffDropPanel

        ColumnLayout {
            spacing: ScreenTools.defaultFontPixelWidth * 0.5

            QGCLabel { text: qsTr("Choose takeoff mode:") }

            QGCButton {
                objectName: "planTakeoff_vtolButton"
                text: qsTr("VTOL takeoff")
                Layout.fillWidth: true
                primary: true

                onClicked: {
                    insertTakeoffItemAfterCurrent()
                    dropPanel.hide()
                }
            }

            QGCButton {
                objectName: "planTakeoff_mcButton"
                text: qsTr("Multicopter takeoff")
                Layout.fillWidth: true

                onClicked: {
                    insertVTOLMulticopterTakeoffItemAfterCurrent()
                    dropPanel.hide()
                }
            }
        }
    }

    Component {
        id: insertOrCancelROIDropPanelComponent

        DropPanel {
            id: insertOrCancelROIDropPanel
            onClosed: destroy()

            property var mapClickCoord

            sourceComponent: Component {
                ColumnLayout {
                    spacing: ScreenTools.defaultFontPixelWidth / 2

                    QGCButton {
                        Layout.fillWidth: true
                        text: qsTr("Insert ROI")

                        onClicked: {
                            insertOrCancelROIDropPanel.close()
                            insertROIAfterCurrent(mapClickCoord)
                        }
                    }

                    QGCButton {
                        Layout.fillWidth: true
                        text: qsTr("Insert Cancel ROI")

                        onClicked: {
                            insertOrCancelROIDropPanel.close()
                            insertCancelROIAfterCurrent()
                        }
                    }
                }
            }
        }
    }
}
