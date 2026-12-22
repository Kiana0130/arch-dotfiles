pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string stateDir: root.stateHome + "/arch-dotfiles"
    readonly property string statePath: root.stateDir + "/pomodoro.json"

    // Modes: "focus", "shortBreak", "longBreak"
    property string mode: "focus"
    property bool running: false
    property bool paused: false

    property int focusMinutes: 25
    property int shortBreakMinutes: 5
    property int longBreakMinutes: 15
    property int sessionsBeforeLongBreak: 4
    property int completedFocusSessions: 0

    property real totalMs: 25 * 60 * 1000
    property real remainingMs: 25 * 60 * 1000
    property real segmentBaseMs: 25 * 60 * 1000
    property real deadlineEpochMs: 0

    property string lastNotificationTitle: ""
    property string lastStatusMessage: "Ready to focus"
    property bool loaded: false
    property bool dirEnsured: false
    property string pendingJson: ""

    function durationForMode(targetMode) {
        if (targetMode === "shortBreak") {
            return root.shortBreakMinutes * 60 * 1000;
        }
        if (targetMode === "longBreak") {
            return root.longBreakMinutes * 60 * 1000;
        }
        return root.focusMinutes * 60 * 1000;
    }

    function modeLabel(targetMode) {
        if (targetMode === "shortBreak") {
            return "Short Break";
        }
        if (targetMode === "longBreak") {
            return "Long Break";
        }
        return "Focus";
    }

    function formattedRemaining() {
        const totalSec = Math.ceil(Math.max(0, root.remainingMs) / 1000);
        const mins = Math.floor(totalSec / 60);
        const secs = totalSec % 60;
        const mm = mins < 10 ? ("0" + mins) : String(mins);
        const ss = secs < 10 ? ("0" + secs) : String(secs);
        return mm + ":" + ss;
    }

    function progressRatio() {
        if (root.totalMs <= 0) {
            return 0.0;
        }
        return Math.max(0.0, Math.min(1.0, 1.0 - (root.remainingMs / root.totalMs)));
    }

    function start() {
        if (root.running) {
            return;
        }
        if (root.remainingMs <= 0) {
            root.totalMs = root.durationForMode(root.mode);
            root.remainingMs = root.totalMs;
        }
        root.segmentBaseMs = root.remainingMs;
        root.deadlineEpochMs = Date.now() + root.remainingMs;
        root.monoTimer.restart();
        root.running = true;
        root.paused = false;
        root.lastStatusMessage = root.modeLabel(root.mode) + " running";
        root.persist();
    }

    function pause() {
        if (!root.running) {
            return;
        }
        root.remainingMs = Math.max(0, root.segmentBaseMs - root.monoTimer.elapsedMs());
        root.running = false;
        root.paused = true;
        root.deadlineEpochMs = 0;
        root.lastStatusMessage = root.modeLabel(root.mode) + " paused";
        root.persist();
    }

    function resume() {
        if (root.running || !root.paused) {
            return;
        }
        root.start();
    }

    function toggle() {
        if (root.running) {
            root.pause();
        } else {
            root.start();
        }
    }

    function reset() {
        root.running = false;
        root.paused = false;
        root.totalMs = root.durationForMode(root.mode);
        root.remainingMs = root.totalMs;
        root.segmentBaseMs = root.totalMs;
        root.deadlineEpochMs = 0;
        root.lastStatusMessage = "Reset " + root.modeLabel(root.mode);
        root.persist();
    }

    function setMode(targetMode) {
        if (targetMode !== "focus" && targetMode !== "shortBreak" && targetMode !== "longBreak") {
            return;
        }
        root.running = false;
        root.paused = false;
        root.mode = targetMode;
        root.totalMs = root.durationForMode(targetMode);
        root.remainingMs = root.totalMs;
        root.segmentBaseMs = root.totalMs;
        root.deadlineEpochMs = 0;
        root.lastStatusMessage = root.modeLabel(targetMode) + " ready";
        root.persist();
    }

    function adjustCurrentModeMinutes(delta) {
        if (root.running) {
            return;
        }
        if (root.mode === "focus") {
            root.focusMinutes = Math.max(1, Math.min(120, root.focusMinutes + delta));
        } else if (root.mode === "shortBreak") {
            root.shortBreakMinutes = Math.max(1, Math.min(60, root.shortBreakMinutes + delta));
        } else {
            root.longBreakMinutes = Math.max(1, Math.min(90, root.longBreakMinutes + delta));
        }
        root.totalMs = root.durationForMode(root.mode);
        root.remainingMs = root.totalMs;
        root.segmentBaseMs = root.totalMs;
        root.paused = false;
        root.persist();
    }

    function sendCompletionNotification(title, body) {
        root.lastNotificationTitle = title;
        // Safe argument list (no shell interpolation); delivers over org.freedesktop.Notifications
        root.notifyProcess.exec(["notify-send", "-a", "arch-dotfiles", "-u", "normal", title, body]);
    }

    function completeSession(notify) {
        root.running = false;
        root.paused = false;
        root.deadlineEpochMs = 0;

        let nextMode = "focus";
        let title = "Pomodoro complete";
        let body = "";

        if (root.mode === "focus") {
            root.completedFocusSessions += 1;
            const takeLong = (root.completedFocusSessions % root.sessionsBeforeLongBreak) === 0;
            nextMode = takeLong ? "longBreak" : "shortBreak";
            title = "Focus session complete";
            body = takeLong
                ? ("Session " + root.completedFocusSessions + " done. Time for a " + root.longBreakMinutes + "m long break.")
                : ("Session " + root.completedFocusSessions + " done. Time for a " + root.shortBreakMinutes + "m short break.");
        } else {
            nextMode = "focus";
            title = root.modeLabel(root.mode) + " finished";
            body = "Ready to start your next " + root.focusMinutes + "m focus session.";
        }

        if (notify) {
            root.sendCompletionNotification(title, body);
        }

        root.mode = nextMode;
        root.totalMs = root.durationForMode(nextMode);
        root.remainingMs = root.totalMs;
        root.segmentBaseMs = root.totalMs;
        root.lastStatusMessage = title + " — next: " + root.modeLabel(nextMode);
        root.persist();
    }

    function syncTick() {
        if (!root.running) {
            return;
        }
        const rem = root.segmentBaseMs - root.monoTimer.elapsedMs();
        if (rem <= 0) {
            root.remainingMs = 0;
            root.completeSession(true);
        } else {
            root.remainingMs = rem;
        }
    }

    function parseStateJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.loaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object") {
                root.loaded = true;
                return;
            }
            if (typeof parsed.focusMinutes === "number" && parsed.focusMinutes >= 1 && parsed.focusMinutes <= 120) {
                root.focusMinutes = Math.round(parsed.focusMinutes);
            }
            if (typeof parsed.shortBreakMinutes === "number" && parsed.shortBreakMinutes >= 1 && parsed.shortBreakMinutes <= 60) {
                root.shortBreakMinutes = Math.round(parsed.shortBreakMinutes);
            }
            if (typeof parsed.longBreakMinutes === "number" && parsed.longBreakMinutes >= 1 && parsed.longBreakMinutes <= 90) {
                root.longBreakMinutes = Math.round(parsed.longBreakMinutes);
            }
            if (typeof parsed.completedFocusSessions === "number" && parsed.completedFocusSessions >= 0) {
                root.completedFocusSessions = Math.round(parsed.completedFocusSessions);
            }
            if (parsed.mode === "focus" || parsed.mode === "shortBreak" || parsed.mode === "longBreak") {
                root.mode = parsed.mode;
            }
            root.totalMs = (typeof parsed.totalMs === "number" && parsed.totalMs > 0)
                ? parsed.totalMs
                : root.durationForMode(root.mode);

            if (parsed.running === true && typeof parsed.deadlineEpochMs === "number" && parsed.deadlineEpochMs > 0) {
                const rem = parsed.deadlineEpochMs - Date.now();
                if (rem <= 0) {
                    root.remainingMs = 0;
                    root.completeSession(true);
                } else {
                    root.remainingMs = rem;
                    root.segmentBaseMs = rem;
                    root.deadlineEpochMs = parsed.deadlineEpochMs;
                    root.monoTimer.restart();
                    root.running = true;
                    root.paused = false;
                    root.lastStatusMessage = root.modeLabel(root.mode) + " resumed";
                }
            } else if (parsed.paused === true && typeof parsed.remainingMs === "number" && parsed.remainingMs > 0) {
                root.remainingMs = Math.min(root.totalMs, parsed.remainingMs);
                root.segmentBaseMs = root.remainingMs;
                root.running = false;
                root.paused = true;
                root.deadlineEpochMs = 0;
                root.lastStatusMessage = root.modeLabel(root.mode) + " paused";
            } else {
                root.remainingMs = root.durationForMode(root.mode);
                root.segmentBaseMs = root.remainingMs;
                root.running = false;
                root.paused = false;
                root.deadlineEpochMs = 0;
            }
        } catch (err) {
            console.warn("[PomodoroStore] Invalid pomodoro.json state, using defaults.");
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            mode: root.mode,
            running: root.running,
            paused: root.paused,
            focusMinutes: root.focusMinutes,
            shortBreakMinutes: root.shortBreakMinutes,
            longBreakMinutes: root.longBreakMinutes,
            completedFocusSessions: root.completedFocusSessions,
            totalMs: Math.round(root.totalMs),
            remainingMs: Math.round(root.remainingMs),
            deadlineEpochMs: Math.round(root.deadlineEpochMs),
            updatedAt: new Date().toISOString()
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.stateFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    // Monotonic elapsed timer prevents drift from UI timer jitter
    property ElapsedTimer monoTimer: ElapsedTimer {}

    // Active ONLY while a Pomodoro session is actively running
    property Timer tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.running
        onTriggered: root.syncTick()
    }

    property Process notifyProcess: Process {}

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.stateDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.stateFile.setText(root.pendingJson);
                }
            }
        }
    }

    property FileView stateFile: FileView {
        path: root.statePath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseStateJson(text())
        onLoadFailed: {
            root.loaded = true;
        }
        onSaveFailed: {
            root.dirEnsured = false;
        }
    }
}
