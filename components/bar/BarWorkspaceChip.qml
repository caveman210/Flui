import QtQuick
import QtQuick.Layouts

import "../../styles"
import "../../island"

// Transient bar-only workspace indicator shown right of weather info after a workspace switch.
Item {
    id: root

    property bool clustered: false

    readonly property string displayText: IslandState.barWorkspaceSpecial
        ? (clustered ? "Sp" : "Workspace Sp")
        : (clustered ? IslandState.barWorkspaceLabel : ("Workspace " + IslandState.barWorkspaceLabel))

    clip: true
    implicitHeight: Theme.barHeight
    implicitWidth: IslandState.barWorkspaceActive ? (row.implicitWidth + 6) : 0
    width: implicitWidth
    visible: implicitWidth > 0 || IslandState.barWorkspaceActive

    Behavior on implicitWidth {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    RowLayout {
        id: row
        x: 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Text {
            text: "󰍹"
            color: Theme.accent
            font.family: Theme.iconFont
            font.pixelSize: 14
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: root.displayText
            color: Theme.textPrimary
            font.pixelSize: 12
            font.weight: Font.Medium
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
