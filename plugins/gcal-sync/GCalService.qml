pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string scriptPath: Qt.resolvedUrl("gcal.py").toString().replace(/^file:\/\//, "")

    property var accounts: []
    property var oauthApps: ({})
    property var accountHealth: []
    property var events: []
    property string lastSync: ""
    property string selectedDate: ""
    property string activePane: "accounts"

    property int syncIntervalMins: 90
    property int monthsAhead: 4
    property bool showDots: true
    property bool showDescriptions: true
    property bool showLocations: true
    property bool maskAllDetails: false
    property bool notificationsEnabled: true
    property bool dailyDigest: true
    property int defaultReminderMins: 15

    property string pendingSettingsPayload: ""
    property bool refetchAfterSettings: false

    property bool checking: false
    property bool saving: false
    property bool authorizing: false
    property string authorizingAccountId: ""
    property bool syncing: false
    property string authUrl: ""
    property string errorMessage: ""
    property string infoMessage: ""

    property string pendingAddPayload: ""
    property bool authAfterAdd: false
    property string pendingUpdatePayload: ""
    property bool refetchAfterUpdate: false

    readonly property var enabledAccounts: {
        var out = []
        for (var i = 0; i < accounts.length; i++) {
            if (accounts[i] && accounts[i].enabled) out.push(accounts[i])
        }
        return out
    }

    readonly property var visibleEvents: {
        var visibleMap = {}
        for (var i = 0; i < accounts.length; i++) {
            var a = accounts[i]
            if (a && a.enabled && a.visible) visibleMap[a.id] = true
        }
        var out = []
        for (var j = 0; j < events.length; j++) {
            var ev = events[j]
            if (ev && visibleMap[ev.account_id]) out.push(ev)
        }
        return out
    }

    readonly property int attentionCount: {
        var count = 0
        for (var i = 0; i < accountHealth.length; i++) {
            var h = accountHealth[i]
            if (h && (h.status === "error" || h.status === "unauthenticated")) count++
        }
        return count
    }

    function stepSelectedDate(deltaDays) {
        if (!root.selectedDate) return
        var parts = root.selectedDate.split("-")
        if (parts.length !== 3) return
        var d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        d.setDate(d.getDate() + deltaDays)
        var y = d.getFullYear()
        var m = d.getMonth() + 1
        var day = d.getDate()
        root.selectedDate = y + "-" + (m < 10 ? "0" + m : m) + "-" + (day < 10 ? "0" + day : day)
    }

    function healthFor(accountId) {
        for (var i = 0; i < accountHealth.length; i++) {
            if (accountHealth[i] && accountHealth[i].account_id === accountId) return accountHealth[i]
        }
        return null
    }

    function maskIdentityForLog(identity) {
        var val = (identity || "").trim()
        if (!val) return ""
        var atIdx = val.indexOf("@")
        if (atIdx > 0) {
            var local = val.slice(0, atIdx)
            var domain = val.slice(atIdx + 1)
            return (local.length > 2 ? local.slice(0, 2) : local.slice(0, 1)) + "***@" + domain
        }
        return val
    }

    function logAccountTrace(prefix) {
        if (!root.accounts || root.accounts.length === 0) {
            console.log("[gcal-sync] " + prefix + ": no accounts connected")
            return
        }
        var parts = []
        for (var i = 0; i < root.accounts.length; i++) {
            var a = root.accounts[i]
            var h = root.healthFor(a.id)
            var state = !a.enabled
                ? "paused"
                : (!a.authenticated
                    ? "disconnected(sign-in-needed)"
                    : (h ? (h.status + "(" + h.event_count + ")") : "connected"))
            var tag = (a.provider_label || a.provider) + "·" + a.label
            var maskedId = root.maskIdentityForLog(a.identity)
            if (maskedId) tag += " [" + maskedId + "]"
            if (a.calendars && a.calendars.length > 0) {
                tag += " {" + (a.selected_calendars ? a.selected_calendars.length : 0) + "/" + a.calendars.length + " cals}"
            }
            parts.push(tag + " => " + state + (a.visible ? "" : " [hidden]"))
        }
        console.log("[gcal-sync] " + prefix + ": " + parts.join(" | "))
    }

    function applyStatusData(data) {
        if (!data) return
        if (Array.isArray(data.accounts)) root.accounts = data.accounts
        if (data.oauth_apps) root.oauthApps = data.oauth_apps
        if (Array.isArray(data.account_health)) root.accountHealth = data.account_health
        if (data.settings) {
            var s = data.settings
            if (s.sync_interval_mins !== undefined) root.syncIntervalMins = s.sync_interval_mins
            if (s.months_ahead !== undefined) root.monthsAhead = s.months_ahead
            if (s.show_dots !== undefined) root.showDots = !!s.show_dots
            if (s.show_descriptions !== undefined) root.showDescriptions = !!s.show_descriptions
            if (s.show_locations !== undefined) root.showLocations = !!s.show_locations
            if (s.mask_all_details !== undefined) root.maskAllDetails = !!s.mask_all_details
            if (s.notifications_enabled !== undefined) root.notificationsEnabled = !!s.notifications_enabled
            if (s.daily_digest !== undefined) root.dailyDigest = !!s.daily_digest
            if (s.default_reminder_mins !== undefined) root.defaultReminderMins = s.default_reminder_mins
        }
    }

    function refreshStatus() {
        if (statusProc.running) return
        root.checking = true
        statusProc.running = true
    }

    function loadCachedEvents() {
        if (cachedProc.running) return
        cachedProc.running = true
    }

    function fetchEvents() {
        if (root.syncing || eventsProc.running) return
        root.syncing = true
        eventsProc.running = true
    }

    function addAccount(payload, startAuthAfterAdd) {
        root.errorMessage = ""
        root.infoMessage = ""
        root.saving = true
        root.authAfterAdd = !!startAuthAfterAdd
        root.pendingAddPayload = JSON.stringify(payload) + "\n"
        addProc.running = false
        addProc.running = true
    }

    function updateAccount(patchObj, refetch) {
        root.errorMessage = ""
        root.refetchAfterUpdate = !!refetch
        // Optimistic UI update for snappy toggles
        var copy = root.accounts.slice()
        for (var i = 0; i < copy.length; i++) {
            if (copy[i] && copy[i].id === patchObj.id) {
                var merged = Object.assign({}, copy[i], patchObj)
                copy[i] = merged
                break
            }
        }
        root.accounts = copy

        root.pendingUpdatePayload = JSON.stringify(patchObj) + "\n"
        updateProc.running = false
        updateProc.running = true
    }

    function updateSettings(patchObj, refetch) {
        root.errorMessage = ""
        root.refetchAfterSettings = !!refetch
        if (patchObj.sync_interval_mins !== undefined) root.syncIntervalMins = patchObj.sync_interval_mins
        if (patchObj.months_ahead !== undefined) root.monthsAhead = patchObj.months_ahead
        if (patchObj.show_dots !== undefined) root.showDots = !!patchObj.show_dots
        if (patchObj.show_descriptions !== undefined) root.showDescriptions = !!patchObj.show_descriptions
        if (patchObj.show_locations !== undefined) root.showLocations = !!patchObj.show_locations
        if (patchObj.mask_all_details !== undefined) root.maskAllDetails = !!patchObj.mask_all_details
        if (patchObj.notifications_enabled !== undefined) root.notificationsEnabled = !!patchObj.notifications_enabled
        if (patchObj.daily_digest !== undefined) root.dailyDigest = !!patchObj.daily_digest
        if (patchObj.default_reminder_mins !== undefined) root.defaultReminderMins = patchObj.default_reminder_mins

        root.pendingSettingsPayload = JSON.stringify(patchObj) + "\n"
        settingsProc.running = false
        settingsProc.running = true
    }

    function removeAccount(accountId) {
        root.errorMessage = ""
        root.infoMessage = ""
        removeProc.command = ["python3", root.scriptPath, "remove-account", accountId]
        removeProc.running = false
        removeProc.running = true
    }

    function refreshCalendars(accountId) {
        root.errorMessage = ""
        root.infoMessage = "Refreshing calendars..."
        calRefreshProc.command = ["python3", root.scriptPath, "refresh-calendars", accountId]
        calRefreshProc.running = false
        calRefreshProc.running = true
    }

    function startAuth(accountId) {
        root.errorMessage = ""
        root.infoMessage = "Opening browser for sign-in..."
        root.authorizing = true
        root.authorizingAccountId = accountId
        root.authUrl = ""
        authProc.command = ["python3", root.scriptPath, "auth", accountId]
        authProc.running = false
        authProc.running = true
    }

    function cancelAuth() {
        if (authProc.running) authProc.running = false
        root.authorizing = false
        root.authorizingAccountId = ""
        root.authUrl = ""
        root.infoMessage = "Sign-in cancelled."
    }

    function openAuthUrl() {
        if (!root.authUrl) return
        openUrlProc.command = ["xdg-open", root.authUrl]
        openUrlProc.running = false
        openUrlProc.running = true
    }

    function logoutAll() {
        root.errorMessage = ""
        root.infoMessage = ""
        logoutProc.running = false
        logoutProc.running = true
    }

    Process {
        id: cachedProc
        command: ["python3", root.scriptPath, "cached-events"]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    root.applyStatusData(data)
                    if (Array.isArray(data.events) && root.events.length === 0) {
                        root.events = data.events
                    }
                } catch (e) {
                    // Ignore cache read issues
                }
            }
        }
    }

    Process {
        id: statusProc
        command: ["python3", root.scriptPath, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.checking = false
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    root.errorMessage = ""
                    root.applyStatusData(data)
                    root.logAccountTrace("status")
                    if (root.enabledAccounts.length > 0) {
                        root.loadCachedEvents()
                        root.fetchEvents()
                    } else {
                        root.events = []
                    }
                } catch (e) {
                    root.errorMessage = "Failed to load calendar accounts."
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) root.checking = false
        }
    }

    Process {
        id: addProc
        command: ["python3", root.scriptPath, "add-account"]
        stdinEnabled: true
        onStarted: {
            if (root.pendingAddPayload.length > 0) {
                addProc.write(root.pendingAddPayload)
                root.pendingAddPayload = ""
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root.saving = false
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (data.status === "ok") {
                        root.applyStatusData(data)
                        root.errorMessage = ""
                        var newId = data.account ? data.account.id : ""
                        if (root.authAfterAdd && newId !== "") {
                            root.authAfterAdd = false
                            root.startAuth(newId)
                        } else {
                            root.infoMessage = "Account added."
                            root.fetchEvents()
                        }
                    } else {
                        root.authAfterAdd = false
                        root.errorMessage = data.message || "Failed to add account."
                    }
                } catch (e) {
                    root.authAfterAdd = false
                    root.errorMessage = "Unexpected response adding account."
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 && root.saving) {
                root.saving = false
                root.authAfterAdd = false
                root.errorMessage = "Helper exited while adding account."
            }
        }
    }

    Process {
        id: updateProc
        command: ["python3", root.scriptPath, "update-account"]
        stdinEnabled: true
        onStarted: {
            if (root.pendingUpdatePayload.length > 0) {
                updateProc.write(root.pendingUpdatePayload)
                root.pendingUpdatePayload = ""
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (data.status === "ok") {
                        root.applyStatusData(data)
                        if (root.refetchAfterUpdate) {
                            root.refetchAfterUpdate = false
                            root.fetchEvents()
                        }
                    } else {
                        root.refetchAfterUpdate = false
                        root.errorMessage = data.message || "Failed to update account."
                    }
                } catch (e) {
                    root.refetchAfterUpdate = false
                }
            }
        }
    }

    Process {
        id: settingsProc
        command: ["python3", root.scriptPath, "update-settings"]
        stdinEnabled: true
        onStarted: {
            if (root.pendingSettingsPayload.length > 0) {
                settingsProc.write(root.pendingSettingsPayload)
                root.pendingSettingsPayload = ""
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (data.status === "ok") {
                        root.applyStatusData(data)
                        if (root.refetchAfterSettings) {
                            root.refetchAfterSettings = false
                            root.fetchEvents()
                        }
                    } else {
                        root.refetchAfterSettings = false
                        root.errorMessage = data.message || "Failed to update settings."
                    }
                } catch (e) {
                    root.refetchAfterSettings = false
                }
            }
        }
    }

    Process {
        id: removeProc
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    root.applyStatusData(data)
                    root.infoMessage = "Account removed."
                    root.fetchEvents()
                } catch (e) {
                    root.errorMessage = "Failed to remove account."
                }
            }
        }
    }

    Process {
        id: calRefreshProc
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (data.status === "ok") {
                        root.applyStatusData(data)
                        root.infoMessage = "Sub-calendars updated."
                        root.fetchEvents()
                    } else {
                        root.errorMessage = data.message || "Failed to refresh sub-calendars."
                    }
                } catch (e) {
                    root.errorMessage = "Failed to parse calendar list."
                }
            }
        }
    }

    Process {
        id: authProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                var raw = line.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    if (data.event === "auth_url" && data.url) {
                        root.authUrl = data.url
                        root.infoMessage = "Complete sign-in in your browser..."
                    } else if (data.status === "authenticated") {
                        root.authorizing = false
                        root.authorizingAccountId = ""
                        root.authUrl = ""
                        root.errorMessage = ""
                        root.infoMessage = "Account connected."
                        root.applyStatusData(data)
                        root.fetchEvents()
                    } else if (data.status === "error" || data.status === "failed") {
                        root.authorizing = false
                        root.authorizingAccountId = ""
                        root.authUrl = ""
                        root.infoMessage = ""
                        root.errorMessage = data.message || "Authentication failed."
                    }
                } catch (e) {
                    // Ignore partial output
                }
            }
        }
        onExited: {
            if (root.authorizing) {
                root.authorizing = false
                root.authorizingAccountId = ""
                root.authUrl = ""
            }
        }
    }

    Process {
        id: eventsProc
        command: ["python3", root.scriptPath, "events"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.syncing = false
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    root.applyStatusData(data)
                    if (Array.isArray(data.events)) {
                        root.events = data.events
                    }
                    root.lastSync = data.last_sync || ""
                    root.logAccountTrace("sync")
                } catch (e) {
                    root.errorMessage = "Failed to parse synced events."
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 && root.syncing) root.syncing = false
        }
    }

    Process {
        id: logoutProc
        command: ["python3", root.scriptPath, "logout"]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim()
                if (!raw) return
                try {
                    var data = JSON.parse(raw)
                    root.applyStatusData(data)
                } catch (e) {
                    root.accounts = []
                    root.oauthApps = ({})
                }
                root.events = []
                root.accountHealth = []
                root.lastSync = ""
                root.errorMessage = ""
                root.infoMessage = "All calendar accounts cleared."
            }
        }
    }

    Process {
        id: openUrlProc
    }

    Component.onCompleted: {
        root.refreshStatus()
    }
}
