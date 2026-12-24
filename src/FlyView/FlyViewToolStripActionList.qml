import QGroundControl
import QGroundControl.Viewer3D

ToolStripActionList {
    id: _root

    property bool desktopDashboard: false
    readonly property bool hasActions: viewer3DAction.visible || takeoffAction.visible || landAction.visible ||
                                       rtlAction.visible || pauseAction.visible || additionalAction.visible || gripperAction.visible

    model: [
        Viewer3DShowAction { id: viewer3DAction },
        GuidedActionTakeoff {
            id: takeoffAction
            visible: (!_root.desktopDashboard || !!QGroundControl.multiVehicleManager.activeVehicle) && !_guidedController.takeoffLandSlotShowsLand
        },
        GuidedActionLand {
            id: landAction
            visible: !_root.desktopDashboard && _guidedController.takeoffLandSlotShowsLand
        },
        GuidedActionRTL {
            id: rtlAction
            visible: !_root.desktopDashboard && (!_activeVehicle || _activeVehicle.rtlFlightMode !== "")
        },
        GuidedActionPause {
            id: pauseAction
            visible: !_root.desktopDashboard && _guidedController.showPause
        },
        FlyViewAdditionalActionsButton { id: additionalAction },
        FlyViewGripperButton { id: gripperAction }
    ]
}
