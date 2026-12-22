pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 06 • CALENDAR & AGENDA — Cozy Retro Planner reusable two-column view
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Two-column paper layout:
//     Left (~58%):  Monthly Calendar grid (M..S), mustard selected day,
//                   terracotta/olive underlines for dates with events.
//     Right (~42%): Daily Agenda warm cream cards for the selected date.
// - Event-driven via untouched CalendarStore & sync-gcal.py (zero polling).
PaperCard {
    id: root

    property bool embedded: false
    property int displayYear: (new Date()).getFullYear()
    property int displayMonth: (new Date()).getMonth()
    property string selectedDateKey: CalendarStore.formatLocalDate(new Date())

    readonly property var weekdayLabels: ["M", "T", "W", "T", "F", "S", "S"]
    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]

    readonly property var monthCells: root.buildMonthCells(root.displayYear, root.displayMonth)
    readonly property var selectedEvents: {
        const map = CalendarStore.eventsByDate;
        const list = map[root.selectedDateKey];
        return Array.isArray(list) ? list : [];
    }

    elevated: !root.embedded
    cardColor: root.embedded ? "transparent" : RetroTokens.surfaceBright
    borderColor: root.embedded ? "transparent" : RetroTokens.primaryContainer
    borderWidth: root.embedded ? 0 : RetroTokens.borderCard
    contentPadding: root.embedded ? 0 : RetroTokens.spaceLg

    implicitWidth: root.embedded ? 488 : 520
    implicitHeight: root.embedded ? 256 : 306

    function todayKey() {
        return CalendarStore.formatLocalDate(new Date());
    }

    function stepMonth(delta) {
        let m = root.displayMonth + delta;
        let y = root.displayYear;
        while (m < 0) { m += 12; y -= 1; }
        while (m > 11) { m -= 12; y += 1; }
        root.displayMonth = m;
        root.displayYear = y;
    }

    function goToday() {
        const now = new Date();
        root.displayYear = now.getFullYear();
        root.displayMonth = now.getMonth();
        root.selectedDateKey = CalendarStore.formatLocalDate(now);
    }

    function buildMonthCells(year, month) {
        const firstDay = new Date(year, month, 1);
        const leading = (firstDay.getDay() + 6) % 7;
        const cells = [];
        const startDate = new Date(year, month, 1 - leading);
        for (let i = 0; i < 42; i++) {
            const d = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + i);
            cells.push({
                dateKey: CalendarStore.formatLocalDate(d),
                dayNum: d.getDate(),
                inMonth: d.getMonth() === month
            });
        }
        return cells;
    }

    function syncBadgeText() {
        if (CalendarStore.syncing) return "Syncing...";
        if (CalendarStore.syncState === "ok") return "ICS Ready";
        if (CalendarStore.syncState === "offline") return CalendarStore.hasCache ? "Offline Cache" : "Offline";
        if (CalendarStore.syncState === "error") return CalendarStore.hasCache ? "Error (Cache)" : "Sync Error";
        if (CalendarStore.syncState === "unconfigured") return "ICS Unset";
        return CalendarStore.hasCache ? "ICS Ready" : "ICS Ready";
    }

    function syncBadgeColor() {
        if (CalendarStore.syncing) return RetroTokens.secondary;
        if (CalendarStore.syncState === "ok") return RetroTokens.olive;
        if (CalendarStore.syncState === "offline") return RetroTokens.warning;
        if (CalendarStore.syncState === "error") return RetroTokens.error;
        return RetroTokens.textMuted;
    }

    function emptyAgendaMessage() {
        if (CalendarStore.agendaCorrupted) return CalendarStore.agendaError;
        if (CalendarStore.syncState === "offline" && !CalendarStore.hasCache) {
            return "Offline — no cached agenda yet.";
        }
        if (CalendarStore.syncState === "error" && !CalendarStore.hasCache) {
            return CalendarStore.syncMessage || "Calendar sync failed.";
        }
        if (CalendarStore.syncState === "unconfigured" || (!CalendarStore.hasCache && CalendarStore.syncState === "never")) {
            return "No ICS feed yet. Add private URL outside Git.";
        }
        return "No events on " + root.selectedDateKey + ".";
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceSm

        // Standalone header (hidden when hosted inside WidgetContainer)
        RowLayout {
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "06 • CALENDAR & AGENDA"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                font.letterSpacing: 0.4
                Layout.fillWidth: true
            }

            Rectangle {
                implicitWidth: saIcsRow.implicitWidth + 14
                implicitHeight: 22
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                RowLayout {
                    id: saIcsRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: "↻"
                        color: root.syncBadgeColor()
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        text: root.syncBadgeText()
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: !CalendarStore.syncing
                    onClicked: CalendarStore.refreshNow()
                }
            }
        }

        // --- Two-Column Body: Left Monthly Grid (7/12) + Right Daily Agenda (5/12) ---
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceMd

            // LEFT COLUMN: Monthly Calendar
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 7
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    // Month Header + < > Controls
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: root.monthNames[root.displayMonth] + " " + root.displayYear
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontTitle
                            font.pixelSize: RetroTokens.textTitleSm
                            font.bold: true
                            Layout.fillWidth: true
                            elide: Text.ElideRight

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.goToday()
                            }
                        }

                        Rectangle {
                            id: prevMonBtn
                            readonly property bool hovered: prevMonMouse.containsMouse
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: RetroTokens.radiusSm
                            color: prevMonBtn.hovered ? RetroTokens.surfaceContainer : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "‹"
                                color: prevMonBtn.hovered ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 13
                                font.bold: true
                            }
                            MouseArea {
                                id: prevMonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepMonth(-1)
                            }
                        }

                        Rectangle {
                            id: nextMonBtn
                            readonly property bool hovered: nextMonMouse.containsMouse
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: RetroTokens.radiusSm
                            color: nextMonBtn.hovered ? RetroTokens.surfaceContainer : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "›"
                                color: nextMonBtn.hovered ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 13
                                font.bold: true
                            }
                            MouseArea {
                                id: nextMonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepMonth(1)
                            }
                        }
                    }

                    // Weekday header (M T W T F S S)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 2
                        rowSpacing: 2

                        Repeater {
                            model: root.weekdayLabels
                            delegate: Text {
                                required property string modelData
                                text: modelData
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // 6x7 Date Grid
                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 7
                        columnSpacing: 2
                        rowSpacing: 2

                        Repeater {
                            model: root.monthCells

                            delegate: Item {
                                id: dayCell
                                required property var modelData
                                readonly property bool isToday: modelData.dateKey === root.todayKey()
                                readonly property bool isSelected: modelData.dateKey === root.selectedDateKey
                                readonly property var dayEvents: {
                                    const map = CalendarStore.eventsByDate;
                                    const list = map[modelData.dateKey];
                                    return Array.isArray(list) ? list : [];
                                }
                                readonly property bool hasEvent: dayEvents.length > 0
                                readonly property bool hovered: dayMouse.containsMouse

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                implicitHeight: 24

                                // Selected mustard badge or subtle hover/today frame
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    radius: RetroTokens.radiusSm
                                    color: dayCell.isSelected
                                        ? RetroTokens.mustard
                                        : (dayCell.hovered ? RetroTokens.surfaceContainer : "transparent")
                                    border.width: (dayCell.isSelected || dayCell.isToday) ? 1 : 0
                                    border.color: dayCell.isSelected
                                        ? RetroTokens.primary
                                        : (dayCell.isToday ? RetroTokens.caramel : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(dayCell.modelData.dayNum)
                                        color: dayCell.isSelected
                                            ? RetroTokens.primary
                                            : (dayCell.modelData.inMonth ? RetroTokens.textPrimary : RetroTokens.outlineVariant)
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: RetroTokens.textMonoSm
                                        font.bold: dayCell.isSelected || dayCell.isToday
                                    }

                                    // Terracotta/olive event underline matching Stitch calendar motif
                                    Rectangle {
                                        visible: dayCell.hasEvent && !dayCell.isSelected
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 2
                                        width: 14
                                        height: 2
                                        radius: 1
                                        color: (dayCell.modelData.dayNum % 2 === 0)
                                            ? RetroTokens.terracotta
                                            : RetroTokens.olive
                                    }
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selectedDateKey = dayCell.modelData.dateKey
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT COLUMN: Daily Agenda
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 5
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    // Agenda Heading + Hairline Rule
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: root.selectedDateKey === root.todayKey()
                                ? "Daily Agenda"
                                : root.selectedDateKey
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontTitle
                            font.pixelSize: RetroTokens.textTitleSm
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: RetroTokens.outlineVariant
                        }
                    }

                    // Empty / Offline / Unconfigured State
                    Item {
                        visible: root.selectedEvents.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 8
                            text: root.emptyAgendaMessage()
                            color: (CalendarStore.syncState === "offline" || CalendarStore.syncState === "error")
                                ? RetroTokens.warning
                                : RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                        }
                    }

                    // Event Cards
                    ListView {
                        id: agendaList
                        visible: root.selectedEvents.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 5
                        clip: true
                        model: root.selectedEvents

                        delegate: Rectangle {
                            id: evCard
                            required property var modelData

                            width: agendaList.width
                            implicitHeight: evCol.implicitHeight + 10
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.surfaceContainer

                            ColumnLayout {
                                id: evCol
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                anchors.topMargin: 5
                                anchors.bottomMargin: 5
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: evCard.modelData.allDay
                                        ? "All day"
                                        : (evCard.modelData.startTime || "--:--")
                                    color: evCard.modelData.allDay ? RetroTokens.olive : RetroTokens.secondary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: evCard.modelData.summary
                                    color: RetroTokens.textPrimary
                                    font.family: RetroTokens.fontBody
                                    font.pixelSize: RetroTokens.textBodySm
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: evCard.modelData.location.length > 0
                                    Layout.fillWidth: true
                                    text: evCard.modelData.location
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
        }
    }
}
