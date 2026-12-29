import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// Draggable, minimal floating AI command bar shown while the right AI sidebar is collapsed.
/// Lets the operator issue text/voice commands without opening the full chat panel.
Item {
    id: root
    objectName: "smartAiQuickBarHost"

    property var aiManager: null
    property var voiceManager: null
    property var choreographer: null
    property bool sidebarOpen: false
    property bool suppressed: false
    property real safeBottom: ScreenTools.defaultFontPixelHeight * 5.2
    property real safeLeft: ScreenTools.defaultFontPixelWidth * 11
    property real safeRight: ScreenTools.defaultFontPixelWidth * 2
    property real safeTop: ScreenTools.defaultFontPixelHeight * 4.2

    signal expandSidebarRequested()

    readonly property bool _busy: aiManager ? aiManager.busy : false
    readonly property bool _configured: aiManager ? aiManager.configured : false
    readonly property int _pending: aiManager ? aiManager.pendingCount : 0
    readonly property string _statusText: aiManager ? aiManager.statusText : ""
    readonly property string _elapsedText: aiManager ? aiManager.elapsedText : ""
    readonly property string _lastError: aiManager ? aiManager.lastError : ""
    readonly property bool _voiceRec: voiceManager !== null && voiceManager.recording
    readonly property bool _voiceTrans: voiceManager !== null && voiceManager.transcribing
    readonly property string _voiceErr: voiceManager ? voiceManager.lastError : ""
    readonly property string _voiceElapsed: voiceManager ? voiceManager.elapsedText : "00:00"
    readonly property bool _choreoActive: choreographer ? choreographer.active : false

    property real customX: -1
    property real customY: -1
    property bool _dragging: false
    property string _feedbackText: ""
    property bool _feedbackIsError: false

    readonly property real _barWidth: Math.min(Math.max(400, ScreenTools.defaultFontPixelWidth * 54),
                                               Math.max(260, root.width - safeLeft - safeRight))
    readonly property real _barHeight: Math.max(44, Math.round(ScreenTools.defaultFontPixelHeight * 2.55))

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    visible: barShell.opacity > 0.01

    function resetPosition() {
        customX = -1
        customY = -1
    }

    function _submit() {
        if (!aiManager || _busy) return
        const txt = quickInput.text.trim()
        if (txt.length === 0) return
        if (!_configured) {
            _feedbackText = qsTr("请先配置 AI 模型，正在打开侧边栏…")
            _feedbackIsError = false
            feedbackTimer.interval = 2800
            feedbackTimer.restart()
            root.expandSidebarRequested()
            return
        }
        quickInput.text = ""
        _feedbackText = ""
        _feedbackIsError = false
        aiManager.sendMessage(txt)
    }

    on_BusyChanged: {
        if (!_busy && !sidebarOpen) {
            if (_lastError.length > 0) {
                _feedbackText = _lastError
                _feedbackIsError = true
                feedbackTimer.interval = 6500
                feedbackTimer.restart()
            } else if (!_choreoActive) {
                _feedbackText = qsTr("已完成 · 点击 ↗ 查看详情")
                _feedbackIsError = false
                feedbackTimer.interval = 4200
                feedbackTimer.restart()
            }
        }
    }

    on_VoiceErrChanged: {
        if (!sidebarOpen && _voiceErr.length > 0) {
            _feedbackText = _voiceErr
            _feedbackIsError = true
            feedbackTimer.interval = 5500
            feedbackTimer.restart()
        }
    }

    Connections {
        target: root.voiceManager
        function onTranscriptionReady(text, autoSend) {
            if (root.sidebarOpen || !text || text.trim().length === 0) return
            const cur = quickInput.text
            quickInput.text = cur.trim().length > 0 ? (cur.trimEnd() + " " + text.trim()) : text.trim()
            quickInput.forceActiveFocus()
            if (autoSend && !root._busy) {
                root._submit()
            }
        }
    }

    Timer {
        id: feedbackTimer
        interval: 4500
        onTriggered: {
            root._feedbackText = ""
            root._feedbackIsError = false
        }
    }

    Item {
        id: barShell
        objectName: "smartAiQuickBar"
        width: root._barWidth
        height: root._barHeight
        x: root.customX >= 0
           ? Math.max(root.safeLeft, Math.min(root.width - width - root.safeRight, root.customX))
           : Math.max(root.safeLeft, Math.min(root.width - width - root.safeRight,
                                              Math.round(root.width * 0.19)))
        y: root.customY >= 0
           ? Math.max(root.safeTop, Math.min(root.height - height - ScreenTools.defaultFontPixelHeight, root.customY))
           : Math.max(root.safeTop, root.height - height - root.safeBottom)

        opacity: !root.sidebarOpen && !root.suppressed ? 1 : 0
        scale: !root.sidebarOpen && !root.suppressed ? 1.0 : 0.96
        enabled: !root.sidebarOpen && !root.suppressed
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation {
                duration: !root.sidebarOpen && !root.suppressed ? ScreenTools.motionDuration : ScreenTools.motionDurationExit
                easing.type: !root.sidebarOpen && !root.suppressed ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: !root.sidebarOpen && !root.suppressed ? ScreenTools.motionDuration : ScreenTools.motionDurationExit
                easing.type: !root.sidebarOpen && !root.suppressed ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit
            }
        }

        // Quiet single-line transient status toast directly above the quick bar (no full chat drawer needed)
        Rectangle {
            id: statusChip
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: barCard.top
            anchors.bottomMargin: 8
            readonly property bool _show: !root.sidebarOpen && !root.suppressed && (root._busy || root._voiceRec || root._voiceTrans || root._pending > 0 || root._feedbackText.length > 0) && !root._choreoActive
            width: Math.min(root.width - 40, chipRow.implicitWidth + 24)
            height: Math.max(28, chipRow.implicitHeight + 10)
            radius: height / 2
            color: qgcPal.windowTransparent
            border.width: 1
            border.color: root._feedbackIsError ? qgcPal.errorText
                        : (root._pending > 0 && !root._busy ? qgcPal.warningText
                        : (root._busy ? qgcPal.brandAccent : qgcPal.borderSubtle))
            opacity: _show ? 1 : 0
            scale: _show ? 1.0 : 0.94
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
            Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasingEnter } }

            RowLayout {
                id: chipRow
                anchors.centerIn: parent
                spacing: 7

                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: root._feedbackIsError ? qgcPal.errorText
                         : (root._voiceRec ? qgcPal.colorRed
                         : (root._pending > 0 && !root._busy ? qgcPal.warningText
                         : (root._busy ? qgcPal.successText : qgcPal.brandAccent)))
                    SequentialAnimation on opacity {
                        running: !root.sidebarOpen && !root.suppressed && (root._busy || root._voiceRec || root._voiceTrans || root._pending > 0) && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                    }
                }

                QGCLabel {
                    Layout.maximumWidth: Math.min(root.width - 70, Math.max(280, root._barWidth + 20))
                    elide: Text.ElideRight
                    font.pointSize: ScreenTools.smallFontPointSize
                    color: root._feedbackIsError ? qgcPal.errorText : qgcPal.textPrimary
                    text: root._voiceRec
                          ? qsTr("正在录音 %1 · 再点麦克风转文字").arg(root._voiceElapsed)
                          : (root._voiceTrans
                             ? qsTr("正在转写语音…")
                             : (root._busy
                                ? ((root._statusText.length > 0 ? root._statusText : qsTr("执行中")) + (root._elapsedText.length > 0 ? " · " + root._elapsedText : ""))
                                : (root._pending > 0
                                   ? qsTr("有 %1 项操作待确认 · 点击 ↗ 处理").arg(root._pending)
                                   : root._feedbackText)))
                }
            }
        }

        // Main floating translucent glass capsule
        Rectangle {
            id: barCard
            anchors.fill: parent
            radius: height / 2
            color: qgcPal.windowTransparent
            border.width: 1
            border.color: root._dragging ? qgcPal.brandAccent
                        : (quickInput.activeFocus ? qgcPal.brandAccent
                        : (root._pending > 0 ? qgcPal.warningText
                        : qgcPal.borderSubtle))

            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

            // Soft outer depth rim (no harsh black border)
            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                radius: parent.radius + 1
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.16)
                z: -1
            }

            // Swallow clicks inside capsule padding so they focus input instead of touching the map
            MouseArea {
                anchors.fill: parent
                onClicked: quickInput.forceActiveFocus()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 7
                spacing: 7

                // 6-dot drag grip (drag to move freely, double-click to reset position)
                Item {
                    id: gripItem
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 28

                    Canvas {
                        anchors.centerIn: parent
                        width: 10
                        height: 14
                        opacity: gripMouse.containsMouse || root._dragging ? 0.95 : 0.45
                        property color ink: gripMouse.containsMouse || root._dragging ? qgcPal.brandAccent : qgcPal.textSecondary
                        onInkChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.fillStyle = ink
                            for (let r = 0; r < 3; r++) {
                                for (let c = 0; c < 2; c++) {
                                    ctx.beginPath()
                                    ctx.arc(2.5 + c * 5, 2.5 + r * 4.5, 1.35, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: gripMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: root._dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property real _startGX: 0
                        property real _startGY: 0
                        property real _startX: 0
                        property real _startY: 0
                        onPressed: (mouse) => {
                            const pt = mapToItem(root, mouse.x, mouse.y)
                            _startGX = pt.x
                            _startGY = pt.y
                            _startX = barShell.x
                            _startY = barShell.y
                            root._dragging = true
                        }
                        onPositionChanged: (mouse) => {
                            if (!pressed) return
                            const pt = mapToItem(root, mouse.x, mouse.y)
                            root.customX = _startX + (pt.x - _startGX)
                            root.customY = _startY + (pt.y - _startGY)
                        }
                        onReleased: root._dragging = false
                        onCanceled: root._dragging = false
                        onDoubleClicked: root.resetPosition()
                    }

                    ToolTip.visible: gripMouse.containsMouse && !root._dragging
                    ToolTip.delay: 450
                    ToolTip.text: qsTr("拖动移动位置 · 双击复位")
                }

                // AI status dot
                Rectangle {
                    Layout.preferredWidth: 8
                    Layout.preferredHeight: 8
                    radius: 4
                    color: root._pending > 0 ? qgcPal.warningText
                         : (root._busy ? qgcPal.successText : qgcPal.brandAccent)
                    SequentialAnimation on opacity {
                        running: !root.sidebarOpen && !root.suppressed && (root._busy || root._pending > 0) && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                    }
                }

                // Minimal command input
                TextField {
                    id: quickInput
                    objectName: "smartAiQuickInput"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: qgcPal.textPrimary
                    placeholderTextColor: qgcPal.textSecondary
                    font.family: ScreenTools.normalFontFamily
                    font.pointSize: ScreenTools.defaultFontPointSize
                    background: null
                    leftPadding: 2
                    rightPadding: 2
                    selectByMouse: true
                    placeholderText: root._busy
                                     ? qsTr("正在执行… 点击 ■ 可停止")
                                     : (root._configured
                                        ? qsTr("直接对 AI 下达指令… (Enter)")
                                        : qsTr("点右侧 ↗ 配置 AI 助手"))
                    Keys.onReturnPressed: (event) => { event.accepted = true; root._submit() }
                    Keys.onEnterPressed: (event) => { event.accepted = true; root._submit() }
                }

                // Voice input button (when STT manager is available)
                Rectangle {
                    visible: root.voiceManager !== null
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: root._voiceRec ? qgcPal.colorRed : (micMouse.containsMouse ? qgcPal.accentSubtle : "transparent")
                    border.width: 1
                    border.color: root._voiceRec ? qgcPal.colorRed : (micMouse.containsMouse ? qgcPal.brandAccent : "transparent")
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                    Canvas {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        property color ink: root._voiceRec ? "white" : (root.voiceManager && root.voiceManager.configured ? qgcPal.brandAccent : qgcPal.textSecondary)
                        onInkChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.strokeStyle = ink
                            ctx.fillStyle = ink
                            ctx.lineWidth = 1.4
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.roundedRect(5, 1.5, 4, 6.8, 2, 2)
                            ctx.fill()
                            ctx.beginPath()
                            ctx.arc(7, 6.2, 4.1, 0, Math.PI, false)
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.moveTo(7, 10.3)
                            ctx.lineTo(7, 12.6)
                            ctx.moveTo(4.8, 12.6)
                            ctx.lineTo(9.2, 12.6)
                            ctx.stroke()
                        }
                    }

                    MouseArea {
                        id: micMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.voiceManager) return
                            if (root._voiceRec) root.voiceManager.stopAndTranscribe()
                            else if (root._voiceTrans) root.voiceManager.cancelRecording()
                            else root.voiceManager.startRecording()
                        }
                    }

                    ToolTip.visible: micMouse.containsMouse
                    ToolTip.delay: 400
                    ToolTip.text: root._voiceRec ? qsTr("停止录音并转文字")
                                : (root._voiceTrans ? qsTr("取消转写") : qsTr("语音输入指令"))
                }

                // Send / Stop circular button
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: root._busy ? qgcPal.colorRed : (quickInput.text.trim().length > 0 ? qgcPal.brandAccent : qgcPal.windowCard)
                    border.width: 1
                    border.color: root._busy ? qgcPal.colorRed : (quickInput.text.trim().length > 0 ? qgcPal.brandAccent : qgcPal.borderSubtle)
                    scale: sendMouse.pressed ? 0.94 : 1.0
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                    Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationMicro; easing.type: ScreenTools.motionEasing } }

                    QGCLabel {
                        anchors.centerIn: parent
                        text: root._busy ? "■" : "↑"
                        color: (root._busy || quickInput.text.trim().length > 0) ? "white" : qgcPal.textSecondary
                        font.bold: true
                        font.pointSize: root._busy ? ScreenTools.smallFontPointSize : ScreenTools.defaultFontPointSize
                    }

                    MouseArea {
                        id: sendMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root._busy) {
                                if (root.aiManager) root.aiManager.cancel()
                            } else {
                                root._submit()
                            }
                        }
                    }
                }

                // Expand full AI sidebar button
                Rectangle {
                    objectName: "smartAiQuickExpand"
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: expMouse.containsMouse ? qgcPal.accentSubtle : "transparent"
                    border.width: 1
                    border.color: expMouse.containsMouse ? qgcPal.brandAccent : "transparent"
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                    QGCLabel {
                        anchors.centerIn: parent
                        text: "↗"
                        color: expMouse.containsMouse ? qgcPal.brandAccent : qgcPal.textSecondary
                        font.bold: true
                    }

                    MouseArea {
                        id: expMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.expandSidebarRequested()
                    }

                    ToolTip.visible: expMouse.containsMouse
                    ToolTip.delay: 400
                    ToolTip.text: qsTr("展开完整 AI 对话 (Ctrl+L)")
                }
            }
        }
    }
}
