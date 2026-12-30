pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../themes"
import "../services"

// =============================================================================
// 06 • WALLPAPERS — MULTI-MONITOR MANAGER (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e` & `f` Multi-Monitor Wallpaper Manager
// - Uses `awww 0.12.1` as the single wallpaper backend via `scripts/set-wallpaper.sh`
//   with verified `--output <OUTPUT>` (`awww img -o <OUTPUT>`) support.
// - Independent per-monitor assignment (e.g. eDP-1 -> Wallpaper A, DP-1 -> Wallpaper B)
//   persisted in XDG_STATE_HOME/arch-dotfiles/selected-wallpaper.json.
Item {
    id: root

    signal requestClose()

    readonly property string listScriptPath: Quickshell.shellDir + "/../scripts/list-wallpapers.py"

    property string wallpaperDir: ""
    property bool dirExists: false
    property bool phase6ScriptReady: false
    property string phase6ScriptPath: ""
    property string detectedBackend: "awww"
    property string selectedPath: ""
    property string stagedPath: ""
    property var monitorAssignments: ({}) // monitorName -> imagePath
    property string selectedMonitor: {
        const screens = Quickshell.screens;
        return (screens && screens.length > 0 && screens[0].name) ? screens[0].name : "all";
    }
    property var wallpapers: []
    property bool loading: true
    property string statusMessage: ""

    function basenameOf(pathStr) {
        if (!pathStr || typeof pathStr !== "string") return "Unassigned";
        const idx = pathStr.lastIndexOf("/");
        return idx >= 0 ? pathStr.slice(idx + 1) : pathStr;
    }

    function assignedPathFor(monitorName) {
        if (root.monitorAssignments && typeof root.monitorAssignments[monitorName] === "string"
            && root.monitorAssignments[monitorName].length > 0) {
            return root.monitorAssignments[monitorName];
        }
        return root.selectedPath;
    }

    function monitorsUsing(pathStr) {
        const screens = Quickshell.screens || [];
        const names = [];
        for (let i = 0; i < screens.length; i++) {
            const nm = screens[i].name;
            if (root.assignedPathFor(nm) === pathStr) {
                names.push(nm);
            }
        }
        return names.join(" + ");
    }

    function refreshList() {
        root.loading = true;
        root.statusMessage = "";
        scanProcess.exec(SettingsStore.helperCommand(
            "list-wallpapers",
            root.listScriptPath,
            ["--repo-root", SettingsStore.repoRoot]
        ));
    }

    function applyToSelectedMonitor(pathStr) {
        const targetPath = pathStr || root.stagedPath;
        if (!targetPath || targetPath.length === 0) return;

        root.stagedPath = targetPath;
        if (!root.phase6ScriptReady || root.phase6ScriptPath.length === 0) {
            root.statusMessage = "scripts/set-wallpaper.sh not ready (backend: " + root.detectedBackend + ")";
            return;
        }
        // Delegate to persistent Theme singleton so closing Island never aborts set-wallpaper.sh
        Theme.applyWallpaper(root.phase6ScriptPath, targetPath, root.selectedMonitor);
    }

    Component.onCompleted: root.refreshList()
    Component.onDestruction: {
        if (scanProcess.running) {
            scanProcess.running = false;
        }
    }

    Connections {
        target: Theme
        function onWallpaperApplied(outputName, imagePath) {
            const next = Object.assign({}, root.monitorAssignments);
            if (outputName === "all") {
                const screens = Quickshell.screens || [];
                for (let i = 0; i < screens.length; i++) {
                    next[screens[i].name] = imagePath;
                }
                root.selectedPath = imagePath;
            } else if (outputName && outputName.length > 0) {
                next[outputName] = imagePath;
            }
            root.monitorAssignments = next;
        }
    }

    Process {
        id: scanProcess
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                if (!text || text.trim().length === 0) {
                    root.wallpapers = [];
                    return;
                }
                try {
                    const parsed = JSON.parse(text.trim());
                    root.wallpaperDir = parsed.directory || "";
                    root.dirExists = parsed.exists === true;
                    root.phase6ScriptReady = parsed.phase6ScriptReady === true;
                    root.phase6ScriptPath = parsed.phase6ScriptPath || "";
                    root.detectedBackend = parsed.detectedBackend || "none";
                    root.selectedPath = parsed.selectedPath || "";
                    root.monitorAssignments = (parsed.monitorAssignments && typeof parsed.monitorAssignments === "object")
                        ? parsed.monitorAssignments
                        : ({});
                    root.wallpapers = Array.isArray(parsed.wallpapers) ? parsed.wallpapers : [];
                    if (root.stagedPath.length === 0) {
                        root.stagedPath = root.assignedPathFor(root.selectedMonitor);
                    }
                } catch (err) {
                    root.statusMessage = "Failed to scan wallpaper directory.";
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Multi-Monitor Selector + Live Per-Monitor Preview Strip ---
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 112
            radius: RetroTokens.radiusMd
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outline

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: RetroTokens.spaceMd

                // Left: Monitor Selector Buttons (connected outputs + All)
                ColumnLayout {
                    Layout.preferredWidth: 320
                    Layout.fillHeight: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "CONNECTED DISPLAYS (" + root.detectedBackend + ")"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: 10
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        RetroButton {
                            text: "↻"
                            variant: "secondary"
                            controlHeight: 24
                            horizontalPadding: RetroTokens.spaceXs
                            fontSize: RetroTokens.textLabelSm
                            monoFont: true
                            onClicked: root.refreshList()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 5

                        Repeater {
                            model: Quickshell.screens

                            delegate: Rectangle {
                                id: monBtn
                                required property var modelData
                                readonly property bool selected: root.selectedMonitor === modelData.name

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: RetroTokens.radiusSm
                                color: monBtn.selected ? RetroTokens.mustard : (monMouse.containsMouse ? RetroTokens.stickyCream : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (monBtn.selected || monMouse.containsMouse) ? RetroTokens.primary : RetroTokens.outline
                                scale: monMouse.pressed ? 0.97 : 1.0

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 1

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: monBtn.modelData.name
                                            color: monBtn.selected ? RetroTokens.primary : RetroTokens.textPrimary
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 11
                                            font.bold: true
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: (monBtn.modelData.name || "").indexOf("eDP") === 0 ? "󰌢" : "󰍹"
                                            color: monBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 12
                                        }
                                    }

                                    Text {
                                        text: monBtn.modelData.width + "×" + monBtn.modelData.height
                                        color: monBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 9
                                    }
                                }

                                MouseArea {
                                    id: monMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.selectedMonitor = monBtn.modelData.name;
                                        root.stagedPath = root.assignedPathFor(monBtn.modelData.name);
                                    }
                                }
                            }
                        }

                        // All monitors option
                        Rectangle {
                            id: allMonBtn
                            readonly property bool selected: root.selectedMonitor === "all"
                            Layout.preferredWidth: 56
                            Layout.fillHeight: true
                            radius: RetroTokens.radiusSm
                            color: allMonBtn.selected ? RetroTokens.mustard : (allMonMouse.containsMouse ? RetroTokens.stickyCream : RetroTokens.surfaceContainer)
                            border.width: RetroTokens.borderHairline
                            border.color: (allMonBtn.selected || allMonMouse.containsMouse) ? RetroTokens.primary : RetroTokens.outline
                            scale: allMonMouse.pressed ? 0.97 : 1.0

                            Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                            Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 1
                                Text { Layout.alignment: Qt.AlignHCenter; text: "All"; color: allMonBtn.selected ? RetroTokens.primary : RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 11; font.bold: true }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Sync"; color: allMonBtn.selected ? RetroTokens.primary : RetroTokens.textMuted; font.family: RetroTokens.fontMono; font.pixelSize: 9 }
                            }

                            MouseArea {
                                id: allMonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectedMonitor = "all"
                            }
                        }
                    }
                }

                // Right: Per-Monitor Live Assigned Wallpaper Previews
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    Repeater {
                        model: Quickshell.screens

                        delegate: ColumnLayout {
                            id: prevCol
                            required property var modelData
                            readonly property string curWp: root.assignedPathFor(modelData.name)
                            readonly property bool isTarget: root.selectedMonitor === modelData.name || root.selectedMonitor === "all"

                            spacing: 3

                            Rectangle {
                                Layout.preferredWidth: 126
                                Layout.preferredHeight: 72
                                radius: RetroTokens.radiusSm
                                color: RetroTokens.surfaceDim
                                border.width: prevCol.isTarget ? 2 : 1
                                border.color: prevCol.isTarget ? RetroTokens.primary : RetroTokens.outline
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    source: prevCol.curWp.length > 0 ? ("file://" + prevCol.curWp) : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    sourceSize.width: 160
                                    sourceSize.height: 90
                                    visible: prevCol.curWp.length > 0 && status === Image.Ready
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 4
                                    implicitWidth: prevTagTxt.implicitWidth + 8
                                    implicitHeight: 16
                                    radius: 3
                                    color: RetroTokens.primary

                                    Text {
                                        id: prevTagTxt
                                        anchors.centerIn: parent
                                        text: prevCol.modelData.name
                                        color: RetroTokens.textOnPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                Layout.preferredWidth: 126
                                horizontalAlignment: Text.AlignHCenter
                                text: root.basenameOf(prevCol.curWp)
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        // --- Wallpaper Gallery Grid (Virtualized, cacheBuffer: 0) ---
        Item {
            visible: root.loading || root.wallpapers.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                text: root.loading
                    ? "Scanning wallpapers..."
                    : ("No wallpapers found in " + root.wallpaperDir)
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
            }
        }

        GridView {
            id: wpGrid
            visible: !root.loading && root.wallpapers.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            cellWidth: Math.max(168, Math.floor(width / 4))
            cellHeight: 112
            cacheBuffer: 0
            clip: true
            model: root.wallpapers

            delegate: Item {
                id: wpTile
                required property var modelData
                readonly property bool isStaged: root.stagedPath === modelData.path
                readonly property string assignedBadge: root.monitorsUsing(modelData.path)

                width: wpGrid.cellWidth
                height: wpGrid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: RetroTokens.radiusSm
                    color: wpTile.isStaged ? RetroTokens.stickyCream : RetroTokens.surfaceBright
                    border.width: wpTile.isStaged ? RetroTokens.borderCard : RetroTokens.borderHairline
                    border.color: wpTile.isStaged ? RetroTokens.primary : RetroTokens.outline
                    clip: true

                    Image {
                        anchors.fill: parent
                        anchors.margins: 4
                        anchors.bottomMargin: 24
                        source: "file://" + wpTile.modelData.path
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 192
                        sourceSize.height: 108
                    }

                    // Subtle badge identifying bundled Cozy Retro Planner wallpapers
                    Rectangle {
                        visible: wpTile.modelData.source === "bundled"
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: 8
                        implicitWidth: bundledBadgeTxt.implicitWidth + 8
                        implicitHeight: 15
                        radius: 3
                        color: RetroTokens.stickyCream
                        border.width: 1
                        border.color: RetroTokens.primary

                        Text {
                            id: bundledBadgeTxt
                            anchors.centerIn: parent
                            text: "Cozy Retro"
                            color: RetroTokens.primary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 8
                            font.bold: true
                        }
                    }

                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        height: 22
                        spacing: 4

                        Text {
                            text: wpTile.modelData.name
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: 10
                            font.bold: wpTile.isStaged
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: wpTile.assignedBadge.length > 0
                            implicitWidth: asgTxt.implicitWidth + 8
                            implicitHeight: 16
                            radius: 3
                            color: RetroTokens.mustard
                            border.width: 1
                            border.color: RetroTokens.primary

                            Text {
                                id: asgTxt
                                anchors.centerIn: parent
                                text: wpTile.assignedBadge
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stagedPath = wpTile.modelData.path
                        onDoubleClicked: root.applyToSelectedMonitor(wpTile.modelData.path)
                    }
                }
            }
        }

        // --- Bottom Apply Action Bar + Status ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                readonly property string shownStatus: Theme.wallpaperApplyStatus.length > 0
                    ? Theme.wallpaperApplyStatus
                    : (root.statusMessage.length > 0 ? root.statusMessage : (root.wallpaperDir + " • click to select, double-click or Apply"))
                text: shownStatus
                color: Theme.wallpaperApplyError.length > 0 ? RetroTokens.error : RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }

            Rectangle {
                id: applyWpBtn
                readonly property bool enabledAction: root.stagedPath.length > 0 && !Theme.applyingWallpaper
                readonly property bool hovered: applyWpMouse.containsMouse

                implicitWidth: applyWpTxt.implicitWidth + 20
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: applyWpBtn.enabledAction
                    ? (applyWpBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard)
                    : RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary
                opacity: applyWpBtn.enabledAction ? 1.0 : 0.45

                Text {
                    id: applyWpTxt
                    anchors.centerIn: parent
                    text: Theme.applyingWallpaper
                        ? "Applying..."
                        : (root.selectedMonitor === "all"
                            ? "Apply to All Monitors"
                            : ("Apply to " + root.selectedMonitor))
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelSm
                    font.bold: true
                }

                MouseArea {
                    id: applyWpMouse
                    anchors.fill: parent
                    enabled: applyWpBtn.enabledAction
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyToSelectedMonitor(root.stagedPath)
                }
            }
        }
    }
}
