import QtQuick
import Quickshell.Widgets

import "../../styles"

// Icon is always a Nerd Font glyph for the same reason as
// ControlCard: the old SVG recolor path (MultiEffect) is a no-op on
// this setup, so an SVG icon would render black regardless.
ClippingRectangle {
    id: root
    property string icon: ""
    property real value: 0.5
    property bool showOverdrivePercent: false

    // The caller owns `value` (usually a service binding), so drags
    // write to _dragValue and only emit valueChangedByUser. After the
    // release the display falls back to the caller's binding.
    property bool dragging: false
    property real _dragValue: 0
    readonly property real displayValue: dragging ? _dragValue : value
    readonly property real clampedValue: Math.max(0, Math.min(1, displayValue))
    readonly property int percentValue: Math.max(0, Math.round(displayValue * 100))
    readonly property int overdriveTier: Theme.overdriveTier(displayValue)
    readonly property real overdriveFraction: Theme.overdriveFraction(displayValue)
    readonly property real baseFillWidth: clampedValue > 0
        ? Math.max(height, Math.min(width, width * clampedValue))
        : 0
    readonly property bool showPercent: showOverdrivePercent && percentValue > 100

    readonly property color rightBandColor: overdriveTier > 1
        ? Theme.overdriveColorForTier(overdriveTier - 1, Theme.accent)
        : Theme.accent
    readonly property color leftBandColor: overdriveTier >= 1
        ? Theme.overdriveColorForTier(overdriveTier, Theme.accent)
        : Theme.accent

    // Volume and brightness icons stay dark against light track fills
    // and flip based on background luminance when covered or dimmed.
    readonly property color iconColor:
        displayValue > 0 && baseFillWidth >= 24
            ? Theme.contrastOn(leftBandColor)
            : Theme.textPrimary

    readonly property color pctColor:
        displayValue > 0 && baseFillWidth >= (labelRow.x + pctLabel.x + pctLabel.width * 0.6)
            ? Theme.contrastOn(overdriveFill.width >= (labelRow.x + pctLabel.x + pctLabel.width * 0.6) ? leftBandColor : rightBandColor)
            : Theme.textPrimary

    signal valueChangedByUser(real value)
    signal iconClicked
    implicitWidth: 320
    implicitHeight: 36
    radius: height / 2
    color: Theme.surface

    // Base fill capped at 100% width; holds (N-1) tier color when above 200%
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.baseFillWidth
        radius: height / 2
        color: root.rightBandColor
    }

    // Current 100% overdrive tier sweeping left -> right with rounded right edge and proportional 100%+ width
    Rectangle {
        id: overdriveFill
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        visible: root.overdriveTier >= 1 && root.overdriveFraction > 0
        width: root.overdriveTier >= 1 && root.overdriveFraction > 0
            ? parent.width * root.overdriveFraction
            : 0
        radius: height / 2
        color: root.leftBandColor

        Behavior on width {
            NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
        }
    }

    Row {
        id: labelRow
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            id: iconText
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.family: Theme.iconFont
            font.pixelSize: 18
            color: root.iconColor

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animationFast
                }
            }
        }

        Text {
            id: pctLabel
            visible: root.showPercent
            anchors.verticalCenter: parent.verticalCenter
            text: root.percentValue + "%"
            font.pixelSize: 12
            font.bold: true
            color: root.pctColor

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animationFast
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        onPressed: function(mouse) {
            root.dragging = true

            updateValue(mouse.x)
        }

        onPositionChanged: function(mouse) {
            if (pressed)
                updateValue(mouse.x)
        }

        onReleased: root.dragging = false
        onCanceled: root.dragging = false

        function updateValue(x) {
            let newValue =
                Math.max(
                    0,
                    Math.min(
                        1,
                        x / root.width
                    )
                )

            root._dragValue = newValue

            root.valueChangedByUser(newValue)
        }
    }

    MouseArea {
        id: iconArea
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 46
        height: parent.height
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true

        onPressed: function(mouse) {
            mouse.accepted = true
        }

        onClicked: function(mouse) {
            mouse.accepted = true
            root.iconClicked()
        }
    }
}
