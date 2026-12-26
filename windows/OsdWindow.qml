import QtQuick
import Quickshell
import Quickshell.Wayland

import "../core"
import "../island"
import "../services/appearance"
import "../services/shell"
import "../styles"
import "../views/shared"

// Standalone OSD on WlrLayer.Overlay so toasts remain visible over
// fullscreen apps, auto-hidden shells, and bottom-docked bars.
// Defaults to the floating pill shape; uses the flush top-edge notch
// shape (with FlowCorner fillets) when Notch layout is active.
PanelWindow {
    id: root

    readonly property bool notchMode: IslandState.layout === IslandState.layoutNotch
    readonly property bool showStandaloneOsd: IslandState.dockBottom
        || AutoHideService.hidden
        || (AutoHideService.fullscreenFocused && !notchMode)

    visible: ThemeService.ready && showStandaloneOsd

    anchors {
        top: true
        left: true
        right: true
    }

    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    color: "transparent"

    // The toast is non-interactive; an empty input region keeps the
    // whole top strip click-through.
    mask: Region {}

    readonly property int topInset: notchMode ? 0 : (AutoHideService.enabled ? 24 : 10)
    implicitHeight: topInset + osdCapsule.height

    Rectangle {
        id: osdCapsule
        anchors.horizontalCenter: parent.horizontalCenter
        width: osdView.implicitWidth
        height: osdView.implicitHeight
        topLeftRadius: root.notchMode ? 0 : Theme.capsuleRadius
        topRightRadius: root.notchMode ? 0 : Theme.capsuleRadius
        bottomLeftRadius: Theme.capsuleRadius
        bottomRightRadius: Theme.capsuleRadius
        color: Theme.background

        // Off-screen above the surface when hidden; slides down on show.
        y: StatusManager.visible ? root.topInset : -(height + 10)

        Behavior on y {
            NumberAnimation {
                duration: Theme.animationNormal
                easing.type: Theme.animationVertical
            }
        }

        OverlayView {
            id: osdView
            anchors.fill: parent
        }
    }

    FlowCorner {
        visible: root.notchMode && osdCapsule.y > -osdCapsule.height
        x: osdCapsule.x - Theme.radiusLarge
        y: 0
        radius: Theme.radiusLarge
    }

    FlowCorner {
        visible: root.notchMode && osdCapsule.y > -osdCapsule.height
        x: osdCapsule.x + osdCapsule.width
        y: 0
        radius: Theme.radiusLarge
        mirror: true
    }
}
