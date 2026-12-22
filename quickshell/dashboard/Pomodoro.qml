import QtQuick

// 02 • POMODORO — Cozy Retro Planner production widget.
// Hosts PomodoroView inside WidgetContainer (PaperCard + drag/resize/lock/monitor)
// with full Focus / Short Break / Long Break, session tracking, notifications, and
// atomic state persistence via PomodoroStore.
WidgetContainer {
    id: root

    widgetId: "pomodoro"
    title: "02 • POMODORO"
    defaultX: 24
    defaultY: 336
    defaultWidth: 420
    defaultHeight: 382
    minWidth: 320
    minHeight: 344

    PomodoroView {
        anchors.fill: parent
        embedded: true
        monitorLabel: root.assignedScreen ? root.assignedScreen.name : ""
    }
}
