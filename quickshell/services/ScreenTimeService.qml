pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    // Event-driven screen time tracker powered by Hyprland IPC rawEvent stream.
    // Zero 1-second polling. Stores ONLY app class identifiers & durations
    // (never window titles or sensitive text) with daily JSON rotation.
    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string screenTimeDir: root.dataHome + "/arch-dotfiles/screen-time"

    // Lockscreen / idle classes that pause active screen time attribution
    readonly property var ignoredClasses: [
        "hyprlock", "swaylock", "gtklock", "waylock", "xscreensaver"
    ]
    // Guard against crediting long unattended idle or suspend gaps to one app
    readonly property int maxSegmentSeconds: 1800
    readonly property int suspendWallDriftSeconds: 15

    property string currentDateKey: root.formatLocalDate(new Date())
    readonly property string todayFilePath: root.screenTimeDir + "/" + root.currentDateKey + ".json"

    property string activeAppClass: ""
    property bool trackingPaused: false
    property var appDurations: ({})   // map: appClass -> integer seconds
    property int totalSeconds: 0
    property bool loaded: false
    property bool corrupted: false
    property string errorMessage: ""
    property int eventCount: 0

    property double segmentStartEpochMs: Date.now()
    property bool dirEnsured: false
    property bool dirty: false
    property string pendingJson: ""

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatLocalDate(d) {
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate());
    }

    function normalizeClass(rawClass) {
        if (typeof rawClass !== "string") {
            return "";
        }
        const cleaned = rawClass.trim();
        if (cleaned.length === 0) {
            return "";
        }
        const lower = cleaned.toLowerCase();
        if (root.ignoredClasses.indexOf(lower) !== -1) {
            return "";
        }
        return cleaned;
    }

    function formatDuration(sec) {
        const s = Math.max(0, Math.round(sec));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const rem = s % 60;
        if (h > 0) {
            return h + "h " + m + "m";
        }
        if (m > 0) {
            return m + "m " + rem + "s";
        }
        return rem + "s";
    }

    function sortedEntries() {
        const map = root.appDurations || {};
        const keys = Object.keys(map);
        const arr = [];
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const val = Number(map[k]) || 0;
            if (val > 0) {
                arr.push({
                    appClass: k,
                    seconds: Math.round(val),
                    ratio: root.totalSeconds > 0 ? Math.min(1.0, val / root.totalSeconds) : 0.0
                });
            }
        }
        arr.sort(function(a, b) {
            return b.seconds - a.seconds;
        });
        return arr;
    }

    function recomputeTotal() {
        const map = root.appDurations || {};
        let sum = 0;
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; i++) {
            const val = Number(map[keys[i]]) || 0;
            if (val > 0) {
                sum += val;
            }
        }
        root.totalSeconds = Math.round(sum);
    }

    function checkDateRollover() {
        const today = root.formatLocalDate(new Date());
        if (today !== root.currentDateKey) {
            root.flushPersistNow();
            root.appDurations = ({});
            root.totalSeconds = 0;
            root.currentDateKey = today;
            root.segmentStartEpochMs = Date.now();
            root.monoSegment.restart();
            root.dayFile.reload();
        }
    }

    function creditSeconds(appClass, deltaSec) {
        const cls = root.normalizeClass(appClass);
        const secs = Math.round(deltaSec);
        if (cls.length === 0 || secs <= 0) {
            return;
        }
        const next = Object.assign({}, root.appDurations);
        next[cls] = (Number(next[cls]) || 0) + secs;
        root.appDurations = next;
        root.recomputeTotal();
        root.schedulePersist();
    }

    function flushActiveSegment() {
        root.checkDateRollover();
        const nowEpochMs = Date.now();
        const monoMs = root.monoSegment.restartMs();
        const wallMs = Math.max(0, nowEpochMs - root.segmentStartEpochMs);
        root.segmentStartEpochMs = nowEpochMs;

        if (root.trackingPaused || root.activeAppClass.length === 0) {
            return;
        }

        // Suspend/sleep detection: if wall-clock jumped significantly ahead of monotonic time,
        // do not attribute suspended time to the previously focused app.
        const wallDriftSec = Math.abs(wallMs - monoMs) / 1000.0;
        if (wallDriftSec > root.suspendWallDriftSeconds) {
            return;
        }

        const elapsedSec = Math.floor(Math.min(monoMs / 1000.0, root.maxSegmentSeconds));
        if (elapsedSec > 0) {
            root.creditSeconds(root.activeAppClass, elapsedSec);
        }
    }

    function handleActiveAppChanged(rawClass) {
        root.flushActiveSegment();
        root.activeAppClass = root.normalizeClass(rawClass);
        root.eventCount += 1;
    }

    function setPaused(paused) {
        const nextPaused = !!paused;
        if (nextPaused === root.trackingPaused) {
            return;
        }
        if (nextPaused) {
            root.flushActiveSegment();
        } else {
            root.segmentStartEpochMs = Date.now();
            root.monoSegment.restart();
        }
        root.trackingPaused = nextPaused;
    }

    function resetToday() {
        root.persistDebounce.stop();
        root.dirty = false;
        root.segmentStartEpochMs = Date.now();
        root.monoSegment.restart();
        root.appDurations = ({});
        root.totalSeconds = 0;
        root.persist();
    }

    function syncInitialToplevel() {
        const tl = Hyprland.activeToplevel;
        if (tl && tl.lastIpcObject && typeof tl.lastIpcObject.class === "string") {
            const cls = root.normalizeClass(tl.lastIpcObject.class);
            if (cls.length > 0 && root.activeAppClass.length === 0) {
                root.activeAppClass = cls;
                root.segmentStartEpochMs = Date.now();
                root.monoSegment.restart();
            }
        }
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec([
            "cp", "--", root.todayFilePath, root.todayFilePath + ".corrupt." + stamp
        ]);
    }

    function parseDayJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.appDurations = ({});
            root.totalSeconds = 0;
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !parsed.apps || typeof parsed.apps !== "object") {
                throw new Error("Invalid screen-time schema");
            }
            const cleaned = {};
            const keys = Object.keys(parsed.apps);
            for (let i = 0; i < keys.length; i++) {
                const cls = root.normalizeClass(keys[i]);
                const val = Number(parsed.apps[keys[i]]);
                if (cls.length > 0 && isFinite(val) && val > 0) {
                    cleaned[cls] = Math.round(val);
                }
            }
            root.appDurations = cleaned;
            root.recomputeTotal();
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[ScreenTimeService] Corrupt screen-time file for date:", root.currentDateKey);
            root.appDurations = ({});
            root.totalSeconds = 0;
            root.corrupted = true;
            root.errorMessage = "Corrupt screen-time file detected (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
    }

    function schedulePersist() {
        root.dirty = true;
        // Debounce rapid window-switch writes (8s) while staying inactive when idle
        root.persistDebounce.restart();
    }

    function flushPersistNow() {
        root.persistDebounce.stop();
        if (root.dirty) {
            root.persist();
        }
    }

    function persist() {
        root.persistDebounce.stop();
        root.dirty = false;
        const payload = {
            schemaVersion: root.schemaVersion,
            date: root.currentDateKey,
            updatedAt: new Date().toISOString(),
            totalSeconds: root.totalSeconds,
            apps: root.appDurations
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.dayFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    Component.onCompleted: root.syncInitialToplevel()
    Component.onDestruction: {
        root.flushActiveSegment();
        root.flushPersistNow();
    }

    // One-shot write debounce (8s); inactive when idle
    property Timer persistDebounce: Timer {
        interval: 8000
        repeat: false
        running: false
        onTriggered: root.persist()
    }

    property ElapsedTimer monoSegment: ElapsedTimer {}

    // Native Hyprland IPC event listener (event-driven, zero polling)
    property Connections hyprConnections: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event) {
                return;
            }
            if (event.name === "activewindow") {
                // Hyprland format: "<class>,<title>" — parse ONLY the class, discard title
                const parts = event.parse(2);
                const appClass = (parts && parts.length > 0) ? parts[0] : "";
                root.handleActiveAppChanged(appClass);
            } else if (event.name === "workspace" || event.name === "focusedmon" || event.name === "closewindow") {
                // Flush elapsed segment cleanly on workspace/monitor/window transitions
                root.flushActiveSegment();
            }
        }
        function onActiveToplevelChanged() {
            const tl = Hyprland.activeToplevel;
            if (!tl) {
                root.handleActiveAppChanged("");
            } else if (tl.lastIpcObject && typeof tl.lastIpcObject.class === "string") {
                root.handleActiveAppChanged(tl.lastIpcObject.class);
            }
        }
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.screenTimeDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.dayFile.setText(root.pendingJson);
                }
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView dayFile: FileView {
        path: root.todayFilePath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseDayJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load screen-time (" + FileViewError.toString(error) + ")";
            }
            root.appDurations = ({});
            root.totalSeconds = 0;
            root.loaded = true;
        }
        onSaveFailed: {
            root.dirEnsured = false;
        }
    }
}
