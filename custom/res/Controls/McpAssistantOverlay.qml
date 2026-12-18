import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Item {
    id: root

    readonly property var _mcp: typeof mcpBridge !== "undefined" ? mcpBridge : null
    readonly property var _approvals: _mcp ? _mcp.pendingApprovals : []
    readonly property var _messages: _mcp ? _mcp.messages : []
    readonly property bool hasContent: _approvals.length > 0 || _messages.length > 0

    property bool expanded: true
    property real maxPanelWidth: 400

    visible: _mcp !== null && hasContent
    implicitWidth: expanded ? maxPanelWidth : collapsedPill.implicitWidth
    implicitHeight: expanded ? panel.height : collapsedPill.implicitHeight

    // Compact collapsed floating pill
    Rectangle {
        id: collapsedPill
        visible: !root.expanded
        anchors.right: parent.right
        implicitWidth: pillRow.implicitWidth + 24
        implicitHeight: 34
        radius: 17
        color: "#E8161C26"
        border.color: _approvals.length > 0 ? "#F59E0B" : "#3B82F6"
        border.width: 2

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: _approvals.length > 0 ? "#F59E0B" : "#3B82F6"
            }
            Text {
                color: "#E6EDF3"
                font.pixelSize: 12
                font.bold: true
                text: _approvals.length > 0
                      ? qsTr("AI 助手 · %1 项待确认").arg(_approvals.length)
                      : qsTr("AI 助手 · %1 条回应").arg(_messages.length)
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = true
        }
    }

    // Expanded modern dark glass HUD card
    Rectangle {
        id: panel
        visible: root.expanded
        width: root.implicitWidth
        height: contentCol.implicitHeight + 22
        radius: 11
        color: "#EB151B24"
        border.color: _approvals.length > 0 ? "#D97706" : "#2F3B4E"
        border.width: 1

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 8

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: _approvals.length > 0 ? "#F59E0B" : "#3B82F6"
                }

                Text {
                    Layout.fillWidth: true
                    color: "#E6EDF3"
                    font.pixelSize: 13
                    font.bold: true
                    text: _approvals.length > 0
                          ? qsTr("AI 助手 · %1 项待飞手确认").arg(_approvals.length)
                          : qsTr("AI 助手回应 (%1)").arg(_messages.length)
                }

                Rectangle {
                    visible: _messages.length > 0 && _approvals.length === 0
                    implicitWidth: clrLbl.implicitWidth + 14
                    implicitHeight: 24
                    radius: 5
                    color: clrMouse.containsMouse ? "#2B3445" : "#1F2633"
                    border.color: "#323E52"
                    Text {
                        id: clrLbl
                        anchors.centerIn: parent
                        text: qsTr("清空")
                        color: "#9CA3AF"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: clrMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (_mcp) _mcp.clearMessages()
                    }
                }

                Rectangle {
                    implicitWidth: minLbl.implicitWidth + 14
                    implicitHeight: 24
                    radius: 5
                    color: minMouse.containsMouse ? "#2B3445" : "#1F2633"
                    border.color: "#323E52"
                    Text {
                        id: minLbl
                        anchors.centerIn: parent
                        text: qsTr("收起")
                        color: "#CBD5E1"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: minMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.expanded = false
                    }
                }
            }

            // Pending approvals (high contrast amber accent)
            Repeater {
                model: _approvals
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    radius: 8
                    color: "#221C14"
                    border.color: "#B45309"
                    border.width: 1
                    implicitHeight: appRow.implicitHeight + 16

                    RowLayout {
                        id: appRow
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            Layout.fillHeight: true
                            width: 3
                            radius: 2
                            color: "#F59E0B"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font.bold: true
                                font.pixelSize: 13
                                color: "#FCD34D"
                                text: modelData.title
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font.pixelSize: 12
                                color: "#E5E7EB"
                                text: modelData.description
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignRight
                                spacing: 8

                                Rectangle {
                                    implicitWidth: rejLbl.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 6
                                    opacity: modelData.status === "pending" ? 1.0 : 0.45
                                    color: rejMouse.containsMouse ? "#3B1D21" : "#261A1D"
                                    border.color: "#EF4444"
                                    border.width: 1
                                    Text {
                                        id: rejLbl
                                        anchors.centerIn: parent
                                        text: qsTr("拒绝")
                                        color: "#FCA5A5"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    MouseArea {
                                        id: rejMouse
                                        anchors.fill: parent
                                        enabled: modelData.status === "pending"
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (_mcp) _mcp.rejectAction(modelData.id)
                                    }
                                }

                                Rectangle {
                                    implicitWidth: okLbl.implicitWidth + 22
                                    implicitHeight: 28
                                    radius: 6
                                    opacity: modelData.status === "pending" ? 1.0 : 0.6
                                    color: okMouse.containsMouse ? "#15803D" : "#16A34A"
                                    border.color: "#4ADE80"
                                    border.width: 1
                                    Text {
                                        id: okLbl
                                        anchors.centerIn: parent
                                        text: modelData.status === "executing" ? qsTr("执行中...") : qsTr("同意执行")
                                        color: "white"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    MouseArea {
                                        id: okMouse
                                        anchors.fill: parent
                                        enabled: modelData.status === "pending"
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (_mcp) _mcp.approveAction(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Recent AI diagnostic messages
            Repeater {
                model: _messages.slice(0, 3)
                delegate: Rectangle {
                    required property var modelData
                    readonly property color accentCol: modelData.level === "critical"
                                                       ? "#EF4444"
                                                       : (modelData.level === "warning" ? "#F59E0B" : "#3B82F6")
                    Layout.fillWidth: true
                    radius: 8
                    color: "#1B2230"
                    border.color: "#2B3648"
                    border.width: 1
                    implicitHeight: msgRow.implicitHeight + 14

                    RowLayout {
                        id: msgRow
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 9

                        Rectangle {
                            Layout.fillHeight: true
                            width: 3
                            radius: 2
                            color: accentCol
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    font.bold: true
                                    font.pixelSize: 12
                                    color: "#E6EDF3"
                                    elide: Text.ElideRight
                                    text: qsTr("%1  ·  %2").arg(modelData.title).arg(modelData.timeText)
                                }
                                Text {
                                    text: "✕"
                                    color: dismissMouse.containsMouse ? "#E6EDF3" : "#6B7280"
                                    font.pixelSize: 12
                                    MouseArea {
                                        id: dismissMouse
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (_mcp) _mcp.dismissMessage(modelData.id)
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font.pixelSize: 12
                                color: "#C9D1D9"
                                text: modelData.message
                            }
                        }
                    }
                }
            }
        }
    }
}
