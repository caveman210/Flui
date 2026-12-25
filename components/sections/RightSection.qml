import QtQuick
import QtQuick.Layouts
import Quickshell.Services.SystemTray

import "../../styles"
import "../../core"
import "../../island"
import "../../services"
import "../bar"

Item {
    id: root
    // Bar layout passes false: the bar's center section swaps the
    // clock for the status overlay instead, so the chip would only
    // duplicate the OSD next to the systray icons.
    property bool showStatusChip: true
    // Bar layout shows the control-center pill here, at the right
    // edge.
    property bool showControlPill: true
    readonly property bool hasMedia: MediaService.hasPlayer
    readonly property bool hasTray: SystemTray.items && SystemTray.items.values.length > 0
    implicitWidth: row.implicitWidth + Theme.sectionGap
    implicitHeight: row.implicitHeight
    width: implicitWidth
    height: implicitHeight

    RowLayout {
        id: row
        anchors.right: parent.right
        anchors.rightMargin: Theme.sectionGap
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        StatusChip {
            Layout.alignment: Qt.AlignVCenter
            visible: root.showStatusChip && StatusManager.visible
            icon: StatusManager.icon
            title: StatusManager.title
        }

        // Combined Status + Tray Dropdown Capsule (shared across Bar, Clustered Bar, Expanded)
        Rectangle {
            id: controlCluster
            visible: root.showControlPill || root.hasTray
            color: Theme.surface
            radius: 10
            implicitWidth: clusterRow.implicitWidth + 14
            implicitHeight: Math.max(32, pill.implicitHeight + 10)
            Layout.alignment: Qt.AlignVCenter

            RowLayout {
                id: clusterRow
                anchors.centerIn: parent
                spacing: 8

                ControlPill {
                    id: pill
                    embedded: true
                    visible: root.showControlPill
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: 3
                }

                // Subtle vertical divider when both ControlPill and Tray chevron are visible
                Rectangle {
                    visible: root.showControlPill && root.hasTray
                    Layout.alignment: Qt.AlignVCenter
                    width: 1
                    height: 16
                    color: Theme.border
                    opacity: 0.7
                }

                // Tray Dropdown Chevron inside the same rectangle
                Rectangle {
                    id: trayChevronButton
                    visible: root.hasTray
                    color: chevronHover.hovered || IslandState.mode === IslandState.trayMode
                        ? Theme.buttonHover
                        : "transparent"
                    radius: 7
                    implicitWidth: 24
                    implicitHeight: 24
                    Layout.alignment: Qt.AlignVCenter

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animationFast
                        }
                    }

                    HoverHandler {
                        id: chevronHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: function(event) {
                            event.accepted = true
                            IslandController.toggleTray()
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: IslandState.mode === IslandState.trayMode ? "󰅃" : "󰅀"
                        color: chevronHover.hovered ? Theme.iconActive : Theme.icon
                        font.family: Theme.iconFont
                        font.pixelSize: 14
                    }
                }
            }
        }

        PrivacyCluster {
            id: privacy
            // Hide completely when no privacy device is active so RowLayout keeps uniform spacing
            visible: privacy.anyActive
                && IslandState.layoutIsBar
                && !(MediaService.hasPlayer && MediaService.isPlaying && (PrivacyService.micActive || PrivacyService.cameraActive || PrivacyService.screenSharingActive))
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            id: powerButton
            color: powerHover.hovered ? Theme.buttonHover : Theme.surface
            radius: 10
            implicitWidth: 32
            implicitHeight: controlCluster.implicitHeight
            Layout.alignment: Qt.AlignVCenter

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animationFast
                }
            }

            HoverHandler {
                id: powerHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                gesturePolicy: TapHandler.ReleaseWithinBounds

                onTapped: function(event) {
                    event.accepted = true

                    if (
                        IslandState.mode === IslandState.powerMenuMode
                    )
                        return

                    IslandController.openPowerMenu()
                }
            }

            Text {
                anchors.centerIn: parent
                text: ""
                color: powerHover.hovered ? Theme.iconActive : Theme.icon
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 16
            }
        }
    }
}
