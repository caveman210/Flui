pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root
    property var player: null
    property var pinnedPlayer: null
    property int activePlayerCount: 0
    property int activePlayerIndex: -1
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property string playerIdentity: ""
    property bool isPlaying: false
    property int position: 0
    property int length: 0
    property string subtitle:
        hasPlayer
            ? (title !== "" ? title : (playerIdentity !== "" ? playerIdentity : (isPlaying ? "Playing" : "Paused")))
            : "Nothing Playing"
    readonly property bool hasPlayer: player !== null
    readonly property int playbackPlaying: 1
    readonly property int playbackPaused: 2

    function activePlayers() {
        const players = Mpris.players.values
        const list = []
        if (!players || players.length === 0)
            return list

        for (let i = 0; i < players.length; ++i) {
            const p = players[i]
            if (!p)
                continue

            const hasMeta = (p.trackTitle && p.trackTitle.length > 0) || (p.trackArtist && p.trackArtist.length > 0)
            const isPlayingState = p.playbackState === playbackPlaying
            const isPausedState = p.playbackState === playbackPaused

            // Ignore idle/stopped players with no track metadata (e.g. a browser
            // keeping an empty MPRIS object around) so the widget stays hidden
            // instead of showing "No Title" / "Ardia".
            if (!isPlayingState && !isPausedState && !hasMeta)
                continue

            list.push(p)
        }

        // Always put currently playing players first, then paused, then others
        // with metadata, so index 1/N is the active playing source.
        list.sort(function(a, b) {
            const rank = function(p) {
                if (p.playbackState === playbackPlaying) return 0
                if (p.playbackState === playbackPaused) return 1
                return 2
            }
            const ra = rank(a)
            const rb = rank(b)
            if (ra !== rb) return ra - rb
            const ha = ((a.trackTitle && a.trackTitle.length > 0) || (a.trackArtist && a.trackArtist.length > 0)) ? 0 : 1
            const hb = ((b.trackTitle && b.trackTitle.length > 0) || (b.trackArtist && b.trackArtist.length > 0)) ? 0 : 1
            if (ha !== hb) return ha - hb
            return (a.identity || "").localeCompare(b.identity || "")
        })

        return list
    }

    function pickActivePlayer(list) {
        if (!list || list.length === 0)
            return null

        // Respect manual player selection as long as that player is still active.
        if (pinnedPlayer && list.indexOf(pinnedPlayer) !== -1)
            return pinnedPlayer

        let best = null
        let bestScore = -1

        for (let i = 0; i < list.length; ++i) {
            const p = list[i]
            const hasMeta = (p.trackTitle && p.trackTitle.length > 0) || (p.trackArtist && p.trackArtist.length > 0)
            const isPlayingState = p.playbackState === playbackPlaying
            const isPausedState = p.playbackState === playbackPaused

            let score = 0
            if (isPlayingState)
                score += 100
            else if (isPausedState)
                score += 50

            if (hasMeta)
                score += 20
            if (p.trackArtUrl && p.trackArtUrl.length > 0)
                score += 5
            if (p === player)
                score += 1

            if (score > bestScore) {
                bestScore = score
                best = p
            }
        }

        return best
    }

    function selectPlayerAt(index) {
        const list = activePlayers()
        if (list.length === 0)
            return

        const wrapped = ((index % list.length) + list.length) % list.length
        pinnedPlayer = list[wrapped]
        updatePlayer()
    }

    function nextPlayer() {
        const list = activePlayers()
        if (list.length < 2)
            return

        const idx = list.indexOf(player)
        selectPlayerAt((idx === -1 ? 0 : idx) + 1)
    }

    function previousPlayer() {
        const list = activePlayers()
        if (list.length < 2)
            return

        const idx = list.indexOf(player)
        selectPlayerAt((idx === -1 ? 0 : idx) - 1)
    }

    function clearMetadata() {
        title = ""
        artist = ""
        artUrl = ""
        playerIdentity = ""
        isPlaying = false
        position = 0
        length = 0
    }

    function updatePlayer() {
        const list = activePlayers()
        activePlayerCount = list.length

        if (pinnedPlayer && list.indexOf(pinnedPlayer) === -1)
            pinnedPlayer = null

        const nextPlayer = pickActivePlayer(list)
        if (!nextPlayer) {
            player = null
            activePlayerIndex = -1
            clearMetadata()
            return
        }

        activePlayerIndex = list.indexOf(nextPlayer)

        const switched = (player !== nextPlayer)
        if (switched) {
            player = nextPlayer
            artUrl = ""
            length = 0
            position = 0
        }

        playerIdentity = player.identity || ""
        const rawTitle = player.trackTitle || ""
        const rawArtist = player.trackArtist || ""
        const rawArt = player.trackArtUrl || ""

        title = rawTitle
        artist = rawArtist !== "" ? rawArtist : (rawTitle === "" ? playerIdentity : "")

        // Keep the last valid artwork only for the same player.
        if (rawArt !== "")
            artUrl = rawArt
        else if (switched)
            artUrl = ""

        isPlaying = player.playbackState === playbackPlaying

        const nextPos = Number(player.position)
        position = isFinite(nextPos) && nextPos >= 0 ? Math.floor(nextPos) : 0

        const nextLen = Number(player.length)
        if (isFinite(nextLen) && nextLen > 0)
            length = Math.floor(nextLen)
    }

    function formatTime(seconds) {
        if (!seconds || seconds < 0)
            return "0:00"

        let minutes = Math.floor(seconds / 60)
        let secs = Math.floor(seconds % 60)

        return minutes + ":" + (secs < 10 ? "0" + secs : secs)
    }

    function togglePlayback() {
        if (!player)
            return

        if (player.canTogglePlaying !== false)
            player.togglePlaying()
        else if (isPlaying && player.canPause)
            player.pause()
        else if (!isPlaying && player.canPlay)
            player.play()
    }

    function nextTrack() {
        if (!player)
            return

        if (player.canGoNext !== false)
            player.next()
    }

    function previousTrack() {
        if (!player)
            return

        if (player.canGoPrevious !== false)
            player.previous()
    }

    // Progress ticker while playing, and active-player re-check whenever any
    // MPRIS player is registered (so an idle browser that starts playing is
    // picked up immediately, and stopping with no metadata clears the widget).
    Timer {
        interval: 1000
        repeat: true
        running: Mpris.players.values.length > 0
        onTriggered: root.updatePlayer()
    }

    Connections {
        target: Mpris.players

        function onValuesChanged() {
            root.updatePlayer()
        }
    }

    Connections {
        target: player

        function onTrackTitleChanged() {
            if (!player) return
            const rawTitle = player.trackTitle || ""
            if (rawTitle !== root.title)
                root.length = 0
            root.title = rawTitle
            if (rawTitle === "" && !(player.trackArtist || ""))
                root.artist = root.playerIdentity
        }

        function onTrackArtistChanged() {
            if (!player) return
            const rawArtist = player.trackArtist || ""
            root.artist = rawArtist !== "" ? rawArtist : (root.title === "" ? root.playerIdentity : "")
        }

        function onTrackArtUrlChanged() {
            if (!player) return
            if (player.trackArtUrl && player.trackArtUrl !== "")
                root.artUrl = player.trackArtUrl
        }

        function onPlaybackStateChanged() {
            if (!player) return
            root.isPlaying = player.playbackState === root.playbackPlaying
            if (!root.isPlaying && Mpris.players.values.length > 1)
                root.updatePlayer()
        }

        function onPositionChanged() {
            if (!player) return
            const nextPos = Number(player.position)
            root.position = isFinite(nextPos) && nextPos >= 0 ? Math.floor(nextPos) : 0
        }

        function onLengthChanged() {
            if (!player) return
            const nextLen = Number(player.length)
            if (isFinite(nextLen) && nextLen > 0)
                root.length = Math.floor(nextLen)
        }
    }

    Component.onCompleted: updatePlayer()
}
