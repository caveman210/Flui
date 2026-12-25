import QtQuick
import QtQuick.Layouts
import "../../styles"
import "."

ColumnLayout {
    id: root
    spacing: 10

    property string newProvider: "google"
    property string selectedColor: "#60A5FA"
    property bool addFormExpanded: GCalService.accounts.length === 0
    property string expandedAccountId: ""
    property bool useSavedOAuth: true
    property bool showOAuthSecret: false
    property bool showCaldavPass: false

    readonly property var colorPalette: [
        "#60A5FA", "#4ADE80", "#FBBF24", "#C084FC",
        "#FB7185", "#2DD4BF", "#F97316", "#A78BFA"
    ]

    readonly property var providerChoices: [
        { id: "google", label: "Google" },
        { id: "outlook", label: "Outlook" },
        { id: "apple", label: "Apple" },
        { id: "proton", label: "Proton" },
        { id: "caldav", label: "CalDAV" },
        { id: "ical", label: "iCal" }
    ]

    function savedOAuthFor(prov) {
        return GCalService.oauthApps && GCalService.oauthApps[prov]
            ? GCalService.oauthApps[prov]
            : ({ has_creds: false, client_id_hint: "" })
    }

    // Feedback Banner
    Rectangle {
        visible: GCalService.errorMessage !== "" || GCalService.infoMessage !== ""
        Layout.fillWidth: true
        implicitHeight: bannerText.implicitHeight + 12
        radius: 8
        color: GCalService.errorMessage !== "" ? Theme.surfaceVariant : Theme.surface

        Text {
            id: bannerText
            anchors.fill: parent
            anchors.margins: 6
            text: GCalService.errorMessage !== "" ? GCalService.errorMessage : GCalService.infoMessage
            color: GCalService.errorMessage !== "" ? Theme.danger : Theme.textPrimary
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }
    }

    // Live OAuth Waiting Box
    Rectangle {
        visible: GCalService.authorizing
        Layout.fillWidth: true
        implicitHeight: authProgressCol.implicitHeight + 14
        radius: 8
        color: Theme.surfaceVariant

        ColumnLayout {
            id: authProgressCol
            anchors.fill: parent
            anchors.margins: 7
            spacing: 6

            Text {
                text: "Waiting for browser sign-in — approve read-only calendar access to connect this account."
                color: Theme.textPrimary
                font.pixelSize: 10
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    visible: GCalService.authUrl !== ""
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: 6
                    color: reopenHover.hovered ? Theme.buttonHover : Theme.surfaceVariant

                    HoverHandler { id: reopenHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: GCalService.openAuthUrl() }

                    Text {
                        anchors.centerIn: parent
                        text: "Re-open Browser"
                        color: Theme.textPrimary
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                Rectangle {
                    implicitWidth: 68
                    implicitHeight: 24
                    radius: 6
                    color: cancelHover.hovered ? Theme.danger : Theme.surfaceVariant

                    HoverHandler { id: cancelHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: GCalService.cancelAuth() }

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: cancelHover.hovered ? Theme.background : Theme.danger
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------
    // CONNECTED ACCOUNTS LIST
    // ---------------------------------------------------------
    RowLayout {
        visible: GCalService.accounts.length > 0
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "Accounts (" + GCalService.accounts.length + ")"
            color: Theme.textPrimary
            font.pixelSize: 11
            font.bold: true
            Layout.fillWidth: true
        }

        Rectangle {
            implicitWidth: syncAllTxt.implicitWidth + 12
            implicitHeight: 22
            radius: 6
            color: syncAllHover.hovered ? Theme.buttonHover : Theme.surfaceVariant

            HoverHandler { id: syncAllHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: GCalService.fetchEvents() }

            Text {
                id: syncAllTxt
                anchors.centerIn: parent
                text: GCalService.syncing ? "Syncing..." : "Sync All"
                color: Theme.textSecondary
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    Repeater {
        model: GCalService.accounts
        delegate: Rectangle {
            id: accCard
            required property var modelData
            readonly property var health: GCalService.healthFor(modelData.id)
            readonly property bool expanded: root.expandedAccountId === modelData.id

            Layout.fillWidth: true
            implicitHeight: accCol.implicitHeight + 16
            radius: 10
            color: expanded ? Theme.surfaceVariant : Theme.surface
            opacity: modelData.enabled ? 1.0 : 0.72

            ColumnLayout {
                id: accCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                // Main row: Color dot + Identity + Quick Controls
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 10
                        height: 10
                        radius: 5
                        color: modelData.color
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            spacing: 5
                            Text {
                                text: modelData.provider_label + " · " + modelData.label
                                color: Theme.textPrimary
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.maximumWidth: 165
                            }
                            Rectangle {
                                visible: modelData.mask_details
                                implicitWidth: maskBadge.implicitWidth + 6
                                implicitHeight: 14
                                radius: 4
                                color: Theme.surfaceVariant
                                Text {
                                    id: maskBadge
                                    anchors.centerIn: parent
                                    text: "Masked"
                                    color: Theme.textMuted
                                    font.pixelSize: 8
                                }
                            }
                        }

                        Text {
                            text: {
                                if (!modelData.enabled) return "Sync paused" + (modelData.identity ? (" • " + modelData.identity) : "")
                                if (!modelData.authenticated || (accCard.health && accCard.health.status === "unauthenticated"))
                                    return (accCard.health && accCard.health.error) ? accCard.health.error : ("Sign-in required" + (modelData.identity ? (" • " + modelData.identity) : ""))
                                if (accCard.health && accCard.health.status === "error")
                                    return "Error: " + (accCard.health.error || "Sync failed")
                                if (accCard.health && accCard.health.status === "cached")
                                    return "Cached • " + (modelData.identity || modelData.provider_label)
                                var cnt = accCard.health ? accCard.health.event_count : null
                                var prefix = modelData.identity || modelData.provider_label
                                return cnt !== null ? (prefix + " • " + cnt + " events") : prefix
                            }
                            color: (!modelData.authenticated || (accCard.health && (accCard.health.status === "error" || accCard.health.status === "unauthenticated")))
                                ? Theme.danger
                                : Theme.textMuted
                            font.pixelSize: 9
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    // Show/Hide in Agenda button
                    Rectangle {
                        width: 24
                        height: 24
                        radius: 6
                        color: visHover.hovered ? Theme.buttonHover : Theme.background
                        opacity: modelData.visible ? 1.0 : 0.55

                        HoverHandler { id: visHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: GCalService.updateAccount({ id: modelData.id, visible: !modelData.visible }, false)
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.visible ? "󰈈" : "󰈉"
                            color: modelData.visible ? Theme.textPrimary : Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 12
                        }
                    }

                    // Access / Sync Enable toggle
                    Rectangle {
                        width: 24
                        height: 24
                        radius: 6
                        color: enHover.hovered ? Theme.buttonHover : (modelData.enabled ? Theme.accent : Theme.surfaceVariant)

                        HoverHandler { id: enHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: GCalService.updateAccount({ id: modelData.id, enabled: !modelData.enabled }, true)
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.enabled ? "󰄬" : "󰜺"
                            color: modelData.enabled ? Theme.background : Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 12
                        }
                    }

                    // Expand / Configure button
                    Rectangle {
                        width: 24
                        height: 24
                        radius: 6
                        color: expHover.hovered ? Theme.buttonHover : Theme.surfaceVariant

                        HoverHandler { id: expHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: root.expandedAccountId = accCard.expanded ? "" : modelData.id
                        }

                        Text {
                            anchors.centerIn: parent
                            text: accCard.expanded ? "󰅃" : "󰅀"
                            color: Theme.textSecondary
                            font.family: Theme.iconFont
                            font.pixelSize: 12
                        }
                    }
                }

                // Expanded Account Editor (Color, Masking, Sub-calendars, Re-auth, Remove)
                ColumnLayout {
                    visible: accCard.expanded
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

                    // Color swatches + Mask Details toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: root.colorPalette
                            delegate: Rectangle {
                                required property string modelData
                                width: 14
                                height: 14
                                radius: 7
                                color: modelData
                                border.width: accCard.modelData.color === modelData ? 2 : 0
                                border.color: Theme.textPrimary

                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: GCalService.updateAccount({ id: accCard.modelData.id, color: modelData }, true)
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: maskTxt.implicitWidth + 10
                            implicitHeight: 20
                            radius: 5
                            color: modelData.mask_details ? Theme.accent : Theme.background

                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: GCalService.updateAccount({ id: modelData.id, mask_details: !modelData.mask_details }, true)
                            }

                            Text {
                                id: maskTxt
                                anchors.centerIn: parent
                                text: modelData.mask_details ? "Busy Only" : "Show Titles"
                                color: modelData.mask_details ? Theme.background : Theme.textSecondary
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }

                    // Sub-calendars selection (Google, Outlook, Apple, CalDAV)
                    ColumnLayout {
                        visible: (modelData.provider === "google" || modelData.provider === "outlook" || modelData.provider === "apple" || modelData.provider === "caldav")
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "Sub-calendars"
                                color: Theme.textSecondary
                                font.pixelSize: 10
                                font.bold: true
                                Layout.fillWidth: true
                            }
                            Text {
                                text: "󰑐 Refresh"
                                color: refCalHover.hovered ? Theme.accent : Theme.textMuted
                                font.pixelSize: 9
                                HoverHandler { id: refCalHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: GCalService.refreshCalendars(modelData.id) }
                            }
                        }

                        Repeater {
                            model: modelData.calendars || []
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool checked: accCard.modelData.selected_calendars.indexOf(modelData.id) !== -1
                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: 6
                                color: calRowHover.hovered ? Theme.buttonHover : (checked ? Theme.surface : Theme.background)

                                HoverHandler { id: calRowHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        var sel = (accCard.modelData.selected_calendars || []).slice()
                                        var idx = sel.indexOf(modelData.id)
                                        if (idx === -1) sel.push(modelData.id)
                                        else if (sel.length > 1) sel.splice(idx, 1)
                                        GCalService.updateAccount({ id: accCard.modelData.id, selected_calendars: sel }, true)
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: checked ? "󰄲" : "󰄱"
                                        color: checked ? Theme.accent : Theme.textMuted
                                        font.family: Theme.iconFont
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        text: modelData.name || modelData.id
                                        color: Theme.textPrimary
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }

                    // Bottom actions: Re-auth + Remove
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            visible: modelData.provider === "google" || modelData.provider === "outlook"
                            Layout.fillWidth: true
                            implicitHeight: 26
                            radius: 6
                            color: reauthHover.hovered ? Theme.accentHover : Theme.background

                            HoverHandler { id: reauthHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    if (!GCalService.authorizing) GCalService.startAuth(modelData.id)
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: (modelData.authenticated && !(accCard.health && accCard.health.status === "unauthenticated")) ? "Re-authenticate" : "Sign In Now"
                                color: Theme.textPrimary
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: modelData.provider !== "google" && modelData.provider !== "outlook"
                            implicitWidth: 86
                            implicitHeight: 26
                            radius: 6
                            color: rmHover.hovered ? Theme.danger : Theme.background

                            HoverHandler { id: rmHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: GCalService.removeAccount(modelData.id) }

                            Text {
                                anchors.centerIn: parent
                                text: "Remove"
                                color: rmHover.hovered ? Theme.background : Theme.danger
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------
    // ADD ACCOUNT SECTION
    // ---------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: addHeaderRow.implicitHeight + 12
        radius: 8
        color: addToggleHover.hovered ? Theme.buttonHover : Theme.surface

        HoverHandler { id: addToggleHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.addFormExpanded = !root.addFormExpanded }

        RowLayout {
            id: addHeaderRow
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6

            Text {
                text: root.addFormExpanded ? "󰅃" : "󰐕"
                color: Theme.accent
                font.family: Theme.iconFont
                font.pixelSize: 13
            }
            Text {
                text: "Add Calendar Account"
                color: Theme.textPrimary
                font.pixelSize: 11
                font.bold: true
                Layout.fillWidth: true
            }
        }
    }

    Rectangle {
        visible: root.addFormExpanded
        Layout.fillWidth: true
        implicitHeight: addFormCol.implicitHeight + 18
        radius: 10
        color: Theme.surface

        ColumnLayout {
            id: addFormCol
            anchors.fill: parent
            anchors.margins: 9
            spacing: 8

            // Provider Grid (3x2)
            GridLayout {
                Layout.fillWidth: true
                columns: 3
                rowSpacing: 4
                columnSpacing: 4

                Repeater {
                    model: root.providerChoices
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: root.newProvider === modelData.id
                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: 6
                        color: active ? Theme.accent : (provHover.hovered ? Theme.buttonHover : Theme.background)

                        HoverHandler { id: provHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.newProvider = modelData.id
                                root.useSavedOAuth = root.savedOAuthFor(modelData.id).has_creds
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? Theme.background : Theme.textSecondary
                            font.pixelSize: 10
                            font.bold: active
                        }
                    }
                }
            }

            // Account Label + Color Swatches
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: Theme.background
                    border.width: labelInput.activeFocus ? 1 : 0
                    border.color: Theme.accent

                    TextInput {
                        id: labelInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        selectByMouse: true
                        clip: true

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: labelInput.text === ""
                            text: "Nickname (e.g. Work, Personal)"
                            color: Theme.textMuted
                            font.pixelSize: 10
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: "Tag:"
                    color: Theme.textMuted
                    font.pixelSize: 10
                }
                Repeater {
                    model: root.colorPalette
                    delegate: Rectangle {
                        required property string modelData
                        width: 14
                        height: 14
                        radius: 7
                        color: modelData
                        border.width: root.selectedColor === modelData ? 2 : 0
                        border.color: Theme.textPrimary
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.selectedColor = modelData }
                    }
                }
                Item { Layout.fillWidth: true }
            }

            // OAuth fields (Google / Outlook)
            ColumnLayout {
                visible: root.newProvider === "google" || root.newProvider === "outlook"
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    visible: root.savedOAuthFor(root.newProvider).has_creds
                    Layout.fillWidth: true
                    implicitHeight: 28
                    radius: 7
                    color: root.useSavedOAuth ? Theme.surfaceVariant : Theme.background

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.useSavedOAuth = !root.useSavedOAuth }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text {
                            text: root.useSavedOAuth ? "󰄲" : "󰄱"
                            color: root.useSavedOAuth ? Theme.accent : Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 12
                        }
                        Text {
                            text: "Reuse saved OAuth app (" + root.savedOAuthFor(root.newProvider).client_id_hint + ")"
                            color: Theme.textPrimary
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                ColumnLayout {
                    visible: !root.savedOAuthFor(root.newProvider).has_creds || !root.useSavedOAuth
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: root.newProvider === "google"
                            ? "Enter Google Desktop App OAuth credentials (saved once for future Google accounts)."
                            : "Enter Microsoft Entra / Azure App Client ID (Desktop/Mobile redirect http://127.0.0.1)."
                        color: Theme.textMuted
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: 7
                        color: Theme.background
                        border.width: oauthCidInput.activeFocus ? 1 : 0
                        border.color: Theme.accent

                        TextInput {
                            id: oauthCidInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.pixelSize: 11
                            selectByMouse: true
                            clip: true

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: oauthCidInput.text === ""
                                text: "Client ID"
                                color: Theme.textMuted
                                font.pixelSize: 10
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: 7
                        color: Theme.background
                        border.width: oauthSecretInput.activeFocus ? 1 : 0
                        border.color: Theme.accent

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            TextInput {
                                id: oauthSecretInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary
                                font.pixelSize: 11
                                echoMode: root.showOAuthSecret ? TextInput.Normal : TextInput.Password
                                passwordCharacter: "•"
                                selectByMouse: true
                                clip: true
                                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: oauthSecretInput.text === ""
                                    text: root.newProvider === "google" ? "Client Secret" : "Client Secret (optional for PKCE)"
                                    color: Theme.textMuted
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                text: root.showOAuthSecret ? "󰈉" : "󰈈"
                                color: Theme.textMuted
                                font.family: Theme.iconFont
                                font.pixelSize: 12
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: root.showOAuthSecret = !root.showOAuthSecret }
                            }
                        }
                    }
                }
            }

            // Private iCal / Proton fields
            ColumnLayout {
                visible: root.newProvider === "ical" || root.newProvider === "proton"
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.newProvider === "proton"
                        ? "Paste your Proton Calendar secret share .ics link (no browser or OAuth needed)."
                        : "Paste any private HTTPS / webcal:// .ics link (Outlook, Google Secret, Nextcloud, etc.)."
                    color: Theme.textMuted
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: Theme.background
                    border.width: feedUrlInput.activeFocus ? 1 : 0
                    border.color: Theme.accent

                    TextInput {
                        id: feedUrlInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        selectByMouse: true
                        clip: true

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: feedUrlInput.text === ""
                            text: "https://.../calendar.ics"
                            color: Theme.textMuted
                            font.pixelSize: 10
                        }
                    }
                }
            }

            // Apple iCloud / CalDAV fields
            ColumnLayout {
                visible: root.newProvider === "apple" || root.newProvider === "caldav"
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.newProvider === "apple"
                        ? "Sign in with your Apple ID + App-Specific Password (calendars auto-discovered via caldav.icloud.com)."
                        : "Connect any CalDAV server (Nextcloud, Fastmail, Radicale, Baïkal)."
                    color: Theme.textMuted
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                Rectangle {
                    visible: root.newProvider === "caldav"
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: Theme.background
                    border.width: davUrlInput.activeFocus ? 1 : 0
                    border.color: Theme.accent

                    TextInput {
                        id: davUrlInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        selectByMouse: true
                        clip: true

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: davUrlInput.text === ""
                            text: "https://dav.example.com/..."
                            color: Theme.textMuted
                            font.pixelSize: 10
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: Theme.background
                    border.width: davUserInput.activeFocus ? 1 : 0
                    border.color: Theme.accent

                    TextInput {
                        id: davUserInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 11
                        selectByMouse: true
                        clip: true

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: davUserInput.text === ""
                            text: root.newProvider === "apple" ? "Apple ID (email)" : "Username / Email"
                            color: Theme.textMuted
                            font.pixelSize: 10
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: Theme.background
                    border.width: davPassInput.activeFocus ? 1 : 0
                    border.color: Theme.accent

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        TextInput {
                            id: davPassInput
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            font.pixelSize: 11
                            echoMode: root.showCaldavPass ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            selectByMouse: true
                            clip: true
                            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: davPassInput.text === ""
                                text: "App-Specific Password"
                                color: Theme.textMuted
                                font.pixelSize: 10
                            }
                        }

                        Text {
                            text: root.showCaldavPass ? "󰈉" : "󰈈"
                            color: Theme.textMuted
                            font.family: Theme.iconFont
                            font.pixelSize: 12
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.showCaldavPass = !root.showCaldavPass }
                        }
                    }
                }
            }

            // Submit Button
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: 8
                color: submitHover.hovered ? Theme.accentHover : Theme.accent
                opacity: (GCalService.saving || GCalService.authorizing) ? 0.6 : 1.0

                HoverHandler { id: submitHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (GCalService.saving || GCalService.authorizing) return
                        var lbl = labelInput.text.trim()
                        if (root.newProvider === "google" || root.newProvider === "outlook") {
                            var useSaved = root.savedOAuthFor(root.newProvider).has_creds && root.useSavedOAuth
                            GCalService.addAccount({
                                provider: root.newProvider,
                                label: lbl,
                                color: root.selectedColor,
                                use_saved_oauth: useSaved,
                                save_as_default: true,
                                client_id: useSaved ? "" : oauthCidInput.text.trim(),
                                client_secret: useSaved ? "" : oauthSecretInput.text.trim()
                            }, true)
                            oauthSecretInput.text = ""
                        } else if (root.newProvider === "ical" || root.newProvider === "proton") {
                            GCalService.addAccount({
                                provider: root.newProvider,
                                label: lbl,
                                color: root.selectedColor,
                                url: feedUrlInput.text.trim()
                            }, false)
                            feedUrlInput.text = ""
                        } else {
                            GCalService.addAccount({
                                provider: root.newProvider,
                                label: lbl,
                                color: root.selectedColor,
                                url: root.newProvider === "apple" ? "" : davUrlInput.text.trim(),
                                username: davUserInput.text.trim(),
                                password: davPassInput.text
                            }, false)
                            davPassInput.text = ""
                        }
                        labelInput.text = ""
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: GCalService.saving
                        ? "Connecting..."
                        : ((root.newProvider === "google" || root.newProvider === "outlook")
                            ? "Connect & Sign In"
                            : "Add & Sync Account")
                    color: Theme.background
                    font.pixelSize: 11
                    font.bold: true
                }
            }
        }
    }
}
