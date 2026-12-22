pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
    readonly property string dataDir: root.dataHome + "/arch-dotfiles"
    readonly property string notesPath: root.dataDir + "/notes.json"

    property var notes: []
    // Stable ListModel so Repeater delegates update properties in-place without
    // destroying active TextInput/TextEdit instances during typing or autosave.
    property ListModel notesModel: ListModel {}
    property string selectedNoteId: ""
    property bool loaded: false
    property bool dirty: false
    property bool corrupted: false
    property string errorMessage: ""

    property bool dirEnsured: false
    property string pendingJson: ""
    property int idCounter: 0

    readonly property var validTags: ["accent", "warning", "success", "danger"]

    function rebuildModelFromNotes() {
        root.notesModel.clear();
        const list = Array.isArray(root.notes) ? root.notes : [];
        for (let i = 0; i < list.length; i++) {
            root.notesModel.append({
                noteId: list[i].id,
                title: list[i].title,
                content: list[i].content,
                colorTag: list[i].colorTag,
                updatedAt: list[i].updatedAt
            });
        }
    }

    function modelIndexOf(noteId) {
        for (let i = 0; i < root.notesModel.count; i++) {
            if (root.notesModel.get(i).noteId === noteId) {
                return i;
            }
        }
        return -1;
    }

    function generateId() {
        root.idCounter += 1;
        return "note-" + Date.now() + "-" + root.idCounter;
    }

    function normalizeTag(tag) {
        if (typeof tag === "string" && root.validTags.indexOf(tag) !== -1) {
            return tag;
        }
        return "accent";
    }

    function sanitizeNote(raw, fallbackIndex) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const id = (typeof raw.id === "string" && raw.id.length > 0)
            ? raw.id
            : ("note-legacy-" + fallbackIndex);
        const title = typeof raw.title === "string" ? raw.title : "Untitled";
        const content = typeof raw.content === "string" ? raw.content : "";
        const colorTag = root.normalizeTag(raw.colorTag);
        const updatedAt = typeof raw.updatedAt === "string" ? raw.updatedAt : new Date().toISOString();
        return {
            id: id,
            title: title,
            content: content,
            colorTag: colorTag,
            updatedAt: updatedAt
        };
    }

    function getSelectedNote() {
        const list = Array.isArray(root.notes) ? root.notes : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === root.selectedNoteId) {
                return list[i];
            }
        }
        return list.length > 0 ? list[0] : null;
    }

    function selectNote(noteId) {
        if (root.dirty) {
            root.flushSave();
        }
        root.selectedNoteId = noteId || "";
    }

    function addNote(title, content, colorTag) {
        if (root.dirty) {
            root.flushSave();
        }
        const cleanTitle = (typeof title === "string" && title.trim().length > 0)
            ? title.trim()
            : ("Note " + ((Array.isArray(root.notes) ? root.notes.length : 0) + 1));
        const item = {
            id: root.generateId(),
            title: cleanTitle,
            content: typeof content === "string" ? content : "",
            colorTag: root.normalizeTag(colorTag),
            updatedAt: new Date().toISOString()
        };
        const next = [item].concat(Array.isArray(root.notes) ? root.notes : []);
        root.notes = next;
        root.notesModel.insert(0, {
            noteId: item.id,
            title: item.title,
            content: item.content,
            colorTag: item.colorTag,
            updatedAt: item.updatedAt
        });
        root.selectedNoteId = item.id;
        root.corrupted = false;
        root.errorMessage = "";
        root.dirty = false;
        root.debounceTimer.stop();
        root.persist();
        return item.id;
    }

    function updateNote(noteId, title, content, colorTag, immediate) {
        if (typeof noteId !== "string" || noteId.length === 0) {
            return false;
        }
        const list = Array.isArray(root.notes) ? root.notes : [];
        let changed = false;
        let updatedItem = null;
        const next = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (n.id === noteId) {
                updatedItem = {
                    id: n.id,
                    title: typeof title === "string" ? title : n.title,
                    content: typeof content === "string" ? content : n.content,
                    colorTag: colorTag !== undefined ? root.normalizeTag(colorTag) : n.colorTag,
                    updatedAt: new Date().toISOString()
                };
                next.push(updatedItem);
                changed = true;
            } else {
                next.push(n);
            }
        }
        if (!changed || !updatedItem) {
            return false;
        }
        root.notes = next;
        const mIdx = root.modelIndexOf(noteId);
        if (mIdx >= 0) {
            root.notesModel.setProperty(mIdx, "title", updatedItem.title);
            root.notesModel.setProperty(mIdx, "content", updatedItem.content);
            root.notesModel.setProperty(mIdx, "colorTag", updatedItem.colorTag);
            root.notesModel.setProperty(mIdx, "updatedAt", updatedItem.updatedAt);
        }
        root.dirty = true;
        if (immediate === true) {
            root.debounceTimer.stop();
            root.persist();
        } else {
            root.debounceTimer.restart();
        }
        return true;
    }

    function removeNote(noteId) {
        if (typeof noteId !== "string" || noteId.length === 0) {
            return false;
        }
        root.debounceTimer.stop();
        const list = Array.isArray(root.notes) ? root.notes : [];
        const next = [];
        let removed = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === noteId) {
                removed = true;
            } else {
                next.push(list[i]);
            }
        }
        if (!removed) {
            return false;
        }
        root.notes = next;
        const mIdx = root.modelIndexOf(noteId);
        if (mIdx >= 0) {
            root.notesModel.remove(mIdx);
        }
        if (root.selectedNoteId === noteId) {
            root.selectedNoteId = next.length > 0 ? next[0].id : "";
        }
        root.dirty = false;
        root.persist();
        return true;
    }

    function flushSave() {
        root.debounceTimer.stop();
        if (root.dirty) {
            root.persist();
        }
    }

    function backupCorruptFile() {
        const stamp = String(Date.now());
        root.corruptBackupProcess.exec(["cp", "--", root.notesPath, root.notesPath + ".corrupt." + stamp]);
    }

    function parseNotesJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            root.notes = [];
            root.notesModel.clear();
            root.selectedNoteId = "";
            root.corrupted = false;
            root.errorMessage = "";
            root.loaded = true;
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.notes)) {
                throw new Error("Invalid notes.json schema");
            }
            if (typeof parsed.schemaVersion === "number" && parsed.schemaVersion !== root.schemaVersion) {
                console.warn("[NotesStore] Unsupported schemaVersion:", parsed.schemaVersion);
            }
            const cleaned = [];
            for (let i = 0; i < parsed.notes.length; i++) {
                const item = root.sanitizeNote(parsed.notes[i], i);
                if (item !== null) {
                    cleaned.push(item);
                }
            }
            root.notes = cleaned;
            root.rebuildModelFromNotes();
            if (cleaned.length > 0) {
                let found = false;
                for (let j = 0; j < cleaned.length; j++) {
                    if (cleaned[j].id === root.selectedNoteId) {
                        found = true;
                        break;
                    }
                }
                if (!found) {
                    root.selectedNoteId = cleaned[0].id;
                }
            } else {
                root.selectedNoteId = "";
            }
            root.corrupted = false;
            root.errorMessage = "";
        } catch (err) {
            console.warn("[NotesStore] Corrupt notes.json detected; preserving backup.");
            root.notes = [];
            root.notesModel.clear();
            root.selectedNoteId = "";
            root.corrupted = true;
            root.errorMessage = "Corrupt notes.json detected (backup saved).";
            root.backupCorruptFile();
        }
        root.loaded = true;
    }

    function persist() {
        const payload = {
            schemaVersion: root.schemaVersion,
            updatedAt: new Date().toISOString(),
            notes: Array.isArray(root.notes) ? root.notes : []
        };
        root.pendingJson = JSON.stringify(payload, null, 2) + "\n";
        root.dirty = false;
        if (root.dirEnsured) {
            root.notesFile.setText(root.pendingJson);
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
        command: ["mkdir", "-p", root.dataDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingJson.length > 0) {
                    root.notesFile.setText(root.pendingJson);
                }
            } else {
                console.warn("[NotesStore] Failed to ensure data directory:", root.dataDir);
            }
        }
    }

    property Process corruptBackupProcess: Process {}

    property FileView notesFile: FileView {
        path: root.notesPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.parseNotesJson(text())
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                root.errorMessage = "Failed to load notes.json (" + FileViewError.toString(error) + ")";
            }
            root.notes = [];
            root.notesModel.clear();
            root.selectedNoteId = "";
            root.loaded = true;
        }
        onSaveFailed: function(error) {
            root.dirEnsured = false;
            root.errorMessage = "Failed to save notes.json (" + FileViewError.toString(error) + ")";
        }
    }
}
