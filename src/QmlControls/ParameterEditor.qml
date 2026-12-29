import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

Item {
    id:         _root

    property Fact   _editorDialogFact: Fact { }
    property int    _rowHeight:         ScreenTools.defaultFontPixelHeight * 2
    property int    _rowWidth:          10 // Dynamic adjusted at runtime
    property bool   _searchFilter:      searchText.text.trim() != "" || controller.showModifiedOnly || controller.showFavoritesOnly  ///< true: showing results of search
    property var    _searchResults      ///< List of parameter names from search results
    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _showRCToParam:     _activeVehicle.px4Firmware
    property var    _appSettings:       QGroundControl.settingsManager.appSettings
    property var    _controller:        controller
    property var    _favorites:         controller.favoriteParameterNames
    property real   _margins:           ScreenTools.defaultFontPixelHeight / 2
    property string highlightedParamName: ""

    readonly property real _fixedColsWidth: ScreenTools.defaultFontPixelWidth * (5.8 + 24 + 20)

    function _colWidth(col) {
        if (col === 0) return ScreenTools.defaultFontPixelWidth * 5.8
        if (col === 1) return ScreenTools.defaultFontPixelWidth * 24
        if (col === 2) return ScreenTools.defaultFontPixelWidth * 20
        return Math.max(ScreenTools.defaultFontPixelWidth * 26, tableView.width - _fixedColsWidth - 2)
    }

    function _displayGroupName(rawName) {
        return controller.localizedGroupName(rawName)
    }

    function focusParameter(paramName) {
        const clean = String(paramName || "").trim()
        highlightedParamName = clean
        searchText.text = clean
        controller.searchText = clean
        forceLayoutTimer.restart()
    }

    ParameterEditorController {
        id: controller
    }

    Timer {
        id:         clearTimer
        interval:   100;
        running:    false;
        repeat:     false
        onTriggered: {
            searchText.text = ""
            controller.searchText = ""
        }
    }

    QGCMenu {
        id:                 toolsMenu
        QGCMenuItem {
            text:           qsTr("Refresh")
            onTriggered:	controller.refresh()
        }
        QGCMenuItem {
            text:           qsTr("Reset all to firmware's defaults")
            onTriggered:    QGroundControl.showMessageDialog(_root, qsTr("Reset All"),
                                                         qsTr("Select Reset to reset all parameters to their defaults.\n\nNote that this will also completely reset everything, including UAVCAN nodes, all vehicle settings, setup and calibrations."),
                                                         Dialog.Cancel | Dialog.Reset,
                                                         function() { controller.resetAllToDefaults() })
        }
        QGCMenuItem {
            text:           qsTr("Reset to vehicle's configuration defaults")
            visible:        !_activeVehicle.apmFirmware
            onTriggered:    QGroundControl.showMessageDialog(_root, qsTr("Reset All"),
                                                         qsTr("Select Reset to reset all parameters to the vehicle's configuration defaults."),
                                                         Dialog.Cancel | Dialog.Reset,
                                                         function() { controller.resetAllToVehicleConfiguration() })
        }
        QGCMenuSeparator { }
        QGCMenuItem {
            objectName:     "parameterEditor_toolLoadFromFile"
            text:           qsTr("Load from file for review...")
            onTriggered: {
                fileDialog.title =          qsTr("Load Parameters")
                fileDialog.openForLoad()
            }
        }
        QGCMenuItem {
            text:           qsTr("Save to file...")
            onTriggered: {
                fileDialog.title =          qsTr("Save Parameters")
                fileDialog.openForSave()
            }
        }
        QGCMenuSeparator { }
        QGCMenuItem {
            text:           qsTr("Clear all favorites")
            onTriggered:    controller.clearAllFavorites()
        }
        QGCMenuSeparator { visible: _showRCToParam }
        QGCMenuItem {
            text:           qsTr("Clear all RC to Param")
            onTriggered:	_activeVehicle.clearAllParamMapRC()
            visible:        _showRCToParam
        }
        QGCMenuSeparator { }
        QGCMenuItem {
            text:           qsTr("Reboot Vehicle")
            onTriggered:    QGroundControl.showMessageDialog(_root, qsTr("Reboot Vehicle"),
                                                         qsTr("Select Ok to reboot vehicle."),
                                                         Dialog.Cancel | Dialog.Ok,
                                                         function() { _activeVehicle.rebootVehicle() })
        }
    }


    QGCFileDialog {
        id:             fileDialog
        folder:         _appSettings.parameterSavePath
        nameFilters:    [ qsTr("Parameter Files") + " (*.%1)".arg(_appSettings.parameterFileExtension), qsTr("Mission Planner Files") + " (*.param)", fileDialog.allFilesFilter ]

        onAcceptedForSave: (file) => {
            controller.saveToFile(file)
            close()
        }

        onAcceptedForLoad: (file) => {
            close()
            if (controller.buildDiffFromFile(file)) {
                parameterDiffDialogFactory.open()
            }
        }
    }

    QGCPopupDialogFactory {
        id: editorDialogFactory

        dialogComponent: editorDialogComponent
    }

    Component {
        id: editorDialogComponent

        ParameterEditorDialog {
            fact:           _editorDialogFact
            showRCToParam:  _showRCToParam
        }
    }

    QGCPopupDialogFactory {
        id: parameterDiffDialogFactory

        dialogComponent: parameterDiffDialog
    }

    Component {
        id: parameterDiffDialog

        ParameterDiffDialog {
            paramController: _controller
        }
    }

    RowLayout {
        id:             header
        anchors.left:   parent.left
        anchors.right:  parent.right

        RowLayout {
            Layout.alignment:   Qt.AlignLeft
            spacing:            ScreenTools.defaultFontPixelWidth

            QGCTextField {
                id:                     searchText
                implicitWidth:          ScreenTools.defaultFontPixelWidth * 26
                placeholderText:        qsTr("搜索参数名 / 中英文描述…")
                onDisplayTextChanged:   controller.searchText = displayText
            }

            QGCButton {
                text: qsTr("Clear")
                onClicked: {
                    if(ScreenTools.isMobile) {
                        Qt.inputMethod.hide();
                    }
                    clearTimer.start()
                }
            }

            QGCCheckBox {
                text:       qsTr("Hide read-only")
                checked:    controller.hideReadOnly
                onClicked:  controller.hideReadOnly = checked
            }
        }

        RowLayout {
            Layout.alignment:   Qt.AlignRight
            spacing:            ScreenTools.defaultFontPixelWidth * 0.8

            // Instant 3-state language toggle (0 ms offline overlay switch)
            Rectangle {
                id: descModePill
                objectName: "parameterEditor_descModePill"
                implicitWidth: modeRow.implicitWidth + 4
                implicitHeight: modeRow.implicitHeight + 4
                radius: height / 2
                color: qgcPal.windowCard
                border.width: 1
                border.color: qgcPal.borderSubtle

                Row {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { key: "zh", label: "中文" },
                            { key: "en", label: "EN" },
                            { key: "bi", label: "双语" }
                        ]

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: controller.descriptionMode === modelData.key
                            objectName: "parameterEditor_mode_" + modelData.key
                            width: modeLbl.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.4
                            height: ScreenTools.defaultFontPixelHeight * 1.55
                            radius: height / 2
                            color: selected ? qgcPal.accentSubtle : "transparent"
                            border.width: selected ? 1 : 0
                            border.color: selected ? qgcPal.brandAccent : "transparent"

                            QGCLabel {
                                id: modeLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pointSize: ScreenTools.smallFontPointSize
                                font.bold: selected
                                color: selected ? qgcPal.textPrimary : qgcPal.textSecondary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: controller.descriptionMode = modelData.key
                            }
                        }
                    }
                }
            }

            QGCButton {
                objectName:         "parameterEditor_toolsButton"
                text:               qsTr("Tools")
                onClicked:          toolsMenu.popup()
            }
        }
    }

    QGCGroupBox {
        anchors.left:       parent.left
        anchors.right:      parent.right
        anchors.top:        header.bottom
        anchors.topMargin:  _margins
        anchors.bottom:     parent.bottom
        showDividers:       false
        contentSpacing:     0

        onCurrentIndexChanged: {
            controller.showModifiedOnly  = (currentIndex === 1)
            controller.showFavoritesOnly = (currentIndex === 2)
        }

        QGCGroupBoxTab { title: qsTr("Full List") }
        QGCGroupBoxTab { title: qsTr("Modified") }
        QGCGroupBoxTab { title: qsTr("Favorites") }

        Item {
            Layout.fillWidth:   true
            Layout.fillHeight:  true

            /// Group buttons
            QGCFlickable {
                id :                groupScroll
                width:              ScreenTools.defaultFontPixelWidth * 29
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                clip:               true
                pixelAligned:       true
                contentHeight:      groupedViewCategoryColumn.height
                flickableDirection: Flickable.VerticalFlick
                visible:            !_searchFilter

                ColumnLayout {
                    id:             groupedViewCategoryColumn
                    anchors.left:   parent.left
                    anchors.right:  parent.right
                    spacing:        Math.ceil(ScreenTools.defaultFontPixelHeight * 0.25)

                    Repeater {
                        model: controller.categories

                        Column {
                            Layout.fillWidth:   true
                            spacing:            Math.ceil(ScreenTools.defaultFontPixelHeight * 0.25)


                            SectionHeader {
                                id:             categoryHeader
                                anchors.left:   parent.left
                                anchors.right:  parent.right
                                text:           { void controller.descriptionMode; return _root._displayGroupName(object.name) }
                                checked:        object == controller.currentCategory

                                onCheckedChanged: {
                                    if (checked) {
                                        controller.currentCategory  = object
                                    }
                                }
                            }

                            Repeater {
                                model: categoryHeader.checked ? object.groups : 0

                                QGCButton {
                                    width:          groupScroll.width - ScreenTools.defaultFontPixelWidth * 0.4
                                    text:           { void controller.descriptionMode; return _root._displayGroupName(object.name) }
                                    height:         _rowHeight
                                    checked:        object == controller.currentGroup
                                    autoExclusive:  true

                                    onClicked: {
                                        if (!checked) _rowWidth = 10
                                        checked = true
                                        controller.currentGroup = object
                                    }
                                }
                            }
                        }
                    }
                }
            }

            HorizontalHeaderView {
                id:                 headerView
                anchors.left:       tableView.left
                anchors.right:      tableView.right
                anchors.top:        parent.top
                syncView:           tableView
                clip:               true

                delegate: Rectangle {
                    implicitWidth:  _root._colWidth(column)
                    implicitHeight: headerLabel.contentHeight + ScreenTools.defaultFontPixelHeight * 0.5
                    color:          qgcPal.windowCard

                    QGCLabel {
                        id:                     headerLabel
                        anchors.left:           parent.left
                        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text:                   display
                        font.bold:              true
                    }

                    // Top border
                    Rectangle {
                        anchors.top:    parent.top
                        width:          parent.width
                        height:         1
                        color:          qgcPal.borderSubtle
                    }

                    // Left border
                    Rectangle {
                        anchors.left:   parent.left
                        height:         parent.height
                        width:          1
                        color:          qgcPal.borderSubtle
                    }

                    // Right border (last column only)
                    Rectangle {
                        anchors.right:  parent.right
                        height:         parent.height
                        width:          1
                        color:          qgcPal.borderSubtle
                        visible:        column == 3
                    }

                    // Bottom border
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width:          parent.width
                        height:         1
                        color:          qgcPal.borderSubtle
                    }
                }
            }

            TableView {
                id:                 tableView
                anchors.leftMargin: ScreenTools.defaultFontPixelWidth
                anchors.top:        headerView.bottom
                anchors.bottom:     parent.bottom
                anchors.left:       _searchFilter ? parent.left : groupScroll.right
                anchors.right:      parent.right
                columnSpacing:      0
                rowSpacing:         0
                model:              controller.parameters
                contentWidth:       width
                clip:               true

                // Qt is supposed to adjust column widths automatically when larger widths come into view.
                // But it doesn't work. So we have to do it force a layout manually when we scroll.
                Timer {
                    id:             forceLayoutTimer
                    interval:       500
                    repeat:         false
                    onTriggered:    tableView.forceLayout()
                }

                onTopRowChanged: forceLayoutTimer.start()
                onWidthChanged:  forceLayoutTimer.start()
                onModelChanged: {
                    positionViewAtRow(0, TableView.AlignLeft | TableView.AlignTop)
                    forceLayoutTimer.start()
                }

                delegate: Rectangle {
                    objectName:     column === 1 && fact ? ("parameterRow_" + fact.name) : ""
                    readonly property bool _isAiHighlighted: fact && _root.highlightedParamName !== ""
                        && fact.name.toUpperCase() === _root.highlightedParamName.toUpperCase()
                    implicitWidth:  _root._colWidth(column)
                    implicitHeight: Math.max(ScreenTools.defaultFontPixelHeight * 1.9, label.contentHeight + ScreenTools.defaultFontPixelHeight * 0.5)
                    color:          _isAiHighlighted ? Qt.rgba(qgcPal.brandAccent.r, qgcPal.brandAccent.g, qgcPal.brandAccent.b, 0.22)
                                                     : (row % 2 === 0 ? "transparent" : qgcPal.windowCard)
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                    clip:           true

                    // Bottom grid line
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width:          parent.width
                        height:         1
                        color:          qgcPal.borderSubtle
                    }

                    // Left grid line
                    Rectangle {
                        anchors.left:   parent.left
                        height:         parent.height
                        width:          1
                        color:          qgcPal.borderSubtle
                    }

                    // Right grid line (last column only)
                    Rectangle {
                        anchors.right:  parent.right
                        height:         parent.height
                        width:          1
                        color:          qgcPal.borderSubtle
                        visible:        column == 3
                    }

                    QGCCheckBox {
                        visible:                column === 0
                        anchors.centerIn:       parent
                        checked:                _root._favorites.indexOf(fact.name) >= 0
                        z:                      1
                        onClicked:              controller.toggleFavorite(fact.name)
                    }

                    Row {
                        id:                     nameRow
                        visible:                column === 1
                        anchors.left:           parent.left
                        anchors.leftMargin:     ScreenTools.defaultFontPixelWidth / 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing:               lockIcon.visible ? ScreenTools.defaultFontPixelWidth / 3 : 0

                        QGCLabel {
                            text:               column === 1 ? display : ""
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        QGCColoredImage {
                            id:                 lockIcon
                            visible:            fact.readOnly
                            source:             "qrc:/InstrumentValueIcons/lock-closed.svg"
                            color:              qgcPal.textPrimary
                            width:              ScreenTools.defaultFontPixelHeight * 0.8
                            height:             width
                            sourceSize.width:   width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    QGCLabel {
                        id:                 label
                        visible:            column !== 0 && column !== 1
                        anchors.left:       parent.left
                        anchors.right:      parent.right
                        anchors.leftMargin: ScreenTools.defaultFontPixelWidth / 2
                        anchors.rightMargin: ScreenTools.defaultFontPixelWidth / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text:               column == 2 ? col1String() : display
                        color:              column == 2 && fact.defaultValueAvailable && !fact.valueEqualsDefault ? qgcPal.modifiedParamValue : qgcPal.textPrimary
                        font.bold:          column == 2 && fact.defaultValueAvailable && !fact.valueEqualsDefault
                        maximumLineCount:   1
                        elide:              Text.ElideRight

                        function col1String() {
                            void controller.descriptionMode
                            if (fact.enumStrings.length === 0) {
                                return fact.valueString + " " + fact.units
                            }
                            if (fact.bitmaskStrings.length != 0) {
                                return controller.localizedSelectedBitmaskStrings(fact).join(',')
                            }
                            return controller.localizedEnumStringValue(fact)
                        }
                    }

                    QGCMouseArea {
                        id:           cellMouse
                        anchors.fill: parent
                        visible:      column !== 0
                        hoverEnabled: column === 3
                        onClicked: mouse => {
                            _editorDialogFact = fact
                            editorDialogFactory.open()
                        }
                    }

                    ToolTip.visible: column === 3 && cellMouse.containsMouse && label.truncated
                    ToolTip.delay:   400
                    ToolTip.text:    column === 3 ? String(display) : ""
                }
            }
        }
    }
}
