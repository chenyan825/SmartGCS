import QtQuick
import QtQuick.Window

import QGroundControl
import QGroundControl.Controls

// 自定义飞行界面叠加层：加载 AI MCP 实时回应与操作确认浮层
Item {
    id: _root

    property var occluders              // FlyViewOccluders: where the upstream widgets are, use these to position your controls
    property var customOccluders: [
        mcpOverlayLoader.visible && mcpOverlayLoader.item
            ? Qt.rect(mcpOverlayLoader.x, mcpOverlayLoader.y, mcpOverlayLoader.width, mcpOverlayLoader.height)
            : Qt.rect(0, 0, 0, 0)
    ]
    property var mapControl             // Add GeoMap items through QGCCorePlugin::customGeoMapItems

    readonly property real _toolsMargin: ScreenTools.defaultFontPixelWidth * 0.75

    // AI MCP 实时回应与操作确认浮层（右上角）
    Loader {
        id: mcpOverlayLoader
        anchors.top: parent.top
        anchors.topMargin: _root._toolsMargin
        anchors.right: parent.right
        anchors.rightMargin: _root._toolsMargin
        z: 85
        source: "qrc:/Custom/qml/QGroundControl/Controls/McpAssistantOverlay.qml"
        onLoaded: {
            if (item) {
                item.maxPanelHeight = Qt.binding(function() { return _root.height * 0.65 })
                item.maxPanelWidth = Qt.binding(function() {
                    return Math.min(_root.width - _root._toolsMargin * 2,
                                    Math.max(_root.width * 0.32, ScreenTools.defaultFontPixelWidth * 32),
                                    ScreenTools.defaultFontPixelWidth * 48)
                })
            }
        }
    }
}
