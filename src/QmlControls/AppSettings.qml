import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.AppSettings

Rectangle {
    id:     settingsView
    color:  "transparent"
    z:      QGroundControl.zOrderTopMost

    readonly property real _defaultTextHeight:  ScreenTools.defaultFontPixelHeight
    readonly property real _defaultTextWidth:   ScreenTools.defaultFontPixelWidth
    readonly property real _horizontalMargin:   _defaultTextWidth / 2
    readonly property real _verticalMargin:     _defaultTextHeight / 2

    property bool _first: true
    property bool _commingFromRIDSettings: false
    property int  _selectedPageIndex: -1
    property int  _selectedSectionIndex: -1
    property var  _expandedPages: ({})  // pageIndex -> bool
    property int  _expandedRevision: 0  // bumped to trigger re-evaluation
    property string _searchQuery: ""
    property real   _fullListWidth: 0   // Button column width with no search active

    Binding on _fullListWidth {
        when: settingsView._searchQuery.trim() === ""
        value: buttonColumn.implicitWidth
        restoreMode: Binding.RestoreNone
    }

    function _setExpanded(pageIndex, value) {
        _expandedPages[pageIndex] = value
        _expandedRevision++
    }

    function _isExpanded(pageIndex) {
        void _expandedRevision  // create binding dependency
        return !!_expandedPages[pageIndex]
    }

    function _pageSections(entry) {
        return entry && typeof entry.sections === "function" ? entry.sections() : []
    }

    function _pageAvailable(entry) {
        if (!entry || entry.name === "Divider" ||
                (typeof entry.pageVisible === "function" && !entry.pageVisible())) {
            return false
        }

        var sections = _pageSections(entry)
        return sections.length === 0 || sections.some(function(section) { return section.visible })
    }

    function _sectionAvailable(sections, sectionIndex) {
        if (sectionIndex === -1) return true
        for (var i = 0; i < sections.length; i++) {
            if (sections[i].index === sectionIndex) return sections[i].visible
        }
        return false
    }

    // A divider shows only between two available pages. When consecutive dividers have no
    // available page between them, only the first one shows.
    function _dividerVisible(pageIndex) {
        if (_searchQuery.trim() !== "") {
            return false
        }

        let hasPageBefore = false
        for (let i = pageIndex - 1; i >= 0; i--) {
            let entry = settingsPagesModel.get(i)
            if (entry.name === "Divider") {
                return false
            }
            if (_pageAvailable(entry)) {
                hasPageBefore = true
                break
            }
        }
        if (!hasPageBefore) {
            return false
        }

        for (let j = pageIndex + 1; j < settingsPagesModel.count; j++) {
            if (_pageAvailable(settingsPagesModel.get(j))) {
                return true
            }
        }
        return false
    }

    // Search: returns array of matching section indices for a page, or empty if no match
    function _matchingSections(pageIndex) {
        var query = _searchQuery.toLowerCase().trim()
        if (query === "") return []  // empty = no filtering

        var entry = settingsPagesModel.get(pageIndex)
        if (!_pageAvailable(entry)) return []

        var sections = _pageSections(entry)
        var matches = []
        for (var i = 0; i < sections.length; i++) {
            if (!sections[i].visible) continue
            for (var j = 0; j < sections[i].searchTerms.length; j++) {
                if (sections[i].searchTerms[j].indexOf(query) !== -1) {
                    matches.push(sections[i].index)
                    break
                }
            }
        }
        return matches
    }

    // Does this page have any search matches? (or is search empty = show all)
    function _pageMatchesSearch(pageIndex) {
        if (_searchQuery.trim() === "") return true
        return _matchingSections(pageIndex).length > 0
    }

    function _navigateTo(pageIndex, sectionIndex) {
        var entry = settingsPagesModel.get(pageIndex)
        if (!entry || entry.name === "Divider") return
        if (!_pageAvailable(entry)) return
        if (!_sectionAvailable(_pageSections(entry), sectionIndex)) return

        var url = entry.url
        _selectedSectionIndex = sectionIndex

        if (_selectedPageIndex !== pageIndex) {
            _selectedPageIndex = pageIndex
            rightPanel.source = url
        }

        // Apply section filter after the page is loaded
        if (rightPanel.item && typeof rightPanel.item.sectionFilter !== "undefined") {
            rightPanel.item.sectionFilter = sectionIndex
        }
    }

    function _navigateToFirstAvailablePage() {
        for (var i = 0; i < settingsPagesModel.count; i++) {
            if (_pageAvailable(settingsPagesModel.get(i))) {
                _navigateTo(i, -1)
                return
            }
        }

        _selectedPageIndex = -1
        _selectedSectionIndex = -1
        rightPanel.source = ""
    }

    // settingsPage is the untranslated page name from SettingsPages.json
    function showSettingsPage(settingsPage) {
        for (var i = 0; i < settingsPagesModel.count; i++) {
            var entry = settingsPagesModel.get(i)
            if (entry && entry.nameKey === settingsPage) {
                _navigateTo(i, -1)
                break
            }
        }
    }

    // This need to block click event leakage to underlying map.
    DeadMouseArea {
        anchors.fill: parent
    }

    QGCPalette { id: qgcPal }

    Component.onCompleted: {
        if (globals.commingFromRIDIndicator) {
            globals.commingFromRIDIndicator = false
            showSettingsPage("Remote ID")
        }

        if (_selectedPageIndex === -1) {
            _navigateToFirstAvailablePage()
        }
    }

    Connections {
        target: rightPanel
        function onLoaded() {
            if (rightPanel.item && typeof rightPanel.item.sectionFilter !== "undefined") {
                rightPanel.item.sectionFilter = _selectedSectionIndex
            }
        }
    }

    SettingsPagesModel { id: settingsPagesModel }

    Rectangle {
        anchors.fill:       leftPanel
        anchors.margins:    -_horizontalMargin * 2
        color:              qgcPal.windowPanel
        border.color:       qgcPal.borderSubtle
        radius:             ScreenTools.panelBorderRadius
    }

    ColumnLayout {
        id:                 leftPanel
        width:              Math.max(buttonColumn.implicitWidth, _fullListWidth, ScreenTools.isMobile ? 0 : ScreenTools.defaultFontPixelWidth * 22)
        anchors.topMargin:  _verticalMargin * 1.5
        anchors.bottomMargin: _verticalMargin * 1.5
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        anchors.leftMargin: _horizontalMargin * 3
        anchors.left:       parent.left
        spacing:            _verticalMargin / 2

        QGCTextField {
            id:                 searchField
            objectName:         "settings_searchField"
            Layout.fillWidth:   true
            placeholderText:    qsTr("Search settings...")
            rightPadding:       _marginPadding + _helpLayoutWidth + (searchClearBtn.visible ? searchClearBtn.width + 6 : 0)

            onTextChanged: {
                settingsView._searchQuery = text
            }

            Rectangle {
                id:                     searchClearBtn
                anchors.right:          parent.right
                anchors.rightMargin:    ScreenTools.defaultFontPixelWidth * 0.45
                anchors.verticalCenter: parent.verticalCenter
                width:                  ScreenTools.defaultFontPixelHeight * 1.15
                height:                 width
                radius:                 width / 2
                visible:                searchField.text.length > 0
                color:                  searchClearMouse.containsMouse ? qgcPal.windowCard : "transparent"
                Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                QGCLabel {
                    anchors.centerIn: parent
                    text: "×"
                    color: qgcPal.textSecondary
                    font.bold: true
                }
                MouseArea {
                    id: searchClearMouse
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
            id:                 buttonList
            objectName:         "settings_buttonList"
            Layout.fillWidth:   true
            Layout.fillHeight:  true
            contentHeight:      buttonColumn.height + _verticalMargin
            flickableDirection:  Flickable.VerticalFlick
            clip:               true

        ColumnLayout {
            id:         buttonColumn
            width:      buttonList.width
            spacing:    0

            Repeater {
                id:     buttonRepeater
                model:  settingsPagesModel

                ColumnLayout {
                    id:     pageColumn
                    spacing: 0
                    Layout.fillWidth: true

                    required property int index
                    required property var model

                    property string pageName:    model.name ?? ""
                    property string pageUrl:     model.url ?? ""
                    property string pageIconUrl: model.iconUrl ?? ""
                    property var    pageVisible: model.pageVisible ?? function() { return true }
                    property var    pageSections: pageVisible() ? settingsView._pageSections(model) : []
                    property var    visiblePageSections: pageSections.filter(function(section) {
                        return section.visible
                    })
                    property bool pageAvailable: pageVisible() &&
                                                 (pageSections.length === 0 || visiblePageSections.length > 0)
                    property bool isSelected: settingsView._selectedPageIndex === index
                    property bool hasMultipleSections: visiblePageSections.length > 1
                    property bool isSearching: settingsView._searchQuery.trim() !== ""
                    property bool matchesSearch: pageAvailable && settingsView._pageMatchesSearch(index)
                    property bool isExpanded: hasMultipleSections && (isSearching ? matchesSearch : settingsView._isExpanded(index))

                    onPageSectionsChanged: {
                        let sections = pageSections ?? []
                        let visibleCount = sections.filter(function(section) { return section.visible }).length
                        if (isSelected && pageAvailable && settingsView._selectedSectionIndex !== -1 &&
                                (visibleCount <= 1 ||
                                 !settingsView._sectionAvailable(sections, settingsView._selectedSectionIndex))) {
                            settingsView._navigateTo(index, -1)
                        }
                    }

                    onPageAvailableChanged: {
                        if (isSelected && !pageAvailable) {
                            settingsView._navigateToFirstAvailablePage()
                        }
                    }

                    visible: {
                        if (pageName === "Divider") return settingsView._dividerVisible(index)
                        if (!pageAvailable) return false
                        if (isSearching) return matchesSearch
                        return true
                    }

                    SidebarDivider {
                        objectName: pageName === "Divider" ? "settingsDivider_" + index : ""
                        visible:    pageName === "Divider"
                    }

                    // Page button
                    SettingsButton {
                        Layout.fillWidth: true
                        objectName:    "settingsButton_" + (model.nameKey ?? pageName)
                        text:          pageName
                        icon.source:   pageIconUrl
                        expandable:    hasMultipleSections && !isSearching
                        expanded:      isExpanded
                        checked:       isSelected && settingsView._selectedSectionIndex === -1
                        visible:       pageName !== "Divider" && pageAvailable

                        onClicked: {
                            if (mainWindow.allowViewSwitch()) {
                                const wasSelected = pageColumn.isSelected
                                settingsView._navigateTo(index, -1)
                                if (hasMultipleSections && !isSearching) {
                                    // Toggle expand/collapse only when re-clicking the already-selected page
                                    if (wasSelected && isExpanded) {
                                        settingsView._setExpanded(index, false)
                                    } else if (!isExpanded) {
                                        settingsView._setExpanded(index, true)
                                    }
                                }
                            }
                        }

                        onToggleExpand: {
                            if (!mainWindow.allowViewSwitch()) {
                                return
                            }
                            var expanding = !isExpanded
                            settingsView._setExpanded(index, expanding)
                            if (!expanding && isSelected) {
                                settingsView._navigateTo(index, -1)
                            }
                        }
                    }

                    // Section sub-items (indented, shown when page is expanded)
                    Repeater {
                        model: isExpanded ? visiblePageSections : []

                        Button {
                            id:             sectionBtn
                            Layout.fillWidth: true
                            padding:        ScreenTools.defaultFontPixelWidth * 0.75
                            leftPadding:    ScreenTools.defaultFontPixelWidth
                            hoverEnabled:   !ScreenTools.isMobile

                            property int sectionIndex: modelData.index
                            property bool sectionChecked: pageColumn.isSelected && settingsView._selectedSectionIndex === sectionIndex
                            property bool sectionMatchesSearch: {
                                if (!pageColumn.isSearching) return true
                                var matches = settingsView._matchingSections(pageColumn.index)
                                return matches.indexOf(sectionIndex) !== -1
                            }
                            property color textColor: qgcPal.textPrimary
                            visible: sectionMatchesSearch

                            background: Rectangle {
                                color:          sectionBtn.sectionChecked || sectionBtn.pressed ? qgcPal.accentSubtle : (sectionBtn.enabled && sectionBtn.hovered ? qgcPal.windowCard : "transparent")
                                border.width:   1
                                border.color:   sectionBtn.sectionChecked || sectionBtn.pressed ? qgcPal.accent : "transparent"
                                radius:         ScreenTools.defaultBorderRadius
                                Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                                Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            }

                            contentItem: QGCLabel {
                                text:  modelData.name
                                color: sectionBtn.textColor
                                font.pointSize: ScreenTools.defaultFontPointSize * 0.9
                                horizontalAlignment: Text.AlignLeft
                            }

                            onClicked: {
                                if (mainWindow.allowViewSwitch()) {
                                    settingsView._navigateTo(pageColumn.index, sectionIndex)
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: ScreenTools.defaultFontPixelHeight * 1.5
                spacing: ScreenTools.defaultFontPixelHeight * 0.5
                visible: {
                    if (settingsView._searchQuery.trim() === "") return false
                    for (let i = 0; i < buttonRepeater.count; i++) {
                        const item = buttonRepeater.itemAt(i)
                        if (item && item.pageName !== "Divider" && item.matchesSearch) return false
                    }
                    return true
                }

                QGCLabel {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    color: qgcPal.textSecondary
                    text: qsTr("未找到匹配的设置项")
                }

                QGCButton {
                    Layout.alignment: Qt.AlignHCenter
                    small: true
                    text: qsTr("清空搜索")
                    onClicked: {
                        searchField.text = ""
                        searchField.forceActiveFocus()
                    }
                }
            }
        }
    }
    }

    //-- Panel Contents
    Loader {
        id:                     rightPanel
        objectName:             "settings_rightPanel"
        anchors.leftMargin:     _horizontalMargin * 4
        anchors.rightMargin:    _horizontalMargin
        anchors.topMargin:      _verticalMargin
        anchors.bottomMargin:   _verticalMargin
        anchors.left:           leftPanel.right
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom

        NumberAnimation {
            id:             rightPanelFadeIn
            target:         rightPanel.item
            property:       "opacity"
            from:           0
            to:             1
            duration:       ScreenTools.motionDurationFast
            easing.type:    ScreenTools.motionEasingEnter
        }

        onLoaded: {
            if (item && !ScreenTools.reducedMotion) {
                item.opacity = 0
                rightPanelFadeIn.target = item
                rightPanelFadeIn.restart()
            }
        }
    }
}
