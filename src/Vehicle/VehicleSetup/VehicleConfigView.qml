import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Rectangle {
    id:             vehicleConfigView
    objectName:     "vehicleConfig_root"
    color:          "transparent"
    z:      QGroundControl.zOrderTopMost

    // This need to block click event leakage to underlying map.
    DeadMouseArea {
        anchors.fill: parent
    }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    readonly property real      _defaultTextHeight: ScreenTools.defaultFontPixelHeight
    readonly property real      _defaultTextWidth:  ScreenTools.defaultFontPixelWidth
    readonly property real      _verticalMargin:    _defaultTextHeight / 2
    readonly property real      _gap:               _defaultTextHeight * 0.65
    readonly property var       _parameterManager:  _activeVehicle ? _activeVehicle.parameterManager : null
    readonly property var       _components:        _fullParameterVehicleAvailable ? _activeVehicle.autopilotPlugin.vehicleComponents : []
    readonly property var       _requiredSetup:     _components.filter(component => component.requiresSetup)
    readonly property int       _completeCount:     _requiredSetup.filter(component => component.setupComplete).length
    readonly property bool      _linkLost:          _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false
    readonly property string    _parameterStatus: {
        if (!_parameterManager) return "—"
        if (_linkLost) return qsTr("Link lost")
        if (_parameterManager.pendingWrites) return qsTr("Writing…")
        if (_fullParameterVehicleAvailable) return qsTr("Ready")
        if (_parameterManager.missingParameters) return qsTr("Incomplete")
        if (_parameterManager.parameterDownloadSkipped) return qsTr("Download skipped")
        return qsTr("Downloading %1%").arg(Math.round(_parameterManager.loadProgress * 100))
    }
    readonly property string    _pageTitle: {
        const component = _components[_selectedComponentIndex]
        if (component) {
            const section = _sectionId(_selectedComponentIndex, _selectedSectionIndex)
            return section ? qsTr("%1 · %2").arg(component.name).arg(_sectionDisplayName(component, section)) : component.name
        }
        switch (_selectedSpecial) {
        case "parameters": return qsTr("Parameters")
        case "firmware": return qsTr("Firmware")
        case "opticalflow": return qsTr("Optical Flow")
        default: return qsTr("Overview")
        }
    }
    readonly property string    _armedVehicleText:  qsTr("This operation cannot be performed while the vehicle is armed.")

    property var    _activeVehicle:                 QGroundControl.multiVehicleManager.activeVehicle
    property bool   _vehicleArmed:                  _activeVehicle ? _activeVehicle.armed : false
    property string _messagePanelText:              qsTr("missing message panel text")
    property bool   _fullParameterVehicleAvailable: _activeVehicle && QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable && !_activeVehicle.parameterManager.missingParameters
    property var    _corePlugin:                    QGroundControl.corePlugin

    // Tree view state
    property int    _selectedComponentIndex: -1     // -1 = summary or special button
    property int    _selectedSectionIndex:   -1
    property string _selectedSpecial:        ""     // "summary", "parameters", "firmware", "opticalflow"
    property bool   _showingPrereqMessage:   false  // Panel area shows prerequisite message instead of selected component
    property var    _expandedComponents:     ({})
    property int    _expandedRevision:       0
    property bool   _advancedExpanded:       false
    property string _searchQuery:            ""

    // Guided new-drone grouping & smart auto-promotion ("complex stays in the system"):
    // - core/safety items always visible in top-to-bottom commissioning order
    // - collision auto-promotes when CP_DIST > 0; joystick auto-promotes when a joystick is active
    // - ports/flightBehavior/pidTuning/failureInjection stay tucked under "进阶与测试" unless expanded or searched
    function _componentBucket(comp) {
        if (!comp) return "core"
        const key = comp.objectName || ""
        if (key === "airframe" || key === "sensors" || key === "radio" || key === "flightModes" ||
            key === "battery" || key === "actuators" || key === "motors" || key === "esc") {
            return "core"
        }
        if (key === "failsafes" || key === "returnLand" || key === "collision") {
            return "safety"
        }
        if (key === "joystick") {
            const jm = QGroundControl.joystickManager
            if (jm && jm.activeJoystick) return "core"
            return "advanced"
        }
        if (key === "ports" || key === "flightBehavior" || key === "pidTuning" ||
            key === "esp8266" || key === "syslink" || key === "failureInjection") {
            return "advanced"
        }
        return "core"
    }

    function _hasAdvancedComponents() {
        return _components.some(c => _componentVisible(c) && _componentBucket(c) === "advanced")
    }
    function _setExpanded(compIndex, value) {
        _expandedComponents[compIndex] = value
        _expandedRevision++
    }

    function _isExpanded(compIndex) {
        void _expandedRevision
        return !!_expandedComponents[compIndex]
    }

    /// Translated display name for a section ID. JSON-driven components translate via the JSON
    /// filename context; hand-coded components provide sectionDisplayName().
    function _sectionDisplayName(component, sectionId) {
        let context = _translationContext(component)
        if (context) {
            return qsTranslate(context, sectionId)
        }
        if (component && typeof component.sectionDisplayName === "function") {
            return component.sectionDisplayName(sectionId)
        }
        return sectionId
    }

    /// Get the section ID for a sidebar entry.
    function _sectionId(compIndex, sectionIndex) {
        if (sectionIndex < 0 || !_fullParameterVehicleAvailable) return ""
        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        if (compIndex < 0 || compIndex >= components.length) return ""
        var secs = components[compIndex].sectionIds
        if (sectionIndex < secs.length) return secs[sectionIndex]
        return ""
    }

    /// Extract the translation context (JSON filename) from a component.
    function _translationContext(component) {
        if (!component || !component.vehicleConfigJson) return ""
        var path = component.vehicleConfigJson.toString()
        var slash = path.lastIndexOf("/")
        return slash >= 0 ? path.substring(slash + 1) : path
    }

    function _componentMatchesSearch(component) {
        if (_searchQuery.trim() === "") return true
        var query = _searchQuery.toLowerCase().trim()
        if (component.name.toLowerCase().indexOf(query) !== -1) return true
        var context = _translationContext(component)
        var secs = component.sectionIds
        if (secs) {
            for (var i = 0; i < secs.length; i++) {
                if (secs[i].toLowerCase().indexOf(query) !== -1) return true
                let displayName = _sectionDisplayName(component, secs[i])
                if (displayName !== secs[i] && displayName.toLowerCase().indexOf(query) !== -1) {
                    return true
                }
            }
        }
        var keywords = component.sectionKeywords
        if (keywords) {
            for (var key in keywords) {
                var terms = keywords[key]
                for (var j = 0; j < terms.length; j++) {
                    if (terms[j].toLowerCase().indexOf(query) !== -1) return true
                    if (context && qsTranslate(context, terms[j]).toLowerCase().indexOf(query) !== -1) return true
                }
            }
        }
        var componentKeywords = component.searchKeywords
        if (componentKeywords) {
            for (var k = 0; k < componentKeywords.length; k++) {
                if (componentKeywords[k].toLowerCase().indexOf(query) !== -1) {
                    return true
                }
            }
        }
        return false
    }

    function _sectionMatchesSearch(component, sectionId) {
        if (_searchQuery.trim() === "") return true
        var query = _searchQuery.toLowerCase().trim()
        if (sectionId.toLowerCase().indexOf(query) !== -1) return true
        var context = _translationContext(component)
        let displayName = _sectionDisplayName(component, sectionId)
        if (displayName !== sectionId && displayName.toLowerCase().indexOf(query) !== -1) {
            return true
        }
        var keywords = component.sectionKeywords
        if (keywords && keywords[sectionId]) {
            var terms = keywords[sectionId]
            for (var i = 0; i < terms.length; i++) {
                if (terms[i].toLowerCase().indexOf(query) !== -1) return true
                if (context && qsTranslate(context, terms[i]).toLowerCase().indexOf(query) !== -1) return true
            }
        }
        return false
    }

    function _componentVisible(component) {
        if (!component || component.setupSource.toString() === "") {
            return false
        }
        return _searchQuery.trim() === "" || _componentMatchesSearch(component)
    }

    function _anyComponentVisible() {
        if (!_fullParameterVehicleAvailable) {
            return false
        }
        return _activeVehicle.autopilotPlugin.vehicleComponents.some(_componentVisible)
    }

    function showSummaryPanel() {
        if (mainWindow.allowViewSwitch()) {
            _showSummaryPanel()
        }
    }

    function _showSummaryPanel() {
        _selectedSpecial = "summary"
        _selectedComponentIndex = -1
        _selectedSectionIndex = -1
        if (_fullParameterVehicleAvailable) {
            if (_activeVehicle.autopilotPlugin.vehicleComponents.length === 0) {
                panelLoader.setSourceComponent(noComponentsVehicleSummaryComponent)
            } else {
                panelLoader.setSource("qrc:/qml/QGroundControl/VehicleSetup/VehicleSummary.qml")
            }
        } else if (QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable) {
            panelLoader.setSourceComponent(missingParametersVehicleSummaryComponent)
        } else {
            panelLoader.setSourceComponent(disconnectedVehicleAndParamsSummaryComponent)
        }
    }

    function showPanel(specialName, qmlSource) {
        if (mainWindow.allowViewSwitch()) {
            _selectedSpecial = specialName
            _selectedComponentIndex = -1
            _selectedSectionIndex = -1
            panelLoader.setSource(qmlSource)
        }
    }

    function _navigateToComponent(compIndex, sectionIndex) {
        if (!mainWindow.allowViewSwitch()) return
        if (!_fullParameterVehicleAvailable) return

        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        if (compIndex < 0 || compIndex >= components.length) return
        var vehicleComponent = components[compIndex]

        _selectedSpecial = ""

        // If component opts in and root was clicked, auto-select first section
        if (sectionIndex < 0 && vehicleComponent.showFirstSectionOnRootClick && vehicleComponent.sectionIds.length > 0) {
            sectionIndex = 0
        }
        _selectedSectionIndex = sectionIndex

        var autopilotPlugin = _activeVehicle.autopilotPlugin
        var prereq = autopilotPlugin.prerequisiteSetup(vehicleComponent)
        if (prereq !== "") {
            // Selection state still updates so the tree expands and highlights
            // normally; only the panel area shows the prerequisite message
            _selectedComponentIndex = compIndex
            _showingPrereqMessage = true
            _messagePanelText = qsTr("%1 setup must be completed prior to %2 setup.").arg(prereq).arg(vehicleComponent.name)
            panelLoader.setSourceComponent(messagePanelComponent)
            return
        }

        if (_selectedComponentIndex !== compIndex || _showingPrereqMessage) {
            _selectedComponentIndex = compIndex
            _showingPrereqMessage = false
            panelLoader.setSource(vehicleComponent.setupSource, vehicleComponent)
        }

        // Apply section filter
        if (panelLoader.item && typeof panelLoader.item.sectionIdFilter !== "undefined") {
            panelLoader.item.sectionIdFilter = _sectionId(compIndex, sectionIndex)
        }
    }

    function showParametersPanel() {
        showPanel("parameters", "qrc:/qml/QGroundControl/VehicleSetup/SetupParameterEditor.qml")
    }

    function showVehicleComponentPanel(vehicleComponent) {
        if (!mainWindow.allowViewSwitch()) return
        if (!_fullParameterVehicleAvailable) return

        var components = _activeVehicle.autopilotPlugin.vehicleComponents
        for (var i = 0; i < components.length; i++) {
            if (components[i] === vehicleComponent) {
                _navigateToComponent(i, -1)
                return
            }
        }
    }

    Component.onCompleted: _showSummaryPanel()

    Connections {
        target: QGroundControl.corePlugin
        function onShowAdvancedUIChanged(showAdvancedUI) {
            if (!showAdvancedUI) {
                _showSummaryPanel()
            }
        }
    }

    Connections {
        target: QGroundControl.multiVehicleManager
        function onParameterReadyVehicleAvailableChanged(parametersReady) {
            if (parametersReady || _selectedSpecial === "summary" || _selectedSpecial !== "firmware") {
                _showSummaryPanel()
            }
        }
    }

    Connections {
        target: panelLoader
        function onLoaded() {
            if (panelLoader.item && typeof panelLoader.item.sectionIdFilter !== "undefined") {
                panelLoader.item.sectionIdFilter = _sectionId(_selectedComponentIndex, _selectedSectionIndex)
            }
        }
    }

    Connections {
        target:                 panelLoader.item
        ignoreUnknownSignals:   true

        function onComponentRequested(vehicleComponent) {
            showVehicleComponentPanel(vehicleComponent)
        }
    }

    Component {
        id: noComponentsVehicleSummaryComponent
        Rectangle {
            color: "transparent"
            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.mediumFontPointSize
                text:                   qsTr("%1 does not currently support configuration of your vehicle. If your vehicle is already configured you can still Fly.").arg(QGroundControl.appName)
            }
        }
    }

    Component {
        id: disconnectedVehicleAndParamsSummaryComponent
        Item {
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.topMargin: _gap
                width: Math.min(parent.width, _defaultTextWidth * 68)
                implicitHeight: connectionLayout.implicitHeight + _gap * 4
                color: qgcPal.windowPanel
                border.color: qgcPal.borderSubtle
                radius: ScreenTools.panelBorderRadius

                ColumnLayout {
                    id: connectionLayout
                    anchors.fill: parent
                    anchors.margins: _gap * 2
                    spacing: _gap

                    QGCLabel {
                        Layout.fillWidth:    true
                        wrapMode:            Text.WordWrap
                        font.pointSize:      ScreenTools.largeFontPointSize
                        font.bold:           true
                        text:                !_activeVehicle ? qsTr("No vehicle connected") : qsTr("Vehicle parameters")
                    }
                    QGCLabel {
                        Layout.fillWidth:   true
                        wrapMode:           Text.WordWrap
                        color:              qgcPal.textSecondary
                        text:               !_activeVehicle
                                                ? qsTr("Vehicle configuration pages will display after you connect your vehicle and parameters have been downloaded.")
                                                : (_activeVehicle.parameterManager.parameterDownloadSkipped
                                                    ? qsTr("Parameter download was skipped because the vehicle is armed. Disarm the vehicle, then download parameters.")
                                                    : (_activeVehicle.parameterManager.loadProgress > 0
                                                        ? qsTr("Downloading vehicle parameters (%1%)…").arg(Math.round(_activeVehicle.parameterManager.loadProgress * 100))
                                                        : qsTr("Waiting for vehicle parameters to download…")))
                    }
                    QGCButton {
                        objectName: "vehicleConfig_openLinks"
                        text:       qsTr("Communication links")
                        primary:    true
                        visible:    !_activeVehicle
                        onClicked: {
                            if (mainWindow.allowViewSwitch()) {
                                mainWindow.showSettingsTool("Comm Links")
                            }
                        }
                    }
                    QGCButton {
                        text:       qsTr("Download Parameters")
                        visible:    _activeVehicle && _activeVehicle.parameterManager.parameterDownloadSkipped
                        enabled:    _activeVehicle && _activeVehicle.parameterManager.parameterDownloadSkipped && !_activeVehicle.armed && _activeVehicle.parameterManager.loadProgress === 0
                        onClicked:  _activeVehicle.parameterManager.refreshAllParameters()
                    }
                }
            }
        }
    }

    Component {
        id: missingParametersVehicleSummaryComponent

        Rectangle {
            color: "transparent"

            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.mediumFontPointSize
                text:                   qsTr("Vehicle did not return the full parameter list. ") +
                                        qsTr("As a result, the configuration pages are not available.")
            }
        }
    }

    Component {
        id: messagePanelComponent

        Item {
            objectName: "vehicleConfig_messagePanel"

            QGCLabel {
                anchors.margins:        _defaultTextWidth * 2
                anchors.fill:           parent
                verticalAlignment:      Text.AlignVCenter
                horizontalAlignment:    Text.AlignHCenter
                wrapMode:               Text.WordWrap
                font.pointSize:         ScreenTools.mediumFontPointSize
                text:                   _messagePanelText
            }
        }
    }

    Rectangle {
        id:                 sidebarCard
        anchors.left:       parent.left
        anchors.top:        parent.top
        anchors.bottom:     statusStrip.visible ? statusStrip.top : parent.bottom
        anchors.margins:    _gap
        width:              Math.min(parent.width * 0.32, _defaultTextWidth * 29)
        color:              qgcPal.windowCard
        border.color:       qgcPal.borderSubtle
        radius:             ScreenTools.panelBorderRadius
    }

    ColumnLayout {
        id:                 leftPanel
        anchors.fill:       sidebarCard
        anchors.margins:    _gap
        spacing:            _gap * 0.65

        QGCLabel {
            Layout.fillWidth: true
            text:             qsTranslate("MainWindow", "Vehicle Configuration")
            font.pointSize:   ScreenTools.mediumFontPointSize
            font.bold:        true
            elide:            Text.ElideRight
        }

        SidebarDivider { }

        QGCTextField {
            id:                 searchField
            objectName:         "vehicleConfig_searchField"
            Layout.fillWidth:   true
            placeholderText:    qsTr("Search configuration...")
            visible:            _fullParameterVehicleAvailable
            rightPadding:       _marginPadding + _helpLayoutWidth + (cfgClearBtn.visible ? cfgClearBtn.width + 6 : 0)

            onTextChanged: {
                vehicleConfigView._searchQuery = text
            }

            Rectangle {
                id:                     cfgClearBtn
                anchors.right:          parent.right
                anchors.rightMargin:    ScreenTools.defaultFontPixelWidth * 0.45
                anchors.verticalCenter: parent.verticalCenter
                width:                  ScreenTools.defaultFontPixelHeight * 1.15
                height:                 width
                radius:                 width / 2
                visible:                searchField.text.length > 0
                color:                  cfgClearMouse.containsMouse ? qgcPal.windowCard : "transparent"
                Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                QGCLabel {
                    anchors.centerIn: parent
                    text: "×"
                    color: qgcPal.textSecondary
                    font.bold: true
                }
                MouseArea {
                    id: cfgClearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        searchField.text = ""
                        searchField.forceActiveFocus()
                    }
                }
            }
        }

        QGCFlickable {
            objectName:         "vehicleConfig_sidebarFlickable"
            Layout.fillWidth:   true
            Layout.fillHeight:  true
            contentHeight:      buttonColumn.height + _verticalMargin
            flickableDirection:  Flickable.VerticalFlick
            clip:               true

            ColumnLayout {
                id:         buttonColumn
                width:      parent.width
                spacing:    0

                // Summary button
                ConfigButton {
                    id:                 summaryButton
                    objectName:         "vehicleConfig_summary"
                    icon.source:        "/qmlimages/VehicleSummaryIcon.png"
                    checked:            vehicleConfigView._selectedSpecial === "summary"
                    text:               qsTr("Overview")
                    Layout.fillWidth:   true
                    visible:            vehicleConfigView._searchQuery.trim() === ""

                    onClicked: showSummaryPanel()
                }

                // When the component group is empty only this divider shows, not the second one
                SidebarDivider {
                    objectName: "vehicleConfig_summaryDivider"
                    visible:    summaryButton.visible &&
                                (vehicleConfigView._anyComponentVisible() || opticalFlowButton.visible ||
                                 parametersButton.visible || firmwareButton.visible)
                }

                // Vehicle component tree
                Repeater {
                    id:     componentRepeater
                    model:  _fullParameterVehicleAvailable ? _activeVehicle.autopilotPlugin.vehicleComponents : 0

                    ColumnLayout {
                        id:             compColumn
                        spacing:        0
                        Layout.fillWidth: true

                        required property int index
                        required property var modelData

                        property var    comp:           modelData
                        property string compName:       comp ? comp.name : ""
                        property var    compSectionIds: comp ? comp.sectionIds : []
                        property bool   isSelected:     vehicleConfigView._selectedComponentIndex === index && vehicleConfigView._selectedSpecial === ""
                        property bool   hasSections:    compSectionIds.length > 1
                        property bool   isSearching:    vehicleConfigView._searchQuery.trim() !== ""
                        property bool   matchesSearch:  comp ? vehicleConfigView._componentMatchesSearch(comp) : false
                        property bool   isExpanded:     hasSections && (isSearching ? matchesSearch : vehicleConfigView._isExpanded(index))
                        property string bucket:         vehicleConfigView._componentBucket(comp)
                        property bool   isFirstSafety:  bucket === "safety" && !isSearching && _isFirstOfBucket(index, "safety")
                        property bool   isFirstCore:    bucket === "core" && !isSearching && _isFirstOfBucket(index, "core")
                        property bool   isFirstAdv:     bucket === "advanced" && !isSearching && _isFirstOfBucket(index, "advanced")
                        property bool   isDangerous:    comp && comp.objectName === "failureInjection"

                        function _isFirstOfBucket(idx, target) {
                            const comps = vehicleConfigView._components
                            for (let i = 0; i < idx; ++i) {
                                const c = comps[i]
                                if (vehicleConfigView._componentVisible(c) && vehicleConfigView._componentBucket(c) === target) {
                                    return false
                                }
                            }
                            return true
                        }

                        visible: vehicleConfigView._componentVisible(comp) && (isSearching || bucket !== "advanced")

                        // Quiet workflow section headers
                        QGCLabel {
                            Layout.fillWidth: true
                            Layout.topMargin: ScreenTools.defaultFontPixelHeight * 0.45
                            Layout.bottomMargin: ScreenTools.defaultFontPixelHeight * 0.15
                            Layout.leftMargin: ScreenTools.defaultFontPixelWidth * 0.6
                            visible: compColumn.isFirstCore
                            text: qsTr("装机与校准")
                            font.pointSize: ScreenTools.smallFontPointSize
                            font.bold: true
                            color: qgcPal.textSecondary
                        }

                        QGCLabel {
                            Layout.fillWidth: true
                            Layout.topMargin: ScreenTools.defaultFontPixelHeight * 0.55
                            Layout.bottomMargin: ScreenTools.defaultFontPixelHeight * 0.15
                            Layout.leftMargin: ScreenTools.defaultFontPixelWidth * 0.6
                            visible: compColumn.isFirstSafety
                            text: qsTr("安全保护")
                            font.pointSize: ScreenTools.smallFontPointSize
                            font.bold: true
                            color: qgcPal.textSecondary
                        }

                        ConfigButton {
                            Layout.fillWidth:   true
                            objectName:         "vehicleConfig_comp_" + compColumn.compName.replace(/ /g, "")
                            icon.source:        compColumn.comp ? compColumn.comp.iconResource : ""
                            setupComplete:      compColumn.comp ? compColumn.comp.setupComplete : true
                            showSetupStatus:    compColumn.comp ? compColumn.comp.requiresSetup : false
                            text:               compColumn.isDangerous ? (compColumn.compName + " · 测试") : compColumn.compName
                            expandable:         compColumn.hasSections
                            expanded:           compColumn.isExpanded
                            checked:            compColumn.isSelected && vehicleConfigView._selectedSectionIndex === -1

                            onClicked: {
                                // Only a click on the already-selected component collapses it
                                const wasSelected = compColumn.isSelected
                                vehicleConfigView._navigateToComponent(compColumn.index, -1)
                                if (compColumn.hasSections) {
                                    if (wasSelected && compColumn.isExpanded) {
                                        vehicleConfigView._setExpanded(compColumn.index, false)
                                    } else if (!compColumn.isExpanded) {
                                        vehicleConfigView._setExpanded(compColumn.index, true)
                                    }
                                }
                            }

                            onToggleExpand: {
                                if (!mainWindow.allowViewSwitch()) return
                                var expanding = !compColumn.isExpanded
                                vehicleConfigView._setExpanded(compColumn.index, expanding)
                                if (!expanding && compColumn.isSelected) {
                                    vehicleConfigView._navigateToComponent(compColumn.index, -1)
                                }
                            }
                        }

                        // Section sub-items
                        Repeater {
                            model: compColumn.isExpanded ? compColumn.compSectionIds : []

                            Button {
                                id:             sectionBtn
                                objectName:     "vehicleConfig_section_" + modelData.replace(/ /g, "")
                                Layout.fillWidth: true
                                padding:        ScreenTools.defaultFontPixelWidth * 0.75
                                leftPadding:    ScreenTools.defaultFontPixelWidth
                                hoverEnabled:   !ScreenTools.isMobile

                                property int sectionIndex: index
                                property bool sectionChecked: compColumn.isSelected && vehicleConfigView._selectedSectionIndex === sectionIndex
                                property bool sectionSetupComplete: {
                                    if (!compColumn.comp) {
                                        return true
                                    }
                                    // Referencing comp.setupComplete re-evaluates this binding whenever a
                                    // setup trigger parameter changes, since sectionSetupComplete() is a
                                    // plain function call which QML cannot otherwise track
                                    void compColumn.comp.setupComplete
                                    return typeof compColumn.comp.sectionSetupComplete === "function"
                                               ? compColumn.comp.sectionSetupComplete(modelData)
                                               : true
                                }
                                property bool sectionMatchesSearch: {
                                    if (!compColumn.isSearching) return true
                                    return vehicleConfigView._sectionMatchesSearch(compColumn.comp, modelData)
                                }
                                property bool sectionContentVisible: {
                                    if (!compColumn.isSelected) return true
                                    if (!panelLoader.item) return true
                                    if (typeof panelLoader.item.sectionVisible !== "function") return true
                                    return panelLoader.item.sectionVisible(modelData)
                                }
                                property color textColor: qgcPal.textPrimary
                                visible: sectionMatchesSearch && sectionContentVisible

                                background: Rectangle {
                                    color:          sectionBtn.sectionChecked || sectionBtn.pressed ? qgcPal.accentSubtle : (sectionBtn.enabled && sectionBtn.hovered ? qgcPal.windowCard : "transparent")
                                    border.width:   1
                                    border.color:   sectionBtn.sectionChecked || sectionBtn.pressed ? qgcPal.accent : "transparent"
                                    radius:         ScreenTools.defaultFontPixelWidth / 2
                                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                }

                                contentItem: RowLayout {
                                    spacing: ScreenTools.defaultFontPixelWidth * 0.5

                                    Rectangle {
                                        implicitWidth:  ScreenTools.defaultFontPixelWidth
                                        implicitHeight: implicitWidth
                                        radius:  width / 2
                                        color:   sectionBtn.sectionSetupComplete ? qgcPal.colorGreen : qgcPal.colorOrange
                                        visible: !sectionBtn.sectionSetupComplete
                                    }

                                    QGCLabel {
                                        text:  vehicleConfigView._sectionDisplayName(compColumn.comp, modelData)
                                        color: sectionBtn.textColor
                                        font.pointSize: ScreenTools.defaultFontPointSize * 0.9
                                        horizontalAlignment: Text.AlignLeft
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }

                                onClicked: {
                                    vehicleConfigView._navigateToComponent(compColumn.index, sectionIndex)
                                }
                            }
                        }
                    }
                }

                // Optical Flow (special)
                // Collapsible toggle for advanced / test pages (keeps新手配置视图清爽不杂乱)
                Rectangle {
                    id: advancedGroupToggle
                    objectName: "vehicleConfig_advancedToggle"
                    Layout.fillWidth: true
                    Layout.topMargin: ScreenTools.defaultFontPixelHeight * 0.55
                    implicitHeight: ScreenTools.defaultFontPixelHeight * 1.95
                    radius: ScreenTools.defaultBorderRadius
                    color: advHover.containsMouse ? qgcPal.windowCard : "transparent"
                    visible: vehicleConfigView._searchQuery.trim() === "" && vehicleConfigView._hasAdvancedComponents()

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: ScreenTools.defaultFontPixelWidth * 0.6
                        anchors.rightMargin: ScreenTools.defaultFontPixelWidth * 0.6
                        spacing: 6

                        QGCLabel {
                            text: qsTr("进阶与测试")
                            font.pointSize: ScreenTools.smallFontPointSize
                            font.bold: true
                            color: qgcPal.textSecondary
                        }

                        Item { Layout.fillWidth: true }

                        QGCLabel {
                            text: vehicleConfigView._advancedExpanded ? "收起 ▾" : "展开 ▸"
                            font.pointSize: ScreenTools.smallFontPointSize
                            color: qgcPal.textSecondary
                        }
                    }

                    MouseArea {
                        id: advHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: vehicleConfigView._advancedExpanded = !vehicleConfigView._advancedExpanded
                    }
                }

                // Advanced & test components rendered strictly underneath the toggle
                Repeater {
                    id: advancedComponentRepeater
                    model: _fullParameterVehicleAvailable ? _activeVehicle.autopilotPlugin.vehicleComponents : 0

                    ColumnLayout {
                        id: advCompColumn
                        spacing: 0
                        Layout.fillWidth: true

                        required property int index
                        required property var modelData

                        property var comp: modelData
                        property string compName: comp ? comp.name : ""
                        property bool isSelected: vehicleConfigView._selectedComponentIndex === index && vehicleConfigView._selectedSpecial === ""
                        property bool isSearching: vehicleConfigView._searchQuery.trim() !== ""
                        property bool isDangerous: comp && comp.objectName === "failureInjection"

                        visible: !isSearching && vehicleConfigView._componentVisible(comp) &&
                                 vehicleConfigView._componentBucket(comp) === "advanced" &&
                                 (vehicleConfigView._advancedExpanded || isSelected)

                        ConfigButton {
                            Layout.fillWidth: true
                            objectName: "vehicleConfig_advComp_" + advCompColumn.compName.replace(/ /g, "")
                            icon.source: advCompColumn.comp ? advCompColumn.comp.iconResource : ""
                            text: advCompColumn.isDangerous ? (advCompColumn.compName + " · 测试") : advCompColumn.compName
                            checked: advCompColumn.isSelected && vehicleConfigView._selectedSectionIndex === -1
                            onClicked: vehicleConfigView._navigateToComponent(advCompColumn.index, -1)
                        }
                    }
                }

                ConfigButton {
                    id:                 opticalFlowButton
                    visible:            _activeVehicle ? _activeVehicle.flowImageIndex > 0 : false
                    text:               qsTr("Optical Flow")
                    Layout.fillWidth:   true
                    checked:            vehicleConfigView._selectedSpecial === "opticalflow"
                    onClicked:          showPanel("opticalflow", "qrc:/qml/QGroundControl/VehicleSetup/OpticalFlowSensor.qml")
                }

                SidebarDivider {
                    objectName: "vehicleConfig_componentsDivider"
                    visible:    (vehicleConfigView._anyComponentVisible() || opticalFlowButton.visible) &&
                                (parametersButton.visible || firmwareButton.visible)
                }

                ConfigButton {
                    id:                 parametersButton
                    objectName:         "vehicleConfig_parametersButton"
                    visible:            QGroundControl.multiVehicleManager.parameterReadyVehicleAvailable &&
                                        !_activeVehicle.usingHighLatencyLink &&
                                        _corePlugin.showAdvancedUI &&
                                        vehicleConfigView._searchQuery.trim() === ""
                    text:               qsTr("Parameters")
                    Layout.fillWidth:   true
                    icon.source:        "/qmlimages/subMenuButtonImage.png"
                    checked:            vehicleConfigView._selectedSpecial === "parameters"
                    onClicked:          showPanel("parameters", "qrc:/qml/QGroundControl/VehicleSetup/SetupParameterEditor.qml")
                }

                ConfigButton {
                    id:                 firmwareButton
                    objectName:         "vehicleConfig_firmwareButton"
                    icon.source:        "/qmlimages/FirmwareUpgradeIcon.png"
                    visible:            !ScreenTools.isMobile && _corePlugin.options.showFirmwareUpgrade &&
                                        vehicleConfigView._searchQuery.trim() === ""
                    text:               qsTr("Firmware")
                    Layout.fillWidth:   true
                    checked:            vehicleConfigView._selectedSpecial === "firmware"

                    onClicked: showPanel("firmware", "qrc:/qml/QGroundControl/VehicleSetup/FirmwareUpgrade.qml")
                }
            }
        }

        Rectangle {
            Layout.fillWidth:  true
            implicitHeight:    readinessLayout.implicitHeight + _gap * 2
            visible:           _requiredSetup.length > 0 && sidebarCard.height > _defaultTextHeight * 16
            color:             qgcPal.windowCard
            border.color:      qgcPal.borderSubtle
            radius:            ScreenTools.defaultBorderRadius

            ColumnLayout {
                id: readinessLayout
                anchors.fill: parent
                anchors.margins: _gap
                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("Required setup")
                    elide: Text.ElideRight
                    font.bold: true
                }
                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("%1 of %2 complete").arg(_completeCount).arg(_requiredSetup.length)
                    color: qgcPal.textSecondary
                    elide: Text.ElideRight
                    font.pointSize: ScreenTools.smallFontPointSize
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: _defaultTextHeight * 0.28
                    radius: height / 2
                    color: qgcPal.windowInset
                    Rectangle {
                        width: parent.width * _completeCount / Math.max(1, _requiredSetup.length)
                        height: parent.height
                        radius: parent.radius
                        color: qgcPal.accent
                        Behavior on width { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter } }
                    }
                }
            }
        }

        QGCButton {
            objectName: "vehicleConfig_mapSettings"
            Layout.fillWidth: true
            text: qsTr("Map settings")
            onClicked: {
                if (mainWindow.allowViewSwitch()) {
                    mainWindow.showSettingsTool("Maps")
                }
            }
        }

        QGCButton {
            objectName: "vehicleConfig_fullScreen"
            Layout.fillWidth: true
            visible: !ScreenTools.isMobile
            text: mainWindow.configurationFullScreen ? qsTr("Exit full screen (F11)") : qsTr("Full screen (F11)")
            onClicked: mainWindow.toggleConfigurationFullScreen()
        }
    }

    Item {
        id: workspaceCard
        anchors.left: sidebarCard.right
        anchors.right: parent.right
        anchors.top: sidebarCard.top
        anchors.bottom: sidebarCard.bottom
        anchors.leftMargin: _gap * 1.5
        anchors.rightMargin: _gap

        QGCLabel {
            id: workspaceTitle
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: _gap
            text: _pageTitle
            visible: _activeVehicle || _selectedSpecial !== "summary"
            font.bold: true
            font.pointSize: ScreenTools.mediumFontPointSize
            elide: Text.ElideRight
        }

        Rectangle {
            id: workspaceDivider
            anchors.top: workspaceTitle.bottom
            anchors.left: workspaceTitle.left
            anchors.right: workspaceTitle.right
            anchors.topMargin: _gap
            height: 1
            color: qgcPal.borderSubtle
            visible: workspaceTitle.visible
        }
    }

    Loader {
        id:                     panelLoader
        objectName:             "vehicleConfig_panelLoader"
        anchors.margins:        _gap
        anchors.left:           workspaceCard.left
        anchors.right:          workspaceCard.right
        anchors.top:            workspaceCard.top
        anchors.topMargin:      workspaceTitle.visible ? workspaceTitle.height + _gap * 3 + workspaceDivider.height : 0
        anchors.bottom:         workspaceCard.bottom
        clip:                   true

        function setSource(source, vehicleComponent) {
            panelLoader.vehicleComponent = vehicleComponent
            panelLoader.source = source
        }

        function setSourceComponent(sourceComponent, vehicleComponent) {
            panelLoader.vehicleComponent = vehicleComponent
            panelLoader.sourceComponent = sourceComponent
        }

        NumberAnimation {
            id:          panelFadeIn
            target:      panelLoader.item
            property:    "opacity"
            from:        0
            to:          1
            duration:    ScreenTools.motionDurationFast
            easing.type: ScreenTools.motionEasingEnter
        }

        onLoaded: {
            if (item && !ScreenTools.reducedMotion) {
                item.opacity = 0
                panelFadeIn.target = item
                panelFadeIn.restart()
            }
        }

        property var vehicleComponent
    }

    Rectangle {
        id: statusStrip
        objectName: "vehicleConfig_statusStrip"
        visible: !!_activeVehicle
        anchors.left: sidebarCard.left
        anchors.right: workspaceCard.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: _gap
        implicitHeight: statusRow.implicitHeight + _gap * 2
        radius: ScreenTools.panelBorderRadius
        color: qgcPal.windowPanel
        border.color: qgcPal.borderSubtle

        RowLayout {
            id: statusRow
            anchors.fill: parent
            anchors.margins: _gap
            spacing: _gap

            Repeater {
                model: [
                    { title: qsTr("Vehicle"), value: _activeVehicle ? qsTr("Vehicle %1").arg(_activeVehicle.id) : qsTr("Disconnected") },
                    { title: qsTr("Firmware"), value: _activeVehicle ? _activeVehicle.firmwareTypeString : "—" },
                    { title: qsTr("Airframe"), value: _activeVehicle ? _activeVehicle.vehicleTypeString : "—" },
                    { title: qsTr("Flight state"), value: !_activeVehicle || _linkLost ? "—" : _vehicleArmed ? qsTr("Armed") : qsTr("Disarmed") },
                    { title: qsTr("Parameters"), value: vehicleConfigView._parameterStatus }
                ]
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 0
                    QGCLabel {
                        Layout.fillWidth: true
                        text: modelData.title
                        color: qgcPal.textSecondary
                        elide: Text.ElideRight
                        font.pointSize: ScreenTools.smallFontPointSize
                    }
                    QGCLabel {
                        Layout.fillWidth: true
                        text: modelData.value
                        elide: Text.ElideRight
                        font.bold: true
                        ToolTip.visible: truncated && statusHover.hovered
                        ToolTip.text: text
                        HoverHandler { id: statusHover }
                    }
                }
            }
        }
    }
}
