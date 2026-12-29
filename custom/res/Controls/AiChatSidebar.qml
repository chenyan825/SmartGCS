import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import "MarkdownRenderer.js" as MD

Rectangle {
    id: root

    readonly property var _ai: typeof aiChatManager !== "undefined" ? aiChatManager : null
    readonly property var _voice: typeof voiceInput !== "undefined" ? voiceInput : null
    readonly property var _settings: typeof smartGCSAiSettings !== "undefined" ? smartGCSAiSettings : null
    readonly property bool _voiceRec: _voice !== null && _voice.recording
    readonly property bool _voiceTrans: _voice !== null && _voice.transcribing
    readonly property string _voiceErr: _voice ? _voice.lastError : ""
    readonly property var _messagesModel: _ai ? _ai.messagesModel : null
    readonly property int _messageCount: _messagesModel ? _messagesModel.count : 0
    readonly property var _approvals: _ai ? _ai.pendingApprovals : []
    readonly property bool _busy: _ai ? _ai.busy : false
    readonly property string _elapsedText: _ai ? _ai.elapsedText : ""
    readonly property bool _configured: _ai ? _ai.configured : false
    readonly property string _safetyMode: _settings ? _settings.aiSafetyMode : "confirm_write"

    property bool hostActive: true
    property bool showQuickConfig: false
    property bool _replacingKey: false
    signal closeRequested()

    // Compact sidebar surfaces and status colors (aligned with SmartGCS translucent obsidian glass cards)
    readonly property color _bgSurface: "transparent"
    readonly property color _bgHeader: "transparent"
    readonly property color _bgElevated: Qt.rgba(uiPal.windowCard.r, uiPal.windowCard.g, uiPal.windowCard.b, 0.88)
    readonly property color _bgHover: Qt.rgba(uiPal.windowCard.r, uiPal.windowCard.g, uiPal.windowCard.b, 1.0)
    readonly property color _bgInset: Qt.rgba(uiPal.windowInset.r, uiPal.windowInset.g, uiPal.windowInset.b, 0.78)
    readonly property color _bgCode: Qt.rgba(uiPal.windowInset.r, uiPal.windowInset.g, uiPal.windowInset.b, 0.92)
    readonly property color _border: uiPal.borderSubtle
    readonly property color _borderStrong: Qt.rgba(uiPal.brandAccent.r, uiPal.brandAccent.g, uiPal.brandAccent.b, 0.45)
    readonly property color _accent: "#0BB4D3"
    readonly property color _accentSoft: "#142E3B"
    readonly property color _green: "#10B981"
    readonly property color _amber: "#F59E0B"
    readonly property color _red: "#EF4444"
    readonly property color _textPrimary: "#F1F5F9"
    readonly property color _textSecondary: "#CBD5E1"
    readonly property color _textMuted: "#7C8FA8"

    color: "transparent"
    clip: true

    QGCPalette { id: uiPal; colorGroupEnabled: true }

    function _safetyLabel(mode) {
        if (mode === "readonly") return qsTr("只读")
        if (mode === "auto") return qsTr("自动")
        if (mode === "unrestricted") return qsTr("免确认")
        return qsTr("需确认")
    }

    function _safetyColor(mode) {
        if (mode === "readonly") return _green
        if (mode === "auto") return _amber
        if (mode === "unrestricted") return _red
        return _accent
    }

    function _setSafetyMode(mode) {
        if (!_settings) return
        _settings.aiSafetyMode = mode
    }

    function _cycleSafetyMode() {
        if (!_settings) return
        const order = ["readonly", "confirm_write", "auto", "unrestricted"]
        const idx = order.indexOf(_settings.aiSafetyMode)
        const next = order[(idx + 1) % order.length]
        _settings.aiSafetyMode = next
    }

    function _submit() {
        if (!_ai) return
        if (_busy) {
            promptInput.placeholderText = qsTr("回复生成中，可点击右下角 ■ 停止")
            busyHintResetTimer.restart()
            return
        }
        var txt = promptInput.text.trim()
        if (txt.length === 0) return
        if (!_configured) {
            root.showQuickConfig = true
            return
        }
        promptInput.text = ""
        chatList._autoScroll = true
        _ai.sendMessage(txt)
    }

    Timer {
        id: busyHintResetTimer
        interval: 2200
        onTriggered: promptInput.placeholderText = qsTr("向 AI 助手提问或下达指令... (Enter 发送)")
    }

    function _sendQuickPrompt(txt) {
        if (!_ai || _busy) return
        chatList._autoScroll = true
        _ai.sendMessage(txt)
    }

    function _applyQuickConfig() {
        if (!_settings) return
        const newKey = cfgKey.text.trim()
        _settings.applyAiSettings(
            cfgUrl.text,
            newKey,
            cfgModel.text,
            _settings.aiSafetyMode,
            _settings.aiSystemPrompt,
            _settings.aiTemperature,
            _settings.aiMaxToolSteps
        )
        // Wipe key from QML immediately after encryption so it can never be revealed
        if (newKey.length > 0) {
            cfgKey.text = ""
            root._replacingKey = false
        }
    }

    function _applyPreset(url, model) {
        cfgUrl.text = url
        cfgModel.text = model
        // Keep quick-config open so user can enter API key, pick model, or click Test
        root.showQuickConfig = true
        _applyQuickConfig()
    }

    // Minimalist IDE icon button component
    component IdeIconBtn: Rectangle {
        id: ib
        property string iconText: ""
        property string tip: ""
        property bool active: false
        signal clicked()

        width: Math.round(ScreenTools.defaultFontPixelHeight * 1.65)
        height: width
        radius: ScreenTools.defaultBorderRadius
        color: active ? _accentSoft : (ibMouse.pressed ? "#2B364A" : (ibMouse.containsMouse ? _bgHover : "transparent"))
        border.color: active ? "#23566C" : "transparent"
        border.width: 1

        Text {
            anchors.centerIn: parent
            text: ib.iconText
            color: ib.active ? "#67E8F9" : (ibMouse.containsMouse ? _textPrimary : _textMuted)
            font.pixelSize: Math.round(ScreenTools.defaultFontPixelHeight * 0.85)
            font.bold: ib.iconText === "+"
        }

        MouseArea {
            id: ibMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }

        ToolTip.visible: ibMouse.containsMouse && ib.tip.length > 0
        ToolTip.text: ib.tip
        ToolTip.delay: 450
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ===== 1. Rounded Glass Header Bar (44px) =====
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 44
            color: "transparent"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 8

                // Subtle AI spark dot
                Rectangle {
                    Layout.preferredWidth: 8
                    Layout.preferredHeight: 8
                    radius: 4
                    color: _approvals.length > 0 ? _amber : (_busy ? _green : _accent)

                    SequentialAnimation on opacity {
                        running: root.hostActive && (_busy || _approvals.length > 0) && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                    }
                }

                Text {
                    text: qsTr("AI 助手")
                    color: _textPrimary
                    font.pixelSize: 13
                    font.bold: true
                }

                // Active model clickable pill (opens quick config)
                Rectangle {
                    Layout.maximumWidth: Math.max(80, root.width * 0.36)
                    implicitWidth: Math.min(Math.max(80, root.width * 0.36), mdlLbl.implicitWidth + 16)
                    implicitHeight: 22
                    radius: height / 2
                    color: mdlMouse.containsMouse ? _bgHover : Qt.rgba(uiPal.windowInset.r, uiPal.windowInset.g, uiPal.windowInset.b, 0.72)
                    border.color: _configured ? uiPal.borderSubtle : _amber
                    border.width: 1

                    Text {
                        id: mdlLbl
                        anchors.centerIn: parent
                        width: parent.width - 10
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.family: "Consolas"
                        font.pixelSize: 10
                        color: _configured ? _textMuted : "#FCD34D"
                        text: _configured
                              ? (_settings ? _settings.aiModel : "model")
                              : qsTr("未配置 API")
                    }

                    MouseArea {
                        id: mdlMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showQuickConfig = !root.showQuickConfig
                    }
                }

                Item { Layout.fillWidth: true }

                IdeIconBtn {
                    id: clearChatBtn
                    property bool confirmArmed: false
                    iconText: confirmArmed ? "?" : "+"
                    tip: confirmArmed ? qsTr("再次点击确认清空当前对话") : qsTr("新对话")
                    active: confirmArmed
                    Timer {
                        id: clearChatArmTimer
                        interval: 3000
                        onTriggered: clearChatBtn.confirmArmed = false
                    }
                    onClicked: {
                        if (!_ai) return
                        const hasHistory = (typeof chatList !== "undefined" && chatList.count > 0) || _busy
                        if (hasHistory && !confirmArmed) {
                            confirmArmed = true
                            clearChatArmTimer.restart()
                            return
                        }
                        confirmArmed = false
                        clearChatArmTimer.stop()
                        _ai.clearConversation()
                    }
                }
                IdeIconBtn {
                    iconText: "⚙"
                    tip: qsTr("API 配置")
                    active: root.showQuickConfig
                    onClicked: root.showQuickConfig = !root.showQuickConfig
                }
                IdeIconBtn {
                    iconText: "»"
                    tip: qsTr("收起侧边栏 (Ctrl+L)")
                    onClicked: root.closeRequested()
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                height: 1
                color: uiPal.borderSubtle
            }
        }

        // ===== 2. Inline Quick API Config Slide-Down =====
        Rectangle {
            Layout.fillWidth: true
            visible: root.showQuickConfig || !_configured
            implicitHeight: quickCfgCol.implicitHeight + 20
            color: Qt.rgba(uiPal.windowCard.r, uiPal.windowCard.g, uiPal.windowCard.b, 0.72)

            ColumnLayout {
                id: quickCfgCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font.pixelSize: 11
                    color: !_configured ? "#FCD34D" : _textSecondary
                    text: !_configured
                          ? qsTr("填写 OpenAI 兼容 API 信息即可开始对话（支持 DeepSeek、通义千问、OpenAI、本地 Ollama）")
                          : qsTr("API 快速配置")
                }

                // Quick provider preset chips
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Repeater {
                        model: [
                            { label: "DeepSeek", url: "https://api.deepseek.com/v1", model: "deepseek-chat" },
                            { label: "OpenAI", url: "https://api.openai.com/v1", model: "gpt-4o-mini" },
                            { label: qsTr("千问"), url: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "qwen-plus" },
                            { label: "Ollama", url: "http://127.0.0.1:11434/v1", model: "qwen2.5:7b" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            implicitHeight: 22
                            implicitWidth: prLbl.implicitWidth + 12
                            radius: 4
                            color: prMouse.containsMouse ? _bgHover : _bgElevated
                            border.color: _border
                            Text {
                                id: prLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                color: _textSecondary
                                font.pixelSize: 10
                            }
                            MouseArea {
                                id: prMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root._applyPreset(modelData.url, modelData.model)
                            }
                        }
                    }
                }

                TextField {
                    id: cfgUrl
                    Layout.fillWidth: true
                    implicitHeight: 30
                    leftPadding: 9
                    rightPadding: 9
                    font.pixelSize: 11
                    font.family: "Consolas"
                    color: _textPrimary
                    placeholderText: "https://api.deepseek.com/v1"
                    placeholderTextColor: _textMuted
                    text: _settings ? _settings.aiApiBaseUrl : "https://api.openai.com/v1"
                    background: Rectangle { radius: 5; color: _bgInset; border.color: parent.activeFocus ? _accent : _border }
                    onEditingFinished: root._applyQuickConfig()
                }

                TextField {
                    id: cfgModel
                    Layout.fillWidth: true
                    implicitHeight: 30
                    leftPadding: 9
                    rightPadding: 9
                    font.pixelSize: 11
                    font.family: "Consolas"
                    color: _textPrimary
                    placeholderText: "deepseek-chat / gpt-4o-mini"
                    placeholderTextColor: _textMuted
                    text: _settings ? _settings.aiModel : "gpt-4o-mini"
                    background: Rectangle { radius: 5; color: _bgInset; border.color: parent.activeFocus ? _accent : _border }
                    onEditingFinished: root._applyQuickConfig()
                }

                // Sealed encrypted API key display (write-only, impossible to view once saved)
                Rectangle {
                    Layout.fillWidth: true
                    visible: _settings !== null && _settings.aiHasApiKey && !root._replacingKey
                    implicitHeight: 30
                    radius: 5
                    color: "#13211B"
                    border.color: "#1F513A"
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6
                        Text { text: "🔒"; font.pixelSize: 11 }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("密钥已加密锁定（不可查看）")
                            color: "#86EFAC"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            text: qsTr("更换")
                            color: "#67E8F9"
                            font.pixelSize: 11
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    cfgKey.text = ""
                                    root._replacingKey = true
                                }
                            }
                        }
                        Text {
                            text: qsTr("清除")
                            color: "#FCA5A5"
                            font.pixelSize: 11
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (_settings) _settings.clearAiApiKey()
                                    root._replacingKey = false
                                }
                            }
                        }
                    }
                }

                TextField {
                    id: cfgKey
                    Layout.fillWidth: true
                    visible: !_settings || !_settings.aiHasApiKey || root._replacingKey
                    implicitHeight: 30
                    leftPadding: 9
                    rightPadding: 9
                    font.pixelSize: 11
                    color: _textPrimary
                    echoMode: TextInput.Password
                    placeholderText: (_settings && _settings.aiHasApiKey)
                                     ? qsTr("输入新密钥覆盖并加密...")
                                     : qsTr("API Key（保存后立即加密不可查看）")
                    placeholderTextColor: _textMuted
                    text: ""
                    background: Rectangle { radius: 5; color: _bgInset; border.color: parent.activeFocus ? _accent : _border }
                    onAccepted: root._applyQuickConfig()
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: 10
                        color: (_ai && _ai.testOk) ? _green : _amber
                        text: (_ai && _ai.testResult.length > 0) ? _ai.testResult : ""
                    }
                    Rectangle {
                        implicitWidth: tstLbl.implicitWidth + 14
                        implicitHeight: 26
                        radius: 5
                        color: tstMouse.containsMouse ? _bgHover : _bgElevated
                        border.color: _border
                        Text { id: tstLbl; anchors.centerIn: parent; text: (_ai && _ai.testing) ? qsTr("测试中...") : qsTr("测试"); color: _textPrimary; font.pixelSize: 11 }
                        MouseArea {
                            id: tstMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root._applyQuickConfig()
                                if (_ai) _ai.testConnection()
                            }
                        }
                    }
                    Rectangle {
                        implicitWidth: svLbl.implicitWidth + 16
                        implicitHeight: 26
                        radius: 5
                        color: svMouse.containsMouse ? "#0891B2" : _accent
                        Text { id: svLbl; anchors.centerIn: parent; text: qsTr("保存"); color: "white"; font.pixelSize: 11; font.bold: true }
                        MouseArea {
                            id: svMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root._applyQuickConfig()
                                if (root._configured) root.showQuickConfig = false
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                height: 1
                color: uiPal.borderSubtle
            }
        }

        // ===== 3. Pinned Inline Approval Banner =====
        ColumnLayout {
            Layout.fillWidth: true
            visible: _approvals.length > 0
            spacing: 0

            Repeater {
                model: _approvals
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: appRow.implicitHeight + 16
                    color: "#211A0E"

                    RowLayout {
                        id: appRow
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        Rectangle {
                            Layout.fillHeight: true
                            Layout.preferredWidth: 3
                            radius: 1.5
                            color: _amber
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: "#FCD34D"
                                font.pixelSize: 12
                                font.bold: true
                                text: qsTr("待飞手确认 · %1").arg(modelData.title)
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: _textSecondary
                                font.pixelSize: 11
                                text: modelData.description
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignRight
                                spacing: 6
                                Rectangle {
                                    implicitWidth: rjLbl.implicitWidth + 14
                                    implicitHeight: 24
                                    radius: 4
                                    color: rjMouse.containsMouse ? "#3D1D22" : "#2A171A"
                                    border.color: _red
                                    opacity: modelData.status === "pending" ? 1.0 : 0.45
                                    Text { id: rjLbl; anchors.centerIn: parent; text: qsTr("拒绝"); color: "#FCA5A5"; font.pixelSize: 11 }
                                    MouseArea {
                                        id: rjMouse
                                        anchors.fill: parent
                                        enabled: modelData.status === "pending"
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (_ai) _ai.rejectAction(modelData.id)
                                    }
                                }
                                Rectangle {
                                    implicitWidth: okLbl.implicitWidth + 16
                                    implicitHeight: 24
                                    radius: 4
                                    color: okMouse.containsMouse ? "#15803D" : "#16A34A"
                                    opacity: modelData.status === "pending" ? 1.0 : 0.6
                                    Text { id: okLbl; anchors.centerIn: parent; text: modelData.status === "executing" ? qsTr("执行中...") : qsTr("同意执行"); color: "white"; font.pixelSize: 11; font.bold: true }
                                    MouseArea {
                                        id: okMouse
                                        anchors.fill: parent
                                        enabled: modelData.status === "pending"
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (_ai) _ai.approveAction(modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: "#78350F"
                    }
                }
            }
        }

        // ===== 4. Scrollable IDE Chat Stream (incremental model, zero jitter!) =====
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: chatList
                objectName: "aiChatList"
                anchors.fill: parent
                clip: true
                spacing: 12
                topMargin: 14
                bottomMargin: 14
                leftMargin: 14
                rightMargin: 14
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 4000
                model: _messagesModel

                property bool _autoScroll: true
                property bool _programmaticScroll: false

                function scrollToBottomNow() {
                    if (contentHeight <= height) {
                        return
                    }
                    _programmaticScroll = true
                    contentY = Math.max(0, contentHeight - height)
                    _programmaticScroll = false
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    contentItem: Rectangle {
                        implicitWidth: 5
                        radius: 2.5
                        color: "#334155"
                    }
                }

                onMovementStarted: _autoScroll = false
                onContentYChanged: {
                    if (!_programmaticScroll && moving) {
                        _autoScroll = (contentHeight - contentY - height) < 40
                    }
                }
                onMovementEnded: {
                    _autoScroll = (contentHeight - contentY - height) < 40
                }
                onCountChanged: {
                    if (_autoScroll) {
                        scrollToBottomNow()
                    }
                }
                onContentHeightChanged: {
                    if (_autoScroll && root._busy) {
                        scrollToBottomNow()
                    }
                }

                // Welcome / empty state (VS Code Copilot / Cursor style)
                Item {
                    anchors.fill: parent
                    visible: root._messageCount === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 12
                    spacing: 14

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: 12
                        color: _accentSoft
                        border.color: "#4C3A87"
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: "✦"
                            color: "#67E8F9"
                            font.pixelSize: 20
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: qsTr("SmartGCS AI 助手")
                            color: _textPrimary
                            font.pixelSize: 15
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            color: _textMuted
                            font.pixelSize: 12
                            text: qsTr("直接对话即可查询遥测、诊断告警或读写飞控参数")
                        }
                    }

                    // 2x2 starter prompt cards (collapses to 1 column at narrow widths)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: root.width >= 340 ? 2 : 1
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: [
                                { title: qsTr("状态总览"), desc: qsTr("连接 / 模式 / 位置"), prompt: qsTr("查看当前无人机状态和飞行模式") },
                                { title: qsTr("告警诊断"), desc: qsTr("检查起飞前错误"), prompt: qsTr("检查最近的告警和起飞前错误并给出建议") },
                                { title: qsTr("电池与 GPS"), desc: qsTr("实时遥测快照"), prompt: qsTr("读取电池和 GPS 实时遥测数据") },
                                { title: qsTr("参数检查"), desc: qsTr("搜索与对比默认值"), prompt: qsTr("查看云台、C10 吊舱和图传转发状态") }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: cardCol.implicitHeight + 16
                                radius: 8
                                color: cMouse.containsMouse ? _bgHover : _bgElevated
                                border.color: cMouse.containsMouse ? _borderStrong : _border
                                border.width: 1

                                ColumnLayout {
                                    id: cardCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.margins: 10
                                    spacing: 2
                                    Text {
                                        text: modelData.title
                                        color: _textPrimary
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: modelData.desc
                                        color: _textMuted
                                        font.pixelSize: 10
                                    }
                                }

                                MouseArea {
                                    id: cMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root._sendQuickPrompt(modelData.prompt)
                                }
                            }
                        }
                    }
                }
            }

                delegate: Item {
                    id: msgDelegate
                    required property string msgId
                    required property string msgRole
                    required property string msgContent
                    required property string toolName
                    required property string toolArgs
                    required property string toolResult
                    required property string msgStatus
                    required property string durationText
                    required property int toolCount
                    required property string timeText

                    width: chatList.width - chatList.leftMargin - chatList.rightMargin
                    height: bubbleLoader.height

                    property bool toolExpanded: false
                    property bool copied: false

                    Timer {
                        id: cpTimer
                        interval: 1200
                        onTriggered: msgDelegate.copied = false
                    }

                    Loader {
                        id: bubbleLoader
                        width: parent.width
                        sourceComponent: {
                            if (msgDelegate.msgRole === "user") return userComp
                            if (msgDelegate.msgRole === "tool") return toolComp
                            if (msgDelegate.msgRole === "error") return errorComp
                            if (msgDelegate.msgRole === "notice") return noticeComp
                            return assistantComp
                        }
                    }

                    // Cursor / VS Code-style user prompt block
                    Component {
                        id: userComp
                        Rectangle {
                            width: parent.width
                            height: uCol.implicitHeight + 16
                            radius: 8
                            color: _bgElevated
                            border.color: _border
                            border.width: 1

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: 6
                                width: 2
                                radius: 1
                                color: _accent
                            }

                            ColumnLayout {
                                id: uCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 15
                                anchors.rightMargin: 10
                                anchors.topMargin: 8
                                spacing: 3

                                TextEdit {
                                    Layout.fillWidth: true
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.Wrap
                                    color: _textPrimary
                                    selectionColor: _accent
                                    font.pixelSize: 13
                                    text: msgDelegate.msgContent
                                }
                            }
                        }
                    }

                    // Clean Antigravity-style borderless Markdown assistant message
                    Component {
                        id: assistantComp
                        ColumnLayout {
                            readonly property string _dur: msgDelegate.durationText
                            readonly property int _tc: msgDelegate.toolCount
                            readonly property bool _streaming: msgDelegate.msgStatus === "streaming"
                            width: parent.width
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    text: "✦"
                                    color: "#67E8F9"
                                    font.pixelSize: 11
                                }
                                Text {
                                    text: qsTr("AI 助手")
                                    color: _textMuted
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                                // Total generation duration badge (Antigravity-style)
                                Rectangle {
                                    visible: !_streaming && _dur.length > 0
                                    radius: 4
                                    color: "#1A2230"
                                    border.color: "#283448"
                                    implicitWidth: durLbl.implicitWidth + 10
                                    implicitHeight: 16
                                    Text {
                                        id: durLbl
                                        anchors.centerIn: parent
                                        text: _tc > 0
                                              ? qsTr("思考 %1 · %2 工具").arg(_dur).arg(_tc)
                                              : qsTr("用时 %1").arg(_dur)
                                        color: "#8EA0BA"
                                        font.pixelSize: 10
                                    }
                                }
                                // Live streaming timer chip
                                Rectangle {
                                    visible: _streaming
                                    radius: 4
                                    color: "#132638"
                                    border.color: "#0891B2"
                                    implicitWidth: strmLbl.implicitWidth + 10
                                    implicitHeight: 16
                                    Text {
                                        id: strmLbl
                                        anchors.centerIn: parent
                                        text: qsTr("生成中 %1").arg(root._elapsedText)
                                        color: "#67E8F9"
                                        font.pixelSize: 10
                                    }
                                }
                                Text {
                                    text: msgDelegate.timeText
                                    color: "#556277"
                                    font.pixelSize: 10
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: msgDelegate.copied ? qsTr("✓ 已复制") : qsTr("复制")
                                    color: msgDelegate.copied ? _green : (cpMouse.containsMouse ? _textPrimary : "#5F6C82")
                                    font.pixelSize: 10
                                    MouseArea {
                                        id: cpMouse
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (_ai) {
                                                _ai.copyText(msgDelegate.msgContent)
                                                msgDelegate.copied = true
                                                cpTimer.restart()
                                            }
                                        }
                                    }
                                }
                            }

                            TextEdit {
                                Layout.fillWidth: true
                                readOnly: true
                                selectByMouse: true
                                textFormat: TextEdit.RichText
                                wrapMode: TextEdit.Wrap
                                color: _textSecondary
                                selectionColor: _accent
                                font.pixelSize: 13
                                text: MD.toRichHtml(msgDelegate.msgContent)
                                onLinkActivated: (link) => Qt.openUrlExternally(link)
                            }
                        }
                    }

                    // Compact IDE tool call pill with expandable code pane
                    Component {
                        id: toolComp
                        Rectangle {
                            readonly property string st: msgDelegate.msgStatus
                            readonly property color stColor: st === "error" ? _red
                                                             : (st === "pending" ? _amber
                                                                : (st === "running" ? _accent : _green))
                            readonly property string stLabel: st === "error" ? qsTr("失败")
                                                              : (st === "pending" ? qsTr("待确认")
                                                                 : (st === "running" ? qsTr("运行中") : qsTr("完成")))
                            width: parent.width
                            height: toolCol.implicitHeight + 10
                            radius: 6
                            color: "#11161F"
                            border.color: msgDelegate.toolExpanded ? _borderStrong : uiPal.borderSubtle
                            border.width: 1

                            ColumnLayout {
                                id: toolCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 5
                                spacing: 5

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: toolHdrRow.implicitHeight

                                    RowLayout {
                                        id: toolHdrRow
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6
                                        Text {
                                            text: msgDelegate.toolExpanded ? "▾" : "▸"
                                            color: _textMuted
                                            font.pixelSize: 10
                                        }
                                        Rectangle {
                                            Layout.preferredWidth: 6
                                            Layout.preferredHeight: 6
                                            radius: 3
                                            color: stColor
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: msgDelegate.toolName
                                            color: "#67E8F9"
                                            font.family: "Consolas"
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            text: msgDelegate.durationText
                                            visible: text.length > 0
                                            color: "#6E7F97"
                                            font.family: "Consolas"
                                            font.pixelSize: 10
                                        }
                                        Text {
                                            text: stLabel
                                            color: stColor
                                            font.pixelSize: 10
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: msgDelegate.toolExpanded = !msgDelegate.toolExpanded
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    visible: msgDelegate.toolExpanded
                                    radius: 4
                                    color: _bgCode
                                    border.color: "#1F2937"
                                    implicitHeight: Math.min(180, toolDetail.implicitHeight + 12)
                                    clip: true

                                    Flickable {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        contentHeight: toolDetail.implicitHeight
                                        clip: true
                                        TextEdit {
                                            id: toolDetail
                                            width: parent.width
                                            readOnly: true
                                            selectByMouse: true
                                            wrapMode: TextEdit.WrapAnywhere
                                            color: "#A5D6FF"
                                            font.family: "Consolas"
                                            font.pixelSize: 10
                                            text: (msgDelegate.toolArgs ? ("args: " + msgDelegate.toolArgs + "\n\n") : "")
                                                  + (msgDelegate.toolResult ? ("result: " + msgDelegate.toolResult) : "")
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Error callout strip
                    Component {
                        id: errorComp
                        Rectangle {
                            width: parent.width
                            height: errTxt.implicitHeight + 14
                            radius: 6
                            color: "#271417"
                            border.color: "#7F1D1D"
                            border.width: 1
                            TextEdit {
                                id: errTxt
                                anchors.fill: parent
                                anchors.margins: 7
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                color: "#FCA5A5"
                                font.pixelSize: 11
                                text: msgDelegate.msgContent
                            }
                        }
                    }

                    // Notice callout strip
                    Component {
                        id: noticeComp
                        Rectangle {
                            width: parent.width
                            height: ntTxt.implicitHeight + 12
                            radius: 6
                            color: "#162030"
                            border.color: "#1E3A5F"
                            border.width: 1
                            Text {
                                id: ntTxt
                                anchors.fill: parent
                                anchors.margins: 6
                                wrapMode: Text.WordWrap
                                color: "#BFDBFE"
                                font.pixelSize: 11
                                text: msgDelegate.msgContent
                            }
                        }
                    }
                }
            }

            // Floating "↓ 回到底部" button when user scrolled up during streaming
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                readonly property bool _showJump: !chatList._autoScroll && chatList.contentHeight > chatList.height + 20
                opacity: _showJump ? 1 : 0
                scale: _showJump ? 1 : 0.92
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                Behavior on scale { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasingEnter } }
                implicitWidth: jmpLbl.implicitWidth + 18
                implicitHeight: 24
                radius: 12
                color: "#E61E293B"
                border.color: "#0BB4D3"
                border.width: 1
                z: 10
                Text {
                    id: jmpLbl
                    anchors.centerIn: parent
                    text: qsTr("↓ 回到底部")
                    color: "#67E8F9"
                    font.pixelSize: 11
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        chatList._autoScroll = true
                        chatList.scrollToBottomNow()
                    }
                }
            }
        }

        // ===== 5. Live Thinking / Tool Execution Timer Bar =====
        Rectangle {
            Layout.fillWidth: true
            visible: _busy
            implicitHeight: 28
            color: "#151C28"

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: "#223047"
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8
                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: _green
                    SequentialAnimation on opacity {
                        running: root.hostActive && _busy && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: ScreenTools.motionDur(480); easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDur(480); easing.type: ScreenTools.motionEasingPulse }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: (_ai && _ai.statusText.length > 0) ? _ai.statusText : qsTr("正在思考")
                    color: "#CBD5E1"
                    font.pixelSize: 11
                }
                Rectangle {
                    radius: 4
                    color: "#1E293B"
                    border.color: "#334155"
                    implicitWidth: elpLbl.implicitWidth + 12
                    implicitHeight: 18
                    Text {
                        id: elpLbl
                        anchors.centerIn: parent
                        text: root._elapsedText.length > 0 ? root._elapsedText : "0.0s"
                        color: "#67E8F9"
                        font.family: "Consolas"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }

        // ===== 5.5 Voice Input Status / Error Strip =====
        Connections {
            target: root._voice
            function onTranscriptionReady(text, autoSend) {
                if (!text || text.trim().length === 0) return
                const cur = promptInput.text
                promptInput.text = cur.trim().length > 0 ? (cur.trimEnd() + " " + text.trim()) : text.trim()
                promptInput.cursorPosition = promptInput.text.length
                promptInput.forceActiveFocus()
                if (autoSend && !root._busy) {
                    root._submit()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            visible: root._voiceRec || root._voiceTrans || root._voiceErr.length > 0
            implicitHeight: voiceStripRow.implicitHeight + 10
            radius: 7
            color: root._voiceRec ? "#2A1215" : (root._voiceTrans ? "#142E3B" : "#2A1517")
            border.color: root._voiceRec ? "#EF4444" : (root._voiceTrans ? "#0BB4D3" : "#7F1D1D")
            border.width: 1

            RowLayout {
                id: voiceStripRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 4
                    color: root._voiceRec ? "#EF4444" : (root._voiceTrans ? "#67E8F9" : "#F87171")
                    SequentialAnimation on opacity {
                        running: root.hostActive && (root._voiceRec || root._voiceTrans) && !ScreenTools.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: ScreenTools.motionDur(480); easing.type: ScreenTools.motionEasingPulse }
                        NumberAnimation { to: 1.0; duration: ScreenTools.motionDur(480); easing.type: ScreenTools.motionEasingPulse }
                    }
                }

                // Live audio waveform bar when recording
                Row {
                    visible: root._voiceRec
                    spacing: 2
                    Repeater {
                        model: 5
                        delegate: Rectangle {
                            required property int index
                            readonly property real lvl: root._voice ? root._voice.audioLevel : 0.0
                            readonly property real factor: index === 2 ? 1.0 : (index === 1 || index === 3 ? 0.72 : 0.45)
                            width: 3
                            height: Math.max(4, Math.min(14, Math.round(4 + lvl * 11 * factor)))
                            Behavior on height { NumberAnimation { duration: ScreenTools.motionDur(80); easing.type: Easing.OutQuad } }
                            radius: 1
                            anchors.verticalCenter: parent.verticalCenter
                            color: "#FCA5A5"
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: root._voiceRec ? "#FECACA" : (root._voiceTrans ? "#DDD6FE" : "#FCA5A5")
                    font.pixelSize: 11
                    text: root._voiceRec
                          ? qsTr("正在录音 %1 · 点击麦克风结束并转文字").arg(root._voice ? root._voice.elapsedText : "00:00")
                          : (root._voiceTrans
                             ? qsTr("正在调用 STT 接口转写文字...")
                             : root._voiceErr)
                }

                Rectangle {
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: vCloseMouse.containsMouse ? "#3F2024" : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#E2E8F0"
                        font.pixelSize: 13
                    }
                    MouseArea {
                        id: vCloseMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root._voice) {
                                if (root._voiceRec || root._voiceTrans) root._voice.cancelRecording()
                                else root._voice.clearError()
                            }
                        }
                    }
                }
            }
        }

        // ===== 6. Unified VS Code / Cursor Composer Box =====
        Item {
            Layout.fillWidth: true
            implicitHeight: composerRect.implicitHeight + 20

            Rectangle {
                id: composerRect
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                implicitHeight: composerCol.implicitHeight + 14
                radius: ScreenTools.cardBorderRadius
                color: Qt.rgba(uiPal.windowInset.r, uiPal.windowInset.g, uiPal.windowInset.b, 0.78)
                border.color: promptInput.activeFocus ? uiPal.brandAccent : uiPal.borderSubtle
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                ColumnLayout {
                    id: composerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    ScrollView {
                        Layout.fillWidth: true
                        implicitHeight: Math.min(108, Math.max(40, promptInput.contentHeight + 8))
                        TextArea {
                            id: promptInput
                            placeholderText: qsTr("向 AI 助手提问或下达指令... (Enter 发送)")
                            placeholderTextColor: _textMuted
                            color: _textPrimary
                            font.pixelSize: 13
                            wrapMode: TextEdit.Wrap
                            background: null
                            padding: 2
                            Keys.onReturnPressed: (event) => {
                                if (event.modifiers & Qt.ShiftModifier) {
                                    event.accepted = false
                                } else {
                                    event.accepted = true
                                    root._submit()
                                }
                            }
                            Keys.onEnterPressed: (event) => {
                                if (event.modifiers & Qt.ShiftModifier) {
                                    event.accepted = false
                                } else {
                                    event.accepted = true
                                    root._submit()
                                }
                            }
                        }
                    }

                    // Bottom toolbar inside composer
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        // Safety policy direct-picker chip (opens upward sleek glass menu)
                        Rectangle {
                            id: safetyChip
                            implicitWidth: sfChipRow.implicitWidth + 16
                            implicitHeight: 24
                            radius: height / 2
                            color: (sfMouse.containsMouse || safetyPopup.opened) ? _bgHover : _bgElevated
                            border.color: Qt.rgba(_safetyColor(_safetyMode).r, _safetyColor(_safetyMode).g, _safetyColor(_safetyMode).b, safetyPopup.opened ? 0.85 : 0.45)
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                            RowLayout {
                                id: sfChipRow
                                anchors.centerIn: parent
                                spacing: 5
                                Rectangle {
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: _safetyColor(_safetyMode)
                                }
                                Text {
                                    text: _safetyLabel(_safetyMode)
                                    color: _safetyColor(_safetyMode)
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                                Text {
                                    text: safetyPopup.opened ? "▴" : "▾"
                                    color: _safetyColor(_safetyMode)
                                    font.pixelSize: 9
                                    opacity: 0.85
                                }
                            }

                            MouseArea {
                                id: sfMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (safetyPopup.opened) safetyPopup.close()
                                    else safetyPopup.open()
                                }
                            }

                            ToolTip {
                                id: safetyTip
                                visible: sfMouse.containsMouse && !safetyPopup.opened
                                delay: 450
                                text: qsTr("点击选择 AI 操作安全策略")
                                contentItem: Text {
                                    text: safetyTip.text
                                    color: "#F1F5F9"
                                    font.pixelSize: 11
                                }
                                background: Rectangle {
                                    color: uiPal.windowCard
                                    border.color: uiPal.borderSubtle
                                    border.width: 1
                                    radius: ScreenTools.defaultBorderRadius
                                }
                            }

                            Popup {
                                id: safetyPopup
                                x: 0
                                y: -height - 8
                                width: Math.min(286, Math.max(244, composerRect.width - 16))
                                padding: 6
                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                                onAboutToShow: {
                                    const chipTop = safetyChip.mapToItem(root, 0, 0).y
                                    y = Math.max(-chipTop + 8, -implicitHeight - 8)
                                }

                                enter: Transition {
                                    ParallelAnimation {
                                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
                                        NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
                                    }
                                }
                                exit: Transition {
                                    ParallelAnimation {
                                        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
                                        NumberAnimation { property: "scale"; from: 1; to: 0.97; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
                                    }
                                }

                                background: Rectangle {
                                    radius: ScreenTools.cardBorderRadius
                                    color: uiPal.windowCard
                                    border.color: uiPal.borderSubtle
                                    border.width: 1
                                }

                                contentItem: ColumnLayout {
                                    spacing: 4

                                    Text {
                                        Layout.leftMargin: 8
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 2
                                        text: qsTr("AI 操作安全策略")
                                        color: "#8EA1B8"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Repeater {
                                        model: [
                                            { key: "readonly", title: "只读观测", badge: "最安全", desc: "仅查询状态与参数，禁止改参与控制", color: "#10B981" },
                                            { key: "confirm_write", title: "安全确认", badge: "推荐", desc: "写操作弹出卡片，飞手同意后执行", color: "#0BB4D3" },
                                            { key: "auto", title: "自动执行", badge: "带校验", desc: "范围校验通过后直接执行，适合仿真", color: "#F59E0B" },
                                            { key: "unrestricted", title: "完全免确认", badge: "高风险", desc: "跳过确认与软限制，全权直通下发", color: "#EF4444" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isCurrent: root._safetyMode === modelData.key
                                            readonly property color itemCol: modelData.color
                                            Layout.fillWidth: true
                                            implicitHeight: optRow.implicitHeight + 12
                                            radius: 7
                                            color: isCurrent
                                                   ? Qt.rgba(itemCol.r, itemCol.g, itemCol.b, 0.16)
                                                   : (optMouse.containsMouse ? uiPal.accentSubtle : "transparent")
                                            border.color: isCurrent
                                                          ? Qt.rgba(itemCol.r, itemCol.g, itemCol.b, 0.65)
                                                          : "transparent"
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                                            RowLayout {
                                                id: optRow
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.leftMargin: 9
                                                anchors.rightMargin: 9
                                                spacing: 8

                                                Rectangle {
                                                    Layout.preferredWidth: 8
                                                    Layout.preferredHeight: 8
                                                    radius: 4
                                                    color: itemCol
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    RowLayout {
                                                        spacing: 6
                                                        Text {
                                                            text: modelData.title
                                                            color: "#F1F5F9"
                                                            font.pixelSize: 12
                                                            font.bold: true
                                                        }
                                                        Rectangle {
                                                            radius: 4
                                                            color: Qt.rgba(itemCol.r, itemCol.g, itemCol.b, 0.18)
                                                            implicitWidth: optBadgeLbl.implicitWidth + 8
                                                            implicitHeight: 15
                                                            Text {
                                                                id: optBadgeLbl
                                                                anchors.centerIn: parent
                                                                text: modelData.badge
                                                                color: itemCol
                                                                font.pixelSize: 9
                                                                font.bold: true
                                                            }
                                                        }
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.WordWrap
                                                        text: (modelData.key === "unrestricted" && optMouse.confirmUnrestricted)
                                                              ? qsTr("⚠ 高风险：再次点击确认开启完全免确认模式")
                                                              : modelData.desc
                                                        color: (modelData.key === "unrestricted" && optMouse.confirmUnrestricted)
                                                               ? "#FCA5A5" : "#8EA1B8"
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Text {
                                                    visible: isCurrent
                                                    text: "✓"
                                                    color: itemCol
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                }
                                            }

                                            MouseArea {
                                                id: optMouse
                                                property bool confirmUnrestricted: false
                                                Timer {
                                                    id: unresTimer
                                                    interval: 3500
                                                    onTriggered: optMouse.confirmUnrestricted = false
                                                }
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (modelData.key === "unrestricted" && root._safetyMode !== "unrestricted" && !confirmUnrestricted) {
                                                        confirmUnrestricted = true
                                                        unresTimer.restart()
                                                        return
                                                    }
                                                    confirmUnrestricted = false
                                                    unresTimer.stop()
                                                    root._setSafetyMode(modelData.key)
                                                    safetyPopup.close()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            readonly property int _toolCount: (_ai && _ai.toolCatalog) ? _ai.toolCatalog.length : 16
                            text: root._safetyMode === "readonly"
                                  ? qsTr("%1 工具 · 只读").arg(_toolCount)
                                  : qsTr("%1 工具").arg(_toolCount)
                            color: root._safetyMode === "readonly" ? "#10B981" : "#556277"
                            font.pixelSize: 10
                        }

                        Item { Layout.fillWidth: true }

                        // Voice input (STT) button with live recording state
                        Rectangle {
                            visible: root._voice !== null
                            Layout.preferredWidth: root._voiceRec ? (micRow.implicitWidth + 16) : 28
                            Layout.preferredHeight: 28
                            radius: 14
                            Behavior on Layout.preferredWidth { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            color: root._voiceRec
                                   ? (micMouse.containsMouse ? "#DC2626" : "#EF4444")
                                   : (root._voiceTrans
                                      ? "#142E3B"
                                      : (micMouse.containsMouse ? _bgHover : _bgElevated))
                            border.color: root._voiceRec
                                          ? "#FCA5A5"
                                          : (root._voiceTrans
                                             ? "#0BB4D3"
                                             : (micMouse.containsMouse ? "#38BDF8" : _border))
                            border.width: 1

                            RowLayout {
                                id: micRow
                                anchors.centerIn: parent
                                spacing: 4

                                Rectangle {
                                    visible: root._voiceRec
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: "white"
                                }

                                Canvas {
                                    visible: !root._voiceRec && !root._voiceTrans
                                    Layout.preferredWidth: 14
                                    Layout.preferredHeight: 14
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.reset()
                                        ctx.strokeStyle = "#38BDF8"
                                        ctx.fillStyle = "#38BDF8"
                                        ctx.lineWidth = 1.4
                                        ctx.lineCap = "round"
                                        // Capsule mic body
                                        ctx.beginPath()
                                        ctx.roundedRect(5, 1.5, 4, 6.8, 2, 2)
                                        ctx.fill()
                                        // U-shaped cradle
                                        ctx.beginPath()
                                        ctx.arc(7, 6.2, 4.1, 0, Math.PI, false)
                                        ctx.stroke()
                                        // Stand stem & base
                                        ctx.beginPath()
                                        ctx.moveTo(7, 10.3)
                                        ctx.lineTo(7, 12.6)
                                        ctx.moveTo(4.8, 12.6)
                                        ctx.lineTo(9.2, 12.6)
                                        ctx.stroke()
                                    }
                                }

                                Text {
                                    visible: root._voiceRec || root._voiceTrans
                                    text: root._voiceRec
                                          ? (root._voice ? root._voice.elapsedText : "00:00")
                                          : "…"
                                    color: "white"
                                    font.family: root._voiceRec ? "Consolas" : ""
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: micMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root._voice) root._voice.toggleRecording()
                                }
                            }

                            ToolTip {
                                id: micTip
                                visible: micMouse.containsMouse
                                delay: 350
                                text: root._voiceRec
                                      ? qsTr("点击停止录音并转为文字")
                                      : (root._voiceTrans
                                         ? qsTr("正在转写中…")
                                         : (root._voice && root._voice.configured
                                            ? qsTr("语音输入（调用已配置的 STT 接口）")
                                            : qsTr("请先在「设置 → AI 助手 → 语音输入」中配置 STT 接口")))
                                contentItem: Text {
                                    text: micTip.text
                                    color: "#F1F5F9"
                                    font.pixelSize: 11
                                }
                                background: Rectangle {
                                    color: uiPal.windowCard
                                    border.color: uiPal.borderSubtle
                                    border.width: 1
                                    radius: ScreenTools.defaultBorderRadius
                                }
                            }
                        }

                        // Crisp circular Send or Stop button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 14
                            color: _busy ? _red : (promptInput.text.trim().length > 0 ? (sendMouse.containsMouse ? "#0891B2" : _accent) : _bgElevated)
                            border.color: _busy ? "#F87171" : (promptInput.text.trim().length > 0 ? "#67E8F9" : uiPal.borderSubtle)

                            Text {
                                anchors.centerIn: parent
                                text: _busy ? "■" : "↑"
                                color: (_busy || promptInput.text.trim().length > 0) ? "white" : _textMuted
                                font.pixelSize: _busy ? 10 : 14
                                font.bold: true
                            }

                            MouseArea {
                                id: sendMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (_busy) {
                                        if (_ai) _ai.cancel()
                                    } else {
                                        root._submit()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

