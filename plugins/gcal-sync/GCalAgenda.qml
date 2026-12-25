import QtQuick
import QtQuick.Layouts
import "../../styles"
import "../../services"
import "."

// Headless CalendarView bridge + minimal Connect/Attention bar (no permanent agenda pane).
Item {
    id: root

    property var pluginService: null
    property var islandController: null
    property var slotContext: null

    readonly property bool showUnconfigured: GCalService.enabledAccounts.length === 0
    readonly property bool showAttention: GCalService.enabledAccounts.length > 0 && (GCalService.attentionCount > 0 || GCalService.errorMessage !== "")
    readonly property bool hasContent: showUnconfigured || showAttention

    visible: hasContent
    Layout.fillWidth: true
    implicitWidth: 314
    implicitHeight: hasContent ? mainCol.implicitHeight : 0

    function openPluginPane(paneName) {
        GCalService.activePane = paneName || "accounts"
        if (root.islandController) {
            root.islandController.openPluginView("gcal-sync", "center")
        } else if (root.pluginService) {
            root.pluginService.openView("gcal-sync", "center")
        } else {
            PluginService.openView("gcal-sync", "center")
        }
    }

    function pushDayDots() {
        if (!root.slotContext || !root.slotContext.setDayDots) return
        if (!GCalService.showDots) {
            root.slotContext.setDayDots({})
            return
        }
        var dots = {}
        var evs = GCalService.visibleEvents || []
        for (var i = 0; i < evs.length; i++) {
            var ev = evs[i]
            if (ev && ev.date && !dots[ev.date]) {
                dots[ev.date] = ev.account_color || Theme.accent.toString()
            }
        }
        root.slotContext.setDayDots(dots)
    }

    onSlotContextChanged: pushDayDots()

    Connections {
        target: root.slotContext
        ignoreUnknownSignals: true
        function onSelectedDateChanged() {
            if (!root.slotContext || !root.slotContext.selectedDate) return
            if (GCalService.enabledAccounts.length === 0) return
            GCalService.selectedDate = root.slotContext.selectedDate
            root.slotContext.clearSelection()
            root.openPluginPane("day")
        }
    }

    Connections {
        target: GCalService
        function onVisibleEventsChanged() { root.pushDayDots() }
        function onAccountsChanged() { root.pushDayDots() }
        function onShowDotsChanged() { root.pushDayDots() }
    }

    Component.onCompleted: {
        if (!GCalService.checking && GCalService.accounts.length === 0) {
            GCalService.refreshStatus()
        }
        pushDayDots()
    }

    Component.onDestruction: {
        if (root.slotContext && root.slotContext.setDayDots) {
            root.slotContext.setDayDots({})
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 6

        Rectangle {
            visible: root.showAttention
            Layout.fillWidth: true
            implicitHeight: warnRow.implicitHeight + 10
            radius: 6
            color: Theme.surfaceVariant

            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    GCalService.selectedDate = ""
                    root.openPluginPane("accounts")
                }
            }

            RowLayout {
                id: warnRow
                anchors.fill: parent
                anchors.margins: 5
                spacing: 6

                Text {
                    text: GCalService.attentionCount > 0
                        ? (GCalService.attentionCount + (GCalService.attentionCount === 1 ? " account needs attention" : " accounts need attention") + " · Manage")
                        : GCalService.errorMessage
                    color: Theme.danger
                    font.pixelSize: 9
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        Rectangle {
            visible: root.showUnconfigured
            Layout.fillWidth: true
            implicitHeight: 38
            radius: 8
            color: Theme.surface

            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Text {
                    text: "󰃭"
                    color: Theme.accent
                    font.family: Theme.iconFont
                    font.pixelSize: 15
                }

                Text {
                    text: GCalService.accounts.length > 0 ? "All accounts paused" : "Connect Calendar Accounts"
                    color: Theme.textPrimary
                    font.pixelSize: 11
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: btnText.implicitWidth + 14
                    implicitHeight: 24
                    radius: 6
                    color: authHover.hovered ? Theme.accentHover : Theme.accent

                    HoverHandler { id: authHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            GCalService.selectedDate = ""
                            root.openPluginPane("accounts")
                        }
                    }

                    Text {
                        id: btnText
                        anchors.centerIn: parent
                        text: GCalService.accounts.length > 0 ? "Manage" : "Connect"
                        color: Theme.background
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }
    }
}
