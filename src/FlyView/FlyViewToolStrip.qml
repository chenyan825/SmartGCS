import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView

ToolStrip {
    id: _root

    property bool desktopDashboard: false
    readonly property bool hasActions: flyViewToolStripActionList.hasActions

    FlyViewToolStripActionList {
        id: flyViewToolStripActionList
        desktopDashboard: _root.desktopDashboard
    }

    model: flyViewToolStripActionList.model
}
