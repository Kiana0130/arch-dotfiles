pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../themes"
import "../services"

// =============================================================================
// 01 • MUSIC PLAYER, SYNCED LYRICS & REAL 10-BAND EQUALIZER (Cozy Retro Planner)
// =============================================================================
// - On-demand synced/plain lyrics via `scripts/fetch-lyrics.py` (LRCLIB + local
//   XDG cache). Zero background daemon or idle polling.
// - Real 10-band PipeWire/EasyEffects equalizer adapted from Serpantinum's
//   `equalizer.sh` mechanism via `EqualizerStore` + `scripts/apply-equalizer.py`.
// - Built-in presets (Flat, Bass Boost, Treble Boost, Vocal, Pop, Rock, Classical,
//   Jazz, Podcast) + Save / Load / Delete custom presets persisted locally.
Item {
    id: root

    signal requestClose()

    // Sub-view toggle: "player" | "equalizer"
    property string subView: "player"
    property real displayedPosSec: MusicService.readLivePositionSeconds()
    property real anchorPosSec: 0.0
    property double anchorTimeMs: 0
    property bool hasDbusAnchor: false
    property real lyricOffsetSec: 0.0

    readonly property string lyricsScriptPath: Quickshell.shellDir + "/../scripts/fetch-lyrics.py"
    property string lastLyricsKey: ""
    property bool lyricsLoading: false
    property bool lyricsFound: false
    property bool lyricsSynced: false
    property bool lyricsCached: false
    property bool lyricsForcePending: false
    property bool lyricsRefetchQueued: false
    property string lyricsMessage: "Play a track to view lyrics"
    property var lyricsLines: []
    property int activeLyricIndex: -1

    readonly property bool isPausedState: MusicService.hasPlayer && !MusicService.isPlaying && MusicService.playbackStatusText === "Paused"
    readonly property real progressRatio: (MusicService.lengthSeconds > 0)
        ? Math.max(0.0, Math.min(1.0, root.displayedPosSec / MusicService.lengthSeconds))
        : 0.0

    function currentTrackKey() {
        return ((MusicService.trackTitle || "").trim() + "||" + (MusicService.trackArtist || "").trim());
    }

    function setPlaybackAnchor(posSec, fromDbus) {
        const clamped = Math.max(0.0, isFinite(posSec) ? posSec : 0.0);
        root.anchorPosSec = (MusicService.lengthSeconds > 0)
            ? Math.min(MusicService.lengthSeconds, clamped)
            : clamped;
        root.anchorTimeMs = Date.now();
        if (fromDbus) {
            root.hasDbusAnchor = true;
        }
        root.displayedPosSec = root.anchorPosSec;
        root.syncActiveLyricIndex();
    }

    function queryDbusPosition() {
        if (!root.visible || !MusicService.hasPlayer || MusicService.playerDbusName.length === 0) {
            return;
        }
        if (dbusPosProcess.running) {
            return;
        }
        dbusPosProcess.exec([
            "busctl", "--user", "get-property",
            MusicService.playerDbusName,
            "/org/mpris/MediaPlayer2",
            "org.mpris.MediaPlayer2.Player",
            "Position"
        ]);
    }

    function scrollActiveLyricIntoView() {
        if (root.activeLyricIndex >= 0 && root.activeLyricIndex < lyricsList.count) {
            lyricsList.positionViewAtIndex(root.activeLyricIndex, ListView.Center);
        }
    }

    function syncActiveLyricIndex() {
        if (!root.lyricsSynced || !Array.isArray(root.lyricsLines) || root.lyricsLines.length === 0) {
            if (root.activeLyricIndex !== -1) {
                root.activeLyricIndex = -1;
            }
            return;
        }
        const pos = root.displayedPosSec + root.lyricOffsetSec + 0.15;
        let idx = -1;
        for (let i = 0; i < root.lyricsLines.length; i++) {
            const t = Number(root.lyricsLines[i].time);
            if (isFinite(t) && t >= 0 && t <= pos) {
                idx = i;
            } else if (isFinite(t) && t > pos) {
                break;
            }
        }
        if (idx !== root.activeLyricIndex) {
            root.activeLyricIndex = idx;
            Qt.callLater(root.scrollActiveLyricIntoView);
        }
    }

    function nudgeLyricOffset(deltaSec) {
        const next = Math.round((root.lyricOffsetSec + deltaSec) * 10) / 10;
        root.lyricOffsetSec = Math.max(-15.0, Math.min(15.0, next));
        root.syncActiveLyricIndex();
    }

    function scheduleLyricsFetch(forceRefresh) {
        if (forceRefresh) {
            root.lyricsForcePending = true;
        }
        lyricsFetchDebounce.restart();
    }

    function fetchLyricsNow(forceRefresh) {
        if (!MusicService.hasPlayer || (MusicService.trackTitle || "").trim().length === 0) {
            root.lastLyricsKey = "";
            root.lyricsLoading = false;
            root.lyricsFound = false;
            root.lyricsSynced = false;
            root.lyricsCached = false;
            root.lyricsLines = [];
            root.activeLyricIndex = -1;
            root.lyricsMessage = "Play a track to view lyrics";
            return;
        }

        const key = root.currentTrackKey();
        if (!forceRefresh && key === root.lastLyricsKey && (root.lyricsFound || root.lyricsLoading)) {
            root.syncActiveLyricIndex();
            return;
        }

        if (lyricsProcess.running) {
            root.lyricsRefetchQueued = true;
            if (forceRefresh) {
                root.lyricsForcePending = true;
            }
            return;
        }

        root.lastLyricsKey = key;
        root.lyricOffsetSec = 0.0;
        root.lyricsLoading = true;
        root.lyricsFound = false;
        root.lyricsSynced = false;
        root.lyricsCached = false;
        root.lyricsLines = [];
        root.activeLyricIndex = -1;
        root.lyricsMessage = "Searching lyrics...";

        const args = [
            "python3",
            root.lyricsScriptPath,
            "--title", MusicService.trackTitle || "",
            "--artist", MusicService.trackArtist || "",
            "--album", MusicService.trackAlbum || "",
            "--duration", String(Math.max(0, Math.round(MusicService.lengthSeconds || 0)))
        ];
        if (forceRefresh) {
            args.push("--force");
        }
        lyricsProcess.exec(args);
    }

    Component.onCompleted: {
        EqualizerStore.probeBackend();
        root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
        root.queryDbusPosition();
        root.fetchLyricsNow(false);
    }

    Component.onDestruction: {
        lyricsFetchDebounce.stop();
        if (lyricsProcess.running) {
            lyricsProcess.running = false;
        }
        if (dbusPosProcess.running) {
            dbusPosProcess.running = false;
        }
    }

    Connections {
        target: MusicService
        function onHasPlayerChanged() {
            root.hasDbusAnchor = false;
            root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
            root.queryDbusPosition();
            root.scheduleLyricsFetch(false);
        }
        function onActivePlayerChanged() {
            root.hasDbusAnchor = false;
            root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
            root.queryDbusPosition();
            root.scheduleLyricsFetch(false);
        }
        function onIsPlayingChanged() {
            root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
            root.queryDbusPosition();
        }
        function onTrackTitleChanged() {
            root.hasDbusAnchor = false;
            root.lyricOffsetSec = 0.0;
            root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
            root.queryDbusPosition();
            root.scheduleLyricsFetch(false);
        }
        function onTrackArtistChanged() {
            root.scheduleLyricsFetch(false);
        }
        function onPositionSecondsChanged() {
            // MPRIS emits Seeked/positionChanged when user scrubs externally
            root.setPlaybackAnchor(MusicService.readLivePositionSeconds(), false);
            root.queryDbusPosition();
        }
    }

    Timer {
        id: lyricsFetchDebounce
        interval: 220
        repeat: false
        onTriggered: {
            const forced = root.lyricsForcePending;
            root.lyricsForcePending = false;
            root.fetchLyricsNow(forced);
        }
    }

    // Smooth wall-clock + live MPRIS position ticker (active ONLY while Music tab is open & playing)
    Timer {
        interval: root.lyricsSynced ? 250 : 1000
        repeat: true
        running: root.visible && root.subView === "player" && MusicService.isPlaying
        onTriggered: {
            let nextPos = root.displayedPosSec;
            if (root.hasDbusAnchor && root.anchorTimeMs > 0) {
                const elapsedSec = Math.max(0.0, (Date.now() - root.anchorTimeMs) / 1000.0);
                nextPos = root.anchorPosSec + elapsedSec * MusicService.playbackRate;
            } else {
                const live = MusicService.readLivePositionSeconds();
                if (live > 0 && Math.abs(live - root.displayedPosSec) > 0.05) {
                    nextPos = live;
                } else {
                    const step = (root.lyricsSynced ? 0.25 : 1.0) * MusicService.playbackRate;
                    nextPos = root.displayedPosSec + step;
                }
            }
            if (MusicService.lengthSeconds > 0) {
                nextPos = Math.min(MusicService.lengthSeconds, nextPos);
            }
            root.displayedPosSec = Math.max(0.0, nextPos);
            root.syncActiveLyricIndex();
        }
    }

    // Periodic ground-truth D-Bus MPRIS Position sync (every 3s ONLY while Music tab is open & playing)
    Timer {
        interval: 3000
        repeat: true
        running: root.visible && root.subView === "player" && MusicService.isPlaying && MusicService.playerDbusName.length > 0
        onTriggered: root.queryDbusPosition()
    }

    // Ground-truth MPRIS Position reader via systemd busctl (returns "x <microseconds>")
    Process {
        id: dbusPosProcess
        stdout: StdioCollector {
            id: dbusPosStdout
            onStreamFinished: {
                const raw = (dbusPosStdout.text || "").trim();
                const parts = raw.split(/\s+/);
                if (parts.length >= 2) {
                    const usec = Number(parts[1]);
                    if (isFinite(usec) && usec >= 0) {
                        root.setPlaybackAnchor(usec / 1000000.0, true);
                    }
                }
            }
        }
    }

    // On-demand lyrics lookup + local XDG cache (zero background polling)
    Process {
        id: lyricsProcess
        stdout: StdioCollector {
            id: lyricsStdout
            onStreamFinished: {
                root.lyricsLoading = false;
                const raw = (lyricsStdout.text || "").trim();
                if (raw.length === 0) {
                    root.lyricsFound = false;
                    root.lyricsSynced = false;
                    root.lyricsLines = [];
                    root.lyricsMessage = "Lyrics unavailable";
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    root.lyricsFound = parsed.found === true;
                    root.lyricsSynced = parsed.synced === true;
                    root.lyricsCached = parsed.cached === true;
                    root.lyricsLines = Array.isArray(parsed.lines) ? parsed.lines : [];
                    root.lyricsMessage = (typeof parsed.message === "string" && parsed.message.length > 0)
                        ? parsed.message
                        : (root.lyricsFound ? "" : "No lyrics found");
                    root.activeLyricIndex = -1;
                    root.queryDbusPosition();
                    root.syncActiveLyricIndex();
                    Qt.callLater(root.scrollActiveLyricIntoView);
                } catch (err) {
                    root.lyricsFound = false;
                    root.lyricsSynced = false;
                    root.lyricsLines = [];
                    root.lyricsMessage = "Failed to read lyrics";
                }
            }
        }
        onExited: {
            root.lyricsLoading = false;
            if (root.lyricsRefetchQueued) {
                root.lyricsRefetchQueued = false;
                const forced = root.lyricsForcePending;
                root.lyricsForcePending = false;
                root.fetchLyricsNow(forced);
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Top Mode Switcher: Player | 10-Band Equalizer + Player Selector ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Rectangle {
                implicitWidth: subSwitchRow.implicitWidth + 6
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                RowLayout {
                    id: subSwitchRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: [
                            { id: "player",    label: "󰝚 Player" },
                            { id: "equalizer", label: "󰺢 10-Band EQ (" + EqualizerStore.activePreset + ")" }
                        ]

                        delegate: Rectangle {
                            id: svBtn
                            required property var modelData
                            readonly property bool selected: root.subView === modelData.id

                            implicitWidth: svTxt.implicitWidth + 14
                            implicitHeight: 22
                            radius: 4
                            color: svBtn.selected ? RetroTokens.mustard : "transparent"
                            border.width: svBtn.selected ? RetroTokens.borderHairline : 0
                            border.color: RetroTokens.primary

                            Text {
                                id: svTxt
                                anchors.centerIn: parent
                                text: svBtn.modelData.label
                                color: svBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: RetroTokens.textLabelSm
                                font.bold: svBtn.selected
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.subView = svBtn.modelData.id
                            }
                        }
                    }
                }
            }

            // Multi-player switcher when 2+ MPRIS players exist
            RowLayout {
                visible: MusicService.playerCount > 1
                spacing: 4

                Repeater {
                    model: MusicService.players

                    delegate: Rectangle {
                        id: plChip
                        required property var modelData
                        required property int index
                        readonly property bool selected: MusicService.activePlayer === modelData

                        implicitWidth: plTxt.implicitWidth + 12
                        implicitHeight: 24
                        radius: RetroTokens.radiusSm
                        color: plChip.selected ? RetroTokens.stickyYellow : RetroTokens.surfaceBright
                        border.width: RetroTokens.borderHairline
                        border.color: plChip.selected ? RetroTokens.primary : RetroTokens.outlineVariant

                        Text {
                            id: plTxt
                            anchors.centerIn: parent
                            text: plChip.modelData ? (plChip.modelData.identity || ("Player " + (plChip.index + 1))) : "Player"
                            color: plChip.selected ? RetroTokens.primary : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                            font.bold: plChip.selected
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MusicService.selectPlayer(plChip.index)
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Backend status pill
            Rectangle {
                implicitWidth: eqStatTxt.implicitWidth + 12
                implicitHeight: 22
                radius: RetroTokens.radiusSm
                color: EqualizerStore.isFlat ? RetroTokens.surfaceContainer : RetroTokens.stickyYellow
                border.width: RetroTokens.borderHairline
                border.color: EqualizerStore.backendAvailable ? RetroTokens.outline : RetroTokens.error

                Text {
                    id: eqStatTxt
                    anchors.centerIn: parent
                    text: !EqualizerStore.backendAvailable
                        ? "EQ: No EasyEffects"
                        : (EqualizerStore.isFlat ? "EQ: Flat (Bypass)" : ("EQ: " + EqualizerStore.activePreset))
                    color: !EqualizerStore.backendAvailable ? RetroTokens.error : RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                }
            }
        }

        // =====================================================================
        // VIEW A: PLAYER + SYNCED LYRICS
        // =====================================================================
        Item {
            visible: root.subView === "player"
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty state when no MPRIS player is active
            ColumnLayout {
                visible: !MusicService.hasPlayer
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 64
                    implicitHeight: 64
                    radius: 32
                    color: RetroTokens.stickyYellow
                    border.width: 2
                    border.color: RetroTokens.primary

                    Text {
                        anchors.centerIn: parent
                        text: "󰝚"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 28
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "No Active Media Player"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineMd
                    font.bold: true
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 440
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: "Start Spotify, MPV, VLC, or browser media playback to control MPRIS playback & live lyrics here. The 10-Band Equalizer tab remains available for system-wide PipeWire output."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                }
            }

            // Active MPRIS Player Layout (exact Stitch d_e 5/7 grid)
            RowLayout {
                visible: MusicService.hasPlayer
                anchors.fill: parent
                spacing: RetroTokens.spaceLg

                // Left column: Vinyl Album Art + Playback State Strip
                ColumnLayout {
                    Layout.preferredWidth: 232
                    Layout.fillHeight: true
                    spacing: RetroTokens.spaceSm

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: RetroTokens.radiusMd
                        color: RetroTokens.stickyCream
                        border.width: RetroTokens.borderCard
                        border.color: RetroTokens.primary
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: MusicService.trackArtUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 256
                            sourceSize.height: 256
                            visible: status === Image.Ready
                        }

                        // Cozy retro sunburst vinyl fallback when track has no artwork
                        Item {
                            anchors.fill: parent
                            visible: MusicService.trackArtUrl.length === 0

                            Rectangle {
                                anchors.centerIn: parent
                                width: 132
                                height: 132
                                radius: 66
                                color: RetroTokens.mustard
                                border.width: 2
                                border.color: RetroTokens.primary

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 68
                                    height: 68
                                    radius: 34
                                    color: RetroTokens.caramel
                                    border.width: 2
                                    border.color: RetroTokens.primary

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        radius: 8
                                        color: RetroTokens.surfaceBright
                                        border.width: 1
                                        border.color: RetroTokens.primary
                                    }
                                }
                            }
                        }
                    }

                    // Playback State Indicator Pill Row (Playing / Paused / Stopped)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: RetroTokens.radiusSm
                        color: RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.outline

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 3

                            Repeater {
                                model: ["Playing", "Paused", "Stopped"]
                                delegate: Rectangle {
                                    id: stPill
                                    required property string modelData
                                    readonly property bool active: MusicService.playbackStatusText === modelData

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 4
                                    color: stPill.active ? RetroTokens.mustard : "transparent"
                                    border.width: stPill.active ? RetroTokens.borderHairline : 0
                                    border.color: RetroTokens.primary

                                    Text {
                                        anchors.centerIn: parent
                                        text: stPill.modelData
                                        color: stPill.active ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: 10
                                        font.bold: stPill.active
                                    }
                                }
                            }
                        }
                    }
                }

                // Right column: Metadata + Synced Lyrics + Seek + Controls + Output Volume
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: RetroTokens.spaceSm

                    // Status + Title + Artist + Vinyl Tag
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: RetroTokens.spaceSm

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                spacing: 5

                                Rectangle {
                                    implicitWidth: 7
                                    implicitHeight: 7
                                    radius: 3.5
                                    color: MusicService.isPlaying ? RetroTokens.olive : RetroTokens.caramel
                                }

                                Text {
                                    text: "MPRIS • " + MusicService.playerIdentity + " • " + MusicService.playbackStatusText
                                    color: RetroTokens.secondary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: RetroTokens.textMonoSm
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Text {
                                text: MusicService.trackTitle
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontHeadline
                                font.pixelSize: RetroTokens.textHeadlineLg
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                visible: MusicService.trackArtist.length > 0 || MusicService.trackAlbum.length > 0
                                text: MusicService.trackAlbum.length > 0
                                    ? (MusicService.trackArtist + " — " + MusicService.trackAlbum)
                                    : MusicService.trackArtist
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontBody
                                font.pixelSize: RetroTokens.textBodyMd
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            implicitWidth: vinylTagTxt.implicitWidth + 12
                            implicitHeight: 22
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.stickyYellow
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.primary
                            Layout.alignment: Qt.AlignTop

                            Text {
                                id: vinylTagTxt
                                anchors.centerIn: parent
                                text: EqualizerStore.isFlat ? "FLAT" : EqualizerStore.activePreset.toUpperCase()
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    // Synced / Plain Lyrics Reader (replaces CAVA)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 94
                        radius: RetroTokens.radiusMd
                        color: RetroTokens.surfaceBright
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.outline

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "󰲸 LYRICS"
                                    color: RetroTokens.secondary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Rectangle {
                                    implicitWidth: lyrBadgeTxt.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 4
                                    color: root.lyricsSynced
                                        ? RetroTokens.stickyYellow
                                        : RetroTokens.surfaceContainer
                                    border.width: RetroTokens.borderHairline
                                    border.color: root.lyricsSynced ? RetroTokens.primary : RetroTokens.outlineVariant

                                    Text {
                                        id: lyrBadgeTxt
                                        anchors.centerIn: parent
                                        text: root.lyricsLoading
                                            ? "Searching..."
                                            : (root.lyricsFound
                                                ? (root.lyricsSynced
                                                    ? (root.lyricsCached ? "Synced • Cached" : "Synced")
                                                    : (root.lyricsCached ? "Plain • Cached" : "Plain"))
                                                : "Unavailable")
                                        color: root.lyricsSynced ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 9
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Fine-tune lyrics sync offset (-0.5s / reset / +0.5s) for different masters/MVs
                                RowLayout {
                                    visible: root.lyricsSynced && root.lyricsLines.length > 0
                                    spacing: 3

                                    Rectangle {
                                        implicitWidth: 20
                                        implicitHeight: 18
                                        radius: 4
                                        color: offMinusMa.containsMouse ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer
                                        border.width: RetroTokens.borderHairline
                                        border.color: RetroTokens.outline

                                        Text {
                                            anchors.centerIn: parent
                                            text: "−"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: offMinusMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.nudgeLyricOffset(-0.5)
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: offValTxt.implicitWidth + 8
                                        implicitHeight: 18
                                        radius: 4
                                        color: Math.abs(root.lyricOffsetSec) >= 0.05 ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer
                                        border.width: RetroTokens.borderHairline
                                        border.color: Math.abs(root.lyricOffsetSec) >= 0.05 ? RetroTokens.primary : RetroTokens.outlineVariant

                                        Text {
                                            id: offValTxt
                                            anchors.centerIn: parent
                                            text: (root.lyricOffsetSec > 0 ? "+" : "") + root.lyricOffsetSec.toFixed(1) + "s"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 9
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.lyricOffsetSec = 0.0;
                                                root.syncActiveLyricIndex();
                                            }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 20
                                        implicitHeight: 18
                                        radius: 4
                                        color: offPlusMa.containsMouse ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer
                                        border.width: RetroTokens.borderHairline
                                        border.color: RetroTokens.outline

                                        Text {
                                            anchors.centerIn: parent
                                            text: "+"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: offPlusMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.nudgeLyricOffset(0.5)
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 22
                                    implicitHeight: 18
                                    radius: 4
                                    color: refreshLyrMa.containsMouse ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer
                                    border.width: RetroTokens.borderHairline
                                    border.color: RetroTokens.outline

                                    Text {
                                        anchors.centerIn: parent
                                        text: "↻"
                                        color: RetroTokens.primary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: refreshLyrMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.fetchLyricsNow(true)
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                // Empty / loading / instrumental / not found state
                                Text {
                                    visible: root.lyricsLines.length === 0
                                    anchors.centerIn: parent
                                    width: parent.width - 12
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: root.lyricsLoading ? "Fetching lyrics for current track..." : root.lyricsMessage
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontBody
                                    font.pixelSize: RetroTokens.textBodySm
                                    font.italic: true
                                }

                                ListView {
                                    id: lyricsList
                                    visible: root.lyricsLines.length > 0
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 3
                                    boundsBehavior: Flickable.StopAtBounds
                                    model: root.lyricsLines

                                    delegate: Rectangle {
                                        id: lyricRow
                                        required property var modelData
                                        required property int index
                                        readonly property bool isCurrent: root.lyricsSynced && lyricRow.index === root.activeLyricIndex
                                        readonly property real lineTime: (lyricRow.modelData && lyricRow.modelData.time !== undefined)
                                            ? Number(lyricRow.modelData.time)
                                            : -1.0
                                        readonly property bool canJump: root.lyricsSynced && lyricRow.lineTime >= 0 && MusicService.canSeek && MusicService.lengthSeconds > 0

                                        width: lyricsList.width
                                        implicitHeight: lyricTxt.implicitHeight + 6
                                        radius: 5
                                        color: lyricRow.isCurrent
                                            ? RetroTokens.stickyYellow
                                            : (lyricMa.containsMouse && lyricRow.canJump ? RetroTokens.surfaceContainer : "transparent")
                                        border.width: lyricRow.isCurrent ? RetroTokens.borderHairline : 0
                                        border.color: RetroTokens.primary

                                        Text {
                                            id: lyricTxt
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            wrapMode: Text.WordWrap
                                            horizontalAlignment: root.lyricsSynced ? Text.AlignHCenter : Text.AlignLeft
                                            text: (lyricRow.modelData && lyricRow.modelData.text) ? String(lyricRow.modelData.text) : ""
                                            color: lyricRow.isCurrent
                                                ? RetroTokens.primary
                                                : (root.lyricsSynced && root.activeLyricIndex >= 0 && lyricRow.index < root.activeLyricIndex
                                                    ? RetroTokens.outline
                                                    : RetroTokens.textMuted)
                                            font.family: RetroTokens.fontBody
                                            font.pixelSize: lyricRow.isCurrent ? RetroTokens.textBodyMd : RetroTokens.textBodySm
                                            font.bold: lyricRow.isCurrent
                                        }

                                        MouseArea {
                                            id: lyricMa
                                            anchors.fill: parent
                                            enabled: lyricRow.canJump
                                            hoverEnabled: true
                                            cursorShape: lyricRow.canJump ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                const ratio = Math.max(0.0, Math.min(1.0, lyricRow.lineTime / MusicService.lengthSeconds));
                                                root.setPlaybackAnchor(lyricRow.lineTime, true);
                                                MusicService.seekToRatio(ratio);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Seekable MPRIS Progress Bar
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Rectangle {
                            id: seekTrack
                            Layout.fillWidth: true
                            Layout.preferredHeight: 10
                            radius: 5
                            color: RetroTokens.surfaceContainerHigh
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.primary
                            clip: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.round(parent.width * root.progressRatio)
                                radius: 4
                                color: RetroTokens.mustard
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: MusicService.canSeek && MusicService.lengthSeconds > 0
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: function(mouse) {
                                    const ratio = mouse.x / Math.max(1, seekTrack.width);
                                    root.setPlaybackAnchor(ratio * MusicService.lengthSeconds, true);
                                    MusicService.seekToRatio(ratio);
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: MusicService.formatTime(root.displayedPosSec)
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoSm
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: MusicService.lengthSeconds > 0 ? MusicService.formatTime(MusicService.lengthSeconds) : "--:--"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoSm
                            }
                        }
                    }

                    // Transport Controls: Shuffle | Prev | Play/Pause | Stop | Next | Loop
                    RowLayout {
                        Layout.fillWidth: true

                        Rectangle {
                            implicitWidth: 32
                            implicitHeight: 32
                            radius: 16
                            color: MusicService.shuffleEnabled ? RetroTokens.stickyYellow : "transparent"
                            border.width: MusicService.shuffleEnabled ? 1 : 0
                            border.color: RetroTokens.primary
                            opacity: MusicService.shuffleSupported ? 1.0 : 0.38

                            Text {
                                anchors.centerIn: parent
                                text: "󰒟"
                                color: MusicService.shuffleEnabled ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 14
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: MusicService.shuffleSupported
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MusicService.toggleShuffle()
                            }
                        }

                        Item { Layout.fillWidth: true }

                        RowLayout {
                            spacing: RetroTokens.spaceSm

                            Rectangle {
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 18
                                color: RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.outline
                                opacity: MusicService.canGoPrevious ? 1.0 : 0.4

                                Text { anchors.centerIn: parent; text: "󰒮"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 15 }
                                MouseArea { anchors.fill: parent; enabled: MusicService.canGoPrevious; cursorShape: Qt.PointingHandCursor; onClicked: MusicService.previous() }
                            }

                            Rectangle {
                                implicitWidth: 44
                                implicitHeight: 44
                                radius: 22
                                color: RetroTokens.mustard
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.primary
                                opacity: MusicService.canToggle ? 1.0 : 0.45

                                Text {
                                    anchors.centerIn: parent
                                    text: MusicService.isPlaying ? "󰏤" : "󰐊"
                                    color: RetroTokens.primary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 18
                                    font.bold: true
                                }
                                MouseArea { anchors.fill: parent; enabled: MusicService.canToggle; cursorShape: Qt.PointingHandCursor; onClicked: MusicService.togglePlaying() }
                            }

                            Rectangle {
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 18
                                color: RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.outline

                                Text { anchors.centerIn: parent; text: "󰓛"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 14 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MusicService.stop() }
                            }

                            Rectangle {
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 18
                                color: RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.outline
                                opacity: MusicService.canGoNext ? 1.0 : 0.4

                                Text { anchors.centerIn: parent; text: "󰒭"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 15 }
                                MouseArea { anchors.fill: parent; enabled: MusicService.canGoNext; cursorShape: Qt.PointingHandCursor; onClicked: MusicService.next() }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: 32
                            implicitHeight: 32
                            radius: 16
                            color: MusicService.loopState !== MprisLoopState.None ? RetroTokens.stickyYellow : "transparent"
                            border.width: MusicService.loopState !== MprisLoopState.None ? 1 : 0
                            border.color: RetroTokens.primary
                            opacity: MusicService.loopSupported ? 1.0 : 0.38

                            Text {
                                anchors.centerIn: parent
                                text: MusicService.loopState === MprisLoopState.Track ? "󰑘" : "󰑖"
                                color: MusicService.loopState !== MprisLoopState.None ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 14
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: MusicService.loopSupported
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MusicService.cycleLoop()
                            }
                        }
                    }

                    // PipeWire Sink + Interactive Volume Bar
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: RetroTokens.radiusSm
                        color: RetroTokens.surfaceBright
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: SystemStatusService.audioMuted ? "󰖁" : "󰋋"
                                color: SystemStatusService.audioMuted ? RetroTokens.error : RetroTokens.secondary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 14

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: SystemStatusService.toggleMute()
                                }
                            }

                            Text {
                                text: SystemStatusService.sinkLabel
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontBody
                                font.pixelSize: RetroTokens.textBodySm
                                elide: Text.ElideRight
                                Layout.maximumWidth: 160
                            }

                            Rectangle {
                                id: volTrack
                                Layout.fillWidth: true
                                Layout.preferredHeight: 8
                                radius: 4
                                color: RetroTokens.surfaceContainerHigh
                                border.width: 1
                                border.color: RetroTokens.outline
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.round(parent.width * Math.min(1.0, SystemStatusService.volumePercent / 100.0))
                                    radius: 3
                                    color: SystemStatusService.audioMuted ? RetroTokens.outlineVariant : RetroTokens.caramel
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        SystemStatusService.setVolumePercent((mouse.x / Math.max(1, volTrack.width)) * 100);
                                    }
                                }
                            }

                            Text {
                                text: SystemStatusService.audioMuted ? "Mute" : (SystemStatusService.volumePercent + "%")
                                color: SystemStatusService.audioMuted ? RetroTokens.error : RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoSm
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // VIEW B: REAL 10-BAND PIPEWIRE / EASYEFFECTS EQUALIZER (SERPANTINUM ADAPTED)
        // =====================================================================
        ColumnLayout {
            visible: root.subView === "equalizer"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm

            // Built-in Presets (Flat, Bass Boost, Treble Boost, Vocal, Pop, Rock, Classical, Jazz, Podcast)
            Flow {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: EqualizerStore.builtInPresets

                    delegate: Rectangle {
                        id: presetBtn
                        required property var modelData
                        readonly property bool selected: EqualizerStore.activePreset === modelData.name

                        implicitWidth: presetTxt.implicitWidth + 14
                        implicitHeight: 24
                        radius: RetroTokens.radiusSm
                        color: presetBtn.selected ? RetroTokens.mustard : RetroTokens.surfaceBright
                        border.width: RetroTokens.borderHairline
                        border.color: presetBtn.selected ? RetroTokens.primary : RetroTokens.outline

                        Text {
                            id: presetTxt
                            anchors.centerIn: parent
                            text: presetBtn.modelData.name
                            color: presetBtn.selected ? RetroTokens.primary : RetroTokens.textPrimary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: RetroTokens.textLabelSm
                            font.bold: presetBtn.selected
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: EqualizerStore.backendAvailable
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onClicked: EqualizerStore.selectBuiltInPreset(presetBtn.modelData.name)
                        }
                    }
                }
            }

            // 10-Band Vertical Gain Sliders (-12 dB .. +12 dB)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                // Horizontal 0.0 dB reference line
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    height: 1
                    color: RetroTokens.outlineVariant
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Repeater {
                        model: 10

                        delegate: ColumnLayout {
                            id: bandCol
                            required property int index
                            readonly property real gainDb: (index < EqualizerStore.bands.length) ? Number(EqualizerStore.bands[index]) : 0.0
                            readonly property real norm: (gainDb - EqualizerStore.minDb) / (EqualizerStore.maxDb - EqualizerStore.minDb)

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            // dB readout
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: (bandCol.gainDb > 0 ? "+" : "") + bandCol.gainDb.toFixed(0)
                                color: Math.abs(bandCol.gainDb) < 0.05
                                    ? RetroTokens.textMuted
                                    : (bandCol.gainDb > 0 ? RetroTokens.secondary : RetroTokens.terracotta)
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: Math.abs(bandCol.gainDb) >= 0.05
                            }

                            // Interactive vertical track
                            Item {
                                id: sliderArea
                                Layout.alignment: Qt.AlignHCenter
                                Layout.fillHeight: true
                                implicitWidth: 26

                                // Track groove
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 6
                                    radius: 3
                                    color: RetroTokens.surfaceContainer
                                    border.width: 1
                                    border.color: RetroTokens.outlineVariant

                                    // Active fill from 0 dB center line to thumb
                                    Rectangle {
                                        readonly property real centerY: parent.height / 2
                                        readonly property real thumbY: parent.height * (1.0 - bandCol.norm)
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        y: Math.min(centerY, thumbY)
                                        height: Math.abs(thumbY - centerY)
                                        color: bandCol.gainDb >= 0 ? RetroTokens.mustard : RetroTokens.caramel
                                    }
                                }

                                // Thumb knob
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.max(0, Math.min(parent.height - height, Math.round(parent.height * (1.0 - bandCol.norm) - height / 2)))
                                    width: 18
                                    height: 10
                                    radius: 5
                                    color: Math.abs(bandCol.gainDb) < 0.05 ? RetroTokens.surfaceContainerHigh : RetroTokens.mustard
                                    border.width: 1
                                    border.color: RetroTokens.primary
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: EqualizerStore.backendAvailable
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor

                                    function updateFromY(mouseY) {
                                        const ratio = 1.0 - Math.max(0.0, Math.min(1.0, mouseY / Math.max(1, sliderArea.height)));
                                        const rawDb = EqualizerStore.minDb + ratio * (EqualizerStore.maxDb - EqualizerStore.minDb);
                                        EqualizerStore.setBand(bandCol.index, Math.round(rawDb));
                                    }

                                    onPressed: function(mouse) { updateFromY(mouse.y); }
                                    onPositionChanged: function(mouse) { if (pressed) updateFromY(mouse.y); }
                                }

                                WheelHandler {
                                    enabled: EqualizerStore.backendAvailable
                                    onWheel: function(event) {
                                        EqualizerStore.adjustBand(bandCol.index, event.angleDelta.y > 0 ? 1 : -1);
                                    }
                                }
                            }

                            // Frequency label
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: EqualizerStore.bandLabels[bandCol.index]
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                            }
                        }
                    }
                }
            }

            // Custom Preset Save / Load / Delete + Reset Flat Bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 165
                    implicitHeight: 26
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.surfaceBright
                    border.width: RetroTokens.borderHairline
                    border.color: customPresetInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                    TextInput {
                        id: customPresetInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: RetroTokens.textPrimary
                        selectionColor: RetroTokens.stickyYellow
                        selectedTextColor: RetroTokens.primary
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textBodySm
                        clip: true

                        Keys.onReturnPressed: {
                            if (EqualizerStore.saveCustomPreset(text)) {
                                text = "";
                            }
                        }
                        Keys.onEnterPressed: {
                            if (EqualizerStore.saveCustomPreset(text)) {
                                text = "";
                            }
                        }
                        Keys.onEscapePressed: function(event) {
                            customPresetInput.focus = false;
                            event.accepted = true;
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Custom preset name..."
                            color: RetroTokens.textMuted
                            font: customPresetInput.font
                            visible: customPresetInput.text.length === 0
                        }
                    }
                }

                Rectangle {
                    implicitWidth: savePrTxt.implicitWidth + 14
                    implicitHeight: 26
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.mustard
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.primary

                    Text {
                        id: savePrTxt
                        anchors.centerIn: parent
                        text: "Save"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: RetroTokens.textLabelSm
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (EqualizerStore.saveCustomPreset(customPresetInput.text)) {
                                customPresetInput.text = "";
                            }
                        }
                    }
                }

                // Saved custom presets strip (load / delete)
                Flickable {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    contentWidth: customRow.implicitWidth
                    contentHeight: height
                    clip: true

                    Row {
                        id: customRow
                        spacing: 4

                        Repeater {
                            model: EqualizerStore.customPresets

                            delegate: Rectangle {
                                id: cpChip
                                required property var modelData
                                readonly property bool selected: EqualizerStore.activePreset === modelData.name

                                implicitWidth: cpInner.implicitWidth + 12
                                height: 26
                                radius: RetroTokens.radiusSm
                                color: cpChip.selected ? RetroTokens.stickyYellow : RetroTokens.surfaceBright
                                border.width: RetroTokens.borderHairline
                                border.color: cpChip.selected ? RetroTokens.primary : RetroTokens.outline

                                RowLayout {
                                    id: cpInner
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "★ " + cpChip.modelData.name
                                        color: RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: 10
                                        font.bold: cpChip.selected

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: EqualizerStore.selectCustomPreset(cpChip.modelData.name)
                                        }
                                    }

                                    Text {
                                        text: "×"
                                        color: RetroTokens.error
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                        font.bold: true

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: EqualizerStore.deleteCustomPreset(cpChip.modelData.name)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Reset Flat (0.0 dB + bypass)
                Rectangle {
                    implicitWidth: resetEqTxt.implicitWidth + 14
                    implicitHeight: 26
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.surfaceContainer
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.outline

                    Text {
                        id: resetEqTxt
                        anchors.centerIn: parent
                        text: "Reset Flat"
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: RetroTokens.textLabelSm
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: EqualizerStore.resetFlat()
                    }
                }
            }

            // Honest Backend Status Footer
            Text {
                Layout.fillWidth: true
                text: EqualizerStore.applying
                    ? "Applying 10-band curve via EasyEffects (PipeWire)..."
                    : ("Backend: EasyEffects 32-band IIR (±12 dB) • " + EqualizerStore.statusMessage)
                color: EqualizerStore.statusIsError ? RetroTokens.error : RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }
    }
}
