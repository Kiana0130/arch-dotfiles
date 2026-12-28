pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../themes"
import "../services"

// =============================================================================
// 04 • TASK MANAGER — VISUAL SYSTEM MONITOR (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e` & `f` Task Manager
// - On-demand direct `/proc` delta stream (`scripts/proc-snapshot.py`, 2s cadence)
//   active ONLY while this lazy tab is open (exits immediately when closed).
// - Real CPU & RAM history area charts (last 20 actual samples — zero dummy data).
// - Real per-process CPU sparklines, CPU/RAM sorting, live filter, refresh pulse,
//   and PID+starttime verified kill with explicit SIGKILL confirmation.
Item {
    id: root

    signal requestClose()

    readonly property string snapshotScriptPath: Quickshell.shellDir + "/../scripts/proc-snapshot.py"
    readonly property string killScriptPath: Quickshell.shellDir + "/../scripts/proc-kill.py"

    property real systemCpuPercent: 0.0
    property real memUsedMb: 0.0
    property real memTotalMb: 0.0
    property real memPercent: 0.0
    property int processCount: 0
    property var rawProcesses: []
    property var filteredProcesses: []
    property var cpuHistory: []
    property var ramHistory: []
    property var procHistoryMap: ({}) // pid -> array of recent cpuPercent readings
    property int sampleCount: 0
    property bool loading: true

    property string sortBy: "cpu" // "cpu" | "ram"
    property string filterText: ""
    property string statusMessage: ""
    property bool statusIsError: false

    // Confirmation state for SIGKILL (never sends SIGKILL without explicit user confirmation)
    property int confirmKillPid: -1
    property string confirmKillStartTime: ""
    property string confirmKillName: ""

    function rebuildFilteredList() {
        const src = Array.isArray(root.rawProcesses) ? root.rawProcesses : [];
        const q = root.filterText.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const p = src[i];
            if (!p) continue;
            if (q.length === 0
                || (p.name || "").toLowerCase().indexOf(q) !== -1
                || String(p.pid).indexOf(q) !== -1) {
                const hist = root.procHistoryMap[String(p.pid)] || [p.cpuPercent];
                out.push({
                    pid: p.pid,
                    name: p.name,
                    startTime: p.startTime,
                    cpuPercent: p.cpuPercent,
                    rssMb: p.rssMb,
                    protected: p.protected === true,
                    sparkline: hist
                });
            }
        }
        out.sort(function(a, b) {
            if (root.sortBy === "ram") {
                if (b.rssMb !== a.rssMb) return b.rssMb - a.rssMb;
                return b.cpuPercent - a.cpuPercent;
            }
            if (b.cpuPercent !== a.cpuPercent) return b.cpuPercent - a.cpuPercent;
            return b.rssMb - a.rssMb;
        });
        root.filteredProcesses = out.slice(0, 30);
    }

    function applySnapshotLine(line) {
        if (!line || line.trim().length === 0) return;
        try {
            const parsed = JSON.parse(line.trim());
            const cpu = Number(parsed.systemCpuPercent) || 0.0;
            const memPct = Number(parsed.memPercent) || 0.0;
            root.systemCpuPercent = cpu;
            root.memUsedMb = Number(parsed.memUsedMb) || 0.0;
            root.memTotalMb = Number(parsed.memTotalMb) || 0.0;
            root.memPercent = memPct;
            root.processCount = Number(parsed.processCount) || 0;
            root.rawProcesses = Array.isArray(parsed.processes) ? parsed.processes : [];
            root.sampleCount += 1;
            root.loading = false;

            // Append actual CPU & RAM readings (max 20 samples)
            const nextCpu = root.cpuHistory.concat([cpu]);
            root.cpuHistory = nextCpu.length > 20 ? nextCpu.slice(nextCpu.length - 20) : nextCpu;
            const nextRam = root.ramHistory.concat([memPct]);
            root.ramHistory = nextRam.length > 20 ? nextRam.slice(nextRam.length - 20) : nextRam;

            // Update per-process CPU sparkline map (prune exited PIDs to prevent leaks)
            const nextMap = {};
            for (let i = 0; i < root.rawProcesses.length; i++) {
                const pr = root.rawProcesses[i];
                const key = String(pr.pid);
                const prevArr = Array.isArray(root.procHistoryMap[key]) ? root.procHistoryMap[key] : [];
                const merged = prevArr.concat([Number(pr.cpuPercent) || 0.0]);
                nextMap[key] = merged.length > 10 ? merged.slice(merged.length - 10) : merged;
            }
            root.procHistoryMap = nextMap;

            root.rebuildFilteredList();
            cpuGraph.requestPaint();
            ramGraph.requestPaint();
        } catch (err) {
            root.statusIsError = true;
            root.statusMessage = "Failed to parse /proc snapshot.";
        }
    }

    function sendSignal(pid, startTime, sigName) {
        root.confirmKillPid = -1;
        root.confirmKillStartTime = "";
        root.confirmKillName = "";
        killProcess.exec(SettingsStore.helperCommand(
            "proc-kill",
            root.killScriptPath,
            ["--pid", String(pid), "--starttime", String(startTime), "--signal", sigName]
        ));
    }

    Component.onDestruction: {
        if (procStream.running) {
            procStream.running = false;
        }
        root.rawProcesses = [];
        root.filteredProcesses = [];
        root.procHistoryMap = ({});
    }

    // Direct /proc delta stream starts ONLY while this tab is mounted (2.0s interval)
    Process {
        id: procStream
        command: SettingsStore.helperCommand(
            "proc-snapshot",
            root.snapshotScriptPath,
            ["--stream", "--interval", "2.0", "--limit", "40"]
        )
        running: true
        stdout: SplitParser {
            onRead: function(data) {
                root.applySnapshotLine(data);
            }
        }
    }

    Process {
        id: killProcess
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text || text.trim().length === 0) return;
                try {
                    const parsed = JSON.parse(text.trim());
                    root.statusIsError = parsed.ok !== true;
                    root.statusMessage = parsed.message || "";
                } catch (err) {
                    root.statusIsError = true;
                    root.statusMessage = "Unexpected response from proc-kill.";
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Top 2-Column Visual History Charts (CPU & RAM) ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            // CPU History Area Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 92
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "CPU UTILIZATION"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.systemCpuPercent.toFixed(1) + "%"
                            color: root.systemCpuPercent >= 80 ? RetroTokens.error : RetroTokens.primary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: RetroTokens.textHeadlineSm
                            font.bold: true
                        }
                    }

                    Canvas {
                        id: cpuGraph
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        antialiasing: true

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const pts = root.cpuHistory;
                            if (!pts || pts.length === 0) return;
                            const w = width;
                            const h = height;
                            const maxPts = 20;
                            const stepX = w / Math.max(1, maxPts - 1);
                            const startX = w - (pts.length - 1) * stepX;

                            ctx.beginPath();
                            for (let i = 0; i < pts.length; i++) {
                                const x = (pts.length === 1) ? w : (startX + i * stepX);
                                const y = h - (Math.max(0, Math.min(100, pts[i])) / 100.0) * (h - 6) - 3;
                                if (i === 0) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                            }
                            ctx.lineWidth = 2.0;
                            ctx.strokeStyle = RetroTokens.primaryContainer;
                            ctx.stroke();

                            // Area fill under polyline
                            if (pts.length > 1) {
                                ctx.lineTo(w, h);
                                ctx.lineTo(startX, h);
                                ctx.closePath();
                                ctx.fillStyle = Qt.rgba(0.886, 0.682, 0.275, 0.30);
                                ctx.fill();
                            }
                        }
                    }
                }
            }

            // RAM History Area Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 92
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "MEMORY USAGE"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: 11
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Text {
                            text: (root.memUsedMb / 1024.0).toFixed(1) + " / " + (root.memTotalMb / 1024.0).toFixed(1) + " GiB (" + root.memPercent.toFixed(0) + "%)"
                            color: RetroTokens.olive
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Canvas {
                        id: ramGraph
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        antialiasing: true

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const pts = root.ramHistory;
                            if (!pts || pts.length === 0) return;
                            const w = width;
                            const h = height;
                            const maxPts = 20;
                            const stepX = w / Math.max(1, maxPts - 1);
                            const startX = w - (pts.length - 1) * stepX;

                            ctx.beginPath();
                            for (let i = 0; i < pts.length; i++) {
                                const x = (pts.length === 1) ? w : (startX + i * stepX);
                                const y = h - (Math.max(0, Math.min(100, pts[i])) / 100.0) * (h - 6) - 3;
                                if (i === 0) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                            }
                            ctx.lineWidth = 2.0;
                            ctx.strokeStyle = RetroTokens.olive;
                            ctx.stroke();

                            if (pts.length > 1) {
                                ctx.lineTo(w, h);
                                ctx.lineTo(startX, h);
                                ctx.closePath();
                                ctx.fillStyle = Qt.rgba(0.361, 0.420, 0.235, 0.24);
                                ctx.fill();
                            }
                        }
                    }
                }
            }
        }

        // --- Search / Sort / Live Refresh Indicator Row ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: filterInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    color: RetroTokens.textPrimary
                    selectionColor: RetroTokens.stickyYellow
                    selectedTextColor: RetroTokens.primary
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    clip: true

                    onTextChanged: {
                        root.filterText = text;
                        root.rebuildFilteredList();
                    }
                    Keys.onEscapePressed: root.requestClose()

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Filter by process name or PID..."
                        color: RetroTokens.textMuted
                        font: filterInput.font
                        visible: filterInput.text.length === 0
                    }
                }
            }

            Repeater {
                model: [
                    { id: "cpu", label: "CPU ↓" },
                    { id: "ram", label: "RAM ↓" }
                ]

                delegate: Rectangle {
                    id: sortBtn
                    required property var modelData
                    readonly property bool selected: root.sortBy === modelData.id

                    implicitWidth: sortTxt.implicitWidth + 14
                    implicitHeight: 28
                    radius: RetroTokens.radiusSm
                    color: sortBtn.selected ? RetroTokens.mustard : RetroTokens.surfaceBright
                    border.width: RetroTokens.borderHairline
                    border.color: sortBtn.selected ? RetroTokens.primary : RetroTokens.outline

                    Text {
                        id: sortTxt
                        anchors.centerIn: parent
                        text: sortBtn.modelData.label
                        color: sortBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                        font.bold: sortBtn.selected
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.sortBy = sortBtn.modelData.id;
                            root.rebuildFilteredList();
                        }
                    }
                }
            }

            // Live /proc refresh badge
            Rectangle {
                implicitWidth: liveRow.implicitWidth + 12
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                RowLayout {
                    id: liveRow
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: (root.sampleCount % 2 === 0) ? RetroTokens.olive : RetroTokens.mustard
                    }

                    Text {
                        text: root.processCount + " procs"
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                    }
                }
            }
        }

        // SIGKILL confirmation banner
        Rectangle {
            visible: root.confirmKillPid > 0
            Layout.fillWidth: true
            implicitHeight: 32
            radius: RetroTokens.radiusSm
            color: RetroTokens.errorContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.error

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Text {
                    text: "Force SIGKILL '" + root.confirmKillName + "' (PID " + root.confirmKillPid + ")?"
                    color: RetroTokens.textOnErrorContainer
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: 64
                    implicitHeight: 22
                    radius: 4
                    color: RetroTokens.error

                    Text {
                        anchors.centerIn: parent
                        text: "Confirm"
                        color: RetroTokens.textOnError
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 10
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sendSignal(root.confirmKillPid, root.confirmKillStartTime, "KILL")
                    }
                }

                Rectangle {
                    implicitWidth: 52
                    implicitHeight: 22
                    radius: 4
                    color: RetroTokens.surfaceBright
                    border.width: 1
                    border.color: RetroTokens.outline

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 10
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.confirmKillPid = -1;
                            root.confirmKillStartTime = "";
                            root.confirmKillName = "";
                        }
                    }
                }
            }
        }

        // --- Process Table with Per-Process Sparklines ---
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: RetroTokens.radiusMd
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outline
            clip: true

            Text {
                visible: root.loading || root.filteredProcesses.length === 0
                anchors.centerIn: parent
                text: root.loading ? "Sampling /proc counters..." : "No matching processes"
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
            }

            ListView {
                id: procList
                visible: !root.loading && root.filteredProcesses.length > 0
                anchors.fill: parent
                anchors.margins: 4
                spacing: 0
                clip: true
                model: root.filteredProcesses

                delegate: Item {
                    id: procRow
                    required property var modelData
                    required property int index

                    width: procList.width
                    implicitHeight: 32

                    Rectangle {
                        visible: procRow.index > 0
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: RetroTokens.outlineVariant
                        opacity: 0.55
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 8

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: procRow.modelData.cpuPercent >= 15.0
                                ? RetroTokens.terracotta
                                : (procRow.modelData.cpuPercent >= 3.0 ? RetroTokens.mustard : RetroTokens.caramel)
                        }

                        Text {
                            text: String(procRow.modelData.pid)
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                            Layout.preferredWidth: 50
                        }

                        Text {
                            text: procRow.modelData.name
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontTitle
                            font.pixelSize: RetroTokens.textBodySm
                            font.bold: procRow.modelData.cpuPercent >= 5.0
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Real Per-Process CPU Sparkline
                        Canvas {
                            id: spark
                            Layout.preferredWidth: 74
                            Layout.preferredHeight: 18
                            antialiasing: true
                            property var points: procRow.modelData.sparkline
                            onPointsChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                const pts = points;
                                if (!pts || pts.length === 0) return;
                                let maxVal = 10.0;
                                for (let i = 0; i < pts.length; i++) {
                                    if (pts[i] > maxVal) maxVal = pts[i];
                                }
                                const stepX = width / Math.max(1, pts.length - 1);
                                ctx.beginPath();
                                for (let i = 0; i < pts.length; i++) {
                                    const x = (pts.length === 1) ? width : (i * stepX);
                                    const y = height - ((pts[i] / maxVal) * (height - 4)) - 2;
                                    if (i === 0) ctx.moveTo(x, y);
                                    else ctx.lineTo(x, y);
                                }
                                ctx.lineWidth = 1.6;
                                ctx.strokeStyle = procRow.modelData.cpuPercent >= 15.0 ? RetroTokens.terracotta : RetroTokens.primaryContainer;
                                ctx.stroke();
                            }
                        }

                        Text {
                            text: procRow.modelData.cpuPercent.toFixed(1) + "%"
                            color: procRow.modelData.cpuPercent >= 25.0 ? RetroTokens.terracotta : RetroTokens.textPrimary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: procRow.modelData.cpuPercent >= 5.0
                            Layout.preferredWidth: 46
                            horizontalAlignment: Text.AlignRight
                        }

                        Text {
                            text: procRow.modelData.rssMb.toFixed(0) + " MiB"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                            Layout.preferredWidth: 58
                            horizontalAlignment: Text.AlignRight
                        }

                        RowLayout {
                            Layout.preferredWidth: 88
                            spacing: 4

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: procRow.modelData.protected === true
                                text: "System"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                            }

                            Rectangle {
                                visible: procRow.modelData.protected !== true
                                implicitWidth: 40
                                implicitHeight: 20
                                radius: 4
                                color: RetroTokens.surfaceContainer
                                border.width: 1
                                border.color: RetroTokens.outline

                                Text {
                                    anchors.centerIn: parent
                                    text: "Term"
                                    color: RetroTokens.secondary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendSignal(procRow.modelData.pid, procRow.modelData.startTime, "TERM")
                                }
                            }

                            Rectangle {
                                visible: procRow.modelData.protected !== true
                                implicitWidth: 36
                                implicitHeight: 20
                                radius: 4
                                color: RetroTokens.errorContainer
                                border.width: 1
                                border.color: RetroTokens.error

                                Text {
                                    anchors.centerIn: parent
                                    text: "Kill"
                                    color: RetroTokens.error
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.confirmKillPid = procRow.modelData.pid;
                                        root.confirmKillStartTime = procRow.modelData.startTime;
                                        root.confirmKillName = procRow.modelData.name;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Status footer
        Text {
            text: root.statusMessage.length > 0
                ? root.statusMessage
                : "On-demand /proc delta sampling (2s) • PID+starttime verified • stops when tab closes"
            color: root.statusIsError ? RetroTokens.error : RetroTokens.textMuted
            font.family: RetroTokens.fontMono
            font.pixelSize: 10
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
}
