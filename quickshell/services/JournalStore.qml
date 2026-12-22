pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string journalDir: root.dataHome + "/arch-dotfiles/journal"

    property string selectedDate: root.formatLocalDate(new Date())
    readonly property string currentFilePath: root.journalDir + "/" + root.selectedDate + ".json"

    property string content: ""
    property string mood: ""
    property string updatedAt: ""
    property bool hasEntry: false
    property bool loaded: false
    property bool dirty: false
    property bool corrupted: false
    property string errorMessage: ""

    property bool dirEnsured: false
    property string pendingJson: ""
    property string pendingDateSwitch: ""

    signal entryReloaded()

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatLocalDate(d) {
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate());
    }

    function isValidDateKey(val) {
        return typeof val === "string" && /^\d{4}-\d{2}-\d{2}$/.test(val);
    }

    function todayKey() {
        return root.formatLocalDate(new Date());
    }

    function parseDateKey(dateKey) {
        const parts = dateKey.split("-");
        if (parts.length !== 3) {
            return new Date();
        }
        return new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10), 12, 0, 0);
    }

    function selectDate(dateKey) {
        if (!root.isValidDateKey(dateKey)) {
            return false;
        }
        if (dateKey === root.selectedDate) {
            return true;
        }
        root.debounceTimer.stop();
        if (root.dirty) {
            // Finish atomic write to current date file before switching FileView path
            root.pendingDateSwitch = dateKey;
            root.persist();
            return true;
        }
        root.applyDateSwitch(dateKey);
        return true;
    }

    function applyDateSwitch(dateKey) {
        root.pendingDateSwitch = "";
        root.loaded = false;
        root.corrupted = false;
        root.errorMessage = "";
        root.content = "";
        root.mood = "";
        root.updatedAt = "";
        root.hasEntry = false;
        root.selectedDate = dateKey;
        root.journalFile.reload();
    }

    function stepDate(deltaDays) {
        const d = root.parseDateKey(root.selectedDate);
        d.setDate(d.getDate() + deltaDays);
        root.selectDate(root.formatLocalDate(d));
    }

    function selectToday() {
        root.selectDate(root.todayKey());
    }

    function setEntry(newContent, newMood, immediate) {
        const textVal = typeof newContent === "string" ? newContent : root.content;
        const moodVal = (newMood !== undefined && typeof newMood === "string") ? newMood : root.mood;
        root.content = textVal;
        root.mood = moodVal;
        root.hasEntry = (textVal.trim().length > 0 || moodVal.trim().length > 0);
        root.corrupted = false;
        root.errorMessage = "";
        root.dirty = true;
        if (immediate === true) {
            root.debounceTimer.stop();
            root.persist();
        } else {
            root.debounceTimer.restart();
        }
    }

    function flushSave() {
        root.debounceTimer.stop();
        if (root.dirty) {
            root.persist();
        }
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec([
            "cp", "--", root.currentFilePath, root.currentFilePath + ".corrupt." + stamp
        ]);
    }

    function parseJournalJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.content = "";
            root.mood = "";
            root.updatedAt = "";
            root.hasEntry = false;
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            root.entryReloaded();
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || typeof parsed.content !== "string") {
                throw new Error("Invalid journal schema");
            }
            if (typeof parsed.schemaVersion === "number" && parsed.schemaVersion !== root.schemaVersion) {
                console.warn("[JournalStore] Unsupported schemaVersion for date:", root.selectedDate);
            }
            root.content = parsed.content;
            root.mood = typeof parsed.mood === "string" ? parsed.mood : "";
            root.updatedAt = typeof parsed.updatedAt === "string" ? parsed.updatedAt : "";
            root.hasEntry = (root.content.trim().length > 0 || root.mood.trim().length > 0);
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            // Never log journal contents; log only the date identifier
            console.warn("[JournalStore] Corrupt journal file for date:", root.selectedDate);
            root.content = "";
            root.mood = "";
            root.updatedAt = "";
            root.hasEntry = false;
            root.corrupted = true;
            root.errorMessage = "Corrupt journal entry for " + root.selectedDate + " (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
        root.entryReloaded();
    }

    function persist() {
        const nowIso = new Date().toISOString();
        root.updatedAt = nowIso;
        const payload = {
            schemaVersion: root.schemaVersion,
            date: root.selectedDate,
            updatedAt: nowIso,
            mood: root.mood,
            content: root.content
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        root.dirty = false;
        if (root.dirEnsured) {
            root.journalFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    // Short one-shot autosave debounce; inactive when idle
    property Timer debounceTimer: Timer {
        interval: 600
        repeat: false
        running: false
        onTriggered: root.persist()
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.journalDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.journalFile.setText(root.pendingJson);
                }
            } else {
                console.warn("[JournalStore] Failed to ensure journal directory:", root.journalDir);
                if (root.pendingDateSwitch.length > 0) {
                    root.applyDateSwitch(root.pendingDateSwitch);
                }
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView journalFile: FileView {
        path: root.currentFilePath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseJournalJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load journal (" + FileViewError.toString(error) + ")";
            }
            root.content = "";
            root.mood = "";
            root.updatedAt = "";
            root.hasEntry = false;
            root.loaded = true;
            root.entryReloaded();
        }
        onSaved: {
            if (root.pendingDateSwitch.length > 0) {
                root.applyDateSwitch(root.pendingDateSwitch);
            }
        }
        onSaveFailed: function(error) {
            root.dirEnsured = false;
            root.errorMessage = "Failed to save journal (" + FileViewError.toString(error) + ")";
            if (root.pendingDateSwitch.length > 0) {
                root.applyDateSwitch(root.pendingDateSwitch);
            }
        }
    }
}
