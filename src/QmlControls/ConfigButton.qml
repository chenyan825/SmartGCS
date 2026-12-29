import QGroundControl
import QGroundControl.Controls

SettingsButton {
    icon.color: setupComplete ? textColor : statusPalette.colorRed
    statusMark: showSetupStatus ? (setupComplete ? "✓" : "•") : ""
    statusColor: setupComplete ? statusPalette.successText : statusPalette.colorOrange
    Accessible.description: showSetupStatus ? (setupComplete ? qsTr("Setup complete") : qsTr("Needs setup")) : ""

    property bool setupComplete: true
    property bool showSetupStatus: false

    QGCPalette { id: statusPalette }
}
