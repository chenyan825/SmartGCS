import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtCore

import QGroundControl
import QGroundControl.Controls

Item {
    property Window window
    property bool suspendSaving: false

    property bool _enabled: !suspendSaving && !ScreenTools.isMobile && !ScreenTools.isFakeMobile &&
                            QGroundControl.corePlugin.options.enableSaveMainWindowPosition

    Settings {
        id:         s
        category:   "MainWindowState"

        property int x
        property int y
        property int width
        property int height
        property int visibility
    }

    function _availWidth() {
        return Screen.desktopAvailableWidth > 0 ? Screen.desktopAvailableWidth : Screen.width
    }

    function _availHeight() {
        return Screen.desktopAvailableHeight > 0 ? Screen.desktopAvailableHeight : Screen.height
    }

    function _setDefaultDesktopWindowSize() {
        var availW = _availWidth()
        var availH = _availHeight()
        window.visibility = ApplicationWindow.Windowed
        window.width = Math.min(1360, Math.round(availW * 0.88))
        window.height = Math.min(820, Math.round(availH * 0.88))
        window.x = Screen.virtualX + Math.max(0, Math.round((availW - window.width) / 2))
        window.y = Screen.virtualY + Math.max(32, Math.round((availH - window.height) / 2))
    }

    Component.onCompleted: {
        if (ScreenTools.isFakeMobile) {
            window.width = ScreenTools.screenWidth
            window.height = ScreenTools.screenHeight
        } else if (ScreenTools.isMobile) {
            window.showFullScreen()
        } else if (QGroundControl.corePlugin.options.enableSaveMainWindowPosition) {
            var availW = _availWidth()
            var availH = _availHeight()
            // Keep minimum size strictly inside the available desktop area so Windows Aero Snap
            // and 125%/150% DPI scaling never clip maximized content past the screen edges.
            window.minimumWidth = Math.min(Math.max(640, ScreenTools.defaultFontPixelWidth * 80), availW)
            window.minimumHeight = Math.min(Math.max(420, ScreenTools.defaultFontPixelWidth * 44), availH)

            var savedBadBounds = (!s.width || !s.height
                                  || s.x < (Screen.virtualX - 20)
                                  || s.y < (Screen.virtualY + 8)
                                  || s.width > availW
                                  || s.height > availH
                                  || s.visibility === ApplicationWindow.FullScreen)
            if (savedBadBounds) {
                _setDefaultDesktopWindowSize()
            } else {
                var safeW = Math.min(s.width, availW)
                var safeH = Math.min(s.height, availH)
                window.x = Math.max(Screen.virtualX, Math.min(Screen.virtualX + availW - safeW, s.x))
                window.y = Math.max(Screen.virtualY + 8, Math.min(Screen.virtualY + availH - safeH, s.y))
                window.width = safeW
                window.height = safeH
                if (s.visibility === ApplicationWindow.Maximized) {
                    Qt.callLater(function() { window.showMaximized() })
                } else {
                    window.visibility = ApplicationWindow.Windowed
                }
            }
        } else {
            _setDefaultDesktopWindowSize()
        }
    }

    Connections {
        target:                         window
        function onXChanged()           { if (_enabled) saveSettingsTimer.restart() }
        function onYChanged()           { if (_enabled) saveSettingsTimer.restart() }
        function onWidthChanged()       { if (_enabled) saveSettingsTimer.restart() }
        function onHeightChanged()      { if (_enabled) saveSettingsTimer.restart() }
        function onVisibilityChanged()  { if (_enabled) saveSettingsTimer.restart() }
    }

    Timer {
        id:             saveSettingsTimer
        interval:       500
        repeat:         false
        onTriggered:    saveSettings()
    }

    function saveSettings() {
        if (!_enabled) {
            return
        }
        // Never persist off-screen headless coordinates into user settings.
        if (window.x < -1000 || window.y < -1000) {
            return
        }
        var availW = _availWidth()
        var availH = _availHeight()
        switch (window.visibility) {
        case ApplicationWindow.Windowed:
            if (window.width > 0 && window.height > 0 && window.width <= availW && window.height <= availH) {
                s.x = window.x
                s.y = window.y
                s.width = window.width
                s.height = window.height
            }
            s.visibility = window.visibility
            break
        case ApplicationWindow.FullScreen:
        case ApplicationWindow.Maximized:
            s.visibility = window.visibility
            break
        }
    }
}
