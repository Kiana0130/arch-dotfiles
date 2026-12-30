pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../themes"
import "../services"

// =============================================================================
// 05 • SCREEN TIME — VISUAL ANALYTICS (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e` & `f` Screen Time
// - 100% real data from ScreenTimeService + daily rotated JSON files
//   via on-demand `scripts/screen-time-history.py` (zero dummy data, zero polling).
// - Weekly 7-day bar chart (clickable date selection), usage distribution donut
//   chart, daily comparison vs previous day, date navigation, and most-used apps.
// - Preserves privacy policy (appClass + duration only; never window titles).
Item {
    id: root

    signal requestClose()

    readonly property string historyScriptPath: Quickshell.shellDir + "/../scripts/screen-time-history.py"

    property string selectedDate: ScreenTimeService.currentDateKey
    property var weeklyDays: []
    property var dayEntries: []
    property int selectedTotalSeconds: 0
    property int prevDayTotalSeconds: 0
    property int deltaVsPrevSeconds: 0
    property bool loadingHistory: false

    readonly property bool viewingToday: root.selectedDate === ScreenTimeService.currentDateKey
    readonly property var activeEntries: root.viewingToday
        ? ScreenTimeService.sortedEntries()
        : root.dayEntries
    readonly property int activeTotalSeconds: root.viewingToday
        ? ScreenTimeService.totalSeconds
        : root.selectedTotalSeconds
    readonly property int activeDeltaSeconds: root.viewingToday
        ? (ScreenTimeService.totalSeconds - root.prevDayTotalSeconds)
        : root.deltaVsPrevSeconds

    readonly property var sliceColors: [
        RetroTokens.mustard,
        RetroTokens.caramel,
        RetroTokens.olive,
        RetroTokens.terracotta,
        RetroTokens.leatherCover,
        RetroTokens.outline
    ]

    function stepSelectedDate(deltaDays) {
        const parts = root.selectedDate.split("-");
        if (parts.length !== 3) return;
        const d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10), 12, 0, 0);
        d.setDate(d.getDate() + deltaDays);
        const nextKey = ScreenTimeService.formatLocalDate(d);
        if (nextKey > ScreenTimeService.currentDateKey) {
            return;
        }
        root.selectedDate = nextKey;
        root.loadHistory();
    }

    function selectDateKey(dk) {
        if (!dk || dk > ScreenTimeService.currentDateKey) return;
        root.selectedDate = dk;
        root.loadHistory();
    }

    function loadHistory() {
        root.loadingHistory = true;
        historyProc.exec(SettingsStore.helperCommand(
            "screen-time-history",
            root.historyScriptPath,
            ["--date", root.selectedDate, "--days", "7"]
        ));
    }

    function maxWeeklySeconds() {
        let m = 60;
        for (let i = 0; i < root.weeklyDays.length; i++) {
            const val = root.weeklyDays[i].isToday
                ? ScreenTimeService.totalSeconds
                : (Number(root.weeklyDays[i].totalSeconds) || 0);
            if (val > m) m = val;
        }
        return m;
    }

    function deltaLabel() {
        if (root.prevDayTotalSeconds === 0 && root.activeTotalSeconds === 0) {
            return "No prior day data";
        }
        const diff = root.activeDeltaSeconds;
        if (diff === 0) return "Same as prev day";
        return (diff > 0 ? "+" : "-") + ScreenTimeService.formatDuration(Math.abs(diff)) + " vs prev day";
    }

    Component.onCompleted: {
        ScreenTimeService.flushActiveSegment();
        root.selectedDate = ScreenTimeService.currentDateKey;
        root.loadHistory();
    }

    Connections {
        target: ScreenTimeService
        function onTotalSecondsChanged() {
            donutCanvas.requestPaint();
        }
    }

    Process {
        id: historyProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingHistory = false;
                if (!text || text.trim().length === 0) return;
                try {
                    const parsed = JSON.parse(text.trim());
                    root.weeklyDays = Array.isArray(parsed.weekly) ? parsed.weekly : [];
                    root.dayEntries = Array.isArray(parsed.entries) ? parsed.entries : [];
                    root.selectedTotalSeconds = Number(parsed.selectedTotalSeconds) || 0;
                    root.prevDayTotalSeconds = Number(parsed.prevDayTotalSeconds) || 0;
                    root.deltaVsPrevSeconds = Number(parsed.deltaVsPrevSeconds) || 0;
                    donutCanvas.requestPaint();
                } catch (err) {
                    console.warn("[ScreenTime] Failed to parse screen-time history.");
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Header: Date Navigation + Daily Comparison + Pause/Reset ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                implicitWidth: 24
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                Text { anchors.centerIn: parent; text: "‹"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 14; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.stepSelectedDate(-1) }
            }

            ColumnLayout {
                spacing: 1

                Text {
                    text: (root.viewingToday ? "Today • " : "") + root.selectedDate + " — " + ScreenTimeService.formatDuration(root.activeTotalSeconds)
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                }

                Text {
                    text: root.deltaLabel() + " • Active: " + (ScreenTimeService.activeAppClass.length > 0 ? ScreenTimeService.activeAppClass : "Desktop")
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                }
            }

            Rectangle {
                implicitWidth: 24
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline
                opacity: root.viewingToday ? 0.35 : 1.0

                Text { anchors.centerIn: parent; text: "›"; color: RetroTokens.textPrimary; font.family: RetroTokens.fontMono; font.pixelSize: 14; font.bold: true }
                MouseArea { anchors.fill: parent; enabled: !root.viewingToday; cursorShape: Qt.PointingHandCursor; onClicked: root.stepSelectedDate(1) }
            }

            Rectangle {
                visible: !root.viewingToday
                implicitWidth: stTodayTxt.implicitWidth + 12
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: RetroTokens.stickyYellow
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary

                Text { id: stTodayTxt; anchors.centerIn: parent; text: "Today"; color: RetroTokens.primary; font.family: RetroTokens.fontLabel; font.pixelSize: 10; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.selectDateKey(ScreenTimeService.currentDateKey) }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: pauseStTxt.implicitWidth + 14
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: ScreenTimeService.trackingPaused ? RetroTokens.mustard : RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: ScreenTimeService.trackingPaused ? RetroTokens.primary : RetroTokens.outline

                Text {
                    id: pauseStTxt
                    anchors.centerIn: parent
                    text: ScreenTimeService.trackingPaused ? "Resume" : "Pause"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: 10
                    font.bold: ScreenTimeService.trackingPaused
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ScreenTimeService.setPaused(!ScreenTimeService.trackingPaused) }
            }

            Rectangle {
                visible: root.viewingToday
                implicitWidth: resetStTxt.implicitWidth + 12
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                Text { id: resetStTxt; anchors.centerIn: parent; text: "Reset"; color: RetroTokens.error; font.family: RetroTokens.fontLabel; font.pixelSize: 10 }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ScreenTimeService.resetToday();
                        root.loadHistory();
                    }
                }
            }
        }

        // --- Visual Analytics Row: 7-Day Weekly Bar Chart (7/12) + Donut Distribution (5/12) ---
        RowLayout {
            Layout.fillWidth: true
            implicitHeight: 132
            spacing: RetroTokens.spaceSm

            // Weekly 7-Day Bar Chart
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 7
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    Text {
                        text: "7-DAY USAGE (CLICK BAR TO INSPECT)"
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                        font.bold: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        Repeater {
                            model: root.weeklyDays

                            delegate: ColumnLayout {
                                id: dayBarCol
                                required property var modelData
                                readonly property int secs: modelData.isToday
                                    ? ScreenTimeService.totalSeconds
                                    : (Number(modelData.totalSeconds) || 0)
                                readonly property real ratio: Math.min(1.0, secs / Math.max(60, root.maxWeeklySeconds()))
                                readonly property bool selected: modelData.date === root.selectedDate

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 3

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: dayBarCol.secs > 0
                                            ? Math.max(8, Math.round(parent.height * dayBarCol.ratio))
                                            : 4
                                        radius: 4
                                        color: dayBarCol.selected
                                            ? RetroTokens.mustard
                                            : (dayBarCol.secs > 0 ? RetroTokens.caramel : RetroTokens.surfaceDim)
                                        border.width: RetroTokens.borderHairline
                                        border.color: dayBarCol.selected ? RetroTokens.primary : RetroTokens.outline
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selectDateKey(dayBarCol.modelData.date)
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: dayBarCol.modelData.dayLabel
                                    color: dayBarCol.selected ? RetroTokens.primary : RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    font.bold: dayBarCol.selected
                                }
                            }
                        }
                    }
                }
            }

            // Usage Distribution Donut Chart
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 5
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Item {
                        Layout.preferredWidth: 104
                        Layout.preferredHeight: 104
                        Layout.alignment: Qt.AlignVCenter

                        Canvas {
                            id: donutCanvas
                            anchors.fill: parent
                            antialiasing: true

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                const cx = width / 2;
                                const cy = height / 2;
                                const r = 38;
                                const lw = 14;

                                // Base empty ring
                                ctx.beginPath();
                                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                ctx.lineWidth = lw;
                                ctx.strokeStyle = RetroTokens.surfaceContainerHigh;
                                ctx.stroke();

                                const list = root.activeEntries;
                                if (!list || list.length === 0) return;

                                let angle = -Math.PI / 2;
                                const topN = Math.min(5, list.length);
                                for (let i = 0; i < topN; i++) {
                                    const sweep = Math.max(0.02, list[i].ratio * Math.PI * 2);
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, angle, angle + sweep);
                                    ctx.lineWidth = lw;
                                    ctx.strokeStyle = root.sliceColors[i % root.sliceColors.length];
                                    ctx.stroke();
                                    angle += sweep;
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 0

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: ScreenTimeService.formatDuration(root.activeTotalSeconds)
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 11
                                font.bold: true
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.activeEntries.length + " apps"
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 9
                            }
                        }
                    }

                    // Legend for top 4 apps
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 4

                        Text {
                            text: "DISTRIBUTION"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }

                        Repeater {
                            model: Math.min(4, root.activeEntries.length)

                            delegate: RowLayout {
                                id: legRow
                                required property int index
                                readonly property var entry: root.activeEntries[index]
                                Layout.fillWidth: true
                                spacing: 5

                                Rectangle {
                                    implicitWidth: 8
                                    implicitHeight: 8
                                    radius: 2
                                    color: root.sliceColors[legRow.index % root.sliceColors.length]
                                    border.width: 1
                                    border.color: RetroTokens.primary
                                }

                                Text {
                                    text: legRow.entry ? legRow.entry.appClass : ""
                                    color: RetroTokens.textPrimary
                                    font.family: RetroTokens.fontBody
                                    font.pixelSize: RetroTokens.textMicro
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: legRow.entry ? (Math.round(legRow.entry.ratio * 100) + "%") : ""
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: RetroTokens.textMicro
                                }
                            }
                        }

                        Text {
                            visible: root.activeEntries.length === 0
                            text: "No data recorded"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }

        // --- Most Used Applications Ranked List ---
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: RetroTokens.radiusMd
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outline
            clip: true

            Text {
                visible: root.activeEntries.length === 0
                anchors.centerIn: parent
                text: "No screen time recorded for " + root.selectedDate
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
            }

            ListView {
                id: appUsageList
                visible: root.activeEntries.length > 0
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                clip: true
                model: root.activeEntries

                delegate: ColumnLayout {
                    id: usageRow
                    required property var modelData
                    required property int index

                    width: appUsageList.width
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: 8
                            implicitHeight: 8
                            radius: 4
                            color: root.sliceColors[usageRow.index % root.sliceColors.length]
                            border.width: 1
                            border.color: RetroTokens.primary
                        }

                        Text {
                            text: usageRow.modelData.appClass
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontTitle
                            font.pixelSize: RetroTokens.textBodySm
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: ScreenTimeService.formatDuration(usageRow.modelData.seconds)
                                + " (" + Math.round(usageRow.modelData.ratio * 100) + "%)"
                            color: RetroTokens.secondary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: RetroTokens.textMonoSm
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        radius: 3
                        color: RetroTokens.surfaceContainerHigh
                        clip: true

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(6, Math.round(parent.width * usageRow.modelData.ratio))
                            radius: 3
                            color: root.sliceColors[usageRow.index % root.sliceColors.length]
                        }
                    }
                }
            }
        }
    }
}
