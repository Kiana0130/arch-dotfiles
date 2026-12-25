pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../themes"

// =============================================================================
// POWER MENU — LIGHTWEIGHT COZY RETRO SESSION & POWER OVERLAY (Super + X)
// =============================================================================
// - Strictly lazy-loaded inside Dynamic Island (0 idle RAM when closed).
// - Zero polling, zero background daemon, zero GPU blur.
// - Instant keyboard navigation: Left/Right/Tab to choose, Enter to confirm,
//   Esc to cancel/close. Destructive actions require a 2nd Enter or click.
FocusScope {
    id: root

    signal requestClose()

    property int selectedIndex: 4 // Default focus on Shutdown? No: safe default on Lock (0), easy arrow to Shutdown
    property string pendingConfirmId: ""

    readonly property var actions: [
        { id: "lock",     label: "Lock",     glyph: "󰌾", hint: "Screen lock",      destructive: false, keyHint: "1" },
        { id: "suspend",  label: "Suspend",  glyph: "󰤄", hint: "Sleep to RAM",     destructive: true,  keyHint: "2" },
        { id: "logout",   label: "Logout",   glyph: "󰍃", hint: "Exit Hyprland",    destructive: true,  keyHint: "3" },
        { id: "reboot",   label: "Reboot",   glyph: "󰜉", hint: "Restart system",   destructive: true,  keyHint: "4" },
        { id: "shutdown", label: "Shutdown", glyph: "󰐥", hint: "Power off laptop", destructive: true,  keyHint: "5" }
    ]

    function selectedAction() {
        if (root.selectedIndex >= 0 && root.selectedIndex < root.actions.length) {
            return root.actions[root.selectedIndex];
        }
        return root.actions[0];
    }

    function actionById(actionId) {
        for (let i = 0; i < root.actions.length; i++) {
            if (root.actions[i].id === actionId) {
                return root.actions[i];
            }
        }
        return null;
    }

    function executeAction(actionId) {
        root.pendingConfirmId = "";
        root.requestClose();

        if (actionId === "lock") {
            Quickshell.execDetached(["hyprlock"]);
        } else if (actionId === "suspend") {
            Quickshell.execDetached(["systemctl", "suspend"]);
        } else if (actionId === "logout") {
            if (Hyprland.usingLua) {
                Hyprland.dispatch("hl.dsp.exit()");
            } else {
                Hyprland.dispatch("exit");
            }
        } else if (actionId === "reboot") {
            Quickshell.execDetached(["systemctl", "reboot"]);
        } else if (actionId === "shutdown") {
            Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }

    function triggerAction(actionId) {
        const act = root.actionById(actionId);
        if (!act) {
            return;
        }
        if (!act.destructive) {
            root.executeAction(act.id);
            return;
        }
        if (root.pendingConfirmId === act.id) {
            root.executeAction(act.id);
        } else {
            root.pendingConfirmId = act.id;
        }
    }

    function selectIndex(idx) {
        const count = root.actions.length;
        root.selectedIndex = (idx + count) % count;
        const cur = root.selectedAction();
        if (root.pendingConfirmId.length > 0 && cur && root.pendingConfirmId !== cur.id) {
            root.pendingConfirmId = "";
        }
    }

    Component.onCompleted: {
        root.selectedIndex = 0;
        root.pendingConfirmId = "";
        keyHost.forceActiveFocus();
        focusEnsureTimer.restart();
    }

    Timer {
        id: focusEnsureTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (root.visible && !keyHost.activeFocus) {
                keyHost.forceActiveFocus();
            }
        }
    }

    Item {
        id: keyHost
        anchors.fill: parent
        focus: true

        Keys.onLeftPressed: function(event) {
            root.selectIndex(root.selectedIndex - 1);
            event.accepted = true;
        }
        Keys.onRightPressed: function(event) {
            root.selectIndex(root.selectedIndex + 1);
            event.accepted = true;
        }
        Keys.onTabPressed: function(event) {
            root.selectIndex(root.selectedIndex + 1);
            event.accepted = true;
        }
        Keys.onBacktabPressed: function(event) {
            root.selectIndex(root.selectedIndex - 1);
            event.accepted = true;
        }
        Keys.onReturnPressed: function(event) {
            root.triggerAction(root.selectedAction().id);
            event.accepted = true;
        }
        Keys.onEnterPressed: function(event) {
            root.triggerAction(root.selectedAction().id);
            event.accepted = true;
        }
        Keys.onSpacePressed: function(event) {
            root.triggerAction(root.selectedAction().id);
            event.accepted = true;
        }
        Keys.onEscapePressed: function(event) {
            if (root.pendingConfirmId.length > 0) {
                root.pendingConfirmId = "";
            } else {
                root.requestClose();
            }
            event.accepted = true;
        }
        Keys.onPressed: function(event) {
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_5) {
                const idx = event.key - Qt.Key_1;
                root.selectIndex(idx);
                root.triggerAction(root.actions[idx].id);
                event.accepted = true;
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceLg
        spacing: RetroTokens.spaceMd

        // --- Header ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "󰐥"
                color: RetroTokens.terracotta
                font.family: RetroTokens.fontMono
                font.pixelSize: 16
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "SESSION & POWER"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                    font.letterSpacing: 0.4
                }

                Text {
                    text: "Use ← → or keys 1–5, press Enter to select, Esc to cancel."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                }
            }

            Rectangle {
                implicitWidth: scBadgeTxt.implicitWidth + 12
                implicitHeight: 22
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                Text {
                    id: scBadgeTxt
                    anchors.centerIn: parent
                    text: "Super + X"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }

        // --- 5 Cozy Retro Tactile Action Cards ---
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm

            Repeater {
                model: root.actions

                delegate: Rectangle {
                    id: actionCard
                    required property var modelData
                    required property int index

                    readonly property bool selected: root.selectedIndex === index
                    readonly property bool confirming: root.pendingConfirmId === modelData.id
                    readonly property bool hovered: cardMouse.containsMouse
                    readonly property bool isDanger: modelData.id === "shutdown" || modelData.id === "reboot"

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.maximumHeight: 168
                    radius: RetroTokens.radiusMd
                    color: {
                        if (actionCard.confirming) return actionCard.isDanger ? RetroTokens.errorContainer : RetroTokens.mustard;
                        if (actionCard.selected) return RetroTokens.stickyYellow;
                        if (actionCard.hovered) return RetroTokens.stickyCream;
                        return RetroTokens.surfaceBright;
                    }
                    border.width: (actionCard.selected || actionCard.confirming) ? RetroTokens.borderCard : RetroTokens.borderHairline
                    border.color: {
                        if (actionCard.confirming && actionCard.isDanger) return RetroTokens.error;
                        if (actionCard.selected || actionCard.confirming || actionCard.hovered) return RetroTokens.primary;
                        return RetroTokens.outline;
                    }

                    Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                    // Number shortcut badge (1..5)
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 8
                        width: 18
                        height: 18
                        radius: 4
                        color: actionCard.selected ? RetroTokens.primary : RetroTokens.surfaceContainer
                        border.width: 1
                        border.color: actionCard.selected ? RetroTokens.primary : RetroTokens.outlineVariant

                        Text {
                            anchors.centerIn: parent
                            text: actionCard.modelData.keyHint
                            color: actionCard.selected ? RetroTokens.textOnPrimary : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 48
                            height: 48
                            radius: 24
                            color: {
                                if (actionCard.confirming && actionCard.isDanger) return RetroTokens.error;
                                if (actionCard.selected) return RetroTokens.primary;
                                return RetroTokens.surfaceContainer;
                            }
                            border.width: RetroTokens.borderHairline
                            border.color: (actionCard.confirming && actionCard.isDanger) ? RetroTokens.error : RetroTokens.primary

                            Text {
                                anchors.centerIn: parent
                                text: actionCard.modelData.glyph
                                color: {
                                    if (actionCard.confirming && actionCard.isDanger) return RetroTokens.textOnError;
                                    if (actionCard.selected) return RetroTokens.mustard;
                                    return actionCard.isDanger ? RetroTokens.terracotta : RetroTokens.primary;
                                }
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 22
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: actionCard.modelData.label
                            color: (actionCard.confirming && actionCard.isDanger) ? RetroTokens.error : RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: RetroTokens.textTitleMd
                            font.bold: true
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: actionCard.confirming ? "Click / Enter again" : actionCard.modelData.hint
                            color: (actionCard.confirming && actionCard.isDanger) ? RetroTokens.error : RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: 10
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectIndex(actionCard.index)
                        onClicked: {
                            root.selectIndex(actionCard.index);
                            root.triggerAction(actionCard.modelData.id);
                        }
                    }
                }
            }
        }

        // --- Confirmation Banner (Shown ONLY when a destructive action is armed) ---
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 44
            radius: RetroTokens.radiusSm
            color: root.pendingConfirmId.length > 0 ? RetroTokens.errorContainer : RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: root.pendingConfirmId.length > 0 ? RetroTokens.error : RetroTokens.outlineVariant

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: RetroTokens.spaceSm

                Text {
                    Layout.fillWidth: true
                    readonly property var armedAct: root.actionById(root.pendingConfirmId)
                    text: armedAct
                        ? ("Confirm " + armedAct.label + "? Press Enter again or click Confirm to proceed.")
                        : "Tip: Lock runs immediately; Suspend, Logout, Reboot, and Shutdown ask for confirmation."
                    color: root.pendingConfirmId.length > 0 ? RetroTokens.textOnErrorContainer : RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    font.bold: root.pendingConfirmId.length > 0
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: root.pendingConfirmId.length > 0
                    implicitWidth: cancelTxt.implicitWidth + 16
                    implicitHeight: 26
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.surfaceBright
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.outline

                    Text {
                        id: cancelTxt
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 11
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pendingConfirmId = ""
                    }
                }

                Rectangle {
                    visible: root.pendingConfirmId.length > 0
                    implicitWidth: confirmTxt.implicitWidth + 18
                    implicitHeight: 26
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.error
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.primary

                    Text {
                        id: confirmTxt
                        anchors.centerIn: parent
                        text: "Confirm"
                        color: RetroTokens.textOnError
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.executeAction(root.pendingConfirmId)
                    }
                }
            }
        }
    }
}
