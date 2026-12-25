import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    property var powerProfileService: null
    readonly property string activeProfile: (powerProfileService && powerProfileService.activeProfile) ? powerProfileService.activeProfile : "balanced"
    readonly property bool isPowerSaver: !!(powerProfileService && powerProfileService.isPowerSaver)
    readonly property string cacheBase: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache"))

    onPowerProfileServiceChanged: syncWithProfile()

    property string currentMode: "transparent"
    property string overrideMode: ""

    FileView {
        id: stateFile
        path: root.cacheBase + "/opacity-mode"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var m = text().trim()
            if (m === "opaque" || m === "transparent")
                root.currentMode = m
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
            root.syncWithProfile()
        }
        onLoadFailed: root.clearOverride()
    }

    onActiveProfileChanged: {
        // Entering power-saver clears any manual override so power-saver always enforces opaque
        if (isPowerSaver && overrideMode !== "") {
            clearOverride()
        }
        syncWithProfile()
    }

    function syncWithProfile() {
        var desired = isPowerSaver
            ? (overrideMode === "transparent" ? "transparent" : "opaque")
            : (overrideMode === "opaque" ? "opaque" : "transparent")

        if (desired !== currentMode) {
            setMode(desired)
        }
    }

    function clearOverride() {
        overrideMode = ""
        clearProc.running = false
        clearProc.running = true
    }

    function setMode(mode) {
        if (proc.running) return
        currentMode = mode
        proc.command = [Quickshell.env("HOME") + "/.local/bin/opacity-mode", mode]
        proc.running = true
    }

    Process {
        id: proc
        onExited: stateFile.reload()
    }

    Process {
        id: clearProc
        command: ["sh", "-c", "mkdir -p \"" + root.cacheBase + "/quickshell/opacity-mode\" && printf 'auto' > \"" + root.cacheBase + "/quickshell/opacity-mode/override\""]
    }

    Component.onCompleted: {
        stateFile.reload()
        overrideFile.reload()
        syncWithProfile()
    }
}
