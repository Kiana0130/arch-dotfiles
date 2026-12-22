import QtQuick
import "../themes"

// 05 • TODAY'S TO-DO — Cozy Retro Planner production widget with integrated
// reactive daily progress bar, backed by untouched TodoStore.
WidgetContainer {
    id: root

    widgetId: "todo"
    title: "05 • TODAY'S TO-DO"
    defaultX: 1172
    defaultY: 382
    defaultWidth: 520
    defaultHeight: 356
    minWidth: 320
    minHeight: 260

    headerExtras: [
        Rectangle {
            implicitWidth: badgeTxt.implicitWidth + 12
            implicitHeight: 22
            radius: RetroTokens.radiusSm
            color: RetroTokens.surfaceContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outlineVariant

            Text {
                id: badgeTxt
                anchors.centerIn: parent
                text: "DAILY TASKS"
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                font.weight: Font.Medium
            }
        }
    ]

    TodoView {
        anchors.fill: parent
        embedded: true
        onInputActiveRequested: function(active) {
            root.inputActive = active;
        }
    }
}
