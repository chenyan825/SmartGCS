import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id: root
    anchors.fill: parent
    color: "#12161E"

    readonly property var _settings: typeof mcpSettings !== "undefined" ? mcpSettings : null
    readonly property var _mcp: typeof mcpBridge !== "undefined" ? mcpBridge : null
    readonly property bool _running: _mcp !== null && _mcp.running
    readonly property bool _authEnforced: _mcp !== null && _mcp.authEnforced
    readonly property string _safetyMode: _settings ? _settings.mcpSafetyMode : "confirm_write"

    // Design tokens (modern dark GCS theme)
    readonly property color _bgCard: "#1B212C"
    readonly property color _bgInset: "#10141C"
    readonly property color _bgHover: "#232B3A"
    readonly property color _border: "#2B3445"
    readonly property color _borderFocus: "#3B82F6"
    readonly property color _accent: "#3B82F6"
    readonly property color _green: "#22C55E"
    readonly property color _amber: "#F59E0B"
    readonly property color _red: "#EF4444"
    readonly property color _textPrimary: "#E6EDF3"
    readonly property color _textMuted: "#8B949E"

    property int _configTab: 0 // 0=HTTP, 1=SSE, 2=Stdio
    property bool _copiedHint: false
    property bool _refreshedHint: false

    Timer {
        id: copiedTimer
        interval: 1800
        onTriggered: root._copiedHint = false
    }

    Timer {
        id: refreshedTimer
        interval: 1500
        onTriggered: root._refreshedHint = false
    }

    function _commit(overrideEnabled, overrideSafety, overrideAuth) {
        if (!_settings) {
            return
        }
        const en = (overrideEnabled !== undefined) ? overrideEnabled : _settings.mcpEnabled
        const sf = (overrideSafety !== undefined) ? overrideSafety : _settings.mcpSafetyMode
        const au = (overrideAuth !== undefined) ? overrideAuth : _settings.mcpRequireAuthOnLoopback
        const parsedPort = parseInt(mcpPortField.text, 10)
        const usePort = (isNaN(parsedPort) || parsedPort <= 0 || parsedPort > 65535) ? 19100 : parsedPort
        _settings.applyMcpSettings(en, mcpHostField.text, usePort, sf, au)
    }

    function _currentSnippet() {
        if (!_mcp) {
            return ""
        }
        if (_configTab === 1) return _mcp.sseConfigJson
        if (_configTab === 2) return _mcp.stdioConfigJson
        return _mcp.clientConfigJson
    }

    // Reusable sleek dark input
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
            border.color: parent.activeFocus ? root._borderFocus : root._border
            border.width: parent.activeFocus ? 2 : 1
        }
    }

    // Reusable modern pill button
    component PillButton: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        property bool success: false
        signal clicked()

        implicitHeight: 34
        implicitWidth: Math.max(84, btnLabel.implicitWidth + 24)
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

    // Reusable modern toggle switch
    component ModernSwitch: Rectangle {
        id: sw
        property bool checked: false
        signal toggled(bool value)

        implicitWidth: 44
        implicitHeight: 24
        radius: 12
        color: checked ? root._green : "#2D3648"
        border.color: checked ? "#4ADE80" : "#3E495E"
        border.width: 1

        Behavior on color { ColorAnimation { duration: 140 } }

        Rectangle {
            width: 18
            height: 18
            radius: 9
            y: 3
            x: sw.checked ? (sw.width - width - 3) : 3
            color: "white"
            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled(!sw.checked)
        }
    }

    // Reusable selectable safety policy card
    component PolicyCard: Rectangle {
        id: pc
        property string modeKey: ""
        property string title: ""
        property string badge: ""
        property color badgeColor: root._accent
        property string desc: ""
        property bool selected: root._safetyMode === modeKey

        Layout.fillWidth: true
        implicitHeight: pcCol.implicitHeight + 22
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
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: pc.title
                        color: root._textPrimary
                        font.pixelSize: 13
                        font.bold: true
                    }
                    Rectangle {
                        visible: pc.badge.length > 0
                        radius: 4
                        color: Qt.rgba(pc.badgeColor.r, pc.badgeColor.g, pc.badgeColor.b, 0.18)
                        border.color: Qt.rgba(pc.badgeColor.r, pc.badgeColor.g, pc.badgeColor.b, 0.55)
                        border.width: 1
                        implicitWidth: pcBadgeLbl.implicitWidth + 12
                        implicitHeight: 20
                        Text {
                            id: pcBadgeLbl
                            anchors.centerIn: parent
                            text: pc.badge
                            color: pc.badgeColor
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: pc.desc
                    color: root._textMuted
                    font.pixelSize: 12
                }
            }
        }

        MouseArea {
            id: pcMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root._commit(undefined, pc.modeKey, undefined)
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

            // ===== 1. Hero Status Card =====
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: heroCol.implicitHeight + 32
                radius: 12
                color: root._bgCard
                border.color: root._running ? "#1E4631" : root._border
                border.width: 1

                ColumnLayout {
                    id: heroCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 18
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        // Accent emblem
                        Rectangle {
                            width: 40
                            height: 40
                            radius: 10
                            color: root._running ? "#143322" : "#222A38"
                            border.color: root._running ? root._green : root._border
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: "MCP"
                                color: root._running ? root._green : root._textMuted
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: qsTr("AI MCP 服务中心")
                                color: root._textPrimary
                                font.pixelSize: 18
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: qsTr("开放标准 MCP 协议（Streamable HTTP / Legacy SSE / Stdio），供 Antigravity、Cursor、Claude 等外部 Agent 实时观测与协同控制地面站")
                                color: root._textMuted
                                font.pixelSize: 12
                            }
                        }

                        // Status pill + refresh button + master switch
                        RowLayout {
                            spacing: 10
                            PillButton {
                                text: root._refreshedHint ? qsTr("✓ 已刷新") : qsTr("刷新服务")
                                success: root._refreshedHint
                                onClicked: {
                                    if (_mcp) {
                                        root._commit()
                                        _mcp.restartServer()
                                        root._refreshedHint = true
                                        refreshedTimer.restart()
                                    }
                                }
                            }
                            Rectangle {
                                radius: 12
                                color: root._running ? "#132D1E" : "#242B38"
                                border.color: root._running ? root._green : root._border
                                border.width: 1
                                implicitWidth: stRow.implicitWidth + 18
                                implicitHeight: 26
                                RowLayout {
                                    id: stRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 4
                                        color: root._running ? root._green : root._textMuted
                                    }
                                    Text {
                                        text: root._running ? qsTr("运行中") : qsTr("已停止")
                                        color: root._running ? root._green : root._textMuted
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }
                            }
                            ModernSwitch {
                                checked: _settings ? _settings.mcpEnabled : true
                                onToggled: (val) => root._commit(val, undefined, undefined)
                            }
                        }
                    }

                    // 3 KPI tiles
                    GridLayout {
                        Layout.fillWidth: true
                        columns: mainColumn.width >= 640 ? 3 : 1
                        columnSpacing: 12
                        rowSpacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 54
                            radius: 8
                            color: root._bgInset
                            border.color: root._border
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 2
                                Text { text: qsTr("HTTP 接入地址"); color: root._textMuted; font.pixelSize: 11 }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: _mcp ? _mcp.endpointUrl : "http://127.0.0.1:19100/mcp"
                                    color: root._textPrimary
                                    font.family: "Consolas"
                                    font.pixelSize: 13
                                    font.bold: true
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 54
                            radius: 8
                            color: root._bgInset
                            border.color: root._border
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 2
                                Text { text: qsTr("认证策略"); color: root._textMuted; font.pixelSize: 11 }
                                Text {
                                    text: root._authEnforced ? qsTr("Bearer Token 校验") : qsTr("本机回环免密直连")
                                    color: root._authEnforced ? root._amber : root._green
                                    font.pixelSize: 13
                                    font.bold: true
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 54
                            radius: 8
                            color: root._bgInset
                            border.color: root._border
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 2
                                Text { text: qsTr("已处理请求 / 待确认"); color: root._textMuted; font.pixelSize: 11 }
                                Text {
                                    text: _mcp ? qsTr("%1 次  ·  %2 项待确认").arg(_mcp.requestCount).arg(_mcp.pendingCount) : "0 · 0"
                                    color: (_mcp && _mcp.pendingCount > 0) ? root._amber : root._textPrimary
                                    font.pixelSize: 13
                                    font.bold: true
                                }
                            }
                        }
                    }

                    // Error banner if listen failed
                    Rectangle {
                        Layout.fillWidth: true
                        visible: _mcp !== null && _mcp.lastError && _mcp.lastError.length > 0
                        radius: 7
                        color: "#2D1819"
                        border.color: root._red
                        border.width: 1
                        implicitHeight: errTxt.implicitHeight + 16
                        Text {
                            id: errTxt
                            anchors.fill: parent
                            anchors.margins: 8
                            wrapMode: Text.WordWrap
                            color: "#FCA5A5"
                            font.pixelSize: 12
                            text: _mcp ? qsTr("服务异常：%1").arg(_mcp.lastError) : ""
                        }
                    }
                }
            }

            // ===== 2. Two-Column Section: Network & Auth | Safety Policy =====
            GridLayout {
                Layout.fillWidth: true
                columns: mainColumn.width >= 760 ? 2 : 1
                columnSpacing: 16
                rowSpacing: 16

                // Left Card: Network & Auth
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: netCol.implicitHeight + 32
                    radius: 12
                    color: root._bgCard
                    border.color: root._border
                    border.width: 1

                    ColumnLayout {
                        id: netCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 12

                        Text {
                            text: qsTr("网络与访问鉴权")
                            color: root._textPrimary
                            font.pixelSize: 15
                            font.bold: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: qsTr("监听地址"); color: root._textMuted; font.pixelSize: 12 }
                                DarkInput {
                                    id: mcpHostField
                                    Layout.fillWidth: true
                                    text: _settings ? _settings.mcpHost : "127.0.0.1"
                                    onEditingFinished: root._commit()
                                }
                            }
                            ColumnLayout {
                                Layout.preferredWidth: 110
                                spacing: 4
                                Text { text: qsTr("端口"); color: root._textMuted; font.pixelSize: 12 }
                                DarkInput {
                                    id: mcpPortField
                                    Layout.fillWidth: true
                                    text: _settings ? String(_settings.mcpPort) : "19100"
                                    inputMethodHints: Qt.ImhDigitsOnly
                                    onEditingFinished: root._commit()
                                }
                            }
                        }

                        // Loopback auth toggle row
                        Rectangle {
                            Layout.fillWidth: true
                            radius: 8
                            color: root._bgInset
                            border.color: root._border
                            implicitHeight: lbRow.implicitHeight + 16
                            RowLayout {
                                id: lbRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.margins: 10
                                spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: qsTr("本机 127.0.0.1 强制校验 Token")
                                        color: root._textPrimary
                                        font.pixelSize: 13
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: qsTr("关闭时本机 Agent 填 URL 即可直连；监听 0.0.0.0 时始终强制校验")
                                        color: root._textMuted
                                        font.pixelSize: 11
                                    }
                                }
                                ModernSwitch {
                                    checked: _settings ? _settings.mcpRequireAuthOnLoopback : false
                                    onToggled: (val) => root._commit(undefined, undefined, val)
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("Bearer Token"); color: root._textMuted; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                DarkInput {
                                    Layout.fillWidth: true
                                    readOnly: true
                                    font.family: "Consolas"
                                    text: _settings ? _settings.mcpToken : ""
                                }
                                PillButton {
                                    text: qsTr("重置密钥")
                                    onClicked: if (_settings) _settings.regenerateMcpToken()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            visible: mcpHostField.text.trim() !== "127.0.0.1" && mcpHostField.text.trim() !== "localhost"
                            radius: 7
                            color: "#2B2112"
                            border.color: root._amber
                            border.width: 1
                            implicitHeight: lanWarn.implicitHeight + 14
                            Text {
                                id: lanWarn
                                anchors.fill: parent
                                anchors.margins: 7
                                wrapMode: Text.WordWrap
                                color: "#FCD34D"
                                font.pixelSize: 12
                                text: qsTr("局域网暴露提醒：非 127.0.0.1 绑定时，请妥善保管上方 Bearer Token。")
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
                    border.width: 1

                    ColumnLayout {
                        id: secCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 10

                        Text {
                            text: qsTr("AI 操作安全策略")
                            color: root._textPrimary
                            font.pixelSize: 15
                            font.bold: true
                        }

                        PolicyCard {
                            modeKey: "readonly"
                            title: qsTr("只读观测模式")
                            badge: qsTr("最安全")
                            badgeColor: root._green
                            desc: qsTr("仅允许 AI 读取实时遥测、告警、任务与全部参数，并在界面弹出诊断建议，禁止一切改参与飞行控制。")
                        }

                        PolicyCard {
                            modeKey: "confirm_write"
                            title: qsTr("安全确认模式")
                            badge: qsTr("推荐")
                            badgeColor: root._accent
                            desc: qsTr("AI 发起改参、切换模式、解锁或飞行指令时，需飞手在主界面点击「同意执行」，结果将实时回传给 AI。")
                        }

                        PolicyCard {
                            modeKey: "auto"
                            title: qsTr("自动执行模式")
                            badge: qsTr("带范围校验")
                            badgeColor: root._amber
                            desc: qsTr("通过范围与枚举校验后直接执行 AI 的改参与控制指令，无需弹窗确认，适用于仿真与台架调试。")
                        }

                        PolicyCard {
                            modeKey: "unrestricted"
                            title: qsTr("完全免确认模式")
                            badge: qsTr("高风险 · 全权直通")
                            badgeColor: root._red
                            desc: qsTr("完全不需要人工确认，AI 可直接修改任意参数（含跳过范围软限制）及执行解锁、起飞、切模式等所有风险操作。")
                        }
                    }
                }
            }

            // ===== 3. Client Quick-Connect Config Card =====
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: cfgCol.implicitHeight + 32
                radius: 12
                color: root._bgCard
                border.color: root._border
                border.width: 1

                ColumnLayout {
                    id: cfgCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: qsTr("外部 Agent 客户端快速接入配置")
                            color: root._textPrimary
                            font.pixelSize: 15
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        PillButton {
                            text: root._copiedHint ? qsTr("✓ 已复制") : qsTr("复制配置 JSON")
                            primary: !root._copiedHint
                            success: root._copiedHint
                            onClicked: {
                                if (_mcp) {
                                    _mcp.copyText(root._currentSnippet())
                                    root._copiedHint = true
                                    copiedTimer.restart()
                                }
                            }
                        }
                    }

                    // Protocol tabs
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: [
                                { idx: 0, label: qsTr("Streamable HTTP (/mcp)") },
                                { idx: 1, label: qsTr("Legacy SSE (/sse)") },
                                { idx: 2, label: qsTr("Stdio 代理脚本") }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: root._configTab === modelData.idx
                                implicitHeight: 30
                                implicitWidth: tabLbl.implicitWidth + 22
                                radius: 6
                                color: active ? "#1D2F4D" : root._bgInset
                                border.color: active ? root._accent : root._border
                                border.width: 1
                                Text {
                                    id: tabLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: active ? "#93C5FD" : root._textMuted
                                    font.pixelSize: 12
                                    font.bold: active
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root._configTab = modelData.idx
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        radius: 8
                        color: "#0D1117"
                        border.color: root._border
                        border.width: 1
                        implicitHeight: codeTxt.implicitHeight + 24

                        TextEdit {
                            id: codeTxt
                            anchors.fill: parent
                            anchors.margins: 12
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            color: "#A5D6FF"
                            selectionColor: root._accent
                            font.family: "Consolas"
                            font.pixelSize: 13
                            text: root._currentSnippet()
                        }
                    }
                }
            }
        }
    }
}
