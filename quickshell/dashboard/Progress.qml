import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// Standalone Daily Progress card preserved for compatibility and restyled
// with Cozy Retro Planner tokens (PaperCard + mustard/olive bar, zero polling).
WidgetContainer {
    id: root

    widgetId: "progress"
    title: "DAILY PROGRESS"
    defaultX: 24
    defaultY: 734
    defaultWidth: 420
    defaultHeight: 152
    minWidth: 260
    minHeight: 136

    readonly property bool hasTodayTasks: TodoStore.todayTotalCount > 0
    readonly property int remainingToday: Math.max(0, TodoStore.todayTotalCount - TodoStore.todayCompletedCount)

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceSm

        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceMd

            Text {
                text: root.hasTodayTasks ? (TodoStore.todayProgressPercent + "%") : "0%"
                color: root.hasTodayTasks
                    ? (TodoStore.todayProgressPercent === 100 ? RetroTokens.olive : RetroTokens.primary)
                    : RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: 28
                font.bold: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: root.hasTodayTasks
                        ? (TodoStore.todayCompletedCount + " of " + TodoStore.todayTotalCount + " daily tasks done")
                        : "No tasks for today"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodyMd
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: root.hasTodayTasks
                        ? (root.remainingToday === 0
                            ? "All daily tasks completed"
                            : (root.remainingToday + " remaining • " + TodoStore.todayKey))
                        : "Add a task in Today's To-Do to track progress"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        // Tactile Cozy Retro progress bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            radius: 5
            color: RetroTokens.surfaceContainerHigh
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary
            clip: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * TodoStore.todayProgressRatio)
                radius: 4
                color: TodoStore.todayProgressPercent === 100 ? RetroTokens.olive : RetroTokens.mustard

                Behavior on width {
                    NumberAnimation { duration: RetroTokens.durationEnter; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
