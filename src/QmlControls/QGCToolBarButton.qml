import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

// Important Note: Toolbar buttons must manage their checked state manually in order to support
// view switch prevention. This means they can't be checkable or autoExclusive.

Button {
    id:                 button
    height:             ScreenTools.defaultFontPixelHeight * 3
    leftPadding:        _horizontalMargin
    rightPadding:       _horizontalMargin
    checkable:          false

    property bool logo: false

    property real _horizontalMargin: ScreenTools.defaultFontPixelWidth

    onCheckedChanged: checkable = false

    background: Rectangle {
        anchors.fill:   parent
        color:          button.checked ? qgcPal.accent : Qt.rgba(0,0,0,0)
        radius:         ScreenTools.defaultBorderRadius
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        border.color:   "red"
        border.width:   QGroundControl.corePlugin.showTouchAreas ? 3 : 0
    }

    contentItem: Row {
        spacing:                ScreenTools.defaultFontPixelWidth
        anchors.verticalCenter: button.verticalCenter
        // App logos keep their original colours, while ordinary toolbar icons use the palette tint.
        Image {
            visible:                button.logo
            height:                 ScreenTools.defaultFontPixelHeight * 2
            width:                  height
            source:                 visible ? button.icon.source : ""
            fillMode:               Image.PreserveAspectFit
            mipmap:                 true
            smooth:                 true
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                objectName:         "toolbar_qgcUpdateAvailableBadge"
                z:                  1
                anchors.top:        parent.top
                anchors.right:      parent.right
                anchors.topMargin:  -height * 0.25
                anchors.rightMargin: -width * 0.25
                width:              ScreenTools.defaultFontPixelHeight
                height:             width
                radius:             width / 2
                color:              Qt.rgba(1, 1, 1, 0.75)
                opacity:            QGroundControl.newStableVersion !== "" ? 1 : 0
                scale:              QGroundControl.newStableVersion !== "" ? 1 : 0.7
                visible:            opacity > 0
                Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                Behavior on scale { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter } }

                QGCColoredImage {
                    anchors.fill:   parent
                    source:         "/res/UpdateAvailable.svg"
                    color:          qgcPal.colorBlue
                }
            }
        }
        QGCColoredImage {
            visible:                !button.logo
            height:                 ScreenTools.defaultFontPixelHeight * 2
            width:                  height
            sourceSize.height:      parent.height
            fillMode:               Image.PreserveAspectFit
            color:                  button.checked ? qgcPal.accentText : qgcPal.textPrimary
            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
            source:                 visible ? button.icon.source : ""
            anchors.verticalCenter: parent.verticalCenter
        }
        Label {
            id:                     _label
            visible:                text !== ""
            text:                   button.text
            color:                  button.checked ? qgcPal.accentText : qgcPal.textPrimary
            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
