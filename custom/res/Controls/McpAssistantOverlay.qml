pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Item {
    id: root

    property bool expanded: true
    property real maxPanelWidth: ScreenTools.defaultFontPixelWidth * 46
    property real maxPanelHeight: ScreenTools.defaultFontPixelHeight * 28

    // qmllint disable unqualified
    readonly property var _mcp: typeof mcpBridge !== "undefined" ? mcpBridge : null
    // qmllint enable unqualified
    readonly property var _approvals: _mcp ? _mcp.pendingApprovals : []
    readonly property var _messages: _mcp ? _mcp.messages : []
    readonly property bool hasContent: _approvals.length > 0 || _messages.length > 0
    readonly property real _margin: ScreenTools.defaultFontPixelWidth * 1.5

    visible: _mcp !== null && hasContent
    implicitWidth: expanded ? maxPanelWidth : collapsedPill.implicitWidth
    implicitHeight: expanded ? panel.height : collapsedPill.implicitHeight

    Behavior on implicitWidth { NumberAnimation { duration: ScreenTools.motionDurationSlow; easing.type: Easing.OutCubic } }
    Behavior on implicitHeight { NumberAnimation { duration: ScreenTools.motionDurationSlow; easing.type: Easing.OutCubic } }

    QGCPalette { id: qgcPal; colorGroupEnabled: root.enabled }

    QGCButton {
        id: collapsedPill
        anchors.right: parent.right
        visible: opacity > 0
        enabled: !root.expanded
        opacity: root.expanded ? 0 : 1
        backRadius: height / 2
        backgroundColor: qgcPal.windowPanel
        text: root._approvals.length > 0
              ? qsTr("AI 助手 · %1 项待确认").arg(root._approvals.length)
              : qsTr("AI 助手 · %1 条回应").arg(root._messages.length)
        leftPadding: root._margin * 2.5
        onClicked: root.expanded = true
        Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast } }

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: root._margin
            anchors.verticalCenter: parent.verticalCenter
            width: ScreenTools.defaultFontPixelWidth
            height: width
            radius: height / 2
            color: qgcPal.brandAccent
        }
    }

    Rectangle {
        id: panel
        anchors.right: parent.right
        width: root.maxPanelWidth
        height: Math.min(root.maxPanelHeight, headerRow.implicitHeight + cards.implicitHeight + root._margin * 3)
        radius: ScreenTools.panelBorderRadius
        color: qgcPal.windowPanel
        border.color: qgcPal.borderSubtle
        border.width: 1
        visible: opacity > 0
        enabled: root.expanded
        opacity: root.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDuration } }

        RowLayout {
            id: headerRow
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root._margin
            spacing: ScreenTools.defaultFontPixelWidth

            Rectangle {
                Layout.preferredWidth: ScreenTools.defaultFontPixelWidth
                Layout.preferredHeight: ScreenTools.defaultFontPixelWidth
                radius: height / 2
                color: qgcPal.brandAccent
            }
            QGCLabel {
                Layout.fillWidth: true
                font.bold: true
                elide: Text.ElideRight
                text: root._approvals.length > 0
                      ? qsTr("AI 助手 · %1 项待确认").arg(root._approvals.length)
                      : qsTr("AI 助手回应 (%1)").arg(root._messages.length)
            }
            QGCButton {
                visible: root._messages.length > 0 && root._approvals.length === 0
                text: qsTr("清空")
                onClicked: if (root._mcp) root._mcp.clearMessages()
            }
            QGCButton {
                text: qsTr("收起")
                onClicked: root.expanded = false
            }
        }

        Flickable {
            id: scroll
            anchors.top: headerRow.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: root._margin
            contentWidth: width
            contentHeight: cards.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            ColumnLayout {
                id: cards
                width: scroll.width
                spacing: ScreenTools.defaultFontPixelWidth

                Repeater {
                    model: root._approvals
                    delegate: Rectangle {
                        id: approvalCard
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: approvalColumn.implicitHeight + root._margin * 2
                        radius: ScreenTools.cardBorderRadius
                        color: qgcPal.windowCard
                        border.color: qgcPal.brandAccent
                        border.width: 1

                        ColumnLayout {
                            id: approvalColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: root._margin
                            spacing: ScreenTools.defaultFontPixelWidth

                            QGCLabel {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font.bold: true
                                text: approvalCard.modelData.title
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: qgcPal.textSecondary
                                text: approvalCard.modelData.description
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Item { Layout.fillWidth: true }
                                QGCButton {
                                    text: qsTr("拒绝")
                                    enabled: approvalCard.modelData.status === "pending"
                                    onClicked: if (root._mcp) root._mcp.rejectAction(approvalCard.modelData.id)
                                }
                                QGCButton {
                                    primary: true
                                    text: approvalCard.modelData.status === "executing" ? qsTr("执行中…") : qsTr("同意执行")
                                    enabled: approvalCard.modelData.status === "pending"
                                    onClicked: if (root._mcp) root._mcp.approveAction(approvalCard.modelData.id)
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: root._messages.slice(0, 3)
                    delegate: Rectangle {
                        id: messageCard
                        required property var modelData
                        readonly property bool hasAlert: messageCard.modelData.level === "critical" || messageCard.modelData.level === "warning"
                        readonly property color indicatorColor: messageCard.modelData.level === "critical" ? qgcPal.errorIndicator
                                                               : (messageCard.modelData.level === "warning" ? qgcPal.warningIndicator : qgcPal.brandAccent)

                        Layout.fillWidth: true
                        implicitHeight: messageColumn.implicitHeight + root._margin * 2
                        radius: ScreenTools.cardBorderRadius
                        color: qgcPal.windowCard
                        border.color: hasAlert ? indicatorColor : qgcPal.borderSubtle
                        border.width: 1

                        ColumnLayout {
                            id: messageColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: root._margin
                            spacing: ScreenTools.defaultFontPixelWidth * 0.5

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: ScreenTools.defaultFontPixelWidth
                                Rectangle {
                                    Layout.preferredWidth: ScreenTools.defaultFontPixelWidth
                                    Layout.preferredHeight: ScreenTools.defaultFontPixelWidth
                                    radius: height / 2
                                    color: messageCard.indicatorColor
                                }
                                QGCLabel {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    font.bold: true
                                    text: messageCard.modelData.title
                                }
                                QGCButton {
                                    text: qsTr("关闭")
                                    onClicked: if (root._mcp) root._mcp.dismissMessage(messageCard.modelData.id)
                                }
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                text: messageCard.modelData.timeText
                                color: qgcPal.textSecondary
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                            QGCLabel {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: messageCard.modelData.message
                            }
                        }
                    }
                }
            }
        }
    }
}
