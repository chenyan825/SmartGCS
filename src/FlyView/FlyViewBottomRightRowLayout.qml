import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.FlyView

RowLayout {
    property bool showTelemetryBar: true
    property bool showVehicleInstruments: true

    TelemetryValuesBar {
        visible:                showTelemetryBar
        Layout.alignment:       Qt.AlignBottom
        extraWidth:             instrumentPanel.extraValuesWidth
        settingsGroup:          factValueGrid.telemetryBarSettingsGroup
        specificVehicleForCard: null // Tracks active vehicle
    }

    FlyViewInstrumentPanel {
        id:                 instrumentPanel
        Layout.alignment:   Qt.AlignBottom
        visible:            showVehicleInstruments && QGroundControl.corePlugin.options.flyView.showInstrumentPanel && _showSingleVehicleUI
    }
}
