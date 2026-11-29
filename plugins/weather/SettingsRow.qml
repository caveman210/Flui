import QtQuick
import QtQuick.Layouts

import "../../styles"
import "."

ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 10

    property var islandController: null
    property var islandState: null

    // Divider line matching SettingsView rows
    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Theme.border
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: "󰖐"
            font.family: Theme.iconFont
            font.pixelSize: 16
            color: Theme.accent
        }

        Column {
            Layout.fillWidth: true
            spacing: 1

            Text {
                text: "Weather Settings"
                color: Theme.textPrimary
                font.pixelSize: 13
            }

            Text {
                text: (WeatherService.currentProvider || "openmeteo")
                    + (WeatherService.currentLocation ? (" • " + WeatherService.currentLocation) : "")
                color: Theme.textMuted
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        Rectangle {
            width: 28
            height: 28
            radius: 14
            color: gearHover.hovered ? Theme.buttonHover : Theme.surface
            border.width: 1
            border.color: Theme.border

            Text {
                anchors.centerIn: parent
                text: "󰅂"
                color: Theme.accent
                font.family: Theme.iconFont
                font.pixelSize: 14
            }

            HoverHandler { id: gearHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (root.islandState && root.islandController) {
                        root.islandState.pendingConfigPluginId = "weather"
                        root.islandController.openPluginsMenu()
                    }
                }
            }
        }
    }
}
