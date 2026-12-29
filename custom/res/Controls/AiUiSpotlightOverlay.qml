import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// MQTTX-style zero-cursor target spotlight & floating action capsule.
/// Never blocks clicks on the underlying UI outside the compact action pill.
Item {
    id: root
    visible: _active || glowRect.opacity > 0 || capsule.opacity > 0

    property var choreographer: null
    property Item searchRoot: null
    property real bottomClearance: 0

    readonly property bool _active: choreographer ? choreographer.active : false
    readonly property string _phase: choreographer ? choreographer.phase : "idle"
    readonly property string _title: choreographer ? choreographer.title : ""
    readonly property string _detail: choreographer ? choreographer.detail : ""
    readonly property string _targetObjName: choreographer ? choreographer.targetObjectName : ""
    readonly property bool _canReturn: choreographer ? choreographer.canReturn : false
    readonly property string _returnLabel: choreographer ? choreographer.returnLabel : ""
    readonly property bool _canUndo: choreographer ? choreographer.canUndo : false
    readonly property int _highlightSeq: choreographer ? choreographer.highlightSeq : 0

    property Item _targetItem: null
    property rect _targetRect: Qt.rect(0, 0, 0, 0)
    property bool _hasTargetRect: false
    property real _glowOpacity: 0
    property real _glowScale: 1.0

    readonly property color _accentColor: _phase === "applied" ? qgcPal.successText
                                        : _phase === "error" ? qgcPal.errorText
                                        : qgcPal.brandAccent

    QGCPalette { id: qgcPal }

    function findByObjectName(item, name, depth) {
        if (!item || !name || name.length === 0 || depth > 28) {
            return null
        }
        if (item.objectName === name && item.visible && item.width > 1 && item.height > 1) {
            return item
        }
        const kids = item.children
        if (!kids) {
            return null
        }
        for (let i = 0; i < kids.length; i++) {
            const hit = findByObjectName(kids[i], name, depth + 1)
            if (hit) {
                return hit
            }
        }
        return null
    }

    function _syncTargetRect() {
        if (!_targetItem || !_targetItem.visible || _targetItem.width <= 1 || _targetItem.height <= 1) {
            _hasTargetRect = false
            return
        }
        const pt = _targetItem.mapToItem(root, 0, 0)
        const pad = 4
        _targetRect = Qt.rect(pt.x - pad, pt.y - pad, _targetItem.width + pad * 2, _targetItem.height + pad * 2)
        _hasTargetRect = true
    }

    function _locateAndPulse() {
        _targetItem = null
        _hasTargetRect = false
        if (!_active || !searchRoot || _targetObjName.length === 0) {
            return
        }
        let hit = findByObjectName(searchRoot, _targetObjName, 0)
        if (hit) {
            _targetItem = hit
            _syncTargetRect()
            glowFadeAnim.stop()
            if (ScreenTools.reducedMotion) {
                _glowOpacity = 0.9
                _glowScale = 1.0
                if (_phase !== "confirm") {
                    glowHoldTimer.restart()
                }
            } else {
                _glowOpacity = 0
                _glowScale = 1.035
                glowPulseAnim.restart()
                if (_phase !== "confirm") {
                    glowHoldTimer.restart()
                }
            }
        }
    }

    function triggerLocate() {
        locateRetryCount = 0
        locateTimer.restart()
    }

    property int locateRetryCount: 0

    on_HighlightSeqChanged: {
        if (_active) {
            triggerLocate()
            if (_phase === "applied") {
                autoDismissTimer.interval = 10000
                autoDismissTimer.restart()
            } else if (_phase === "highlighted" || _phase === "readonly") {
                autoDismissTimer.interval = 6500
                autoDismissTimer.restart()
            } else if (_phase === "error") {
                autoDismissTimer.interval = 8000
                autoDismissTimer.restart()
            } else {
                autoDismissTimer.stop()
            }
        } else {
            glowHoldTimer.stop()
            autoDismissTimer.stop()
            _glowOpacity = 0
            _hasTargetRect = false
        }
    }

    Timer {
        id: locateTimer
        interval: 90
        repeat: true
        onTriggered: {
            root._locateAndPulse()
            root.locateRetryCount++
            if (root._hasTargetRect || root.locateRetryCount >= 8 || !root._active) {
                stop()
            }
        }
    }

    Timer {
        id: trackTimer
        interval: 80
        repeat: true
        running: root._hasTargetRect && root._glowOpacity > 0.01
        onTriggered: root._syncTargetRect()
    }

    Timer {
        id: glowHoldTimer
        interval: 800
        onTriggered: {
            if (root._phase !== "confirm") {
                glowFadeAnim.restart()
            }
        }
    }

    Timer {
        id: autoDismissTimer
        onTriggered: {
            if (root.choreographer && root._phase !== "confirm") {
                root.choreographer.dismiss()
            }
        }
    }

    ParallelAnimation {
        id: glowPulseAnim
        NumberAnimation { target: root; property: "_glowOpacity"; from: 0; to: 1.0; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
        NumberAnimation { target: root; property: "_glowScale"; from: 1.035; to: 1.0; duration: ScreenTools.motionDurationSlow; easing.type: ScreenTools.motionEasingEnter }
    }

    NumberAnimation {
        id: glowFadeAnim
        target: root
        property: "_glowOpacity"
        to: 0
        duration: ScreenTools.motionDurationSlow
        easing.type: ScreenTools.motionEasingExit
    }

    // Crisp perception-cyan spotlight halo (zero cursor, pass-through clicks)
    Rectangle {
        id: glowRect
        visible: root._hasTargetRect && opacity > 0.01
        x: root._targetRect.x
        y: root._targetRect.y
        width: root._targetRect.width
        height: root._targetRect.height
        scale: root._glowScale
        opacity: root._glowOpacity
        radius: ScreenTools.defaultBorderRadius + 3
        color: Qt.rgba(root._accentColor.r, root._accentColor.g, root._accentColor.b, 0.14)
        border.width: 2
        border.color: root._accentColor
        enabled: false
    }

    // Compact action capsule anchored cleanly at bottom-center of the workspace
    Rectangle {
        id: capsule
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: ScreenTools.defaultFontPixelHeight * 1.4 + root.bottomClearance
        width: Math.min(parent.width - ScreenTools.defaultFontPixelWidth * 4, capsuleRow.implicitWidth + ScreenTools.defaultFontPixelWidth * 2.2)
        height: Math.max(ScreenTools.defaultFontPixelHeight * 2.4, capsuleRow.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.7)
        radius: height / 2
        color: qgcPal.windowCard
        border.width: 1
        border.color: root._phase === "confirm" ? root._accentColor : qgcPal.borderSubtle
        opacity: root._active ? 1 : 0
        scale: root._active ? 1.0 : 0.96
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: root._active ? ScreenTools.motionDuration : ScreenTools.motionDurationExit; easing.type: root._active ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit } }
        Behavior on scale { NumberAnimation { duration: root._active ? ScreenTools.motionDuration : ScreenTools.motionDurationExit; easing.type: root._active ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit } }

        // Eat clicks inside the pill so buttons don't leak to map
        MouseArea { anchors.fill: parent }

        RowLayout {
            id: capsuleRow
            anchors.centerIn: parent
            spacing: ScreenTools.defaultFontPixelWidth * 0.75

            Rectangle {
                Layout.preferredWidth: 8
                Layout.preferredHeight: 8
                radius: 4
                color: root._accentColor
                SequentialAnimation on opacity {
                    running: root.visible && (root._phase === "navigating" || root._phase === "confirm") && !ScreenTools.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                    NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                }
            }

            ColumnLayout {
                spacing: 0
                QGCLabel {
                    text: root._title
                    font.bold: true
                    color: qgcPal.textPrimary
                    elide: Text.ElideRight
                    Layout.maximumWidth: ScreenTools.defaultFontPixelWidth * 30
                }
                QGCLabel {
                    visible: text !== ""
                    text: root._detail
                    font.pointSize: ScreenTools.smallFontPointSize
                    color: qgcPal.textSecondary
                    elide: Text.ElideRight
                    Layout.maximumWidth: ScreenTools.defaultFontPixelWidth * 36
                }
            }

            // Confirm / Cancel inline controls (confirm_write mode)
            QGCButton {
                visible: root._phase === "confirm"
                small: true
                primary: true
                text: qsTr("确认修改")
                onClicked: if (root.choreographer) root.choreographer.confirmActiveApproval()
            }
            QGCButton {
                visible: root._phase === "confirm"
                small: true
                text: qsTr("取消")
                onClicked: if (root.choreographer) root.choreographer.cancelActiveApproval()
            }

            // Undo button after auto/approved parameter write
            QGCButton {
                visible: root._phase === "applied" && root._canUndo
                small: true
                text: qsTr("撤销")
                onClicked: if (root.choreographer) root.choreographer.undoLastChange()
            }

            // Quick return pill back to previous view (Fly / Plan / etc.)
            QGCButton {
                visible: root._phase !== "confirm" && root._canReturn
                small: true
                text: root._returnLabel
                onClicked: if (root.choreographer) root.choreographer.returnToPreviousView()
            }

            // Dismiss button
            QGCButton {
                visible: root._phase !== "confirm"
                small: true
                text: "×"
                onClicked: if (root.choreographer) root.choreographer.dismiss()
            }
        }
    }
}
