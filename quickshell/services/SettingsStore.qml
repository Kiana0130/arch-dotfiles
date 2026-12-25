pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// =============================================================================
// SettingsStore — Centralized Desktop Preferences Singleton (Phase 8)
// =============================================================================
// Stores shell-wide user preferences in:
//   ${XDG_CONFIG_HOME:-$HOME/.config}/arch-dotfiles/settings.json
//
// Design guarantees:
// - Strictly event-driven (zero polling, zero external daemon).
// - Atomic JSON writes via FileView + cached mkdir flag.
// - Schema versioned with migration hook and safe corrupt-file backup + recovery.
// - Never duplicates widget data (Notes, Todo, Journal, Pomodoro, Calendar,
//   LayoutStore, ClockStore keep ownership of their respective stores).
// - Never stores secrets or writes inside the Git repository.
QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
    readonly property string configDir: root.configHome + "/arch-dotfiles"
    readonly property string settingsPath: root.configDir + "/settings.json"

    // --- Default Values (Single Source of Truth) ---
    readonly property var defaults: ({
        dynamicThemeHarmony: true,
        themeHarmonyStrength: 1.0,
        cardShadowsEnabled: true,
        topRailVisible: true,
        dynamicIslandVisible: true,
        workspaceShowMonitorLabel: true,
        workspaceScrollEnabled: true,
        widgetsLockedAll: false,
        widgetHoverControls: true,
        animationsEnabled: true,
        widgetHoverHoldMs: 420,
        autoReleaseWidgetInput: true,
        islandExclusiveFocus: true
    })

    // --- Reactive Preferences: Appearance ---
    property bool dynamicThemeHarmony: true
    property real themeHarmonyStrength: 1.0      // 0.5 (Subtle) | 1.0 (Balanced) | 1.4 (Vivid)
    property bool cardShadowsEnabled: true

    // --- Reactive Preferences: Desktop ---
    property bool topRailVisible: true
    property bool dynamicIslandVisible: true
    property bool workspaceShowMonitorLabel: true
    property bool workspaceScrollEnabled: true

    // --- Reactive Preferences: Widgets ---
    property bool widgetsLockedAll: false
    property bool widgetHoverControls: true

    // --- Reactive Preferences: Behavior ---
    property bool animationsEnabled: true
    property int widgetHoverHoldMs: 420          // 200 | 420 | 700
    property bool autoReleaseWidgetInput: true
    property bool islandExclusiveFocus: true

    // --- Runtime Status ---
    property bool loaded: false
    property bool corrupted: false
    property string errorMessage: ""
    property bool dirEnsured: false
    property string pendingJson: ""

    signal settingChanged(string key, var value)
    signal settingsReloaded()
    signal settingsReset()

    function clampReal(val, minVal, maxVal) {
        if (typeof val !== "number" || !isFinite(val)) {
            return minVal;
        }
        return Math.max(minVal, Math.min(maxVal, val));
    }

    function clampInt(val, minVal, maxVal) {
        if (typeof val !== "number" || !isFinite(val)) {
            return minVal;
        }
        return Math.max(minVal, Math.min(maxVal, Math.round(val)));
    }

    function applyDefaultsInMemory() {
        root.dynamicThemeHarmony = root.defaults.dynamicThemeHarmony;
        root.themeHarmonyStrength = root.defaults.themeHarmonyStrength;
        root.cardShadowsEnabled = root.defaults.cardShadowsEnabled;
        root.topRailVisible = root.defaults.topRailVisible;
        root.dynamicIslandVisible = root.defaults.dynamicIslandVisible;
        root.workspaceShowMonitorLabel = root.defaults.workspaceShowMonitorLabel;
        root.workspaceScrollEnabled = root.defaults.workspaceScrollEnabled;
        root.widgetsLockedAll = root.defaults.widgetsLockedAll;
        root.widgetHoverControls = root.defaults.widgetHoverControls;
        root.animationsEnabled = root.defaults.animationsEnabled;
        root.widgetHoverHoldMs = root.defaults.widgetHoverHoldMs;
        root.autoReleaseWidgetInput = root.defaults.autoReleaseWidgetInput;
        root.islandExclusiveFocus = root.defaults.islandExclusiveFocus;
    }

    function migratePayload(parsed) {
        // Forward-compatible migration entry point.
        // Currently schemaVersion 1 is canonical; unknown/missing versions
        // normalize safely by reading known keys and filling defaults.
        const prefs = (parsed.preferences && typeof parsed.preferences === "object")
            ? parsed.preferences
            : parsed;
        return prefs;
    }

    function exportSnapshot() {
        return {
            dynamicThemeHarmony: root.dynamicThemeHarmony,
            themeHarmonyStrength: root.themeHarmonyStrength,
            cardShadowsEnabled: root.cardShadowsEnabled,
            topRailVisible: root.topRailVisible,
            dynamicIslandVisible: root.dynamicIslandVisible,
            workspaceShowMonitorLabel: root.workspaceShowMonitorLabel,
            workspaceScrollEnabled: root.workspaceScrollEnabled,
            widgetsLockedAll: root.widgetsLockedAll,
            widgetHoverControls: root.widgetHoverControls,
            animationsEnabled: root.animationsEnabled,
            widgetHoverHoldMs: root.widgetHoverHoldMs,
            autoReleaseWidgetInput: root.autoReleaseWidgetInput,
            islandExclusiveFocus: root.islandExclusiveFocus
        };
    }

    // --- Typed Setters (Validate -> Mutate -> Emit Signal -> Atomic Persist) ---
    function setDynamicThemeHarmony(val) {
        const next = !!val;
        if (root.dynamicThemeHarmony === next) return;
        root.dynamicThemeHarmony = next;
        root.settingChanged("dynamicThemeHarmony", next);
        root.persist();
    }

    function setThemeHarmonyStrength(val) {
        const next = Math.round(root.clampReal(Number(val), 0.25, 1.5) * 100) / 100;
        if (Math.abs(root.themeHarmonyStrength - next) < 0.005) return;
        root.themeHarmonyStrength = next;
        root.settingChanged("themeHarmonyStrength", next);
        root.persist();
    }

    function setCardShadowsEnabled(val) {
        const next = !!val;
        if (root.cardShadowsEnabled === next) return;
        root.cardShadowsEnabled = next;
        root.settingChanged("cardShadowsEnabled", next);
        root.persist();
    }

    function setTopRailVisible(val) {
        const next = !!val;
        if (root.topRailVisible === next) return;
        root.topRailVisible = next;
        root.settingChanged("topRailVisible", next);
        root.persist();
    }

    function setDynamicIslandVisible(val) {
        const next = !!val;
        if (root.dynamicIslandVisible === next) return;
        root.dynamicIslandVisible = next;
        root.settingChanged("dynamicIslandVisible", next);
        root.persist();
    }

    function setWorkspaceShowMonitorLabel(val) {
        const next = !!val;
        if (root.workspaceShowMonitorLabel === next) return;
        root.workspaceShowMonitorLabel = next;
        root.settingChanged("workspaceShowMonitorLabel", next);
        root.persist();
    }

    function setWorkspaceScrollEnabled(val) {
        const next = !!val;
        if (root.workspaceScrollEnabled === next) return;
        root.workspaceScrollEnabled = next;
        root.settingChanged("workspaceScrollEnabled", next);
        root.persist();
    }

    function setWidgetsLockedAll(val) {
        const next = !!val;
        if (root.widgetsLockedAll === next) return;
        root.widgetsLockedAll = next;
        root.settingChanged("widgetsLockedAll", next);
        root.persist();
    }

    function setWidgetHoverControls(val) {
        const next = !!val;
        if (root.widgetHoverControls === next) return;
        root.widgetHoverControls = next;
        root.settingChanged("widgetHoverControls", next);
        root.persist();
    }

    function setAnimationsEnabled(val) {
        const next = !!val;
        if (root.animationsEnabled === next) return;
        root.animationsEnabled = next;
        root.settingChanged("animationsEnabled", next);
        root.persist();
    }

    function setWidgetHoverHoldMs(val) {
        const next = root.clampInt(Number(val), 100, 1200);
        if (root.widgetHoverHoldMs === next) return;
        root.widgetHoverHoldMs = next;
        root.settingChanged("widgetHoverHoldMs", next);
        root.persist();
    }

    function setAutoReleaseWidgetInput(val) {
        const next = !!val;
        if (root.autoReleaseWidgetInput === next) return;
        root.autoReleaseWidgetInput = next;
        root.settingChanged("autoReleaseWidgetInput", next);
        root.persist();
    }

    function setIslandExclusiveFocus(val) {
        const next = !!val;
        if (root.islandExclusiveFocus === next) return;
        root.islandExclusiveFocus = next;
        root.settingChanged("islandExclusiveFocus", next);
        root.persist();
    }

    function resetDefaults() {
        root.applyDefaultsInMemory();
        root.corrupted = false;
        root.errorMessage = "";
        root.persist();
        root.settingsReset();
        root.settingsReloaded();
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec([
            "cp", "--", root.settingsPath, root.settingsPath + ".corrupt." + stamp
        ]);
    }

    function parseSettingsJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.applyDefaultsInMemory();
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            root.settingsReloaded();
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
                throw new Error("Invalid settings.json root type");
            }
            if (typeof parsed.schemaVersion === "number" && parsed.schemaVersion > root.schemaVersion) {
                console.warn("[SettingsStore] Newer schemaVersion detected:", parsed.schemaVersion);
            }
            const prefs = root.migratePayload(parsed);
            root.applyDefaultsInMemory();

            if (typeof prefs.dynamicThemeHarmony === "boolean") {
                root.dynamicThemeHarmony = prefs.dynamicThemeHarmony;
            }
            if (typeof prefs.themeHarmonyStrength === "number" && isFinite(prefs.themeHarmonyStrength)) {
                root.themeHarmonyStrength = Math.round(root.clampReal(prefs.themeHarmonyStrength, 0.25, 1.5) * 100) / 100;
            }
            if (typeof prefs.cardShadowsEnabled === "boolean") {
                root.cardShadowsEnabled = prefs.cardShadowsEnabled;
            }
            if (typeof prefs.topRailVisible === "boolean") {
                root.topRailVisible = prefs.topRailVisible;
            }
            if (typeof prefs.dynamicIslandVisible === "boolean") {
                root.dynamicIslandVisible = prefs.dynamicIslandVisible;
            }
            if (typeof prefs.workspaceShowMonitorLabel === "boolean") {
                root.workspaceShowMonitorLabel = prefs.workspaceShowMonitorLabel;
            }
            if (typeof prefs.workspaceScrollEnabled === "boolean") {
                root.workspaceScrollEnabled = prefs.workspaceScrollEnabled;
            }
            if (typeof prefs.widgetsLockedAll === "boolean") {
                root.widgetsLockedAll = prefs.widgetsLockedAll;
            }
            if (typeof prefs.widgetHoverControls === "boolean") {
                root.widgetHoverControls = prefs.widgetHoverControls;
            }
            if (typeof prefs.animationsEnabled === "boolean") {
                root.animationsEnabled = prefs.animationsEnabled;
            }
            if (typeof prefs.widgetHoverHoldMs === "number" && isFinite(prefs.widgetHoverHoldMs)) {
                root.widgetHoverHoldMs = root.clampInt(prefs.widgetHoverHoldMs, 100, 1200);
            }
            if (typeof prefs.autoReleaseWidgetInput === "boolean") {
                root.autoReleaseWidgetInput = prefs.autoReleaseWidgetInput;
            }
            if (typeof prefs.islandExclusiveFocus === "boolean") {
                root.islandExclusiveFocus = prefs.islandExclusiveFocus;
            }

            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[SettingsStore] Corrupt settings.json detected; preserving backup and loading defaults.");
            root.applyDefaultsInMemory();
            root.corrupted = true;
            root.errorMessage = "Corrupt settings.json recovered to defaults (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
        root.settingsReloaded();
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            updatedAt: new Date().toISOString(),
            preferences: root.exportSnapshot()
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.settingsFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.configDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.settingsFile.setText(root.pendingJson);
                }
            } else {
                console.warn("[SettingsStore] Failed to ensure config directory:", root.configDir);
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView settingsFile: FileView {
        path: root.settingsPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseSettingsJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load settings.json (" + FileViewError.toString(error) + ")";
            }
            root.applyDefaultsInMemory();
            root.loaded = true;
            root.settingsReloaded();
        }
        onSaveFailed: function(error) {
            root.dirEnsured = false;
            root.errorMessage = "Failed to save settings.json (" + FileViewError.toString(error) + ")";
        }
    }
}
