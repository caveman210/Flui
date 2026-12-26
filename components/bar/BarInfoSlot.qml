import QtQuick

import "../../styles"
import "../../core"
import "../../island"
import "../common"

// Shared bar extensibility slot (Weather, Quote, etc.) with harness + click action.
Item {
    id: root

    property bool compact: false
    property real harnessWidth: 320

    implicitWidth: infoSlot.implicitWidth
    implicitHeight: infoSlot.implicitHeight
    width: implicitWidth
    height: implicitHeight

    SpaceHarness {
        id: harness
        totalWidth: root.harnessWidth
        isBar: true
        isCompactBar: root.compact
    }

    ExtensionSlot {
        id: infoSlot
        slotName: "bar.info"
        orientation: "horizontal"
        fallbackMode: true
        preferredPluginId: "weather"
        spaceHarness: harness
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: function(event) {
            event.accepted = true
            if (infoSlot.currentPluginId === "quote") {
                IslandController.openQuote()
            } else {
                IslandController.openWeather()
            }
        }
    }
}
