import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

QGCPopupDialog {
    id:         root
    title:      fact.componentId > 0 ? fact.name : qsTr("Value Editor")

    buttons:    _readOnlyDisplay ? Dialog.Close : (Dialog.Save | Dialog.Cancel)

    property Fact   fact
    property bool   showRCToParam:  false

    property real   _editFieldWidth:            ScreenTools.defaultFontPixelWidth * 22
    property bool   _editingParameter:          fact.componentId != 0
    property bool   _allowForceSave:            QGroundControl.corePlugin.showAdvancedUI && _editingParameter
    property bool   _allowDefaultReset:         fact.defaultValueAvailable
    property bool   _showCombo:                 fact.enumStrings.length !== 0 && fact.bitmaskStrings.length === 0
    property bool   _readOnlyDisplay:           fact.readOnly && !forceEdit.checked
    property bool   _allowForceEdit:            fact.readOnly && _allowForceSave
    property real   _rowSpacing:                ScreenTools.defaultFontPixelHeight / 2
    property real   _columnSpacing:             ScreenTools.defaultFontPixelWidth
    property bool   _syncingCombo:              false
    property bool   _showAiExplain:             false
    property bool   _showModelPicker:           false

    readonly property var    _ai:               (typeof aiChatManager !== "undefined" && aiChatManager !== null) ? aiChatManager : null
    readonly property var    _aiSettings:       (typeof smartGCSAiSettings !== "undefined" && smartGCSAiSettings !== null) ? smartGCSAiSettings : null
    readonly property string _locStatus:        controller.localizationStatus(fact)
    readonly property string _shortText:        { void controller.descriptionMode; return controller.localizedShortDescription(fact) }
    readonly property string _longText:         { void controller.descriptionMode; return controller.localizedLongDescription(fact) }
    readonly property var    _enumLabels:       { void controller.descriptionMode; return controller.localizedEnumStrings(fact) }
    readonly property var    _bitmaskLabels:    { void controller.descriptionMode; return controller.localizedBitmaskStrings(fact) }
    readonly property bool   _longDescriptionAvailable: _longText !== ""
    readonly property bool   _aiMatchesFact:    _ai !== null && _ai.explainParamName === fact.name

    ParameterEditorController { id: controller; }

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    onClosed: {
        if (_ai && _ai.explainBusy) {
            _ai.cancelExplain()
        }
    }

    onAccepted: {
        if (_readOnlyDisplay) return
        if (bitmaskColumn.visible && !manualEntry.checked) {
            fact.value = bitmaskValue();
            fact.valueChanged(fact.value)
        } else if (factCombo.visible && !manualEntry.checked) {
            fact.enumIndex = factCombo.currentIndex
        } else {
            var errorString = fact.validate(valueField.text, forceSave.checked)
            if (errorString === "") {
                fact.value = valueField.text
                fact.valueChanged(fact.value)
            } else {
                validationError.text = errorString
                if (_allowForceSave) {
                    forceSave.visible = true
                }
                preventClose = true
            }
        }
    }

    function bitmaskValue() {
        var value = 0;
        for (var i = 0; i < fact.bitmaskValues.length; ++i) {
            var checkbox = bitmaskRepeater.itemAt(i)
            if (checkbox.checked) {
                value |= fact.bitmaskValues[i];
            }
        }
        return value
    }

    Component.onCompleted: {
        valueField.text = fact.valueString
    }

    ColumnLayout {
        width:      Math.min(mainWindow.width * .78, Math.max(ScreenTools.defaultFontPixelWidth * 68, editRow.width))
        spacing:    _rowSpacing

        // Top localization status + instant 3-state switch + AI explain actions
        RowLayout {
            Layout.fillWidth: true
            spacing: ScreenTools.defaultFontPixelWidth * 0.6

            Rectangle {
                implicitWidth: statusBadgeLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.2
                implicitHeight: statusBadgeLabel.implicitHeight + 6
                radius: height / 2
                color: root._locStatus === "zh" ? Qt.rgba(qgcPal.successText.r, qgcPal.successText.g, qgcPal.successText.b, 0.14)
                     : root._locStatus === "stale" ? Qt.rgba(qgcPal.warningText.r, qgcPal.warningText.g, qgcPal.warningText.b, 0.14)
                     : qgcPal.windowCard
                border.width: 1
                border.color: root._locStatus === "zh" ? qgcPal.successText
                            : root._locStatus === "stale" ? qgcPal.warningText
                            : qgcPal.borderSubtle

                QGCLabel {
                    id: statusBadgeLabel
                    anchors.centerIn: parent
                    font.pointSize: ScreenTools.smallFontPointSize
                    color: root._locStatus === "zh" ? qgcPal.successText
                         : root._locStatus === "stale" ? qgcPal.warningText
                         : qgcPal.textSecondary
                    text: root._locStatus === "zh"
                          ? (controller.descriptionMode === "en" ? "英文原文" : "已校对中文")
                          : (root._locStatus === "stale" ? "原文已更新·已回退英文" : "暂无本地中文·显示英文")
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: dlgModeRow.implicitWidth + 4
                implicitHeight: dlgModeRow.implicitHeight + 4
                radius: height / 2
                color: qgcPal.windowCard
                border.width: 1
                border.color: qgcPal.borderSubtle

                Row {
                    id: dlgModeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { key: "zh", label: "中" },
                            { key: "en", label: "EN" },
                            { key: "bi", label: "双语" }
                        ]

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: controller.descriptionMode === modelData.key
                            objectName: "paramDialog_mode_" + modelData.key
                            width: dlgModeLbl.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.1
                            height: ScreenTools.defaultFontPixelHeight * 1.45
                            radius: height / 2
                            color: selected ? qgcPal.accentSubtle : "transparent"
                            border.width: selected ? 1 : 0
                            border.color: selected ? qgcPal.brandAccent : "transparent"

                            QGCLabel {
                                id: dlgModeLbl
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
                objectName: "paramDialog_aiExplainButton"
                visible: root._ai !== null && root._editingParameter
                text: (root._aiMatchesFact && root._ai.explainBusy) ? "取消解析"
                     : ((root._aiMatchesFact && root._ai.explainText !== "") ? "重新解析" : "AI 解析")
                onClicked: {
                    if (!root._ai) return
                    root._showAiExplain = true
                    if (root._aiMatchesFact && root._ai.explainBusy) {
                        root._ai.cancelExplain()
                    } else {
                        const force = root._aiMatchesFact && root._ai.explainText !== ""
                        root._ai.explainParameter(fact.name, force, controller.enHash(fact))
                    }
                }
            }
        }

        QGCLabel {
            Layout.fillWidth:   true
            wrapMode:           Text.WordWrap
            text:               forceEdit.checked
                                    ? qsTr("Warning: This parameter is read-only. Force edit is enabled.")
                                    : qsTr("This parameter is read-only and cannot be modified.")
            color:              forceEdit.checked ? qgcPal.warningText : qgcPal.textPrimary
            visible:            fact.readOnly
        }

        QGCLabel {
            id:                 validationError
            Layout.fillWidth:   true
            wrapMode:           Text.WordWrap
            color:              qgcPal.errorText
            visible:            text !== ""
        }

        RowLayout {
            id:         editRow
            spacing:    _columnSpacing
            visible:    !_readOnlyDisplay

            QGCTextField {
                id:                 valueField
                width:              _editFieldWidth
                unitsLabel:         fact.units
                showUnits:          fact.units != ""
                focus:              visible
                inputMethodHints:   (fact.typeIsString || ScreenTools.isiOS) ? // iOS numeric keyboard has no done button, we can't use it
                                        Qt.ImhNone :
                                        Qt.ImhFormattedNumbersOnly  // Forces use of virtual numeric keyboard
                visible:            !_showCombo || manualEntry.checked
            }

            QGCComboBox {
                id:             factCombo
                width:          _editFieldWidth
                model:          root._enumLabels
                sizeToContents: true
                visible:        _showCombo
                focus:          visible

                Component.onCompleted: {
                    // We can't bind directly to fact.enumIndex since that would add an unknown value
                    // if there are no enum strings.
                    if (_showCombo) {
                        root._syncingCombo = true
                        currentIndex = fact.enumIndex
                        root._syncingCombo = false
                    }
                }

                onModelChanged: {
                    if (_showCombo) {
                        root._syncingCombo = true
                        currentIndex = fact.enumIndex
                        root._syncingCombo = false
                    }
                }

                onCurrentIndexChanged: {
                    if (!root._syncingCombo && currentIndex >= 0 && currentIndex < fact.enumValues.length) {
                        valueField.text = fact.enumValues[currentIndex]
                    }
                }
            }

            QGCButton {
                visible:    _allowDefaultReset
                text:       qsTr("Reset To Default")

                onClicked: {
                    fact.value = fact.defaultValue
                    fact.valueChanged(fact.value)
                    close()
                }
            }
        }

        QGCLabel {
            visible:    _readOnlyDisplay
            text:       qsTr("Value: ") + fact.valueString + (fact.units != "" ? (" " + fact.units) : "")
        }

        Column {
            id:         bitmaskColumn
            spacing:    _rowSpacing
            visible:    fact.bitmaskStrings.length > 0 && !_readOnlyDisplay

            Repeater {
                id:     bitmaskRepeater
                model:  root._bitmaskLabels

                delegate : QGCCheckBox {
                    text : modelData
                    checked : fact.value & fact.bitmaskValues[index]

                    onClicked: {
                        valueField.text = bitmaskValue()
                    }
                }
            }
        }

        QGCLabel {
            Layout.fillWidth:   true
            wrapMode:           Text.WordWrap
            visible:            !longDescriptionLabel.visible
            text:               root._shortText
        }

        QGCLabel {
            id:                 longDescriptionLabel
            Layout.fillWidth:   true
            wrapMode:           Text.WordWrap
            visible:            root._longDescriptionAvailable
            text:               root._longText
        }

        // Inline streaming AI analysis card (uses customer's own configured API + local cache)
        Rectangle {
            id: aiExplainCard
            objectName: "paramDialog_aiExplainCard"
            Layout.fillWidth: true
            visible: root._showAiExplain && root._aiMatchesFact
            implicitHeight: aiExplainCol.implicitHeight + ScreenTools.defaultFontPixelHeight * 1.1
            radius: ScreenTools.defaultBorderRadius * 1.5
            color: qgcPal.windowCard
            border.width: 1
            border.color: (root._ai && root._ai.explainError !== "") ? qgcPal.warningText : qgcPal.brandAccent

            ColumnLayout {
                id: aiExplainCol
                anchors.fill: parent
                anchors.margins: ScreenTools.defaultFontPixelHeight * 0.55
                spacing: ScreenTools.defaultFontPixelHeight * 0.35

                RowLayout {
                    Layout.fillWidth: true
                    spacing: ScreenTools.defaultFontPixelWidth * 0.6

                    QGCLabel {
                        text: "AI 参谋解析"
                        font.bold: true
                        font.pointSize: ScreenTools.smallFontPointSize
                        color: qgcPal.brandAccent
                    }

                    // Active model chip (click to pick a fast model or type a custom model inline)
                    Rectangle {
                        objectName: "paramDialog_modelChip"
                        visible: root._aiSettings !== null
                        implicitWidth: modelChipLbl.implicitWidth + 14
                        implicitHeight: modelChipLbl.implicitHeight + 4
                        radius: height / 2
                        color: modelChipMouse.containsMouse ? qgcPal.accentSubtle : qgcPal.windowInset
                        border.width: 1
                        border.color: root._showModelPicker ? qgcPal.brandAccent : qgcPal.borderSubtle
                        QGCLabel {
                            id: modelChipLbl
                            anchors.centerIn: parent
                            font.pointSize: ScreenTools.smallFontPointSize * 0.92
                            color: qgcPal.textSecondary
                            text: (root._aiSettings ? root._aiSettings.paramExplainEffectiveModel : "") + (root._showModelPicker ? " ▴" : " ▾")
                        }
                        MouseArea {
                            id: modelChipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._showModelPicker = !root._showModelPicker
                        }
                    }

                    QGCLabel {
                        visible: root._ai !== null && root._ai.explainDurationText !== ""
                        text: root._ai ? root._ai.explainDurationText : ""
                        font.pointSize: ScreenTools.smallFontPointSize
                        color: (root._ai && root._ai.explainCached) ? qgcPal.successText : qgcPal.textSecondary
                    }

                    Item { Layout.fillWidth: true }

                    QGCLabel {
                        visible: root._ai !== null && root._ai.explainText !== ""
                        text: "继续问 AI →"
                        font.pointSize: ScreenTools.smallFontPointSize
                        color: qgcPal.brandAccent
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root._ai) {
                                    root._ai.askFollowUpAboutParameter(fact.name)
                                }
                                root.close()
                            }
                        }
                    }
                }

                // Inline quick model selector (uses customer's own API; no page jump required)
                ColumnLayout {
                    id: quickModelBar
                    objectName: "paramDialog_quickModelBar"
                    Layout.fillWidth: true
                    visible: root._showModelPicker && root._aiSettings !== null
                    spacing: 6

                    Flow {
                        Layout.fillWidth: true
                        spacing: 5
                        Repeater {
                            model: [
                                { label: "跟随主对话", val: "" },
                                { label: "gpt-4o-mini", val: "gpt-4o-mini" },
                                { label: "deepseek-chat", val: "deepseek-chat" },
                                { label: "qwen-turbo", val: "qwen-turbo" },
                                { label: "gemini-2.5-flash", val: "gemini-2.5-flash" },
                                { label: "glm-4-flash", val: "glm-4-flash" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: root._aiSettings && root._aiSettings.paramExplainModel === modelData.val
                                implicitWidth: pmLbl.implicitWidth + 14
                                implicitHeight: pmLbl.implicitHeight + 6
                                radius: height / 2
                                color: active ? qgcPal.accentSubtle : qgcPal.windowInset
                                border.width: 1
                                border.color: active ? qgcPal.brandAccent : qgcPal.borderSubtle
                                QGCLabel {
                                    id: pmLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    font.pointSize: ScreenTools.smallFontPointSize * 0.9
                                    color: active ? qgcPal.textPrimary : qgcPal.textSecondary
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!root._aiSettings) return
                                        root._aiSettings.setParamExplainModel(modelData.val)
                                        customExplainModelField.text = modelData.val
                                        root._showModelPicker = false
                                        if (root._ai) {
                                            root._ai.explainParameter(fact.name, false, controller.enHash(fact))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        QGCTextField {
                            id: customExplainModelField
                            Layout.fillWidth: true
                            placeholderText: "自定义模型名（留空 = 跟随主对话）"
                            text: root._aiSettings ? root._aiSettings.paramExplainModel : ""
                            onAccepted: applyCustomExplainModel()
                        }
                        QGCButton {
                            text: "应用"
                            onClicked: applyCustomExplainModel()
                        }
                        function applyCustomExplainModel() {
                            if (!root._aiSettings) return
                            root._aiSettings.setParamExplainModel(customExplainModelField.text.trim())
                            root._showModelPicker = false
                            if (root._ai) {
                                root._ai.explainParameter(fact.name, false, controller.enHash(fact))
                            }
                        }
                    }
                }

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    visible: root._ai !== null && root._ai.explainError !== ""
                    color: qgcPal.warningText
                    font.pointSize: ScreenTools.smallFontPointSize
                    text: root._ai ? root._ai.explainError : ""
                }

                QGCButton {
                    visible: root._ai !== null && root._ai.explainError.indexOf("尚未配置") >= 0
                    text: "前往配置 AI 助手"
                    onClicked: {
                        if (root._ai) root._ai.setSidebarOpen(true)
                        root.close()
                    }
                }

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    visible: root._ai !== null && (root._ai.explainText !== "" || root._ai.explainBusy)
                    font.pointSize: ScreenTools.smallFontPointSize
                    text: root._ai ? (root._ai.explainText !== "" ? root._ai.explainText : "正在快速解析…") : ""
                }
            }
        }

        RowLayout {
            spacing: _columnSpacing

            QGCLabel {
                id:         minValueDisplay
                text:       qsTr("Min: ") + fact.minString
                visible:    !fact.minIsDefaultForType
            }

            QGCLabel {
                text:       qsTr("Max: ") + fact.maxString
                visible:    !fact.maxIsDefaultForType
            }

            QGCLabel {
                text:       qsTr("Default: ") + fact.defaultValueString
                visible:    _allowDefaultReset
            }
        }

        QGCLabel {
            visible:    fact.vehicleRebootRequired
            text:       qsTr("Vehicle reboot required after change")
        }

        QGCLabel {
            visible:    fact.qgcRebootRequired
            text:       qsTr("Application restart required after change")
        }

        QGCLabel {
            Layout.fillWidth:   true
            wrapMode:   Text.WordWrap
            text:       qsTr("Warning: Modifying values while vehicle is in flight can lead to vehicle instability and possible vehicle loss. ") +
                        qsTr("Make sure you know what you are doing and double-check your values before Save!")
            visible:    fact.componentId != -1 && !_readOnlyDisplay
        }

        QGCCheckBox {
            id:         forceSave
            visible:    false
            text:       qsTr("Force save (dangerous!)")
        }

        QGCCheckBox {
            id:         advancedCheckbox
            text:       qsTr("Advanced settings")
            visible:    _allowForceEdit || (!_readOnlyDisplay && (showRCToParam || factCombo.visible || bitmaskColumn.visible))
        }

        // Force-edit escape hatch for read-only params. Nested under the
        // Advanced settings checkbox so it is never shown without opt-in.
        QGCCheckBox {
            id:         forceEdit
            visible:    _allowForceEdit && advancedCheckbox.checked
            text:       qsTr("Force edit read-only param")

            // Re-lock the param if Advanced settings is unchecked, so edit
            // mode can never persist without the Advanced checkbox checked.
            onVisibleChanged: {
                if (!visible) {
                    checked = false
                }
            }

            // Clear any stale validation/force-save state when the param is re-locked.
            onCheckedChanged: {
                if (!checked) {
                    validationError.text = ""
                    forceSave.visible = false
                }
            }
        }

        // Checkbox to allow manual entry of enumerated or bitmask parameters
        QGCCheckBox {
            id:         manualEntry
            visible:    advancedCheckbox.checked && !_readOnlyDisplay && (factCombo.visible || bitmaskColumn.visible)
            text:       qsTr("Manual Entry")

            onClicked: {
                valueField.text = fact.valueString
            }
        }

        QGCButton {
            text:       qsTr("Set RC to Param")
            visible:    advancedCheckbox.checked && !_readOnlyDisplay && showRCToParam
            onClicked:  rcToParamDialogFactory.open()
        }
    } // Column

    QGCPopupDialogFactory {
        id: rcToParamDialogFactory

        dialogComponent: rcToParamDialog
    }

    Component {
        id: rcToParamDialog

        RCToParamDialog {
            tuningFact: fact
        }
    }
}
