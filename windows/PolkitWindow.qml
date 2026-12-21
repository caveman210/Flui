import QtQuick
import QtQuick.Layouts

import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit

import "../styles"

// Built-in PolicyKit authentication agent overlay using Quickshell's
// native Polkit service. Invisible when idle; grabs exclusive keyboard
// focus only while an authentication flow is active.
PanelWindow {
    id: root

    property bool showPassword: false
    property bool submitting: false

    PolkitAgent {
        id: agent
        path: "/org/freedesktop/PolicyKit1/AuthenticationAgent"

        onIsRegisteredChanged: {
            if (isRegistered)
                console.log("PolkitWindow: agent registered")
        }

        onAuthenticationRequestStarted: {
            root.showPassword = false
            root.submitting = false
            passwordInput.text = ""
            Qt.callLater(function() {
                passwordInput.forceActiveFocus()
            })
        }
    }

    readonly property var flow: agent.flow
    readonly property bool active: agent.isActive && flow !== null

    visible: active

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    color: "transparent"

    Connections {
        target: root.flow

        function onSupplementaryMessageChanged() {
            if (root.flow && root.flow.supplementaryIsError) {
                root.submitting = false
                passwordInput.text = ""
                passwordInput.forceActiveFocus()
            }
        }

        function onAuthenticationFailed() {
            root.submitting = false
            passwordInput.text = ""
            passwordInput.forceActiveFocus()
        }

        function onAuthenticationSucceeded() {
            root.submitting = false
            passwordInput.text = ""
        }

        function onAuthenticationRequestCancelled() {
            root.submitting = false
            passwordInput.text = ""
        }
    }

    function submit() {
        if (!root.flow || root.submitting)
            return
        if (root.flow.isResponseRequired && passwordInput.text.length === 0)
            return

        root.submitting = true
        root.flow.submit(passwordInput.text)
    }

    function cancel() {
        if (!root.flow)
            return
        root.submitting = false
        passwordInput.text = ""
        root.flow.cancelAuthenticationRequest()
    }

    // Translucent backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        TapHandler {
            onTapped: root.cancel()
        }
    }

    // Centered auth card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 40)
        implicitHeight: contentCol.implicitHeight + 44
        radius: 18
        color: Theme.background
        border.width: 1
        border.color: root.flow && root.flow.supplementaryIsError
            ? Theme.danger
            : Theme.border

        // Swallow clicks inside the card so they don't cancel via the scrim.
        TapHandler {}

        ColumnLayout {
            id: contentCol
            anchors.fill: parent
            anchors.margins: 22
            spacing: 16

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    width: 40
                    height: 40
                    radius: 12
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                    Text {
                        anchors.centerIn: parent
                        text: "󰌾"
                        color: Theme.accent
                        font.family: Theme.iconFont
                        font.pixelSize: 20
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Authentication Required"
                        color: Theme.textPrimary
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.flow && root.flow.actionId
                            ? root.flow.actionId
                            : ""
                        color: Theme.textMuted
                        font.pixelSize: 10
                        elide: Text.ElideMiddle
                    }
                }
            }

            // Action message
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: root.flow && root.flow.message
                    ? root.flow.message
                    : "An application requires administrator privileges to continue."
                color: Theme.textSecondary
                font.pixelSize: 13
                lineHeight: 1.25
            }

            // Supplementary info / error banner
            Rectangle {
                visible: !!root.flow && root.flow.supplementaryMessage && root.flow.supplementaryMessage.length > 0
                Layout.fillWidth: true
                implicitHeight: suppText.implicitHeight + 16
                radius: 10
                color: root.flow && root.flow.supplementaryIsError
                    ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.14)
                    : Theme.surface
                border.width: 1
                border.color: root.flow && root.flow.supplementaryIsError
                    ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.45)
                    : Theme.border

                Text {
                    id: suppText
                    anchors.fill: parent
                    anchors.margins: 8
                    wrapMode: Text.WordWrap
                    text: root.flow ? root.flow.supplementaryMessage : ""
                    color: root.flow && root.flow.supplementaryIsError
                        ? Theme.danger
                        : Theme.textSecondary
                    font.pixelSize: 11
                }
            }

            // Password field
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: !!root.flow && root.flow.isResponseRequired

                Text {
                    text: root.flow && root.flow.inputPrompt
                        ? root.flow.inputPrompt
                        : "Password"
                    color: Theme.textSecondary
                    font.pixelSize: 11
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 10
                    color: Theme.surface
                    border.width: 1
                    border.color: passwordInput.activeFocus
                        ? Theme.accent
                        : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        TextInput {
                            id: passwordInput
                            Layout.fillWidth: true
                            color: Theme.textPrimary
                            font.pixelSize: 13
                            enabled: !root.submitting
                            echoMode: (root.showPassword || (root.flow && root.flow.responseVisible))
                                ? TextInput.Normal
                                : TextInput.Password
                            passwordCharacter: "•"
                            selectByMouse: true
                            clip: true
                            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: passwordInput.text === ""
                                text: "Enter password"
                                color: Theme.textMuted
                                font.family: passwordInput.font.family
                                font.pixelSize: passwordInput.font.pixelSize
                            }

                            Keys.onReturnPressed: function(event) {
                                root.submit()
                                event.accepted = true
                            }
                            Keys.onEnterPressed: function(event) {
                                root.submit()
                                event.accepted = true
                            }
                            Keys.onEscapePressed: function(event) {
                                root.cancel()
                                event.accepted = true
                            }
                        }

                        Text {
                            visible: !(root.flow && root.flow.responseVisible)
                            text: root.showPassword ? "󰈉" : "󰈈"
                            color: eyeHover.hovered ? Theme.textPrimary : Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 16

                            HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: root.showPassword = !root.showPassword
                            }
                        }
                    }
                }
            }

            // Actions
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: 82
                    height: 34
                    radius: 10
                    color: cancelHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                    Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                    HoverHandler { id: cancelHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.cancel() }

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                Rectangle {
                    implicitWidth: 112
                    height: 34
                    radius: 10
                    color: Theme.accent
                    opacity: root.submitting
                        ? 0.6
                        : (root.flow && root.flow.isResponseRequired && passwordInput.text.length === 0 ? 0.45 : 1)

                    Behavior on opacity { ColorAnimation { duration: Theme.animationFast } }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.submit() }

                    Text {
                        anchors.centerIn: parent
                        text: root.submitting ? "Verifying…" : "Authenticate"
                        color: Theme.background
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
}
