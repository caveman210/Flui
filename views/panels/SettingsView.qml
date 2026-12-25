import QtQuick
import QtQuick.Layouts

import Quickshell

import "../../core"
import "../../styles"
import "../../services"
import "../../services/appearance"
import "../../services/connectivity"
import "../../services/display"
import "../../services/notification"
import "../../services/power"
import "../../services/shell"
import "../../services/system"
import "../../island"
import "../../config"
import "../../components/common"

// Compact Settings pane with edge placement, toggles, and manual weather config
FocusScope {
    id: root
    clip: true
    implicitWidth: 380

    readonly property real maxViewHeight: 0.70 * (
        Quickshell.screens.length > 0
            ? Quickshell.screens[0].height
            : 1080
    )

    implicitHeight: Math.min(layout.implicitHeight + 28, maxViewHeight)

    Component.onCompleted: forceActiveFocus()

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
            IslandController.reset()
            event.accepted = true
        }
    }

    Flickable {
        id: settingsFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: layout.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: layout
            width: settingsFlick.width - 28
            x: 14
            y: 14
            spacing: 10

        // Compact Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "󰒓"
                color: Theme.accent
                font.family: Theme.iconFont
                font.pixelSize: 18
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Settings"
                color: Theme.textPrimary
                font.pixelSize: 16
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 24
                height: 24
                radius: 12
                color: Theme.surface
                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: Theme.textPrimary
                    font.pixelSize: 11
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.reset() }
            }
        }

        // Layout Selector Pill Segment
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 46
            radius: 12
            color: Theme.surface

            RowLayout {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 6

                Repeater {
                    model: ["Bar", "Pill", "Notch"]
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: IslandState.layoutName === modelData ? Theme.accent : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: IslandState.layoutName === modelData ? Theme.background : Theme.textPrimary
                            font.pixelSize: 12
                            font.bold: true
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (modelData === "Bar") IslandState.layout = IslandState.preferredBarLayout
                                else if (modelData === "Pill") IslandState.layout = IslandState.layoutPill
                                else IslandState.layout = IslandState.layoutNotch
                            }
                        }
                    }
                }
            }
        }

        // Toggle Group Container
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: toggleList.implicitHeight + 20
            radius: 12
            color: Theme.surface

            ColumnLayout {
                id: toggleList
                anchors.fill: parent
                anchors.margins: 10
                spacing: 12

                // 1. Bar Dock Placement: Top vs Bottom (Bar Layout Only)
                RowLayout {
                    visible: IslandState.layoutIsBar
                    Layout.fillWidth: true
                    spacing: 10

                    Text { text: Placement.icon; font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.accent }
                    Text { text: "Bar Edge Position"; color: Theme.textPrimary; font.pixelSize: 13; Layout.fillWidth: true }

                    Rectangle {
                        width: 70
                        height: 26
                        radius: 13
                        color: Theme.buttonBackground

                        Text {
                            anchors.centerIn: parent
                            text: Placement.subtitle
                            color: Theme.textPrimary
                            font.pixelSize: 11
                            font.bold: true
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Placement.toggle() }
                    }
                }

                // Divider line (Bar only)
                Rectangle { visible: IslandState.layoutIsBar; Layout.fillWidth: true; height: 1; color: Theme.border }

                // 2. Bar Variant: Standard vs Clustered Bar (Bar Layouts Only)
                RowLayout {
                    visible: IslandState.layoutIsBar
                    Layout.fillWidth: true
                    spacing: 10

                    Text { text: "󰘖"; font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.accent }
                    Text { text: "Bar Variant"; color: Theme.textPrimary; font.pixelSize: 13; Layout.fillWidth: true }

                    Rectangle {
                        width: 78
                        height: 26
                        radius: 13
                        color: Theme.buttonBackground

                        Text {
                            anchors.centerIn: parent
                            text: IslandState.layoutIsClusteredBar ? "Clustered" : "Standard"
                            color: Theme.textPrimary
                            font.pixelSize: 11
                            font.bold: true
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (IslandState.layoutIsClusteredBar) {
                                    IslandState.barCompact = false
                                    IslandState.layout = IslandState.layoutBar
                                } else {
                                    IslandState.layout = IslandState.layoutClusteredBar
                                }
                            }
                        }
                    }
                }

                // Divider line (Bar only)
                Rectangle { visible: IslandState.layoutIsBar; Layout.fillWidth: true; height: 1; color: Theme.border }

                // 3. Autohide Toggle (Shared across all layouts)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text { text: "󰒲"; font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.accent }
                    Text { text: "Autohide"; color: Theme.textPrimary; font.pixelSize: 13; Layout.fillWidth: true }

                    Rectangle {
                        width: 44
                        height: 24
                        radius: 12
                        color: AutoHideService.enabled ? Theme.accent : Theme.buttonBackground

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: AutoHideService.enabled ? parent.width - width - 3 : 3
                            width: 18
                            height: 18
                            radius: 9
                            color: AutoHideService.enabled ? Theme.background : Theme.textPrimary
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: AutoHideService.toggle() }
                    }
                }


                // Divider line
                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

                // 5. Night Light Section Link / Quick Toggle
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text { text: "󰔎"; font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.accent }

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Night Light Schedule"
                            color: Theme.textPrimary
                            font.pixelSize: 13
                        }

                        Text {
                            text: ConfigStore.nightLightSchedule
                                ? (ConfigStore.nightLightStart + " - " + ConfigStore.nightLightEnd)
                                : "Disabled"
                            color: Theme.textMuted
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: nlGearHover.hovered ? Theme.buttonHover : Theme.surface

                        Text {
                            anchors.centerIn: parent
                            text: "󰅂"
                            color: Theme.accent
                            font.family: Theme.iconFont
                            font.pixelSize: 14
                        }

                        HoverHandler { id: nlGearHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: IslandController.openNightLight() }
                    }
                }

                // Extensibility Slot: Injected by plugins (e.g. opacity-mode) when enabled
                ExtensionSlot {
                    slotName: "settings.rows"
                    itemSpacing: 12
                    Layout.fillWidth: true
                }
            }
        }

        // Navigation Links Row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 10
                color: Theme.surface

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Text { text: "󰸉"; font.family: Theme.iconFont; font.pixelSize: 14; color: Theme.accent }
                    Text { text: "Wallpapers"; color: Theme.textPrimary; font.pixelSize: 11; font.bold: true }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openWallpaperSelector() }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 10
                color: Theme.surface

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Text { text: "󰏖"; font.family: Theme.iconFont; font.pixelSize: 14; color: Theme.accent }
                    Text { text: "Plugins"; color: Theme.textPrimary; font.pixelSize: 11; font.bold: true }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openPluginsMenu() }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 10
                color: Theme.surface

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Text { text: SystemService.osIcon; font.family: Theme.iconFont; font.pixelSize: 14; color: Theme.accent }
                    Text { text: "System"; color: Theme.textPrimary; font.pixelSize: 11; font.bold: true }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: IslandController.openSystemMenu() }
            }
        }
        }
    }
}
