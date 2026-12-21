import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id: root
    anchors.fill: parent
    color: "#12161E"

    readonly property var _settings: typeof smartGCSAiSettings !== "undefined" ? smartGCSAiSettings : null
    readonly property var _ai: typeof aiChatManager !== "undefined" ? aiChatManager : null
    readonly property bool _configured: _ai !== null && _ai.configured
    readonly property string _safetyMode: _settings ? _settings.aiSafetyMode : "confirm_write"

    readonly property color _bgCard: "#1B212C"
    readonly property color _bgInset: "#10141C"
    readonly property color _bgHover: "#232B3A"
    readonly property color _border: "#2B3445"
    readonly property color _accent: "#3B82F6"
    readonly property color _green: "#22C55E"
    readonly property color _amber: "#F59E0B"
    readonly property color _red: "#EF4444"
    readonly property color _textPrimary: "#E6EDF3"
    readonly property color _textMuted: "#8B949E"

    property bool _replacingKey: false
    property bool _savedHint: false

    Timer {
        id: savedTimer
        interval: 1600
        onTriggered: root._savedHint = false
    }

    function _commit(overrideSafety) {
        if (!_settings) return
        const sf = (overrideSafety !== undefined) ? overrideSafety : _settings.aiSafetyMode
        const parsedTemp = parseFloat(tempField.text)
        const useTemp = isNaN(parsedTemp) ? 0.2 : Math.max(0, Math.min(2, parsedTemp))
        const parsedSteps = parseInt(maxStepsField.text, 10)
        const useSteps = (isNaN(parsedSteps) || parsedSteps < 1) ? 8 : Math.min(20, parsedSteps)
        const newKey = apiKeyField.text.trim()
        _settings.applyAiSettings(
            baseUrlField.text,
            newKey,
            modelField.text,
            sf,
            sysPromptField.text,
            useTemp,
            useSteps
        )
        // Immediately wipe the key from the QML input field after saving so it can never be viewed again
        if (newKey.length > 0) {
            apiKeyField.text = ""
            root._replacingKey = false
        }
        root._savedHint = true
        savedTimer.restart()
    }

    function _applyPreset(url, model) {
        baseUrlField.text = url
        modelField.text = model
        root._commit()
    }

    component DarkInput: TextField {
        color: root._textPrimary
        placeholderTextColor: root._textMuted
        selectionColor: root._accent
        selectedTextColor: "white"
        font.pixelSize: 13
        leftPadding: 12
        rightPadding: 12
        topPadding: 8
        bottomPadding: 8
        implicitHeight: 36
        background: Rectangle {
            radius: 7
            color: root._bgInset
            border.color: parent.activeFocus ? root._accent : root._border
            border.width: parent.activeFocus ? 2 : 1
        }
    }

    component PillButton: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        property bool success: false
        signal clicked()

        implicitHeight: 34
        implicitWidth: Math.max(82, btnLabel.implicitWidth + 22)
        radius: 7
        color: {
            if (success) return "#166534"
            if (primary) return btnMouse.pressed ? "#1D4ED8" : (btnMouse.containsMouse ? "#2563EB" : root._accent)
            return btnMouse.pressed ? "#2C3649" : (btnMouse.containsMouse ? root._bgHover : "#212836")
        }
        border.color: success ? root._green : (primary ? "#60A5FA" : root._border)
        border.width: 1

        Text {
            id: btnLabel
            anchors.centerIn: parent
            text: btn.text
            color: (btn.primary || btn.success) ? "white" : root._textPrimary
            font.pixelSize: 12
            font.bold: btn.primary || btn.success
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component PolicyCard: Rectangle {
        id: pc
        property string modeKey: ""
        property string title: ""
        property string badge: ""
        property color badgeColor: root._accent
        property string desc: ""
        property bool selected: root._safetyMode === modeKey

        Layout.fillWidth: true
        implicitHeight: pcCol.implicitHeight + 20
        radius: 9
        color: selected ? "#1B283D" : (pcMouse.containsMouse ? root._bgHover : root._bgInset)
        border.color: selected ? badgeColor : root._border
        border.width: selected ? 2 : 1

        RowLayout {
            id: pcCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 12
            spacing: 12

            Rectangle {
                width: 16
                height: 16
                radius: 8
                color: "transparent"
                border.color: pc.selected ? pc.badgeColor : root._textMuted
                border.width: 2
                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 4
                    visible: pc.selected
                    color: pc.badgeColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    spacing: 8
                    Text { text: pc.title; color: root._textPrimary; font.pixelSize: 13; font.bold: true }
                    Rectangle {
                        visible: pc.badge.length > 0
                        radius: 4
                        color: Qt.rgba(pc.badgeColor.r, pc.badgeColor.g, pc.badgeColor.b, 0.18)
                        border.color: Qt.rgba(pc.badgeColor.r, pc.badgeColor.g, pc.badgeColor.b, 0.5)
                        implicitWidth: bLbl.implicitWidth + 10
                        implicitHeight: 19
                        Text { id: bLbl; anchors.centerIn: parent; text: pc.badge; color: pc.badgeColor; font.pixelSize: 10; font.bold: true }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: pc.desc
                    color: root._textMuted
                    font.pixelSize: 11
                }
            }
        }

        MouseArea {
            id: pcMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root._commit(pc.modeKey)
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainColumn.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: mainColumn
            width: Math.min(flick.width - 48, 960)
            x: Math.max(24, (flick.width - width) / 2)
            y: 24
            spacing: 16

            // ===== 1. Hero Header =====
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: heroCol.implicitHeight + 30
                radius: 12
                color: root._bgCard
                border.color: root._configured ? "#1E4631" : root._border
                border.width: 1

                RowLayout {
                    id: heroCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 18
                    spacing: 14

                    Rectangle {
                        width: 42
                        height: 42
                        radius: 10
                        color: root._configured ? "#143322" : "#222A38"
                        border.color: root._configured ? root._green : root._border
                        Text {
                            anchors.centerIn: parent
                            text: "AI"
                            color: root._configured ? root._green : root._textMuted
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: qsTr("内置 AI 对话助手")
                            color: root._textPrimary
                            font.pixelSize: 18
                            font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("在主界面右侧展开 AI 侧边栏即可直接对话，调用 OpenAI 兼容 API 自动使用内置 16 个地面站工具（遥测、告警、参数、飞行控制、云台/C10 吊舱）。")
                            color: root._textMuted
                            font.pixelSize: 12
                        }
                    }

                    RowLayout {
                        spacing: 8
                        PillButton {
                            text: root._savedHint ? qsTr("✓ 已保存") : qsTr("保存配置")
                            success: root._savedHint
                            primary: !root._savedHint
                            onClicked: root._commit()
                        }
                        PillButton {
                            text: (_ai && _ai.testing) ? qsTr("测试中...") : qsTr("测试连接")
                            onClicked: {
                                root._commit()
                                if (_ai) _ai.testConnection()
                            }
                        }
                    }
                }
            }

            // Test result banner
            Rectangle {
                Layout.fillWidth: true
                visible: _ai !== null && _ai.testResult.length > 0
                radius: 8
                color: (_ai && _ai.testOk) ? "#132D1E" : "#2A1618"
                border.color: (_ai && _ai.testOk) ? root._green : root._red
                implicitHeight: testLbl.implicitHeight + 16
                Text {
                    id: testLbl
                    anchors.fill: parent
                    anchors.margins: 8
                    wrapMode: Text.WordWrap
                    color: (_ai && _ai.testOk) ? "#86EFAC" : "#FCA5A5"
                    font.pixelSize: 12
                    text: _ai ? _ai.testResult : ""
                }
            }

            // ===== 2. API Settings & Safety Policy =====
            GridLayout {
                Layout.fillWidth: true
                columns: mainColumn.width >= 760 ? 2 : 1
                columnSpacing: 16
                rowSpacing: 16

                // Left Card: API Config
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: apiCol.implicitHeight + 32
                    radius: 12
                    color: root._bgCard
                    border.color: root._border

                    ColumnLayout {
                        id: apiCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 12

                        Text { text: qsTr("API 接口配置"); color: root._textPrimary; font.pixelSize: 15; font.bold: true }

                        // Quick provider presets
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [
                                    { label: "OpenAI", url: "https://api.openai.com/v1", model: "gpt-4o-mini" },
                                    { label: "DeepSeek", url: "https://api.deepseek.com/v1", model: "deepseek-chat" },
                                    { label: qsTr("通义千问"), url: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "qwen-plus" },
                                    { label: "Ollama", url: "http://127.0.0.1:11434/v1", model: "qwen2.5:7b" }
                                ]
                                delegate: PillButton {
                                    required property var modelData
                                    implicitHeight: 28
                                    implicitWidth: 68
                                    text: modelData.label
                                    onClicked: root._applyPreset(modelData.url, modelData.model)
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("API Base URL（OpenAI 兼容）"); color: root._textMuted; font.pixelSize: 12 }
                            DarkInput {
                                id: baseUrlField
                                Layout.fillWidth: true
                                placeholderText: "https://api.openai.com/v1"
                                text: _settings ? _settings.aiApiBaseUrl : "https://api.openai.com/v1"
                                onEditingFinished: root._commit()
                            }
                        }

                        ColumnLayout {
                            id: apiKeyCol
                            Layout.fillWidth: true
                            spacing: 6
                            readonly property bool hasKey: _settings !== null && _settings.aiHasApiKey

                            Text { text: qsTr("API Key（保存后立即 DPAPI 加密，不可查看）"); color: root._textMuted; font.pixelSize: 12 }

                            // Sealed state: shown whenever a key is saved and user isn't explicitly entering a replacement
                            Rectangle {
                                Layout.fillWidth: true
                                visible: apiKeyCol.hasKey && !root._replacingKey
                                implicitHeight: 36
                                radius: 7
                                color: "#13211B"
                                border.color: "#1F513A"
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 8
                                    Text {
                                        text: "🔒"
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("••••••••••••••••  （已加密保存，无法查看或导出）")
                                        color: "#86EFAC"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                    PillButton {
                                        implicitHeight: 26
                                        implicitWidth: 62
                                        text: qsTr("更换")
                                        onClicked: {
                                            apiKeyField.text = ""
                                            root._replacingKey = true
                                        }
                                    }
                                    PillButton {
                                        implicitHeight: 26
                                        implicitWidth: 56
                                        text: qsTr("清除")
                                        onClicked: {
                                            if (_settings) _settings.clearAiApiKey()
                                            root._replacingKey = false
                                        }
                                    }
                                }
                            }

                            // Write-only input state: never pre-populated, cleared immediately on confirm/save
                            RowLayout {
                                Layout.fillWidth: true
                                visible: !apiKeyCol.hasKey || root._replacingKey
                                spacing: 8
                                DarkInput {
                                    id: apiKeyField
                                    Layout.fillWidth: true
                                    echoMode: TextInput.Password
                                    placeholderText: apiKeyCol.hasKey
                                                     ? qsTr("输入新密钥以覆盖旧密钥...")
                                                     : qsTr("输入 API Key（本地 Ollama 可留空）")
                                    text: ""
                                    onAccepted: root._commit()
                                }
                                PillButton {
                                    implicitWidth: 64
                                    primary: true
                                    text: qsTr("确定")
                                    onClicked: root._commit()
                                }
                                PillButton {
                                    visible: apiKeyCol.hasKey
                                    implicitWidth: 56
                                    text: qsTr("取消")
                                    onClicked: {
                                        apiKeyField.text = ""
                                        root._replacingKey = false
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("模型名称"); color: root._textMuted; font.pixelSize: 12 }
                            DarkInput {
                                id: modelField
                                Layout.fillWidth: true
                                placeholderText: "gpt-4o-mini / deepseek-chat / qwen-plus"
                                text: _settings ? _settings.aiModel : "gpt-4o-mini"
                                onEditingFinished: root._commit()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: qsTr("Temperature (0–2)"); color: root._textMuted; font.pixelSize: 12 }
                                DarkInput {
                                    id: tempField
                                    Layout.fillWidth: true
                                    text: _settings ? String(_settings.aiTemperature) : "0.2"
                                    onEditingFinished: root._commit()
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: qsTr("单轮最大工具步数"); color: root._textMuted; font.pixelSize: 12 }
                                DarkInput {
                                    id: maxStepsField
                                    Layout.fillWidth: true
                                    text: _settings ? String(_settings.aiMaxToolSteps) : "8"
                                    inputMethodHints: Qt.ImhDigitsOnly
                                    onEditingFinished: root._commit()
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("补充系统提示词（可选）"); color: root._textMuted; font.pixelSize: 12 }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 72
                                radius: 7
                                color: root._bgInset
                                border.color: sysPromptField.activeFocus ? root._accent : root._border
                                ScrollView {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    TextArea {
                                        id: sysPromptField
                                        color: root._textPrimary
                                        placeholderText: qsTr("例如：优先关注电池温升与 RTK 定位精度...")
                                        placeholderTextColor: root._textMuted
                                        font.pixelSize: 12
                                        wrapMode: TextEdit.Wrap
                                        background: null
                                        text: _settings ? _settings.aiSystemPrompt : ""
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Card: Safety Policy
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: secCol.implicitHeight + 32
                    radius: 12
                    color: root._bgCard
                    border.color: root._border

                    ColumnLayout {
                        id: secCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 10

                        Text { text: qsTr("AI 操作安全策略"); color: root._textPrimary; font.pixelSize: 15; font.bold: true }

                        PolicyCard {
                            modeKey: "readonly"
                            title: qsTr("只读观测模式")
                            badge: qsTr("最安全")
                            badgeColor: root._green
                            desc: qsTr("仅允许 AI 读取实时遥测、告警、任务与全部参数，并在侧边栏给出建议，禁止改参与飞行控制。")
                        }

                        PolicyCard {
                            modeKey: "confirm_write"
                            title: qsTr("安全确认模式")
                            badge: qsTr("推荐")
                            badgeColor: root._accent
                            desc: qsTr("AI 发起改参、切模式、解锁或飞行指令时，需飞手在侧边栏点击「同意执行」后才会真正下发。")
                        }

                        PolicyCard {
                            modeKey: "auto"
                            title: qsTr("自动执行模式")
                            badge: qsTr("带范围校验")
                            badgeColor: root._amber
                            desc: qsTr("通过范围与枚举校验后直接执行 AI 的改参与控制指令，无需确认，适用于仿真与台架调试。")
                        }

                        PolicyCard {
                            modeKey: "unrestricted"
                            title: qsTr("完全免确认模式")
                            badge: qsTr("高风险")
                            badgeColor: root._red
                            desc: qsTr("无需人工确认，AI 可直接修改任意参数（含跳过范围限制）及执行解锁、起飞、切模式等操作。")
                        }
                    }
                }
            }

            // ===== 3. Built-in Tools Catalog =====
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: toolsCol.implicitHeight + 32
                radius: 12
                color: root._bgCard
                border.color: root._border

                ColumnLayout {
                    id: toolsCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    Text {
                        text: qsTr("内置工具列表")
                        color: root._textPrimary
                        font.pixelSize: 15
                        font.bold: true
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: mainColumn.width >= 700 ? 2 : 1
                        columnSpacing: 10
                        rowSpacing: 8

                        Repeater {
                            model: _ai ? _ai.toolCatalog : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: tRow.implicitHeight + 14
                                radius: 7
                                color: root._bgInset
                                border.color: root._border

                                ColumnLayout {
                                    id: tRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.margins: 10
                                    spacing: 2

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: modelData.name
                                            color: "#93C5FD"
                                            font.family: "Consolas"
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        Rectangle {
                                            radius: 4
                                            color: modelData.mutating ? "#3B2610" : "#132D1E"
                                            implicitWidth: tagLbl.implicitWidth + 8
                                            implicitHeight: 16
                                            Text {
                                                id: tagLbl
                                                anchors.centerIn: parent
                                                text: modelData.category
                                                color: modelData.mutating ? root._amber : root._green
                                                font.pixelSize: 9
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: modelData.description
                                        color: root._textMuted
                                        font.pixelSize: 11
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

