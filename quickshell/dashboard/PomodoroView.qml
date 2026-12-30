pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// Reusable Cozy Retro Circular Pomodoro Content (used by Pomodoro.qml & preview)
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Mode pill bar (Focus | Short | Long)
// - Circular mustard/olive Canvas progress dial (repainted ONLY on tick/state change)
// - -1m / +1m duration steppers (enabled while idle/paused)
// - START / PAUSE / RESET rounded pill controls
// - 4-dot cycle progress + session summary bound directly to PomodoroStore
PaperCard {
    id: root

    property bool embedded: false
    property string monitorLabel: "DP-1"

    readonly property var modeItems: [
        { id: "focus",      label: "Focus" },
        { id: "shortBreak", label: "Short" },
        { id: "longBreak",  label: "Long" }
    ]

    readonly property real remainingRatio: Math.max(0.0, Math.min(1.0, 1.0 - PomodoroStore.progressRatio()))
    readonly property string modeSubtitle: {
        if (PomodoroStore.mode === "shortBreak") return "SHORT BREAK";
        if (PomodoroStore.mode === "longBreak") return "LONG BREAK";
        return "FOCUS SESSION";
    }
    readonly property color dialAccentColor: PomodoroStore.mode === "focus"
        ? RetroTokens.mustard
        : RetroTokens.olive

    function currentCycleCompleted() {
        const mod = PomodoroStore.completedFocusSessions % PomodoroStore.sessionsBeforeLongBreak;
        if (PomodoroStore.completedFocusSessions > 0 && mod === 0 && PomodoroStore.mode === "longBreak") {
            return PomodoroStore.sessionsBeforeLongBreak;
        }
        return mod;
    }

    function sessionFooterSummary() {
        const targetCycle = PomodoroStore.sessionsBeforeLongBreak;
        const doneInCycle = root.currentCycleCompleted();
        const activeSessionNum = PomodoroStore.mode === "focus"
            ? Math.min(targetCycle, doneInCycle + 1)
            : Math.max(1, doneInCycle);
        let nextLabel = "Focus next";
        if (PomodoroStore.mode === "focus") {
            nextLabel = (activeSessionNum >= targetCycle) ? "Long break next" : "Short break next";
        }
        return "Session " + activeSessionNum + " of " + targetCycle + " • " + nextLabel;
    }

    elevated: !root.embedded
    cardColor: root.embedded ? "transparent" : RetroTokens.surfaceBright
    borderColor: root.embedded ? "transparent" : RetroTokens.primaryContainer
    borderWidth: root.embedded ? 0 : RetroTokens.borderCard
    contentPadding: root.embedded ? 0 : RetroTokens.spaceLg

    implicitWidth: root.embedded ? 388 : 420
    implicitHeight: root.embedded ? 316 : 376

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceMd

        // Standalone header (hidden when hosted inside WidgetContainer)
        RowLayout {
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "02 • POMODORO"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                font.letterSpacing: 0.4
                Layout.fillWidth: true
            }

            Text {
                text: root.monitorLabel
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textMonoSm
                font.weight: Font.Medium
            }
        }

        // --- Mode Switcher Pill Bar (Focus | Short | Long) ---
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: 17
            color: RetroTokens.surfaceContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outline

            RowLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                Repeater {
                    model: root.modeItems

                    delegate: Rectangle {
                        id: modePill
                        required property var modelData
                        readonly property bool selected: PomodoroStore.mode === modelData.id
                        readonly property bool hovered: modeMouse.containsMouse

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 13
                        color: modePill.selected
                            ? RetroTokens.primary
                            : (modePill.hovered ? RetroTokens.surfaceContainerHigh : "transparent")

                        Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                        Text {
                            anchors.centerIn: parent
                            text: modePill.modelData.label
                            color: modePill.selected
                                ? RetroTokens.textOnPrimary
                                : (modePill.hovered ? RetroTokens.primary : RetroTokens.textMuted)
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: RetroTokens.textLabelMd
                            font.bold: true
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PomodoroStore.setMode(modePill.modelData.id)
                        }
                    }
                }
            }
        }

        // --- Circular Progress Dial + -1m / +1m Steppers ---
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            spacing: RetroTokens.spaceLg

            // -1m Stepper
            Rectangle {
                id: minusBtn
                readonly property bool enabledAction: !PomodoroStore.running
                readonly property bool hovered: minusMouse.containsMouse

                implicitWidth: 50
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: (minusBtn.enabledAction && minusBtn.hovered)
                    ? RetroTokens.surfaceContainer
                    : RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: (minusBtn.enabledAction && minusBtn.hovered)
                    ? RetroTokens.primary
                    : RetroTokens.outline
                opacity: minusBtn.enabledAction ? 1.0 : 0.42

                Text {
                    anchors.centerIn: parent
                    text: "- 1m"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: minusMouse
                    anchors.fill: parent
                    enabled: minusBtn.enabledAction
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PomodoroStore.adjustCurrentModeMinutes(-1)
                }
            }

            // Circular Cozy Retro Dial (156 x 156, event-driven Canvas repaint)
            Item {
                id: dialBox
                implicitWidth: 156
                implicitHeight: 156

                Canvas {
                    id: dialCanvas
                    anchors.fill: parent
                    antialiasing: true

                    property real progress: root.remainingRatio
                    property color accentColor: root.dialAccentColor

                    onProgressChanged: requestPaint()
                    onAccentColorChanged: requestPaint()
                    Component.onCompleted: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const cx = width / 2;
                        const cy = height / 2;
                        const r = 64;
                        const ringW = 11;

                        // Warm ivory dial face
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, 0, Math.PI * 2);
                        ctx.fillStyle = RetroTokens.surfaceBright;
                        ctx.fill();

                        // Parchment background ring track
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, 0, Math.PI * 2);
                        ctx.lineWidth = ringW;
                        ctx.strokeStyle = RetroTokens.surfaceDim;
                        ctx.stroke();

                        // Active mustard/olive remaining-time arc (matches Stitch 18:42 = 75% ring)
                        const clamped = Math.max(0.0, Math.min(1.0, progress));
                        if (clamped > 0.001) {
                            ctx.beginPath();
                            ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + (Math.PI * 2 * clamped));
                            ctx.lineWidth = ringW;
                            ctx.lineCap = "round";
                            ctx.strokeStyle = accentColor;
                            ctx.stroke();
                        }

                        // Outer & inner crisp walnut ring outlines (exact Stitch dial look)
                        ctx.beginPath();
                        ctx.arc(cx, cy, r + ringW / 2, 0, Math.PI * 2);
                        ctx.lineWidth = 1.6;
                        ctx.strokeStyle = RetroTokens.primaryContainer;
                        ctx.stroke();

                        ctx.beginPath();
                        ctx.arc(cx, cy, r - ringW / 2, 0, Math.PI * 2);
                        ctx.lineWidth = 1.6;
                        ctx.strokeStyle = RetroTokens.primaryContainer;
                        ctx.stroke();
                    }
                }

                // Center countdown & mode caption
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: PomodoroStore.formattedRemaining()
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 30
                        font.bold: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.modeSubtitle
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.6
                    }
                }
            }

            // +1m Stepper
            Rectangle {
                id: plusBtn
                readonly property bool enabledAction: !PomodoroStore.running
                readonly property bool hovered: plusMouse.containsMouse

                implicitWidth: 50
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: (plusBtn.enabledAction && plusBtn.hovered)
                    ? RetroTokens.surfaceContainer
                    : RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: (plusBtn.enabledAction && plusBtn.hovered)
                    ? RetroTokens.primary
                    : RetroTokens.outline
                opacity: plusBtn.enabledAction ? 1.0 : 0.42

                Text {
                    anchors.centerIn: parent
                    text: "+ 1m"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: plusMouse
                    anchors.fill: parent
                    enabled: plusBtn.enabledAction
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PomodoroStore.adjustCurrentModeMinutes(1)
                }
            }
        }

        // --- Action Controls: START / PAUSE / RESET ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            // START / RESUME (Mustard)
            Rectangle {
                id: startBtn
                readonly property bool hovered: startMouse.containsMouse

                Layout.fillWidth: true
                Layout.preferredHeight: RetroTokens.hitMd
                radius: 15
                color: PomodoroStore.running
                    ? RetroTokens.stickyYellow
                    : (startBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard)
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary
                opacity: PomodoroStore.running ? 0.65 : 1.0
                scale: (startMouse.pressed && !PomodoroStore.running) ? 0.96 : 1.0

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: PomodoroStore.paused ? "RESUME" : "START"
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelMd
                    font.bold: true
                    font.letterSpacing: 0.5
                }

                MouseArea {
                    id: startMouse
                    anchors.fill: parent
                    enabled: !PomodoroStore.running
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PomodoroStore.start()
                }
            }

            // PAUSE (Espresso)
            Rectangle {
                id: pauseBtn
                readonly property bool hovered: pauseMouse.containsMouse

                Layout.fillWidth: true
                Layout.preferredHeight: RetroTokens.hitMd
                radius: 15
                color: pauseBtn.hovered ? RetroTokens.primaryContainer : RetroTokens.primary
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary
                opacity: PomodoroStore.running ? 1.0 : 0.72
                scale: (pauseMouse.pressed && PomodoroStore.running) ? 0.96 : 1.0

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: "PAUSE"
                    color: RetroTokens.textOnPrimary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelMd
                    font.bold: true
                    font.letterSpacing: 0.5
                }

                MouseArea {
                    id: pauseMouse
                    anchors.fill: parent
                    enabled: PomodoroStore.running
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PomodoroStore.pause()
                }
            }

            // RESET (Cream)
            Rectangle {
                id: resetBtn
                readonly property bool hovered: resetMouse.containsMouse

                Layout.fillWidth: true
                Layout.preferredHeight: RetroTokens.hitMd
                radius: 15
                color: resetBtn.hovered ? RetroTokens.surfaceContainer : RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: resetBtn.hovered ? RetroTokens.primary : RetroTokens.outline
                scale: resetMouse.pressed ? 0.96 : 1.0

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: "RESET"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelMd
                    font.bold: true
                    font.letterSpacing: 0.5
                }

                MouseArea {
                    id: resetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PomodoroStore.reset()
                }
            }
        }

        // --- Session Dots + Footer Summary ---
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: RetroTokens.spaceSm

            Row {
                spacing: 5
                Repeater {
                    model: PomodoroStore.sessionsBeforeLongBreak

                    delegate: Rectangle {
                        required property int index
                        readonly property bool done: index < root.currentCycleCompleted()

                        width: 8
                        height: 8
                        radius: 4
                        color: done ? RetroTokens.mustard : RetroTokens.surfaceContainerHigh
                        border.width: RetroTokens.borderHairline
                        border.color: done ? RetroTokens.primary : RetroTokens.outlineVariant
                    }
                }
            }

            Text {
                text: root.sessionFooterSummary()
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
            }
        }
    }
}
