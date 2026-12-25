import QtQuick
import QtQuick.Layouts

import Quickshell

import "../../styles"
import "../../components/sections"
import "../../core"
import "../shared"
import "../../services"
import "../../services/appearance"
import "../../services/audio"
import "../../services/connectivity"
import "../../services/display"
import "../../services/notification"
import "../../services/power"
import "../../services/shell"
import "../../services/system"
import "../../island"
import "../../config"
import "../../components/common"

FocusScope {
    id: root
    clip: true
    implicitWidth: 360

    readonly property real maxViewHeight: 0.70 * (
        Quickshell.screens.length > 0
            ? Quickshell.screens[0].height
            : 1080
    )

    implicitHeight: Math.min(layout.implicitHeight + 40, maxViewHeight)

    Component.onCompleted: forceActiveFocus()

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
            IslandController.reset()
            event.accepted = true
        }
    }

    Flickable {
        id: ccFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: layout.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: layout
            width: ccFlick.width - 40
            x: 20
            y: 20
            spacing: 16

        // Header: Title + Settings Shortcut + Battery
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Control Center"
                color: Theme.textPrimary
                font.pixelSize: 20
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            // Dedicated Settings Hub Button
            Rectangle {
                width: 32
                height: 32
                radius: 16
                color: setHover.hovered ? Theme.buttonHover : Theme.surface
                Layout.alignment: Qt.AlignVCenter

                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    color: Theme.accent
                    font.family: Theme.iconFont
                    font.pixelSize: 16
                }

                HoverHandler { id: setHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openSettings() }
            }

            // Battery Readout
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                Text {
                    text: BatteryService.icon
                    color: Theme.icon
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                }
                Text {
                    text: BatteryService.percentage + "%"
                    color: Theme.textPrimary
                    font.pixelSize: 13
                }
            }
        }

        // Quick Action Tiles: Top 5 equal icon tiles + 2 wide rectangles row below
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

        GridLayout {
            id: quickTilesGrid
            Layout.fillWidth: true
            columns: 5
            columnSpacing: 10
            rowSpacing: 10

            readonly property real tileWidth: Math.floor((layout.width - (columns - 1) * columnSpacing) / columns)

            // 1. Wi-Fi
            Rectangle {
                Layout.preferredWidth: quickTilesGrid.tileWidth
                Layout.preferredHeight: quickTilesGrid.tileWidth
                radius: 16
                color: WifiService.connected ? Theme.accent : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: WifiService.icon
                    color: WifiService.connected ? Theme.background : Theme.textPrimary
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openWifiMenu() }
            }

            // 2. Bluetooth
            Rectangle {
                Layout.preferredWidth: quickTilesGrid.tileWidth
                Layout.preferredHeight: quickTilesGrid.tileWidth
                radius: 16
                color: BluetoothService.enabled ? Theme.accent : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: BluetoothService.icon
                    color: BluetoothService.enabled ? Theme.background : Theme.textPrimary
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openBluetoothMenu() }
            }

            // 3. Microphone Toggle
            Rectangle {
                Layout.preferredWidth: quickTilesGrid.tileWidth
                Layout.preferredHeight: quickTilesGrid.tileWidth
                radius: 16
                color: !MicrophoneService.muted ? Theme.accent : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: MicrophoneService.icon
                    color: !MicrophoneService.muted ? Theme.background : Theme.textPrimary
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: MicrophoneService.toggle() }
            }

            // 4. Night Light Toggle
            Rectangle {
                Layout.preferredWidth: quickTilesGrid.tileWidth
                Layout.preferredHeight: quickTilesGrid.tileWidth
                radius: 16
                color: NightLightService.enabled ? Theme.accent : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: NightLightService.icon
                    color: NightLightService.enabled ? Theme.background : Theme.textPrimary
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                }

                // Schedule active badge indicator (clock icon in top-right corner)
                Text {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 6
                    text: "󰥔"
                    visible: ConfigStore.nightLightSchedule
                    color: NightLightService.enabled ? Theme.background : Theme.accent
                    font.family: Theme.iconFont
                    font.pixelSize: 11
                }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: NightLightService.toggle() }
            }

            // 5. Do Not Disturb
            Rectangle {
                Layout.preferredWidth: quickTilesGrid.tileWidth
                Layout.preferredHeight: quickTilesGrid.tileWidth
                radius: 16
                color: NotificationService.dnd ? Theme.accent : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: NotificationService.dnd ? "󰂛" : "󰂚"
                    color: NotificationService.dnd ? Theme.background : Theme.textPrimary
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: NotificationService.dnd = !NotificationService.dnd }
            }

            // 7+. Plugin Quick Action Icon Tiles (default controlCenter.cards without customWidget)
            Repeater {
                id: pluginTilesRepeater
                model: PluginService.getSlotInjections("controlCenter.tiles")
                delegate: Loader {
                    required property var modelData
                    readonly property bool pluginActive: (ConfigStore.disabledPlugins, ConfigStore.enabledPlugins, PluginService.isPluginEnabled(modelData.pluginId))

                    visible: pluginActive && (!item || item.visible)
                    active: pluginActive
                    Layout.preferredWidth: quickTilesGrid.tileWidth
                    Layout.preferredHeight: quickTilesGrid.tileWidth
                    source: pluginActive ? modelData.source : ""
                    asynchronous: true
                    onLoaded: {
                        if (item && item.powerProfileService !== undefined) {
                            item.powerProfileService = PowerProfileService
                        }
                    }
                }
            }
        }

        // Bottom Wide Tiles Row: Power Profile + Plugin Mode Card (e.g. Opaque/Transparent)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Power Profile Rectangle (Balanced / Performance / Power Saver)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 46
                radius: 16
                color: PowerProfileService.isPerformance
                    ? Theme.accent
                    : (perfHover.hovered ? Theme.buttonHover : Theme.surface)

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        text: PowerProfileService.icon
                        color: PowerProfileService.isPerformance
                            ? Theme.background
                            : (PowerProfileService.isPowerSaver ? Theme.textSecondary : Theme.accent)
                        font.family: Theme.iconFont
                        font.pixelSize: 17
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: PowerProfileService.label
                        color: PowerProfileService.isPerformance ? Theme.background : Theme.textPrimary
                        font.pixelSize: 12
                        font.bold: true
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                HoverHandler { id: perfHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: PowerProfileService.cycleProfile() }
            }

            // Extensibility Slot: Custom wide rectangle cards (e.g. Opaque/Transparent toggle)
            Repeater {
                model: PluginService.getSlotInjections("controlCenter.cards")
                delegate: Loader {
                    required property var modelData
                    readonly property bool pluginActive: (ConfigStore.disabledPlugins, ConfigStore.enabledPlugins, PluginService.isPluginEnabled(modelData.pluginId))

                    visible: pluginActive && (!item || item.visible)
                    active: pluginActive
                    Layout.fillWidth: visible
                    Layout.preferredWidth: visible ? 1 : 0
                    Layout.preferredHeight: visible && item ? item.implicitHeight : 0
                    source: pluginActive ? modelData.source : ""
                    asynchronous: true
                    onLoaded: {
                        if (item && item.powerProfileService !== undefined) {
                            item.powerProfileService = PowerProfileService
                        }
                    }
                }
            }
        }
        }

        // Sliders at bottom: fully rounded capsule sliders
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            // Volume Slider
            ControlSlider {
                Layout.fillWidth: true
                icon: AudioService.volumeIcon
                value: AudioService.volume / 100
                showOverdrivePercent: true
                onIconClicked: AudioService.toggleMute()
                onValueChangedByUser: function(v) { AudioService.setVolume(v * 100) }
            }

            // Brightness Slider
                ControlSlider {
                    Layout.fillWidth: true
                    icon: BrightnessService.brightnessIcon
                    value: BrightnessService.brightness / 100
                    onValueChangedByUser: function(v) { BrightnessService.setBrightness(v * 100) }
                }
            }
        }
    }
}
