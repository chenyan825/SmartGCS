import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

CheckBox {
    id:             control
    spacing:        _noText ? 0 : ScreenTools.defaultFontPixelWidth
    focusPolicy:    Qt.ClickFocus
    leftPadding:    0

    Component.onCompleted: {
        if (_noText) {
            rightPadding = 0
        }
    }

    property color  textColor:          qgcPal.textPrimary
    property bool   textBold:           false
    property real   textFontPointSize:  ScreenTools.defaultFontPointSize
    property int    wrapMode:           Text.NoWrap
    property ButtonGroup buttonGroup: null

    property bool _noText: text === ""

    QGCPalette { id: qgcPal; colorGroupEnabled: control.enabled }

    onButtonGroupChanged: {
        if (buttonGroup) {
            buttonGroup.addButton(control)
        }
    }

    contentItem: Text {
        //implicitWidth:  _noText ? 0 : text.implicitWidth + ScreenTools.defaultFontPixelWidth * 0.25
        //implicitHeight: _noText ? 0 : Math.max(text.implicitHeight, ScreenTools.checkBoxIndicatorSize)
        leftPadding:        control.indicator.width + control.spacing
        verticalAlignment:  Text.AlignVCenter
        text:               control.text
        font.pointSize:     textFontPointSize
        font.bold:          control.textBold
        font.family:        ScreenTools.normalFontFamily
        color:              control.textColor
        wrapMode:           control.wrapMode
    }

    indicator:  Rectangle {
        implicitWidth:  ScreenTools.implicitCheckBoxHeight
        implicitHeight: implicitWidth
        x:              control.leftPadding
        y:              parent.height / 2 - height / 2
        color:          qgcPal.windowInset
        border.color:   control.enabled ? qgcPal.textSecondary : qgcPal.borderSubtle
        border.width:   1
        radius:         Math.round(ScreenTools.defaultFontPixelHeight * 0.2)
        opacity:        control.checkedState === Qt.PartiallyChecked ? 0.5 : 1
        Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

        Rectangle {
            anchors.fill:   parent
            color:          qgcPal.accent
            opacity:        control.hovered ? .2 : 0
            radius:         parent.radius
            Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        }

        QGCColoredImage {
            source:             "/qmlimages/checkbox-check.svg"
            color:              qgcPal.accent
            mipmap:             true
            fillMode:           Image.PreserveAspectFit
            width:              parent.implicitWidth * 0.75
            height:             width
            sourceSize.height:  height
            opacity:            control.checked ? 1 : 0
            scale:              control.checked ? 1 : 0.75
            visible:            opacity > 0
            Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
            Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasingEnter } }
            anchors.centerIn:   parent
        }
    }
}
