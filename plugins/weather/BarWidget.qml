import QtQuick
import QtQuick.Layouts
import "../../styles"
import "."

// Dedicated Bar / Clustered Bar weather view (decoupled from Pill / Notch views)
Item {
    id: root

    property var slotHarness: null
    readonly property bool isCompactBar: !!(slotHarness && slotHarness.isCompactBar)
    readonly property int privacyCount: slotHarness ? slotHarness.privacyCount : 0

    implicitHeight: 28
    implicitWidth: barRow.implicitWidth
    width: implicitWidth
    height: implicitHeight

    RowLayout {
        id: barRow
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        HoverHandler {
            id: barWeatherHover
        }

        Text {
            text: WeatherService.icon
            color: Theme.accent
            font.family: Theme.iconFont
            font.pixelSize: 15
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: WeatherService.temp
            color: Theme.textPrimary
            font.pixelSize: 12
            font.bold: true
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            id: cityReveal
            Layout.alignment: Qt.AlignVCenter
            clip: true
            readonly property bool showCity: WeatherService.city !== "" && (!root.isCompactBar || barWeatherHover.hovered)
            implicitHeight: cityTextBar.implicitHeight
            implicitWidth: showCity ? (cityTextBar.implicitWidth + 4) : 0
            Layout.maximumWidth: 260

            Behavior on implicitWidth {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            Text {
                id: cityTextBar
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                text: WeatherService.city
                color: Theme.textPrimary
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 256)
            }
        }
    }
}
