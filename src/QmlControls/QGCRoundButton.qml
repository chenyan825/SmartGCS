import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

Item {
    id: _root

    signal          clicked()
    property alias  buttonImage:    button.source
    property real   radius:         ScreenTools.isMobile ? ScreenTools.defaultFontPixelHeight * 1.75 : ScreenTools.defaultFontPixelHeight * 1.25
    property bool   rotateImage:    false
    property bool   lightBorders:   true

    width:  radius * 2
    height: radius * 2

    property bool checked: false
    property ButtonGroup buttonGroup: null

    QGCPalette { id: qgcPal }

    onButtonGroupChanged: {
        if (buttonGroup) {
            buttonGroup.addButton(_root)
        }
    }

    onRotateImageChanged: {
        if (rotateImage && !ScreenTools.reducedMotion) {
            imageRotation.running = true
        } else {
            imageRotation.running = false
            resetRotationAnim.start()
        }
    }

    scale: roundMouse.pressed ? 0.95 : 1.0
    Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

    Rectangle {
        anchors.fill:   parent
        radius:         width / 2
        border.width:   ScreenTools.defaultFontPixelHeight * 0.0625
        border.color:   lightBorders ? qgcPal.mapWidgetBorderLight : qgcPal.mapWidgetBorderDark
        color:          checked ? qgcPal.accent : qgcPal.windowCard
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

        QGCColoredImage {
            id:                 button
            anchors.fill:       parent
            sourceSize.height:  parent.height
            fillMode:           Image.PreserveAspectFit
            mipmap:             true
            smooth:             true
            color:              checked ? qgcPal.accentText : qgcPal.textPrimary
            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

            RotationAnimation on rotation {
                id:             imageRotation
                loops:          Animation.Infinite
                from:           0
                to:             360
                duration:       ScreenTools.motionDur(700)
                running:        false
            }

            RotationAnimation {
                id:             resetRotationAnim
                target:         button
                property:       "rotation"
                to:             0
                direction:      RotationAnimation.Shortest
                duration:       ScreenTools.motionDurationFast
                easing.type:    ScreenTools.motionEasing
            }

            MouseArea {
                id:             roundMouse
                anchors.fill:   parent
                hoverEnabled:   !ScreenTools.isMobile
                onClicked: {
                    checked = !checked
                    _root.clicked()
                }
            }
        }
    }
}
