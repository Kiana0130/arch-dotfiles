pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.Mpris
import "../themes"
import "../services"

// =============================================================================
// 01 • MUSIC PLAYER & REAL 10-BAND EQUALIZER (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e._dynamic_island_utility_center` & Stitch v2
// - Real audio-reactive 14-bar visualizer powered by `cava` ONLY while this tab
//   is mounted AND MusicService.isPlaying is true (zero idle CPU; settles on pause).
// - Real 10-band PipeWire/EasyEffects equalizer adapted from Serpantinum's
//   `equalizer.sh` mechanism via `EqualizerStore` + `scripts/apply-equalizer.py`.
// - Built-in presets (Flat, Bass Boost, Treble Boost, Vocal, Pop, Rock, Classical,
//   Jazz, Podcast) + Save / Load / Delete custom presets persisted locally.
Item {
    id: root

    signal requestClose()

    // Sub-view toggle: "player" | "equalizer"
    property string subView: "player"
    readonly property int barCount: 14
    property var barLevels: [0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16]
    property real displayedPosSec: MusicService.positionSeconds

    readonly property bool isPausedState: MusicService.hasPlayer && !MusicService.isPlaying && MusicService.playbackStatusText === "Paused"
    readonly property real progressRatio: (MusicService.lengthSeconds > 0)
        ? Math.max(0.0, Math.min(1.0, root.displayedPosSec / MusicService.lengthSeconds))
        : 0.0

    function settleBars() {
        const resting = root.isPausedState ? 0.24 : 0.14;
        const arr = [];
        for (let i = 0; i < root.barCount; i++) {
            arr.push(resting);
        }
        root.barLevels = arr;
    }

    function barColorFor(index) {
        if (!MusicService.isPlaying) {
            return root.isPausedState ? RetroTokens.caramel : RetroTokens.outlineVariant;
        }
        const m = index % 4;
        if (m === 1) return RetroTokens.caramel;
        if (m === 3) return RetroTokens.olive;
        return RetroTokens.mustard;
    }

    Component.onCompleted: {
        EqualizerStore.probeBackend();
        root.displayedPosSec = MusicService.positionSeconds;
        if (!MusicService.isPlaying) {
            root.settleBars();
        }
    }

    Component.onDestruction: {
        if (cavaProcess.running) {
            cavaProcess.running = false;
        }
    }

    Connections {
        target: MusicService
        function onIsPlayingChanged() {
            root.displayedPosSec = MusicService.positionSeconds;
            if (!MusicService.isPlaying) {
                root.settleBars();
            }
        }
        function onTrackTitleChanged() {
            root.displayedPosSec = MusicService.positionSeconds;
        }
        function onPositionSecondsChanged() {
            root.displayedPosSec = MusicService.positionSeconds;
        }
    }

    // Lightweight 1s progress ticker active ONLY while this lazy tab is open AND playing
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && MusicService.isPlaying && MusicService.lengthSeconds > 0
        onTriggered: {
            const p = MusicService.positionSeconds;
            if (Math.abs(p - root.displayedPosSec) > 1.8) {
                root.displayedPosSec = p;
            } else {
                root.displayedPosSec = Math.min(MusicService.lengthSeconds, root.displayedPosSec + 1.0);
            }
        }
    }

    // On-demand `cava` visualizer stream: runs ONLY when Music tab is open AND playing
    Process {
        id: cavaProcess
        running: root.visible && root.subView === "player" && MusicService.isPlaying && EqualizerStore.cavaAvailable
        command: [
            "bash", "-c",
            "exec cava -p <(printf '[general]\\nbars = 14\\nframerate = 24\\nsensitivity = 140\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 1000\\nbar_delimiter = 59\\n')"
        ]
        stdout: SplitParser {
            onRead: function(data) {
                if (!MusicService.isPlaying) {
                    return;
                }
                const str = (data || "").trim();
                if (str.length === 0) return;
                const parts = str.split(";");
                const next = [];
                for (let i = 0; i < root.barCount; i++) {
                    const raw = i < parts.length ? (parseInt(parts[i], 10) || 0) : 0;
                    next.push(Math.max(0.14, Math.min(1.0, raw / 1000.0)));
                }
                root.barLevels = next;
            }
        }
        onExited: {
            if (!MusicService.isPlaying) {
                root.settleBars();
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
        // VIEW A: PLAYER + REAL AUDIO-REACTIVE VISUALIZER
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
                    width: 64
                    height: 64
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
                    text: "Start Spotify, MPV, VLC, or browser media playback to control MPRIS playback & live visualizer here. The 10-Band Equalizer tab remains available for system-wide PipeWire output."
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

                // Right column: Metadata + Live Cava Visualizer + Seek + Controls + Output Volume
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
                                    width: 7
                                    height: 7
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

                    // Live Cava Audio-Reactive Equalizer Visualizer
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 74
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

                                Text {
                                    text: EqualizerStore.cavaAvailable ? "ANALOG VU • CAVA LIVE" : "ANALOG VU • STATUS"
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: MusicService.isPlaying
                                        ? (EqualizerStore.cavaAvailable ? "Active Spectrum" : "Playing")
                                        : (root.isPausedState ? "Settled (Paused)" : "Idle")
                                    color: MusicService.isPlaying ? RetroTokens.olive : RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                }
                            }

                            RowLayout {
                                id: eqBarRow
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                Repeater {
                                    model: root.barCount

                                    delegate: Item {
                                        id: barSlot
                                        required property int index
                                        readonly property real level: (index < root.barLevels.length) ? root.barLevels[index] : 0.14

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: Math.max(5, Math.round(parent.height * barSlot.level))
                                            radius: 3
                                            color: root.barColorFor(barSlot.index)
                                            border.width: RetroTokens.borderHairline
                                            border.color: MusicService.isPlaying ? RetroTokens.primary : RetroTokens.outline
                                            opacity: MusicService.isPlaying ? 1.0 : (root.isPausedState ? 0.65 : 0.4)

                                            Behavior on height {
                                                NumberAnimation { duration: 75; easing.type: Easing.OutQuad }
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
                                    root.displayedPosSec = ratio * MusicService.lengthSeconds;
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
