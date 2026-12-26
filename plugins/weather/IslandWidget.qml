import QtQuick
import QtQuick.Layouts
import "../../styles"
import "."

// Dedicated Pill / Notch weather view (restored pre-0e4e7ac styling, decoupled from Bar views)
RowLayout {
    id: root

    property var slotHarness: null
    readonly property bool privacyActive: !!(slotHarness && slotHarness.privacyActive)
    readonly property real availableWidth: slotHarness ? slotHarness.remainingWidth : -1

    spacing: 8
    implicitHeight: 33
    width: implicitWidth
    height: implicitHeight

    Text {
        text: WeatherService.icon
        color: Theme.accent
        font.family: Theme.iconFont
        font.pixelSize: 18
        Layout.alignment: Qt.AlignVCenter
    }

    Column {
        spacing: 2
        Layout.alignment: Qt.AlignVCenter

        Text {
            text: WeatherService.temp
            color: Theme.textPrimary
            font.pixelSize: 13
            font.bold: true
        }

        Text {
            id: cityText
            visible: WeatherService.city !== ""
            text: WeatherService.city
            color: Theme.textPrimary
            opacity: 0.7
            font.pixelSize: 11
            elide: root.privacyActive ? Text.ElideRight : Text.ElideNone
            width: root.privacyActive && root.availableWidth > 0
                ? Math.min(implicitWidth, Math.max(40, root.availableWidth - 26))
                : implicitWidth
        }
    }
}
