/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick
import QtQuick.Shapes

import QGroundControl
import QGroundControl.Controls
import QGroundControl.GeoMap

/// Google Earth-style GeoMap camera controls: round 2D/3D mode toggle plus a
/// compass whose needle tracks the camera heading and tilts with the camera.
/// Used by every view that hosts a GeoMap; the host decides where it goes.
Row {
    id: root

    required property var geoMap

    spacing: ScreenTools.defaultFontPixelWidth / 2

    property bool showMapTypeSwitch: true

    readonly property var _camera: root.geoMap ? root.geoMap.camera : null
    readonly property real _diameter: ScreenTools.defaultFontPixelHeight * 2.25
    readonly property var _flightMapSettings: QGroundControl.settingsManager.flightMapSettings
    readonly property var _mapEngine: QGroundControl.mapEngineManager
    readonly property string _currentProvider: _flightMapSettings ? String(_flightMapSettings.mapProvider.rawValue) : ""
    readonly property string _currentMapType: _flightMapSettings ? String(_flightMapSettings.mapType.rawValue) : ""
    readonly property string _activeKind: {
        const t = _currentMapType.toLowerCase()
        if (t.indexOf("hybrid") !== -1) {
            return "hybrid"
        }
        if (t.indexOf("satellite") !== -1 || t.indexOf("imagery") !== -1) {
            return "satellite"
        }
        if (t.indexOf("road") !== -1 || t.indexOf("street") !== -1 || t === "vector") {
            return "road"
        }
        return ""
    }

    function _selectMapKind(kind) {
        if (!_flightMapSettings || !_mapEngine) {
            return
        }
        if (_currentProvider === "TianDiTu") {
            _flightMapSettings.mapType.rawValue = kind === "road" ? "Vector" : "Satellite"
            return
        }
        const types = _mapEngine.mapTypeList(_currentProvider)
        let match = ""
        for (let i = 0; i < types.length; i++) {
            const candidate = String(types[i])
            const lower = candidate.toLowerCase()
            if (kind === "road" && (lower.indexOf("road") !== -1 || lower.indexOf("street") !== -1)) {
                match = candidate
                break
            }
            if (kind === "satellite" && (lower.indexOf("satellite") !== -1 || lower.indexOf("imagery") !== -1)) {
                match = candidate
                break
            }
            if (kind === "hybrid" && lower.indexOf("hybrid") !== -1) {
                match = candidate
                break
            }
        }
        if (match !== "") {
            _flightMapSettings.mapType.rawValue = match
            return
        }
        // Fallback cleanly to Bing when current provider lacks this style (e.g., OSM has no Satellite, Esri has no Hybrid)
        _flightMapSettings.mapProvider.rawValue = "Bing"
        _flightMapSettings.mapType.rawValue = kind === "road" ? "Road" : (kind === "satellite" ? "Satellite" : "Hybrid")
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    Rectangle {
        objectName: "geoMapModeButton"

        // Shows the mode a click switches to (UI tests read this too)
        property string text: root._camera && root._camera.mode === GeoMapCamera.Mode2D ? qsTr("3D") : qsTr("2D")

        width: root._diameter
        height: root._diameter
        radius: root._diameter / 2
        color: modeMouseArea.pressed ? qgcPal.accent : (modeMouseArea.containsMouse ? qgcPal.accentSubtle : qgcPal.windowCard)
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        border.width: 1
        border.color: modeMouseArea.containsMouse ? qgcPal.accent : qgcPal.textSecondary
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

        QGCLabel {
            anchors.centerIn: parent
            text: parent.text
            font.bold: true
            color: modeMouseArea.pressed ? qgcPal.accentText : qgcPal.textPrimary
        }

        MouseArea {
            id: modeMouseArea
            anchors.fill: parent
            hoverEnabled: !ScreenTools.isMobile
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root._camera) {
                    root._camera.mode = (root._camera.mode === GeoMapCamera.Mode2D)
                        ? GeoMapCamera.Mode3D : GeoMapCamera.Mode2D
                }
            }
        }
        ToolTip.visible: modeMouseArea.containsMouse
        ToolTip.delay: 400
        ToolTip.text: root._camera && root._camera.mode === GeoMapCamera.Mode2D ? qsTr("切换到 3D 视角") : qsTr("切换到 2D 俯视视角")
    }

    Rectangle {
        objectName: "geoMapCompassButton"
        width: root._diameter
        height: root._diameter
        radius: root._diameter / 2
        color: compassMouseArea.pressed ? qgcPal.accent : (compassMouseArea.containsMouse ? qgcPal.accentSubtle : qgcPal.windowCard)
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        border.width: 1
        border.color: compassMouseArea.containsMouse ? qgcPal.accent : qgcPal.textSecondary
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

        // The face tilts with the camera like Google Earth, foreshortening
        // the needle as the view moves off top-down
        Item {
            id: compassFace
            anchors.fill: parent
            transform: Rotation {
                origin.x: compassFace.width / 2
                origin.y: compassFace.height / 2
                axis { x: 1; y: 0; z: 0 }
                angle: root._camera ? root._camera.tilt : 0
            }

            // Nested so the in-plane heading rotation applies before the tilt
            Item {
                id: needle
                anchors.fill: parent
                rotation: root._camera ? -root._camera.heading : 0

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    // North half uses the navigation accent; alarm colors remain reserved for faults.
                    ShapePath {
                        strokeWidth: 1
                        strokeColor: qgcPal.borderSubtle
                        fillColor: qgcPal.accent
                        startX: needle.width / 2
                        startY: needle.height * 0.14
                        PathLine { x: needle.width * 0.32; y: needle.height / 2 }
                        PathLine { x: needle.width * 0.68; y: needle.height / 2 }
                        PathLine { x: needle.width / 2; y: needle.height * 0.14 }
                    }

                    // South half
                    ShapePath {
                        strokeWidth: 1
                        strokeColor: qgcPal.borderSubtle
                        fillColor: qgcPal.textSecondary
                        startX: needle.width / 2
                        startY: needle.height * 0.86
                        PathLine { x: needle.width * 0.32; y: needle.height / 2 }
                        PathLine { x: needle.width * 0.68; y: needle.height / 2 }
                        PathLine { x: needle.width / 2; y: needle.height * 0.86 }
                    }
                }
            }
        }

        MouseArea {
            id: compassMouseArea
            anchors.fill: parent
            hoverEnabled: !ScreenTools.isMobile
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.geoMap) {
                    root.geoMap.animateHeadingToNorth()
                }
            }
        }
        ToolTip.visible: compassMouseArea.containsMouse
        ToolTip.delay: 400
        ToolTip.text: qsTr("重置地图正北朝向")
    }

    Rectangle {
        id: mapTypeSwitch
        objectName: "geoMapTypeSwitch"
        visible: root.showMapTypeSwitch
        width: mapTypeRow.implicitWidth + 6
        height: root._diameter
        radius: root._diameter / 2
        color: qgcPal.windowTransparent
        border.width: 1
        border.color: qgcPal.borderSubtle

        Row {
            id: mapTypeRow
            anchors.centerIn: parent
            spacing: 2

            Repeater {
                model: [
                    { kind: "road",      label: qsTr("Road") },
                    { kind: "satellite", label: qsTr("Satellite") },
                    { kind: "hybrid",    label: qsTr("Hybrid") }
                ]

                delegate: Rectangle {
                    id: segItem
                    required property var modelData
                    readonly property bool _active: root._activeKind === modelData.kind

                    objectName: "geoMapType_" + modelData.kind
                    visible: root._currentProvider !== "TianDiTu" || modelData.kind !== "hybrid"
                    width: visible ? Math.max(ScreenTools.defaultFontPixelWidth * 5.2, segLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.4) : 0
                    height: root._diameter - 6
                    radius: height / 2
                    color: segItem._active ? qgcPal.accentSubtle : (segMouse.containsMouse ? qgcPal.windowCard : "transparent")
                    border.width: 1
                    border.color: segItem._active ? qgcPal.accent : "transparent"
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                    QGCLabel {
                        id: segLabel
                        anchors.centerIn: parent
                        text: segItem.modelData.label
                        color: segItem._active ? qgcPal.accent : (segMouse.containsMouse ? qgcPal.textPrimary : qgcPal.textSecondary)
                        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                        font.bold: segItem._active
                        font.pointSize: ScreenTools.smallFontPointSize
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._selectMapKind(segItem.modelData.kind)
                    }

                    ToolTip {
                        id: segTip
                        visible: segMouse.containsMouse
                        delay: 400
                        text: root._currentProvider !== ""
                              ? qsTr("%1 · %2").arg(root._currentProvider).arg(segItem.modelData.label)
                              : segItem.modelData.label
                        background: Rectangle {
                            color: qgcPal.windowCard
                            border.color: qgcPal.borderSubtle
                            border.width: 1
                            radius: 6
                        }
                        contentItem: QGCLabel {
                            text: segTip.text
                            color: qgcPal.textPrimary
                            font.pointSize: ScreenTools.smallFontPointSize
                        }
                    }
                }
            }
        }
    }
}
