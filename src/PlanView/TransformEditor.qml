import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

Rectangle {
    id: _root

    required property var missionController

    property bool expanded: false
    property int activeTab: 0 // 0: Offset, 1: Reposition, 2: Rotate

    implicitWidth:   parent ? parent.width : ScreenTools.defaultFontPixelWidth * 28
    implicitHeight:  mainColumn.implicitHeight + (_margins * 2)
    height:          implicitHeight
    radius:          ScreenTools.cardBorderRadius
    color:           qgcPal.windowCard
    border.width:    1
    border.color:    expanded ? qgcPal.accent : qgcPal.borderSubtle

    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

    readonly property real _margins:        ScreenTools.defaultFontPixelWidth * 0.9
    readonly property real _spacing:        ScreenTools.defaultFontPixelHeight * 0.45
    readonly property real _textFieldWidth: Math.max(ScreenTools.defaultFontPixelWidth * 9,
                                                     Math.min(ScreenTools.defaultFontPixelWidth * 13, width * 0.48))
    readonly property bool _hasHome:        missionController ? missionController.plannedHomePosition.isValid : false
    readonly property bool _hasItems:       missionController ? missionController.containsItems : false

    QGCPalette { id: qgcPal; colorGroupEnabled: _root.enabled }

    TransformPositionController {
        id: positionController
        Component.onCompleted: {
            if (_hasHome) {
                coordinate = _root.missionController.plannedHomePosition
                initValues()
            }
        }
    }

    Connections {
        target: _root.missionController
        function onPlannedHomePositionChanged() {
            if (_root._hasHome) {
                positionController.coordinate = _root.missionController.plannedHomePosition
                positionController.initValues()
            }
        }
    }

    ColumnLayout {
        id:              mainColumn
        anchors.left:    parent.left
        anchors.right:   parent.right
        anchors.top:     parent.top
        anchors.margins: _root._margins
        spacing:         _root._spacing

        // ── Collapsible Header Row ──
        Rectangle {
            id:               headerRow
            objectName:       "transformEditor_toggle"
            Layout.fillWidth: true
            implicitHeight:   ScreenTools.defaultFontPixelHeight * 2.0
            radius:           ScreenTools.defaultBorderRadius
            color:            headerMouse.containsMouse ? qgcPal.accentSubtle : "transparent"

            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

            RowLayout {
                anchors.fill:        parent
                anchors.leftMargin:  ScreenTools.defaultFontPixelWidth * 0.4
                anchors.rightMargin: ScreenTools.defaultFontPixelWidth * 0.4
                spacing:             ScreenTools.defaultFontPixelWidth * 0.6

                QGCColoredImage {
                    Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 1.05
                    Layout.preferredHeight: Layout.preferredWidth
                    source:                 "/res/sliders.svg"
                    color:                  _root.expanded ? qgcPal.accent : qgcPal.textSecondary
                    fillMode:               Image.PreserveAspectFit
                }

                QGCLabel {
                    Layout.fillWidth: true
                    text:             qsTr("Transform Mission")
                    font.bold:        true
                    color:            _root.expanded ? qgcPal.accent : qgcPal.textPrimary
                    elide:            Text.ElideRight
                }

                QGCLabel {
                    visible:        !_root.expanded
                    text:           _root._hasItems ? qsTr("Offset · Rotate") : qsTr("添加航点后可用")
                    font.pointSize: ScreenTools.smallFontPointSize
                    color:          qgcPal.textSecondary
                    elide:          Text.ElideRight
                }

                QGCColoredImage {
                    Layout.preferredWidth:  ScreenTools.defaultFontPixelHeight * 0.7
                    Layout.preferredHeight: Layout.preferredWidth
                    source:                 "/qmlimages/arrow-down.png"
                    color:                  _root.expanded ? qgcPal.accent : qgcPal.textSecondary
                    fillMode:               Image.PreserveAspectFit
                    rotation:               _root.expanded ? 0 : -90
                    Behavior on rotation { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasing } }
                }
            }

            MouseArea {
                id:           headerMouse
                anchors.fill: parent
                enabled:      _root._hasItems || _root.expanded
                hoverEnabled: true
                cursorShape:  enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked:    _root.expanded = !_root.expanded
            }
        }

        // ── Expanded Inline Body ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: _root.expanded ? bodyColumn.implicitHeight : 0
            opacity: _root.expanded ? 1 : 0
            visible: Layout.preferredHeight > 0 || opacity > 0
            clip: true

            Behavior on Layout.preferredHeight { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter } }
            Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

            ColumnLayout {
                id: bodyColumn
                width: parent.width
                spacing: _root._spacing

            Rectangle {
                Layout.fillWidth: true
                height:           1
                color:            qgcPal.borderSubtle
            }

            // Segmented mode selector (Offset | Reposition | Rotate)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight:   segmentedRow.implicitHeight + 4
                radius:           ScreenTools.defaultBorderRadius
                color:            qgcPal.windowPanel
                border.width:     1
                border.color:     qgcPal.borderSubtle

                RowLayout {
                    id:              segmentedRow
                    anchors.fill:    parent
                    anchors.margins: 2
                    spacing:         2

                    Repeater {
                        model: [
                            { label: qsTr("Offset"),     index: 0, objName: "transformTab_offset" },
                            { label: qsTr("Reposition"), index: 1, objName: "transformTab_reposition" },
                            { label: qsTr("Rotate"),     index: 2, objName: "transformTab_rotate" }
                        ]

                        delegate: AbstractButton {
                            id:                 segBtn
                            required property var modelData
                            readonly property bool _active: _root.activeTab === modelData.index

                            objectName:         modelData.objName
                            Layout.fillWidth:   true
                            Layout.minimumWidth: 0
                            implicitHeight:     ScreenTools.defaultFontPixelHeight * 1.75
                            hoverEnabled:       true

                            background: Rectangle {
                                radius:       Math.max(4, ScreenTools.defaultBorderRadius - 2)
                                color:        segBtn._active ? qgcPal.accentSubtle : (segBtn.hovered ? qgcPal.windowCard : "transparent")
                                border.width: 1
                                border.color: segBtn._active ? qgcPal.accent : "transparent"
                                Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            }

                            contentItem: QGCLabel {
                                text:                segBtn.modelData.label
                                color:               segBtn._active ? qgcPal.accent : qgcPal.textSecondary
                                font.pointSize:      ScreenTools.smallFontPointSize
                                font.bold:           segBtn._active
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment:   Text.AlignVCenter
                                elide:               Text.ElideRight
                            }

                            onClicked: _root.activeTab = modelData.index
                        }
                    }
                }
            }

            QGCLabel {
                Layout.fillWidth: true
                wrapMode:         Text.WordWrap
                font.pointSize:   ScreenTools.smallFontPointSize
                color:            qgcPal.warningText
                text:             qsTr("Add mission items first to apply transforms.")
                visible:          !_root._hasItems
            }

            // ── 0: Offset Mission ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing:          _root._spacing
                visible:          _root.activeTab === 0

                LabelledFactTextField {
                    id:                      eastField
                    label:                   qsTr("East")
                    fact:                    positionController.offsetEast
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                }

                LabelledFactTextField {
                    id:                      northField
                    label:                   qsTr("North")
                    fact:                    positionController.offsetNorth
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                }

                LabelledFactTextField {
                    id:                      upField
                    label:                   qsTr("Up")
                    fact:                    positionController.offsetUp
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                }

                QGCCheckBox {
                    id:   offsetTakeoffCheck
                    text: qsTr("Also move takeoff items")
                }

                QGCCheckBox {
                    id:   offsetLandingCheck
                    text: qsTr("Also move landing items")
                }

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode:         Text.WordWrap
                    font.pointSize:   ScreenTools.smallFontPointSize
                    color:            qgcPal.textSecondary
                    text:             qsTr("Note: Home altitude is not modified.")
                }

                QGCButton {
                    objectName:       "transformApplyOffset"
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Apply Offset")
                    enabled:          _root._hasItems
                                      && !eastField.textField.validationError
                                      && !northField.textField.validationError
                                      && !upField.textField.validationError

                    onClicked: {
                        _root.missionController.offsetMission(
                            positionController.offsetEast.rawValue,
                            positionController.offsetNorth.rawValue,
                            positionController.offsetUp.rawValue,
                            offsetTakeoffCheck.checked,
                            offsetLandingCheck.checked
                        )
                    }
                }
            }

            // ── 1: Reposition Mission ──
            ColumnLayout {
                id:               repositionContent
                Layout.fillWidth: true
                spacing:          _root._spacing
                visible:          _root.activeTab === 1

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode:         Text.WordWrap
                    font.pointSize:   ScreenTools.smallFontPointSize
                    color:            qgcPal.warningText
                    text:             qsTr("Home position must be set to reposition the mission.")
                    visible:          !_root._hasHome
                }

                property bool _showGeographic: coordinateSystemCombo.currentIndex === 0
                property bool _showDMS:        coordinateSystemCombo.currentIndex === 1
                property bool _showUTM:        coordinateSystemCombo.currentIndex === 2
                property bool _showMGRS:       coordinateSystemCombo.currentIndex === 3
                property bool _showVehicle:    coordinateSystemCombo.currentIndex === 4

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing:          ScreenTools.defaultFontPixelHeight * 0.2

                    QGCLabel {
                        text:           qsTr("Coordinate System")
                        font.pointSize: ScreenTools.smallFontPointSize
                        color:          qgcPal.textSecondary
                    }

                    QGCComboBox {
                        id:               coordinateSystemCombo
                        Layout.fillWidth: true
                        model:            globals.activeVehicle
                                          ? [ qsTr("Geographic"), qsTr("Degrees Minutes Seconds"), qsTr("Universal Transverse Mercator"), qsTr("Military Grid Reference"), qsTr("Vehicle Position") ]
                                          : [ qsTr("Geographic"), qsTr("Degrees Minutes Seconds"), qsTr("Universal Transverse Mercator"), qsTr("Military Grid Reference") ]

                        Component.onCompleted: currentIndex = positionController.defaultCoordinateSystem
                    }
                }

                LabelledFactTextField {
                    id:                      latitudeField
                    label:                   qsTr("Latitude")
                    fact:                    positionController.latitude
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showGeographic
                }

                LabelledFactTextField {
                    id:                      longitudeField
                    label:                   qsTr("Longitude")
                    fact:                    positionController.longitude
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showGeographic
                }

                QGCButton {
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Move to Position")
                    enabled:          _root._hasHome && _root._hasItems && !latitudeField.textField.validationError && !longitudeField.textField.validationError
                    visible:          repositionContent._showGeographic
                    onClicked: {
                        positionController.setFromGeo()
                        _root.missionController.repositionMission(positionController.coordinate)
                    }
                }

                LabelledFactTextField {
                    id:                      latitudeDMSField
                    label:                   qsTr("Latitude")
                    fact:                    positionController.latitudeDMS
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showDMS
                }

                LabelledFactTextField {
                    id:                      longitudeDMSField
                    label:                   qsTr("Longitude")
                    fact:                    positionController.longitudeDMS
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showDMS
                }

                QGCButton {
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Move to Position")
                    enabled:          _root._hasHome && _root._hasItems
                    visible:          repositionContent._showDMS
                    onClicked: {
                        if (positionController.setFromDMS())
                            _root.missionController.repositionMission(positionController.coordinate)
                        else
                            QGroundControl.showMessageDialog(_root, qsTr("Move to Position"), qsTr("Invalid coordinate. Check the entered values and try again."))
                    }
                }

                LabelledFactTextField {
                    id:                      zoneField
                    label:                   qsTr("Zone")
                    fact:                    positionController.zone
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showUTM
                }

                LabelledFactComboBox {
                    label:            qsTr("Hemisphere")
                    fact:             positionController.hemisphere
                    indexModel:       false
                    Layout.fillWidth: true
                    visible:          repositionContent._showUTM
                }

                LabelledFactTextField {
                    id:                      eastingField
                    label:                   qsTr("Easting")
                    fact:                    positionController.easting
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showUTM
                }

                LabelledFactTextField {
                    id:                      northingField
                    label:                   qsTr("Northing")
                    fact:                    positionController.northing
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showUTM
                }

                QGCButton {
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Move to Position")
                    enabled:          _root._hasHome && _root._hasItems && !zoneField.textField.validationError && !eastingField.textField.validationError && !northingField.textField.validationError
                    visible:          repositionContent._showUTM
                    onClicked: {
                        if (positionController.setFromUTM())
                            _root.missionController.repositionMission(positionController.coordinate)
                        else
                            QGroundControl.showMessageDialog(_root, qsTr("Move to Position"), qsTr("Invalid coordinate. Check the entered values and try again."))
                    }
                }

                LabelledFactTextField {
                    id:                      mgrsField
                    label:                   qsTr("MGRS")
                    fact:                    positionController.mgrs
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                    visible:                 repositionContent._showMGRS
                }

                QGCButton {
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Move to Position")
                    enabled:          _root._hasHome && _root._hasItems && !mgrsField.textField.validationError
                    visible:          repositionContent._showMGRS
                    onClicked: {
                        if (positionController.setFromMGRS())
                            _root.missionController.repositionMission(positionController.coordinate)
                        else
                            QGroundControl.showMessageDialog(_root, qsTr("Move to Position"), qsTr("Invalid coordinate. Check the entered values and try again."))
                    }
                }

                QGCButton {
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Move to Vehicle Position")
                    enabled:          _root._hasHome && _root._hasItems
                    visible:          repositionContent._showVehicle
                    onClicked: {
                        positionController.setFromVehicle()
                        _root.missionController.repositionMission(positionController.coordinate)
                    }
                }
            }

            // ── 2: Rotate Mission ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing:          _root._spacing
                visible:          _root.activeTab === 2

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode:         Text.WordWrap
                    font.pointSize:   ScreenTools.smallFontPointSize
                    color:            qgcPal.warningText
                    text:             qsTr("Home position must be set to rotate the mission.")
                    visible:          !_root._hasHome
                }

                LabelledFactTextField {
                    id:                      degreesCWField
                    label:                   qsTr("Clockwise")
                    fact:                    positionController.rotateDegreesCW
                    textFieldPreferredWidth: _root._textFieldWidth
                    Layout.fillWidth:        true
                }

                QGCCheckBox {
                    id:   rotateTakeoffCheck
                    text: qsTr("Also move takeoff items")
                }

                QGCCheckBox {
                    id:   rotateLandingCheck
                    text: qsTr("Also move landing items")
                }

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode:         Text.WordWrap
                    font.pointSize:   ScreenTools.smallFontPointSize
                    color:            qgcPal.textSecondary
                    text:             qsTr("Note: Complex items are rotated by moving their reference coordinate: their geometry and orientation are not changed.")
                }

                QGCButton {
                    objectName:       "transformApplyRotate"
                    Layout.fillWidth: true
                    primary:          true
                    text:             qsTr("Apply Rotation")
                    enabled:          _root._hasHome && _root._hasItems && !degreesCWField.textField.validationError

                    onClicked: {
                        _root.missionController.rotateMission(
                            positionController.rotateDegreesCW.rawValue,
                            rotateTakeoffCheck.checked,
                            rotateLandingCheck.checked
                        )
                    }
                }
            }
            }
        }
    }
}
