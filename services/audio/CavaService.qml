pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import ".."

Singleton {
    id: root
    property var bars: []
    property bool ready: false

    // Live widgets drawing from `bars` (Cava, WaveformProgress). The
    // FFT process runs as an independent audio pipeline thread while media is playing.
    // Decoupled from transient UI component lifecycles (viewers) so view switches never
    // tear down and recreate PipeWire connections.
    property int viewers: 0

    readonly property bool wantRun:
        ready && MediaService.hasPlayer && MediaService.isPlaying

    // Imperative start/stop driven by wantRun so crash-restarts
    // via restartTimer never fight a property binding.
    property int _failCount: 0

    onWantRunChanged: {
        if (root.wantRun) {
            root._failCount = 0
            cava.running = false
            cava.running = true
        } else {
            cava.running = false
            root.bars = []
        }
    }

    readonly property string cavaConfPath: Quickshell.shellDir + "/scripts/cava.conf"

    Process {
        id: cava
        running: false
        command: [
            "cava",
            "-p",
            root.cavaConfPath
        ]

        stdout: SplitParser {
            splitMarker: "\n"

            onRead: function(line) {
                if (line.trim().length === 0)
                    return

                const values = line.trim().split(";")
                const parsed = []

                for (let i = 0; i < values.length; ++i) {
                    if (values[i] !== "")
                        parsed.push(Number(values[i]))
                }

                root.bars = parsed
            }
        }

        onExited: function(exitCode, exitStatus) {
            root.bars = []

            if (exitCode !== 0) {
                root._failCount += 1
                if (root._failCount >= 5) {
                    console.warn("CavaService: stopping restarts after 5 consecutive failures (exitCode=" + exitCode + ")")
                    return
                }
            } else {
                root._failCount = 0
            }

            if (root.wantRun)
                restartTimer.restart()
        }
    }

    Timer {
        id: startupTimer
        interval: 1000
        repeat: false
        running: true

        onTriggered: {
            root.ready = true
        }
    }

    Timer {
        id: restartTimer
        interval: 1000
        repeat: false

        onTriggered: {
            if (!root.wantRun)
                return

            cava.running = false
            cava.running = true
        }
    }
}
