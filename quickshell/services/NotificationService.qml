pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

QtObject {
    id: root

    // Single integrated Quickshell NotificationServer.
    // Stays active while Island is collapsed so notifications are never lost,
    // while Notifications.qml history UI is strictly lazy-loaded.
    // Privacy: notification body/summary are NEVER written to console logs.
    readonly property int schemaVersion: 1
    readonly property int maxHistoryItems: 50
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string dataDir: root.dataHome + "/arch-dotfiles"
    readonly property string historyPath: root.dataDir + "/notifications-history.json"

    property bool dndEnabled: false
    property int unreadCount: 0
    property var history: []
    property bool loaded: false
    property bool corrupted: false
    property string errorMessage: ""

    property bool dirEnsured: false
    property string pendingJson: ""
    property int localIdCounter: 0

    // Live tracked Notification objects managed by NotificationServer
    readonly property var liveNotifications: root.server.trackedNotifications
        ? root.server.trackedNotifications.values
        : []

    function urgencyLabel(urgencyEnum) {
        if (urgencyEnum === NotificationUrgency.Critical) {
            return "critical";
        }
        if (urgencyEnum === NotificationUrgency.Low) {
            return "low";
        }
        return "normal";
    }

    function markAllRead() {
        root.unreadCount = 0;
    }

    function toggleDnd() {
        root.dndEnabled = !root.dndEnabled;
    }

    function recordHistoryEntry(appName, summary, body, urgencyStr, transientFlag) {
        if (transientFlag === true) {
            return;
        }
        root.localIdCounter += 1;
        const entry = {
            id: "notif-" + Date.now() + "-" + root.localIdCounter,
            appName: typeof appName === "string" && appName.length > 0 ? appName : "System",
            summary: typeof summary === "string" ? summary : "",
            body: typeof body === "string" ? body : "",
            urgency: (urgencyStr === "low" || urgencyStr === "critical") ? urgencyStr : "normal",
            timestamp: new Date().toISOString()
        };
        const current = Array.isArray(root.history) ? root.history : [];
        let next = [entry].concat(current);
        if (next.length > root.maxHistoryItems) {
            next = next.slice(0, root.maxHistoryItems);
        }
        root.history = next;
        root.corrupted = false;
        root.errorMessage = "";
        if (!root.dndEnabled) {
            root.unreadCount += 1;
        }
        root.persist();
    }

    function dismissLive(notifObj) {
        if (notifObj && typeof notifObj.dismiss === "function") {
            notifObj.dismiss();
        }
    }

    function invokeAction(actionObj) {
        if (actionObj && typeof actionObj.invoke === "function") {
            actionObj.invoke();
        }
    }

    function sendReply(notifObj, replyText) {
        const clean = typeof replyText === "string" ? replyText.trim() : "";
        if (notifObj && clean.length > 0 && typeof notifObj.sendInlineReply === "function") {
            notifObj.sendInlineReply(clean);
            return true;
        }
        return false;
    }

    function removeHistoryItem(entryId) {
        const list = Array.isArray(root.history) ? root.history : [];
        const next = [];
        let removed = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === entryId) {
                removed = true;
            } else {
                next.push(list[i]);
            }
        }
        if (removed) {
            root.history = next;
            root.persist();
        }
        return removed;
    }

    function clearHistory() {
        const live = root.liveNotifications;
        if (live && live.length > 0) {
            for (let i = live.length - 1; i >= 0; i--) {
                if (live[i]) {
                    live[i].dismiss();
                }
            }
        }
        root.history = [];
        root.unreadCount = 0;
        root.persist();
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec([
            "cp", "--", root.historyPath, root.historyPath + ".corrupt." + stamp
        ]);
    }

    function parseHistoryJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.history = [];
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.items)) {
                throw new Error("Invalid notifications-history.json schema");
            }
            const cleaned = [];
            const cap = Math.min(parsed.items.length, root.maxHistoryItems);
            for (let i = 0; i < cap; i++) {
                const it = parsed.items[i];
                if (!it || typeof it !== "object") {
                    continue;
                }
                cleaned.push({
                    id: typeof it.id === "string" ? it.id : ("notif-legacy-" + i),
                    appName: typeof it.appName === "string" ? it.appName : "System",
                    summary: typeof it.summary === "string" ? it.summary : "",
                    body: typeof it.body === "string" ? it.body : "",
                    urgency: (it.urgency === "low" || it.urgency === "critical") ? it.urgency : "normal",
                    timestamp: typeof it.timestamp === "string" ? it.timestamp : ""
                });
            }
            root.history = cleaned;
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[NotificationService] Corrupt notifications-history.json detected; preserving backup.");
            root.history = [];
            root.corrupted = true;
            root.errorMessage = "Corrupt notification history (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            maxHistoryItems: root.maxHistoryItems,
            updatedAt: new Date().toISOString(),
            items: Array.isArray(root.history) ? root.history : []
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        if (root.dirEnsured) {
            root.historyFile.setText(root.pendingJson);
            return;
        }
        if (root.dirCreator.running) {
            return;
        }
        root.dirCreator.running = true;
    }

    property NotificationServer server: NotificationServer {
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: true

        onNotification: function(notif) {
            if (!notif) {
                return;
            }
            notif.tracked = true;
            root.recordHistoryEntry(
                notif.appName,
                notif.summary,
                notif.body,
                root.urgencyLabel(notif.urgency),
                notif.transient
            );
        }
    }

    property Process dirCreator: Process {
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.historyFile.setText(root.pendingJson);
                }
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView historyFile: FileView {
        path: root.historyPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseHistoryJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load notification history (" + FileViewError.toString(error) + ")";
            }
            root.history = [];
            root.loaded = true;
        }
        onSaveFailed: {
            root.dirEnsured = false;
        }
    }
}
