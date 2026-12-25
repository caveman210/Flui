import QtQuick
import QtQuick.Layouts

import "../../styles"

// Icon is always a Nerd Font glyph. The card used to take an
// iconSource url and recolor it through an SVG image effect, but that
// colorization silently does nothing on this setup (SVG image
// providers don't feed the effect shader), which left every icon
// rendering black on the dark theme. Glyphs also match the icons
// already used by the island bar.
Rectangle {
    id: root
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    signal clicked()
    implicitWidth: 150
    implicitHeight: 60
    radius: 20
    color: active ? Theme.surfaceVariant : Theme.surface

    Row {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        Rectangle {
            width: 36
            height: 36
            radius: 18
            color: active
                ? Theme.accent
                : Theme.buttonBackground

            Text {
                anchors.centerIn: parent
                text: root.icon
                font.family: Theme.iconFont
                font.pixelSize: 18
                color: active
                    ? Theme.background
                    : Theme.textPrimary
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            width: 80

            Text {
                width: parent.width
                text: root.title
                color: Theme.textPrimary
                font.pixelSize: 13
                font.bold: true
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: root.subtitle !== ""
                text: root.subtitle
                color: Theme.textSecondary
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }

    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: root.clicked()
    }
}
