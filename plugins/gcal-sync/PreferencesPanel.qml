import QtQuick
import QtQuick.Layouts
import "../../styles"
import "."

ColumnLayout {
    id: root
    spacing: 10

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: prefsCol.implicitHeight + 20
        radius: 10
        color: Theme.surface

        ColumnLayout {
            id: prefsCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            // Sync Interval Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text { text: "󰥔"; font.family: Theme.iconFont; font.pixelSize: 15; color: Theme.accent }

                Column {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { text: "Background Sync"; color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                    Text { text: "Auto-refresh interval across accounts"; color: Theme.textMuted; font.pixelSize: 9 }
                }

                RowLayout {
                    spacing: 4

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: syncMinHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: syncMinHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var next = Math.max(30, GCalService.syncIntervalMins - 30)
                                GCalService.updateSettings({ sync_interval_mins: next }, false)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "−"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }

                    Text {
                        text: GCalService.syncIntervalMins + "m"
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        font.bold: true
                        Layout.minimumWidth: 34
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: syncPlusHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: syncPlusHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var next = Math.min(240, GCalService.syncIntervalMins + 30)
                                GCalService.updateSettings({ sync_interval_mins: next }, false)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "+"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

            // Forecast Window Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text { text: "󰃭"; font.family: Theme.iconFont; font.pixelSize: 15; color: Theme.accent }

                Column {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { text: "Sync Horizon"; color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                    Text { text: "Months ahead fetched per account"; color: Theme.textMuted; font.pixelSize: 9 }
                }

                RowLayout {
                    spacing: 4

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: monMinHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: monMinHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var next = Math.max(1, GCalService.monthsAhead - 1)
                                GCalService.updateSettings({ months_ahead: next }, true)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "−"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }

                    Text {
                        text: GCalService.monthsAhead + "mo"
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        font.bold: true
                        Layout.minimumWidth: 34
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: monPlusHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: monPlusHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var next = Math.min(6, GCalService.monthsAhead + 1)
                                GCalService.updateSettings({ months_ahead: next }, true)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "+"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

            // Default Reminder Lead Time Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text { text: "󰂚"; font.family: Theme.iconFont; font.pixelSize: 15; color: Theme.accent }

                Column {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { text: "Default Reminder"; color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                    Text { text: "Lead time when event has no alarm"; color: Theme.textMuted; font.pixelSize: 9 }
                }

                RowLayout {
                    spacing: 4
                    readonly property var steps: [0, 5, 10, 15, 30, 60]

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: remMinHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: remMinHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var steps = [0, 5, 10, 15, 30, 60]
                                var cur = GCalService.defaultReminderMins
                                var next = 0
                                for (var i = steps.length - 1; i >= 0; i--) {
                                    if (steps[i] < cur) { next = steps[i]; break }
                                }
                                GCalService.updateSettings({ default_reminder_mins: next }, false)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "−"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }

                    Text {
                        text: GCalService.defaultReminderMins === 0 ? "At time" : (GCalService.defaultReminderMins + "m")
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        font.bold: true
                        Layout.minimumWidth: 42
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Rectangle {
                        width: 24; height: 24; radius: 6
                        color: remPlusHover.hovered ? Theme.buttonHover : Theme.surfaceVariant
                        HoverHandler { id: remPlusHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var steps = [0, 5, 10, 15, 30, 60]
                                var cur = GCalService.defaultReminderMins
                                var next = 60
                                for (var i = 0; i < steps.length; i++) {
                                    if (steps[i] > cur) { next = steps[i]; break }
                                }
                                GCalService.updateSettings({ default_reminder_mins: next }, false)
                            }
                        }
                        Text { anchors.centerIn: parent; text: "+"; color: Theme.textPrimary; font.pixelSize: 12 }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

            // Toggle Rows (Notifications, Digest, Dots, Descriptions, Locations, Mask All)
            Repeater {
                model: [
                    { key: "notifications_enabled", prop: "notificationsEnabled", title: "Event Notifications", desc: "Alert at scheduled event reminder times", refetch: false },
                    { key: "daily_digest", prop: "dailyDigest", title: "Daily Summary & Catch-Up", desc: "Morning summary of today's events, birthdays & missed alerts", refetch: false },
                    { key: "show_dots", prop: "showDots", title: "Calendar Day Dots", desc: "Show 3px colored dots under days with events", refetch: false },
                    { key: "show_descriptions", prop: "showDescriptions", title: "Event Descriptions", desc: "Show event notes inside Day Events view", refetch: false },
                    { key: "show_locations", prop: "showLocations", title: "Event Locations", desc: "Show room/link locations on event cards", refetch: false },
                    { key: "mask_all_details", prop: "maskAllDetails", title: "Privacy Mode (Mask All)", desc: "Hide titles, locations, and notes globally", refetch: true }
                ]

                delegate: RowLayout {
                    required property var modelData
                    readonly property bool active: !!GCalService[modelData.prop]
                    Layout.fillWidth: true
                    spacing: 8

                    Column {
                        Layout.fillWidth: true
                        spacing: 1
                        Text { text: modelData.title; color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                        Text { text: modelData.desc; color: Theme.textMuted; font.pixelSize: 9 }
                    }

                    Rectangle {
                        width: 38
                        height: 20
                        radius: 10
                        color: active ? Theme.accent : Theme.surfaceVariant

                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                var patch = {}
                                patch[modelData.key] = !active
                                GCalService.updateSettings(patch, modelData.refetch)
                            }
                        }

                        Rectangle {
                            width: 14
                            height: 14
                            radius: 7
                            y: 2
                            x: active ? parent.width - width - 3 : 3
                            color: active ? Theme.background : Theme.textMuted

                            Behavior on x {
                                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }
        }
    }
}
