import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Item {
    required property var editorMap
    required property var planMasterController

    signal editingLayerChangeRequested(int layer)

    id: root

    objectName: "planView_rightPanel"

    /// Width of the open/close button which hangs off the left edge of the panel
    readonly property real toggleWidth: panelOpenCloseButton.width
    property bool floatingChrome: false
    property real edgeInset: 0
    property real parentWidth: parent ? parent.width : 1200
    property real parentHeight: parent ? parent.height : 800
    property real defaultWidth: ScreenTools.defaultFontPixelWidth * 36
    property real defaultTop: 0
    property real safeLeft: 0
    property real safeTop: 0
    property real safeBottom: 0

    property bool expanded: true
    property bool pinned: true
    property real customWidth: -1
    property real customHeight: -1
    property real floatX: -1
    property real floatY: -1
    property bool _dragging: false
    property bool _resizing: false

    property real _toolsMargin: ScreenTools.defaultFontPixelWidth * 0.75
    readonly property real _handleSize: 9

    readonly property real _minWidth: Math.min(Math.max(300, ScreenTools.defaultFontPixelWidth * 30),
                                               Math.max(220, parentWidth - safeLeft - edgeInset))
    readonly property real _maxWidth: Math.max(_minWidth, Math.min(parentWidth * 0.68, parentWidth - safeLeft - edgeInset))
    readonly property real _minHeight: Math.min(Math.max(320, ScreenTools.defaultFontPixelHeight * 20),
                                                Math.max(220, parentHeight - safeTop - safeBottom))
    readonly property real _maxHeight: Math.max(_minHeight, parentHeight - safeTop - safeBottom)
    readonly property real _defaultHeight: Math.max(_minHeight, Math.min(_maxHeight, parentHeight - defaultTop - safeBottom))

    width: floatingChrome
           ? (customWidth > 0 ? Math.max(_minWidth, Math.min(_maxWidth, customWidth))
                              : Math.max(_minWidth, Math.min(_maxWidth, defaultWidth)))
           : defaultWidth
    height: floatingChrome
            ? (customHeight > 0 ? Math.max(_minHeight, Math.min(_maxHeight, customHeight))
                                : _defaultHeight)
            : parentHeight
    x: !expanded
       ? parentWidth - edgeInset
       : (pinned || !floatingChrome
          ? parentWidth - width - edgeInset
          : Math.max(safeLeft, Math.min(parentWidth - width - edgeInset, floatX >= 0 ? floatX : parentWidth - width - edgeInset)))
    y: !floatingChrome
       ? 0
       : (pinned
          ? defaultTop
          : Math.max(safeTop, Math.min(parentHeight - height - safeBottom, floatY >= 0 ? floatY : defaultTop)))

    Behavior on x {
        enabled: !root._dragging && !root._resizing
        NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
    }
    Behavior on y {
        enabled: !root._dragging && !root._resizing
        NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
    }
    Behavior on width {
        enabled: !root._dragging && !root._resizing
        NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
    }
    Behavior on height {
        enabled: !root._dragging && !root._resizing
        NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
    }

    function _openPanel() {
        expanded = true
    }

    function _closePanel() {
        expanded = false
    }

    function resetDock() {
        pinned = true
        customWidth = -1
        customHeight = -1
        floatX = -1
        floatY = -1
    }

    function togglePin() {
        if (pinned) {
            floatX = x
            floatY = y
            pinned = false
        } else {
            pinned = true
        }
    }

    QGCPalette { id: qgcPal }

    // Open/Close panel tab (when collapsed)
    Item {
        id:                     panelOpenCloseButton
        objectName:             "planView_rightPanelToggle"
        anchors.right:          parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: parent.height / 2 - height / 2 - _toolsMargin
        width:                  toggleButtonRect.width - toggleButtonRect.radius * 2
        height:                 toggleButtonRect.height
        clip:                   true

        property bool _expanded: root.expanded
        visible: !root.floatingChrome || !root.expanded

        Rectangle {
            id:             toggleButtonRect
            width:          ScreenTools.defaultFontPixelHeight * 2.3
            height:         width
            radius:         ScreenTools.defaultBorderRadius
            color:          qgcPal.windowPanel
            border.width:   1
            border.color:   qgcPal.borderSubtle

            QGCLabel {
                id:                 toggleButtonLabel
                anchors.centerIn:   parent
                anchors.horizontalCenterOffset: -toggleButtonRect.radius
                text:               panelOpenCloseButton._expanded ? ">" : "<"
                color:              qgcPal.textPrimary
                font.bold:          true
            }
        }

        QGCMouseArea {
            anchors.fill: parent
            onClicked: {
                if (panelOpenCloseButton._expanded) {
                    root._closePanel()
                } else {
                    root._openPanel()
                }
            }
        }
    }

    //-------------------------------------------------------
    // Right Panel Controls
    Rectangle {
        id: cardBg
        anchors.fill: parent
        visible: root.expanded && root.floatingChrome
        color: qgcPal.windowTransparent
        radius: ScreenTools.cardBorderRadius
        border.width: root._dragging || root._resizing ? 1.5 : 1
        border.color: root._dragging || root._resizing ? qgcPal.accent : qgcPal.borderSubtle

        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
    }

    Item {
        anchors.fill: parent
        visible: root.expanded

        DeadMouseArea {
            anchors.fill: parent
        }

        // Draggable header bar (drag to float, double-click to snap back & pin)
        Item {
            id: panelHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: _toolsMargin
            height: root.floatingChrome ? ScreenTools.defaultFontPixelHeight * 2.1 : 0
            visible: root.floatingChrome

            MouseArea {
                id: headerDragArea
                anchors.fill: parent
                anchors.rightMargin: headerButtons.width + 8
                hoverEnabled: true
                preventStealing: true
                cursorShape: root._dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                property real _pressGX: 0
                property real _pressGY: 0
                property real _startX: 0
                property real _startY: 0
                property bool _moved: false

                onPressed: (mouse) => {
                    const pt = mapToItem(root.parent, mouse.x, mouse.y)
                    _pressGX = pt.x
                    _pressGY = pt.y
                    _startX = root.x
                    _startY = root.y
                    _moved = false
                }
                onPositionChanged: (mouse) => {
                    if (!pressed) return
                    const pt = mapToItem(root.parent, mouse.x, mouse.y)
                    const dx = pt.x - _pressGX
                    const dy = pt.y - _pressGY
                    if (!_moved && (Math.abs(dx) > 6 || Math.abs(dy) > 6)) {
                        _moved = true
                        root._dragging = true
                        if (root.pinned) {
                            root.floatX = _startX
                            root.floatY = _startY
                            root.pinned = false
                        }
                    }
                    if (_moved) {
                        root.floatX = Math.max(root.safeLeft, Math.min(root.parentWidth - root.width - root.edgeInset, _startX + dx))
                        root.floatY = Math.max(root.safeTop, Math.min(root.parentHeight - root.height - root.safeBottom, _startY + dy))
                    }
                }
                onReleased: {
                    root._dragging = false
                    _moved = false
                }
                onCanceled: {
                    root._dragging = false
                    _moved = false
                }
                onDoubleClicked: root.resetDock()
            }

            RowLayout {
                anchors.fill: parent
                spacing: ScreenTools.defaultFontPixelWidth * 0.6

                // Subtle drag grip icon (6 dots)
                Canvas {
                    Layout.preferredWidth: 10
                    Layout.preferredHeight: 16
                    opacity: headerDragArea.containsMouse || root._dragging ? 0.95 : 0.45
                    property color dotColor: root._dragging ? qgcPal.accent : qgcPal.textSecondary
                    onDotColorChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.fillStyle = dotColor
                        const cols = [2.5, 7.5]
                        const rows = [3, 8, 13]
                        for (let r = 0; r < rows.length; r++) {
                            for (let c = 0; c < cols.length; c++) {
                                ctx.beginPath()
                                ctx.arc(cols[c], rows[r], 1.35, 0, Math.PI * 2)
                                ctx.fill()
                            }
                        }
                    }
                }

                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("Route Editor")
                    font.bold: true
                    font.pointSize: ScreenTools.defaultFontPointSize * 1.05
                    elide: Text.ElideRight
                }

                RowLayout {
                    id: headerButtons
                    spacing: ScreenTools.defaultFontPixelWidth * 0.4

                    // Pin / Unpin button
                    Rectangle {
                        id: pinBtn
                        objectName: "planView_pinEditor"
                        Layout.preferredWidth: ScreenTools.defaultFontPixelHeight * 1.95
                        Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.95
                        radius: ScreenTools.defaultBorderRadius
                        color: root.pinned ? qgcPal.accentSubtle : (pinMouse.containsMouse ? qgcPal.windowCard : "transparent")
                        border.width: 1
                        border.color: root.pinned ? qgcPal.accent : (pinMouse.containsMouse ? qgcPal.borderSubtle : "transparent")

                        Canvas {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            property bool isPinned: root.pinned
                            property color ink: root.pinned ? qgcPal.accent : (pinMouse.containsMouse ? qgcPal.textPrimary : qgcPal.textSecondary)
                            onIsPinnedChanged: requestPaint()
                            onInkChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = ink
                                ctx.fillStyle = ink
                                ctx.lineWidth = 1.5
                                ctx.lineCap = "round"
                                ctx.lineJoin = "round"
                                ctx.save()
                                ctx.translate(width / 2, height / 2)
                                if (!isPinned) ctx.rotate(0.55)
                                // Pin head
                                ctx.beginPath()
                                ctx.moveTo(-3.2, -5.0)
                                ctx.lineTo(3.2, -5.0)
                                ctx.lineTo(2.4, -1.0)
                                ctx.lineTo(4.2, 1.2)
                                ctx.lineTo(-4.2, 1.2)
                                ctx.lineTo(-2.4, -1.0)
                                ctx.closePath()
                                if (isPinned) ctx.fill()
                                else ctx.stroke()
                                // Needle
                                ctx.beginPath()
                                ctx.moveTo(0, 1.2)
                                ctx.lineTo(0, 5.5)
                                ctx.stroke()
                                ctx.restore()
                            }
                        }

                        MouseArea {
                            id: pinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.togglePin()
                        }

                        ToolTip {
                            id: pinTip
                            visible: pinMouse.containsMouse
                            delay: 300
                            text: root.pinned ? qsTr("已钉住右侧 · 点击改为自由浮动（拖动标题栏亦可）") : qsTr("浮动模式 · 点击钉住到右侧（双击标题栏可复位）")
                            background: Rectangle {
                                color: qgcPal.windowCard
                                border.color: qgcPal.borderSubtle
                                border.width: 1
                                radius: 6
                            }
                            contentItem: QGCLabel {
                                text: pinTip.text
                                color: qgcPal.textPrimary
                                font.pointSize: ScreenTools.smallFontPointSize
                            }
                        }
                    }

                    // Close button
                    QGCButton {
                        objectName: "planView_closeEditor"
                        small: true
                        text: "×"
                        pointSize: ScreenTools.mediumFontPointSize
                        Layout.preferredWidth: ScreenTools.defaultFontPixelHeight * 1.95
                        Layout.preferredHeight: ScreenTools.defaultFontPixelHeight * 1.95
                        onClicked: root._closePanel()
                    }
                }
            }
        }

        Rectangle {
            visible: root.floatingChrome
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: panelHeader.bottom
            anchors.topMargin: _toolsMargin * 0.35
            anchors.leftMargin: _toolsMargin
            anchors.rightMargin: _toolsMargin
            height: 1
            color: qgcPal.borderSubtle
        }

        PlanPanel {
            id:                     planPanel
            anchors.top:            root.floatingChrome ? panelHeader.bottom : parent.top
            anchors.left:           parent.left
            anchors.right:          parent.right
            anchors.bottom:         parent.bottom
            anchors.topMargin:      root.floatingChrome ? _toolsMargin * 0.9 : 0
            floatingChrome:         root.floatingChrome
            editorMap:              root.editorMap
            planMasterController:   root.planMasterController
            onEditingLayerChangeRequested: (layer) => root.editingLayerChangeRequested(layer)
        }

        // ── Resize Handles ──

        // Left edge (pinned & floating)
        Rectangle {
            visible: root.floatingChrome && (leftResize.containsMouse || leftResize.pressed)
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            width: 3
            radius: 1.5
            color: qgcPal.accent
        }
        MouseArea {
            id: leftResize
            visible: root.floatingChrome
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: _handleSize
            anchors.bottomMargin: _handleSize
            width: _handleSize
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeHorCursor
            property real _startGX: 0
            property real _startW: 0
            property real _startX: 0
            onPressed: (mouse) => {
                _startGX = mapToItem(root.parent, mouse.x, mouse.y).x
                _startW = root.width
                _startX = root.x
                root._resizing = true
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const dx = mapToItem(root.parent, mouse.x, mouse.y).x - _startGX
                const nextW = Math.max(root._minWidth, Math.min(root._maxWidth, _startW - dx))
                root.customWidth = nextW
                if (!root.pinned) {
                    root.floatX = Math.max(root.safeLeft, _startX + (_startW - nextW))
                }
            }
            onReleased: root._resizing = false
            onCanceled: root._resizing = false
        }

        // Right edge (floating)
        Rectangle {
            visible: root.floatingChrome && !root.pinned && (rightResize.containsMouse || rightResize.pressed)
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            width: 3
            radius: 1.5
            color: qgcPal.accent
        }
        MouseArea {
            id: rightResize
            visible: root.floatingChrome && !root.pinned
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: _handleSize
            anchors.bottomMargin: _handleSize
            width: _handleSize
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeHorCursor
            property real _startGX: 0
            property real _startW: 0
            onPressed: (mouse) => {
                _startGX = mapToItem(root.parent, mouse.x, mouse.y).x
                _startW = root.width
                root._resizing = true
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const dx = mapToItem(root.parent, mouse.x, mouse.y).x - _startGX
                root.customWidth = Math.max(root._minWidth, Math.min(root._maxWidth, Math.min(_startW + dx, root.parentWidth - root.edgeInset - root.x)))
            }
            onReleased: root._resizing = false
            onCanceled: root._resizing = false
        }

        // Bottom edge (pinned & floating)
        Rectangle {
            visible: root.floatingChrome && (bottomResize.containsMouse || bottomResize.pressed)
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 3
            radius: 1.5
            color: qgcPal.accent
        }
        MouseArea {
            id: bottomResize
            visible: root.floatingChrome
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: _handleSize
            anchors.rightMargin: _handleSize
            height: _handleSize
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeVerCursor
            property real _startGY: 0
            property real _startH: 0
            onPressed: (mouse) => {
                _startGY = mapToItem(root.parent, mouse.x, mouse.y).y
                _startH = root.height
                root._resizing = true
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const dy = mapToItem(root.parent, mouse.x, mouse.y).y - _startGY
                const maxHHere = Math.min(root._maxHeight, root.parentHeight - root.safeBottom - root.y)
                root.customHeight = Math.max(root._minHeight, Math.min(maxHHere, _startH + dy))
            }
            onReleased: root._resizing = false
            onCanceled: root._resizing = false
        }

        // Bottom-left corner grip
        Canvas {
            visible: root.floatingChrome
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 5
            anchors.bottomMargin: 5
            width: 11
            height: 11
            opacity: blResize.containsMouse || blResize.pressed ? 0.95 : 0.45
            property color ink: blResize.containsMouse || blResize.pressed ? qgcPal.accent : qgcPal.textSecondary
            onInkChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = ink
                ctx.lineWidth = 1.4
                ctx.lineCap = "round"
                ctx.beginPath()
                ctx.moveTo(1, 3); ctx.lineTo(8, 10)
                ctx.moveTo(1, 7); ctx.lineTo(4, 10)
                ctx.stroke()
            }
        }
        MouseArea {
            id: blResize
            visible: root.floatingChrome
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: 16
            height: 16
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeBDiagCursor
            property real _startGX: 0
            property real _startGY: 0
            property real _startW: 0
            property real _startH: 0
            property real _startX: 0
            onPressed: (mouse) => {
                const pt = mapToItem(root.parent, mouse.x, mouse.y)
                _startGX = pt.x
                _startGY = pt.y
                _startW = root.width
                _startH = root.height
                _startX = root.x
                root._resizing = true
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const pt = mapToItem(root.parent, mouse.x, mouse.y)
                const dx = pt.x - _startGX
                const dy = pt.y - _startGY
                const maxWHere = !root.pinned ? Math.min(root._maxWidth, _startX + _startW - root.safeLeft) : root._maxWidth
                const nextW = Math.max(root._minWidth, Math.min(maxWHere, _startW - dx))
                const maxHHere = Math.min(root._maxHeight, root.parentHeight - root.safeBottom - root.y)
                root.customWidth = nextW
                root.customHeight = Math.max(root._minHeight, Math.min(maxHHere, _startH + dy))
                if (!root.pinned) {
                    root.floatX = Math.max(root.safeLeft, _startX + (_startW - nextW))
                }
            }
            onReleased: root._resizing = false
            onCanceled: root._resizing = false
        }

        // Bottom-right corner grip (floating)
        MouseArea {
            id: brResize
            visible: root.floatingChrome && !root.pinned
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 16
            height: 16
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor
            property real _startGX: 0
            property real _startGY: 0
            property real _startW: 0
            property real _startH: 0
            onPressed: (mouse) => {
                const pt = mapToItem(root.parent, mouse.x, mouse.y)
                _startGX = pt.x
                _startGY = pt.y
                _startW = root.width
                _startH = root.height
                root._resizing = true
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const pt = mapToItem(root.parent, mouse.x, mouse.y)
                const dx = pt.x - _startGX
                const dy = pt.y - _startGY
                const maxWHere = Math.min(root._maxWidth, root.parentWidth - root.edgeInset - root.x)
                const maxHHere = Math.min(root._maxHeight, root.parentHeight - root.safeBottom - root.y)
                root.customWidth = Math.max(root._minWidth, Math.min(maxWHere, _startW + dx))
                root.customHeight = Math.max(root._minHeight, Math.min(maxHHere, _startH + dy))
            }
            onReleased: root._resizing = false
            onCanceled: root._resizing = false
        }
    }

    function selectMissionTab() {
        _openPanel()
        planPanel.selectTab("mission")
    }

    function selectPlanTab() {
        _openPanel()
        planPanel.selectTab("plan")
    }

    /// Called when the user picks a mission item on the map
    function showItemInspector() {
        _openPanel()
        planPanel.showItemInspector()
    }

    function showBreachReturnPoint() {
        _openPanel()
        planPanel.showBreachReturnPoint()
    }

    function showFenceInspector() {
        _openPanel()
        planPanel.showFenceInspector()
    }
}
