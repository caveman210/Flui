import QtQuick
import QtQuick.Layouts

import "../../styles"
import "../../core"
import "../../components/bar"
import "../../components/sections"
import "../../services"
import "../../island"

// Centered bar/pill hybrid (>= 65% width):
// Left: NotificationBell | [Cava -> Media title on hover] | Weather (°C, place on hover)
// Center: BarClockButton
// Right: ControlPill (+Volume & hover readouts) | Tray dropdown | Power
Item {
    id: root

    implicitHeight: Theme.barHeight

    readonly property real compactContentWidth: leftRow.implicitWidth + 24 + clockButton.implicitWidth + 24 + rightSection.implicitWidth
    readonly property real compactWidth: compactContentWidth + 40
    readonly property real weatherCenterX: leftRow.x + infoSlot.x + infoSlot.width / 2

    RowLayout {
        id: leftRow
        x: 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        NotificationBell {
            Layout.alignment: Qt.AlignVCenter
        }

        // Hidden completely when nothing plays; shows Cava, expands on hover to reveal track title
        RowLayout {
            id: mediaCluster
            visible: MediaService.hasPlayer && MediaService.isPlaying
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            HoverHandler {
                id: mediaHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: function(event) {
                    event.accepted = true
                    IslandController.openMediaFromLeftSection()
                }
            }

            Cava {
                Layout.alignment: Qt.AlignVCenter
                barCount: 4
                barWidth: 3
                spacingSize: 2
                baseHeight: 3
                extraHeight: 11
                active: MediaService.isPlaying
                dotBaseline: true
            }

            Item {
                Layout.alignment: Qt.AlignVCenter
                clip: true
                readonly property bool expanded: mediaHover.hovered || IslandState.mode === IslandState.mediaControlsMode
                implicitHeight: mediaTitle.implicitHeight
                implicitWidth: expanded ? (mediaTitle.implicitWidth + 7) : 0

                Behavior on implicitWidth {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                ScrollingText {
                    id: mediaTitle
                    x: 7
                    anchors.verticalCenter: parent.verticalCenter
                    text: MediaService.title || (MediaService.artist || "Playing")
                    maxWidth: 165
                    fontSize: 12
                    hovered: mediaHover.hovered
                }
            }
        }

        BarInfoSlot {
            id: infoSlot
            Layout.alignment: Qt.AlignVCenter
            compact: true
            harnessWidth: 280
        }

        BarWorkspaceChip {
            Layout.alignment: Qt.AlignVCenter
            clustered: true
        }
    }

    BarClockButton {
        id: clockButton
        anchors.verticalCenter: parent.verticalCenter
        x: (root.width - width) / 2
    }

    RightSection {
        id: rightSection
        showStatusChip: false
        showControlPill: true
        x: root.width - width - 20
        anchors.verticalCenter: parent.verticalCenter
    }
}
