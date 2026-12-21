import QtQuick
import QtQuick.Layouts

import "../shared"
import "../../styles"
import "../../services"
import "../../services/audio"
import "../../services/notification"
import "../../services/power"
import "../../components/bar"
import "../../components/sections"
import "../../core"
import "../../island"

Item {
    id: root
    readonly property bool hasCava: MediaService.isPlaying
    readonly property bool hasHighPriority: NotificationService.hasHighPriority
    readonly property int defaultWidth: 180
    implicitWidth: indicators.anyActive
                       ? defaultWidth + indicators.leftWidth + indicators.rightWidth + (hasHighPriority ? 12 : 0)
                       : (hasCava ? defaultWidth + 24 + (hasHighPriority ? 12 : 0) : defaultWidth)
    implicitHeight: 33

    // Left end: Pulsing dot for high-priority notifications
    Rectangle {
        id: priorityDot
        visible: root.hasHighPriority
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        width: 7
        height: 7
        radius: 3.5
        color: Theme.danger

        SequentialAnimation on opacity {
            running: priorityDot.visible
            loops: Animation.Infinite
            NumberAnimation { from: 1.0; to: 0.25; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.25; to: 1.0; duration: 700; easing.type: Easing.InOutSine }
        }
    }

    // Left end: Reactive Cava when playing audio (if no privacy indicators)
    Cava {
        anchors.left: parent.left
        anchors.leftMargin: root.hasHighPriority ? 24 : 12
        anchors.verticalCenter: parent.verticalCenter
        visible: root.hasCava && !indicators.anyActive
        barCount: 4
        barWidth: 3
        spacingSize: 2
        barColor: Theme.accent
    }

    PrivacyIndicators {
        id: indicators
        split: false
        anchors.left: parent.left
        anchors.leftMargin: root.hasHighPriority ? 24 : 12
        anchors.verticalCenter: parent.verticalCenter
    }

    // Centered Clock — clicking expands the Calendar alone
    RowLayout {
        id: row
        spacing: 8
        anchors.centerIn: parent

        ClockView {
            Layout.alignment: Qt.AlignVCenter
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: {
            if (IslandState.mode === IslandState.calendarMode)
                IslandController.reset()
            else
                IslandController.openCalendar()
        }
    }

    // Right end: Battery readout
    Text {
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: BatteryService.icon
        color: Theme.icon
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 16
    }
}
