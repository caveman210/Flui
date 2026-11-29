import QtQuick
import Quickshell
import Quickshell.Io

import "../../styles"

Rectangle {
    id: root

    property var powerProfileService: null
    readonly property bool isPowerSaver: powerProfileService ? powerProfileService.isPowerSaver : false

    readonly property string cacheBase: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache"))
    property string mode: "transparent"
    property string overrideMode: ""
    readonly property bool isOpaque: mode === "opaque"
    readonly property bool isOverridden: overrideMode !== ""

    implicitWidth: 46
    implicitHeight: 52
    radius: 16
    color: isOpaque ? Theme.accent : Theme.surface
    border.width: 1
    border.color: Theme.border

    FileView {
        id: stateFile
        path: root.cacheBase + "/opacity-mode"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var m = text().trim()
            if (m === "opaque" || m === "transparent")
                root.mode = m
        }
    }

    FileView {
        id: overrideFile
        path: root.cacheBase + "/quickshell/opacity-mode/override"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var ov = text().trim()
            root.overrideMode = (ov === "opaque" || ov === "transparent") ? ov : ""
        }
    }

    Process {
        id: toggleProc
        onExited: {
            stateFile.reload()
            overrideFile.reload()
        }
    }

    function toggleOverride() {
        if (toggleProc.running) return
        var next = isOpaque ? "transparent" : "opaque"
        var dir = root.cacheBase + "/quickshell/opacity-mode"
        var ovFile = dir + "/override"
        var isDefaultForProfile = (root.isPowerSaver && next === "opaque")
            || (!root.isPowerSaver && next === "transparent")

        var val = isDefaultForProfile ? "auto" : next
        var cmd = "mkdir -p \"" + dir + "\" && printf '%s' '" + val + "' > \"" + ovFile + "\" && \"" + Quickshell.env("HOME") + "/.local/bin/opacity-mode\" " + next

        root.mode = next
        root.overrideMode = isDefaultForProfile ? "" : next
        toggleProc.command = ["sh", "-c", cmd]
        toggleProc.running = true
    }

    Text {
        anchors.centerIn: parent
        text: root.isOpaque ? "󰖨" : "󰖧"
        color: root.isOpaque ? Theme.background : Theme.textPrimary
        font.family: Theme.iconFont
        font.pixelSize: 20
    }

    // Manual override indicator dot in top-right corner
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 7
        width: 5
        height: 5
        radius: 2.5
        visible: root.isOverridden
        color: root.isOpaque ? Theme.background : Theme.accent
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.toggleOverride() }

    Component.onCompleted: {
        stateFile.reload()
        overrideFile.reload()
    }
}
