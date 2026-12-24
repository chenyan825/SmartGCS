import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// Drop-down menu with the position and edit-mode actions for a mission item.
Item {
    id: root

    required property var missionItem

    readonly property var _missionController: missionItem.masterController.missionController
    readonly property bool _waypointsOnlyMode: QGroundControl.corePlugin.options.missionWaypointsOnly
    readonly property bool canEditPosition: !missionItem.homePosition && missionItem.specifiesCoordinate &&
                                             !missionItem.masterController.syncInProgress
    readonly property var editablePosition: canEditPosition && !missionItem.isSimpleItem && missionItem.isSurveyItem
                                            ? missionItem.centerCoordinate : missionItem.coordinate

    function _applyPosition(coordinate, center, previousAltitude) {
        const field = center ? "centerCoordinate" : "coordinate"
        const plan = missionItem.masterController
        if (typeof plan.editPlanCoordinate === "function") {
            plan.editPlanCoordinate(missionItem, coordinate, field, previousAltitude)
        } else {
            missionItem[field] = coordinate
        }
    }

    function editPosition() {
        if (!canEditPosition || !mainWindow.allowViewSwitch()) {
            return
        }
        const center = missionItem.isSurveyItem
        const hasAltitude = !center && missionItem.isSimpleItem && missionItem.specifiesAltitude
        editPositionDialogFactory.open({
            _editCenterCoordinate: center,
            coordinate: editablePosition,
            altitudeFact: hasAltitude ? missionItem.altitude : null,
            altitudeFrame: hasAltitude ? missionItem.altitudeFrame : QGroundControl.AltitudeFrameNone,
        })
    }

    /// Opens the menu at \a position within \a sourceItem
    function openAt(sourceItem, position) {
        // mapToItem against mainWindow does not work here, globals.parent also gets us mainWindow
        const point = sourceItem.mapToItem(globals.parent, position.x, position.y)
        menuComponent.createObject(mainWindow, { clickRect: Qt.rect(point.x, point.y, 0, 0) }).open()
    }

    QGCPopupDialogFactory {
        id: editPositionDialogFactory

        dialogComponent: editPositionDialog
    }

    Component {
        id: editPositionDialog

        EditPositionDialog {
            property bool _editCenterCoordinate: false

            objectName: "smartPlanWaypointPositionDialog"
            onPositionApplied: (position, previousAltitude) => root._applyPosition(position, _editCenterCoordinate, previousAltitude)
        }
    }

    Component {
        id: menuComponent

        DropPanel {
            id: menuDropPanel
            onClosed: destroy()

            sourceComponent: Component {
                ColumnLayout {
                    spacing: ScreenTools.defaultFontPixelHeight / 2

                    QGCButton {
                        objectName: "missionItemMenu_moveToVehicle"
                        Layout.fillWidth: true
                        text: qsTr("Move to vehicle position")
                        enabled: _activeVehicle && root.missionItem.specifiesCoordinate && _activeVehicle.coordinate.isValid

                        onClicked: {
                            root._applyPosition(_activeVehicle.coordinate, false, NaN)
                            menuDropPanel.close()
                        }

                        property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
                    }

                    QGCButton {
                        objectName: "missionItemMenu_moveToPrevious"
                        Layout.fillWidth: true
                        text: qsTr("Move to previous item position")
                        enabled: root._missionController.previousCoordinate.isValid

                        onClicked: {
                            root._applyPosition(root._missionController.previousCoordinate, false, NaN)
                            menuDropPanel.close()
                        }
                    }

                    QGCButton {
                        objectName: "missionItemMenu_editPosition"
                        Layout.fillWidth: true
                        text: qsTr("Edit position...")
                        enabled: root.canEditPosition

                        onClicked: {
                            menuDropPanel.close()
                            root.editPosition()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: qgcPal.borderSubtle
                    }

                    QGCCheckBoxSlider {
                        Layout.fillWidth: true
                        text: qsTr("Show all values")
                        visible: QGroundControl.corePlugin.showAdvancedUI
                        checked: root.missionItem.isSimpleItem ? root.missionItem.rawEdit : false
                        enabled: root.missionItem.isSimpleItem && !root._waypointsOnlyMode

                        onClicked: {
                            root.missionItem.rawEdit = checked
                            if (root.missionItem.rawEdit && !root.missionItem.friendlyEditAllowed) {
                                root.missionItem.rawEdit = false
                                checked = false
                                QGroundControl.showMessageDialog(root, qsTr("Mission Edit"), qsTr("You have made changes to the mission item which cannot be shown in Simple Mode"))
                            }
                            menuDropPanel.close()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: qgcPal.borderSubtle
                    }

                    QGCLabel {
                        text: qsTr("Item #%1").arg(root.missionItem.sequenceNumber)
                        enabled: false
                    }
                }
            }
        }
    }

    QGCPalette { id: qgcPal }
}
