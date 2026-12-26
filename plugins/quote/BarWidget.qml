import QtQuick
import QtQuick.Layouts
import "../../styles"
import "../../components/sections"
import "."

// Dedicated Bar / Clustered Bar quote fallback view:
// - Clustered / compact bar: icon only
// - Standard bar: icon + text when space fits before clock, otherwise icon only
RowLayout {
    id: root

    property var slotHarness: null
    readonly property bool isCompactBar: !!(slotHarness && slotHarness.isCompactBar)
    readonly property int privacyCount: slotHarness ? slotHarness.privacyCount : 0
    readonly property real availableWidth: slotHarness ? slotHarness.remainingWidth : 260
    readonly property int textAvailableWidth: Math.max(0, Math.floor(availableWidth - quoteIcon.implicitWidth - 7))
    readonly property bool canShowText: !isCompactBar && textAvailableWidth >= 48

    spacing: canShowText ? 7 : 0
    implicitHeight: 28
    implicitWidth: quoteIcon.implicitWidth + (canShowText ? (spacing + quoteText.implicitWidth) : 0)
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
        maxWidth: Math.min(260, root.textAvailableWidth)
        fontSize: 12
        hovered: widgetHover.hovered
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: visible ? implicitWidth : 0
        visible: root.canShowText
    }
}
