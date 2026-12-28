pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../themes"
import "../services"

// =============================================================================
// 02 • SEARCH & APPLICATION LAUNCHER (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e` & `f` App Launcher
// - Resolves real `.desktop` icons natively via `Quickshell.iconPath(icon, true)`,
//   using a warm fallback glyph ONLY when no real icon exists.
// - Full keyboard navigation (Up/Down/Left/Right, Enter to launch, Escape to close).
// - Lightweight recent/frequent launch ranking persisted locally (zero daemon).
// - Preserves on-demand user file search (`scripts/search-files.py`) & Shelf pinning.
FocusScope {
    id: root

    signal requestClose()

    readonly property string searchScriptPath: Quickshell.shellDir + "/../scripts/search-files.py"
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string stateDir: root.stateHome + "/arch-dotfiles"
    readonly property string historyPath: root.stateDir + "/launcher-history.json"

    property string queryText: ""
    property string mode: "all" // "all" | "apps" | "files"
    property var appResults: []
    property var fileResults: []
    property var launchStats: ({}) // map: appId -> { count, lastUsed }
    property int selectedIndex: 0
    property bool focusOnFiles: false
    property bool searchingFiles: false
    property string errorMessage: ""
    property bool dirEnsured: false
    property string pendingHistoryJson: ""

    function resolveAppIconSource(iconName) {
        if (!iconName || typeof iconName !== "string" || iconName.trim().length === 0) {
            return "";
        }
        const trimmed = iconName.trim();
        if (trimmed.indexOf("/") === 0) {
            return "file://" + trimmed;
        }
        const resolved = Quickshell.iconPath(trimmed, true);
        return resolved ? resolved : "";
    }

    function recordLaunch(appId) {
        if (!appId || typeof appId !== "string") return;
        const next = Object.assign({}, root.launchStats);
        const prev = next[appId] || { count: 0, lastUsed: 0 };
        next[appId] = {
            count: (Number(prev.count) || 0) + 1,
            lastUsed: Date.now()
        };
        root.launchStats = next;
        root.pendingHistoryJson = JSON.stringify({ schemaVersion: 1, apps: next }, null, 2) + "\n";
        if (root.dirEnsured) {
            historyFile.setText(root.pendingHistoryJson);
        } else if (!historyDirCreator.running) {
            historyDirCreator.running = true;
        }
    }

    function filterApps(rawQuery) {
        const q = rawQuery.trim().toLowerCase();
        const entries = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        const matched = [];
        for (let i = 0; i < entries.length; i++) {
            const app = entries[i];
            if (!app || app.noDisplay) {
                continue;
            }
            const name = (app.name || "").toLowerCase();
            const generic = (app.genericName || "").toLowerCase();
            const comment = (app.comment || "").toLowerCase();
            const idStr = (app.id || "").toLowerCase();
            if (q.length === 0 || name.indexOf(q) !== -1 || generic.indexOf(q) !== -1
                || comment.indexOf(q) !== -1 || idStr.indexOf(q) !== -1) {
                let score = 1;
                if (q.length > 0 && name.indexOf(q) === 0) {
                    score = 4;
                } else if (q.length > 0 && name.indexOf(q) !== -1) {
                    score = 3;
                } else if (q.length > 0) {
                    score = 2;
                }
                const st = root.launchStats[app.id];
                const freq = st ? (Number(st.count) || 0) : 0;
                const rec = st ? (Number(st.lastUsed) || 0) : 0;
                matched.push({
                    entry: app,
                    id: app.id || "",
                    name: app.name || app.id,
                    detail: app.genericName || app.comment || app.id,
                    iconSource: root.resolveAppIconSource(app.icon),
                    score: score,
                    freq: freq,
                    rec: rec
                });
            }
        }
        matched.sort(function(a, b) {
            if (b.score !== a.score) return b.score - a.score;
            if (b.freq !== a.freq) return b.freq - a.freq;
            if (b.rec !== a.rec) return b.rec - a.rec;
            return a.name.localeCompare(b.name);
        });
        root.appResults = matched.slice(0, 24);
        root.selectedIndex = 0;
        root.focusOnFiles = (root.mode === "files");
    }

    function cancelFileSearch() {
        debounceTimer.stop();
        if (fileSearchProcess.running) {
            fileSearchProcess.running = false;
        }
        root.searchingFiles = false;
    }

    function triggerSearch() {
        root.errorMessage = "";
        if (root.mode !== "files") {
            root.filterApps(root.queryText);
        } else {
            root.appResults = [];
            root.selectedIndex = 0;
            root.focusOnFiles = true;
        }
        root.cancelFileSearch();

        const clean = root.queryText.trim();
        if (root.mode === "apps" || clean.length < 2) {
            root.fileResults = [];
            return;
        }
        debounceTimer.restart();
    }

    function runFileSearchNow() {
        const clean = root.queryText.trim();
        if (clean.length < 2 || root.mode === "apps") {
            root.fileResults = [];
            return;
        }
        root.searchingFiles = true;
        fileSearchProcess.exec(SettingsStore.helperCommand(
            "search-files",
            root.searchScriptPath,
            [clean, "--limit", "15"]
        ));
    }

    function moveSelection(delta) {
        const listLen = root.focusOnFiles ? root.fileResults.length : root.appResults.length;
        if (listLen <= 0) return;
        const next = Math.max(0, Math.min(listLen - 1, root.selectedIndex + delta));
        root.selectedIndex = next;
        if (root.focusOnFiles) {
            fileList.positionViewAtIndex(next, ListView.Contain);
        } else {
            appGrid.positionViewAtIndex(next, GridView.Contain);
        }
    }

    function activateSelected() {
        if (!root.focusOnFiles && root.appResults.length > 0) {
            const idx = Math.max(0, Math.min(root.appResults.length - 1, root.selectedIndex));
            root.launchApp(root.appResults[idx].entry, root.appResults[idx].id);
        } else if (root.fileResults.length > 0) {
            const idx = Math.max(0, Math.min(root.fileResults.length - 1, root.selectedIndex));
            root.openFile(root.fileResults[idx].path);
        }
    }

    function launchApp(appEntry, appId) {
        if (!appEntry) return;
        root.recordLaunch(appId || appEntry.id);
        appEntry.execute();
        root.requestClose();
    }

    function openFile(pathStr) {
        if (!pathStr || pathStr.length === 0) return;
        openFileProcess.exec(["xdg-open", pathStr]);
        root.requestClose();
    }

    Component.onCompleted: {
        root.filterApps("");
        Qt.callLater(function() {
            searchInput.forceActiveFocus();
        });
    }

    Component.onDestruction: {
        searchInput.focus = false;
        root.cancelFileSearch();
    }

    Timer {
        id: debounceTimer
        interval: 250
        repeat: false
        running: false
        onTriggered: root.runFileSearchNow()
    }

    Process {
        id: historyDirCreator
        command: ["mkdir", "-p", root.stateDir]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.dirEnsured = true;
                if (root.pendingHistoryJson.length > 0) {
                    historyFile.setText(root.pendingHistoryJson);
                }
            }
        }
    }

    FileView {
        id: historyFile
        path: root.historyPath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (parsed && typeof parsed === "object" && parsed.apps && typeof parsed.apps === "object") {
                    root.launchStats = parsed.apps;
                    root.filterApps(root.queryText);
                }
            } catch (err) {
                // Ignore corrupt launcher stats silently
            }
        }
    }

    Process {
        id: fileSearchProcess
        stdout: StdioCollector {
            onStreamFinished: {
                root.searchingFiles = false;
                if (!text || text.trim().length === 0) {
                    root.fileResults = [];
                    return;
                }
                try {
                    const parsed = JSON.parse(text.trim());
                    root.fileResults = Array.isArray(parsed.results) ? parsed.results : [];
                    if (root.appResults.length === 0 && root.fileResults.length > 0) {
                        root.focusOnFiles = true;
                        root.selectedIndex = 0;
                    }
                } catch (err) {
                    root.fileResults = [];
                    root.errorMessage = "Failed to parse file search output.";
                }
            }
        }
        onExited: function(exitCode) {
            root.searchingFiles = false;
            if (exitCode !== 0 && root.queryText.trim().length >= 2) {
                root.errorMessage = "File search exited with code " + exitCode;
            }
        }
    }

    Process { id: openFileProcess }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Cozy Retro Search Bar + Filter Modes ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: RetroTokens.radiusDefault
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderCard
                border.color: searchInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: "󰍉"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 15
                    }

                    TextInput {
                        id: searchInput
                        focus: true
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: RetroTokens.textPrimary
                        selectionColor: RetroTokens.stickyYellow
                        selectedTextColor: RetroTokens.primary
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textTitleMd
                        clip: true

                        onTextChanged: {
                            root.queryText = text;
                            root.triggerSearch();
                        }

                        Keys.onEscapePressed: root.requestClose()
                        Keys.onReturnPressed: root.activateSelected()
                        Keys.onEnterPressed: root.activateSelected()
                        Keys.onDownPressed: {
                            if (root.focusOnFiles) {
                                root.moveSelection(1);
                            } else {
                                root.moveSelection(root.mode === "apps" ? 2 : 1);
                            }
                        }
                        Keys.onUpPressed: {
                            if (root.focusOnFiles) {
                                root.moveSelection(-1);
                            } else {
                                root.moveSelection(root.mode === "apps" ? -2 : -1);
                            }
                        }
                        Keys.onRightPressed: function(event) {
                            if (searchInput.cursorPosition === searchInput.text.length) {
                                if (!root.focusOnFiles && root.mode === "apps") {
                                    root.moveSelection(1);
                                    event.accepted = true;
                                } else if (!root.focusOnFiles && root.fileResults.length > 0) {
                                    root.focusOnFiles = true;
                                    root.selectedIndex = 0;
                                    event.accepted = true;
                                }
                            }
                        }
                        Keys.onLeftPressed: function(event) {
                            if (searchInput.cursorPosition === 0) {
                                if (root.focusOnFiles && root.appResults.length > 0) {
                                    root.focusOnFiles = false;
                                    root.selectedIndex = 0;
                                    event.accepted = true;
                                } else if (!root.focusOnFiles && root.mode === "apps") {
                                    root.moveSelection(-1);
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Search applications (.desktop) or files..."
                            color: RetroTokens.textMuted
                            font: searchInput.font
                            visible: searchInput.text.length === 0
                        }
                    }

                    // Key hint badge
                    Rectangle {
                        implicitWidth: hintTxt.implicitWidth + 10
                        implicitHeight: 20
                        radius: 4
                        color: RetroTokens.surfaceContainer
                        border.width: 1
                        border.color: RetroTokens.outlineVariant

                        Text {
                            id: hintTxt
                            anchors.centerIn: parent
                            text: "↑↓ • ↵"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                        }
                    }
                }
            }

            Repeater {
                model: [
                    { id: "all",   label: "All" },
                    { id: "apps",  label: "Apps" },
                    { id: "files", label: "Files" }
                ]

                delegate: Rectangle {
                    id: modeTab
                    required property var modelData
                    readonly property bool selected: root.mode === modelData.id

                    implicitWidth: modeLabel.implicitWidth + 14
                    implicitHeight: 36
                    radius: RetroTokens.radiusSm
                    color: modeTab.selected ? RetroTokens.mustard : RetroTokens.surfaceBright
                    border.width: RetroTokens.borderHairline
                    border.color: modeTab.selected ? RetroTokens.primary : RetroTokens.outline

                    Text {
                        id: modeLabel
                        anchors.centerIn: parent
                        text: modeTab.modelData.label
                        color: modeTab.selected ? RetroTokens.primary : RetroTokens.textMuted
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: RetroTokens.textLabelSm
                        font.bold: modeTab.selected
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.mode = modeTab.modelData.id;
                            root.triggerSearch();
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        Text {
            visible: root.errorMessage.length > 0 || root.searchingFiles
            text: root.errorMessage.length > 0 ? root.errorMessage : "Searching user files..."
            color: root.errorMessage.length > 0 ? RetroTokens.error : RetroTokens.secondary
            font.family: RetroTokens.fontMono
            font.pixelSize: 10
        }

        // --- Results Area ---
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceMd

            // Applications Launcher Grid/List
            ColumnLayout {
                visible: root.mode !== "files"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: root.mode === "apps" ? 10 : 6
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: root.queryText.trim().length === 0
                            ? ("FREQUENT & APPS (" + root.appResults.length + ")")
                            : ("APPLICATIONS (" + root.appResults.length + ")")
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        Layout.fillWidth: true
                    }
                }

                Item {
                    visible: root.appResults.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        text: "No matching applications"
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textBodySm
                    }
                }

                GridView {
                    id: appGrid
                    visible: root.appResults.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    readonly property int cols: root.mode === "apps" ? 2 : 1
                    cellWidth: Math.floor(width / cols)
                    cellHeight: 54
                    clip: true
                    model: root.appResults

                    delegate: Item {
                        id: appCell
                        required property var modelData
                        required property int index
                        readonly property bool selected: !root.focusOnFiles && root.selectedIndex === index
                        readonly property bool hovered: appMouse.containsMouse

                        width: appGrid.cellWidth
                        height: appGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: RetroTokens.radiusSm
                            color: appCell.selected
                                ? RetroTokens.stickyYellow
                                : (appCell.hovered ? RetroTokens.stickyCream : RetroTokens.surfaceBright)
                            border.width: appCell.selected ? RetroTokens.borderCard : RetroTokens.borderHairline
                            border.color: appCell.selected ? RetroTokens.primary : RetroTokens.outline

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                // Native `.desktop` icon (fallback glyph ONLY when icon unavailable)
                                Rectangle {
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    radius: RetroTokens.radiusSm
                                    color: appCell.selected ? RetroTokens.primary : RetroTokens.surfaceContainer
                                    border.width: RetroTokens.borderHairline
                                    border.color: RetroTokens.primary

                                    Image {
                                        id: appIconImg
                                        anchors.centerIn: parent
                                        width: 24
                                        height: 24
                                        source: appCell.modelData.iconSource
                                        sourceSize.width: 32
                                        sourceSize.height: 32
                                        asynchronous: true
                                        visible: appCell.modelData.iconSource.length > 0 && status === Image.Ready
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !appIconImg.visible
                                        text: appCell.modelData.name.length > 0 ? appCell.modelData.name.charAt(0).toUpperCase() : "󰣆"
                                        color: appCell.selected ? RetroTokens.stickyYellow : RetroTokens.primary
                                        font.family: RetroTokens.fontHeadline
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: appCell.modelData.name
                                        color: RetroTokens.textPrimary
                                        font.family: RetroTokens.fontTitle
                                        font.pixelSize: RetroTokens.textTitleSm
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: appCell.modelData.detail
                                        color: RetroTokens.textMuted
                                        font.family: RetroTokens.fontBody
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                // Enter badge on active selection (exact Stitch launcher motif)
                                Rectangle {
                                    visible: appCell.selected
                                    implicitWidth: 22
                                    implicitHeight: 20
                                    radius: 4
                                    color: RetroTokens.primary

                                    Text {
                                        anchors.centerIn: parent
                                        text: "↵"
                                        color: RetroTokens.textOnPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                            }

                            MouseArea {
                                id: appMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    root.focusOnFiles = false;
                                    root.selectedIndex = appCell.index;
                                }
                                onClicked: root.launchApp(appCell.modelData.entry, appCell.modelData.id)
                            }
                        }
                    }
                }
            }

            // Files Column
            ColumnLayout {
                visible: root.mode !== "apps"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: root.mode === "files" ? 10 : 4
                spacing: 4

                Text {
                    text: "USER FILES (" + root.fileResults.length + ")"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }

                Item {
                    visible: root.fileResults.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 14
                        text: root.queryText.trim().length < 2
                            ? "Type 2+ characters to search Documents, Downloads, Projects, Desktop, Pictures"
                            : (root.searchingFiles ? "Searching..." : "No matching files")
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textBodySm
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }
                }

                ListView {
                    id: fileList
                    visible: root.fileResults.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4
                    clip: true
                    model: root.fileResults

                    delegate: Rectangle {
                        id: fileRow
                        required property var modelData
                        required property int index
                        readonly property bool selected: root.focusOnFiles && root.selectedIndex === index

                        width: fileList.width
                        implicitHeight: 42
                        radius: RetroTokens.radiusSm
                        color: fileRow.selected ? RetroTokens.stickyYellow : RetroTokens.stickyCream
                        border.width: fileRow.selected ? RetroTokens.borderCard : RetroTokens.borderHairline
                        border.color: fileRow.selected ? RetroTokens.primary : RetroTokens.outline

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                text: fileRow.modelData.kind === "dir" ? "󰉋" : "󰈙"
                                color: fileRow.modelData.kind === "dir" ? RetroTokens.secondary : RetroTokens.caramel
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 15
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: fileRow.modelData.name
                                    color: RetroTokens.textPrimary
                                    font.family: RetroTokens.fontTitle
                                    font.pixelSize: RetroTokens.textBodySm
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: fileRow.modelData.relPath
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                implicitWidth: pinFileTxt.implicitWidth + 10
                                implicitHeight: 22
                                radius: 4
                                color: RetroTokens.mustard
                                border.width: 1
                                border.color: RetroTokens.primary

                                Text {
                                    id: pinFileTxt
                                    anchors.centerIn: parent
                                    text: "Pin"
                                    color: RetroTokens.primary
                                    font.family: RetroTokens.fontLabel
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: FileShelfStore.addPath(fileRow.modelData.path, fileRow.modelData.name)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openFile(fileRow.modelData.path)
                        }
                    }
                }
            }
        }
    }
}
