pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Persistent preferences store for the Cozy Retro Flip Clock widget.
// Stores 12H/24H format, optional seconds mode, and timezone override locally
// in XDG_STATE_HOME/arch-dotfiles/clock.json via atomic FileView writes.
QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string stateDir: root.stateHome + "/arch-dotfiles"
    readonly property string statePath: root.stateDir + "/clock.json"

    // Default matches Stitch Cozy Retro Flip Clock (12H, minute precision, auto local TZ)
    property bool use24Hour: false
    property bool showSeconds: false
    property string timezoneOverride: ""

    property bool loaded: false
    property bool dirEnsured: false
    property string pendingJson: ""

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function detectTimezoneLabel(dateObj) {
        if (root.timezoneOverride && root.timezoneOverride.trim().length > 0) {
            return root.timezoneOverride.trim();
        }
        const d = (dateObj && !isNaN(dateObj.getTime())) ? dateObj : new Date();
        const offsetMin = -d.getTimezoneOffset();
        if (offsetMin === 480) return "WITA";
        if (offsetMin === 420) return "WIB";
        if (offsetMin === 540) return "WIT";
        const sign = offsetMin >= 0 ? "+" : "-";
        const absMin = Math.abs(offsetMin);
        const hrs = Math.floor(absMin / 60);
        const mins = absMin % 60;
        return "UTC" + sign + hrs + (mins > 0 ? (":" + root.pad2(mins)) : "");
    }

    function setUse24Hour(val) {
        const next = !!val;
        if (root.use24Hour === next) {
            return;
        }
        root.use24Hour = next;
        root.persist();
    }

    function toggle24Hour() {
        root.setUse24Hour(!root.use24Hour);
    }

    function setShowSeconds(val) {
        const next = !!val;
        if (root.showSeconds === next) {
            return;
        }
        root.showSeconds = next;
        root.persist();
    }

    function toggleSeconds() {
        root.setShowSeconds(!root.showSeconds);
    }

    function setTimezoneOverride(tzLabel) {
        const next = (typeof tzLabel === "string") ? tzLabel.trim().slice(0, 16) : "";
        if (root.timezoneOverride === next) {
            return;
        }
        root.timezoneOverride = next;
        root.persist();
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
            if (typeof parsed.use24Hour === "boolean") {
                root.use24Hour = parsed.use24Hour;
            }
            if (typeof parsed.showSeconds === "boolean") {
                root.showSeconds = parsed.showSeconds;
            }
            if (typeof parsed.timezoneOverride === "string") {
                root.timezoneOverride = parsed.timezoneOverride.trim().slice(0, 16);
            }
        } catch (err) {
            console.warn("[ClockStore] Invalid clock.json state, using defaults.");
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            use24Hour: root.use24Hour,
            showSeconds: root.showSeconds,
            timezoneOverride: root.timezoneOverride,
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
