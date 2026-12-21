.pragma library

// Pure, stateless helpers for notifications: grouped by concern,
// shared by NotificationModel (grouping, parsing) and the
// NotificationService facade (snapshot building, view delegates).

// ---- text helpers --------------------------------------------

function decodeHtmlEntities(s) {
    if (!s) return ""
    return String(s)
        .replace(/&apos;/g, "'")
        .replace(/&#39;/g, "'")
        .replace(/&quot;/g, "\"")
        .replace(/&#34;/g, "\"")
        .replace(/&amp;/g, "&")
        .replace(/&lt;/g, "<")
        .replace(/&gt;/g, ">")
        .replace(/&nbsp;/g, " ")
}

function stripTags(s) {
    return decodeHtmlEntities(String(s || "").replace(/<[^>]*>/g, ""))
}

function previewText(s) {
    var t = stripTags(s).replace(/\s+/g, " ").trim()

    return t.length > 140 ? t.substring(0, 140) + "…" : t
}

function normalizeTitle(s) {
    return decodeHtmlEntities(String(s || ""))
        .replace(/\s*[\(\[]\d+[\)\]]\s*$/, "")
        .trim()
}

function escapeHtml(s) {
    return String(s || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
}

function messageText(msg) {
    if (!msg)
        return ""

    if (msg.sender)
        return "<b>" + escapeHtml(decodeHtmlEntities(msg.sender)) + "</b>: " + decodeHtmlEntities(msg.body)

    return decodeHtmlEntities(msg.body !== "" ? msg.body : msg.summary)
}

function formatTime(ts) {
    var d = new Date(ts)
    var now = new Date()
    var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    var hh = ("0" + d.getHours()).slice(-2)
    var mm = ("0" + d.getMinutes()).slice(-2)

    if (
        d.getDate() === now.getDate() &&
        d.getMonth() === now.getMonth() &&
        d.getFullYear() === now.getFullYear()
    )
        return hh + ":" + mm

    var label = d.getDate() + " " + months[d.getMonth()]

    if (d.getFullYear() !== now.getFullYear())
        label += " " + d.getFullYear()

    return label
}

// ---- grouping -------------------------------------------------

function groupTitle(rec) {
    var t = normalizeTitle(rec.summary)

    if (t !== "")
        return t

    return String(rec.app || "") || "Notification"
}

function looksLikeCall(rec) {
    if (rec.hints && /^call(\.|$)/i.test(String(rec.hints.category || "")))
        return true

    if (rec.actions && rec.actions.length) {
        for (var i = 0; i < rec.actions.length; i++) {
            var lbl = String((rec.actions[i] && rec.actions[i].text) || "")
            if (/\b(answer|accept|decline|reject|hang\s*up)\b/i.test(lbl))
                return true
        }
    }

    var combined = String(rec.summary || "") + " " + String(rec.body || "")

    if (!/\b(call|calling|ringing)\b/i.test(combined))
        return false

    if (/\b(incoming|missed|outgoing|declined|ended|ongoing|active|ringing|voice|video|audio)\b/i.test(combined))
        return true

    return String(rec.urgency || "") === "critical"
}

function groupKey(rec) {
    // Calls get their own section so they never mix with the
    // chat's message bundle. Keyed by seq (durable across
    // sessions) instead of the session-scoped notification id.
    if (looksLikeCall(rec))
        return "call:" + rec.seq

    var norm = normalizeTitle(rec.summary)

    if (norm !== "")
        return "g:" + String(rec.app || "") + "|" + norm

    return "nid:" + rec.id
}

// Group messages arrive as "Name: message" — split so the
// sender can be highlighted in the message list.
function parseSender(body) {
    var m = String(body || "").match(/^([^:\n]{1,40}):\s+([\s\S]+)$/)

    if (m) {
        var s = m[1].replace(/^[\s~‎\u200e\u200f\u202f]+|[\s‎\u200e\u200f\u202f]+$/g, "").trim()
        return { sender: s, text: m[2].trim() }
    }

    return { sender: "", text: String(body || "") }
}

// Square/avatar images (e.g. from WhatsApp Web, ZapFast, Slack, Teams)
// are chat profile pictures, not message media.
function isAvatarImage(w, h) {
    var ww = Number(w)
    var hh = Number(h)

    if (!(ww > 0) || !(hh > 0))
        return false

    return Math.abs(ww - hh) <= Math.max(16, Math.round(Math.max(ww, hh) * 0.15)) && Math.max(ww, hh) <= 2048
}

// ---- snapshot helpers -----------------------------------------

function urgencyName(u) {
    if (u === 0)
        return "low"

    if (u === 2)
        return "critical"

    return "normal"
}

function parseCallInfo(rec) {
    if (!rec)
        return { caller: "Incoming Call", origin: "Call", app: "" }

    var app = String(rec.app || "").trim()
    var desktop = String(rec.desktopEntry || "").trim()
    var summary = normalizeTitle(rec.summary || "").trim()
    var body = stripTags(rec.body || "").trim()

    // Determine platform / container origin dynamically for ANY app or browser
    var origin = app
    var lowerDesktop = desktop.toLowerCase()
    var lowerApp = app.toLowerCase()
    var lowerBody = body.toLowerCase()

    if (lowerApp === "zapfast" || lowerDesktop === "zapfast")
        origin = "WhatsApp / ZapFast"
    else if (lowerApp.indexOf("slack") >= 0 || lowerDesktop.indexOf("slack") >= 0)
        origin = "Slack"
    else if (lowerApp.indexOf("teams") >= 0 || lowerDesktop.indexOf("teams") >= 0)
        origin = "Teams"

    // Check if hosted inside a known browser or sandbox container
    var container = ""
    var browserMatch = lowerDesktop.match(/(zen|firefox|chrome|chromium|brave|edge|vivaldi|opera)/)
        || lowerBody.match(/via\s+(zen|firefox|chrome|chromium|brave|edge|vivaldi|opera)(?:\s+browser)?/i)
        || lowerApp.match(/(zen|firefox|chrome|chromium|brave|edge|vivaldi|opera)/)

    if (browserMatch && browserMatch[1]) {
        var b = browserMatch[1].charAt(0).toUpperCase() + browserMatch[1].slice(1)
        container = b.indexOf("Browser") >= 0 ? b : b + " Browser"
    } else if (lowerDesktop.indexOf("waydroid") >= 0 || lowerApp.indexOf("waydroid") >= 0) {
        container = "Waydroid"
    }

    if (container) {
        origin = origin && origin.toLowerCase() !== container.toLowerCase()
            ? (origin + " / " + container)
            : container
    } else if (!origin && desktop) {
        origin = desktop
    }

    if (!origin)
        origin = "Incoming Call"

    // Extract caller name: check common notification formats across Telegram, Matrix, WhatsApp, Signal, etc.
    var caller = summary
    var m = body.match(/(?:call from|incoming call from|calling)\s+([^:\n\.]+)/i)
    if (m && m[1]) {
        caller = m[1].trim()
    } else if (/call|calling/i.test(caller) && body && !/call|calling/i.test(body)) {
        caller = body.split("\n")[0].trim()
    }

    if (!caller || (/call/i.test(caller) && caller.length < 5))
        caller = summary || "Unknown Caller"

    var combined = summary + " " + body
    var state = "Incoming Call"
    if (/\bmissed\b/i.test(combined))
        state = "Missed Call"
    else if (/\b(declined|rejected)\b/i.test(combined))
        state = "Declined"
    else if (/\bended\b/i.test(combined))
        state = "Call Ended"
    else if (/\boutgoing\b/i.test(combined))
        state = "Outgoing Call"
    else if (/\b(ringing|calling)\b/i.test(combined))
        state = "Ringing..."
    else if (/\bvideo\b/i.test(combined))
        state = "Incoming Video Call"
    else if (/\b(voice|audio)\b/i.test(combined))
        state = "Incoming Voice Call"

    return {
        caller: caller,
        origin: origin,
        state: state,
        app: app,
        desktopEntry: desktop
    }
}

function jsonHints(map) {
    var out = ({})

    if (!map)
        return out

    for (var k in map) {
        var v = map[k]
        var t = typeof v

        if (t === "string" || t === "number" || t === "boolean") {
            out[k] = v
        } else if (v instanceof Array) {
            var arr = []
            var ok = true

            for (var j = 0; j < v.length; j++) {
                var vt = typeof v[j]

                if (vt === "string" || vt === "number" || vt === "boolean")
                    arr.push(v[j])
                else {
                    ok = false
                    break
                }
            }

            if (ok)
                out[k] = arr
        }
    }

    return out
}
