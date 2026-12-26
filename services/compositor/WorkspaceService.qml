import QtQuick
import "../../core"
import "../../island"
import ".."
import "../audio"
import "../notification"
import "../compositor/hyprland"
import "../compositor/niri"
import "../shell"

// Thin facade: routes compositor-specific workspace/focus/overview
// events to the platform-agnostic consumers (StatusManager for the
// workspace toast, AutoHideService for focus state and overview).
Item {
    id: root

    // Check if the pill is idle (only clock visible, no media, calls, or privacy sensors)
    function canShowWorkspace() {
        // If not in default mode, or bar layout, don't show
        if (IslandState.mode !== IslandState.defaultMode)
            return false

        // Check active activities
        var hasMedia = MediaService.hasPlayer && MediaService.isPlaying
        var hasCall = NotificationService.activeCall !== null
        var hasPrivacy = PrivacyService.micActive || PrivacyService.cameraActive || PrivacyService.screenSharingActive

        return !hasMedia && !hasCall && !hasPrivacy
    }

    Timer {
        id: barWsTimer
        interval: 2500
        repeat: false
        onTriggered: IslandState.barWorkspaceActive = false
    }

    function isSpecialWorkspace(label, index) {
        var s = String(label || "").trim().toLowerCase()
        if (s.indexOf("special") === 0 || s === "sp" || s.indexOf("scratch") !== -1)
            return true
        if (typeof index === "number" && index < 0)
            return true
        if (s.length > 0 && isNaN(Number(s)))
            return true
        return false
    }

    function handleWorkspaceSwitch(label, index) {
        if (IslandState.layoutIsBar && !AutoHideService.hidden && !AutoHideService.fullscreenFocused) {
            var special = isSpecialWorkspace(label, index)
            IslandState.barWorkspaceSpecial = special
            IslandState.barWorkspaceLabel = special ? "Sp" : String(label)
            IslandState.barWorkspaceActive = true
            barWsTimer.restart()
            return
        }

        if (!root.canShowWorkspace())
            return

        StatusManager.show({
            mode: "workspace",
            icon: "󰍹",
            title: label,
            value: index,
            statusWidth: 200,
            statusHeight: 33
        })
    }

    NiriWorkspaceMonitor {
        active: CompositorService.isNiri

        onWorkspaceActivated: function(label, index) {
            root.handleWorkspaceSwitch(label, index)
        }

        onWindowFocusChanged: function(focused, appId) {
            AutoHideService.setCompositorFocus(focused, appId)
        }

        onOverviewChanged: function(open) {
            AutoHideService.overviewOpen = open
        }
    }

    HyprlandWorkspaceMonitor {
        active: CompositorService.isHyprland

        onWorkspaceActivated: function(name) {
            root.handleWorkspaceSwitch(name, Number(name))
        }
    }
}
