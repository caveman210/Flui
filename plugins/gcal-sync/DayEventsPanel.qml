import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../styles"
import "."

ColumnLayout {
    id: root
    spacing: 8

    readonly property var dayEvents: {
        if (!GCalService.selectedDate) return []
        var out = []
        var evs = GCalService.visibleEvents || []
        for (var i = 0; i < evs.length; i++) {
            var ev = evs[i]
            if (ev && ev.date === GCalService.selectedDate) out.push(ev)
        }
        return out
    }

    // Multi-Account Visibility Filter Chips
    Flow {
        visible: GCalService.enabledAccounts.length > 1
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: GCalService.enabledAccounts
            delegate: Rectangle {
                required property var modelData
                implicitWidth: chipRow.implicitWidth + 12
                implicitHeight: 22
                radius: 11
                color: modelData.visible ? Theme.surfaceVariant : Theme.surface
                opacity: modelData.visible ? 1.0 : 0.55

                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: GCalService.updateAccount({ id: modelData.id, visible: !modelData.visible }, false)
                }

                RowLayout {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: modelData.color
                    }

                    Text {
                        text: modelData.label
                        color: modelData.visible ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 10
                        font.bold: modelData.visible
                    }
                }
            }
        }
    }

    // Empty Day State
    Rectangle {
        visible: root.dayEvents.length === 0
        Layout.fillWidth: true
        implicitHeight: 46
        radius: 10
        color: Theme.surface

        Text {
            anchors.centerIn: parent
            text: GCalService.syncing ? "Syncing events..." : "No events scheduled for this day"
            color: Theme.textMuted
            font.pixelSize: 11
        }
    }

    // Expanded Events List for Selected Day
    Repeater {
        model: root.dayEvents
        delegate: Rectangle {
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: evCol.implicitHeight + 16
            radius: 10
            color: eventHover.hovered ? Theme.surfaceVariant : Theme.surface

            HoverHandler {
                id: eventHover
                cursorShape: modelData.htmlLink ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            TapHandler {
                onTapped: {
                    if (modelData.htmlLink) {
                        openLinkProc.command = ["xdg-open", modelData.htmlLink]
                        openLinkProc.running = false
                        openLinkProc.running = true
                    }
                }
            }

            // Left account color strip
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 5
                width: 3
                radius: 2
                color: modelData.account_color || Theme.accent
            }

            ColumnLayout {
                id: evCol
                anchors.fill: parent
                anchors.leftMargin: 15
                anchors.rightMargin: 12
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 5

                // Time + Title
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        implicitWidth: evTime.implicitWidth + 10
                        implicitHeight: 19
                        radius: 5
                        color: Theme.surfaceVariant
                        Layout.alignment: Qt.AlignTop

                        Text {
                            id: evTime
                            anchors.centerIn: parent
                            text: modelData.time_short || modelData.time || "All Day"
                            color: Theme.accent
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }

                    Text {
                        text: modelData.summary || "(No Title)"
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.bold: true
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }

                // Account Provenance
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: modelData.account_color || Theme.accent
                    }

                    Text {
                        text: {
                            var base = (modelData.provider_label || modelData.provider || "") + " · " + (modelData.account_label || "")
                            var extra = modelData.account_identity || modelData.calendar_name || ""
                            return extra !== "" ? (base + " (" + extra + ")") : base
                        }
                        color: Theme.textMuted
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Location
                Text {
                    visible: GCalService.showLocations && modelData.location && modelData.location.length > 0
                    text: "󰍎 " + (modelData.location || "")
                    color: Theme.textMuted
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                // Description
                Text {
                    visible: GCalService.showDescriptions && modelData.description && modelData.description.length > 0
                    text: modelData.description || ""
                    color: Theme.textSecondary
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    Process {
        id: openLinkProc
    }
}
