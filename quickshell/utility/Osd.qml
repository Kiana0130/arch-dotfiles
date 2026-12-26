pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../themes"
import "../services"

// =============================================================================
// COZY RETRO VOLUME, BRIGHTNESS & MIC OSD (Zero-Polling, Click-Through)
// =============================================================================
// - Appears at bottom-center of the currently focused monitor whenever:
//   * PipeWire volume or mute state changes (automatic, event-driven)
//   * Hardware volume / mute / mic-mute / brightness keys invoke IPC:
//       quickshell ipc call osd volume|brightness|brightnessVal <pct>|mic|status
// - WlrLayer.Overlay + WlrKeyboardFocus.None + empty Region mask (100% click-through)
// - Auto-hides smoothly after 1.7s with zero idle CPU or Wayland redraws.
Scope {
    id: root

    property bool startupSettled: false
    property bool osdVisible: false
    property bool visualShown: false
    property string osdKind: "volume" // "volume" | "brightness" | "mic"
    property int osdPercent: 0
    property bool osdMuted: false
    property var targetScreen: null

    property int lastKnownVolume: -1
    property bool lastKnownMuted: false

    readonly property var activeScreen: root.targetScreen ? root.targetScreen : root.resolveFocusedScreen()

    readonly property string osdIcon: {
        if (root.osdKind === "brightness") {
            if (root.osdPercent <= 30) return "󰃞";
            if (root.osdPercent <= 70) return "󰃟";
            return "󰃠";
        }
        if (root.osdKind === "mic") {
            return root.osdMuted ? "󰍭" : "󰍬";
        }
        if (root.osdMuted || root.osdPercent === 0) return "󰖁";
        if (root.osdPercent <= 30) return "󰕿";
        if (root.osdPercent <= 70) return "󰖀";
        return "󰕾";
    }

    readonly property string osdTitle: {
        if (root.osdKind === "brightness") return "BRIGHTNESS";
        if (root.osdKind === "mic") return "MICROPHONE";
        return "VOLUME";
    }

    readonly property string osdValueText: {
        if (root.osdKind === "mic") {
            return root.osdMuted ? "MUTED" : "ACTIVE";
        }
        if (root.osdKind === "volume" && root.osdMuted) {
            return "MUTED";
        }
        return root.osdPercent + "%";
    }

    readonly property color badgeColor: {
        if ((root.osdKind === "volume" || root.osdKind === "mic") && root.osdMuted) {
            return RetroTokens.errorContainer;
        }
        if (root.osdKind === "brightness") {
            return RetroTokens.stickyYellow;
        }
        return RetroTokens.mustard;
    }

    readonly property color barFillColor: {
        if ((root.osdKind === "volume" || root.osdKind === "mic") && root.osdMuted) {
            return RetroTokens.error;
        }
        if (root.osdKind === "brightness") {
            return RetroTokens.mustard;
        }
        if (root.osdKind === "mic") {
            return RetroTokens.olive;
        }
        return RetroTokens.caramel;
    }

    function resolveFocusedScreen() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return null;
        }
        const mon = Hyprland.focusedMonitor;
        if (mon && typeof mon.name === "string" && mon.name.length > 0) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === mon.name) {
                    return screens[i];
                }
            }
        }
        return screens[0];
    }

    function presentOsd(kind, pct, muted) {
        root.osdKind = kind;
        root.osdPercent = Math.max(0, Math.min(100, Math.round(pct)));
        root.osdMuted = muted === true;
        root.targetScreen = root.resolveFocusedScreen();
        hideSurfaceTimer.stop();
        root.osdVisible = true;
        root.visualShown = true;
        autoDismissTimer.restart();
    }

    function showCurrentVolume() {
        root.lastKnownVolume = SystemStatusService.volumePercent;
        root.lastKnownMuted = SystemStatusService.audioMuted;
        root.presentOsd("volume", SystemStatusService.volumePercent, SystemStatusService.audioMuted);
    }

    function queryBrightness() {
        if (brightnessProbe.running) {
            brightnessProbe.running = false;
        }
        brightnessProbe.exec(["brightnessctl", "-m"]);
    }

    function queryMicState() {
        if (micProbe.running) {
            micProbe.running = false;
        }
        micProbe.exec(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]);
    }

    // Suppress spurious PipeWire discovery events during initial shell startup
    Timer {
        id: startupGuardTimer
        interval: 1200
        repeat: false
        running: true
        onTriggered: {
            root.lastKnownVolume = SystemStatusService.volumePercent;
            root.lastKnownMuted = SystemStatusService.audioMuted;
            root.startupSettled = true;
        }
    }

    Timer {
        id: autoDismissTimer
        interval: 1700
        repeat: false
        onTriggered: {
            root.visualShown = false;
            hideSurfaceTimer.restart();
        }
    }

    Timer {
        id: hideSurfaceTimer
        interval: SettingsStore.animationsEnabled ? 160 : 1
        repeat: false
        onTriggered: {
            if (!root.visualShown) {
                root.osdVisible = false;
                root.targetScreen = null;
            }
        }
    }

    // React automatically to any PipeWire volume or mute change (zero polling)
    Connections {
        target: SystemStatusService
        function onVolumePercentChanged() {
            if (!root.startupSettled) {
                root.lastKnownVolume = SystemStatusService.volumePercent;
                return;
            }
            if (SystemStatusService.volumePercent !== root.lastKnownVolume) {
                root.showCurrentVolume();
            }
        }
        function onAudioMutedChanged() {
            if (!root.startupSettled) {
                root.lastKnownMuted = SystemStatusService.audioMuted;
                return;
            }
            if (SystemStatusService.audioMuted !== root.lastKnownMuted) {
                root.showCurrentVolume();
            }
        }
    }

    // One-shot brightness probe (invoked ONLY on brightness key / IPC)
    Process {
        id: brightnessProbe
        stdout: StdioCollector {
            id: brightnessStdout
            onStreamFinished: {
                const raw = (brightnessStdout.text || "").trim();
                const m = raw.match(/(\d+)%/);
                if (m) {
                    root.presentOsd("brightness", parseInt(m[1], 10), false);
                }
            }
        }
    }

    // One-shot microphone mute probe (invoked ONLY on XF86AudioMicMute IPC)
    Process {
        id: micProbe
        stdout: StdioCollector {
            id: micStdout
            onStreamFinished: {
                const raw = (micStdout.text || "").trim();
                const muted = raw.indexOf("[MUTED]") !== -1;
                const m = raw.match(/Volume:\s*([0-9.]+)/);
                const pct = m ? Math.round(Math.max(0, Math.min(1, parseFloat(m[1]))) * 100) : (muted ? 0 : 100);
                root.presentOsd("mic", muted ? 0 : pct, muted);
            }
        }
    }

    // Hyprland hardware key IPC:
    //   quickshell ipc call osd volume|brightness|brightnessVal <pct>|mic|status
    IpcHandler {
        target: "osd"
        function volume(): void { root.showCurrentVolume(); }
        function brightness(): void { root.queryBrightness(); }
        function brightnessVal(percent: int): void { root.presentOsd("brightness", percent, false); }
        function mic(): void { root.queryMicState(); }
        function status(): string {
            return JSON.stringify({
                visible: root.osdVisible,
                kind: root.osdKind,
                percent: root.osdPercent,
                muted: root.osdMuted
            });
        }
    }

    PanelWindow {
        id: osdWindow

        screen: root.activeScreen
        visible: root.osdVisible
        color: "transparent"

        implicitWidth: 280
        implicitHeight: 64

        // Empty input mask: 100% click-through so pointer & focus are never disturbed
        mask: Region {}

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "arch-dotfiles-osd"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.anchors {
            bottom: true
        }
        WlrLayershell.margins {
            bottom: 64
        }

        PaperCard {
            id: osdCard
            anchors.centerIn: parent
            width: 268
            height: 54

            elevated: true
            cardColor: RetroTokens.surfaceBright
            borderColor: RetroTokens.primaryContainer
            borderWidth: RetroTokens.borderCard
            cardRadius: 27
            contentPadding: 0

            opacity: root.visualShown ? 1.0 : 0.0
            scale: root.visualShown ? 1.0 : 0.94

            Behavior on opacity {
                NumberAnimation { duration: SettingsStore.animationsEnabled ? 130 : 0; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: SettingsStore.animationsEnabled ? 130 : 0; easing.type: Easing.OutCubic }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 16
                spacing: 12

                // Circular Cozy Retro icon medallion
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: root.badgeColor
                    border.width: RetroTokens.borderHairline
                    border.color: ((root.osdKind === "volume" || root.osdKind === "mic") && root.osdMuted)
                        ? RetroTokens.error
                        : RetroTokens.primary

                    Text {
                        anchors.centerIn: parent
                        text: root.osdIcon
                        color: ((root.osdKind === "volume" || root.osdKind === "mic") && root.osdMuted)
                            ? RetroTokens.error
                            : RetroTokens.primary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 16
                    }
                }

                // Label + Percentage + Smooth Progress Track
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: root.osdTitle
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.7
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.osdValueText
                            color: ((root.osdKind === "volume" || root.osdKind === "mic") && root.osdMuted)
                                ? RetroTokens.error
                                : RetroTokens.textPrimary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: RetroTokens.textMonoMd
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: RetroTokens.surfaceContainerHigh
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.outline
                        clip: true

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.round(parent.width * ((root.osdMuted && root.osdKind === "volume") ? 0.0 : (Math.max(0, Math.min(100, root.osdPercent)) / 100.0)))
                            radius: 3
                            color: root.barFillColor

                            Behavior on width {
                                NumberAnimation { duration: SettingsStore.animationsEnabled ? 85 : 0; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            }
        }
    }
}
