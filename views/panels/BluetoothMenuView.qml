import QtQuick
import QtQuick.Layouts
import QtQuick.Controls 2.15

import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

import "../../core"
import "../../services"
import "../../services/connectivity"
import "../../styles"

// Bluetooth device picker with grouped sections (Connected, Paired,
// Available), battery pills, hover states, keyboard navigation, and a
// dedicated Bluetooth Files sub-view (opened via the folder icon beside
// the spinner) for sending, receiving, and watching incoming files.
FocusScope {
    id: root

    readonly property var adapter: BluetoothService.adapter
    readonly property bool scanning: !!adapter && adapter.discovering

    property var rows: []          // [{ type: "header", label, count } | { type: "device", dev, flatIndex }]
    property var deviceList: []    // flat array of BluetoothDevice for keyboard nav
    property int selectedRow: 0

    // Separate sub-view state for Bluetooth Files
    property bool filesMode: false

    readonly property var transferableDevices: {
        const out = []
        for (let i = 0; i < root.deviceList.length; ++i) {
            const d = root.deviceList[i]
            if (d && (d.connected || d.paired))
                out.push(d)
        }
        return out
    }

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

        if (adapter && BluetoothService.enabled) {
            adapter.discovering = true
            scanTimer.restart()
        }
    }

    Component.onDestruction: {
        if (adapter)
            adapter.discovering = false
        BluetoothTransferService.filesViewOpen = false
    }

    Timer {
        id: scanTimer
        interval: 15000
        repeat: false

        onTriggered: {
            if (root.adapter)
                root.adapter.discovering = false
        }
    }

    Connections {
        target: root.adapter ? root.adapter.devices : null

        function onValuesChanged() {
            Qt.callLater(root.rebuild)
        }
    }

    function rowIndexForDeviceIndex(devIdx) {
        for (let i = 0; i < root.rows.length; ++i) {
            if (root.rows[i].type === "device" && root.rows[i].flatIndex === devIdx)
                return i
        }
        return -1
    }

    onSelectedRowChanged: {
        Qt.callLater(function() {
            const idx = root.rowIndexForDeviceIndex(root.selectedRow)
            if (idx >= 0)
                deviceListView.positionViewAtIndex(idx, ListView.Contain)
        })
    }

    Keys.onPressed: function(event) {
        switch (event.key) {
        case Qt.Key_Up:
        case Qt.Key_K:
            if (!root.filesMode && root.selectedRow > 0)
                root.selectedRow--
            event.accepted = true
            break

        case Qt.Key_Down:
        case Qt.Key_J:
            if (!root.filesMode && root.selectedRow < root.deviceList.length - 1)
                root.selectedRow++
            event.accepted = true
            break

        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!root.filesMode)
                root.activateSelected()
            event.accepted = true
            break

        case Qt.Key_Escape:
            if (root.filesMode)
                root.closeFilesView()
            else
                IslandController.reset()
            event.accepted = true
            break
        }
    }

    // =========================================================
    // LIST MODEL
    // =========================================================

    function deviceLabel(dev) {
        return String(
            dev.name
            || dev.deviceName
            || dev.address
            || "Unknown device"
        )
    }

    function rebuild() {
        const connected = []
        const paired = []
        const available = []

        if (root.adapter && root.adapter.devices) {
            const devs = root.adapter.devices.values
            for (let i = 0; i < devs.length; ++i) {
                const dev = devs[i]
                if (!dev || dev.blocked)
                    continue

                if (dev.connected)
                    connected.push(dev)
                else if (dev.paired || dev.pairing)
                    paired.push(dev)
                else
                    available.push(dev)
            }
        }

        const byName = function(a, b) {
            return deviceLabel(a).localeCompare(deviceLabel(b))
        }
        connected.sort(byName)
        paired.sort(byName)
        available.sort(byName)

        const flat = []
        const built = []

        const pushSection = function(label, items) {
            if (items.length === 0)
                return
            built.push({ type: "header", label: label, count: items.length })
            for (let i = 0; i < items.length; ++i) {
                built.push({ type: "device", dev: items[i], flatIndex: flat.length })
                flat.push(items[i])
            }
        }

        pushSection("CONNECTED", connected)
        pushSection("PAIRED", paired)
        pushSection("AVAILABLE", available)

        root.deviceList = flat
        root.rows = built

        if (root.selectedRow >= flat.length)
            root.selectedRow = Math.max(0, flat.length - 1)
    }

    // =========================================================
    // ACTIONS
    // =========================================================

    function primaryAction(dev) {
        if (!dev || !BluetoothService.enabled)
            return

        if (dev.pairing) {
            dev.cancelPair()
            return
        }

        if (dev.connected) {
            dev.disconnect()
            return
        }

        if (dev.paired) {
            dev.connect()
            return
        }

        dev.pair()
    }

    function activateSelected() {
        if (root.deviceList.length === 0)
            return

        primaryAction(
            root.deviceList[Math.min(root.selectedRow, root.deviceList.length - 1)]
        )
    }

    function rescan() {
        if (!root.adapter || !BluetoothService.enabled)
            return

        root.adapter.discovering = false
        Qt.callLater(function() {
            if (root.adapter && BluetoothService.enabled)
                root.adapter.discovering = true
        })
        scanTimer.restart()
    }

    function openFilesView() {
        root.filesMode = true
        BluetoothTransferService.filesViewOpen = true
    }

    function closeFilesView() {
        root.filesMode = false
        BluetoothTransferService.filesViewOpen = false
        root.forceActiveFocus()
    }

    // =========================================================
    // LABELS
    // =========================================================

    function deviceGlyph(dev) {
        const icon = String(dev.icon || "")

        if (icon.indexOf("audio") >= 0
            || icon.indexOf("headset") >= 0
            || icon.indexOf("headphone") >= 0)
            return "󰋋"

        if (icon.indexOf("keyboard") >= 0)
            return "󰌌"

        if (icon.indexOf("mouse") >= 0)
            return "󰍽"

        if (icon.indexOf("phone") >= 0)
            return "󰏲"

        if (icon.indexOf("computer") >= 0)
            return "󰟀"

        if (icon.indexOf("watch") >= 0)
            return "󰖉"

        if (icon.indexOf("gamepad") >= 0 || icon.indexOf("joystick") >= 0)
            return "󰊴"

        return dev.connected ? "󰂱" : "󰂯"
    }

    function batteryPercent(dev) {
        if (!dev || !dev.batteryAvailable)
            return -1
        const pct = Math.round(Number(dev.battery) * 100)
        return (isNaN(pct) || pct < 0 || pct > 100) ? -1 : pct
    }

    function statusText(dev) {
        switch (dev.state) {
        case BluetoothDeviceState.Connected:
            return "Connected"
        case BluetoothDeviceState.Connecting:
            return "Connecting…"
        case BluetoothDeviceState.Disconnecting:
            return "Disconnecting…"
        default:
            if (dev.pairing)
                return "Pairing…"
            return dev.paired ? "Offline" : "Available"
        }
    }

    function primaryLabel(dev) {
        if (dev.pairing) return "Cancel"
        if (dev.connected) return "Disconnect"
        if (dev.paired) return "Connect"
        return "Pair"
    }

    function isNeutralAction(dev) {
        return dev.connected || dev.pairing
    }

    // =========================================================
    // UI
    // =========================================================

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // =====================================================
        // MAIN BLUETOOTH VIEW
        // =====================================================
        ColumnLayout {
            visible: !root.filesMode
            Layout.fillWidth: true
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 10
                    color: BluetoothService.enabled
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                        : Theme.buttonBackground

                    Text {
                        anchors.centerIn: parent
                        text: BluetoothService.enabled ? "󰂯" : "󰂲"
                        color: BluetoothService.enabled ? Theme.accent : Theme.textMuted
                        font.family: Theme.iconFont
                        font.pixelSize: 18
                    }
                }

                ColumnLayout {
                    spacing: 1

                    Text {
                        text: "Bluetooth"
                        color: Theme.textPrimary
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Text {
                        text: !BluetoothService.enabled
                            ? "Turned off"
                            : root.scanning
                                ? "Scanning for devices…"
                                : BluetoothService.connectedCount > 0
                                    ? BluetoothService.connectedCount + " connected"
                                    : "Ready to connect"
                        color: BluetoothService.enabled && BluetoothService.connectedCount > 0
                            ? Theme.success
                            : Theme.textSecondary
                        font.pixelSize: 11
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Folder icon -> opens separate Bluetooth Files sub-view
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    radius: 10
                    visible: BluetoothService.enabled
                    color: BluetoothTransferService.receiveEnabled || BluetoothTransferService.busy
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                        : (filesHover.hovered ? Theme.buttonHover : Theme.buttonBackground)

                    Behavior on color {
                        ColorAnimation { duration: Theme.animationFast }
                    }

                    HoverHandler { id: filesHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.openFilesView() }

                    Text {
                        anchors.centerIn: parent
                        text: "󰉋"
                        color: BluetoothTransferService.receiveEnabled || BluetoothTransferService.busy
                            ? Theme.accent
                            : Theme.textPrimary
                        font.family: Theme.iconFont
                        font.pixelSize: 15
                    }
                }

                // Rescan button with centered circular spinner
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    radius: 10
                    visible: BluetoothService.enabled
                    color: rescanHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                    Behavior on color {
                        ColorAnimation { duration: Theme.animationFast }
                    }

                    HoverHandler { id: rescanHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.rescan() }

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

                    Item {
                        anchors.centerIn: parent
                        visible: root.scanning
                        width: 16
                        height: 16

                        Canvas {
                            id: btSpinnerCanvas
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
                    color: BluetoothService.enabled ? Theme.accent : Theme.buttonBackground

                    Behavior on color {
                        ColorAnimation { duration: Theme.animationFast }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: BluetoothService.toggle() }

                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        y: 3
                        x: BluetoothService.enabled ? parent.width - width - 3 : 3
                        color: BluetoothService.enabled ? Theme.background : Theme.textSecondary

                        Behavior on x {
                            NumberAnimation { duration: Theme.animationFast; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }

            // Empty / off state
            Item {
                visible: !BluetoothService.enabled || root.deviceList.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: 118

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: !BluetoothService.enabled ? "󰂲" : (root.scanning ? "󰂰" : "󰂯")
                        color: Theme.textMuted
                        font.family: Theme.iconFont
                        font.pixelSize: 28
                        opacity: 0.7
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: !BluetoothService.enabled
                            ? "Bluetooth is off"
                            : root.scanning
                                ? "Searching for nearby devices…"
                                : "No devices found"
                        color: Theme.textSecondary
                        font.pixelSize: 12
                    }
                }
            }

            // Grouped device list
            ListView {
                id: deviceListView
                visible: BluetoothService.enabled && root.rows.length > 0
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

                    width: deviceListView.width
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

                    // Device card
                    Rectangle {
                        id: card
                        visible: itemWrap.modelData.type === "device"
                        readonly property var dev: itemWrap.modelData.dev || null
                        readonly property int flatIdx: itemWrap.modelData.flatIndex !== undefined ? itemWrap.modelData.flatIndex : -1
                        readonly property bool isSelected: flatIdx === root.selectedRow
                        readonly property int battPct: dev ? root.batteryPercent(dev) : -1

                        anchors.fill: parent
                        radius: 12
                        color: rowHover.hovered || isSelected
                            ? Qt.rgba(Theme.surface.r + 0.04, Theme.surface.g + 0.04, Theme.surface.b + 0.04, 1)
                            : Theme.surface
                        border.width: 1
                        border.color: dev && dev.connected
                            ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.45)
                            : (isSelected ? Theme.borderSelected : Theme.border)

                        Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animationFast } }

                        HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }

                        TapHandler {
                            onTapped: {
                                if (!card.dev) return
                                root.selectedRow = card.flatIdx
                                root.primaryAction(card.dev)
                            }
                        }

                        Connections {
                            target: card.dev

                            function onConnectedChanged() { Qt.callLater(root.rebuild) }
                            function onPairedChanged() { Qt.callLater(root.rebuild) }
                            function onNameChanged() { Qt.callLater(root.rebuild) }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            // Icon badge
                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 10
                                color: card.dev && card.dev.connected
                                    ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.16)
                                    : Theme.buttonBackground

                                Text {
                                    anchors.centerIn: parent
                                    text: card.dev ? root.deviceGlyph(card.dev) : "󰂯"
                                    color: card.dev && card.dev.connected ? Theme.success : Theme.textPrimary
                                    font.family: Theme.iconFont
                                    font.pixelSize: 18
                                }
                            }

                            // Name + state + battery pill
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: card.dev ? root.deviceLabel(card.dev) : ""
                                    color: Theme.textPrimary
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    spacing: 6

                                    Text {
                                        text: card.dev ? root.statusText(card.dev) : ""
                                        color: card.dev && card.dev.connected ? Theme.success : Theme.textSecondary
                                        font.pixelSize: 11
                                    }

                                    Rectangle {
                                        visible: card.battPct >= 0
                                        implicitWidth: battText.implicitWidth + 10
                                        implicitHeight: 16
                                        radius: 8
                                        color: card.battPct <= 20
                                            ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                            : Theme.buttonBackground

                                        Text {
                                            id: battText
                                            anchors.centerIn: parent
                                            text: "󰁹 " + card.battPct + "%"
                                            color: card.battPct <= 20 ? Theme.danger : Theme.textSecondary
                                            font.family: Theme.iconFont
                                            font.pixelSize: 10
                                        }
                                    }
                                }
                            }

                            // Send file button -> opens Files sub-view with this device pre-selected
                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 9
                                visible: !!card.dev && (card.dev.paired || card.dev.connected)
                                color: sendHover.hovered
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                    : "transparent"

                                Behavior on color { ColorAnimation { duration: Theme.animationFast } }

                                HoverHandler { id: sendHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: function(event) {
                                        event.accepted = true
                                        if (card.dev)
                                            BluetoothTransferService.openPicker(card.dev)
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰁟"
                                    color: sendHover.hovered ? Theme.accent : Theme.textMuted
                                    font.family: Theme.iconFont
                                    font.pixelSize: 14
                                }
                            }

                            // Forget button
                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 9
                                visible: !!card.dev && (card.dev.paired || card.dev.connected)
                                color: forgetHover.hovered
                                    ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                    : "transparent"

                                Behavior on color { ColorAnimation { duration: Theme.animationFast } }

                                HoverHandler { id: forgetHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: function(event) {
                                        event.accepted = true
                                        if (card.dev)
                                            card.dev.forget()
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
                                color: card.dev && root.isNeutralAction(card.dev)
                                    ? (actionHover.hovered ? Theme.buttonHover : Theme.buttonBackground)
                                    : Theme.accent

                                Behavior on color { ColorAnimation { duration: Theme.animationFast } }

                                HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: function(event) {
                                        event.accepted = true
                                        if (!card.dev) return
                                        root.selectedRow = card.flatIdx
                                        root.primaryAction(card.dev)
                                    }
                                }

                                Text {
                                    id: actionLabel
                                    anchors.centerIn: parent
                                    text: card.dev ? root.primaryLabel(card.dev) : ""
                                    color: card.dev && root.isNeutralAction(card.dev)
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

        // =====================================================
        // SEPARATE BLUETOOTH FILES SUB-VIEW
        // =====================================================
        ColumnLayout {
            visible: root.filesMode
            Layout.fillWidth: true
            spacing: 12

            // Sub-view header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 10
                    color: backHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                    Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                    HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.closeFilesView() }

                    Text {
                        anchors.centerIn: parent
                        text: "󰁍"
                        color: Theme.textPrimary
                        font.family: Theme.iconFont
                        font.pixelSize: 16
                    }
                }

                ColumnLayout {
                    spacing: 1

                    Text {
                        text: "Bluetooth Files"
                        color: Theme.textPrimary
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Text {
                        text: BluetoothTransferService.receiveEnabled
                            ? "Receive open · notifying on incoming files"
                            : "Receive closed · no incoming alerts"
                        color: BluetoothTransferService.receiveEnabled
                            ? Theme.success
                            : Theme.textSecondary
                        font.pixelSize: 11
                    }
                }

                Item { Layout.fillWidth: true }
            }

            // Receive channel toggle card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 52
                radius: 12
                color: BluetoothTransferService.receiveEnabled
                    ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.12)
                    : Theme.surface
                border.width: 1
                border.color: BluetoothTransferService.receiveEnabled
                    ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.45)
                    : Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 9
                        color: BluetoothTransferService.receiveEnabled
                            ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.2)
                            : Theme.buttonBackground

                        Text {
                            anchors.centerIn: parent
                            text: "󰁝"
                            color: BluetoothTransferService.receiveEnabled ? Theme.success : Theme.textSecondary
                            font.family: Theme.iconFont
                            font.pixelSize: 16
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Receive channel"
                            color: Theme.textPrimary
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        Text {
                            text: BluetoothTransferService.receiveEnabled
                                ? "Open · saves to ~/Downloads & notifies on arrival"
                                : "Closed · turn on to accept & be notified"
                            color: BluetoothTransferService.receiveEnabled ? Theme.success : Theme.textSecondary
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 24
                        radius: 12
                        color: BluetoothTransferService.receiveEnabled ? Theme.success : Theme.buttonBackground

                        Behavior on color { ColorAnimation { duration: Theme.animationFast } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: BluetoothTransferService.toggleReceive() }

                        Rectangle {
                            width: 18
                            height: 18
                            radius: 9
                            y: 3
                            x: BluetoothTransferService.receiveEnabled ? parent.width - width - 3 : 3
                            color: BluetoothTransferService.receiveEnabled ? Theme.background : Theme.textSecondary

                            Behavior on x {
                                NumberAnimation { duration: Theme.animationFast; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }

            // Active / recent transfer progress banner
            Rectangle {
                visible: BluetoothTransferService.state !== "idle"
                Layout.fillWidth: true
                implicitHeight: transferCol.implicitHeight + 20
                radius: 12
                color: Theme.surface
                border.width: 1
                border.color: BluetoothTransferService.state === "error"
                    ? Theme.danger
                    : BluetoothTransferService.state === "complete"
                        ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.5)
                        : Theme.borderSelected

                ColumnLayout {
                    id: transferCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: BluetoothTransferService.state === "complete"
                                ? "󰄬"
                                : BluetoothTransferService.state === "error"
                                    ? "󰅖"
                                    : "󰁟"
                            color: BluetoothTransferService.state === "complete"
                                ? Theme.success
                                : BluetoothTransferService.state === "error"
                                    ? Theme.danger
                                    : Theme.accent
                            font.family: Theme.iconFont
                            font.pixelSize: 15
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: (BluetoothTransferService.queueTotal > 1
                                        ? (Math.min(BluetoothTransferService.queueIndex + 1, BluetoothTransferService.queueTotal) + "/" + BluetoothTransferService.queueTotal + " · ")
                                        : "")
                                    + BluetoothTransferService.fileName + " → " + BluetoothTransferService.deviceName
                                color: Theme.textPrimary
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }

                            Text {
                                Layout.fillWidth: true
                                text: BluetoothTransferService.state === "complete"
                                    ? "Sent successfully"
                                    : BluetoothTransferService.state === "error" || BluetoothTransferService.state === "cancelled"
                                        ? (BluetoothTransferService.errorMessage || "Transfer failed")
                                        : BluetoothTransferService.state === "connecting"
                                            ? "Connecting…"
                                            : (BluetoothTransferService.percent + "% · "
                                                + BluetoothTransferService.formatBytes(BluetoothTransferService.transferred)
                                                + " / "
                                                + BluetoothTransferService.formatBytes(BluetoothTransferService.totalSize))
                                color: BluetoothTransferService.state === "error"
                                    ? Theme.danger
                                    : BluetoothTransferService.state === "complete"
                                        ? Theme.success
                                        : Theme.textSecondary
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.max(52, txActionLabel.implicitWidth + 14)
                            Layout.preferredHeight: 24
                            radius: 8
                            color: txActionHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                            HoverHandler { id: txActionHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    if (BluetoothTransferService.busy)
                                        BluetoothTransferService.cancel()
                                    else
                                        BluetoothTransferService.clearStatus()
                                }
                            }

                            Text {
                                id: txActionLabel
                                anchors.centerIn: parent
                                text: BluetoothTransferService.busy ? "Cancel" : "Dismiss"
                                color: Theme.textPrimary
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Rectangle {
                        visible: BluetoothTransferService.busy
                        Layout.fillWidth: true
                        implicitHeight: 4
                        radius: 2
                        color: Theme.buttonBackground

                        Rectangle {
                            width: parent.width * Math.max(0.05, BluetoothTransferService.percent / 100)
                            height: parent.height
                            radius: 2
                            color: Theme.accent

                            Behavior on width {
                                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }

            // Recent incoming files with properties (shown once any file arrives while Receive is open)
            Rectangle {
                visible: BluetoothTransferService.receivedFiles.length > 0
                Layout.fillWidth: true
                implicitHeight: recvListCol.implicitHeight + 20
                radius: 12
                color: Theme.surface
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    id: recvListCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Text {
                        text: "RECEIVED FILES"
                        color: Theme.textMuted
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                    }

                    Repeater {
                        model: BluetoothTransferService.receivedFiles.slice(0, 6)

                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "󰄬"
                                color: Theme.success
                                font.family: Theme.iconFont
                                font.pixelSize: 13
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: Theme.textPrimary
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideMiddle
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: BluetoothTransferService.formatBytes(modelData.size)
                                        + (modelData.receivedAt ? (" · " + modelData.receivedAt) : "")
                                        + " · ~/Downloads"
                                    color: Theme.textMuted
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            // Compact footer with small Send button pinned to bottom-right
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    visible: BluetoothTransferService.lastErrorLog !== ""
                    text: "Error logged to ~/.cache/flui/bt-transfer.log"
                    color: Theme.danger
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }

                Item {
                    Layout.fillWidth: BluetoothTransferService.lastErrorLog === ""
                }

                Rectangle {
                    Layout.preferredWidth: smallSendLabel.implicitWidth + 24
                    Layout.preferredHeight: 30
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    radius: 9
                    color: Theme.accent

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: BluetoothTransferService.openPicker(null) }

                    RowLayout {
                        id: smallSendLabel
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: "󰁟"
                            color: Theme.background
                            font.family: Theme.iconFont
                            font.pixelSize: 13
                        }

                        Text {
                            text: "Send"
                            color: Theme.background
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }
}
