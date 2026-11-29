import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../../styles"
import "../../services/power"

ColumnLayout {
    id: root
    spacing: 10

    readonly property string cacheBase: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache"))
    property string mode: "transparent"
    property string overrideMode: ""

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

    function toggleMode() {
        if (toggleProc.running) return
        var next = root.mode === "opaque" ? "transparent" : "opaque"
        var dir = root.cacheBase + "/quickshell/opacity-mode"
        var ovFile = dir + "/override"
        var isDefaultForProfile = (PowerProfileService.isPowerSaver && next === "opaque")
            || (!PowerProfileService.isPowerSaver && next === "transparent")

        var val = isDefaultForProfile ? "auto" : next
        var cmd = "mkdir -p \"" + dir + "\" && printf '%s' '" + val + "' > \"" + ovFile + "\" && \"" + Quickshell.env("HOME") + "/.local/bin/opacity-mode\" " + next

        root.mode = next
        root.overrideMode = isDefaultForProfile ? "" : next
        toggleProc.command = ["sh", "-c", cmd]
        toggleProc.running = true
    }

    Component.onCompleted: {
        stateFile.reload()
        overrideFile.reload()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: "Compositor & App Opacity"
                color: Theme.textPrimary
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Text {
                text: "Current: " + root.mode + (root.overrideMode !== "" ? " (manual override)" : " (auto)")
                color: Theme.textSecondary
                font.pixelSize: 11
            }
        }

        Rectangle {
            implicitWidth: btnLabel.implicitWidth + 20
            implicitHeight: 30
            radius: 8
            color: root.mode === "opaque" ? Theme.accent : Theme.surface

            Text {
                id: btnLabel
                anchors.centerIn: parent
                text: root.mode === "opaque" ? "Opaque" : "Transparent"
                color: root.mode === "opaque" ? Theme.background : Theme.textPrimary
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.toggleMode() }
        }
    }
}
