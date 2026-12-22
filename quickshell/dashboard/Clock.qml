import QtQuick
import "../themes"
import "../services"

// 01 • FLIP CLOCK — Cozy Retro Planner production widget.
// Hosts FlipClockPrototype inside WidgetContainer (PaperCard + drag/resize/lock/monitor)
// with persistent 12H/24H, seconds, and timezone state managed by ClockStore.
WidgetContainer {
    id: root

    widgetId: "clock"
    title: "01 • FLIP CLOCK"
    headerGlyph: "󰖛"
    headerGlyphColor: RetroTokens.secondary
    defaultX: 24
    defaultY: 64
    defaultWidth: 420
    defaultHeight: 256
    minWidth: 336
    minHeight: 232

    headerExtras: [
        Rectangle {
            visible: ClockStore.showSeconds
            implicitWidth: headerSecTxt.implicitWidth + 10
            implicitHeight: 20
            radius: RetroTokens.radiusSm
            color: RetroTokens.stickyYellow
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary

            Text {
                id: headerSecTxt
                anchors.centerIn: parent
                text: ":" + flipClockBody.secondsText
                color: RetroTokens.primary
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textMonoSm
                font.bold: true
            }
        }
    ]

    FlipClockPrototype {
        id: flipClockBody
        anchors.fill: parent
        embedded: true
        use24Hour: ClockStore.use24Hour
        showSeconds: ClockStore.showSeconds
        monitorLabel: root.assignedScreen ? root.assignedScreen.name : ""

        onToggle24HourRequested: ClockStore.toggle24Hour()
        onToggleSecondsRequested: ClockStore.toggleSeconds()
    }
}
