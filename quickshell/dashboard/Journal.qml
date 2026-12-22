import QtQuick

// 04 • OPEN BOOK DAILY JOURNAL — Cozy Retro Planner production widget.
// Uses WidgetContainer `customChrome: true` so the warm leather-bound book
// renders cleanly at rest while retaining contextual hover drag/resize/lock/monitor/hide.
WidgetContainer {
    id: root

    widgetId: "journal"
    title: "04 • DAILY JOURNAL"
    customChrome: true
    defaultX: 468
    defaultY: 324
    defaultWidth: 680
    defaultHeight: 256
    minWidth: 460
    minHeight: 214

    JournalView {
        anchors.fill: parent
        onInputActiveRequested: function(active) {
            root.inputActive = active;
        }
    }
}
