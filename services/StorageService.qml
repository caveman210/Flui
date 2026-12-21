pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Mounted disks and their usage, for the Control Center storage pane.
//
// Polls `lsblk --json` for the device list (no UDisks dependency for
// reading) and uses `udisksctl` (polkit-backed) to unmount/eject
// removable media.
Singleton {
    id: root

    // True after the first successful poll.
    property bool loaded: false

    // [{ name, path, label, model, fsType, mountpoint, size, used,
    //    free, usedPercent, removable }]
    property var devices: []

    // 30s background poll; rapid refresh only when storage views open
    readonly property int pollInterval: 30000

    function formatBytes(bytes) {
        var b = Number(bytes)

        if (!(b > 0))
            return ""

        var units = ["B", "K", "M", "G", "T", "P"]
        var i = 0

        while (b >= 1024 && i < units.length - 1) {
            b /= 1024
            i++
        }

        return (b >= 100 ? b.toFixed(0)
                         : b >= 10 ? b.toFixed(1)
                                   : b.toFixed(2)) + units[i]
    }

    function refresh() {
        lsblkProc.running = false
        lsblkProc.running = true
    }

    function eject(path) {
        ejectProc.command = [
            "sh", "-c",
            'dev="$1"\n' +
            'udisksctl unmount -b "$dev" || exit 1\n' +
            'disk=$(lsblk -no PKNAME "$dev" | head -n1)\n' +
            '[ -n "$disk" ] || exit 0\n' +
            'udisksctl power-off -b "/dev/$disk"',
            "_", path
        ]
        ejectProc.running = false
        ejectProc.running = true
    }

    Timer {
        interval: root.pollInterval
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: lsblkProc
        command: [
            Quickshell.shellDir + "/scripts/flui-helper.sh",
            "storage"
        ]

        stdout: StdioCollector {
            id: lsblkOut
            waitForEnd: true
            onStreamFinished: {
                const raw = lsblkOut.text.trim()
                if (raw.length === 0)
                    return
                try {
                    const parsed = JSON.parse(raw)
                    if (Array.isArray(parsed)) {
                        root.devices = parsed
                        root.loaded = true
                    }
                } catch (e) {
                    console.warn("StorageService: error parsing flui-helper storage", e)
                }
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0)
                console.warn("StorageService: storage helper exited with code", exitCode)
        }
    }

    Process {
        id: ejectProc

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0)
                console.warn("StorageService: eject failed with code", exitCode)

            refreshTimer.restart()
        }
    }

    Timer {
        id: refreshTimer
        interval: 1200
        repeat: false
        onTriggered: root.refresh()
    }
}
