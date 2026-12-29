import QtQuick
import QtQuick.Controls

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id:     _root
    color:  "transparent"
    z:      QGroundControl.zOrderTopMost

    readonly property real  _defaultTextHeight:     ScreenTools.defaultFontPixelHeight
    readonly property real  _defaultTextWidth:      ScreenTools.defaultFontPixelWidth
    readonly property real  _horizontalMargin:      _defaultTextWidth / 2
    readonly property real  _verticalMargin:        _defaultTextHeight / 2

    property var  _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle
    property var  _currentPage:   null
    property var  _currentItem:   null
    // Destroy the in-panel page item while panelContainer is still alive, before the
    // loader clears the source and tears down this component.
    Component.onDestruction: mainWindow.destroyInPanelAnalyzePage()

    function _loadPage(source) {
        // Clear reference before calling mainWindow.createAnalyzePage (which destroys the old item).
        _currentItem = null
        if (source !== "") {
            // mainWindow creates and owns the item (QObject parent = mainWindow) so it
            // survives AnalyzeView being unloaded in the popped-out case.
            // anchors.fill: parent in AnalyzePage.qml automatically fills panelContainer.
            _currentItem = mainWindow.createAnalyzePage(source)
            if (_currentItem) {
                _currentItem.parent = panelContainer
                if (!ScreenTools.reducedMotion) {
                    _currentItem.opacity = 0
                    analyzePageFade.target = _currentItem
                    analyzePageFade.restart()
                }
            }
        } else {
            mainWindow.destroyInPanelAnalyzePage()
        }
    }

    NumberAnimation {
        id:          analyzePageFade
        property:    "opacity"
        from:        0
        to:          1
        duration:    ScreenTools.motionDurationFast
        easing.type: ScreenTools.motionEasingEnter
    }

    function _updatePanelSource() {
        if (_currentPage) {
            if (_currentPage.requiresVehicle && !_activeVehicle) {
                _loadPage("")
            } else {
                _loadPage(_currentPage.url)
            }
        }
    }

    on_ActiveVehicleChanged: {
        if (_currentPage && _currentPage.requiresVehicle) {
            _loadPage("")
            if (_activeVehicle) {
                Qt.callLater(_updatePanelSource)
            }
        }
    }

    // This need to block click event leakage to underlying map.
    DeadMouseArea {
        anchors.fill: parent
    }

    Rectangle {
        id:                   buttonRailCard
        anchors.topMargin:    _verticalMargin
        anchors.bottomMargin: _verticalMargin
        anchors.leftMargin:   _horizontalMargin
        anchors.top:          parent.top
        anchors.bottom:       parent.bottom
        anchors.left:         parent.left
        width:                buttonColumn._maxButtonWidth + _horizontalMargin * 2
        radius:               ScreenTools.cardBorderRadius
        color:                qgcPal.windowPanel
        border.width:         1
        border.color:         qgcPal.borderSubtle

        QGCFlickable {
            id:                 buttonScroll
            anchors.fill:       parent
            anchors.margins:    _horizontalMargin
            contentHeight:      buttonColumn.height
            flickableDirection: Flickable.VerticalFlick
            clip:               true

            Column {
                id:         buttonColumn
                width:      _maxButtonWidth
                spacing:    _defaultTextHeight / 2

                property real _maxButtonWidth: {
                    var maxW = 0
                    for (var i = 0; i < buttonRepeater.count; i++) {
                        var item = buttonRepeater.itemAt(i)
                        if (item) maxW = Math.max(maxW, item.implicitWidth)
                    }
                    return maxW
                }

                Repeater {
                    id:     buttonRepeater
                    model:  QGroundControl.corePlugin ? QGroundControl.corePlugin.analyzePages : []

                    Component.onCompleted: {
                        if (count > 0) {
                            _currentPage = QGroundControl.corePlugin.analyzePages[0]
                            panelContainer.title = _currentPage.title
                            _updatePanelSource()
                        }
                    }

                    SubMenuButton {
                        objectName:         "analyzeButton_" + modelData.title
                        imageResource:      modelData.icon
                        text:               modelData.title
                        width:              buttonColumn._maxButtonWidth
                        checked:            _currentPage === modelData

                        onClicked: {
                            if (!mainWindow.allowViewSwitch()) {
                                return
                            }
                            _currentPage        = modelData
                            panelContainer.title = modelData.title
                            _updatePanelSource()
                        }
                    }
                }
            }
        }
    }

    Item {
        id:                     panelContainer
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.leftMargin:     _horizontalMargin * 2
        anchors.rightMargin:    _horizontalMargin
        anchors.left:           buttonRailCard.right
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom

        property string title

        Connections {
            target: _currentItem

            function onPopout() {
                var existingItem = _currentItem
                var pageTitle = panelContainer.title
                var pageSource = _currentPage.url
                var requiresVehicle = _currentPage ? _currentPage.requiresVehicle : false
                // Clear references before handing item to the popup window.
                _currentItem = null
                // Tell mainWindow this item has moved to a popup so it is not destroyed
                // when AnalyzeView is torn down.
                mainWindow.analyzePageMovedToPopup()
                existingItem.visible = false
                // Hand the existing item to the popout window.
                mainWindow.createWindowedAnalyzePage(pageTitle, pageSource, requiresVehicle, existingItem)
                // Create a fresh in-panel instance.
                _loadPage(pageSource)
            }
        }
    }

    Rectangle {
        anchors.centerIn:   panelContainer
        visible:            _currentPage && _currentPage.requiresVehicle && !_activeVehicle
        width:              Math.min(panelContainer.width - _defaultTextWidth * 4, _defaultTextWidth * 42)
        implicitHeight:     emptyVehicleCol.implicitHeight + _defaultTextHeight * 2.5
        radius:             ScreenTools.cardBorderRadius
        color:              qgcPal.windowCard
        border.width:       1
        border.color:       qgcPal.borderSubtle

        ColumnLayout {
            id: emptyVehicleCol
            anchors.centerIn: parent
            width: parent.width - _defaultTextWidth * 4
            spacing: _defaultTextHeight * 0.8

            QGCLabel {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                font.pointSize: ScreenTools.mediumFontPointSize
                font.bold: true
                text: qsTr("Requires a connected vehicle")
            }

            QGCLabel {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: qgcPal.textSecondary
                text: qsTr("连接飞行器后即可查看实时分析数据，或先前往通信链路设置检查连接。")
            }

            QGCButton {
                Layout.alignment: Qt.AlignHCenter
                primary: true
                text: qsTr("打开通信链路设置")
                onClicked: {
                    if (mainWindow.allowViewSwitch()) {
                        mainWindow.showSettingsTool("Comm Links")
                    }
                }
            }
        }
    }
}
