pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string agendaPath: root.dataHome + "/arch-dotfiles/agenda.json"
    readonly property string statusPath: root.stateHome + "/arch-dotfiles/gcal-sync-status.json"
    readonly property string syncScriptPath: Quickshell.shellDir + "/../scripts/sync-gcal.py"

    property var events: []
    property var eventsByDate: ({})
    property bool agendaLoaded: false
    property bool hasCache: false
    property bool agendaCorrupted: false
    property string agendaError: ""
    property string calendarName: ""
    property string generatedAt: ""

    // syncState: "ok" | "offline" | "error" | "unconfigured" | "never"
    property string syncState: "never"
    property string syncMessage: "Calendar not synced yet"
    property string lastAttemptAt: ""
    property string lastSuccessAt: ""
    property bool syncing: false

    function urlToLocalPath(urlVal) {
        const s = String(urlVal);
        if (s.indexOf("file://") === 0) {
            return decodeURIComponent(s.slice(7));
        }
        return s;
    }

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatLocalDate(d) {
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate());
    }

    function rebuildDateIndex(list) {
        const index = {};
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            const dates = Array.isArray(ev.dates) && ev.dates.length > 0
                ? ev.dates
                : (typeof ev.date === "string" && ev.date.length === 10 ? [ev.date] : []);
            for (let j = 0; j < dates.length; j++) {
                const dk = dates[j];
                if (!index[dk]) {
                    index[dk] = [];
                }
                index[dk].push(ev);
            }
        }
        root.eventsByDate = index;
    }

    function eventsForDate(dateKey) {
        const list = root.eventsByDate[dateKey];
        return Array.isArray(list) ? list : [];
    }

    function hasEventsOnDate(dateKey) {
        const list = root.eventsByDate[dateKey];
        return Array.isArray(list) && list.length > 0;
    }

    function parseAgendaJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.events = [];
            root.eventsByDate = ({});
            root.hasCache = false;
            root.agendaCorrupted = false;
            root.agendaError = "";
            root.agendaLoaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.events)) {
                throw new Error("Invalid agenda.json schema");
            }
            const cleaned = [];
            for (let i = 0; i < parsed.events.length; i++) {
                const ev = parsed.events[i];
                if (!ev || typeof ev !== "object" || typeof ev.summary !== "string") {
                    continue;
                }
                cleaned.push({
                    uid: typeof ev.uid === "string" ? ev.uid : ("ev-" + i),
                    summary: ev.summary,
                    date: typeof ev.date === "string" ? ev.date : "",
                    dates: Array.isArray(ev.dates) ? ev.dates : [],
                    startTime: typeof ev.startTime === "string" ? ev.startTime : "",
                    endTime: typeof ev.endTime === "string" ? ev.endTime : "",
                    allDay: ev.allDay === true,
                    location: typeof ev.location === "string" ? ev.location : "",
                    recurring: ev.recurring === true
                });
            }
            root.events = cleaned;
            root.rebuildDateIndex(cleaned);
            root.calendarName = typeof parsed.calendarName === "string" ? parsed.calendarName : "";
            root.generatedAt = typeof parsed.generatedAt === "string" ? parsed.generatedAt : "";
            root.hasCache = true;
            root.agendaCorrupted = false;
            root.agendaError = "";
        } catch (err) {
            console.warn("[CalendarStore] Corrupt agenda.json detected.");
            root.events = [];
            root.eventsByDate = ({});
            root.hasCache = false;
            root.agendaCorrupted = true;
            root.agendaError = "Corrupt agenda.json cache.";
        }
        root.agendaLoaded = true;
    }

    function parseStatusJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.syncState = "never";
            root.syncMessage = "Calendar not synced yet";
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object") {
                return;
            }
            const validStates = ["ok", "offline", "error", "unconfigured", "never"];
            root.syncState = (typeof parsed.state === "string" && validStates.indexOf(parsed.state) !== -1)
                ? parsed.state
                : "error";
            root.syncMessage = typeof parsed.message === "string" ? parsed.message : "";
            root.lastAttemptAt = typeof parsed.lastAttemptAt === "string" ? parsed.lastAttemptAt : "";
            root.lastSuccessAt = typeof parsed.lastSuccessAt === "string" ? parsed.lastSuccessAt : "";
        } catch (err) {
            root.syncState = "error";
            root.syncMessage = "Invalid sync status metadata";
        }
    }

    function refreshNow() {
        if (root.syncing) {
            return;
        }
        root.syncing = true;
        root.syncProcess.exec(["python3", root.syncScriptPath]);
    }

    function reloadFiles() {
        root.agendaFile.reload();
        root.statusFile.reload();
    }

    property Process syncProcess: Process {
        onExited: {
            root.syncing = false;
            root.reloadFiles();
        }
    }

    // Event-driven file watchers (zero polling)
    property FileView agendaFile: FileView {
        path: root.agendaPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.parseAgendaJson(text())
        onFileChanged: reload()
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.agendaError = "Failed to load agenda.json (" + FileViewError.toString(error) + ")";
            }
            root.events = [];
            root.eventsByDate = ({});
            root.hasCache = false;
            root.agendaLoaded = true;
        }
    }

    property FileView statusFile: FileView {
        path: root.statusPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.parseStatusJson(text())
        onFileChanged: reload()
        onLoadFailed: {
            root.syncState = "never";
            root.syncMessage = root.hasCache
                ? "Showing local agenda cache"
                : "Not configured (see scripts/calendar-url.example)";
        }
    }
}
