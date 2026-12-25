pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../themes"
import "../services"

// Floating Cozy Retro Hyprland Workspace Indicator (1..5) for a single monitor.
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080` & `b_c._workspace_indicator_widget_states`
// - Warm ivory PaperCard capsule with monitor prefix (e.g. "eDP-1 | 1 2 3 4 5").
// - Distinct states: Active (espresso + mustard dot), Occupied (cream + caramel dot),
//   Empty (muted walnut), Hover/Focus (sticky-yellow + mustard highlight).
// - Purely event-driven via Hyprland 0.57 IPC / rawEvent (zero polling).
PaperCard {
    id: root

    required property var screen

    readonly property var hyprMonitor: root.screen ? Hyprland.monitorFor(root.screen) : null
    readonly property string monitorName: root.hyprMonitor ? root.hyprMonitor.name : (root.screen ? root.screen.name : "")
    readonly property bool monitorFocused: root.hyprMonitor ? root.hyprMonitor.focused : false
    readonly property int monitorActiveWsId: (root.hyprMonitor && root.hyprMonitor.activeWorkspace)
        ? root.hyprMonitor.activeWorkspace.id
        : -1
    readonly property int globalFocusedWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1

    // Event-driven revision counter bumped only on Hyprland workspace/window events
    property int _wsRevision: 0
    property int _pendingWsId: -1
    property string _pendingWsRelative: ""

    readonly property var workspaceIds: [1, 2, 3, 4, 5]

    elevated: true
    cardColor: RetroTokens.surfaceBright
    borderColor: root.monitorFocused ? RetroTokens.primaryContainer : RetroTokens.outline
    borderWidth: RetroTokens.borderCard
    cardRadius: 18
    contentPadding: 0

    implicitWidth: pillRow.implicitWidth + 16
    implicitHeight: 36

    function escapeLuaString(value) {
        return String(value || "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
    }

    function dispatchFocusMonitor() {
        if (root.monitorName.length === 0) {
            return;
        }
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ monitor = \"" + root.escapeLuaString(root.monitorName) + "\" })");
        } else {
            Hyprland.dispatch("focusmonitor " + root.monitorName);
        }
    }

    function dispatchWorkspaceId(wsId) {
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
        } else {
            Hyprland.dispatch("workspace " + wsId);
        }
    }

    function dispatchWorkspaceRelative(relArg) {
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + root.escapeLuaString(relArg) + "\" })");
        } else {
            Hyprland.dispatch("workspace " + relArg);
        }
    }

    function activateWorkspace(wsId) {
        const needMonitorFocus = root.monitorName.length > 0 && !root.monitorFocused;
        if (needMonitorFocus) {
            root.dispatchFocusMonitor();
            root._pendingWsId = wsId;
            root._pendingWsRelative = "";
            pendingDispatchTimer.restart();
        } else {
            pendingDispatchTimer.stop();
            root.dispatchWorkspaceId(wsId);
        }
    }

    function cycleMonitorWorkspace(deltaY) {
        const relArg = deltaY > 0 ? "m-1" : "m+1";
        const needMonitorFocus = root.monitorName.length > 0 && !root.monitorFocused;
        if (needMonitorFocus) {
            root.dispatchFocusMonitor();
            root._pendingWsId = -1;
            root._pendingWsRelative = relArg;
            pendingDispatchTimer.restart();
        } else {
            pendingDispatchTimer.stop();
            root.dispatchWorkspaceRelative(relArg);
        }
    }

    // One-shot ordering guard for cross-monitor clicks so monitor focus lands
    // before workspace dispatch across Hyprland IPC sockets (never polls).
    Timer {
        id: pendingDispatchTimer
        interval: 15
        repeat: false
        onTriggered: {
            if (root._pendingWsId > 0) {
                const wsId = root._pendingWsId;
                root._pendingWsId = -1;
                root.dispatchWorkspaceId(wsId);
            } else if (root._pendingWsRelative.length > 0) {
                const relArg = root._pendingWsRelative;
                root._pendingWsRelative = "";
                root.dispatchWorkspaceRelative(relArg);
            }
        }
    }

    function workspaceObject(wsId) {
        void root._wsRevision;
        const list = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === wsId) {
                return list[i];
            }
        }
        return null;
    }

    function isOccupied(wsId) {
        void root._wsRevision;
        const ws = root.workspaceObject(wsId);
        if (!ws) {
            return false;
        }
        if (ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0) {
            return true;
        }
        if (ws.lastIpcObject && typeof ws.lastIpcObject.windows === "number") {
            return ws.lastIpcObject.windows > 0;
        }
        const tops = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < tops.length; i++) {
            if (tops[i] && tops[i].workspace && tops[i].workspace.id === wsId) {
                return true;
            }
        }
        return false;
    }

    function isActiveOnOtherMonitor(wsId) {
        void root._wsRevision;
        const ws = root.workspaceObject(wsId);
        if (!ws || !ws.active || !ws.monitor) {
            return false;
        }
        return ws.monitor.name !== root.monitorName;
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event) {
                return;
            }
            const name = event.name || "";
            if (name === "workspace" || name === "workspacev2"
                || name === "focusedmon" || name === "focusedmonv2"
                || name === "createworkspace" || name === "createworkspacev2"
                || name === "destroyworkspace" || name === "destroyworkspacev2"
                || name === "moveworkspace" || name === "moveworkspacev2") {
                root._wsRevision++;
            } else if (name === "openwindow" || name === "closewindow"
                || name === "movewindow" || name === "movewindowv2") {
                Hyprland.refreshWorkspaces();
                root._wsRevision++;
            }
        }
    }

    // Scroll anywhere on the pill to cycle workspaces on this monitor
    WheelHandler {
        enabled: SettingsStore.workspaceScrollEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            if (event.angleDelta.y !== 0) {
                root.cycleMonitorWorkspace(event.angleDelta.y);
            }
        }
    }

    RowLayout {
        id: pillRow
        anchors.centerIn: parent
        spacing: RetroTokens.spaceXs

        // Monitor label prefix (e.g. "eDP-1" / "DP-1")
        Text {
            visible: SettingsStore.workspaceShowMonitorLabel && root.monitorName.length > 0
            text: root.monitorName
            color: root.monitorFocused ? RetroTokens.textPrimary : RetroTokens.textMuted
            font.family: RetroTokens.fontMono
            font.pixelSize: RetroTokens.textMonoSm
            font.weight: root.monitorFocused ? Font.DemiBold : Font.Medium
            Layout.leftMargin: 4
            Layout.rightMargin: 2
        }

        // Hairline vertical separator
        Rectangle {
            visible: SettingsStore.workspaceShowMonitorLabel && root.monitorName.length > 0
            Layout.preferredWidth: 1
            Layout.preferredHeight: 14
            Layout.rightMargin: 2
            color: RetroTokens.outlineVariant
        }

        // Workspaces 1..5
        Repeater {
            model: root.workspaceIds

            delegate: Rectangle {
                id: wsPill
                required property int modelData

                readonly property int wsId: modelData
                readonly property bool isActiveHere: root.monitorActiveWsId === wsId
                readonly property bool isFocusedActive: isActiveHere && (root.monitorFocused || root.globalFocusedWsId === wsId)
                readonly property bool isOtherMonitorActive: !isActiveHere && root.isActiveOnOtherMonitor(wsId)
                readonly property bool occupied: root.isOccupied(wsId)
                readonly property bool hovered: wsMouse.containsMouse
                readonly property bool showDot: isActiveHere || occupied || isOtherMonitorActive

                Layout.preferredHeight: 26
                Layout.preferredWidth: isActiveHere ? 38 : (showDot ? 32 : 26)
                radius: 13

                color: {
                    if (wsPill.isFocusedActive) return RetroTokens.primary;
                    if (wsPill.isActiveHere) return RetroTokens.primaryContainer;
                    if (wsPill.hovered) return RetroTokens.stickyYellow;
                    if (wsPill.occupied || wsPill.isOtherMonitorActive) return RetroTokens.surfaceContainer;
                    return "transparent";
                }

                border.width: {
                    if (wsPill.isActiveHere) return 0;
                    if (wsPill.hovered) return RetroTokens.borderHairline;
                    if (wsPill.occupied || wsPill.isOtherMonitorActive) return RetroTokens.borderHairline;
                    return 0;
                }

                border.color: {
                    if (wsPill.hovered) return RetroTokens.primary;
                    if (wsPill.isOtherMonitorActive) return RetroTokens.olive;
                    return RetroTokens.outlineVariant;
                }

                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: RetroTokens.durationState; easing.type: Easing.OutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: RetroTokens.durationState }
                }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        visible: wsPill.showDot
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: {
                            if (wsPill.isActiveHere) return RetroTokens.mustard;
                            if (wsPill.isOtherMonitorActive) return RetroTokens.olive;
                            return RetroTokens.caramel;
                        }
                    }

                    Text {
                        text: String(wsPill.wsId)
                        color: {
                            if (wsPill.isFocusedActive) return RetroTokens.textOnPrimary;
                            if (wsPill.isActiveHere) return RetroTokens.textOnPrimaryContainer;
                            if (wsPill.hovered) return RetroTokens.primary;
                            if (wsPill.occupied || wsPill.isOtherMonitorActive) return RetroTokens.textPrimary;
                            return RetroTokens.textMuted;
                        }
                        font.family: RetroTokens.fontMono
                        font.pixelSize: RetroTokens.textMonoSm
                        font.bold: wsPill.isActiveHere || wsPill.hovered || wsPill.occupied
                    }
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    z: 5
                    acceptedButtons: Qt.LeftButton
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activateWorkspace(wsPill.wsId)
                }
            }
        }
    }
}
