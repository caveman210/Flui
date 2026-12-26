import QtQuick
import QtQuick.Layouts

import "../../styles"
import "../../core"
import "../../components/bar"
import "../../components/sections"
import "../../services"
import "../../island"

// Standard bar idle view: notification bell + weather/media left, clock center, ControlPill + tray + power right.
Item {
    id: root

    implicitHeight: Theme.barHeight

    readonly property bool compact: IslandState.isCompactBar
    readonly property real compactContentWidth: leftArea.implicitWidth + 16 + clockButton.implicitWidth + 16 + rightSection.implicitWidth
    readonly property real compactWidth: compactContentWidth + 40
    readonly property real weatherCenterX: leftArea.x + infoSlot.x + infoSlot.width / 2
    readonly property real siblingLeftWidth: notifBell.implicitWidth + 16
        + (workspaceChip.visible ? workspaceChip.implicitWidth + 16 : 0)
        + (mediaRow.visible ? mediaRow.implicitWidth + 16 : 0)
    readonly property real maxInfoWidth: root.compact
        ? 280
        : Math.max(20, (clockButton.x - leftArea.x - 16) - root.siblingLeftWidth)

    RowLayout {
        id: leftArea
        x: root.compact ? Math.max(20, (root.width - root.compactContentWidth) / 2) : 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        NotificationBell {
            id: notifBell
            Layout.alignment: Qt.AlignVCenter
        }

        BarInfoSlot {
            id: infoSlot
            Layout.alignment: Qt.AlignVCenter
            compact: root.compact
            harnessWidth: Math.min(320, root.maxInfoWidth)
        }

        BarWorkspaceChip {
            id: workspaceChip
            Layout.alignment: Qt.AlignVCenter
            clustered: false
        }

        RowLayout {
            id: mediaRow
            visible: MediaService.hasPlayer
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            Text {
                text: "♪"
                color: Theme.accent
                font.pixelSize: 15
                Layout.alignment: Qt.AlignVCenter
            }

            ScrollingText {
                text: MediaService.title || "No Title"
                maxWidth: 200
                fontSize: 12
                hovered: mediaHover.hovered
                Layout.alignment: Qt.AlignVCenter
            }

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
        }
    }

    BarClockButton {
        id: clockButton
        anchors.verticalCenter: parent.verticalCenter
        x: root.compact ? (leftArea.x + leftArea.width + 16) : ((root.width - width) / 2)
    }

    RightSection {
        id: rightSection
        showStatusChip: false
        showControlPill: true
        x: root.compact ? (clockButton.x + clockButton.width + 16) : (root.width - width - 20)
        anchors.verticalCenter: parent.verticalCenter
    }
}
