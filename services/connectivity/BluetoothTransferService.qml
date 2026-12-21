pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../../core"

// Manages Bluetooth OBEX file sending (via scripts/bt-send.sh + busctl)
// and an optional OBEX receiver (obexd saving to ~/Downloads).
Singleton {
    id: root

    property bool busy: false
    property string state: "idle"      // idle | connecting | queued | active | suspended | complete | error | cancelled
    property string fileName: ""
    property string deviceName: ""
    property string deviceAddress: ""
    property int percent: 0
    property real transferred: 0
    property real totalSize: 0
    property string errorMessage: ""
    property bool receiveEnabled: false
    property bool filesViewOpen: false
    property var receivedFiles: []
    property var _knownDownloads: ({})
    property bool _downloadsSeeded: false
    property string lastErrorLog: ""

    readonly property string logFile: Quickshell.env("HOME") + "/.cache/flui/bt-transfer.log"

    function logError(context, detail) {
        const line = "[" + new Date().toISOString() + "] " + context + ": " + detail
        root.lastErrorLog = line
        console.error("BluetoothTransferService:", line)
        logProc.command = [
            "sh", "-c",
            'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" >> "$1"',
            "_", root.logFile, line
        ]
        logProc.running = false
        logProc.running = true
    }

    // Multi-file send queue
    property var _sendQueue: []
    property int queueIndex: 0
    property int queueTotal: 0

    // Window state for the Bluetooth target device sub-shell (opened after
    // the native XDG Desktop Portal FileChooser returns selected files)
    property bool pickerOpen: false
    property var pickerPreselectedDevice: null
    property var pendingFilePaths: []

    readonly property string filePickerScript: Quickshell.shellDir + "/scripts/pick-files.py"

    function openPicker(dev) {
        root.pickerPreselectedDevice = dev || null
        if (nativePickerProc.running)
            return
        nativePickerProc.command = [root.filePickerScript]
        nativePickerProc.running = true
    }

    function closePicker() {
        root.pickerOpen = false
        root.pickerPreselectedDevice = null
        root.pendingFilePaths = []
    }

    readonly property string receiveDir: Quickshell.env("HOME") + "/Downloads"
    readonly property string sendScript: Quickshell.shellDir + "/scripts/bt-send.sh"

    function formatBytes(bytes) {
        const b = Number(bytes)
        if (!(b > 0)) return "0 B"
        const units = ["B", "KB", "MB", "GB"]
        let val = b
        let i = 0
        while (val >= 1024 && i < units.length - 1) {
            val /= 1024
            i++
        }
        return (val >= 10 || i === 0 ? val.toFixed(0) : val.toFixed(1)) + " " + units[i]
    }

    function sendFile(address, name, filePath) {
        sendFiles(address, name, [filePath])
    }

    function sendFiles(address, name, filePaths) {
        if (!address || !filePaths || filePaths.length === 0)
            return

        if (sendProc.running)
            sendProc.running = false

        root.deviceAddress = String(address)
        root.deviceName = String(name || address)
        root._sendQueue = filePaths.slice()
        root.queueTotal = root._sendQueue.length
        root.queueIndex = 0
        root._startNextInQueue()
    }

    function _startNextInQueue() {
        if (root.queueIndex >= root._sendQueue.length) {
            root.busy = false
            root._sendQueue = []
            if (root.queueTotal > 1)
                root.notify("Transfer Complete", "Sent " + root.queueTotal + " files to " + root.deviceName)
            else if (root.fileName)
                root.notify("Transfer Complete", root.fileName + " sent to " + root.deviceName)
            return
        }

        const filePath = String(root._sendQueue[root.queueIndex])
        root.busy = true
        root.state = "connecting"
        root.fileName = filePath.split("/").pop()
        root.percent = 0
        root.transferred = 0
        root.totalSize = 0
        root.errorMessage = ""

        sendProc.command = [root.sendScript, root.deviceAddress, filePath]
        sendProc.running = true
    }

    function cancel() {
        if (!root.busy)
            return

        root._sendQueue = []
        sendProc.running = false
        root.busy = false
        root.state = "cancelled"
        root.errorMessage = "Transfer cancelled"
    }

    function clearStatus() {
        if (root.busy)
            return
        root.state = "idle"
        root.fileName = ""
        root.deviceName = ""
        root.deviceAddress = ""
        root.percent = 0
        root.transferred = 0
        root.totalSize = 0
        root.errorMessage = ""
        root.queueIndex = 0
        root.queueTotal = 0
    }

    function toggleReceive() {
        setReceive(!root.receiveEnabled)
    }

    function setReceive(enabled) {
        root.receiveEnabled = enabled
        if (enabled) {
            root._downloadsSeeded = false
            root._knownDownloads = ({})
            // Restart obexd bound to ~/Downloads with auto-accept so incoming
            // OPP transfers from paired devices save directly without stalling.
            receiveProc.running = false
            receiveProc.command = [
                "sh", "-c",
                'mkdir -p "$1"; pkill -x obexd >/dev/null 2>&1 || true; sleep 0.2; exec obexd -n -r "$1" -a',
                "_", root.receiveDir
            ]
            receiveProc.running = true
            downloadWatchTimer.start()
            pollDownloads()
            notify("Receive Open", "Saving to ~/Downloads")
        } else {
            downloadWatchTimer.stop()
            root._downloadsSeeded = false
            root._knownDownloads = ({})
            receiveProc.running = false
        }
    }

    function pollDownloads() {
        if (!root.receiveEnabled || downloadsProc.running)
            return
        downloadsProc.command = [
            "python3", "-c",
            "import json, os, sys; d=sys.argv[1]; out=[]; "
            + "[out.append({'name': e.name, 'path': e.path, 'size': e.stat().st_size}) for e in os.scandir(d) if e.is_file() and not e.name.startswith('.')] if os.path.isdir(d) else None; "
            + "print(json.dumps(out))",
            root.receiveDir
        ]
        downloadsProc.running = true
    }

    function notify(title, body) {
        StatusManager.showQueued({
            mode: "bluetooth",
            icon: "󰁝",
            title: title,
            value: body
        })
        notifProc.command = [
            "sh", "-c",
            'command -v notify-send >/dev/null 2>&1 && notify-send --icon=bluetooth "$1" "$2" || true',
            "_", title, body
        ]
        notifProc.running = false
        notifProc.running = true
    }

    Timer {
        id: downloadWatchTimer
        interval: 2000
        repeat: true
        running: false
        onTriggered: root.pollDownloads()
    }

    Process {
        id: downloadsProc
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.receiveEnabled)
                    return
                const raw = text.trim()
                if (raw.length === 0)
                    return
                try {
                    const items = JSON.parse(raw)
                    if (!Array.isArray(items))
                        return
                    if (!root._downloadsSeeded) {
                        const seed = {}
                        for (let i = 0; i < items.length; ++i)
                            seed[items[i].name] = true
                        root._knownDownloads = seed
                        root._downloadsSeeded = true
                        return
                    }
                    const nextMap = {}
                    const incoming = root.receivedFiles.slice()
                    let foundNew = false
                    for (let i = 0; i < items.length; ++i) {
                        const it = items[i]
                        const n = it.name
                        nextMap[n] = true
                        if (!root._knownDownloads[n]) {
                            foundNew = true
                            incoming.unshift({
                                name: n,
                                path: it.path || (root.receiveDir + "/" + n),
                                size: Number(it.size) || 0,
                                receivedAt: new Date().toLocaleTimeString(),
                                selected: true
                            })
                            // Only toast-notify when the user is NOT inside the BT Files window.
                            if (!root.filesViewOpen)
                                root.notify("File Received", n + " (" + root.formatBytes(it.size) + ")")
                        }
                    }
                    root._knownDownloads = nextMap
                    if (foundNew)
                        root.receivedFiles = incoming.slice(0, 20)
                } catch (e) {
                    root.logError("download-scan", String(e))
                }
            }
        }
    }

    Process {
        id: sendProc
        running: false

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const raw = line.trim()
                if (raw.length === 0)
                    return
                try {
                    const msg = JSON.parse(raw)
                    root.state = msg.state || root.state
                    if (msg.file) root.fileName = msg.file
                    if (typeof msg.transferred === "number") root.transferred = msg.transferred
                    if (typeof msg.size === "number") root.totalSize = msg.size
                    if (typeof msg.percent === "number") root.percent = msg.percent
                    if (msg.error) root.errorMessage = msg.error

                    if (msg.state === "complete") {
                        root.queueIndex += 1
                        if (root.queueIndex < root._sendQueue.length) {
                            root._startNextInQueue()
                        } else {
                            root.busy = false
                            root._sendQueue = []
                            if (root.queueTotal > 1)
                                root.notify("Transfer Complete", "Sent " + root.queueTotal + " files to " + root.deviceName)
                            else
                                root.notify("Transfer Complete", root.fileName + " sent to " + root.deviceName)
                        }
                    } else if (msg.state === "error") {
                        root._sendQueue = []
                        root.busy = false
                        const detail = msg.error || ("Could not send " + root.fileName)
                        root.logError("send(" + root.deviceAddress + ")", detail)
                        root.notify("Transfer Failed", detail)
                    }
                } catch (e) {
                    root.logError("send-parse", String(e) + " raw=" + raw)
                }
            }
        }

        onExited: function(exitCode) {
            if (root.busy) {
                root.busy = false
                if (root.state !== "complete" && root.state !== "cancelled") {
                    root.state = exitCode === 0 ? "complete" : "error"
                    if (root.state === "error" && root.errorMessage === "")
                        root.errorMessage = "Transfer ended unexpectedly (exit " + exitCode + ")"
                    if (root.state === "error")
                        root.logError("send-exit(" + root.deviceAddress + ")", root.errorMessage)
                }
            }
        }
    }

    Process {
        id: receiveProc
        running: false

        stderr: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const msg = line.trim()
                // obexd prints its normal startup banner to stderr.
                if (msg.length === 0 || msg.indexOf("OBEX daemon ") !== -1)
                    return
                root.logError("obexd", msg)
            }
        }

        onExited: function(exitCode) {
            if (root.receiveEnabled && exitCode !== 0)
                root.logError("obexd-exit", "exited with code " + exitCode)
        }
    }

    Process {
        id: logProc
        running: false
    }

    Process {
        id: nativePickerProc
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim()
                if (raw.length === 0)
                    return
                try {
                    const paths = JSON.parse(raw)
                    if (!Array.isArray(paths) || paths.length === 0) {
                        root.pickerPreselectedDevice = null
                        return
                    }
                    const pre = root.pickerPreselectedDevice
                    if (pre) {
                        root.pickerPreselectedDevice = null
                        const label = String(pre.name || pre.deviceName || pre.address || "Unknown device")
                        root.sendFiles(pre.address, label, paths)
                    } else {
                        root.pendingFilePaths = paths
                        root.pickerOpen = true
                    }
                } catch (e) {
                    console.warn("BluetoothTransferService: file picker parse error", e)
                }
            }
        }
    }

    Process {
        id: notifProc
        running: false
    }
}
