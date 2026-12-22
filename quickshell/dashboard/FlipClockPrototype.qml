pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../themes"
import "../services"

// =============================================================================
// Reusable Cozy Retro Flip Clock Content (used by Clock.qml & offscreen preview)
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Uses native Quickshell 0.3.2 `SystemClock` (default Minute precision,
//   optional Seconds mode; disabled when hidden — zero aggressive polling).
// - When `embedded: true`, renders seamlessly inside WidgetContainer's PaperCard
//   without duplicating outer card chrome or header.
PaperCard {
    id: root

    property bool embedded: false
    property bool use24Hour: ClockStore.use24Hour
    property bool showSeconds: ClockStore.showSeconds
    property string monitorLabel: "DP-1"
    property var overrideDate: null

    signal toggle24HourRequested()
    signal toggleSecondsRequested()

    readonly property var activeDate: root.overrideDate ? root.overrideDate : sysClock.date
    readonly property var timeParts: root.computeTimeParts(root.activeDate, root.use24Hour)
    readonly property string dateBanner: root.formatDateBanner(root.activeDate)
    readonly property string timezoneLabel: ClockStore.detectTimezoneLabel(root.activeDate)
    readonly property string secondsText: root.timeParts.s

    elevated: !root.embedded
    cardColor: root.embedded ? "transparent" : RetroTokens.surfaceBright
    borderColor: root.embedded ? "transparent" : RetroTokens.primaryContainer
    borderWidth: root.embedded ? 0 : RetroTokens.borderCard
    contentPadding: root.embedded ? 0 : RetroTokens.spaceLg

    implicitWidth: root.embedded ? 388 : 420
    implicitHeight: root.embedded ? 184 : 244

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function computeTimeParts(dateObj, is24h) {
        if (!dateObj || isNaN(dateObj.getTime())) {
            return { h1: "-", h2: "-", m1: "-", m2: "-", s: "00", ampm: "" };
        }
        let h = dateObj.getHours();
        const m = dateObj.getMinutes();
        const s = dateObj.getSeconds();
        let ampm = "";
        if (!is24h) {
            ampm = h >= 12 ? "PM" : "AM";
            h = h % 12;
            if (h === 0) {
                h = 12;
            }
        }
        const hh = root.pad2(h);
        const mm = root.pad2(m);
        const ss = root.pad2(s);
        return {
            h1: hh.charAt(0),
            h2: hh.charAt(1),
            m1: mm.charAt(0),
            m2: mm.charAt(1),
            s: ss,
            ampm: ampm
        };
    }

    function formatDateBanner(dateObj) {
        if (!dateObj || isNaN(dateObj.getTime())) {
            return "--- • --- --";
        }
        const dayNames = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"];
        const monthNames = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        return dayNames[dateObj.getDay()] + " • " + monthNames[dateObj.getMonth()] + " " + dateObj.getDate();
    }

    // Native Quickshell 0.3.2 clock: wakes ONLY on minute boundaries by default
    SystemClock {
        id: sysClock
        enabled: root.visible && root.overrideDate === null
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // Reusable mechanical split-flap tile (zero GPU blur, crisp rounded corners)
    component FlipTile: Item {
        id: tile
        property string digit: "0"
        property string cornerBadge: ""

        implicitWidth: 68
        implicitHeight: 84

        // Subtle tactile bottom depth lip
        Rectangle {
            anchors.fill: tileBody
            anchors.topMargin: 2
            anchors.bottomMargin: -2
            radius: RetroTokens.radiusDefault
            color: Qt.rgba(0.196, 0.125, 0.067, 0.22)
        }

        Rectangle {
            id: tileBody
            anchors.fill: parent
            radius: RetroTokens.radiusDefault
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary
            gradient: Gradient {
                GradientStop { position: 0.0; color: RetroTokens.flipTileTop }
                GradientStop { position: 0.49; color: RetroTokens.flipTileTop }
                GradientStop { position: 0.51; color: RetroTokens.flipTileBottom }
                GradientStop { position: 1.0; color: RetroTokens.flipTileBottom }
            }

            Text {
                id: digitText
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: tile.digit
                color: RetroTokens.flipDigit
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textDisplayLg
                font.bold: true

                // Lightweight single-shot tick feedback ONLY when digit changes
                onTextChanged: {
                    if (root.visible && root.overrideDate === null) {
                        flipTickAnim.restart();
                    }
                }

                SequentialAnimation {
                    id: flipTickAnim
                    NumberAnimation {
                        target: digitText
                        property: "scale"
                        from: 1.0
                        to: 0.90
                        duration: 55
                        easing.type: Easing.InQuad
                    }
                    NumberAnimation {
                        target: digitText
                        property: "scale"
                        from: 0.90
                        to: 1.0
                        duration: 75
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // Mechanical split-flap center seam + subtle warm highlight
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 2
                color: RetroTokens.flipHinge
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: RetroTokens.flipHingeHighlight
                opacity: 0.55
            }

            // Side hinge notches
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 1
                width: 3
                height: 8
                radius: 1
                color: RetroTokens.primary
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 1
                width: 3
                height: 8
                radius: 1
                color: RetroTokens.primary
            }

            // Mustard AM/PM corner badge in 12H mode
            Text {
                visible: tile.cornerBadge.length > 0
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 6
                anchors.bottomMargin: 5
                text: tile.cornerBadge
                color: RetroTokens.mustard
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                font.bold: true
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceMd

        // Standalone header (hidden when hosted inside WidgetContainer)
        RowLayout {
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "01 • FLIP CLOCK"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                font.letterSpacing: 0.4
                Layout.fillWidth: true
            }

            Rectangle {
                visible: root.showSeconds
                implicitWidth: secBadgeTxt.implicitWidth + 10
                implicitHeight: 20
                radius: RetroTokens.radiusSm
                color: RetroTokens.stickyYellow
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary

                Text {
                    id: secBadgeTxt
                    anchors.centerIn: parent
                    text: ":" + root.timeParts.s
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.bold: true
                }
            }

            Text {
                text: "󰖛"
                color: RetroTokens.secondary
                font.family: RetroTokens.fontMono
                font.pixelSize: 16
            }
        }

        // Mechanical Flip Clock Tile Strip
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            spacing: RetroTokens.spaceSm

            FlipTile { digit: root.timeParts.h1 }
            FlipTile { digit: root.timeParts.h2 }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: RetroTokens.primary
                }
                Rectangle {
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: RetroTokens.primary
                }
            }

            FlipTile { digit: root.timeParts.m1 }
            FlipTile {
                digit: root.timeParts.m2
                cornerBadge: root.use24Hour ? "" : root.timeParts.ampm
            }
        }

        // Centered Uppercase Date Banner
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.dateBanner
            color: RetroTokens.textPrimary
            font.family: RetroTokens.fontHeadline
            font.pixelSize: RetroTokens.textHeadlineSm
            font.bold: true
            font.letterSpacing: 0.8
        }

        // Hairline Divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: RetroTokens.outlineVariant
        }

        // Footer Chips (TZ | 12H/24H & 1m/:ss | Monitor)
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Rectangle {
                implicitWidth: tzTxt.implicitWidth + 14
                implicitHeight: 24
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                Text {
                    id: tzTxt
                    anchors.centerIn: parent
                    text: "TZ: " + root.timezoneLabel
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.Medium
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                id: fmtBtn
                readonly property bool hovered: fmtMouse.containsMouse

                implicitWidth: fmtTxt.implicitWidth + 14
                implicitHeight: 24
                radius: RetroTokens.radiusSm
                color: fmtBtn.hovered ? RetroTokens.mustard : RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: fmtBtn.hovered ? RetroTokens.primary : RetroTokens.outline

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                Text {
                    id: fmtTxt
                    anchors.centerIn: parent
                    text: root.use24Hour ? "24H / 12h" : "12H / 24H"
                    color: fmtBtn.hovered ? RetroTokens.primary : RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: fmtMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle24HourRequested()
                }
            }

            Rectangle {
                id: secBtn
                readonly property bool hovered: secMouse.containsMouse

                implicitWidth: secTxt.implicitWidth + 12
                implicitHeight: 24
                radius: RetroTokens.radiusSm
                color: root.showSeconds
                    ? RetroTokens.stickyYellow
                    : (secBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                border.width: RetroTokens.borderHairline
                border.color: root.showSeconds ? RetroTokens.primary : RetroTokens.outlineVariant

                Text {
                    id: secTxt
                    anchors.centerIn: parent
                    text: root.showSeconds ? ":ss" : "1m"
                    color: root.showSeconds ? RetroTokens.primary : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: secMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleSecondsRequested()
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: root.monitorLabel
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textMonoSm
                font.weight: Font.Medium
            }
        }
    }
}
