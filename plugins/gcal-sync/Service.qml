import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: root

    property var pendingNotifs: []

    function scheduleCheck() {
        if (checkNotifProc.running) return
        checkNotifProc.running = true
    }

    function pumpNotifs() {
        if (notifyProc.running || root.pendingNotifs.length === 0) return
        var item = root.pendingNotifs.shift()
        notifyProc.command = [
            "notify-send",
            "-a", "Flui Calendar",
            "-i", "x-office-calendar",
            "-u", item.urgency || "normal",
            item.title || "Calendar Reminder",
            item.body || ""
        ]
        notifyProc.running = true
    }

    Component.onCompleted: {
        if (!GCalService.checking && GCalService.accounts.length === 0) {
            GCalService.refreshStatus()
        }
        // Run initial catch-up check after cached events load
        startupCheckTimer.restart()
    }

    Connections {
        target: GCalService
        function onEventsChanged() { root.scheduleCheck() }
        function onNotificationsEnabledChanged() { root.scheduleCheck() }
        function onDailyDigestChanged() { root.scheduleCheck() }
        function onDefaultReminderMinsChanged() { root.scheduleCheck() }
    }

    Timer {
        id: startupCheckTimer
        interval: 1500
        repeat: false
        onTriggered: root.scheduleCheck()
    }

    Timer {
        interval: Math.max(15, GCalService.syncIntervalMins) * 60 * 1000
        running: GCalService.enabledAccounts.length > 0
        repeat: true
        onTriggered: GCalService.fetchEvents()
    }

    // Dynamic exact-time wake timer for next scheduled reminder (capped at 30m for day rollover / suspend wake)
    Timer {
        id: notifWakeTimer
        interval: 1800000
        running: GCalService.notificationsEnabled && GCalService.enabledAccounts.length > 0
        repeat: true
        onTriggered: root.scheduleCheck()
    }

    Process {
        id: checkNotifProc
        command: ["python3", GCalService.scriptPath, "check-notifications"]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (Array.isArray(data.due) && data.due.length > 0) {
                        var q = root.pendingNotifs.slice()
                        for (var i = 0; i < data.due.length; i++) {
                            q.push(data.due[i])
                        }
                        root.pendingNotifs = q
                        root.pumpNotifs()
                    }
                    // Aim wake timer directly at next scheduled reminder (or 30m max)
                    if (data.next_wake_ms !== null && data.next_wake_ms !== undefined) {
                        notifWakeTimer.interval = Math.max(1000, Math.min(1800000, data.next_wake_ms))
                    } else {
                        notifWakeTimer.interval = 1800000
                    }
                    notifWakeTimer.restart()
                } catch (e) {
                    // Ignore malformed response
                }
            }
        }
    }

    Process {
        id: notifyProc
        onExited: root.pumpNotifs()
    }
}
