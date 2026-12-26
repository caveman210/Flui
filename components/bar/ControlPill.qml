import QtQuick
import QtQuick.Layouts

import "../../styles"
import "../../core"
import "../../island"
import "../../services"
import "../../services/audio"
import "../../services/connectivity"
import "../../services/power"

// Wifi / Bluetooth / Volume / Battery / VPN readout. Each icon expands inline
// on hover; clicking anywhere on the pill toggles Control Center.
Rectangle {
    id: root

    property bool embedded: false

    color: embedded ? "transparent" : Theme.surface
    radius: embedded ? 0 : 10
    implicitWidth: icons.implicitWidth + (embedded ? 0 : 18)
    implicitHeight: icons.implicitHeight + (embedded ? 0 : 10)

    readonly property string btHoverLabel: {
        if (!BluetoothService.enabled)
            return "Off"
        if (!BluetoothService.connected)
            return "On"
        var devs = BluetoothService.connectedDevices
        for (var i = 0; i < devs.length; ++i) {
            var dev = devs[i]
            if (dev && dev.batteryAvailable) {
                var pct = Math.round(Number(dev.battery) * 100)
                if (!isNaN(pct) && pct >= 0 && pct <= 100)
                    return pct + "%"
            }
        }
        return "Connected"
    }

    readonly property string wifiHoverLabel: {
        if (!WifiService.enabled)
            return "Off"
        if (WifiService.connected)
            return WifiService.strength + "%"
        return WifiService.connecting ? "Connecting" : "Disconnected"
    }

    readonly property string volHoverLabel: AudioService.muted
        ? "Muted"
        : (AudioService.volume + "%")

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: function(event) {
            event.accepted = true

            if (IslandState.mode === IslandState.controlCenterMode) {
                IslandController.reset()
                return
            }

            IslandController.openControlCenterFromRightSection()
        }
    }

    RowLayout {
        id: icons
        anchors.centerIn: parent
        spacing: 12

        // VPN Lock Indicator (appears only when active)
        Text {
            visible: VpnService.connected
            Layout.alignment: Qt.AlignVCenter
            text: "󰌾"
            color: Theme.accent
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
        }

        // Wi-Fi + hover signal readout
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            HoverHandler { id: wifiHover }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: WifiService.icon
                color: WifiService.connected ? Theme.icon : Theme.iconDisabled
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 16
            }

            Item {
                Layout.alignment: Qt.AlignVCenter
                clip: true
                implicitHeight: wifiLabel.implicitHeight
                implicitWidth: wifiHover.hovered ? (wifiLabel.implicitWidth + 5) : 0
                Behavior on implicitWidth {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Text {
                    id: wifiLabel
                    x: 5
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.wifiHoverLabel
                    color: Theme.textPrimary
                    font.pixelSize: 12
                }
            }
        }

        // Bluetooth + hover battery / Connected readout
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            HoverHandler { id: btHover }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: BluetoothService.icon
                color: BluetoothService.enabled
                       ? Theme.icon
                       : Theme.iconDisabled
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 16

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.animationFast
                    }
                }
            }

            Item {
                Layout.alignment: Qt.AlignVCenter
                clip: true
                implicitHeight: btLabel.implicitHeight
                implicitWidth: btHover.hovered ? (btLabel.implicitWidth + 5) : 0
                Behavior on implicitWidth {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Text {
                    id: btLabel
                    x: 5
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.btHoverLabel
                    color: Theme.textPrimary
                    font.pixelSize: 12
                }
            }
        }

        // Volume + hover percentage readout (bar layouts only; hidden in pill/notch expanded views)
        RowLayout {
            visible: IslandState.layoutIsBar
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            HoverHandler { id: volHover }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: AudioService.volumeIcon
                color: AudioService.muted ? Theme.iconDisabled : Theme.icon
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 16
            }

            Item {
                Layout.alignment: Qt.AlignVCenter
                clip: true
                implicitHeight: volLabel.implicitHeight
                implicitWidth: (volHover.hovered || AudioService.barPulseActive) ? (volLabel.implicitWidth + 5) : 0
                Behavior on implicitWidth {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Text {
                    id: volLabel
                    x: 5
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.volHoverLabel
                    color: AudioService.volume > 100 && !AudioService.muted
                        ? Theme.overdriveColorForTier(Theme.overdriveTier(AudioService.volume / 100), Theme.accent)
                        : Theme.textPrimary
                    font.pixelSize: 12
                }
            }
        }

        // Battery + hover percentage readout
        RowLayout {
            id: batteryRow
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            HoverHandler { id: batteryHover }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: BatteryService.icon
                color: Theme.icon
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 16
            }

            Item {
                Layout.alignment: Qt.AlignVCenter
                clip: true
                implicitHeight: batteryLabel.implicitHeight
                implicitWidth: batteryHover.hovered ? (batteryLabel.implicitWidth + 5) : 0
                Behavior on implicitWidth {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Text {
                    id: batteryLabel
                    x: 5
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryService.percentage + "%"
                    color: Theme.textPrimary
                    font.pixelSize: 12
                }
            }
        }
    }
}
