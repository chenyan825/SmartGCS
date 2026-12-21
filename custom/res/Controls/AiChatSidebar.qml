import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import "MarkdownRenderer.js" as MD

Rectangle {
    id: root

    readonly property var _ai: typeof aiChatManager !== "undefined" ? aiChatManager : null
    readonly property var _settings: typeof smartGCSAiSettings !== "undefined" ? smartGCSAiSettings : null
    readonly property var _messagesModel: _ai ? _ai.messagesModel : null
    readonly property int _messageCount: _messagesModel ? _messagesModel.count : 0
    readonly property var _approvals: _ai ? _ai.pendingApprovals : []
    readonly property bool _busy: _ai ? _ai.busy : false
    readonly property string _elapsedText: _ai ? _ai.elapsedText : ""
    readonly property bool _configured: _ai ? _ai.configured : false
    readonly property string _safetyMode: _settings ? _settings.aiSafetyMode : "confirm_write"

    property bool showQuickConfig: false
    property bool _replacingKey: false
    signal closeRequested()

    // VS Code Dark+ / Cursor-inspired clean flat palette
    readonly property color _bgSurface: "#141820"
    readonly property color _bgHeader: "#181D27"
    readonly property color _bgElevated: "#1D2430"
    readonly property color _bgHover: "#242D3D"
    readonly property color _bgInset: "#0E1219"
    readonly property color _bgCode: "#0B0E14"
    readonly property color _border: "#283244"
    readonly property color _borderStrong: "#36435A"
    readonly property color _accent: "#3B82F6"
    readonly property color _accentSoft: "#1A2B47"
    readonly property color _green: "#22C55E"
    readonly property color _amber: "#F59E0B"
    readonly property color _red: "#EF4444"
    readonly property color _textPrimary: "#E5E9F0"
    readonly property color _textSecondary: "#B4C0D3"
    readonly property color _textMuted: "#76839A"

    color: _bgSurface
    clip: true

    // Flush left hairline divider (true VS Code Secondary Side Bar feel)
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: _border
        z: 10
    }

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

    function _cycleSafetyMode() {
        if (!_settings) return
        const order = ["readonly", "confirm_write", "auto", "unrestricted"]
        const idx = order.indexOf(_settings.aiSafetyMode)
        const next = order[(idx + 1) % order.length]
        _settings.setAiSafetyMode(next)
    }

    function _submit() {
        if (!_ai || _busy) return
        var txt = promptInput.text.trim()
        if (txt.length === 0) return
        promptInput.text = ""
        chatList._autoScroll = true
        _ai.sendMessage(txt)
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
        _applyQuickConfig()
    }

    // Minimalist IDE icon button component
    component IdeIconBtn: Rectangle {
        id: ib
        property string iconText: ""
        property string tip: ""
        property bool active: false
        signal clicked()

        width: 26
        height: 26
        radius: 5
        color: active ? _accentSoft : (ibMouse.pressed ? "#2B364A" : (ibMouse.containsMouse ? _bgHover : "transparent"))
        border.color: active ? "#2B4B7E" : "transparent"
        border.width: 1

        Text {
            anchors.centerIn: parent
            text: ib.iconText
            color: ib.active ? "#93C5FD" : (ibMouse.containsMouse ? _textPrimary : _textMuted)
            font.pixelSize: 13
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
        anchors.leftMargin: 1
        spacing: 0

        // ===== 1. IDE Header Bar (42px) =====
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 42
            color: _bgHeader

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
                        running: _busy || _approvals.length > 0
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 600 }
                        NumberAnimation { to: 1.0; duration: 600 }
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
                    implicitWidth: Math.min(Math.max(80, root.width * 0.36), mdlLbl.implicitWidth + 14)
                    implicitHeight: 21
                    radius: 4
                    color: mdlMouse.containsMouse ? _bgHover : _bgElevated
                    border.color: _configured ? _border : _amber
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
                    iconText: "+"
                    tip: qsTr("新对话")
                    onClicked: if (_ai) _ai.clearConversation()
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
                height: 1
                color: _border
            }
        }

        // ===== 2. Inline Quick API Config Slide-Down =====
        Rectangle {
            Layout.fillWidth: true
            visible: root.showQuickConfig || !_configured
            implicitHeight: quickCfgCol.implicitHeight + 20
            color: "#161B24"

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
                            color: "#93C5FD"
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
                        color: svMouse.containsMouse ? "#2563EB" : _accent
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
                height: 1
                color: _border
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
                        border.color: "#2E4F82"
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: "✦"
                            color: "#60A5FA"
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
                            text: qsTr("直接对话即可查询遥测、诊断告警、读写飞控参数或控制云台")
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
                                { title: qsTr("云台状态"), desc: qsTr("吊舱与图传状态"), prompt: qsTr("查看云台、C10 吊舱和图传转发状态") }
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
                                    color: "#60A5FA"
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
                                    border.color: "#2563EB"
                                    implicitWidth: strmLbl.implicitWidth + 10
                                    implicitHeight: 16
                                    Text {
                                        id: strmLbl
                                        anchors.centerIn: parent
                                        text: qsTr("生成中 %1").arg(root._elapsedText)
                                        color: "#93C5FD"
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
                            border.color: msgDelegate.toolExpanded ? _borderStrong : "#202938"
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
                                            color: "#93C5FD"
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
                visible: !chatList._autoScroll && chatList.contentHeight > chatList.height + 20
                implicitWidth: jmpLbl.implicitWidth + 18
                implicitHeight: 24
                radius: 12
                color: "#E61E293B"
                border.color: "#3B82F6"
                border.width: 1
                z: 10
                Text {
                    id: jmpLbl
                    anchors.centerIn: parent
                    text: qsTr("↓ 回到底部")
                    color: "#93C5FD"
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
                        running: _busy
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 480 }
                        NumberAnimation { to: 1.0; duration: 480 }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: (_ai && _ai.statusText.length > 0) ? _ai.statusText : qsTr("正在思考")
                    color: "#B4C0D3"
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
                        color: "#93C5FD"
                        font.family: "Consolas"
                        font.pixelSize: 10
                        font.bold: true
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
                radius: 10
                color: _bgInset
                border.color: promptInput.activeFocus ? _accent : _border
                border.width: 1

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

                        // Safety policy quick-cycle chip
                        Rectangle {
                            implicitWidth: sfChipRow.implicitWidth + 12
                            implicitHeight: 22
                            radius: 5
                            color: sfMouse.containsMouse ? _bgHover : _bgElevated
                            border.color: Qt.rgba(_safetyColor(_safetyMode).r, _safetyColor(_safetyMode).g, _safetyColor(_safetyMode).b, 0.45)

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
                            }

                            MouseArea {
                                id: sfMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root._cycleSafetyMode()
                            }

                            ToolTip.visible: sfMouse.containsMouse
                            ToolTip.text: qsTr("点击切换安全策略：只读 / 需确认 / 自动 / 免确认")
                            ToolTip.delay: 400
                        }

                        Text {
                            text: qsTr("16 工具")
                            color: "#556277"
                            font.pixelSize: 10
                        }

                        Item { Layout.fillWidth: true }

                        // Crisp circular/rounded Send or Stop button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 7
                            color: _busy ? _red : (promptInput.text.trim().length > 0 ? (sendMouse.containsMouse ? "#2563EB" : _accent) : _bgElevated)
                            border.color: _busy ? "#F87171" : (promptInput.text.trim().length > 0 ? "#60A5FA" : _border)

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

