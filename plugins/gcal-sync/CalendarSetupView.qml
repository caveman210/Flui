import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "../../core"
import "../../styles"
import "."

// Dedicated plugin-owned Island pane: Day Events, Accounts, and Calendar Settings.
FocusScope {
    id: root

    property var islandController: null
    readonly property bool isDayPane: GCalService.activePane === "day" && GCalService.selectedDate !== ""
    readonly property bool isSettingsPane: GCalService.activePane === "settings"

    function formatDayTitle(dateKey) {
        if (!dateKey) return "Day Events"
        var parts = dateKey.split("-")
        if (parts.length !== 3) return dateKey
        var d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        return d.toLocaleDateString(Qt.locale(), "ddd, MMM d")
    }

    function handleBack() {
        if (!isDayPane && GCalService.selectedDate !== "") {
            GCalService.activePane = "day"
            return
        }
        GCalService.selectedDate = ""
        GCalService.activePane = "accounts"
        ;(root.islandController || IslandController).openCalendar()
    }

    implicitWidth: 390
    implicitHeight: Math.min(580, headerRow.implicitHeight + paneFlickable.contentHeight + (isDayPane ? 48 : 88))

    Component.onCompleted: {
        forceActiveFocus()
        if (!GCalService.checking && GCalService.accounts.length === 0) {
            GCalService.refreshStatus()
        }
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
            root.handleBack()
            event.accepted = true
        }
    }

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 28
                height: 28
                radius: 14
                color: backHover.hovered ? Theme.buttonHover : Theme.surface

                Text {
                    anchors.centerIn: parent
                    text: "󰅁"
                    color: Theme.textSecondary
                    font.family: Theme.iconFont
                    font.pixelSize: 14
                }

                HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.handleBack() }
            }

            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true

                Text {
                    text: root.isDayPane
                        ? root.formatDayTitle(GCalService.selectedDate)
                        : (root.isSettingsPane ? "Calendar Settings" : "Calendar Accounts")
                    color: Theme.textPrimary
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: root.isDayPane
                        ? (dayEventsPanel.dayEvents.length + (dayEventsPanel.dayEvents.length === 1 ? " event" : " events") + " across " + GCalService.enabledAccounts.length + (GCalService.enabledAccounts.length === 1 ? " account" : " accounts"))
                        : "Google, Outlook, Apple, Proton, CalDAV & iCal"
                    color: Theme.textMuted
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            // Day navigation + Refresh + Settings controls in Day Events pane
            Rectangle {
                visible: root.isDayPane
                width: 24; height: 24; radius: 12
                color: prevDayHover.hovered ? Theme.buttonHover : Theme.surface
                Text { anchors.centerIn: parent; text: "󰅁"; color: Theme.textSecondary; font.family: Theme.iconFont; font.pixelSize: 12 }
                HoverHandler { id: prevDayHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: GCalService.stepSelectedDate(-1) }
            }

            Rectangle {
                visible: root.isDayPane
                width: 24; height: 24; radius: 12
                color: nextDayHover.hovered ? Theme.buttonHover : Theme.surface
                Text { anchors.centerIn: parent; text: "󰅂"; color: Theme.textSecondary; font.family: Theme.iconFont; font.pixelSize: 12 }
                HoverHandler { id: nextDayHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: GCalService.stepSelectedDate(1) }
            }

            Rectangle {
                visible: root.isDayPane
                width: 24; height: 24; radius: 12
                color: refHover.hovered ? Theme.buttonHover : Theme.surface
                Text { anchors.centerIn: parent; text: "󰑐"; color: GCalService.syncing ? Theme.accent : Theme.textSecondary; font.family: Theme.iconFont; font.pixelSize: 12 }
                HoverHandler { id: refHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { if (!GCalService.syncing) GCalService.fetchEvents() } }
            }

            Rectangle {
                visible: root.isDayPane
                width: 24; height: 24; radius: 12
                color: gearHover.hovered ? Theme.buttonHover : Theme.surface
                Text { anchors.centerIn: parent; text: "󰒓"; color: Theme.textSecondary; font.family: Theme.iconFont; font.pixelSize: 12 }
                HoverHandler { id: gearHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: GCalService.activePane = "settings" }
            }

            Text {
                visible: !root.isDayPane
                text: "󰃭"
                color: GCalService.enabledAccounts.length > 0 ? Theme.accent : Theme.textMuted
                font.family: Theme.iconFont
                font.pixelSize: 17
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // Accounts | Settings switcher when managing plugin
        Rectangle {
            visible: !root.isDayPane
            Layout.fillWidth: true
            implicitHeight: 30
            radius: 8
            color: Theme.surface

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 4

                Repeater {
                    model: [
                        { id: "accounts", label: "Accounts" },
                        { id: "settings", label: "Settings" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: (!root.isSettingsPane && modelData.id === "accounts") || (root.isSettingsPane && modelData.id === "settings")
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 6
                        color: active ? Theme.accent : (subTabHover.hovered ? Theme.buttonHover : "transparent")

                        HoverHandler { id: subTabHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: GCalService.activePane = modelData.id }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? Theme.background : Theme.textSecondary
                            font.pixelSize: 11
                            font.bold: active
                        }
                    }
                }
            }
        }

        Flickable {
            id: paneFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: root.isDayPane
                ? dayEventsPanel.implicitHeight
                : (root.isSettingsPane ? prefsPanel.implicitHeight : authPanel.implicitHeight)
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                policy: paneFlickable.contentHeight > paneFlickable.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
            }

            DayEventsPanel {
                id: dayEventsPanel
                visible: root.isDayPane
                width: paneFlickable.width - (paneFlickable.contentHeight > paneFlickable.height ? 8 : 0)
            }

            AuthPanel {
                id: authPanel
                visible: !root.isDayPane && !root.isSettingsPane
                width: paneFlickable.width - (paneFlickable.contentHeight > paneFlickable.height ? 8 : 0)
            }

            PreferencesPanel {
                id: prefsPanel
                visible: root.isSettingsPane
                width: paneFlickable.width - (paneFlickable.contentHeight > paneFlickable.height ? 8 : 0)
            }
        }
    }
}
