import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

Menu {
    padding: Math.round(ScreenTools.defaultFontPixelWidth * 0.5)

    QGCPalette { id: qgcPal }

    background: Rectangle {
        color: qgcPal.windowPanel
        radius: ScreenTools.cardBorderRadius
        border.color: qgcPal.borderSubtle
        border.width: 1
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
        }
    }
    exit: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
            NumberAnimation { property: "scale"; from: 1; to: 0.98; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
        }
    }
}
