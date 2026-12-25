import QtQuick

import "../../styles"
import "../../core"
import "../../island"
import "../../views/shared"

// Shared clickable bar clock chip: opens/closes the Calendar dropdown.
Item {
    id: root

    property real horizontalPadding: 24

    implicitWidth: clock.implicitWidth + horizontalPadding
    implicitHeight: Theme.barHeight
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        color: hover.hovered || IslandState.mode === IslandState.calendarMode
            ? Theme.surface
            : "transparent"

        Behavior on color {
            ColorAnimation { duration: Theme.animationFast }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: function(event) {
            event.accepted = true
            if (IslandState.mode === IslandState.calendarMode)
                IslandController.reset()
            else
                IslandController.openCalendar()
        }
    }

    ClockView {
        id: clock
        anchors.centerIn: parent
    }
}
