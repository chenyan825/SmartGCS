import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

MenuItem {
    id: control

    QGCPalette { id: qgcPal; colorGroupEnabled: control.enabled }

    palette.text: qgcPal.textPrimary
    palette.windowText: qgcPal.textPrimary
    palette.buttonText: qgcPal.textPrimary
    palette.highlightedText: qgcPal.textPrimary

    background: Rectangle {
        radius: ScreenTools.defaultBorderRadius
        color: control.highlighted || control.down ? qgcPal.accentSubtle : "transparent"
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
    }

    // MenuItem doesn't support !visible so we have to hack it in
    height: visible ? implicitHeight : 0
}
