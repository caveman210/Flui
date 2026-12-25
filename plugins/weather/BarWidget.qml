import QtQuick
import QtQuick.Layouts
import "../../styles"
import "../../config"
import "../../services"
import "."

Item {
    id: root

    property var slotHarness: null
    property real availableWidth: slotHarness ? slotHarness.availableWidth : -1

    readonly property bool isBar: ConfigStore.layout === 2 || ConfigStore.layout === 3 || (slotHarness && slotHarness.isBar)
    readonly property bool isCompactBar: !!(slotHarness && slotHarness.isCompactBar)

    // Privacy indicators count for notch/pill collision avoidance (bar layout is completely unaffected)
    readonly property int privacyCount: slotHarness ? slotHarness.privacyCount : (!isBar
        ? ((PrivacyService.micActive ? 1 : 0) + (PrivacyService.cameraActive ? 1 : 0) + (PrivacyService.screenSharingActive ? 1 : 0))
        : 0)

    implicitHeight: isBar ? 28 : 33
    implicitWidth: isBar ? barRow.implicitWidth : notchRow.implicitWidth
    width: implicitWidth
    height: implicitHeight

    // BAR LAYOUT: Single row (15px icon, 12px bold temp + city shown in expanded bar or on hover)
    RowLayout {
        id: barRow
        visible: root.isBar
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

    // PILL / NOTCH LAYOUT: Two-line stacked (18px icon, 14px bold temp, 11px lighter city)
    RowLayout {
        id: notchRow
        visible: !root.isBar
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            text: WeatherService.icon
            color: Theme.accent
            font.family: Theme.iconFont
            font.pixelSize: 18
            Layout.alignment: Qt.AlignVCenter
        }

        Column {
            id: notchCol
            spacing: 1
            Layout.alignment: Qt.AlignVCenter

            // Top: Degrees in larger bold text
            Text {
                id: tempText
                text: WeatherService.temp
                color: Theme.textPrimary
                font.pixelSize: 14
                font.bold: true
            }

            // Bottom: City in lighter smaller text
            Text {
                id: cityText
                visible: WeatherService.city !== ""
                text: WeatherService.city
                color: Theme.textSecondary
                font.pixelSize: 11
                elide: Text.ElideRight
                width: root.availableWidth > 0 ? Math.min(implicitWidth, Math.max(30, root.availableWidth - 26)) : implicitWidth
            }
        }
    }
}
