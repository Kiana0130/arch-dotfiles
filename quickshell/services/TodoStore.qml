pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string dataDir: root.dataHome + "/arch-dotfiles"
    readonly property string todoPath: root.dataDir + "/todo.json"

    property var tasks: []
    property bool loaded: false
    property bool corrupted: false
    property string errorMessage: ""
    property string todayKey: root.formatLocalDate(new Date())

    // Reactive daily & total metrics (computed on change, zero polling)
    property int totalCount: 0
    property int completedCount: 0
    property int todayTotalCount: 0
    property int todayCompletedCount: 0
    property real todayProgressRatio: 0.0
    property int todayProgressPercent: 0

    property bool dirEnsured: false
    property string pendingJson: ""
    property int idCounter: 0

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatLocalDate(d) {
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate());
    }

    function datePartFromIso(isoStr) {
        if (typeof isoStr !== "string" || isoStr.length < 10) {
            return "";
        }
        return isoStr.slice(0, 10);
    }

    function isValidDateKey(val) {
        return typeof val === "string" && /^\d{4}-\d{2}-\d{2}$/.test(val);
    }

    function msUntilNextMidnight() {
        const now = new Date();
        const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 0, 0, 2, 0);
        return Math.max(1000, next.getTime() - now.getTime());
    }

    // Daily relevance definition (single source of truth for Todo + Progress):
    // A task counts toward today's daily progress if:
    //   1. task.dueDate === todayKey, OR
    //   2. task has no dueDate ("") AND is either incomplete OR was completed today.
    // This gives a natural daily reset for undated completed tasks while keeping
    // unfinished undated tasks actionable and preventing division by zero.
    function isRelevantForToday(task) {
        if (!task || typeof task !== "object") {
            return false;
        }
        const due = typeof task.dueDate === "string" ? task.dueDate : "";
        if (due === root.todayKey) {
            return true;
        }
        if (due === "") {
            if (!task.completed) {
                return true;
            }
            return root.datePartFromIso(task.completedAt) === root.todayKey;
        }
        return false;
    }

    function recomputeMetrics() {
        const list = Array.isArray(root.tasks) ? root.tasks : [];
        let total = list.length;
        let done = 0;
        let todayTotal = 0;
        let todayDone = 0;

        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t.completed) {
                done++;
            }
            if (root.isRelevantForToday(t)) {
                todayTotal++;
                if (t.completed) {
                    todayDone++;
                }
            }
        }

        root.totalCount = total;
        root.completedCount = done;
        root.todayTotalCount = todayTotal;
        root.todayCompletedCount = todayDone;
        root.todayProgressRatio = todayTotal > 0 ? (todayDone / todayTotal) : 0.0;
        root.todayProgressPercent = todayTotal > 0 ? Math.round((todayDone * 100) / todayTotal) : 0;
    }

    function generateId() {
        root.idCounter += 1;
        return "todo-" + Date.now() + "-" + root.idCounter;
    }

    function sanitizeTask(raw, fallbackIndex) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const title = typeof raw.title === "string" ? raw.title.trim() : "";
        if (title.length === 0) {
            return null;
        }
        const id = (typeof raw.id === "string" && raw.id.length > 0)
            ? raw.id
            : ("todo-legacy-" + fallbackIndex);
        const completed = raw.completed === true;
        const dueDate = root.isValidDateKey(raw.dueDate) ? raw.dueDate : "";
        const createdAt = typeof raw.createdAt === "string" ? raw.createdAt : new Date().toISOString();
        const completedAt = (completed && typeof raw.completedAt === "string")
            ? raw.completedAt
            : (completed ? (root.todayKey + "T00:00:00") : null);
        return {
            id: id,
            title: title,
            completed: completed,
            dueDate: dueDate,
            createdAt: createdAt,
            completedAt: completedAt
        };
    }

    function addTask(title, dueDate) {
        const cleanTitle = typeof title === "string" ? title.trim() : "";
        if (cleanTitle.length === 0) {
            return "";
        }
        const cleanDue = root.isValidDateKey(dueDate) ? dueDate : "";
        const item = {
            id: root.generateId(),
            title: cleanTitle,
            completed: false,
            dueDate: cleanDue,
            createdAt: new Date().toISOString(),
            completedAt: null
        };
        const next = [item].concat(Array.isArray(root.tasks) ? root.tasks : []);
        root.tasks = next;
        root.corrupted = false;
        root.errorMessage = "";
        root.recomputeMetrics();
        root.persist();
        return item.id;
    }

    function toggleTask(taskId) {
        if (typeof taskId !== "string" || taskId.length === 0) {
            return false;
        }
        const list = Array.isArray(root.tasks) ? root.tasks : [];
        let changed = false;
        const next = [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t.id === taskId) {
                const nextDone = !t.completed;
                const nowLocal = root.formatLocalDate(new Date()) + "T"
                    + root.pad2(new Date().getHours()) + ":"
                    + root.pad2(new Date().getMinutes()) + ":"
                    + root.pad2(new Date().getSeconds());
                next.push({
                    id: t.id,
                    title: t.title,
                    completed: nextDone,
                    dueDate: t.dueDate,
                    createdAt: t.createdAt,
                    completedAt: nextDone ? nowLocal : null
                });
                changed = true;
            } else {
                next.push(t);
            }
        }
        if (changed) {
            root.tasks = next;
            root.recomputeMetrics();
            root.persist();
        }
        return changed;
    }

    function updateTask(taskId, newTitle, newDueDate) {
        const cleanTitle = typeof newTitle === "string" ? newTitle.trim() : "";
        if (typeof taskId !== "string" || taskId.length === 0 || cleanTitle.length === 0) {
            return false;
        }
        const list = Array.isArray(root.tasks) ? root.tasks : [];
        let changed = false;
        const next = [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t.id === taskId) {
                const due = (newDueDate === undefined)
                    ? t.dueDate
                    : (root.isValidDateKey(newDueDate) ? newDueDate : "");
                next.push({
                    id: t.id,
                    title: cleanTitle,
                    completed: t.completed,
                    dueDate: due,
                    createdAt: t.createdAt,
                    completedAt: t.completedAt
                });
                changed = true;
            } else {
                next.push(t);
            }
        }
        if (changed) {
            root.tasks = next;
            root.recomputeMetrics();
            root.persist();
        }
        return changed;
    }

    function removeTask(taskId) {
        if (typeof taskId !== "string" || taskId.length === 0) {
            return false;
        }
        const list = Array.isArray(root.tasks) ? root.tasks : [];
        const next = [];
        let removed = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === taskId) {
                removed = true;
            } else {
                next.push(list[i]);
            }
        }
        if (removed) {
            root.tasks = next;
            root.recomputeMetrics();
            root.persist();
        }
        return removed;
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec(["cp", "--", root.todoPath, root.todoPath + ".corrupt." + stamp]);
    }

    function parseTodoJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.tasks = [];
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            root.recomputeMetrics();
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.tasks)) {
                throw new Error("Invalid todo.json schema");
            }
            if (typeof parsed.schemaVersion === "number" && parsed.schemaVersion !== root.schemaVersion) {
                console.warn("[TodoStore] Unsupported schemaVersion:", parsed.schemaVersion);
            }
            const cleaned = [];
            for (let i = 0; i < parsed.tasks.length; i++) {
                const item = root.sanitizeTask(parsed.tasks[i], i);
                if (item !== null) {
                    cleaned.push(item);
                }
            }
            root.tasks = cleaned;
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[TodoStore] Corrupt todo.json detected; preserving backup.");
            root.tasks = [];
            root.corrupted = true;
            root.errorMessage = "Corrupt todo.json detected (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
        root.recomputeMetrics();
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            updatedAt: new Date().toISOString(),
            tasks: Array.isArray(root.tasks) ? root.tasks : []
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.todoFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    // One-shot midnight timer (fires once every 24 hours to roll over todayKey)
    property Timer midnightTimer: Timer {
        interval: root.msUntilNextMidnight()
        repeat: false
        running: true
        onTriggered: {
            root.todayKey = root.formatLocalDate(new Date());
            root.recomputeMetrics();
            interval = root.msUntilNextMidnight();
            restart();
        }
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.todoFile.setText(root.pendingJson);
                }
            } else {
                console.warn("[TodoStore] Failed to ensure data directory:", root.dataDir);
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView todoFile: FileView {
        path: root.todoPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseTodoJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load todo.json (" + FileViewError.toString(error) + ")";
            }
            root.tasks = [];
            root.loaded = true;
            root.recomputeMetrics();
        }
        onSaveFailed: function(error) {
            root.dirEnsured = false;
            root.errorMessage = "Failed to save todo.json (" + FileViewError.toString(error) + ")";
        }
    }
}
