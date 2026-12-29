import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls

/// Map provider and type selection, plus dedicated TianDiTu API key card.
Item {
    id: root
    implicitHeight: mainLayout.implicitHeight
    Layout.fillWidth: true

    property var _mapEngineManager:        QGroundControl.mapEngineManager
    property Fact _mapProviderFact:        QGroundControl.settingsManager.flightMapSettings.mapProvider
    property Fact _mapTypeFact:            QGroundControl.settingsManager.flightMapSettings.mapType
    readonly property Fact _tiandituToken: QGroundControl.settingsManager.appSettings.tiandituToken
    readonly property string _savedKey:    String(_tiandituToken.rawValue).trim()
    readonly property bool _hasSavedKey:   _savedKey !== ""
    readonly property bool _isTianDiTuActive: _mapProviderFact.rawValue === "TianDiTu"
    property string _selectedProvider:     String(_mapProviderFact.rawValue)
    readonly property bool _showTianDiTu:  _selectedProvider === "TianDiTu"
    function selectTianDiTu() {
        root._selectedProvider = "TianDiTu"
        if (root._hasSavedKey) {
            root._mapTypeFact.rawValue = root._satellite ? "Satellite" : "Vector"
            root._mapProviderFact.rawValue = "TianDiTu"
        }
    }

    function _extractTianDiTuKey(raw) {
        const s = String(raw || "").trim()
        const urlMatch = s.match(/[?&]tk=([A-Za-z0-9_-]{1,256})(?:&|$)/i)
        if (urlMatch) return urlMatch[1]
        const prefixMatch = s.match(/^tk=([A-Za-z0-9_-]{1,256})$/i)
        if (prefixMatch) return prefixMatch[1]
        return s
    }

    readonly property string _candidateKey: _extractTianDiTuKey(tiandituKey.text)
    readonly property bool _validKey:      /^[A-Za-z0-9_-]{1,256}$/.test(_candidateKey)
    property bool _satellite:              _mapProviderFact.rawValue !== "TianDiTu" || _mapTypeFact.rawValue !== "Vector"
    property bool _showKey:                false
    property int _testId:                  0
    property string _preview:              ""
    property string _testError:            ""

    readonly property real _comboWidth: ScreenTools.defaultFontPixelWidth * 24

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    function _providerLabel(provider) {
        switch (provider) {
        case "TianDiTu":  return qsTr("TianDiTu")
        case "Google":    return qsTr("Google Maps")
        case "Bing":      return qsTr("Bing Maps")
        case "Statkart":  return qsTr("Statkart (Norway)")
        case "Svalbard":  return qsTr("Svalbard (Norway)")
        case "Eniro":     return qsTr("Eniro (Nordic)")
        case "Esri":      return qsTr("Esri ArcGIS")
        case "Mapbox":    return qsTr("Mapbox")
        case "MapQuest":  return qsTr("MapQuest")
        case "VWorld":    return qsTr("VWorld (Korea)")
        case "Japan-GSI": return qsTr("Japan-GSI (Japan)")
        case "LINZ":      return qsTr("LINZ (New Zealand)")
        case "Street":    return qsTr("OpenStreetMap")
        case "OpenAIP":   return qsTr("OpenAIP (Aviation)")
        case "CustomURL": return qsTr("Custom URL")
        default:          return provider
        }
    }

    function _mapTypeLabel(provider, type) {
        if (provider === "TianDiTu") {
            if (type === "Satellite") {
                return qsTr("Satellite imagery")
            }
            if (type === "Vector") {
                return qsTr("Vector map")
            }
            return qsTr("Imagery labels (legacy)")
        }
        switch (type) {
        case "Road":            return qsTr("Road Map")
        case "Street Map":      return qsTr("Street Map")
        case "Streets":         return qsTr("Streets")
        case "StreetsBasic":    return qsTr("Streets Basic")
        case "Map":             return qsTr("Street Map")
        case "Satellite":       return qsTr("Satellite imagery")
        case "Satellite Map":   return qsTr("Satellite imagery")
        case "Sat":             return qsTr("Satellite imagery")
        case "Hybrid":          return qsTr("Hybrid Map")
        case "Terrain":         return qsTr("Terrain Map")
        case "Topo":            return qsTr("Topographic")
        case "Basemap":         return provider === "LINZ" ? qsTr("Aerial Basemap") : qsTr("Basemap")
        case "World Street":    return qsTr("World Street")
        case "World Satellite": return qsTr("World Satellite")
        case "Labels":          return qsTr("Labels Overlay")
        case "Light":           return qsTr("Light")
        case "Dark":            return qsTr("Dark")
        case "Outdoors":        return qsTr("Outdoors")
        case "Bright":          return qsTr("Bright")
        case "Contour":         return qsTr("Contour Map")
        case "Seamless":        return qsTr("Seamless Aerial")
        case "Anaglyph":        return qsTr("Anaglyph Relief")
        case "Slope":           return qsTr("Slope Map")
        case "Relief":          return qsTr("Color Relief")
        case "OpenAIP":         return qsTr("Aviation Overlay")
        case "Custom":          return qsTr("Custom")
        default:                return type
        }
    }

    function _clearPreview() {
        if (_testId) {
            _mapEngineManager.cancelTianDiTuTest(_testId)
            _testId = 0
        }
        _preview = ""
        _testError = ""
    }

    function _testTianDiTu() {
        if (!_validKey || _testId) {
            return
        }
        _clearPreview()
        _testId = _mapEngineManager.testTianDiTu(_candidateKey, _satellite)
        if (!_testId) {
            _testError = qsTr("Could not start the TianDiTu test.")
        }
    }

    on_CandidateKeyChanged: _clearPreview()
    on_SatelliteChanged: _clearPreview()

    Component.onDestruction: {
        if (_testId && _mapEngineManager) {
            _mapEngineManager.cancelTianDiTuTest(_testId)
        }
    }

    Connections {
        target: root._mapProviderFact
        function onRawValueChanged() {
            root._selectedProvider = String(root._mapProviderFact.rawValue)
        }
    }

    Connections {
        target: root._mapEngineManager
        function onTianDiTuTestFinished(requestId, imageSource, error) {
            if (requestId === root._testId) {
                root._testId = 0
                root._preview = imageSource
                root._testError = error
            }
        }
    }

    ColumnLayout {
        id: mainLayout
        width: parent.width
        spacing: ScreenTools.defaultFontPixelHeight

        QGCGroupBox {
            id: providerGroup
            Layout.fillWidth: true
            heading: qsTr("Map Provider")
            headingDescription: qsTr("Select the active basemap provider and imagery layer.")

            LabelledComboBox {
                id: providerPicker
                Layout.fillWidth: true
                label: qsTr("Provider")
                comboBoxPreferredWidth: root._comboWidth
                readonly property var providers: root._mapEngineManager.mapProviderList
                model: providers.map(provider => ({ label: root._providerLabel(provider), value: provider }))
                textRole: "label"
                valueRole: "value"
                currentIndex: providers.indexOf(root._selectedProvider)

                onActivated: (index) => {
                    const provider = providers[index]
                    root._selectedProvider = provider
                    if (provider === "TianDiTu") {
                        if (root._hasSavedKey) {
                            root._mapTypeFact.rawValue = root._satellite ? "Satellite" : "Vector"
                            root._mapProviderFact.rawValue = "TianDiTu"
                        }
                        return
                    }
                    const types = root._mapEngineManager.mapTypeList(provider)
                    root._mapTypeFact.rawValue = types[0]
                    root._mapProviderFact.rawValue = provider
                }
            }

            LabelledComboBox {
                id: typePicker
                Layout.fillWidth: true
                label: qsTr("Type")
                comboBoxPreferredWidth: root._comboWidth
                readonly property var types: root._mapEngineManager.mapTypeList(root._selectedProvider)
                model: types.map(type => ({
                    value: type,
                    label: root._mapTypeLabel(root._selectedProvider, type)
                }))
                textRole: "label"
                valueRole: "value"
                currentIndex: root._selectedProvider === "TianDiTu" && !root._hasSavedKey
                    ? types.indexOf(root._satellite ? "Satellite" : "Vector")
                    : types.indexOf(root._mapTypeFact.rawValue)

                onActivated: (index) => {
                    const chosen = types[index]
                    if (root._selectedProvider === "TianDiTu") {
                        if (chosen === "Satellite" || chosen === "Vector") {
                            root._satellite = (chosen === "Satellite")
                        }
                        if (root._hasSavedKey) {
                            root._mapTypeFact.rawValue = chosen
                        }
                        return
                    }
                    root._mapTypeFact.rawValue = chosen
                }
            }
        }

        QGCGroupBox {
            id: tiandituGroup
            Layout.fillWidth: true
            visible: root._showTianDiTu
            showDividers: false
            heading: qsTr("TianDiTu")
            headingDescription: qsTr("Use a TianDiTu server API key. Official Web Mercator tiles are displayed without applying a GCJ-02 offset to WGS-84 positions.")

            RowLayout {
                Layout.fillWidth: true
                spacing: ScreenTools.defaultFontPixelWidth

                Rectangle {
                    radius: height / 2
                    implicitHeight: statusBadgeRow.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.35
                    implicitWidth: statusBadgeRow.implicitWidth + ScreenTools.defaultFontPixelWidth * 1.4
                    color: root._isTianDiTuActive && root._hasSavedKey ? Qt.rgba(qgcPal.successText.r, qgcPal.successText.g, qgcPal.successText.b, 0.14)
                         : root._preview !== "" ? Qt.rgba(qgcPal.successText.r, qgcPal.successText.g, qgcPal.successText.b, 0.14)
                         : root._hasSavedKey ? qgcPal.accentSubtle
                         : Qt.rgba(qgcPal.warningText.r, qgcPal.warningText.g, qgcPal.warningText.b, 0.14)
                    border.width: 1
                    border.color: root._isTianDiTuActive && root._hasSavedKey ? qgcPal.successText
                                : root._preview !== "" ? qgcPal.successText
                                : root._hasSavedKey ? qgcPal.accent
                                : qgcPal.warningText
                    Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                    Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                    RowLayout {
                        id: statusBadgeRow
                        anchors.centerIn: parent
                        spacing: ScreenTools.defaultFontPixelWidth * 0.6

                        Rectangle {
                            width: Math.round(ScreenTools.defaultFontPixelHeight * 0.45)
                            height: width
                            radius: width / 2
                            color: root._isTianDiTuActive && root._hasSavedKey ? qgcPal.successText
                                 : root._preview !== "" ? qgcPal.successText
                                 : root._hasSavedKey ? qgcPal.accent
                                 : qgcPal.warningText
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            SequentialAnimation on opacity {
                                running: root._testId !== 0 && !ScreenTools.reducedMotion
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.3; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                                NumberAnimation { to: 1.0; duration: ScreenTools.motionDurationPulse; easing.type: ScreenTools.motionEasingPulse }
                            }
                        }

                        QGCLabel {
                            font.pointSize: ScreenTools.smallFontPointSize
                            font.bold: true
                            color: root._isTianDiTuActive && root._hasSavedKey ? qgcPal.successText
                                 : root._preview !== "" ? qgcPal.successText
                                 : root._hasSavedKey ? qgcPal.accent
                                 : qgcPal.warningText
                            text: root._isTianDiTuActive && root._hasSavedKey ? qsTr("Active")
                                : root._preview !== "" ? qsTr("Verified, ready to apply")
                                : root._hasSavedKey ? qsTr("Key saved")
                                : qsTr("Key not configured")
                        }
                    }
                }

                QGCLabel {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font.pointSize: ScreenTools.smallFontPointSize
                    color: qgcPal.textSecondary
                    text: qsTr("Select the Server-type application key (tk) in the TianDiTu console.")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: ScreenTools.defaultFontPixelWidth * 0.75

                QGCTextField {
                    id: tiandituKey
                    objectName: "mapSettings_tiandituKey"
                    Layout.fillWidth: true
                    placeholderText: qsTr("TianDiTu server API key")
                    echoMode: root._showKey ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    text: String(root._tiandituToken.rawValue)
                    onAccepted: root._testTianDiTu()
                }

                QGCButton {
                    text: root._showKey ? qsTr("Hide") : qsTr("Show")
                    small: true
                    onClicked: root._showKey = !root._showKey
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: ScreenTools.defaultFontPixelWidth

                QGCLabel {
                    Layout.fillWidth: true
                    text: qsTr("Default layer")
                }

                Rectangle {
                    radius: ScreenTools.defaultBorderRadius
                    color: qgcPal.windowInset
                    border.width: 1
                    border.color: qgcPal.borderSubtle
                    implicitWidth: layerRow.implicitWidth + 4
                    implicitHeight: layerRow.implicitHeight + 4

                    Row {
                        id: layerRow
                        anchors.centerIn: parent
                        spacing: 2

                        Rectangle {
                            id: vectorSegment
                            objectName: "mapSettings_tiandituVector"
                            radius: ScreenTools.defaultBorderRadius - 1
                            implicitWidth: vectorLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2.2
                            implicitHeight: vectorLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.45
                            color: !root._satellite ? qgcPal.accentSubtle : (vectorArea.containsMouse ? qgcPal.windowCard : "transparent")
                            border.width: 1
                            border.color: !root._satellite ? qgcPal.accent : "transparent"
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                            QGCLabel {
                                id: vectorLabel
                                anchors.centerIn: parent
                                text: qsTr("Vector map")
                                font.bold: !root._satellite
                                color: !root._satellite ? qgcPal.textPrimary : qgcPal.textSecondary
                            }

                            MouseArea {
                                id: vectorArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root._satellite = false
                                    if (root._isTianDiTuActive && root._hasSavedKey) {
                                        root._mapTypeFact.rawValue = "Vector"
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: satelliteSegment
                            objectName: "mapSettings_tiandituSatellite"
                            radius: ScreenTools.defaultBorderRadius - 1
                            implicitWidth: satelliteLabel.implicitWidth + ScreenTools.defaultFontPixelWidth * 2.2
                            implicitHeight: satelliteLabel.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.45
                            color: root._satellite ? qgcPal.accentSubtle : (satelliteArea.containsMouse ? qgcPal.windowCard : "transparent")
                            border.width: 1
                            border.color: root._satellite ? qgcPal.accent : "transparent"
                            Behavior on color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }
                            Behavior on border.color { ColorAnimation { duration: ScreenTools.motionDurationFast; easing.type: ScreenTools.motionEasing } }

                            QGCLabel {
                                id: satelliteLabel
                                anchors.centerIn: parent
                                text: qsTr("Satellite imagery")
                                font.bold: root._satellite
                                color: root._satellite ? qgcPal.textPrimary : qgcPal.textSecondary
                            }

                            MouseArea {
                                id: satelliteArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root._satellite = true
                                    if (root._isTianDiTuActive && root._hasSavedKey) {
                                        root._mapTypeFact.rawValue = "Satellite"
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: ScreenTools.defaultFontPixelWidth * 0.75

                QGCButton {
                    objectName: "mapSettings_testTianDiTu"
                    text: root._testId ? qsTr("Loading sample tile…") : qsTr("Test and preview")
                    enabled: root._validKey && !root._testId
                    primary: root._validKey && root._preview === ""
                    onClicked: root._testTianDiTu()
                }

                QGCButton {
                    objectName: "mapSettings_useTianDiTu"
                    text: qsTr("Save and use TianDiTu")
                    primary: root._preview !== "" && !root._testId
                    enabled: root._preview !== "" && !root._testId
                    onClicked: {
                        root._tiandituToken.rawValue = root._candidateKey
                        root._mapTypeFact.rawValue = root._satellite ? "Satellite" : "Vector"
                        root._mapProviderFact.rawValue = "TianDiTu"
                    }
                }

                QGCButton {
                    text: qsTr("Get an API key")
                    onClicked: Qt.openUrlExternally("https://cloudcenter.tianditu.gov.cn/center/development/myApp")
                }

                QGCButton {
                    text: qsTr("Remove key")
                    visible: root._hasSavedKey
                    onClicked: {
                        QGroundControl.showMessageDialog(
                            root,
                            qsTr("Remove key"),
                            qsTr("确认移除天地图密钥？移除后将自动切回必应混合底图。"),
                            Dialog.Yes | Dialog.Cancel,
                            function() {
                                if (root._mapProviderFact.rawValue === "TianDiTu") {
                                    root._mapProviderFact.rawValue = "Bing"
                                    root._mapTypeFact.rawValue = "Hybrid"
                                }
                                root._selectedProvider = String(root._mapProviderFact.rawValue)
                                root._tiandituToken.rawValue = ""
                                tiandituKey.text = ""
                            }
                        )
                    }
                }
            }

            QGCLabel {
                objectName: "mapSettings_tiandituTestStatus"
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font.pointSize: ScreenTools.smallFontPointSize
                visible: text !== ""
                color: root._testError !== "" ? qgcPal.errorText
                     : (root._candidateKey !== "" && !root._validKey) ? qgcPal.warningText
                     : root._preview !== "" ? qgcPal.successText
                     : qgcPal.textSecondary
                text: root._testError !== "" ? root._testError
                    : (root._candidateKey !== "" && !root._validKey) ? qsTr("Enter the key only, without a URL or tk= prefix.")
                    : root._preview !== "" ? qsTr("Test passed. You can apply this map now.")
                    : root._validKey ? qsTr("Click \"Test and preview\" to verify this key before enabling TianDiTu.")
                    : ""
            }

            Rectangle {
                Layout.preferredWidth: previewImage.width + ScreenTools.defaultFontPixelWidth * 1.5
                Layout.preferredHeight: previewColumn.implicitHeight + ScreenTools.defaultFontPixelHeight * 0.9
                opacity: root._preview !== "" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: ScreenTools.motionDuration; easing.type: ScreenTools.motionEasingEnter } }
                radius: ScreenTools.defaultBorderRadius
                color: qgcPal.windowInset
                border.width: 1
                border.color: qgcPal.borderSubtle

                ColumnLayout {
                    id: previewColumn
                    anchors.centerIn: parent
                    spacing: ScreenTools.defaultFontPixelHeight * 0.35

                    Rectangle {
                        Layout.preferredWidth: previewImage.width
                        Layout.preferredHeight: previewImage.height
                        radius: Math.max(2, ScreenTools.defaultBorderRadius - 2)
                        color: qgcPal.windowPanel
                        clip: true

                        Image {
                            id: previewImage
                            objectName: "mapSettings_tiandituTilePreview"
                            width: Math.min(ScreenTools.defaultFontPixelHeight * 11, Math.max(120, tiandituGroup.width - tiandituGroup.contentSideInset * 4))
                            height: width
                            source: root._preview
                            fillMode: Image.PreserveAspectFit
                        }
                    }

                    QGCLabel {
                        Layout.alignment: Qt.AlignHCenter
                        font.pointSize: ScreenTools.smallFontPointSize
                        color: qgcPal.textSecondary
                        text: qsTr("Sample tile preview (Beijing, zoom 13)")
                    }
                }
            }
        }
    }
}
