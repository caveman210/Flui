pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// =========================================================
// THEME (Dynamic Island with Matugen Palette Synchronization)
// Relaxed dark obsidian aesthetic: soft zinc/slate neutrals,
// subtle warm borders, low eye-strain accents.
// ONLY active if Matugen is not available.
// =========================================================

QtObject {
    id: root
    // =========================================================
    // COLORS
    // =========================================================

    // Backgrounds
    property color background: "#09090B"
    property color surface: "#141416"
    property color surfaceVariant: "#1E1E22"
    property color card: "#18181B"

    // Overlays
    property color overlayLight: "#00000022"
    property color overlayMedium: "#00000044"
    property color overlayStrong: "#00000066"

    // Text
    property color textPrimary: "#F4F4F5"
    property color textSecondary: "#A1A1AA"
    property color textMuted: "#71717A"

    // Icons
    property color icon: "#A1A1AA"
    property color iconActive: "#F4F4F5"
    property color iconDisabled: "#52525B"

    // Accent (Soft neutral silver/slate)
    property color accent: "#E4E4E7"
    property color accentHover: "#FFFFFF"
    property color accentPressed: "#D4D4D8"

    // Borders
    property color border: "#27272A"
    property color borderHover: "#3F3F46"
    property color borderSelected: accent
    property color borderSubtle: "#FFFFFF12"

    // Buttons
    property color buttonBackground: "#18181B"
    property color buttonHover: "#27272A"
    property color buttonPressed: "#3F3F46"
    property color buttonSelected: accent
    property color buttonText: textPrimary
    property color controlButtonHover: "#27272A"

    // Status / semantic colors (Calm, desaturated tones)
    property color danger: "#F87171"
    property color dangerHover: "#EF4444"
    property color warning: "#FBBF24"
    property color success: "#4ADE80"

    // Inputs / sliders
    property color sliderBackground: "#27272A"
    property color sliderFill: accent
    property color inputBackground: "#141416"
    property color inputBorder: border

    // Notifications
    property color notificationBackground: card
    property color notificationUnread: surfaceVariant

    // Media
    property color progress: accent
    property color progressBackground: "#27272A"

    // Wallpaper selector
    property color wallpaperOverlay: overlayStrong
    property color wallpaperSelection: accent

    // Power menu
    property color powerDanger: danger
    property color powerWarning: warning

    // =========================================================
    // TYPOGRAPHY
    // =========================================================

    property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string iconFontMono: "JetBrainsMono Nerd Font Mono"

    // =========================================================
    // LAYOUT & SIZING
    // =========================================================

    readonly property int outerPadding: 16
    readonly property int capsulePadding: 14
    readonly property int sectionGap: 0
    readonly property int clockSpacing: 2

    // Island
    readonly property int capsuleRadius: 23
    readonly property int leftSectionWidth: 130
    readonly property int rightSectionWidth: 132

    // Bar layout
    readonly property int barMargin: 8
    readonly property int barSideMargin: 28
    readonly property int barHeight: 33

    // Status overlays
    readonly property int statusDefaultWidth: 160
    readonly property int statusDefaultHeight: 33
    readonly property int statusWorkspaceWidth: 180
    readonly property int statusKeyboardWidth: 160
    readonly property int statusVolumeWidth: 280
    readonly property int statusBrightnessWidth: 280
    readonly property int statusNotificationWidth: 280
    readonly property int statusDeviceMaxWidth: 460

    // =========================================================
    // RADIUS
    // =========================================================

    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 12
    readonly property int radiusLarge: 16

    // =========================================================
    // ANIMATION
    // =========================================================

    readonly property int animationFast: 180
    readonly property int animationNormal: 300
    readonly property int animationSlow: 500
    readonly property var animationHorizontal: Easing.OutBack
    readonly property var animationVertical: Easing.OutCubic

    // =========================================================
    // MATUGEN SYNCHRONIZATION
    // Ensures plugins and shell always share the exact same palette
    // =========================================================

    readonly property string _matugenPath: (Quickshell.env("XDG_CONFIG_HOME")
        ? Quickshell.env("XDG_CONFIG_HOME") + "/quickshell"
        : Quickshell.env("HOME") + "/.config/quickshell") + "/styles/themes/matugen/Theme.qml"

    property var _matugenFile: FileView {
        path: root._matugenPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root._applyMatugenColors(text())
        }
    }

    function _applyMatugenColors(text) {
        if (!text || text.trim().length === 0) return
        var regex = /property\s+color\s+(\w+):\s*"([^"]+)"/g
        var match
        while ((match = regex.exec(text)) !== null) {
            var key = match[1]
            var value = match[2]
            if (root[key] !== undefined)
                root[key] = value
        }
    }

    function overdriveTier(normalizedValue) {
        var over = Math.max(0, normalizedValue - 1)
        return over > 0 ? Math.max(1, Math.ceil(over)) : 0
    }

    function overdriveFraction(normalizedValue) {
        var over = Math.max(0, normalizedValue - 1)
        if (over <= 0) return 0
        var tier = Math.max(1, Math.ceil(over))
        return Math.max(0, Math.min(1, over - (tier - 1)))
    }

    function _luma(c) {
        return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
    }

    function _colorDistance(a, b) {
        var dr = a.r - b.r
        var dg = a.g - b.g
        var db = a.b - b.b
        var rmean = (a.r + b.r) * 0.5
        return Math.sqrt((2 + rmean) * dr * dr + 4 * dg * dg + (3 - rmean) * db * db) / 3.0
    }

    function _mixColor(base, target, t) {
        return Qt.rgba(
            base.r + (target.r - base.r) * t,
            base.g + (target.g - base.g) * t,
            base.b + (target.b - base.b) * t,
            1.0
        )
    }

    function overdriveColorForTier(tier, accentColor) {
        if (tier <= 0) return accentColor

        var pastelRed = Qt.rgba(1.0, 0.706, 0.671, 1.0) // #ffb4ab pastel light red
        var fullRed = Qt.rgba(0.91, 0.235, 0.235, 1.0)  // #e83c3c clean red ceiling (not overly deep)
        var boost = 0

        if (accentColor) {
            var accentLuma = _luma(accentColor)
            var redness = Math.max(0, accentColor.r - Math.max(accentColor.g, accentColor.b))

            // Edge case only: genuinely reddish accent (e.g. #9C2233, #E05555, #FFB3B4)
            if (redness > 0.12) {
                boost = 0.35
                if (accentLuma < 0.36) {
                    // Dark crimson accent (#9C2233): stay brighter across all tiers
                    pastelRed = Qt.rgba(1.0, 0.80, 0.77, 1.0)
                    fullRed = Qt.rgba(1.0, 0.22, 0.18, 1.0)
                } else if (accentLuma < 0.55) {
                    // Mid bright red accent (#E05555): shift strictly deeper
                    pastelRed = Qt.rgba(0.68, 0.08, 0.11, 1.0)
                    fullRed = Qt.rgba(0.38, 0.02, 0.04, 1.0)
                } else {
                    // Light/pastel red accent (#FFB3B4): start bold coral-red and deepen cleanly
                    pastelRed = Qt.rgba(1.0, 0.48, 0.46, 1.0)
                    fullRed = Qt.rgba(0.62, 0.04, 0.07, 1.0)
                }
            }
        }

        var logP = tier <= 1 ? 0 : Math.min(1.0, Math.log(tier) / Math.log(6))
        var t = boost + (1.0 - boost) * logP
        return _mixColor(pastelRed, fullRed, t)
    }

    function contrastOn(c) {
        return _luma(c) > 0.45 ? root.background : root.textPrimary
    }

    Component.onCompleted: {
        _matugenFile.reload()
    }
}
