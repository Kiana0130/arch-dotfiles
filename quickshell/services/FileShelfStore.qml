pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (root.homeDir + "/.local/share")
    readonly property string dataDir: root.dataHome + "/arch-dotfiles"
    readonly property string shelfPath: root.dataDir + "/file-shelf.json"

    // Stores ONLY file/folder references (path, label, kind, addedAt) — never file contents
    property var items: []
    property var availabilityMap: ({})
    property bool loaded: false
    property bool corrupted: false
    property string errorMessage: ""
    property string statusMessage: ""

    property bool dirEnsured: false
    property string pendingJson: ""
    property int idCounter: 0

    function normalizePath(rawPath) {
        if (typeof rawPath !== "string") {
            return "";
        }
        let p = rawPath.trim();
        if (p.length === 0) {
            return "";
        }
        if (p.indexOf("file://") === 0) {
            p = decodeURIComponent(p.slice(7));
        }
        if (p === "~") {
            p = root.homeDir;
        } else if (p.indexOf("~/") === 0) {
            p = root.homeDir + p.slice(1);
        }
        // Trim trailing slash except root "/"
        while (p.length > 1 && p.charAt(p.length - 1) === "/") {
            p = p.slice(0, -1);
        }
        return p;
    }

    function basenameOf(pathStr) {
        if (pathStr === "/") {
            return "/";
        }
        const idx = pathStr.lastIndexOf("/");
        return idx >= 0 ? pathStr.slice(idx + 1) : pathStr;
    }

    function generateId() {
        root.idCounter += 1;
        return "shelf-" + Date.now() + "-" + root.idCounter;
    }

    function sanitizeItem(raw, fallbackIndex) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const path = root.normalizePath(raw.path);
        if (path.length === 0) {
            return null;
        }
        const id = (typeof raw.id === "string" && raw.id.length > 0)
            ? raw.id
            : ("shelf-legacy-" + fallbackIndex);
        const label = (typeof raw.label === "string" && raw.label.trim().length > 0)
            ? raw.label.trim()
            : root.basenameOf(path);
        const kind = (raw.kind === "dir" || raw.kind === "file") ? raw.kind : "file";
        const addedAt = typeof raw.addedAt === "string" ? raw.addedAt : new Date().toISOString();
        return {
            id: id,
            path: path,
            label: label,
            kind: kind,
            addedAt: addedAt
        };
    }

    function addPath(rawPath, customLabel) {
        const cleanPath = root.normalizePath(rawPath);
        if (cleanPath.length === 0) {
            return "";
        }
        const list = Array.isArray(root.items) ? root.items : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].path === cleanPath) {
                root.statusMessage = "Already on shelf";
                return list[i].id;
            }
        }
        const label = (typeof customLabel === "string" && customLabel.trim().length > 0)
            ? customLabel.trim()
            : root.basenameOf(cleanPath);
        const entry = {
            id: root.generateId(),
            path: cleanPath,
            label: label,
            kind: "file",
            addedAt: new Date().toISOString()
        };
        root.items = [entry].concat(list);
        root.corrupted = false;
        root.errorMessage = "";
        root.statusMessage = "Added reference";
        root.persist();
        root.checkAvailability();
        return entry.id;
    }

    function removeItem(itemId) {
        if (typeof itemId !== "string" || itemId.length === 0) {
            return false;
        }
        const list = Array.isArray(root.items) ? root.items : [];
        const next = [];
        let removed = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === itemId) {
                removed = true;
            } else {
                next.push(list[i]);
            }
        }
        if (removed) {
            root.items = next;
            root.statusMessage = "Removed reference";
            root.persist();
        }
        return removed;
    }

    function isPathAvailable(pathStr) {
        if (root.availabilityMap.hasOwnProperty(pathStr)) {
            return root.availabilityMap[pathStr].exists === true;
        }
        return true;
    }

    function openItem(pathStr) {
        if (typeof pathStr !== "string" || pathStr.length === 0) {
            return false;
        }
        if (!root.isPathAvailable(pathStr)) {
            root.statusMessage = "Path no longer exists on disk";
            return false;
        }
        // Safe argument list — no shell interpolation
        root.openProcess.exec(["xdg-open", pathStr]);
        root.statusMessage = "Opened " + root.basenameOf(pathStr);
        return true;
    }

    function copyPath(pathStr) {
        if (typeof pathStr !== "string" || pathStr.length === 0) {
            return;
        }
        root.copyProcess.exec(["wl-copy", "--", pathStr]);
        root.statusMessage = "Copied path";
    }

    // One-shot existence + file/dir check triggered ONLY when FileShelf opens or adds an entry
    function checkAvailability() {
        const list = Array.isArray(root.items) ? root.items : [];
        if (list.length === 0 || root.statProcess.running) {
            return;
        }
        const args = [
            "python3", "-c",
            "import json, os, sys; "
            + "res = {}; "
            + "[res.__setitem__(p, {'exists': os.path.exists(p), 'kind': 'dir' if os.path.isdir(p) else 'file'}) for p in sys.argv[1:]]; "
            + "print(json.dumps(res))"
        ];
        for (let i = 0; i < list.length; i++) {
            args.push(list[i].path);
        }
        root.statProcess.exec(args);
    }

    function applyStatOutput(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            return;
        }
        try {
            const parsed = JSON.parse(rawText.trim());
            if (!parsed || typeof parsed !== "object") {
                return;
            }
            root.availabilityMap = parsed;
            const list = Array.isArray(root.items) ? root.items : [];
            let kindUpdated = false;
            const next = [];
            for (let i = 0; i < list.length; i++) {
                const it = list[i];
                const info = parsed[it.path];
                if (info && info.exists && info.kind && info.kind !== it.kind) {
                    next.push({
                        id: it.id,
                        path: it.path,
                        label: it.label,
                        kind: info.kind,
                        addedAt: it.addedAt
                    });
                    kindUpdated = true;
                } else {
                    next.push(it);
                }
            }
            if (kindUpdated) {
                root.items = next;
                root.persist();
            }
        } catch (err) {
            console.warn("[FileShelfStore] Failed to parse availability check.");
        }
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec(["cp", "--", root.shelfPath, root.shelfPath + ".corrupt." + stamp]);
    }

    function parseShelfJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.items = [];
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.items)) {
                throw new Error("Invalid file-shelf.json schema");
            }
            const cleaned = [];
            for (let i = 0; i < parsed.items.length; i++) {
                const item = root.sanitizeItem(parsed.items[i], i);
                if (item !== null) {
                    cleaned.push(item);
                }
            }
            root.items = cleaned;
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[FileShelfStore] Corrupt file-shelf.json detected; preserving backup.");
            root.items = [];
            root.corrupted = true;
            root.errorMessage = "Corrupt file-shelf.json detected (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            updatedAt: new Date().toISOString(),
            items: Array.isArray(root.items) ? root.items : []
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.shelfFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    property Process openProcess: Process {
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.statusMessage = "Failed to open path (xdg-open exit " + exitCode + ")";
            }
        }
    }

    property Process copyProcess: Process {
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.statusMessage = "wl-copy unavailable";
            }
        }
    }

    property Process statProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: root.applyStatOutput(text)
        }
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.shelfFile.setText(root.pendingJson);
                }
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView shelfFile: FileView {
        path: root.shelfPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseShelfJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load file-shelf.json (" + FileViewError.toString(error) + ")";
            }
            root.items = [];
            root.loaded = true;
        }
        onSaveFailed: function(error) {
            root.dirEnsured = false;
            root.errorMessage = "Failed to save file-shelf.json (" + FileViewError.toString(error) + ")";
        }
    }
}
