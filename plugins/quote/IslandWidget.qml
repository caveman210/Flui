import QtQuick
import QtQuick.Layouts
import "../../styles"
import "../../components/sections"
import "."

// Dedicated Pill / Notch quote fallback view (decoupled from Bar views)
RowLayout {
    id: root

    property var slotHarness: null
    readonly property real availableWidth: slotHarness ? slotHarness.remainingWidth : 160
    readonly property int textAvailableWidth: Math.max(0, Math.floor(availableWidth - quoteIcon.implicitWidth - 6))
    readonly property bool canShowText: textAvailableWidth >= 28

    spacing: quoteText.visible ? 6 : 0
    implicitHeight: 33
    implicitWidth: quoteIcon.implicitWidth + (quoteText.visible ? (spacing + quoteText.implicitWidth) : 0)
    width: implicitWidth
    height: implicitHeight

    HoverHandler {
        id: widgetHover
    }

    Text {
        id: quoteIcon
        text: "✦"
        color: Theme.accent
        font.pixelSize: 14
        Layout.alignment: Qt.AlignVCenter
    }

    ScrollingText {
        id: quoteText
        text: GreetingService.text
        maxWidth: root.textAvailableWidth
        fontSize: 12
        hovered: widgetHover.hovered
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: visible ? implicitWidth : 0
        visible: root.canShowText
    }
}
