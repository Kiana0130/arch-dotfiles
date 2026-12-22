pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 10-Band Audio Equalizer Store & Backend Bridge (EasyEffects / PipeWire).
// Adapted from Serpantinum presets + Cozy Retro Planner custom preset support.
// Persists state & custom presets atomically to XDG_DATA_HOME/arch-dotfiles/equalizer.json.
QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string dataDir: root.dataHome + "/arch-dotfiles"
    readonly property string eqPath: root.dataDir + "/equalizer.json"
    readonly property string backendScriptPath: Quickshell.shellDir + "/../scripts/apply-equalizer.py"

    readonly property var bandLabels: ["32", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    readonly property real minDb: -12.0
    readonly property real maxDb: 12.0

    // Built-in presets adapted directly from Serpantinum `equalizer.sh` + Podcast
    readonly property var builtInPresets: [
        { name: "Flat",         bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
        { name: "Bass Boost",   bands: [5, 7, 5, 2, 1, 0, 0, 0, 1, 2] },
        { name: "Treble Boost", bands: [-2, -1, 0, 1, 2, 3, 4, 5, 6, 6] },
        { name: "Vocal",        bands: [-2, -1, 1, 3, 5, 5, 4, 2, 1, 0] },
        { name: "Pop",          bands: [2, 4, 2, 0, 1, 2, 4, 2, 1, 2] },
        { name: "Rock",         bands: [5, 4, 2, -1, -2, -1, 2, 4, 5, 6] },
        { name: "Classical",    bands: [0, 1, 2, 2, 2, 2, 1, 2, 3, 4] },
        { name: "Jazz",         bands: [3, 3, 1, 1, 1, 1, 2, 1, 2, 3] },
        { name: "Podcast",      bands: [-3, -2, 0, 2, 4, 5, 3, 1, -1, -2] }
    ]

    property var bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property string activePreset: "Flat"
    property var customPresets: [] // [{ name: string, bands: [10 numbers] }]

    property bool backendAvailable: false
    property bool cavaAvailable: false
    property bool serviceRunning: false
    property bool bypassed: true
    property bool applying: false
    property bool loaded: false
    property bool probed: false
    property string statusMessage: "Checking audio backend..."
    property bool statusIsError: false

    property bool dirEnsured: false
    property string pendingJson: ""

    readonly property bool isFlat: {
        const arr = Array.isArray(root.bands) ? root.bands : [];
        for (let i = 0; i < arr.length; i++) {
            if (Math.abs(Number(arr[i]) || 0) >= 0.05) {
                return false;
            }
        }
        return true;
    }

    function clampDb(val) {
        const n = Number(val);
        if (!isFinite(n)) return 0.0;
        return Math.round(Math.max(root.minDb, Math.min(root.maxDb, n)) * 10) / 10;
    }

    function normalizeBands(rawBands) {
        const out = [];
        for (let i = 0; i < 10; i++) {
            out.push((Array.isArray(rawBands) && i < rawBands.length) ? root.clampDb(rawBands[i]) : 0.0);
        }
        return out;
    }

    function probeBackend() {
        if (!root.probeProcess.running) {
            root.probeProcess.exec(["python3", root.backendScriptPath, "--probe"]);
        }
    }

    function setBand(index, dbVal) {
        if (index < 0 || index >= 10) return;
        const next = root.normalizeBands(root.bands);
        next[index] = root.clampDb(dbVal);
        root.bands = next;
        root.activePreset = root.isFlat ? "Flat" : "Custom";
        root.applyDebounce.restart();
        root.persist();
    }

    function adjustBand(index, deltaDb) {
        if (index < 0 || index >= 10) return;
        const cur = (Array.isArray(root.bands) && index < root.bands.length) ? Number(root.bands[index]) : 0;
        root.setBand(index, cur + deltaDb);
    }

    function selectBuiltInPreset(presetName) {
        for (let i = 0; i < root.builtInPresets.length; i++) {
            if (root.builtInPresets[i].name === presetName) {
                root.bands = root.normalizeBands(root.builtInPresets[i].bands);
                root.activePreset = presetName;
                root.persist();
                root.applyNow();
                return true;
            }
        }
        return false;
    }

    function selectCustomPreset(presetName) {
        const list = Array.isArray(root.customPresets) ? root.customPresets : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === presetName) {
                root.bands = root.normalizeBands(list[i].bands);
                root.activePreset = presetName;
                root.persist();
                root.applyNow();
                return true;
            }
        }
        return false;
    }

    function saveCustomPreset(rawName) {
        const clean = (typeof rawName === "string") ? rawName.trim().slice(0, 28) : "";
        if (clean.length === 0) {
            return false;
        }
        const curBands = root.normalizeBands(root.bands);
        const list = Array.isArray(root.customPresets) ? root.customPresets : [];
        const next = [];
        let replaced = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === clean) {
                next.push({ name: clean, bands: curBands });
                replaced = true;
            } else {
                next.push(list[i]);
            }
        }
        if (!replaced) {
            next.push({ name: clean, bands: curBands });
        }
        root.customPresets = next;
        root.activePreset = clean;
        root.statusIsError = false;
        root.statusMessage = "Saved custom preset: " + clean;
        root.persist();
        root.applyNow();
        return true;
    }

    function deleteCustomPreset(presetName) {
        const list = Array.isArray(root.customPresets) ? root.customPresets : [];
        const next = [];
        let removed = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === presetName) {
                removed = true;
            } else {
                next.push(list[i]);
            }
        }
        if (!removed) return false;
        root.customPresets = next;
        if (root.activePreset === presetName) {
            root.activePreset = root.isFlat ? "Flat" : "Custom";
        }
        root.persist();
        return true;
    }

    function resetFlat() {
        root.bands = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
        root.activePreset = "Flat";
        root.persist();
        root.applyNow();
    }

    function applyNow() {
        root.applyDebounce.stop();
        const arr = root.normalizeBands(root.bands);
        const csv = arr.map(function(v) { return v.toFixed(1); }).join(",");
        root.applying = true;
        const args = ["python3", root.backendScriptPath, "--bands", csv];
        if (root.isFlat) {
            args.push("--bypass");
        }
        root.applyProcess.exec(args);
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
            if (Array.isArray(parsed.bands)) {
                root.bands = root.normalizeBands(parsed.bands);
            }
            if (typeof parsed.activePreset === "string" && parsed.activePreset.length > 0) {
                root.activePreset = parsed.activePreset;
            }
            if (Array.isArray(parsed.customPresets)) {
                const cleaned = [];
                for (let i = 0; i < parsed.customPresets.length; i++) {
                    const p = parsed.customPresets[i];
                    if (p && typeof p.name === "string" && p.name.trim().length > 0 && Array.isArray(p.bands)) {
                        cleaned.push({ name: p.name.trim().slice(0, 28), bands: root.normalizeBands(p.bands) });
                    }
                }
                root.customPresets = cleaned;
            }
        } catch (err) {
            console.warn("[EqualizerStore] Invalid equalizer.json, keeping Flat defaults.");
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            activePreset: root.activePreset,
            bands: root.normalizeBands(root.bands),
            customPresets: Array.isArray(root.customPresets) ? root.customPresets : [],
            updatedAt: new Date().toISOString()
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.eqFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    // Short debounce while dragging sliders so EasyEffects isn't spammed every pixel
    property Timer applyDebounce: Timer {
        interval: 220
        repeat: false
        running: false
        onTriggered: root.applyNow()
    }

    property Process probeProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.probed = true;
                if (!text || text.trim().length === 0) {
                    root.backendAvailable = false;
                    root.statusIsError = true;
                    root.statusMessage = "Audio backend probe failed";
                    return;
                }
                try {
                    const p = JSON.parse(text.trim());
                    root.backendAvailable = p.ok === true;
                    root.cavaAvailable = p.cavaAvailable === true;
                    root.serviceRunning = p.serviceRunning === true;
                    root.statusIsError = !root.backendAvailable;
                    root.statusMessage = p.message || (root.backendAvailable ? "EasyEffects ready" : "EasyEffects unavailable");
                } catch (err) {
                    root.backendAvailable = false;
                    root.statusIsError = true;
                    root.statusMessage = "Invalid probe response";
                }
            }
        }
    }

    property Process applyProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.applying = false;
                if (!text || text.trim().length === 0) return;
                try {
                    const p = JSON.parse(text.trim());
                    root.statusIsError = p.ok !== true;
                    root.statusMessage = p.message || "";
                    if (typeof p.bypassed === "boolean") root.bypassed = p.bypassed;
                    if (typeof p.serviceRunning === "boolean") root.serviceRunning = p.serviceRunning;
                    if (p.backend === "none") root.backendAvailable = false;
                } catch (err) {
                    root.statusIsError = true;
                    root.statusMessage = "Failed to parse equalizer response";
                }
            }
        }
        onExited: root.applying = false
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.eqFile.setText(root.pendingJson);
                }
            }
        }
    }

    property FileView eqFile: FileView {
        path: root.eqPath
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
