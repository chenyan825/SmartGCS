import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls
import QGroundControl.FlyView
import QGroundControl.FlightMap
import QGroundControl.PlanView
import QGroundControl.Toolbar

/// @brief Native QML top level window
/// All properties defined here are visible to all QML pages.
ApplicationWindow {
    id:         mainWindow
    visible:    true
    // The special casing for android prevents white bars from showing up on the edges of the screen with newer android versions
    flags:      ScreenTools.isAndroid
                ? (Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint)
                : (Qt.Window | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint)

    // Qt 6.9+ auto-sets ApplicationWindow padding to the display safe-area insets on mobile,
    // which insets our full-bleed content and leaves a blank strip along the screen edge.
    // QGC draws edge-to-edge and manages its own insets, so zero the padding.
    topPadding:    0
    bottomPadding: 0
    leftPadding:   0
    rightPadding:  0

    Component.onCompleted: {
        // Start the sequence of first run prompt(s)
        firstRunPromptManager.nextPrompt()
    }

    /// Saves main window position and size and re-opens it in the same position and size next time
    MainWindowSavedState {
        window: mainWindow
        suspendSaving: mainWindow._configurationPreviousVisibility !== -1
    }

    QtObject {
        id: firstRunPromptManager

        property var currentDialog:     null
        property var rgPromptIds:       QGroundControl.corePlugin.firstRunPromptsToShow()
        property int nextPromptIdIndex: 0

        function clearNextPromptSignal() {
            if (currentDialog) {
                currentDialog.closed.disconnect(nextPrompt)
            }
        }

        function nextPrompt() {
            if (nextPromptIdIndex < rgPromptIds.length) {
                var component = Qt.createComponent(QGroundControl.corePlugin.firstRunPromptResource(rgPromptIds[nextPromptIdIndex]));
                currentDialog = component.createObject(mainWindow)
                currentDialog.closed.connect(nextPrompt)
                currentDialog.open()
                nextPromptIdIndex++
            } else {
                currentDialog = null
            }
        }
    }

    readonly property real      _topBottomMargins:          ScreenTools.defaultFontPixelHeight * 0.5
    readonly property real      flyNavigationWidth:         navigationRail.visible ? navigationRail.width : 0
    readonly property real      flyRightOverlayInset:       Math.max(aiSideDock.width, aiEdgeToggle.visible ? aiEdgeToggle.width : 0)

    //-------------------------------------------------------------------------
    //-- Global Scope Variables

    QtObject {
        id: globals

        readonly property var       activeVehicle:                  QGroundControl.multiVehicleManager.activeVehicle
        readonly property real      defaultTextHeight:              ScreenTools.defaultFontPixelHeight
        readonly property real      defaultTextWidth:               ScreenTools.defaultFontPixelWidth
        readonly property var       planMasterControllerFlyView:    flyView.planController
        readonly property var       guidedControllerFlyView:        flyView.guidedController

        // Number of QGCTextField's with validation errors. Used to prevent closing panels with validation errors.
        property int                validationErrorCount:           0

        // Set to a non-empty string to block navigation with a custom reason (e.g. during calibration)
        property string             navigationBlockedReason:        ""

        // Property to manage RemoteID quick access to settings page
        property bool               commingFromRIDIndicator:        false
    }

    /// Default color palette used throughout the UI
    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    //-------------------------------------------------------------------------
    //-- Actions

    signal armVehicleRequest
    signal forceArmVehicleRequest
    signal disarmVehicleRequest
    signal vtolTransitionToFwdFlightRequest
    signal vtolTransitionToMRFlightRequest

    //-------------------------------------------------------------------------
    //-- Global Scope Functions

    // This function is used to prevent view switching if there are validation errors
    function allowViewSwitch(previousValidationErrorCount = 0, showErrorOnDisallow = true) {
        // Check for explicit navigation block (e.g. calibration in progress)
        if (globals.navigationBlockedReason !== "") {
            if (showErrorOnDisallow) {
                validationErrorToast.text = globals.navigationBlockedReason
                if (validationErrorToast.visible) {
                    validationErrorToast.close()
                }
                validationErrorToast.open()
            }
            return false
        }
        // Run validation on active focus control to ensure it is valid before switching views
        if (mainWindow.activeFocusControl instanceof FactTextField) {
            mainWindow.activeFocusControl._onEditingFinished()
        }
        var allowed = globals.validationErrorCount <= previousValidationErrorCount
        if (!allowed && showErrorOnDisallow) {
            validationErrorToast.text = qsTr("Please correct the invalid value before continuing")
            if (validationErrorToast.visible) {
                validationErrorToast.close()
            }
            validationErrorToast.open()
        }
        return allowed
    }

    function showPlanView() {
        flyView.visible = false
        planView.visible = true
        toolDrawer.visible = false
        if (aiSideDock._choreo) aiSideDock._choreo.recordCurrentView("plan")
    }

    function showFlyView() {
        flyView.visible = true
        planView.visible = false
        toolDrawer.visible = false
        if (aiSideDock._choreo) aiSideDock._choreo.recordCurrentView("fly")
    }

    function showTool(toolTitle, toolSource, toolIcon) {
        toolDrawer.backIcon     = flyView.visible ? "/qmlimages/PaperPlane.svg" : "/qmlimages/Plan.svg"
        toolDrawer.toolTitle    = toolTitle
        toolDrawer.toolSource   = toolSource
        toolDrawer.toolIcon     = toolIcon
        toolDrawer.visible      = true
    }

    function showAnalyzeTool() {
        showTool(qsTr("Analyze Tools"), "qrc:/qml/QGroundControl/AnalyzeView/AnalyzeView.qml", "/qmlimages/Analyze.svg")
        if (aiSideDock._choreo) aiSideDock._choreo.recordCurrentView("analyze")
    }

    function showVehicleConfig() {
        showTool(qsTr("Vehicle Configuration"), "qrc:/qml/QGroundControl/VehicleSetup/VehicleConfigView.qml", "/qmlimages/Gears.svg")
        if (aiSideDock._choreo) aiSideDock._choreo.recordCurrentView("configure")
    }

    readonly property bool configurationActive: toolDrawer.visible && toolDrawer.vehicleSetup
    readonly property bool configurationFullScreen: configurationActive && visibility === Window.FullScreen
    property int _configurationPreviousVisibility: -1

    onConfigurationActiveChanged: {
        if (!configurationActive && _configurationPreviousVisibility !== -1) {
            restoreConfigurationWindow()
        }
    }

    function restoreConfigurationWindow() {
        if (_configurationPreviousVisibility === Window.Maximized) {
            showMaximized()
        } else {
            showNormal()
        }
        _configurationPreviousVisibility = -1
    }

    function toggleConfigurationFullScreen() {
        if (configurationFullScreen) {
            restoreConfigurationWindow()
        } else if (configurationActive) {
            _configurationPreviousVisibility = visibility
            showFullScreen()
        }
    }

    Shortcut {
        sequence: "F11"
        enabled: mainWindow.configurationActive && !ScreenTools.isMobile
        onActivated: mainWindow.toggleConfigurationFullScreen()
    }

    function showVehicleConfigParametersPage() {
        showVehicleConfig()
        toolDrawerLoader.item.showParametersPanel()
    }

    function showKnownVehicleComponentConfigPage(knownVehicleComponent) {
        showVehicleConfig()
        let vehicleComponent = globals.activeVehicle.autopilotPlugin.findKnownVehicleComponent(knownVehicleComponent)
        if (vehicleComponent) {
            toolDrawerLoader.item.showVehicleComponentPanel(vehicleComponent)
        }
    }

    function showSettingsTool(settingsPage = "") {
        showTool(qsTr("Application Settings"), "qrc:/qml/QGroundControl/Controls/AppSettings.qml", "/qmlimages/Gears.svg")
        if (aiSideDock._choreo) aiSideDock._choreo.recordCurrentView("settings")
        if (settingsPage !== "" && toolDrawerLoader.item && typeof toolDrawerLoader.item.showSettingsPage === "function") {
            toolDrawerLoader.item.showSettingsPage(settingsPage)
        }
    }

    //-------------------------------------------------------------------------
    //-- Global simple message dialog

    function _showMessageDialogWorker(owner, dialogTitle, dialogText, buttons = Dialog.Ok, acceptFunction = null, closeFunction = null, bypassNavigationCheck = false) {
        let dialog = simpleMessageDialogComponent.createObject(owner, { title: dialogTitle, text: dialogText, buttons: buttons, acceptFunction: acceptFunction, closeFunction: closeFunction, bypassNavigationCheck: bypassNavigationCheck })
        dialog.open()
    }

    // This variant is only meant to be called by QGCApplication
    function _showMessageDialog(dialogTitle, dialogText) {
        _showMessageDialogWorker(mainWindow, dialogTitle, dialogText)
    }

    Connections {
        target: QGroundControl

        function onShowMessageDialogRequested(owner, title, text, buttons, acceptFunction, closeFunction) {
            _showMessageDialogWorker(owner, title, text, buttons, acceptFunction, closeFunction)
        }
    }

    Component {
        id: simpleMessageDialogComponent

        QGCSimpleMessageDialog {
        }
    }

    property bool _forceClose: false
    property bool suppressCriticalVehicleMessages: false

    function finishCloseProcess() {
        _forceClose = true
        // For some reason on the Qml side Qt doesn't automatically disconnect a signal when an object is destroyed.
        // So we have to do it ourselves otherwise the signal flows through on app shutdown to an object which no longer exists.
        firstRunPromptManager.clearNextPromptSignal()
        QGroundControl.linkManager.shutdown()
        QGroundControl.videoManager.stopVideo();
        mainWindow.close()
    }

    // Check for things which should prevent the app from closing
    //  Returns true if it is OK to close
    readonly property int _skipUnsavedMissionCheckMask: 0x01
    readonly property int _skipPendingParameterWritesCheckMask: 0x02
    readonly property int _skipActiveConnectionsCheckMask: 0x04
    property int _closeChecksToSkip: 0
    property bool _reentrantCloseGuard: false
    function performCloseChecks() {
        if (!(_closeChecksToSkip & _skipUnsavedMissionCheckMask) && !checkForUnsavedMission()) {
            return false
        }
        if (!(_closeChecksToSkip & _skipPendingParameterWritesCheckMask) && !checkForPendingParameterWrites()) {
            return false
        }
        if (!(_closeChecksToSkip & _skipActiveConnectionsCheckMask) && !checkForActiveConnections()) {
            return false
        }
        finishCloseProcess()
        return true
    }

    function _hasUnsavedMission() {
        // Only warn when edits are neither saved to disk nor uploaded to the vehicle.
        // If either happened the edits are recoverable, so closing loses nothing.
        // With no active vehicle an upload can't have happened, so treat the plan as
        // not uploaded regardless of dirtyForUpload.
        return planView._planMasterController.dirtyForSave &&
                (planView._planMasterController.dirtyForUpload || !QGroundControl.multiVehicleManager.activeVehicle)
    }

    function _hasPendingParameterWrites() {
        for (var index=0; index<QGroundControl.multiVehicleManager.vehicles.count; index++) {
            if (QGroundControl.multiVehicleManager.vehicles.get(index).parameterManager.pendingWrites) {
                return true
            }
        }
        return false
    }

    function _hasActiveConnections() {
        return !!QGroundControl.multiVehicleManager.activeVehicle
    }

    /// True when closing would show at least one close-check warning
    function _closeNeedsConfirmation() {
        return _hasUnsavedMission() || _hasPendingParameterWrites() || _hasActiveConnections()
    }

    function checkForUnsavedMission() {
        if (_hasUnsavedMission()) {
            let accepted = false
            _reentrantCloseGuard = true
            _showMessageDialogWorker(mainWindow, qsTr("Unsaved Mission"),
                              qsTr("You have a mission edit in progress which has not been saved/uploaded. If you close you will lose changes. Are you sure you want to close?"),
                              Dialog.Yes | Dialog.No,
                              function() { accepted = true; _closeChecksToSkip |= _skipUnsavedMissionCheckMask; performCloseChecks() },
                              function() { if (!accepted) _reentrantCloseGuard = false },
                              true /* bypassNavigationCheck */)
            return false
        } else {
            return true
        }
    }

    function checkForPendingParameterWrites() {
        if (_hasPendingParameterWrites()) {
            let accepted = false
            _reentrantCloseGuard = true
            _showMessageDialogWorker(mainWindow, qsTr("Pending Parameter Updates"),
                qsTr("You have pending parameter updates to a vehicle. If you close you will lose changes. Are you sure you want to close?"),
                Dialog.Yes | Dialog.No,
                function() { accepted = true; _closeChecksToSkip |= _skipPendingParameterWritesCheckMask; performCloseChecks() },
                function() { if (!accepted) _reentrantCloseGuard = false },
                true /* bypassNavigationCheck */)
            return false
        }
        return true
    }

    function checkForActiveConnections() {
        if (_hasActiveConnections()) {
            let accepted = false
            _reentrantCloseGuard = true
            _showMessageDialogWorker(mainWindow, qsTr("Active Vehicle Connections"),
                qsTr("There are still active connections to vehicles. Are you sure you want to exit?"),
                Dialog.Yes | Dialog.No,
                function() { accepted = true; _closeChecksToSkip |= _skipActiveConnectionsCheckMask; performCloseChecks() },
                function() { if (!accepted) _reentrantCloseGuard = false },
                true /* bypassNavigationCheck */)
            return false
        } else {
            return true
        }
    }

    onClosing: (close) => {
        if (!_forceClose) {
            if (_reentrantCloseGuard) {
                close.accepted = false
                return
            }
            _closeChecksToSkip = 0
            close.accepted = performCloseChecks()
        }
    }

    // Since Qt 6.12 an unhandled Android back press backgrounds the app without a close event.
    // Route back through the close checks while they would warn; open popups still take back first.
    Shortcut {
        objectName:     "androidBackShortcut"
        sequences:      [ "Back" ]
        enabled:        Qt.platform.os === "android" && mainWindow._closeNeedsConfirmation()
        onActivated:    mainWindow.close()
    }

    background: Rectangle {
        anchors.fill:   parent
        color:          QGroundControl.globalPalette.window
    }

    // Disabled under the tool drawer: pointer handlers (e.g. GeoMap DragHandler) still get presses through it and steal drags
    FlyView {
        id:                     flyView
        objectName:             "mainView_fly"
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        anchors.left:           parent.left
        anchors.right:          parent.right
        clip:                   true
        enabled:                !toolDrawer.visible
    }

    PlanView {
        id:             planView
        objectName:     "mainView_plan"
        anchors.top:    parent.top
        anchors.bottom: parent.bottom
        anchors.left:   parent.left
        anchors.right:  parent.right
        clip:           true
        visible:        false
        enabled:        !toolDrawer.visible
    }

    // Keep the existing QGC views and their vehicle-operation safeguards behind the navigation rail.
    Item {
        id: navigationRail
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: visible ? ScreenTools.defaultFontPixelWidth * 10 : 0
        visible: !ScreenTools.isMobile && !QGroundControl.videoManager.fullScreen
        z: QGroundControl.zOrderWidgets + 1

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: ScreenTools.defaultFontPixelWidth
            anchors.rightMargin: ScreenTools.defaultFontPixelWidth * 0.5
            height: Math.min(parent.height - ScreenTools.defaultFontPixelHeight * 2,
                             navigationItems.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.7)
            radius: ScreenTools.cardBorderRadius
            color: qgcPal.windowTransparent
            border.color: qgcPal.borderSubtle

            DeadMouseArea { anchors.fill: parent }

            Flickable {
                anchors.fill: parent
                anchors.margins: ScreenTools.defaultFontPixelWidth * 0.45
                contentHeight: navigationItems.implicitHeight
                contentWidth: width
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                clip: true

                Column {
                    id: navigationItems
                    width: parent.width
                    spacing: ScreenTools.defaultFontPixelHeight * 0.2

                    Repeater {
                        model: [
                            { label: qsTranslate("SelectViewDropdown", "Fly"), icon: "/res/FlyingPaperPlane.svg", page: "fly" },
                            { label: qsTranslate("SelectViewDropdown", "Plan"), icon: "/qmlimages/Plan.svg", page: "plan" },
                            { label: qsTranslate("SelectViewDropdown", "Analyze"), icon: "/qmlimages/Analyze.svg", page: "analyze" },
                            { label: qsTranslate("SelectViewDropdown", "Configure"), icon: "/res/GearWithPaperPlane.svg", page: "configure" },
                            { label: qsTranslate("SelectViewDropdown", "Settings"), icon: "/qmlimages/Gears.svg", page: "settings" }
                        ]

                        delegate: Button {
                            id: navigationButton
                            required property var modelData
                            readonly property bool selected: modelData.page === "fly" ? flyView.visible && !toolDrawer.visible
                                : modelData.page === "plan" ? planView.visible && !toolDrawer.visible
                                : toolDrawer.visible && (modelData.page === "analyze" ? toolDrawer.toolSource.toString().indexOf("AnalyzeView") !== -1
                                    : modelData.page === "configure" ? toolDrawer.toolSource.toString().indexOf("VehicleConfigView") !== -1
                                    : toolDrawer.toolSource.toString().indexOf("AppSettings") !== -1)
                            objectName: "smartNavigation_" + modelData.page
                            width: parent.width
                            height: ScreenTools.defaultFontPixelHeight * 3.1
                            text: modelData.label
                            hoverEnabled: true
                            padding: 0
                            ToolTip.visible: hovered && navigationLabel.truncated
                            ToolTip.text: text
                            ToolTip.delay: 600

                            background: Rectangle {
                                radius: ScreenTools.defaultBorderRadius
                                color: navigationButton.selected || navigationButton.hovered || navigationButton.down ? qgcPal.accentSubtle : "transparent"
                                border.width: 1
                                border.color: navigationButton.selected || navigationButton.activeFocus ? qgcPal.accent : "transparent"
                                Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            }

                            contentItem: Item {
                                Column {
                                    anchors.centerIn: parent
                                    width: parent.width - ScreenTools.defaultFontPixelWidth * 0.5
                                    spacing: ScreenTools.defaultFontPixelHeight * 0.2
                                    QGCColoredImage {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: ScreenTools.defaultFontPixelHeight * 1.3
                                        height: width
                                        source: modelData.icon
                                        color: navigationButton.selected ? qgcPal.accent : qgcPal.textPrimary
                                        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                    }
                                    QGCLabel {
                                        id: navigationLabel
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width
                                        text: navigationButton.text
                                        color: navigationButton.selected ? qgcPal.accent : qgcPal.textPrimary
                                        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                        font.pointSize: ScreenTools.defaultFontPointSize
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        font.bold: navigationButton.selected
                                    }
                                }
                            }

                            onClicked: {
                                if (!mainWindow.allowViewSwitch()) return
                                mainWindow.closeIndicatorDrawer()
                                if (navigationButton.selected && toolDrawer.visible && modelData.page !== "fly" && modelData.page !== "plan") {
                                    toolDrawer.visible = false
                                    return
                                }
                                switch (modelData.page) {
                                case "fly": mainWindow.showFlyView(); break
                                case "plan": mainWindow.showPlanView(); break
                                case "analyze": mainWindow.showAnalyzeTool(); break
                                case "configure": mainWindow.showVehicleConfig(); break
                                case "settings": mainWindow.showSettingsTool(); break
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Floating rounded glass AI sidebar (matches navigation rail, plan editor & toolbar chrome)
    Item {
        id: aiSideDock
        readonly property var _ai: typeof aiChatManager !== "undefined" ? aiChatManager : null
        readonly property var _choreo: _ai ? _ai.uiChoreographer : null
        readonly property bool _open: _ai ? _ai.sidebarOpen : false
        property bool _hasOpened: false
        on_OpenChanged: if (_open) _hasOpened = true
        readonly property int _pending: _ai ? _ai.pendingCount : 0
        readonly property bool _busy: _ai ? _ai.busy : false
        readonly property real _outerGap: ScreenTools.defaultFontPixelWidth * 1.5
        readonly property real _minWidth: Math.min(296, Math.max(0, mainWindow.width - 80))
        readonly property real _maxWidth: Math.max(_minWidth, Math.min(Math.round(mainWindow.width * 0.72),
            mainWindow.width - Math.max(340, ScreenTools.defaultFontPixelWidth * 48)))
        property real desiredWidth: 400
        readonly property real _targetWidth: Math.max(_minWidth, Math.min(desiredWidth, _maxWidth))
        property bool resizing: false
        visible: _ai !== null
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: _open ? (_targetWidth + _outerGap) : 0
        clip: true
        z: 120

        Behavior on width {
            enabled: !aiSideDock.resizing
            NumberAnimation {
                duration: aiSideDock._open ? ScreenTools.motionDuration : ScreenTools.motionDurationExit
                easing.type: aiSideDock._open ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit
            }
        }

        // Floating rounded card container (eliminates sharp black square borders)
        Rectangle {
            id: aiDockCard
            x: 0
            y: aiSideDock._outerGap
            width: Math.max(0, aiSideDock._targetWidth)
            height: Math.max(0, aiSideDock.height - aiSideDock._outerGap * 2)
            radius: ScreenTools.cardBorderRadius
            color: qgcPal.windowTransparent
            border.width: 1
            border.color: aiSideDock.resizing || resizeSash.containsMouse ? qgcPal.brandAccent : qgcPal.borderSubtle
            clip: true
            opacity: aiSideDock._open ? 1.0 : 0.0
            visible: aiSideDock.width > 1
            Behavior on opacity {
                NumberAnimation {
                    duration: aiSideDock._open ? ScreenTools.motionDurationFast : ScreenTools.motionDurationExit
                    easing.type: aiSideDock._open ? ScreenTools.motionEasingEnter : ScreenTools.motionEasingExit
                }
            }
            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

            DeadMouseArea { anchors.fill: parent }

            Loader {
                id: aiSidebarLoader
                anchors.fill: parent
                active: aiSideDock._ai !== null && (aiSideDock._hasOpened || aiSideDock._open)
                source: "qrc:/Custom/qml/QGroundControl/Controls/AiChatSidebar.qml"
                onLoaded: {
                    if (item) {
                        item.hostActive = Qt.binding(() => aiSideDock._open)
                        if (item.closeRequested) {
                            item.closeRequested.connect(function() {
                                if (aiSideDock._ai) aiSideDock._ai.sidebarOpen = false
                            })
                        }
                    }
                }
                onStatusChanged: {
                    if (status === Loader.Error) {
                        console.error("Failed to load AiChatSidebar.qml")
                    }
                }
            }
        }

        Rectangle {
            anchors.left: aiDockCard.left
            anchors.top: aiDockCard.top
            anchors.bottom: aiDockCard.bottom
            anchors.topMargin: ScreenTools.panelBorderRadius
            anchors.bottomMargin: ScreenTools.panelBorderRadius
            width: 3
            radius: 1.5
            visible: aiSideDock._open && (resizeSash.containsMouse || aiSideDock.resizing)
            color: resizeSash.pressed ? qgcPal.brandAccent : qgcPal.accent
            z: 16
        }

        MouseArea {
            id: resizeSash
            anchors.left: aiDockCard.left
            anchors.leftMargin: -4
            anchors.top: aiDockCard.top
            anchors.bottom: aiDockCard.bottom
            objectName: "smartAiResizeSash"
            width: ScreenTools.defaultFontPixelWidth + 4
            visible: aiSideDock._open
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SplitHCursor
            z: 17
            onPressed: aiSideDock.resizing = true
            onReleased: aiSideDock.resizing = false
            onCanceled: aiSideDock.resizing = false
            onPositionChanged: (mouse) => {
                if (!pressed) return
                var pt = mapToItem(mainWindow.contentItem, mouse.x, mouse.y)
                aiSideDock.desiredWidth = Math.max(aiSideDock._minWidth,
                                                   Math.min(aiSideDock._maxWidth, mainWindow.width - pt.x - aiSideDock._outerGap))
            }
        }
    }

    // Draggable floating AI Quick Bar (shown while right sidebar is collapsed)
    Loader {
        id: aiQuickBarLoader
        anchors.fill: parent
        active: aiSideDock._ai !== null
        source: "qrc:/Custom/qml/QGroundControl/Controls/AiQuickBar.qml"
        z: 122
        onLoaded: {
            if (item) {
                item.aiManager = Qt.binding(() => aiSideDock._ai)
                item.voiceManager = Qt.binding(() => typeof voiceInput !== "undefined" ? voiceInput : null)
                item.choreographer = Qt.binding(() => aiSideDock._choreo)
                item.sidebarOpen = Qt.binding(() => aiSideDock._open)
                item.suppressed = Qt.binding(() => toolDrawer.visible)
                item.expandSidebarRequested.connect(function() {
                    if (aiSideDock._ai) aiSideDock._ai.sidebarOpen = true
                })
            }
        }
    }

    // Refined slim right-edge pill handle (AI ‹)
    Rectangle {
        id: aiEdgeToggle
        property real yRatio: 0.38
        property bool _draggingY: false
        opacity: aiSideDock._ai !== null && !aiSideDock._open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        anchors.right: aiSideDock.left
        anchors.rightMargin: 6
        y: Math.max(ScreenTools.toolbarHeight + 16,
                    Math.min(parent.height - height - 16,
                             Math.round(parent.height * yRatio - height / 2)))
        objectName: "smartAiEdgeToggle"
        width: edgeMouse.containsMouse || aiSideDock._pending > 0
               ? ScreenTools.defaultFontPixelHeight * 1.45
               : ScreenTools.defaultFontPixelHeight * 0.9
        height: ScreenTools.defaultFontPixelHeight * 3.1
        radius: width / 2
        z: 125
        color: edgeMouse.pressed || edgeMouse.containsMouse ? qgcPal.accentSubtle : qgcPal.windowTransparent
        border.color: aiSideDock._pending > 0 ? qgcPal.warningText
                      : (edgeMouse.containsMouse ? qgcPal.brandAccent : qgcPal.borderSubtle)
        border.width: 1
        Behavior on width { NumberAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
        Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

        Column {
            anchors.centerIn: parent
            spacing: 2

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 6
                height: 6
                radius: 3
                color: aiSideDock._pending > 0 ? qgcPal.warningText : qgcPal.brandAccent
            }

            QGCLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: edgeMouse.containsMouse || aiSideDock._pending > 0
                text: aiSideDock._pending > 0 ? "!" : "‹"
                color: edgeMouse.containsMouse ? qgcPal.brandAccent : qgcPal.textSecondary
                font.bold: true
            }
        }

        MouseArea {
            id: edgeMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            property real _pressY: 0
            property bool _moved: false
            onPressed: (mouse) => {
                _pressY = mapToItem(mainWindow.contentItem, mouse.x, mouse.y).y
                _moved = false
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                var curY = mapToItem(mainWindow.contentItem, mouse.x, mouse.y).y
                if (Math.abs(curY - _pressY) > 6) {
                    _moved = true
                    aiEdgeToggle._draggingY = true
                    aiEdgeToggle.yRatio = Math.max(0.12, Math.min(0.88, curY / Math.max(1, mainWindow.height)))
                }
            }
            onReleased: {
                aiEdgeToggle._draggingY = false
                if (!_moved && aiSideDock._ai) {
                    aiSideDock._ai.toggleSidebar()
                }
            }
            onCanceled: aiEdgeToggle._draggingY = false
        }

        ToolTip.visible: edgeMouse.containsMouse && !aiEdgeToggle._draggingY
        ToolTip.text: qsTr("打开 AI 侧边栏 (Ctrl+L · 可上下拖动)")
        ToolTip.delay: 350
    }

    Shortcut { sequence: "Ctrl+L"; onActivated: if (aiSideDock._ai) aiSideDock._ai.toggleSidebar() }
    Shortcut {
        sequence: "Escape"
        enabled: toolDrawer.visible && !indicatorDrawer.visible
        onActivated: if (mainWindow.allowViewSwitch()) toolDrawer.visible = false
    }
    Shortcut {
        sequence: "Escape"
        enabled: !toolDrawer.visible && !indicatorDrawer.visible && aiSideDock._open
        onActivated: if (aiSideDock._ai) aiSideDock._ai.sidebarOpen = false
    }
    Shortcut {
        sequence: "Escape"
        enabled: !toolDrawer.visible && !indicatorDrawer.visible && !aiSideDock._open && aiSideDock._choreo && aiSideDock._choreo.active
        onActivated: aiSideDock._choreo.dismiss()
    }

    // MQTTX-style zero-cursor spotlight & inline confirm/undo/return capsule
    Loader {
        id: aiSpotlightLoader
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: aiSideDock.left
        active: aiSideDock._choreo !== null && aiSideDock._choreo.active
        source: "qrc:/Custom/qml/QGroundControl/Controls/AiUiSpotlightOverlay.qml"
        z: 115
        onLoaded: {
            if (item) {
                item.choreographer = aiSideDock._choreo
                item.searchRoot = mainWindow.contentItem
                item.bottomClearance = Qt.binding(() => (!aiSideDock._open ? ScreenTools.defaultFontPixelHeight * 7.2 : 0))
                if (aiSideDock._choreo && aiSideDock._choreo.active) {
                    Qt.callLater(function() {
                        if (aiSpotlightLoader.item) aiSpotlightLoader.item.triggerLocate()
                    })
                }
            }
        }
    }

    property var _pendingAiNavStep: null
    property bool _pendingAiNavPageOpened: false
    property bool _pendingAiNavSubDone: false
    property int _pendingAiNavRetries: 0

    function _findItemWithMethod(node, methodName, depth) {
        if (!node || depth > 28) return null
        if (typeof node[methodName] === "function") return node
        const kids = node.children
        if (!kids) return null
        for (let i = 0; i < kids.length; i++) {
            const hit = _findItemWithMethod(kids[i], methodName, depth + 1)
            if (hit) return hit
        }
        return null
    }

    Timer {
        id: aiNavRetryTimer
        interval: 60
        repeat: true
        onTriggered: {
            const step = mainWindow._pendingAiNavStep
            if (!step) { stop(); return }
            mainWindow._pendingAiNavRetries++
            const kind = step.pageKind
            if (kind === "settings") {
                if (toolDrawerLoader.item && typeof toolDrawerLoader.item.showSettingsPage === "function") {
                    if (!mainWindow._pendingAiNavPageOpened && step.pageKey !== "") {
                        toolDrawerLoader.item.showSettingsPage(step.pageKey)
                        mainWindow._pendingAiNavPageOpened = true
                    }
                    if (step.subAction === "selectTianDiTu" && !mainWindow._pendingAiNavSubDone) {
                        const mp = mainWindow._findItemWithMethod(toolDrawerLoader.item, "selectTianDiTu", 0)
                        if (mp) {
                            mp.selectTianDiTu()
                            mainWindow._pendingAiNavSubDone = true
                        }
                    } else if (step.subAction !== "selectTianDiTu") {
                        mainWindow._pendingAiNavSubDone = true
                    }
                    if (mainWindow._pendingAiNavSubDone) {
                        if (aiSpotlightLoader.item) aiSpotlightLoader.item.triggerLocate()
                        stop()
                        return
                    }
                }
            } else if (kind === "config_params") {
                if (toolDrawerLoader.item && typeof toolDrawerLoader.item.showParametersPanel === "function") {
                    if (!mainWindow._pendingAiNavPageOpened) {
                        toolDrawerLoader.item.showParametersPanel()
                        mainWindow._pendingAiNavPageOpened = true
                    }
                    if (!mainWindow._pendingAiNavSubDone) {
                        const pe = mainWindow._findItemWithMethod(toolDrawerLoader.item, "focusParameter", 0)
                        if (pe) {
                            if (step.searchQuery !== "") {
                                pe.focusParameter(step.searchQuery)
                            }
                            mainWindow._pendingAiNavSubDone = true
                            if (aiSpotlightLoader.item) aiSpotlightLoader.item.triggerLocate()
                            stop()
                            return
                        }
                    }
                }
            } else {
                if (aiSpotlightLoader.item) aiSpotlightLoader.item.triggerLocate()
                stop()
                return
            }
            if (mainWindow._pendingAiNavRetries >= 18) {
                if (aiSpotlightLoader.item) aiSpotlightLoader.item.triggerLocate()
                stop()
            }
        }
    }

    Connections {
        target: aiSideDock._choreo
        function onNavigationRequested(step) {
            mainWindow._pendingAiNavStep = step
            mainWindow._pendingAiNavPageOpened = false
            mainWindow._pendingAiNavSubDone = false
            mainWindow._pendingAiNavRetries = 0
            const kind = step.pageKind
            if (kind === "settings") {
                mainWindow.showSettingsTool("")
                aiNavRetryTimer.restart()
            } else if (kind === "config_params") {
                mainWindow.showVehicleConfig()
                aiNavRetryTimer.restart()
            } else if (kind === "plan") {
                mainWindow.showPlanView()
            } else if (kind === "fly") {
                mainWindow.showFlyView()
            } else if (kind === "analyze") {
                mainWindow.showAnalyzeTool()
            }
        }
        function onReturnRequested(view) {
            if (view === "fly") mainWindow.showFlyView()
            else if (view === "plan") mainWindow.showPlanView()
            else if (view === "analyze") mainWindow.showAnalyzeTool()
            else if (view === "configure") mainWindow.showVehicleConfig()
            else if (view === "settings") mainWindow.showSettingsTool()
        }
    }

    footer: LogReplayStatusBar {
        visible: QGroundControl.settingsManager.flyViewSettings.showLogReplayStatusBar.rawValue
    }

    MessageDialog {
        id:                 showTouchAreasNotification
        title:              qsTr("Debug Touch Areas")
        text:               qsTr("Touch Area display toggled")
        buttons:            MessageDialog.Ok
    }

    MessageDialog {
        id:                 advancedModeOnConfirmation
        title:              qsTr("Advanced Mode")
        text:               QGroundControl.corePlugin.showAdvancedUIMessage
        buttons:            MessageDialog.Yes | MessageDialog.No
        onButtonClicked: function (button, role) {
            if (button === MessageDialog.Yes) {
                QGroundControl.corePlugin.showAdvancedUI = true
            }
        }
    }

    MessageDialog {
        id:                 advancedModeOffConfirmation
        title:              qsTr("Advanced Mode")
        text:               qsTr("Turn off Advanced Mode?")
        buttons:            MessageDialog.Yes | MessageDialog.No
        onButtonClicked: function (button, role) {
            if (button === MessageDialog.Yes) {
                QGroundControl.corePlugin.showAdvancedUI = false
            }
        }
    }

    function showToolSelectDialog() {
        if (mainWindow.allowViewSwitch()) {
            mainWindow.showIndicatorDrawer(toolSelectComponent, null)
        }
    }

    // Toast notification shown when a view switch is blocked by a validation error
    ToolTip {
        id:             validationErrorToast
        x:              (mainWindow.width - width) / 2
        y:              mainWindow.height - height - ScreenTools.defaultFontPixelHeight * 3
        timeout:        3000
        closePolicy:    Popup.NoAutoClose
        text:           qsTr("Please correct the invalid value before continuing")

        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasingEnter }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
        }

        background: Rectangle {
            color:  qgcPal.alertBackground
            radius: ScreenTools.defaultBorderRadius
        }

        contentItem: QGCLabel {
            text:   validationErrorToast.text
            color:  qgcPal.alertText
        }
    }

    Component {
        id: toolSelectComponent

        SelectViewDropdown {
        }
    }

    Item {
        id:             toolDrawer
        objectName:     "mainView_toolDrawer"
        anchors.top:    parent.top
        anchors.bottom: parent.bottom
        anchors.left:   parent.left
        anchors.right:  parent.right
        clip:           true
        visible:        false

        property var backIcon
        property string toolTitle
        property alias toolSource:  toolDrawerLoader.source
        property var toolIcon
        readonly property bool vehicleSetup: toolSource.toString().endsWith("/VehicleConfigView.qml")
        readonly property bool showToolbar: !vehicleSetup || !navigationRail.visible

        Timer {
            id: drawerMemoryTrimTimer
            interval: 1500
            repeat: false
            onTriggered: {
                if (!toolDrawer.visible && typeof QGroundControl !== "undefined") {
                    QGroundControl.trimMemory(true)
                }
            }
        }

        onVisibleChanged: {
            if (!toolDrawer.visible) {
                toolDrawerEnterAnim.stop()
                toolDrawerLoader.source = ""
                drawerMemoryTrimTimer.restart()
            } else {
                drawerMemoryTrimTimer.stop()
                if (!ScreenTools.reducedMotion) {
                    toolDrawerScrim.opacity = 0
                    toolDrawerCard.opacity = 0
                    toolDrawerCard.scale = 0.985
                    toolDrawerEnterAnim.restart()
                } else {
                    toolDrawerScrim.opacity = 1
                    toolDrawerCard.opacity = 1
                    toolDrawerCard.scale = 1
                }
            }
        }

        ParallelAnimation {
            id: toolDrawerEnterAnim
            NumberAnimation { target: toolDrawerScrim; property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing }
            NumberAnimation { target: toolDrawerCard; property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
            NumberAnimation { target: toolDrawerCard; property: "scale"; from: 0.985; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
        }

        // Configuration occupies the workspace independently of the current flight or plan view.
        Rectangle {
            id: toolDrawerScrim
            anchors.fill: parent
            color: toolDrawer.vehicleSetup ? qgcPal.window : Qt.rgba(0.025, 0.04, 0.075, 0.68)
        }

        // This need to block click event leakage to underlying map.
        DeadMouseArea {
            anchors.fill: parent
        }

        Rectangle {
            id:                 toolDrawerCard
            anchors.left:       parent.left
            anchors.leftMargin: navigationRail.width + ScreenTools.defaultFontPixelWidth * 0.5
            anchors.right:      parent.right
            anchors.rightMargin: Math.max(ScreenTools.defaultFontPixelWidth, aiSideDock.width + ScreenTools.defaultFontPixelWidth * 0.75)
            anchors.top:        parent.top
            anchors.topMargin:  ScreenTools.defaultFontPixelHeight * 0.75
            anchors.bottom:     parent.bottom
            anchors.bottomMargin: ScreenTools.defaultFontPixelHeight * 0.75
            radius:             ScreenTools.panelBorderRadius
            color:              toolDrawer.vehicleSetup ? qgcPal.windowPanel : qgcPal.window
            border.width:       1
            border.color:       qgcPal.borderSubtle

            Item {
                id:             toolDrawerToolbar
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top:    parent.top
                width:          parent.width
                height:         visible ? ScreenTools.toolbarHeight : 0
                visible:        toolDrawer.showToolbar

                RowLayout {
                    id:                 toolDrawerToolbarLayout
                    anchors.leftMargin: ScreenTools.defaultFontPixelWidth * 1.25
                    anchors.left:       parent.left
                    anchors.top:        parent.top
                    anchors.bottom:     parent.bottom
                    spacing:            ScreenTools.defaultFontPixelWidth

                    QGCToolBarButton {
                        id: qgcButton
                        objectName: "toolbar_qgcLogo"
                        height: parent.height
                        icon.source: "/res/AppLogo"
                        logo: true
                        onClicked: mainWindow.showToolSelectDialog()
                    }

                    QGCLabel {
                        id:             toolbarDrawerText
                        text:           toolDrawer.toolTitle
                        font.pointSize: ScreenTools.largeFontPointSize
                        font.bold:      true
                    }
                }

                Rectangle {
                    anchors.left:        parent.left
                    anchors.right:       parent.right
                    anchors.bottom:      parent.bottom
                    anchors.leftMargin:  ScreenTools.defaultFontPixelWidth
                    anchors.rightMargin: ScreenTools.defaultFontPixelWidth
                    height:              1
                    color:               qgcPal.borderSubtle
                }
            }

            Loader {
                id:                   toolDrawerLoader
                anchors.left:         parent.left
                anchors.right:        parent.right
                anchors.top:          toolDrawerToolbar.bottom
                anchors.bottom:       parent.bottom
                anchors.leftMargin:   toolDrawer.vehicleSetup ? ScreenTools.panelBorderRadius : ScreenTools.defaultFontPixelWidth * 0.6
                anchors.rightMargin:  anchors.leftMargin
                anchors.topMargin:    toolDrawer.vehicleSetup ? ScreenTools.panelBorderRadius : ScreenTools.defaultFontPixelHeight * 0.35
                anchors.bottomMargin: toolDrawer.vehicleSetup ? ScreenTools.panelBorderRadius : ScreenTools.defaultFontPixelHeight * 0.6
                clip:                 true
            }
        }
    }

    //-------------------------------------------------------------------------
    //-- Critical Vehicle Message Popup

    function showCriticalVehicleMessage(message) {
        if (suppressCriticalVehicleMessages) {
            return
        }
        if (criticalVehicleMessagePopup.visible) {
            // Once a message is held back, later ones are too so the shown messages stay in order
            if (!criticalVehicleMessagePopup.additionalCriticalMessagesReceived && criticalVehicleMessagePopup.appendMessageIfRoom(message)) {
                criticalVehicleMessageDismissTimer.restart()
            } else if (!criticalVehicleMessagePopup.additionalCriticalMessagesReceived) {
                // When the user closes the popup drop the message indicator tool so they can see the rest.
                criticalVehicleMessagePopup.additionalCriticalMessagesReceived = true
                // Leave time to act on the new "Click to see more" prompt
                criticalVehicleMessageDismissTimer.restart()
            }
        } else if (QGroundControl.videoManager.fullScreen) {
            criticalVehicleMessagePopup.additionalCriticalMessagesReceived = true
        } else {
            criticalVehicleMessagePopup.criticalVehicleMessage      = message
            criticalVehicleMessagePopup.shownMessageCount           = 1
            criticalVehicleMessagePopup.additionalCriticalMessagesReceived = false
            criticalVehicleMessagePopup.open()
        }
    }

    // No focus and no Escape handler: either would steal keys from whatever the user is typing in.
    Popup {
        id:                 criticalVehicleMessagePopup
        objectName:         "criticalVehicleMessage_popup"
        y:                  ScreenTools.toolbarHeight + ScreenTools.defaultFontPixelHeight - topInset
                            + ((typeof simulationManager !== "undefined" && simulationManager && simulationManager.active)
                               ? ScreenTools.defaultFontPixelHeight * (planView.visible ? 5.6 : 2.8) : 0)
        x:                  Math.round((mainWindow.width - width) * 0.5)
        width:              mainWindow.width  * 0.55
        height:             criticalVehicleMessageText.contentHeight + _chromeHeight
        topInset:           vehicleWarningHeading.height / 2
        topPadding:         padding + topInset
        modal:              false
        closePolicy:        Popup.NoAutoClose

        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
                NumberAnimation { property: "scale"; from: 1; to: 0.98; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
            }
        }

        property alias  criticalVehicleMessage:             criticalVehicleMessageText.text
        property bool   additionalCriticalMessagesReceived: false
        property int    shownMessageCount:                  0
        readonly property int maxShownMessages:             5

        readonly property real _chromeHeight:   topInset + ScreenTools.defaultFontPixelHeight
        readonly property real _maxHeight:      mainWindow.height - y - ScreenTools.defaultFontPixelHeight

        function appendMessageIfRoom(message) {
            if (shownMessageCount >= maxShownMessages) {
                return false
            }
            const previousMessages = criticalVehicleMessage
            criticalVehicleMessage += "<br/>" + message
            if (criticalVehicleMessageText.contentHeight + _chromeHeight > _maxHeight) {
                criticalVehicleMessage = previousMessages
                return false
            }
            shownMessageCount++
            return true
        }

        function acknowledge() {
            close()
            if (additionalCriticalMessagesReceived) {
                additionalCriticalMessagesReceived = false
                if (flyView.visible && !toolDrawer.visible) {
                    flyView.dropMainStatusIndicatorTool(true /* showMessages */)
                }
            }
        }

        background: Rectangle {
            color:          qgcPal.alertBackground
            radius:         ScreenTools.panelBorderRadius
            border.color:   qgcPal.alertBorder
            border.width:   2

            Rectangle {
                id:                         vehicleWarningHeading
                objectName:                 "criticalVehicleMessage_heading"
                anchors.horizontalCenter:   parent.horizontalCenter
                anchors.top:                parent.top
                anchors.topMargin:          -(height / 2)
                color:                      qgcPal.alertBackground
                radius:                     ScreenTools.defaultBorderRadius
                border.color:               qgcPal.alertBorder
                border.width:               1
                width:                      Math.min(vehicleWarningLabel.implicitWidth + _margins, parent.width - ScreenTools.defaultFontPixelHeight)
                height:                     vehicleWarningLabel.contentHeight + _margins

                property real _margins: ScreenTools.defaultFontPixelHeight * 0.25

                QGCLabel {
                    id:                 vehicleWarningLabel
                    anchors.centerIn:   parent
                    width:              parent.width - parent._margins
                    horizontalAlignment: Text.AlignHCenter
                    elide:              Text.ElideRight
                    text:               criticalVehicleMessagePopup.additionalCriticalMessagesReceived ?
                                            qsTr("Vehicle Alert - Click to see more") :
                                            qsTr("Vehicle Alert")
                    font.pointSize:     ScreenTools.smallFontPointSize
                    color:              qgcPal.alertText
                }
            }

            // Extends over the heading's overhang so clicking the heading acknowledges too
            MouseArea {
                anchors.fill:       parent
                anchors.topMargin:  -criticalVehicleMessagePopup.topInset
                onClicked:          criticalVehicleMessagePopup.acknowledge()
            }
        }

        QGCLabel {
            id:                 criticalVehicleMessageText
            objectName:         "criticalVehicleMessage_text"
            width:              criticalVehicleMessagePopup.width - ScreenTools.defaultFontPixelHeight
            anchors.centerIn:   parent
            wrapMode:           Text.WordWrap
            color:              qgcPal.alertText
            textFormat:         TextEdit.RichText
        }

        // Plain close, not acknowledge(): a timeout must not drop the status indicator drawer.
        Timer {
            id:             criticalVehicleMessageDismissTimer
            objectName:     "criticalVehicleMessage_dismissTimer"
            interval:       10000
            running:        criticalVehicleMessagePopup.visible
            onTriggered:    criticalVehicleMessagePopup.close()
        }
    }

    //-------------------------------------------------------------------------
    //-- Indicator Drawer

    function showIndicatorDrawer(drawerComponent, indicatorItem) {
        indicatorDrawer.sourceComponent = drawerComponent
        indicatorDrawer.indicatorItem = indicatorItem
        indicatorDrawer.open()
    }

    function closeIndicatorDrawer() {
        indicatorDrawer.close()
    }

    // Fires before the active vehicle is cleared, so drawer contents never see it go null
    Connections {
        target: QGroundControl.multiVehicleManager
        function onActiveVehicleAvailableChanged(activeVehicleAvailable) {
            if (!activeVehicleAvailable) {
                closeIndicatorDrawer()
            }
        }
    }

    Popup {
        id:             indicatorDrawer
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
                NumberAnimation { property: "scale"; from: 1; to: 0.98; duration: ScreenTools.motionDurationExit; easing.type: ScreenTools.motionEasingExit }
            }
        }
        x:              calcXPosition()
        y:              ScreenTools.toolbarHeight + _margins
        leftInset:      0
        rightInset:     0
        topInset:       0
        bottomInset:    0
        padding:        _margins * 2
        visible:        false
        modal:          true
        focus:          true
        closePolicy:    Popup.CloseOnEscape | Popup.CloseOnPressOutside

        property var sourceComponent
        property var indicatorItem

        property bool _expanded:    false
        property real _margins:     ScreenTools.defaultFontPixelHeight / 4
        property bool _fillWindow:  indicatorDrawerLoader.item ? indicatorDrawerLoader.item.fillWindow === true : false

        function calcXPosition() {
            if (_fillWindow) {
                return _margins
            }
            if (indicatorItem) {
                var xCenter = indicatorItem.mapToItem(mainWindow.contentItem, indicatorItem.width / 2, 0).x
                return Math.max(_margins, Math.min(xCenter - (contentItem.implicitWidth / 2), mainWindow.contentItem.width - contentItem.implicitWidth - _margins - (indicatorDrawer.padding * 2) - (ScreenTools.defaultFontPixelHeight / 2)))
            } else {
                return _margins
            }
        }

        onOpened: {
            _expanded                               = false;
            indicatorDrawerLoader.sourceComponent   = indicatorDrawer.sourceComponent
        }
        onClosed: {
            _expanded                               = false
            indicatorItem                           = undefined
            indicatorDrawerLoader.sourceComponent   = undefined
        }

        background: Item {
            Rectangle {
                id:             backgroundRect
                anchors.fill:   parent
                color:          QGroundControl.globalPalette.window
                border.color:   QGroundControl.globalPalette.borderSubtle
                radius:         ScreenTools.panelBorderRadius
                opacity:        0.85
            }

            Rectangle {
                objectName:                 "indicatorDrawerExpandButton"
                anchors.horizontalCenter:   backgroundRect.right
                anchors.verticalCenter:     backgroundRect.top
                width:                      ScreenTools.largeFontPixelHeight
                height:                     width
                radius:                     width / 2
                color:                      QGroundControl.globalPalette.windowCard
                border.color:               QGroundControl.globalPalette.textPrimary
                visible:                    indicatorDrawerLoader.item && indicatorDrawerLoader.item._showExpand && !indicatorDrawer._expanded

                QGCLabel {
                    anchors.centerIn:   parent
                    text:               ">"
                    color:              QGroundControl.globalPalette.textPrimary
                }

                QGCMouseArea {
                    fillItem: parent
                    onClicked: indicatorDrawer._expanded = true
                }
            }
        }

        contentItem: QGCFlickable {
            id:             indicatorDrawerLoaderFlickable
            implicitWidth:  indicatorDrawer._fillWindow ? _availableWidth : Math.min(_availableWidth, indicatorDrawerLoader.width)
            implicitHeight: indicatorDrawer._fillWindow ? _availableHeight : Math.min(_availableHeight, indicatorDrawerLoader.height)
            contentWidth:   indicatorDrawerLoader.width
            contentHeight:  indicatorDrawerLoader.height

            property real _availableWidth:  mainWindow.contentItem.width - (2 * indicatorDrawer._margins) - (indicatorDrawer.padding * 2)
            property real _availableHeight: mainWindow.contentItem.height - ScreenTools.toolbarHeight - (2 * indicatorDrawer._margins) - (indicatorDrawer.padding * 2)

            Loader {
                id:         indicatorDrawerLoader
                objectName: "indicatorDrawerLoader"
                width:      indicatorDrawer._fillWindow ? indicatorDrawerLoaderFlickable.width : undefined

                Binding {
                    target:     indicatorDrawerLoader.item
                    property:   "expanded"
                    value:      indicatorDrawer._expanded
                }

                Binding {
                    target:     indicatorDrawerLoader.item
                    property:   "drawer"
                    value:      indicatorDrawer
                }
            }
        }
    }

    // Analyze page items (both in-panel and popped-out windows) are created with mainWindow as their
    // QObject parent so their lifetime is not tied to AnalyzeView. This lets a popped-out window
    // survive AnalyzeView being unloaded from the tool drawer.

    // Tracks the analyze page item currently shown inside AnalyzeView's panel (not popped out).
    // null when no page is loaded or the item has been handed off to a popup window.
    property var _inPanelAnalyzePage: null

    // Called by AnalyzeView.Component.onDestruction to destroy the in-panel item while
    // panelContainer is still alive.
    function destroyInPanelAnalyzePage() {
        if (_inPanelAnalyzePage) {
            _inPanelAnalyzePage.destroy()
            _inPanelAnalyzePage = null
        }
    }

    // Called by AnalyzeView to create an analyze page item owned by mainWindow.
    // The caller sets the visual parent to panelContainer after creation.
    function createAnalyzePage(source) {
        if (_inPanelAnalyzePage) {
            _inPanelAnalyzePage.destroy()
            _inPanelAnalyzePage = null
        }
        var component = Qt.createComponent(source)
        if (component.status !== Component.Ready) {
            console.warn("createAnalyzePage failed source:", source, "errorString:", component.errorString())
            return null
        }
        _inPanelAnalyzePage = component.createObject(mainWindow)
        return _inPanelAnalyzePage
    }

    // Called by AnalyzeView when the in-panel item is handed off to a popup window.
    // Clears _inPanelAnalyzePage so destroyInPanelAnalyzePage() does not destroy it
    // when AnalyzeView is torn down.
    function analyzePageMovedToPopup() {
        _inPanelAnalyzePage = null
    }

    function createWindowedAnalyzePage(title, source, requiresVehicle, existingItem) {
        var windowedPage = windowedAnalyzePage.createObject(mainWindow)
        windowedPage.title = title
        windowedPage.requiresVehicle = requiresVehicle
        if (existingItem) {
            windowedPage.adoptItem(existingItem)
        } else {
            windowedPage.source = source
        }
        windowedPage.visible = true
    }

    Component {
        id: windowedAnalyzePage

        Window {
            width:      ScreenTools.defaultFontPixelWidth  * 100
            height:     ScreenTools.defaultFontPixelHeight * 40
            visible:    false

            property alias source: loader.source
            property bool requiresVehicle: false

            function adoptItem(item) {
                loader.visible = false
                loader.source = ""
                item.parent = contentRect
                item.anchors.fill = contentRect
                item.popped = true
                item.visible = true
            }

            Connections {
                target: QGroundControl.multiVehicleManager
                function onActiveVehicleChanged() {
                    if (requiresVehicle) {
                        close()
                    }
                }
            }

            Rectangle {
                id:             contentRect
                color:          QGroundControl.globalPalette.window
                anchors.fill:   parent

                Loader {
                    id:             loader
                    anchors.fill:   parent
                    onLoaded:       item.popped = true
                }
            }

            onClosing: {
                visible = false
                // Destroy any reparented children (not owned by loader)
                for (var i = contentRect.children.length - 1; i >= 0; i--) {
                    var child = contentRect.children[i]
                    if (child !== loader) {
                        child.destroy()
                    }
                }
                source = ""
                Qt.callLater(destroy)
            }
        }
    }
}

