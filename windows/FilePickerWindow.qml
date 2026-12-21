import QtQuick
import QtQuick.Layouts
import QtQuick.Controls 2.15

import Quickshell
import Quickshell.Bluetooth
import Quickshell.Wayland

import "../services/connectivity"
import "../styles"

// Compact Bluetooth target device sub-shell opened after the native
// XDG Desktop Portal FileChooser returns one or more selected files.
// Lets the user pair, connect, and send directly to any BT device.
PanelWindow {
    id: root

    readonly property bool isOpen: BluetoothTransferService.pickerOpen
    readonly property var adapter: BluetoothService.adapter
    readonly property bool scanning: !!adapter && adapter.discovering
    readonly property var pendingPaths: BluetoothTransferService.pendingFilePaths || []

    property var btRows: []

    visible: isOpen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    color: "transparent"

    onIsOpenChanged: {
        if (isOpen) {
            rebuildBtRows()
            if (root.adapter && BluetoothService.enabled) {
                root.adapter.discovering = true
                scanTimer.restart()
            }
        } else if (root.adapter) {
            root.adapter.discovering = false
        }
    }

    Connections {
        target: root.adapter ? root.adapter.devices : null
        function onValuesChanged() {
            if (root.isOpen)
                Qt.callLater(root.rebuildBtRows)
        }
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

    function close() {
        if (root.adapter)
            root.adapter.discovering = false
        BluetoothTransferService.closePicker()
    }

    function deviceLabel(dev) {
        return String(dev.name || dev.deviceName || dev.address || "Unknown device")
    }

    function deviceGlyph(dev) {
        const icon = String(dev.icon || "")
        if (icon.indexOf("audio") >= 0 || icon.indexOf("headset") >= 0 || icon.indexOf("headphone") >= 0) return "󰋋"
        if (icon.indexOf("keyboard") >= 0) return "󰌌"
        if (icon.indexOf("mouse") >= 0) return "󰍽"
        if (icon.indexOf("phone") >= 0) return "󰏲"
        if (icon.indexOf("computer") >= 0) return "󰟀"
        return dev.connected ? "󰂱" : "󰂯"
    }

    function rebuildBtRows() {
        const connected = []
        const paired = []
        const available = []

        if (root.adapter && root.adapter.devices) {
            const devs = root.adapter.devices.values
            for (let i = 0; i < devs.length; ++i) {
                const dev = devs[i]
                if (!dev || dev.blocked) continue
                if (dev.connected) connected.push(dev)
                else if (dev.paired || dev.pairing) paired.push(dev)
                else available.push(dev)
            }
        }

        const byName = function(a, b) {
            return deviceLabel(a).localeCompare(deviceLabel(b))
        }
        connected.sort(byName)
        paired.sort(byName)
        available.sort(byName)

        const built = []
        const pushSection = function(label, items) {
            if (items.length === 0) return
            built.push({ type: "header", label: label, count: items.length })
            for (let i = 0; i < items.length; ++i)
                built.push({ type: "device", dev: items[i] })
        }
        pushSection("CONNECTED", connected)
        pushSection("PAIRED", paired)
        pushSection("AVAILABLE", available)
        root.btRows = built
    }

    function sendToDevice(dev) {
        if (!dev || root.pendingPaths.length === 0)
            return
        const paths = root.pendingPaths.slice()
        BluetoothTransferService.sendFiles(dev.address, deviceLabel(dev), paths)
        close()
    }

    function rescanBt() {
        if (!root.adapter || !BluetoothService.enabled)
            return
        root.adapter.discovering = false
        Qt.callLater(function() {
            if (root.adapter && BluetoothService.enabled)
                root.adapter.discovering = true
        })
        scanTimer.restart()
    }

    // Translucent backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        TapHandler {
            onTapped: root.close()
        }
    }

    // Centered Bluetooth device sub-shell card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(480, parent.width - 40)
        height: Math.min(460, parent.height - 60)
        radius: 18
        color: Theme.background
        border.width: 1
        border.color: Theme.border

        TapHandler {}

        FocusScope {
            anchors.fill: parent
            focus: root.isOpen

            Keys.onEscapePressed: function(event) {
                root.close()
                event.accepted = true
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Send via Bluetooth"
                            color: Theme.textPrimary
                            font.pixelSize: 16
                            font.bold: true
                        }

                        Text {
                            text: root.pendingPaths.length + " file"
                                + (root.pendingPaths.length === 1 ? "" : "s")
                                + " selected · pair or connect to send"
                            color: Theme.textSecondary
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    // Centered rescan spinner
                    Rectangle {
                        visible: BluetoothService.enabled
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 10
                        color: rescanHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                        HoverHandler { id: rescanHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.rescanBt() }

                        Text {
                            anchors.centerIn: parent
                            visible: !root.scanning
                            text: "󰑓"
                            color: Theme.textPrimary
                            font.family: Theme.iconFontMono
                            font.pixelSize: 14
                        }

                        Item {
                            anchors.centerIn: parent
                            visible: root.scanning
                            width: 16
                            height: 16

                            Canvas {
                                anchors.fill: parent
                                antialiasing: true
                                property color strokeColor: Theme.accent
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

                    // Close button
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 10
                        color: closeHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                        HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.close() }

                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            color: Theme.textPrimary
                            font.family: Theme.iconFont
                            font.pixelSize: 14
                        }
                    }
                }

                // Device list
                ListView {
                    id: btPickerList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.btRows

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Item {
                        required property int index
                        required property var modelData
                        width: btPickerList.width
                        height: modelData.type === "header" ? 24 : 58

                        Text {
                            visible: modelData.type === "header"
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            text: modelData.type === "header" ? (modelData.label + "  " + modelData.count) : ""
                            color: Theme.textMuted
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                        }

                        Rectangle {
                            id: devCard
                            visible: modelData.type === "device"
                            readonly property var dev: modelData.dev || null
                            anchors.fill: parent
                            radius: 12
                            color: Theme.surface
                            border.width: 1
                            border.color: dev && dev.connected
                                ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.45)
                                : Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    radius: 9
                                    color: devCard.dev && devCard.dev.connected
                                        ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.16)
                                        : Theme.buttonBackground

                                    Text {
                                        anchors.centerIn: parent
                                        text: devCard.dev ? root.deviceGlyph(devCard.dev) : "󰂯"
                                        color: devCard.dev && devCard.dev.connected ? Theme.success : Theme.textPrimary
                                        font.family: Theme.iconFont
                                        font.pixelSize: 17
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: devCard.dev ? root.deviceLabel(devCard.dev) : ""
                                        color: Theme.textPrimary
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: devCard.dev
                                            ? (devCard.dev.connected ? "Connected" : (devCard.dev.pairing ? "Pairing…" : (devCard.dev.paired ? "Offline" : "Available")))
                                            : ""
                                        color: devCard.dev && devCard.dev.connected ? Theme.success : Theme.textSecondary
                                        font.pixelSize: 11
                                    }
                                }

                                Rectangle {
                                    visible: !!devCard.dev && !devCard.dev.connected
                                    Layout.preferredWidth: Math.max(66, pairBtnLabel.implicitWidth + 16)
                                    Layout.preferredHeight: 28
                                    radius: 8
                                    color: pairHover.hovered ? Theme.buttonHover : Theme.buttonBackground

                                    HoverHandler { id: pairHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            if (!devCard.dev) return
                                            if (devCard.dev.pairing) devCard.dev.cancelPair()
                                            else if (devCard.dev.paired) devCard.dev.connect()
                                            else devCard.dev.pair()
                                        }
                                    }

                                    Text {
                                        id: pairBtnLabel
                                        anchors.centerIn: parent
                                        text: devCard.dev && devCard.dev.pairing
                                            ? "Cancel"
                                            : (devCard.dev && devCard.dev.paired ? "Connect" : "Pair")
                                        color: Theme.textPrimary
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }

                                Rectangle {
                                    visible: !!devCard.dev && (devCard.dev.connected || devCard.dev.paired)
                                    Layout.preferredWidth: sendBtnLabel.implicitWidth + 20
                                    Layout.preferredHeight: 28
                                    radius: 8
                                    color: Theme.accent

                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.sendToDevice(devCard.dev) }

                                    Text {
                                        id: sendBtnLabel
                                        anchors.centerIn: parent
                                        text: "Send"
                                        color: Theme.background
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
