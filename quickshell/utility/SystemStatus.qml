pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// Floating Cozy Retro System Status capsule (Wi-Fi, Bluetooth, Volume, Battery)
// for the top-right of each monitor's Floating Top Rail.
// Reuses shared event-driven SystemStatusService (zero new polling or daemons).
PaperCard {
    id: root

    signal openControlsRequested()

    readonly property string volumeIcon: {
        if (SystemStatusService.audioMuted || SystemStatusService.volumePercent === 0) {
            return "󰖁";
        }
        if (SystemStatusService.volumePercent <= 30) {
            return "󰕿";
        }
        if (SystemStatusService.volumePercent <= 70) {
            return "󰖀";
        }
        return "󰕾";
    }

    readonly property string networkIcon: {
        if (SystemStatusService.wiredConnected) {
            return "󰈀";
        }
        if (!SystemStatusService.nativeNetworkReady || !SystemStatusService.wifiEnabled) {
            return "󰤭";
        }
        if (!SystemStatusService.wifiConnected) {
            return "󰤯";
        }
        if (SystemStatusService.wifiSignalPercent >= 70) {
            return "󰤨";
        }
        if (SystemStatusService.wifiSignalPercent >= 40) {
            return "󰤥";
        }
        return "󰤢";
    }

    readonly property string networkShortText: {
        if (SystemStatusService.wiredConnected) return "LAN";
        if (!SystemStatusService.nativeNetworkReady || !SystemStatusService.wifiEnabled) return "Off";
        if (SystemStatusService.wifiConnected) return "Wi-Fi";
        return "...";
    }

    readonly property string bluetoothIcon: {
        if (!SystemStatusService.bluetoothAvailable || !SystemStatusService.bluetoothEnabled) {
            return "󰂲";
        }
        return SystemStatusService.btConnectedCount > 0 ? "󰂱" : "󰂯";
    }

    readonly property string batteryIcon: {
        if (SystemStatusService.batteryCharging) {
            return "󰂄";
        }
        const pct = SystemStatusService.batteryPercent;
        if (pct >= 95) return "󰁹";
        if (pct >= 75) return "󰂁";
        if (pct >= 50) return "󰁿";
        if (pct >= 25) return "󰁼";
        return "󰁺";
    }

    elevated: true
    cardColor: RetroTokens.surfaceBright
    borderColor: RetroTokens.primaryContainer
    borderWidth: RetroTokens.borderCard
    cardRadius: 18
    contentPadding: 0

    implicitWidth: statusRow.implicitWidth + 16
    implicitHeight: 36

    RowLayout {
        id: statusRow
        anchors.centerIn: parent
        spacing: RetroTokens.spaceXs

        // --- Wi-Fi / Network Chip ---
        Rectangle {
            id: netChip
            readonly property bool hovered: netMouse.containsMouse
            readonly property bool active: SystemStatusService.wiredConnected || SystemStatusService.wifiConnected

            Layout.preferredHeight: 26
            implicitWidth: netContent.implicitWidth + 12
            radius: 13
            color: netChip.hovered ? RetroTokens.stickyYellow : "transparent"
            border.width: netChip.hovered ? RetroTokens.borderHairline : 0
            border.color: RetroTokens.primary

            Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

            RowLayout {
                id: netContent
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: root.networkIcon
                    color: netChip.active ? RetroTokens.secondary : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 13
                }

                Text {
                    text: root.networkShortText
                    color: netChip.active ? RetroTokens.textPrimary : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: netChip.active ? Font.DemiBold : Font.Medium
                }
            }

            MouseArea {
                id: netMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        SystemStatusService.toggleWifi();
                    } else {
                        root.openControlsRequested();
                    }
                }
            }
        }

        // --- Bluetooth Chip ---
        Rectangle {
            id: btChip
            readonly property bool hovered: btMouse.containsMouse
            readonly property bool active: SystemStatusService.bluetoothEnabled

            Layout.preferredHeight: 26
            implicitWidth: btContent.implicitWidth + 10
            radius: 13
            color: btChip.hovered
                ? RetroTokens.stickyYellow
                : (btChip.active && SystemStatusService.btConnectedCount > 0 ? RetroTokens.surfaceContainer : "transparent")
            border.width: btChip.hovered ? RetroTokens.borderHairline : 0
            border.color: RetroTokens.primary

            Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

            RowLayout {
                id: btContent
                anchors.centerIn: parent
                spacing: 3

                Text {
                    text: root.bluetoothIcon
                    color: btChip.active ? RetroTokens.caramel : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 13
                }

                Text {
                    visible: btChip.active && SystemStatusService.btConnectedCount > 0
                    text: String(SystemStatusService.btConnectedCount)
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            MouseArea {
                id: btMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        SystemStatusService.toggleBluetooth();
                    } else {
                        root.openControlsRequested();
                    }
                }
            }
        }

        // Subtle warm hairline divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            color: RetroTokens.outlineVariant
        }

        // --- Volume Chip ---
        Rectangle {
            id: volChip
            readonly property bool hovered: volMouse.containsMouse

            Layout.preferredHeight: 26
            implicitWidth: volContent.implicitWidth + 12
            radius: 13
            color: volChip.hovered
                ? RetroTokens.stickyYellow
                : (SystemStatusService.audioMuted ? RetroTokens.errorContainer : "transparent")
            border.width: volChip.hovered ? RetroTokens.borderHairline : 0
            border.color: RetroTokens.primary

            Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

            RowLayout {
                id: volContent
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: root.volumeIcon
                    color: SystemStatusService.audioMuted ? RetroTokens.error : RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 13
                }

                Text {
                    text: SystemStatusService.audioMuted ? "Mute" : (SystemStatusService.volumePercent + "%")
                    color: SystemStatusService.audioMuted ? RetroTokens.error : RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.DemiBold
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function(event) {
                    SystemStatusService.adjustVolume(event.angleDelta.y > 0 ? 5 : -5);
                }
            }

            MouseArea {
                id: volMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        SystemStatusService.toggleMute();
                    } else {
                        root.openControlsRequested();
                    }
                }
            }
        }

        // Subtle divider before battery
        Rectangle {
            visible: SystemStatusService.batteryPresent
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            color: RetroTokens.outlineVariant
        }

        // --- Battery Chip ---
        Rectangle {
            id: batChip
            visible: SystemStatusService.batteryPresent
            readonly property bool hovered: batMouse.containsMouse

            Layout.preferredHeight: 26
            implicitWidth: batContent.implicitWidth + 12
            radius: 13
            color: {
                if (batChip.hovered) return RetroTokens.stickyYellow;
                if (SystemStatusService.batteryLow) return RetroTokens.errorContainer;
                return "transparent";
            }
            border.width: batChip.hovered ? RetroTokens.borderHairline : 0
            border.color: RetroTokens.primary

            Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

            RowLayout {
                id: batContent
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: root.batteryIcon
                    color: {
                        if (SystemStatusService.batteryLow) return RetroTokens.error;
                        if (SystemStatusService.batteryCharging || SystemStatusService.batteryFull) return RetroTokens.success;
                        return RetroTokens.success;
                    }
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 13
                }

                Text {
                    text: SystemStatusService.batteryPercent >= 0
                        ? (SystemStatusService.batteryPercent + "%")
                        : "--"
                    color: SystemStatusService.batteryLow ? RetroTokens.error : RetroTokens.success
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textMonoSm
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: batMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openControlsRequested()
            }
        }
    }
}
