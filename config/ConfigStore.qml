pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME")
        ? (Quickshell.env("XDG_CONFIG_HOME") + "/quickshell")
        : (Quickshell.env("HOME") + "/.config/quickshell")
    readonly property string configPath: configDir + "/settings.json"

    // Bar / Island Display
    property int layout: 0 // 0 = Pill, 1 = Notch, 2 = Bar
    property int barEdgePosition: 0 // 0 = Top, 1 = Bottom
    property bool barCompact: false
    property bool autoHideBar: false

    // Control Center & Notification
    property bool dnd: false

    // Night Light Settings
    property bool nightLightSchedule: true
    property string nightLightStart: "20:00"
    property string nightLightEnd: "07:00"
    property int nightLightTargetTemp: 4500

    // Wallpaper & Shuffle Settings
    property bool wallpaperShuffle: false
    property string wallpaperShuffleInterval: "3h" // 15m, 30m, 1h, 3h, 6h, 12h, 1d
    property string wallpaperTransitionType: "grow" // grow, fade, simple, wipe, wave, center, outer, random
    property int wallpaperTransitionDuration: 2
    property string currentWallpaper: ""
    property string wallpaperDir: ""

    // First-Run & App Theming Permissions
    property bool firstRunCompleted: true
    property bool matugenEnabled: true
    property var themedApps: ({
        "quickshell": true,
        "kitty": false,
        "gtk": false,
        "cava": false,
        "zen": false,
        "nvim": false,
        "yazi": false,
        "hyprlock": false
    })

    // Plugins Settings
    property var enabledPlugins: ["weather", "quote", "gcal-sync"]
    property var disabledPlugins: []

    property bool loaded: false
    property bool isSaving: false
    property var _rawJson: ({})

    function save() {
        var data = Object.assign({}, root._rawJson, {
            "layout": root.layout,
            "barEdgePosition": root.barEdgePosition,
            "barCompact": root.barCompact,
            "autoHideBar": root.autoHideBar,
            "dnd": root.dnd,
            "nightLightSchedule": root.nightLightSchedule,
            "nightLightStart": root.nightLightStart,
            "nightLightEnd": root.nightLightEnd,
            "nightLightTargetTemp": root.nightLightTargetTemp,
            "wallpaperShuffle": root.wallpaperShuffle,
            "wallpaperShuffleInterval": root.wallpaperShuffleInterval,
            "wallpaperTransitionType": root.wallpaperTransitionType,
            "wallpaperTransitionDuration": root.wallpaperTransitionDuration,
            "currentWallpaper": root.currentWallpaper,
            "wallpaperDir": root.wallpaperDir,
            "firstRunCompleted": root.firstRunCompleted,
            "matugenEnabled": root.matugenEnabled,
            "themedApps": root.themedApps,
            "enabledPlugins": root.enabledPlugins,
            "disabledPlugins": root.disabledPlugins
        })

        var jsonStr = JSON.stringify(data, null, 2)
        saveProcess.command = [
            "python3", "-c",
            "import sys, os\ntmp = sys.argv[1] + '.tmp'\nwith open(tmp, 'w') as f: f.write(sys.argv[2])\nos.replace(tmp, sys.argv[1])",
            root.configPath,
            jsonStr
        ]
        saveProcess.running = false
        saveProcess.running = true
    }

    Process {
        id: saveProcess
    }

    function applyJson(json) {
        if (!json || typeof json !== "object") return
        root._rawJson = json

        if (typeof json.layout === "number") root.layout = Math.max(0, Math.min(2, Math.round(json.layout)))
        if (typeof json.barEdgePosition === "number") root.barEdgePosition = Math.max(0, Math.min(1, Math.round(json.barEdgePosition)))
        if (json.barCompact !== undefined) root.barCompact = !!json.barCompact
        if (json.autoHideBar !== undefined) root.autoHideBar = !!json.autoHideBar
        if (json.dnd !== undefined) root.dnd = !!json.dnd

        if (json.nightLightSchedule !== undefined) root.nightLightSchedule = !!json.nightLightSchedule
        if (typeof json.nightLightStart === "string") root.nightLightStart = json.nightLightStart
        if (typeof json.nightLightEnd === "string") root.nightLightEnd = json.nightLightEnd
        if (typeof json.nightLightTargetTemp === "number") root.nightLightTargetTemp = Math.max(2500, Math.min(6500, Math.round(json.nightLightTargetTemp)))

        if (json.wallpaperShuffle !== undefined) root.wallpaperShuffle = !!json.wallpaperShuffle
        if (typeof json.wallpaperShuffleInterval === "string") root.wallpaperShuffleInterval = json.wallpaperShuffleInterval
        if (typeof json.wallpaperTransitionType === "string") root.wallpaperTransitionType = json.wallpaperTransitionType
        if (typeof json.wallpaperTransitionDuration === "number") root.wallpaperTransitionDuration = Math.max(1, Math.min(10, Math.round(json.wallpaperTransitionDuration)))
        if (json.currentWallpaper !== undefined) root.currentWallpaper = json.currentWallpaper
        if (json.wallpaperDir !== undefined) root.wallpaperDir = json.wallpaperDir
        if (json.firstRunCompleted !== undefined) root.firstRunCompleted = json.firstRunCompleted
        if (json.matugenEnabled !== undefined) root.matugenEnabled = json.matugenEnabled
        if (json.themedApps !== undefined && typeof json.themedApps === "object") {
            root.themedApps = Object.assign({}, root.themedApps, json.themedApps)
        }
        if (json.enabledPlugins !== undefined && Array.isArray(json.enabledPlugins)) {
            root.enabledPlugins = json.enabledPlugins
        }
        if (json.disabledPlugins !== undefined && Array.isArray(json.disabledPlugins)) {
            root.disabledPlugins = json.disabledPlugins
        }

        root.loaded = true
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true

        onLoaded: {
            try {
                var json = JSON.parse(text())
                root.applyJson(json)
            } catch (e) {
                console.log("ConfigStore parse error:", e)
                root.save()
            }
        }

        onLoadFailed: {
            root.save()
            root.loaded = true
        }
    }
}
