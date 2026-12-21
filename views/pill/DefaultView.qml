import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

import "../shared"
import "../../styles"
import "../../services"
import "../../services/audio"
import "../../services/notification"
import "../../services/power"
import "../../components/bar"
import "../../components/sections"
import "../../core"
import "../../island"

Item {
    id: root

    // Privacy indicators state
    readonly property bool micActive: PrivacyService.micActive
    readonly property bool camActive: PrivacyService.cameraActive
    readonly property bool castActive: PrivacyService.screenSharingActive
    readonly property bool privacyLive: micActive || camActive || castActive

    // Media state
    readonly property bool hasMedia: MediaService.hasPlayer && MediaService.isPlaying
    readonly property bool batteryActive: LowBatteryService.active

    // Precedence rule for secondary bubble: music (0) < privacy cluster (1) < low battery (2)
    // 1. Whenever Low Battery is active, it is in the secondary bubble.
    // 2. If music and privacy are together (without low battery), privacy is in the secondary bubble.
    // 3. If all three together, privacy is in primary pill and low battery in secondary bubble.
    readonly property bool bubbleShowsBattery: batteryActive
    readonly property bool bubbleShowsPrivacy: !bubbleShowsBattery && (privacyLive && hasMedia)
    readonly property bool isSplitMode: bubbleShowsBattery || bubbleShowsPrivacy

    // Primary pill visibility based on precedence:
    // Privacy suppresses music when sharing the primary pill (i.e. when battery took the secondary bubble).
    readonly property bool showPrivacyInline: privacyLive && !bubbleShowsPrivacy
    readonly property bool showMedia: hasMedia && !showPrivacyInline

    // Dynamic width for the secondary split bubble so active indicators fit comfortably
    readonly property int activeCount: (micActive ? 1 : 0) + (camActive ? 1 : 0) + (castActive ? 1 : 0)
    readonly property int targetBubbleWidth: {
        if (bubbleShowsBattery) {
            return bubbleHoverHandler.hovered ? 68 : 34
        }
        return Math.max(34, activeCount * 22 + (activeCount - 1) * 10 + 20)
    }
    // Animated separately so implicitWidth and detachedBubble.width follow in one animation chain
    property int bubbleWidth: targetBubbleWidth
    Behavior on bubbleWidth {
        NumberAnimation {
            duration: Theme.animationNormal
            easing.type: Theme.animationHorizontal
        }
    }
    readonly property int bubbleSize: 33
    readonly property int bubbleGap: 8

    readonly property int primaryPillWidth: {
        var base = Math.max(160, row.implicitWidth + 32)
        if (showPrivacyInline) {
            base += indicators.leftWidth + indicators.rightWidth
        } else if (showMedia) {
            base = Math.max(186, row.implicitWidth + 72)
        }
        return base
    }

    implicitHeight: 33
    implicitWidth: isSplitMode
        ? (primaryPillWidth + bubbleGap + bubbleWidth)
        : primaryPillWidth

    // ---------------------------------------------------------
    // PRIMARY ATTACHED PILL (Standalone physical capsule)
    // ---------------------------------------------------------
    Rectangle {
        id: primaryPillBody
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.isSplitMode ? root.primaryPillWidth : parent.width
        radius: Theme.capsuleRadius
        color: Theme.background
        border.width: NotificationService.hasHighPriority && !root.isSplitMode ? 1 : 0
        border.color: Theme.danger

        // In split mode, the primary pill clips and contains media & clock
        Item {
            anchors.fill: parent

            // -----------------------------------------------------
            // LEADING REGION: Privacy (inline) or Album Art
            // -----------------------------------------------------
            PrivacyIndicators {
                id: indicators
                visible: root.showPrivacyInline
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
            }

            ClippingRectangle {
                id: compactArt
                visible: root.showMedia
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                radius: 6
                color: Theme.surface

                Image {
                    anchors.fill: parent
                    source: MediaService.artUrl
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: !compactArt.children[0].visible
                    text: "♪"
                    font.pixelSize: 12
                    color: Theme.textPrimary
                }
            }

            // -----------------------------------------------------
            // CENTER REGION: Clock
            // -----------------------------------------------------
            RowLayout {
                id: row
                spacing: 8
                anchors.centerIn: parent

                ClockView {
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // -----------------------------------------------------
            // TRAILING REGION: Cava LevelMeter (dot baseline)
            // -----------------------------------------------------
            Cava {
                id: trailingCava
                visible: root.showMedia
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                barCount: 4
                barWidth: 3
                spacingSize: 2
                dotBaseline: true
                barColor: Theme.accent
            }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: {
                if (root.showMedia) {
                    IslandController.openMediaFromLeftSection()
                } else {
                    IslandController.openCalendar()
                }
            }
        }
    }

    // Exposed so Island.qml can skip expand when hover is on the bubble, not the primary pill
    readonly property bool bubbleHovered: bubbleHoverHandler.hovered

    // ---------------------------------------------------------
    // SECONDARY DETACHED BUBBLE / CAPSULE
    // Floats completely detached across a true transparent gap
    // ---------------------------------------------------------
    Rectangle {
        id: detachedBubble
        visible: root.isSplitMode
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: root.bubbleWidth
        height: root.bubbleSize
        radius: root.bubbleSize / 2
        color: Theme.background
        border.width: NotificationService.hasHighPriority && root.isSplitMode ? 1 : 0
        border.color: Theme.danger

        HoverHandler {
            id: bubbleHoverHandler
            cursorShape: Qt.PointingHandCursor
        }

        // Privacy indicator row (visible when privacy owns the bubble)
        Row {
            visible: root.bubbleShowsPrivacy
            anchors.centerIn: parent
            spacing: 10

            // Webcam Indicator
            Text {
                visible: root.camActive
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄀"
                color: Theme.success
                font.family: Theme.iconFontMono
                font.pixelSize: 15
            }

            // Microphone Indicator
            Text {
                visible: root.micActive
                anchors.verticalCenter: parent.verticalCenter
                text: MicrophoneService.muted ? "󰍭" : "󰍬"
                color: MicrophoneService.muted ? Theme.danger : Theme.success
                font.family: Theme.iconFontMono
                font.pixelSize: 15
            }

            // Screen Sharing Indicator
            Text {
                visible: root.castActive
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄘"
                color: Theme.danger
                font.family: Theme.iconFontMono
                font.pixelSize: 15
            }
        }

        // Low Battery indicator row (visible when low battery owns the bubble)
        Row {
            visible: root.bubbleShowsBattery
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: LowBatteryService.isOverLimit ? "󰂃" : (LowBatteryService.isNearChargeLimit ? "󰂄" : LowBatteryService.icon)
                // Over limit: Light green (Theme.success / #4ADE80)
                color: LowBatteryService.isOverLimit ? Theme.success : (LowBatteryService.isNearChargeLimit ? Theme.accent : (LowBatteryService.percentage <= 10 ? Theme.danger : Theme.warning))
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 15
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: bubbleHoverHandler.hovered
                text: LowBatteryService.displayText
                color: Theme.textPrimary
                font.pixelSize: 12
            }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            enabled: root.bubbleShowsPrivacy || root.bubbleShowsBattery
            onTapped: {
                if (root.bubbleShowsPrivacy) {
                    IslandController.openPrivacyMenuFromRightSection()
                } else if (root.bubbleShowsBattery) {
                    IslandController.openControlCenterFromRightSection()
                }
            }
        }
    }
}
