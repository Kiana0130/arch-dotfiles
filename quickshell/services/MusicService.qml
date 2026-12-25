pragma Singleton

import QtQuick
import Quickshell.Services.Mpris

QtObject {
    id: root

    // Lightweight, event-driven MPRIS facade (zero polling).
    // Stays active while Island is collapsed so the pill can show a compact
    // playback indicator without instantiating Music.qml.
    property int preferredPlayerIndex: -1

    readonly property var players: Mpris.players ? Mpris.players.values : []
    readonly property int playerCount: root.players ? root.players.length : 0
    readonly property var activePlayer: {
        const list = root.players;
        if (!list || list.length === 0) {
            return null;
        }
        if (root.preferredPlayerIndex >= 0 && root.preferredPlayerIndex < list.length) {
            return list[root.preferredPlayerIndex];
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].playbackState === MprisPlaybackState.Playing) {
                return list[i];
            }
        }
        return list[0];
    }

    readonly property bool hasPlayer: root.activePlayer !== null
    readonly property bool isPlaying: root.activePlayer !== null
        && root.activePlayer.playbackState === MprisPlaybackState.Playing
    readonly property string playbackStatusText: {
        if (!root.activePlayer) {
            return "No active player";
        }
        if (root.activePlayer.playbackState === MprisPlaybackState.Playing) {
            return "Playing";
        }
        if (root.activePlayer.playbackState === MprisPlaybackState.Paused) {
            return "Paused";
        }
        return "Stopped";
    }
    readonly property string playerIdentity: root.activePlayer ? (root.activePlayer.identity || "Media Player") : ""
    readonly property string playerDbusName: root.activePlayer ? (root.activePlayer.dbusName || "") : ""
    readonly property real playbackRate: (root.activePlayer && Number(root.activePlayer.rate) > 0) ? Number(root.activePlayer.rate) : 1.0
    readonly property string trackTitle: root.activePlayer ? (root.activePlayer.trackTitle || "Untitled track") : ""
    readonly property string trackArtist: root.activePlayer ? (root.activePlayer.trackArtist || "") : ""
    readonly property string trackAlbum: root.activePlayer ? (root.activePlayer.trackAlbum || "") : ""
    readonly property string trackArtUrl: root.activePlayer ? (root.activePlayer.trackArtUrl || "") : ""

    readonly property bool canToggle: root.activePlayer !== null
        && (root.activePlayer.canTogglePlaying || root.activePlayer.canPlay || root.activePlayer.canPause)
    readonly property bool canGoPrevious: root.activePlayer !== null && root.activePlayer.canGoPrevious
    readonly property bool canGoNext: root.activePlayer !== null && root.activePlayer.canGoNext
    readonly property bool canSeek: root.activePlayer !== null && root.activePlayer.canSeek
    readonly property bool positionSupported: root.activePlayer !== null && root.activePlayer.positionSupported
    readonly property bool lengthSupported: root.activePlayer !== null && root.activePlayer.lengthSupported
    readonly property real positionSeconds: root.activePlayer ? Math.max(0, Number(root.activePlayer.position) || 0) : 0
    readonly property real lengthSeconds: root.activePlayer ? Math.max(0, Number(root.activePlayer.length) || 0) : 0
    readonly property bool shuffleSupported: root.activePlayer !== null && root.activePlayer.shuffleSupported
    readonly property bool shuffleEnabled: root.activePlayer !== null && root.activePlayer.shuffle === true
    readonly property bool loopSupported: root.activePlayer !== null && root.activePlayer.loopSupported
    readonly property int loopState: root.activePlayer ? root.activePlayer.loopState : MprisLoopState.None

    function formatTime(sec) {
        const s = Math.max(0, Math.floor(Number(sec) || 0));
        const mins = Math.floor(s / 60);
        const rem = s % 60;
        return (mins < 10 ? "0" : "") + mins + ":" + (rem < 10 ? "0" : "") + rem;
    }

    // Invokes MprisPlayer::position() C++ getter directly (avoids stale QML property cache)
    function readLivePositionSeconds() {
        if (!root.activePlayer) {
            return 0.0;
        }
        const raw = Number(root.activePlayer.position);
        return (isFinite(raw) && raw > 0) ? raw : 0.0;
    }

    function seekToRatio(ratio) {
        if (!root.activePlayer || !root.canSeek || root.lengthSeconds <= 0) {
            return;
        }
        const clamped = Math.max(0.0, Math.min(1.0, ratio));
        root.activePlayer.position = clamped * root.lengthSeconds;
    }

    function stop() {
        if (root.activePlayer) {
            root.activePlayer.stop();
        }
    }

    function toggleShuffle() {
        if (root.activePlayer && root.shuffleSupported) {
            root.activePlayer.shuffle = !root.activePlayer.shuffle;
        }
    }

    function cycleLoop() {
        if (!root.activePlayer || !root.loopSupported) {
            return;
        }
        if (root.activePlayer.loopState === MprisLoopState.None) {
            root.activePlayer.loopState = MprisLoopState.Playlist;
        } else if (root.activePlayer.loopState === MprisLoopState.Playlist) {
            root.activePlayer.loopState = MprisLoopState.Track;
        } else {
            root.activePlayer.loopState = MprisLoopState.None;
        }
    }

    readonly property string pillSummary: {
        if (!root.activePlayer || !root.isPlaying) {
            return "";
        }
        const title = root.activePlayer.trackTitle || root.activePlayer.identity || "Playing";
        return root.activePlayer.trackArtist
            ? (title + " — " + root.activePlayer.trackArtist)
            : title;
    }

    function selectPlayer(index) {
        if (index >= 0 && index < root.playerCount) {
            root.preferredPlayerIndex = index;
        } else {
            root.preferredPlayerIndex = -1;
        }
    }

    function togglePlaying() {
        if (!root.activePlayer) {
            return;
        }
        if (root.activePlayer.canTogglePlaying) {
            root.activePlayer.togglePlaying();
        } else if (root.isPlaying && root.activePlayer.canPause) {
            root.activePlayer.pause();
        } else if (!root.isPlaying && root.activePlayer.canPlay) {
            root.activePlayer.play();
        }
    }

    function previous() {
        if (root.activePlayer && root.activePlayer.canGoPrevious) {
            root.activePlayer.previous();
        }
    }

    function next() {
        if (root.activePlayer && root.activePlayer.canGoNext) {
            root.activePlayer.next();
        }
    }
}
