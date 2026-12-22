import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// 06 • CALENDAR & AGENDA — Cozy Retro Planner production widget.
// Hosts two-column CalendarView inside WidgetContainer with interactive
// ICS sync status chip in headerExtras, backed by untouched CalendarStore.
WidgetContainer {
    id: root

    widgetId: "calendar"
    title: "06 • CALENDAR & AGENDA"
    defaultX: 1172
    defaultY: 64
    defaultWidth: 520
    defaultHeight: 306
    minWidth: 380
    minHeight: 260

    headerExtras: [
        Rectangle {
            id: icsBadge
            readonly property bool hovered: icsMouse.containsMouse

            implicitWidth: icsRow.implicitWidth + 14
            implicitHeight: 22
            radius: RetroTokens.radiusSm
            color: icsBadge.hovered ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer
            border.width: RetroTokens.borderHairline
            border.color: icsBadge.hovered ? RetroTokens.primary : RetroTokens.outlineVariant

            RowLayout {
                id: icsRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: "↻"
                    color: calView.syncBadgeColor()
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    text: calView.syncBadgeText()
                    color: icsBadge.hovered ? RetroTokens.primary : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
            }

            MouseArea {
                id: icsMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !CalendarStore.syncing
                cursorShape: Qt.PointingHandCursor
                onClicked: CalendarStore.refreshNow()
            }
        }
    ]

    CalendarView {
        id: calView
        anchors.fill: parent
        embedded: true
    }
}
