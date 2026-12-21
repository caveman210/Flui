import QtQuick
import QtQuick.Layouts
import QtQuick.Controls 2.15

import Quickshell
import Quickshell.Networking

import "../../core"
import "../../services"
import "../../services/connectivity"
import "../../styles"

// Wi-Fi network picker with grouped sections (Connected, Saved,
// Available), signal badges, security pills, inline password drawer
// with visibility toggle, and keyboard navigation.
FocusScope {
    id: root

    readonly property var device: WifiService.wifiDevice

    property var rows: []          // [{ type: "header", label, count } | { type: "net", net, flatIndex }]
    property var networkList: []   // flat array of WifiNetwork for keyboard nav
    property int selectedRow: 0

    property bool scanning: false

    property var pskNetwork: null
    property string pskText: ""
    property string pskError: ""
    property bool pskVisible: false

    property string errorName: ""
    property string errorText: ""

    implicitWidth: 540

    readonly property real maxViewHeight: 0.65 * (
        Quickshell.screens.length > 0
            ? Quickshell.screens[0].height
            : 1080
    )

    implicitHeight: Math.min(layout.implicitHeight + 40, maxViewHeight)

    Component.onCompleted: {
        rebuild()
        forceActiveFocus()

        if (device && WifiService.enabled) {
            device.scannerEnabled = true
            startScanFeedback()
        }
    }

    Component.onDestruction: {
        if (device)
            device.scannerEnabled = false
    }

    Timer {
        id: scanSpinTimer
        interval: 5000
        repeat: false
        onTriggered: root.scanning = false
    }

    Timer {
        id: scanMaxTimer
        interval: 12000
        repeat: false
        onTriggered: root.scanning = false
    }

    Connections {
        target: root.device ? root.device.networks : null

        function onValuesChanged() {
            if (root.scanning)
                scanSpinTimer.restart()
            Qt.callLater(root.rebuild)
        }
    }

    function rowIndexForNetIndex(netIdx) {
        for (let i = 0; i < root.rows.length; ++i) {
            if (root.rows[i].type === "net" && root.rows[i].flatIndex === netIdx)
                return i
        }
        return -1
    }

    onSelectedRowChanged: {
        Qt.callLater(function() {
            const idx = root.rowIndexForNetIndex(root.selectedRow)
            if (idx >= 0)
                networkListView.positionViewAtIndex(idx, ListView.Contain)
        })
    }

    Keys.onPressed: function(event) {
        switch (event.key) {
        case Qt.Key_Up:
        case Qt.Key_K:
            if (root.selectedRow > 0)
                root.selectedRow--
            event.accepted = true
            break

        case Qt.Key_Down:
        case Qt.Key_J:
            if (root.selectedRow < root.networkList.length - 1)
                root.selectedRow++
            event.accepted = true
            break

        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.activateSelected()
            event.accepted = true
            break

        case Qt.Key_Escape:
            if (root.pskNetwork !== null)
                root.cancelPsk()
            else
                IslandController.reset()
            event.accepted = true
            break
        }
    }

    // =========================================================
    // LIST MODEL
    // =========================================================

    function rank(net) {
        return net.connected ? 0 : (net.known ? 1 : 2)
    }

    function strengthOf(net) {
        return typeof net.signalStrength === "number" ? net.signalStrength : -1
    }

    function better(a, b) {
        if (rank(a) !== rank(b))
            return rank(a) < rank(b)
        return strengthOf(a) > strengthOf(b)
    }

    function rebuild() {
        const connected = []
        const saved = []
        const available = []

        if (root.device && root.device.networks) {
            const nets = root.device.networks.values
            const byName = {}

            for (let i = 0; i < nets.length; ++i) {
                const net = nets[i]
                if (!net || !net.name || net.name === "")
                    continue

                const prev = byName[net.name]
                if (!prev || better(net, prev))
                    byName[net.name] = net
            }

            for (const key in byName) {
                const n = byName[key]
                if (n.connected)
                    connected.push(n)
                else if (n.known)
                    saved.push(n)
                else
                    available.push(n)
            }
        }

        const bySignal = function(a, b) {
            const diff = strengthOf(b) - strengthOf(a)
            if (Math.abs(diff) > 0.05)
                return diff
            return String(a.name).localeCompare(String(b.name))
        }
        connected.sort(bySignal)
        saved.sort(bySignal)
        available.sort(bySignal)

        const flat = []
        const built = []

        const pushSection = function(label, items) {
            if (items.length === 0)
                return
            built.push({ type: "header", label: label, count: items.length })
            for (let i = 0; i < items.length; ++i) {
                built.push({ type: "net", net: items[i], flatIndex: flat.length })
                flat.push(items[i])
            }
        }

        pushSection("CONNECTED", connected)
        pushSection("SAVED", saved)
        pushSection("AVAILABLE", available)

        root.networkList = flat
        root.rows = built

        if (root.selectedRow >= flat.length)
            root.selectedRow = Math.max(0, flat.length - 1)
    }

    // =========================================================
    // ACTIONS
    // =========================================================

    function isOpen(net) {
        return net && (net.security === WifiSecurityType.Open || net.security === WifiSecurityType.Owe)
    }

    function locked(net) {
        return !isOpen(net)
    }

    function primaryAction(net) {
        if (!net || !WifiService.enabled)
            return

        root.errorName = ""
        root.errorText = ""

        if (net.connected || net.state === ConnectionState.Connecting) {
            net.disconnect()
            return
        }

        if (net.known || isOpen(net)) {
            net.connect()
            return
        }

        openPskPrompt(net)
    }

    function openPskPrompt(net) {
        root.pskNetwork = net
        root.pskText = ""
        root.pskError = ""
        root.pskVisible = false
    }

    function submitPsk() {
        if (!root.pskNetwork || root.pskText === "")
            return

        const net = root.pskNetwork
        const psk = root.pskText
        root.pskNetwork = null
        root.pskError = ""
        root.pskVisible = false
        net.connectWithPsk(psk)
        root.forceActiveFocus()
    }

    function cancelPsk() {
        root.pskNetwork = null
        root.pskText = ""
        root.pskError = ""
        root.pskVisible = false
        root.forceActiveFocus()
    }

    function activateSelected() {
        if (root.networkList.length === 0)
            return

        primaryAction(
            root.networkList[Math.min(root.selectedRow, root.networkList.length - 1)]
        )
    }

    function startScanFeedback() {
        root.scanning = true
        scanSpinTimer.restart()
        scanMaxTimer.restart()
    }

    function rescan() {
        if (!root.device || !WifiService.enabled)
            return

        startScanFeedback()
        root.device.scannerEnabled = false
        Qt.callLater(function() {
            if (root.device && WifiService.enabled)
                root.device.scannerEnabled = true
        })
    }

    // =========================================================
    // LABELS
    // =========================================================

    function signalGlyph(strength) {
        if (strength >= 0.8) return "󰤨"
        if (strength >= 0.6) return "󰤥"
        if (strength >= 0.4) return "󰤢"
        if (strength >= 0.2) return "󰤟"
        return "󰤯"
    }

    function securityLabel(net) {
        if (!net) return ""
        switch (net.security) {
        case WifiSecurityType.Wpa3SuiteB192: return "WPA3 Ent."
        case WifiSecurityType.Sae: return "WPA3"
        case WifiSecurityType.Wpa2Eap: return "WPA2 Ent."
        case WifiSecurityType.Wpa2Psk: return "WPA2"
        case WifiSecurityType.WpaEap: return "WPA Ent."
        case WifiSecurityType.WpaPsk: return "WPA"
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP"
        case WifiSecurityType.Leap: return "LEAP"
        case WifiSecurityType.Owe: return "OWE"
        case WifiSecurityType.Open: return "Open"
        default: return ""
        }
    }

    function statusText(net) {
        if (root.errorName === net.name && root.errorText !== "")
            return root.errorText

        if (net.connected) {
            const pct = typeof net.signalStrength === "number"
                ? Math.round(net.signalStrength * 100) + "%"
                : ""
            return pct !== "" ? "Connected · " + pct : "Connected"
        }

        if (net.state === ConnectionState.Connecting)
            return "Connecting…"
        if (net.state === ConnectionState.Disconnecting)
            return "Disconnecting…"

        return net.known ? "Saved" : "Available"
    }

    function primaryLabel(net) {
        if (net.connected) return "Disconnect"
        if (net.state === ConnectionState.Connecting) return "Cancel"
        if (net.known || isOpen(net)) return "Connect"
        return "Join"
    }

    function isNeutralAction(net) {
        return net.connected || net.state === ConnectionState.Connecting
    }

    // =========================================================
    // UI
    // =========================================================

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 10
                color: WifiService.enabled
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                    : Theme.buttonBackground

                Text {
                    anchors.centerIn: parent
                    text: WifiService.enabled ? WifiService.icon : "󰤭"
                    color: WifiService.enabled ? Theme.accent : Theme.textMuted
                    font.family: Theme.iconFont
                    font.pixelSize: 18
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "Wi-Fi"
                    color: Theme.textPrimary
                    font.pixelSize: 16
                    font.bold: true
                }

                Text {
                    Layout.maximumWidth: 220
                    text: !WifiService.enabled
                        ? "Turned off"
                        : WifiService.connected
                            ? WifiService.ssid + " · " + WifiService.strength + "%"
                            : root.scanning
                                ? "Scanning for networks…"
                                : "Not connected"
                    color: WifiService.enabled && WifiService.connected
                        ? Theme.success
                        : Theme.textSecondary
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Item {
                Layout.fillWidth: true
            }

            // Rescan button
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                radius: 10
                visible: WifiService.enabled
                color: rescanHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                Behavior on color { ColorAnimation { duration: Theme.animationFast } }

                HoverHandler { id: rescanHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.rescan() }

                // Static refresh glyph when idle
                Text {
                    anchors.centerIn: parent
                    visible: !root.scanning
                    text: "󰑓"
                    color: Theme.textPrimary
                    font.family: Theme.iconFontMono
                    font.pixelSize: 15
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                // Mathematically centered circular arc spinner while scanning
                Item {
                    anchors.centerIn: parent
                    visible: root.scanning
                    width: 16
                    height: 16

                    Canvas {
                        id: wifiSpinnerCanvas
                        anchors.fill: parent
                        antialiasing: true

                        property color strokeColor: Theme.accent
                        onStrokeColorChanged: requestPaint()
                        Component.onCompleted: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            const r = Math.min(width, height) / 2 - 2
                            const cx = width / 2
                            const cy = height / 2

                            ctx.beginPath()
                            ctx.arc(cx, cy, r, 0, Math.PI * 2)
                            ctx.strokeStyle = Qt.rgba(strokeColor.r, strokeColor.g, strokeColor.b, 0.22)
                            ctx.lineWidth = 2
                            ctx.stroke()

                            ctx.beginPath()
                            ctx.arc(cx, cy, r, -Math.PI / 2, Math.PI * 0.9)
                            ctx.strokeStyle = strokeColor
                            ctx.lineWidth = 2
                            ctx.lineCap = "round"
                            ctx.stroke()
                        }
                    }

                    NumberAnimation on rotation {
                        running: root.scanning
                        loops: Animation.Infinite
                        from: 0
                        to: 360
                        duration: 900
                    }
                }
            }

            // Power toggle
            Rectangle {
                id: toggle
                Layout.preferredWidth: 44
                Layout.preferredHeight: 24
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                radius: 12
                color: WifiService.enabled ? Theme.accent : Theme.buttonBackground

                Behavior on color { ColorAnimation { duration: Theme.animationFast } }

                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: WifiService.toggle() }

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    y: 3
                    x: WifiService.enabled ? parent.width - width - 3 : 3
                    color: WifiService.enabled ? Theme.background : Theme.textSecondary

                    Behavior on x {
                        NumberAnimation { duration: Theme.animationFast; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        // Inline password drawer
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: pskCol.implicitHeight + 24
            radius: 12
            color: Theme.surface
            border.width: 1
            border.color: root.pskError !== "" ? Theme.danger : Theme.borderSelected
            visible: root.pskNetwork !== null

            onVisibleChanged: {
                if (visible) {
                    pskInput.text = ""
                    pskInput.forceActiveFocus()
                } else {
                    root.forceActiveFocus()
                }
            }

            ColumnLayout {
                id: pskCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰌾"
                        color: root.pskError !== "" ? Theme.danger : Theme.accent
                        font.family: Theme.iconFont
                        font.pixelSize: 14
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.pskError !== ""
                            ? root.pskError
                            : (root.pskNetwork ? "Join " + root.pskNetwork.name : "")
                        color: root.pskError !== "" ? Theme.danger : Theme.textPrimary
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 9
                    color: Theme.background
                    border.width: 1
                    border.color: pskInput.activeFocus ? Theme.accent : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 6

                        TextInput {
                            id: pskInput
                            Layout.fillWidth: true
                            color: Theme.textPrimary
                            font.pixelSize: 13
                            echoMode: root.pskVisible ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            selectByMouse: true
                            clip: true
                            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pskInput.text === ""
                                text: "Enter password"
                                color: Theme.textMuted
                                font.family: pskInput.font.family
                                font.pixelSize: pskInput.font.pixelSize
                            }

                            onTextEdited: root.pskText = text

                            Keys.onReturnPressed: function(event) {
                                root.submitPsk()
                                event.accepted = true
                            }
                            Keys.onEnterPressed: function(event) {
                                root.submitPsk()
                                event.accepted = true
                            }
                            Keys.onEscapePressed: function(event) {
                                root.cancelPsk()
                                event.accepted = true
                            }
                        }

                        Text {
                            text: root.pskVisible ? "󰈉" : "󰈈"
                            color: eyeHover.hovered ? Theme.textPrimary : Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 15
                            leftPadding: 4
                            rightPadding: 2

                            HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: root.pskVisible = !root.pskVisible
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: 68
                        height: 30
                        radius: 9
                        color: cancelHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                        Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                        HoverHandler { id: cancelHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: function(event) {
                                event.accepted = true
                                root.cancelPsk()
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            color: Theme.textPrimary
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    Rectangle {
                        implicitWidth: 82
                        height: 30
                        radius: 9
                        color: Theme.accent
                        opacity: root.pskText.length > 0 ? 1 : 0.4

                        Behavior on opacity { NumberAnimation { duration: Theme.animationFast } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: function(event) {
                                event.accepted = true
                                root.submitPsk()
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Connect"
                            color: Theme.background
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }

        // Empty / off state
        Item {
            visible: !WifiService.enabled || root.networkList.length === 0
            Layout.fillWidth: true
            Layout.preferredHeight: 118

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: !WifiService.enabled ? "󰤭" : (root.scanning ? "󰤨" : "󰤯")
                    color: Theme.textMuted
                    font.family: Theme.iconFont
                    font.pixelSize: 28
                    opacity: 0.7
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: !WifiService.enabled
                        ? "Wi-Fi is off"
                        : root.scanning
                            ? "Scanning for nearby networks…"
                            : "No networks found"
                    color: Theme.textSecondary
                    font.pixelSize: 12
                }
            }
        }

        // Grouped network list
        ListView {
            id: networkListView
            visible: WifiService.enabled && root.rows.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 400)
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: root.rows

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            delegate: Item {
                id: itemWrap
                required property int index
                required property var modelData

                width: networkListView.width
                height: modelData.type === "header" ? 26 : 60

                // Section header
                RowLayout {
                    visible: itemWrap.modelData.type === "header"
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    anchors.topMargin: itemWrap.index === 0 ? 0 : 6
                    spacing: 6

                    Text {
                        text: itemWrap.modelData.label || ""
                        color: Theme.textMuted
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                    }

                    Text {
                        text: itemWrap.modelData.count !== undefined ? String(itemWrap.modelData.count) : ""
                        color: Theme.textMuted
                        font.pixelSize: 10
                        opacity: 0.7
                    }

                    Item { Layout.fillWidth: true }
                }

                // Network card
                Rectangle {
                    id: card
                    visible: itemWrap.modelData.type === "net"
                    readonly property var net: itemWrap.modelData.net || null
                    readonly property int flatIdx: itemWrap.modelData.flatIndex !== undefined ? itemWrap.modelData.flatIndex : -1
                    readonly property bool isSelected: flatIdx === root.selectedRow
                    readonly property string secLabel: net ? root.securityLabel(net) : ""

                    anchors.fill: parent
                    radius: 12
                    color: rowHover.hovered || isSelected
                        ? Qt.rgba(Theme.surface.r + 0.04, Theme.surface.g + 0.04, Theme.surface.b + 0.04, 1)
                        : Theme.surface
                    border.width: 1
                    border.color: net && root.errorName === net.name
                        ? Theme.danger
                        : (net && net.connected
                            ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.45)
                            : (isSelected ? Theme.borderSelected : Theme.border))

                    Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animationFast } }

                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }

                    TapHandler {
                        onTapped: {
                            if (!card.net) return
                            root.selectedRow = card.flatIdx
                            root.primaryAction(card.net)
                        }
                    }

                    Connections {
                        target: card.net

                        function onConnectionFailed(reason) {
                            if (!card.net) return
                            root.errorName = card.net.name
                            root.errorText = "Connection failed"

                            if (
                                reason === ConnectionFailReason.NoSecrets
                                || reason === ConnectionFailReason.WifiAuthTimeout
                            ) {
                                root.errorText = "Incorrect password"
                                root.openPskPrompt(card.net)
                                root.pskError = "Authentication failed — check password"
                            }
                        }

                        function onConnectedChanged() {
                            if (!card.net) return
                            if (card.net.connected && root.errorName === card.net.name) {
                                root.errorName = ""
                                root.errorText = ""
                            }
                            Qt.callLater(root.rebuild)
                        }

                        function onKnownChanged() { Qt.callLater(root.rebuild) }
                        function onNameChanged() { Qt.callLater(root.rebuild) }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Signal badge
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 10
                            color: card.net && card.net.connected
                                ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.16)
                                : Theme.buttonBackground

                            Text {
                                anchors.centerIn: parent
                                text: card.net ? root.signalGlyph(card.net.signalStrength) : "󰤯"
                                color: card.net && card.net.connected ? Theme.success : Theme.textPrimary
                                font.family: Theme.iconFont
                                font.pixelSize: 18
                            }
                        }

                        // SSID + status + security pill
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: card.net ? card.net.name : ""
                                color: Theme.textPrimary
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                spacing: 6

                                Text {
                                    text: card.net ? root.statusText(card.net) : ""
                                    color: card.net && root.errorName === card.net.name
                                        ? Theme.danger
                                        : (card.net && card.net.connected ? Theme.success : Theme.textSecondary)
                                    font.pixelSize: 11
                                }

                                Rectangle {
                                    visible: card.secLabel !== ""
                                    implicitWidth: secText.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 8
                                    color: Theme.buttonBackground

                                    Text {
                                        id: secText
                                        anchors.centerIn: parent
                                        text: (card.net && root.locked(card.net) ? "󰌾 " : "") + card.secLabel
                                        color: Theme.textSecondary
                                        font.family: Theme.iconFont
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }

                        // Forget button
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 9
                            visible: !!card.net && (card.net.known || card.net.connected)
                            color: forgetHover.hovered
                                ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                : "transparent"

                            Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                            HoverHandler { id: forgetHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: function(event) {
                                    event.accepted = true
                                    if (card.net)
                                        card.net.forget()
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "󰆴"
                                color: forgetHover.hovered ? Theme.danger : Theme.textMuted
                                font.family: Theme.iconFont
                                font.pixelSize: 14
                            }
                        }

                        // Action pill
                        Rectangle {
                            Layout.preferredWidth: Math.max(76, actionLabel.implicitWidth + 22)
                            Layout.preferredHeight: 30
                            radius: 9
                            color: card.net && root.isNeutralAction(card.net)
                                ? (actionHover.hovered ? Theme.buttonHover : Theme.buttonBackground)
                                : Theme.accent

                            Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                            HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: function(event) {
                                    event.accepted = true
                                    if (!card.net) return
                                    root.selectedRow = card.flatIdx
                                    root.primaryAction(card.net)
                                }
                            }

                            Text {
                                id: actionLabel
                                anchors.centerIn: parent
                                text: card.net ? root.primaryLabel(card.net) : ""
                                color: card.net && root.isNeutralAction(card.net)
                                    ? Theme.textPrimary
                                    : Theme.background
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }
}
