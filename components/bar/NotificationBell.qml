import QtQuick
import QtQuick.Layouts

import "../../styles"
import "../../core"
import "../../services"
import "../../services/notification"
import "../../island"

// Bell icon in the bar, left of the clock: opens the notifications
// pane, with the unread count as an accent badge on the icon's
// top-right corner. On bar views, incoming message notifications
// slide out rightward from the bell instead of popping the OSD.
Item {
    id: root

    implicitWidth: bellIconArea.width + toastReveal.implicitWidth
    implicitHeight: Theme.barHeight
    width: implicitWidth

    Behavior on implicitWidth {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Item {
        id: bellIconArea
        width: 28
        height: Theme.barHeight
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        Text {
            id: glyph
            anchors.centerIn: parent
            text: "󰂚"
            color: NotificationService.barToastActive ? Theme.accent : Theme.textPrimary
            font.family: Theme.iconFont
            font.pixelSize: 16

            Behavior on color {
                ColorAnimation { duration: Theme.animationFast }
            }
        }

        Rectangle {
            id: badge

            readonly property int count: NotificationService.unreadCount
            readonly property bool inFocusMode: FocusService.enabled

            visible: count > 0
            x: Math.max(
                0,
                Math.min(
                    Math.round(glyph.x + glyph.width - width / 2),
                    bellIconArea.width - width
                )
            )
            y: Math.round(glyph.y - height / 2 + 3)
            implicitWidth: inFocusMode ? 8 : Math.max(height, badgeText.implicitWidth + 8)
            width: implicitWidth
            height: inFocusMode ? 8 : 14
            radius: height / 2
            color: Theme.accent

            Text {
                id: badgeText
                visible: !badge.inFocusMode
                anchors.centerIn: parent
                text: badge.count > 99 ? "99+" : String(badge.count)
                color: Theme.background
                font.pixelSize: 9
                font.bold: true
            }
        }
    }

    Item {
        id: toastReveal
        anchors.left: bellIconArea.right
        anchors.verticalCenter: parent.verticalCenter
        height: Theme.barHeight
        clip: true
        implicitWidth: (IslandState.layoutIsBar && NotificationService.barToastActive)
            ? Math.min(toastText.implicitWidth + 8, 220)
            : 0

        Behavior on implicitWidth {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }

        Text {
            id: toastText
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            text: NotificationService.barToastTitle
            color: Theme.textPrimary
            font.pixelSize: 12
            font.weight: Font.Medium
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 212)
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: function(event) {
            event.accepted = true

            if (IslandState.mode === IslandState.notificationsMode)
                IslandController.reset()
            else
                IslandController.openNotifications()
        }
    }
}
