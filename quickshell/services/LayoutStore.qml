pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property int topRailInset: 54
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string dataDir: dataHome + "/arch-dotfiles"
    readonly property string layoutPath: dataDir + "/widgets.json"

    property bool editMode: false
    property bool dashboardVisible: true
    property bool loaded: false
    property var widgetStates: ({})
    property bool dirEnsured: false
    property string pendingJson: ""

    readonly property var widgetCatalog: [
        { id: "clock",        title: "Flip Clock",        glyph: "󰥔" },
        { id: "pomodoro",     title: "Pomodoro Timer",    glyph: "󰔟" },
        { id: "sticky-notes", title: "Sticky Notes",      glyph: "󰎚" },
        { id: "journal",      title: "Daily Journal",     glyph: "󰂺" },
        { id: "calendar",     title: "Calendar & Agenda", glyph: "󰃭" },
        { id: "todo",         title: "Today's To-Do",     glyph: "󰄲" },
        { id: "progress",     title: "Daily Progress",    glyph: "󰓅" }
    ]

    readonly property int hiddenWidgetCount: {
        let count = 0;
        const st = root.widgetStates || {};
        for (let i = 0; i < root.widgetCatalog.length; i++) {
            const entry = st[root.widgetCatalog[i].id];
            if (entry && entry.visible === false) {
                count += 1;
            }
        }
        return count;
    }

    signal stateReloaded()
    signal widgetVisibilityChanged(string widgetId, bool visible)

    function isWidgetVisible(widgetId) {
        const entry = root.widgetStates ? root.widgetStates[widgetId] : null;
        return !(entry && entry.visible === false);
    }

    function widgetMonitorName(widgetId) {
        const entry = root.widgetStates ? root.widgetStates[widgetId] : null;
        if (entry && typeof entry.monitor === "string" && entry.monitor.length > 0) {
            return entry.monitor;
        }
        const fallback = root.resolveScreen("");
        return fallback ? fallback.name : "";
    }

    function clamp(val, minVal, maxVal) {
        if (maxVal < minVal) {
            return minVal;
        }
        return Math.max(minVal, Math.min(val, maxVal));
    }

    function resolveScreen(monitorName) {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return null;
        }
        if (typeof monitorName === "string" && monitorName.length > 0) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === monitorName) {
                    return screens[i];
                }
            }
        }
        // Prefer an external monitor (non-eDP) when connected, otherwise focused monitor / screens[0]
        for (let j = 0; j < screens.length; j++) {
            if (screens[j].name && screens[j].name.indexOf("eDP") !== 0) {
                return screens[j];
            }
        }
        const mon = Hyprland.focusedMonitor;
        if (mon && typeof mon.name === "string" && mon.name.length > 0) {
            for (let k = 0; k < screens.length; k++) {
                if (screens[k].name === mon.name) {
                    return screens[k];
                }
            }
        }
        return screens[0];
    }

    function nextScreen(currentScreen) {
        const screens = Quickshell.screens;
        if (!screens || screens.length <= 1) {
            return currentScreen || (screens && screens.length > 0 ? screens[0] : null);
        }
        const curName = currentScreen ? currentScreen.name : "";
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === curName) {
                return screens[(i + 1) % screens.length];
            }
        }
        return screens[0];
    }

    function getWidgetGeometry(widgetId, defaults) {
        const saved = widgetStates[widgetId];
        const monitorName = (saved && typeof saved.monitor === "string") ? saved.monitor : "";
        const screen = resolveScreen(monitorName);
        const screenW = screen ? screen.width : 1920;
        const screenH = screen ? screen.height : 1080;

        const minW = defaults.minWidth || 160;
        const minH = defaults.minHeight || 100;
        const maxW = Math.min(defaults.maxWidth || screenW, screenW);
        const maxH = Math.min(defaults.maxHeight || screenH, screenH);

        const rawW = (saved && typeof saved.width === "number" && isFinite(saved.width)) ? saved.width : defaults.width;
        const rawH = (saved && typeof saved.height === "number" && isFinite(saved.height)) ? saved.height : defaults.height;
        const w = clamp(Math.round(rawW), minW, maxW);
        const h = clamp(Math.round(rawH), minH, maxH);

        const rawX = (saved && typeof saved.x === "number" && isFinite(saved.x)) ? saved.x : defaults.x;
        const rawY = (saved && typeof saved.y === "number" && isFinite(saved.y)) ? saved.y : defaults.y;
        const x = clamp(Math.round(rawX), 0, Math.max(0, screenW - w));
        const maxY = Math.max(root.topRailInset, screenH - h);
        const y = clamp(Math.round(rawY), root.topRailInset, maxY);

        const visible = (saved && typeof saved.visible === "boolean") ? saved.visible : true;

        return {
            screen: screen,
            monitor: screen ? screen.name : monitorName,
            x: x,
            y: y,
            width: w,
            height: h,
            visible: visible
        };
    }

    function saveWidgetGeometry(widgetId, monitor, x, y, width, height, visible) {
        const next = Object.assign({}, widgetStates);
        next[widgetId] = {
            monitor: monitor || "",
            x: Math.round(x),
            y: Math.round(y),
            width: Math.round(width),
            height: Math.round(height),
            visible: visible !== false
        };
        widgetStates = next;
        persist();
    }

    function setWidgetVisible(widgetId, visible) {
        const flag = !!visible;
        const existing = widgetStates[widgetId] || {};
        const next = Object.assign({}, widgetStates);
        next[widgetId] = Object.assign({}, existing, { visible: flag });
        widgetStates = next;
        persist();
        widgetVisibilityChanged(widgetId, flag);
    }

    function toggleWidgetVisible(widgetId) {
        setWidgetVisible(widgetId, !isWidgetVisible(widgetId));
    }

    function showAllWidgets() {
        const next = Object.assign({}, widgetStates);
        for (let i = 0; i < root.widgetCatalog.length; i++) {
            const id = root.widgetCatalog[i].id;
            const existing = next[id] || {};
            next[id] = Object.assign({}, existing, { visible: true });
        }
        widgetStates = next;
        dashboardVisible = true;
        persist();
        for (let j = 0; j < root.widgetCatalog.length; j++) {
            widgetVisibilityChanged(root.widgetCatalog[j].id, true);
        }
    }

    function setDashboardVisible(visible) {
        dashboardVisible = !!visible;
        persist();
    }

    function toggleDashboardVisible() {
        setDashboardVisible(!dashboardVisible);
    }

    function toggleEditMode() {
        editMode = !editMode;
    }

    function parseLayoutJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            loaded = true;
            stateReloaded();
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object") {
                loaded = true;
                stateReloaded();
                return;
            }
            if (typeof parsed.schemaVersion === "number" && parsed.schemaVersion !== schemaVersion) {
                console.warn("[LayoutStore] Unsupported schemaVersion:", parsed.schemaVersion);
            }
            if (typeof parsed.dashboardVisible === "boolean") {
                dashboardVisible = parsed.dashboardVisible;
            }
            if (parsed.widgets && typeof parsed.widgets === "object") {
                widgetStates = parsed.widgets;
            }
        } catch (err) {
            console.warn("[LayoutStore] Invalid widgets.json, keeping defaults:", err);
        }
        loaded = true;
        stateReloaded();
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            dashboardVisible: root.dashboardVisible,
            widgets: root.widgetStates
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.layoutFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.layoutFile.setText(root.pendingJson);
                }
            } else {
                console.warn("[LayoutStore] Failed to ensure data directory:", root.dataDir);
            }
        }
    }

    property FileView layoutFile: FileView {
        path: root.layoutPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseLayoutJson(text())
        onLoadFailed: {
            root.loaded = true;
            root.stateReloaded();
        }
        onSaveFailed: {
            root.dirEnsured = false;
        }
    }
}
