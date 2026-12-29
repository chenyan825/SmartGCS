import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Templates as T

import QGroundControl
import QGroundControl.Controls

T.ComboBox {
    property bool sizeToContents: false
    property string alternateText: ""

    id: control
    padding: ScreenTools.comboBoxPadding
    topPadding: ScreenTools.controlVerticalPadding
    bottomPadding: ScreenTools.controlVerticalPadding
    spacing: ScreenTools.defaultFontPixelWidth
    font.pointSize: ScreenTools.defaultFontPointSize
    font.family: ScreenTools.normalFontFamily
    implicitWidth: Math.max(background.implicitWidth,
                            (control.sizeToContents ? _largestTextWidth : contentItem.implicitWidth) + leftPadding + rightPadding + padding)
    implicitHeight: Math.max(background.implicitHeight,
                             Math.max(contentItem.implicitHeight, indicator ? indicator.implicitHeight : 0) + topPadding + bottomPadding)
    baselineOffset: contentItem.y + text.baselineOffset
    leftPadding: padding + (!control.mirrored || !indicator || !indicator.visible ? 0 : indicator.width + spacing)
    rightPadding: padding + (control.mirrored || !indicator || !indicator.visible ? 0 : indicator.width)

    property real _contentPopupWidth: 0
    property real _popupWidth: Math.max(width, _contentPopupWidth)
    property real _largestTextWidth: 0
    property bool _onCompleted: false
    property bool _showHighlight: enabled && (pressed || hovered || popup.visible)

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    TextMetrics {
        id: textMetrics
        font.family: control.font.family
        font.pointSize: control.font.pointSize
    }

    ItemDelegate {
        id: itemDelegateMetrics
        visible: false
        font.family: control.font.family
        font.pointSize: control.font.pointSize
    }

    function _calcPopupWidth() {
        if (_onCompleted && sizeToContents && control.count > 0) {
            _largestTextWidth = 0
            for (let i = 0; i < control.count; i++) {
                textMetrics.text = control.textAt(i)
                _largestTextWidth = Math.max(textMetrics.width, _largestTextWidth)
            }
            _contentPopupWidth = _largestTextWidth + itemDelegateMetrics.leftPadding + itemDelegateMetrics.rightPadding
        }
    }

    onModelChanged: _calcPopupWidth()
    onCountChanged: _calcPopupWidth()

    Component.onCompleted: {
        _onCompleted = true
        _calcPopupWidth()
    }

    // The items in the popup
    delegate: ItemDelegate {
        width: control.popup.availableWidth
        height: Math.round(popupItemMetrics.height * 1.75)

        property string _text: control.textRole ?
                                    (model.hasOwnProperty(control.textRole) ? model[control.textRole] : modelData[control.textRole]) :
                                    modelData

        TextMetrics {
            id: popupItemMetrics
            font: control.font
            text: _text
        }

        contentItem: Text {
            text: _text
            font: control.font
            color: qgcPal.textPrimary
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            radius: ScreenTools.defaultBorderRadius
            color: control.currentIndex === index ? qgcPal.accentSubtle : (highlighted ? qgcPal.windowCard : qgcPal.windowPanel)
            border.width: 1
            border.color: control.currentIndex === index ? qgcPal.accent : "transparent"
            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        }

        highlighted: control.highlightedIndex === index
    }

    indicator: QGCColoredImage {
        anchors.rightMargin: control.padding
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: ScreenTools.defaultFontPixelWidth
        width: height
        source: "/qmlimages/arrow-down.png"
        color: qgcPal.textPrimary
        rotation: control.popup.visible ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasing } }
    }

    // The label of the button
    contentItem: QGCLabel {
        id: text
        text: control.alternateText === "" ? control.currentText : control.alternateText
        font: control.font
        color: qgcPal.textPrimary
        elide: Text.ElideRight
    }

    background: Rectangle {
        color: qgcPal.windowInset
        border.color: _showHighlight ? qgcPal.accent : qgcPal.borderSubtle
        border.width: 1
        radius: ScreenTools.defaultBorderRadius
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
    }

    popup: T.Popup {
        padding: Math.round(ScreenTools.defaultFontPixelWidth * 0.5)
        x: Math.max(-_controlPos.x, Math.min(control.width - _popupWidth, control.Window.width - _controlPos.x - _popupWidth))
        y: _openAbove ? -height : control.height
        width: _popupWidth
        height: Math.min(contentItem.implicitHeight + topPadding + bottomPadding, _openAbove ? _spaceAbove : _spaceBelow)
        topMargin: 6
        bottomMargin: 6

        readonly property point _controlPos:    control.mapToItem(null, 0, 0)
        readonly property real  _spaceBelow:    Math.max(0, control.Window.height - _controlPos.y - control.height - bottomMargin)
        readonly property real  _spaceAbove:    Math.max(0, _controlPos.y - topMargin)
        readonly property bool  _openAbove:     contentItem.implicitHeight > _spaceBelow && _spaceAbove > _spaceBelow

        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            highlightMoveDuration: 0

            T.ScrollIndicator.vertical: ScrollIndicator { }
        }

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
}
