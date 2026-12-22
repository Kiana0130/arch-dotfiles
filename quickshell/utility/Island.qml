pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "../themes"
import "../services"

// =============================================================================
// Cozy Retro Planner — Floating Top Rail + Dynamic Island + Utility Center Shell
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080` & `d_e._dynamic_island_utility_center`
// - Per-monitor transparent 48px Floating Top Rail (exclusiveZone: 48) so tiled
//   and maximized windows (e.g. Brave tabs) sit cleanly underneath:
//     LEFT:   WorkspaceIndicator (Hyprland workspaces 1..5)
//     CENTER: Dynamic Island vintage ivory capsule
//     RIGHT:  SystemStatus (Wi-Fi, Bluetooth, Volume, Battery)
// - Expanding Dynamic Island drops a single lazy-loaded Utility Center overlay
//   right below the Top Rail (margins.top: 52, WlrLayer.Overlay, ExclusionMode.Ignore)
//   so opening never shifts tiled windows and leaves Workspaces/Status visible.
Scope {
    id: root

    property bool expanded: false
    property bool overlayVisible: false
    property bool visualExpanded: false
    property bool activeTabReady: false
    property string activeTab: "music"
    property var pinnedScreen: null

    // Ensure event-driven ScreenTimeService initializes at shell startup to listen to Hyprland IPC
    readonly property string _screenTimeBootBind: ScreenTimeService.currentDateKey
    readonly property int topRailHeight: 48
    readonly property int collapsedPillWidth: MusicService.isPlaying ? 328 : 238
    readonly property var activeScreen: root.pinnedScreen ? root.pinnedScreen : root.resolveFocusedScreen()
    readonly property string activeScreenName: (root.activeScreen && root.activeScreen.name) ? root.activeScreen.name : ""

    readonly property var utilityTabs: [
        { id: "music",         label: "Music",          glyph: "󰝚", source: "Music.qml" },
        { id: "search",        label: "Search",         glyph: "󰍉", source: "Search.qml" },
        { id: "files",         label: "File Shelf",     glyph: "󰉋", source: "FileShelf.qml" },
        { id: "wallpapers",    label: "Wallpapers",     glyph: "󰸉", source: "Wallpapers.qml" },
        { id: "tasks",         label: "Task Manager",   glyph: "󰍛", source: "TaskManager.qml" },
        { id: "screentime",    label: "Screen Time",    glyph: "󰥔", source: "ScreenTime.qml" },
        { id: "notifications", label: "Notifications",  glyph: "󰂚", source: "Notifications.qml" },
        { id: "controls",      label: "Quick Controls", glyph: "󰒓", source: "QuickControls.qml" }
    ]

    function currentTabSource() {
        for (let i = 0; i < root.utilityTabs.length; i++) {
            if (root.utilityTabs[i].id === root.activeTab) {
                return root.utilityTabs[i].source;
            }
        }
        return root.utilityTabs[0].source;
    }

    function activeTabIndex() {
        for (let i = 0; i < root.utilityTabs.length; i++) {
            if (root.utilityTabs[i].id === root.activeTab) {
                return i;
            }
        }
        return 0;
    }

    function stepTab(delta) {
        const count = root.utilityTabs.length;
        const nextIdx = (root.activeTabIndex() + delta + count) % count;
        root.activeTab = root.utilityTabs[nextIdx].id;
    }

    function selectTabByIndex(idx) {
        if (idx >= 0 && idx < root.utilityTabs.length) {
            root.activeTab = root.utilityTabs[idx].id;
        }
    }

    function formatHeaderClock(dateObj) {
        if (!dateObj || isNaN(dateObj.getTime())) {
            return "--:--";
        }
        let h = dateObj.getHours();
        const m = dateObj.getMinutes();
        const mm = m < 10 ? ("0" + m) : String(m);
        if (ClockStore.use24Hour) {
            const hh24 = h < 10 ? ("0" + h) : String(h);
            return hh24 + ":" + mm;
        }
        const suffix = h >= 12 ? " PM" : " AM";
        h = h % 12;
        if (h === 0) h = 12;
        const hh12 = h < 10 ? ("0" + h) : String(h);
        return hh12 + ":" + mm + suffix;
    }

    function resolveFocusedScreen() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return null;
        }
        const mon = Hyprland.focusedMonitor;
        if (mon && typeof mon.name === "string" && mon.name.length > 0) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === mon.name) {
                    return screens[i];
                }
            }
        }
        return screens[0];
    }

    function _openOnTarget(targetScr) {
        collapseHideTimer.stop();
        root.pinnedScreen = targetScr || null;
        root.overlayVisible = true;
        root.expanded = true;
        expandAnimTrigger.restart();
        shellContainer.forceActiveFocus();
    }

    function expand() {
        root._openOnTarget(null);
    }

    function openOnScreen(scr) {
        root._openOnTarget(scr);
    }

    function toggleOnScreen(scr) {
        if (root.expanded) {
            root.collapse();
        } else {
            root.openOnScreen(scr);
        }
    }

    function collapse() {
        expandAnimTrigger.stop();
        if (!root.expanded && !root.overlayVisible) {
            return;
        }
        root.expanded = false;
        root.visualExpanded = false;
        collapseHideTimer.restart();
    }

    function toggle() {
        if (root.expanded) {
            root.collapse();
        } else {
            root.expand();
        }
    }

    function openTab(tabId) {
        root.openTabOnScreen(tabId, null);
    }

    function openTabOnScreen(tabId, scr) {
        for (let i = 0; i < root.utilityTabs.length; i++) {
            if (root.utilityTabs[i].id === tabId) {
                root.activeTab = tabId;
                break;
            }
        }
        root._openOnTarget(scr);
    }

    // Minute-precision native clock active ONLY while expanded Utility Center is open
    SystemClock {
        id: headerClock
        enabled: root.expanded
        precision: SystemClock.Minutes
    }

    // Triggers next-frame smooth expansion inside fixed-size overlay surface
    Timer {
        id: expandAnimTrigger
        interval: 1
        repeat: false
        onTriggered: {
            if (root.expanded) {
                root.visualExpanded = true;
                shellContainer.forceActiveFocus();
            }
        }
    }

    // Hides overlay PanelWindow right after collapse animation finishes
    Timer {
        id: collapseHideTimer
        interval: 155
        repeat: false
        onTriggered: {
            if (!root.expanded) {
                root.overlayVisible = false;
                root.pinnedScreen = null;
            }
        }
    }

    // Hyprland shortcut IPC (preserved intact):
    //   qs ipc call island toggle|open|close|openTab <tabId>|status
    IpcHandler {
        target: "island"
        function toggle(): void { root.toggle(); }
        function open(): void { root.expand(); }
        function close(): void { root.collapse(); }
        function openTab(tabId: string): void { root.openTab(tabId); }
        function status(): string {
            return JSON.stringify({
                expanded: root.expanded,
                activeTab: root.activeTab,
                activeSource: root.expanded ? root.currentTabSource() : "",
                panelLoaded: expandedPanelLoader.item !== null,
                tabLoaded: expandedPanelLoader.item !== null && root.activeTabReady,
                musicPlaying: MusicService.isPlaying,
                musicHasPlayer: MusicService.hasPlayer,
                unreadNotifications: NotificationService.unreadCount,
                exclusiveZone: root.topRailHeight,
                topRailMonitors: Quickshell.screens ? Quickshell.screens.length : 0
            });
        }
    }

    // Phase 5 lightweight service IPC endpoints (preserved intact)
    IpcHandler {
        target: "fileshelf"
        function add(path: string, label: string): string {
            return FileShelfStore.addPath(path, label);
        }
        function remove(itemId: string): bool {
            return FileShelfStore.removeItem(itemId);
        }
        function check(): void {
            FileShelfStore.checkAvailability();
        }
        function status(): string {
            return JSON.stringify({
                loaded: FileShelfStore.loaded,
                corrupted: FileShelfStore.corrupted,
                count: FileShelfStore.items.length,
                items: FileShelfStore.items,
                availabilityMap: FileShelfStore.availabilityMap
            });
        }
    }

    IpcHandler {
        target: "screentime"
        function recordApp(appClass: string, seconds: int): void {
            ScreenTimeService.creditSeconds(appClass, seconds);
        }
        function focusClass(appClass: string): void {
            ScreenTimeService.handleActiveAppChanged(appClass);
        }
        function setPaused(paused: bool): void {
            ScreenTimeService.setPaused(paused);
        }
        function reset(): void {
            ScreenTimeService.resetToday();
        }
        function flush(): void {
            ScreenTimeService.flushPersistNow();
        }
        function status(): string {
            return JSON.stringify({
                loaded: ScreenTimeService.loaded,
                date: ScreenTimeService.currentDateKey,
                activeAppClass: ScreenTimeService.activeAppClass,
                trackingPaused: ScreenTimeService.trackingPaused,
                totalSeconds: ScreenTimeService.totalSeconds,
                apps: ScreenTimeService.appDurations
            });
        }
    }

    IpcHandler {
        target: "notifications"
        function toggleDnd(): void {
            NotificationService.toggleDnd();
        }
        function clear(): void {
            NotificationService.clearHistory();
        }
        function recordLocal(appName: string, summary: string, body: string, urgency: string): void {
            NotificationService.recordHistoryEntry(appName, summary, body, urgency, false);
        }
        // Privacy: returns counts & metadata only — never logs or dumps notification body text
        function status(): string {
            return JSON.stringify({
                loaded: NotificationService.loaded,
                dndEnabled: NotificationService.dndEnabled,
                unreadCount: NotificationService.unreadCount,
                historyCount: NotificationService.history.length,
                maxHistoryItems: NotificationService.maxHistoryItems,
                liveCount: NotificationService.liveNotifications.length
            });
        }
    }

    // =========================================================================
    // 1. Per-Monitor Cozy Retro Floating Top Rail (48px exclusive zone)
    // =========================================================================
    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: railWindow
            required property var modelData

            readonly property bool expandedOnThisMonitor: root.expanded
                && root.activeScreen !== null
                && railWindow.modelData !== null
                && root.activeScreen.name === railWindow.modelData.name

            screen: railWindow.modelData
            visible: true
            color: "transparent"
            implicitHeight: root.topRailHeight

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "arch-dotfiles-top-rail"
            WlrLayershell.exclusionMode: ExclusionMode.Normal
            WlrLayershell.exclusiveZone: root.topRailHeight
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.anchors {
                top: true
                left: true
                right: true
            }
            WlrLayershell.margins {
                top: 0
                bottom: 0
                left: 0
                right: 0
            }

            // Transparent horizontal floating rail (separate warm ivory capsules, no full-width bar)
            Item {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 5
                anchors.bottomMargin: 7

                // LEFT: Hyprland Workspace Indicator (1..5)
                WorkspaceIndicator {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    screen: railWindow.screen
                }

                // CENTER: Cozy Retro Dynamic Island Pill (primary visual focal point)
                PaperCard {
                    id: centerPill
                    readonly property bool hovered: pillMouse.containsMouse

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter

                    width: root.collapsedPillWidth
                    height: 36
                    elevated: true
                    cardColor: railWindow.expandedOnThisMonitor
                        ? RetroTokens.stickyCream
                        : (centerPill.hovered ? RetroTokens.surfaceContainerLow : RetroTokens.surfaceBright)
                    borderColor: (railWindow.expandedOnThisMonitor || centerPill.hovered)
                        ? RetroTokens.primary
                        : RetroTokens.primaryContainer
                    borderWidth: RetroTokens.borderCard
                    cardRadius: 18
                    contentPadding: 0

                    Behavior on width {
                        NumberAnimation { duration: RetroTokens.durationEnter; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 10
                        spacing: RetroTokens.spaceSm

                        // Circular retro vinyl / cover art medallion
                        Item {
                            id: artMedallion
                            readonly property bool hasLoadedArt: MusicService.trackArtUrl.length > 0
                                && artSourceImg.status === Image.Ready

                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24

                            onHasLoadedArtChanged: {
                                if (artMedallion.hasLoadedArt) {
                                    artCanvas.requestPaint();
                                }
                            }

                            // Square source image with PreserveAspectCrop; kept transparent so
                            // Canvas paints the true circular-clipped medallion (compatible with
                            // both QT_QUICK_BACKEND=software and GPU renderers, zero square corners).
                            Image {
                                id: artSourceImg
                                width: 24
                                height: 24
                                opacity: 0.0
                                source: MusicService.trackArtUrl
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(96, 96)
                                asynchronous: true
                                cache: true
                                onStatusChanged: artCanvas.requestPaint()
                                onSourceChanged: artCanvas.requestPaint()
                            }

                            // Fallback circular retro sunburst vinyl motif when artwork is absent/loading
                            Rectangle {
                                visible: !artMedallion.hasLoadedArt
                                anchors.fill: parent
                                radius: width * 0.5
                                color: RetroTokens.stickyYellow

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: RetroTokens.caramel
                                    border.width: 1
                                    border.color: RetroTokens.primary

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: RetroTokens.surfaceBright
                                    }
                                }
                            }

                            // True circular-clipped album artwork rendered event-driven on image load
                            Canvas {
                                id: artCanvas
                                anchors.fill: parent
                                visible: artMedallion.hasLoadedArt
                                antialiasing: true

                                onAvailableChanged: {
                                    if (available && artMedallion.hasLoadedArt) {
                                        requestPaint();
                                    }
                                }

                                onPaint: {
                                    const ctx = getContext("2d");
                                    if (!ctx) {
                                        return;
                                    }
                                    ctx.clearRect(0, 0, width, height);
                                    if (!artMedallion.hasLoadedArt) {
                                        return;
                                    }

                                    ctx.save();
                                    ctx.imageSmoothingEnabled = true;

                                    const cx = width * 0.5;
                                    const cy = height * 0.5;
                                    const r = Math.min(width, height) * 0.5 - 0.5;
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, 0, Math.PI * 2, false);
                                    ctx.closePath();
                                    ctx.clip();

                                    // Center-square PreserveAspectCrop from decoded source image
                                    const iw = artSourceImg.implicitWidth;
                                    const ih = artSourceImg.implicitHeight;
                                    if (iw > 0 && ih > 0) {
                                        const side = Math.min(iw, ih);
                                        const sx = (iw - side) * 0.5;
                                        const sy = (ih - side) * 0.5;
                                        ctx.drawImage(artSourceImg, sx, sy, side, side, 0, 0, width, height);
                                    } else {
                                        ctx.drawImage(artSourceImg, 0, 0, width, height);
                                    }

                                    ctx.restore();
                                }
                            }

                            // Crisp circular espresso frame ring on top of both artwork and fallback
                            Rectangle {
                                anchors.fill: parent
                                z: 2
                                radius: width * 0.5
                                color: "transparent"
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.primary
                            }
                        }

                        // Live status dot (olive when playing, mustard when ready/expanded)
                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            radius: 3.5
                            color: MusicService.isPlaying ? RetroTokens.olive : RetroTokens.mustard
                            border.width: MusicService.isPlaying ? 0 : 1
                            border.color: RetroTokens.primary
                        }

                        // Track summary or Utility Center label
                        Text {
                            text: MusicService.isPlaying ? MusicService.pillSummary : "Utility Center"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: RetroTokens.textLabelMd
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Subtle vertical hairline divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: RetroTokens.outlineVariant
                        }

                        // Compact analog EQ glyph when playing or expand chevron when idle
                        Text {
                            text: MusicService.isPlaying
                                ? "󰝚"
                                : (railWindow.expandedOnThisMonitor ? "󰅃" : "󰅀")
                            color: MusicService.isPlaying ? RetroTokens.caramel : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 13
                        }

                        // Mustard unread notification counter pill
                        Rectangle {
                            visible: NotificationService.unreadCount > 0
                            implicitWidth: Math.max(20, unreadTxt.implicitWidth + 8)
                            implicitHeight: 20
                            radius: 10
                            color: NotificationService.dndEnabled
                                ? RetroTokens.surfaceContainer
                                : RetroTokens.mustard
                            border.width: RetroTokens.borderHairline
                            border.color: NotificationService.dndEnabled
                                ? RetroTokens.outlineVariant
                                : RetroTokens.primary

                            Text {
                                id: unreadTxt
                                anchors.centerIn: parent
                                text: NotificationService.unreadCount > 99 ? "99+" : String(NotificationService.unreadCount)
                                color: NotificationService.dndEnabled ? RetroTokens.textMuted : RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleOnScreen(railWindow.screen)
                    }
                }

                // RIGHT: System Status (Wi-Fi, Bluetooth, Volume, Battery)
                SystemStatus {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    onOpenControlsRequested: root.openTabOnScreen("controls", railWindow.screen)
                }
            }
        }
    }

    // =========================================================================
    // 2. Single Expanded Dynamic Island Overlay (Drops Below Top Rail)
    // =========================================================================
    PanelWindow {
        id: expandedWindow

        screen: root.activeScreen
        visible: root.overlayVisible
        color: "transparent"

        // Fixed Wayland surface size while open to avoid per-frame buffer reallocation
        // under QT_QUICK_BACKEND=software; inner PaperCard animates smoothly.
        implicitWidth: 840
        implicitHeight: 520

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "arch-dotfiles-island"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.expanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.anchors {
            top: true
        }
        WlrLayershell.margins {
            top: 52
        }

        // Close on outside click without a fullscreen input-blocking overlay
        HyprlandFocusGrab {
            id: focusGrab
            windows: [expandedWindow]
            active: root.expanded
            onCleared: root.collapse()
        }

        // Smooth drop-and-expand Cozy Retro PaperCard below the Top Rail pill
        PaperCard {
            id: shellContainer
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 2

            width: root.visualExpanded ? 824 : root.collapsedPillWidth
            height: root.visualExpanded ? 504 : 44
            opacity: root.visualExpanded ? 1.0 : 0.0
            elevated: true
            cardColor: RetroTokens.surfaceBright
            borderColor: RetroTokens.primaryContainer
            borderWidth: RetroTokens.borderCard
            cardRadius: RetroTokens.radiusXl
            contentPadding: RetroTokens.spaceLg

            Behavior on width {
                NumberAnimation { duration: RetroTokens.durationEnter; easing.type: Easing.OutCubic }
            }
            Behavior on height {
                NumberAnimation { duration: RetroTokens.durationEnter; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: RetroTokens.durationExit }
            }

            focus: root.expanded
            Keys.onEscapePressed: root.collapse()
            Keys.onPressed: function(event) {
                if (event.modifiers & Qt.ControlModifier) {
                    if (event.key === Qt.Key_Tab) {
                        root.stepTab(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Backtab) {
                        root.stepTab(-1);
                        event.accepted = true;
                    } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_8) {
                        root.selectTabByIndex(event.key - Qt.Key_1);
                        event.accepted = true;
                    }
                } else if (event.modifiers & Qt.AltModifier) {
                    if (event.key === Qt.Key_Right) {
                        root.stepTab(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Left) {
                        root.stepTab(-1);
                        event.accepted = true;
                    }
                }
            }

            // Expanded panel: NOT instantiated while collapsed (Loader.active === false)
            Loader {
                id: expandedPanelLoader
                anchors.fill: parent
                active: root.expanded
                sourceComponent: expandedPanelComponent
            }

            Component {
                id: expandedPanelComponent

                Item {
                    id: expandedPanelRoot
                    readonly property bool tabReady: activeTabLoader.status === Loader.Ready && activeTabLoader.item !== null
                    onTabReadyChanged: root.activeTabReady = tabReady
                    Component.onCompleted: root.activeTabReady = tabReady
                    Component.onDestruction: root.activeTabReady = false

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: RetroTokens.spaceMd

                        // --- Cozy Retro Utility Center Header ---
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: RetroTokens.spaceSm

                            // Mustard indicator dot
                            Rectangle {
                                Layout.preferredWidth: 10
                                Layout.preferredHeight: 10
                                radius: 5
                                color: RetroTokens.mustard
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.primary
                            }

                            Text {
                                text: "UTILITY CENTER"
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontHeadline
                                font.pixelSize: RetroTokens.textHeadlineMd
                                font.bold: true
                                font.letterSpacing: 0.4
                            }

                            // Subtle monitor chip ("Quickshell • eDP-1")
                            Rectangle {
                                implicitWidth: monBadgeTxt.implicitWidth + 12
                                implicitHeight: 22
                                radius: RetroTokens.radiusSm
                                color: RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: RetroTokens.outlineVariant

                                Text {
                                    id: monBadgeTxt
                                    anchors.centerIn: parent
                                    text: root.activeScreenName.length > 0
                                        ? ("Quickshell • " + root.activeScreenName)
                                        : "Quickshell"
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: RetroTokens.textMonoSm
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Header time readout (minute-precision, active only when open)
                            Text {
                                text: root.formatHeaderClock(headerClock.date)
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoMd
                                font.weight: Font.DemiBold
                            }

                            // Collapse pill button
                            Rectangle {
                                id: collapseBtn
                                readonly property bool hovered: collapseMouse.containsMouse

                                implicitWidth: collapseRow.implicitWidth + 18
                                implicitHeight: 28
                                radius: 14
                                color: collapseBtn.hovered ? RetroTokens.mustard : RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: collapseBtn.hovered ? RetroTokens.primary : RetroTokens.outline

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                                RowLayout {
                                    id: collapseRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "󰅃"
                                        color: collapseBtn.hovered ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        text: "Collapse"
                                        color: collapseBtn.hovered ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: RetroTokens.textLabelMd
                                        font.weight: Font.DemiBold
                                    }
                                }

                                MouseArea {
                                    id: collapseMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.collapse()
                                }
                            }
                        }

                        // --- 4x2 Vintage Navigation Tab Grid (8 Utility Modules) ---
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: tabGrid.implicitHeight + 8
                            radius: RetroTokens.radiusMd
                            color: RetroTokens.surfaceContainer
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.outline

                            GridLayout {
                                id: tabGrid
                                anchors.fill: parent
                                anchors.margins: 4
                                columns: 4
                                columnSpacing: 4
                                rowSpacing: 4

                                Repeater {
                                    model: root.utilityTabs

                                    delegate: Rectangle {
                                        id: tabChip
                                        required property var modelData
                                        readonly property bool selected: root.activeTab === modelData.id
                                        readonly property bool hovered: tabMouse.containsMouse

                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 30
                                        radius: RetroTokens.radiusDefault
                                        color: tabChip.selected
                                            ? RetroTokens.mustard
                                            : (tabChip.hovered ? RetroTokens.surfaceBright : "transparent")
                                        border.width: tabChip.selected ? RetroTokens.borderHairline : 0
                                        border.color: RetroTokens.primary

                                        Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Text {
                                                text: tabChip.modelData.glyph
                                                color: tabChip.selected
                                                    ? RetroTokens.primary
                                                    : (tabChip.hovered ? RetroTokens.primary : RetroTokens.textMuted)
                                                font.family: RetroTokens.fontMono
                                                font.pixelSize: 12
                                            }

                                            Text {
                                                text: tabChip.modelData.label
                                                color: tabChip.selected
                                                    ? RetroTokens.primary
                                                    : (tabChip.hovered ? RetroTokens.primary : RetroTokens.textMuted)
                                                font.family: RetroTokens.fontLabel
                                                font.pixelSize: RetroTokens.textLabelMd
                                                font.bold: tabChip.selected
                                            }
                                        }

                                        MouseArea {
                                            id: tabMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.activeTab = tabChip.modelData.id
                                        }
                                    }
                                }
                            }
                        }

                        // --- Active Tab Content Container (Strict Lazy Loading) ---
                        // Only the active tab QML module is instantiated; switching tabs
                        // immediately unloads the previous utility module.
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: RetroTokens.radiusMd
                            color: RetroTokens.surfaceContainerLow
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.outline
                            clip: true

                            Loader {
                                id: activeTabLoader
                                anchors.fill: parent
                                active: root.expanded
                                source: root.expanded ? Qt.resolvedUrl(root.currentTabSource()) : ""
                            }

                            Connections {
                                target: activeTabLoader.item
                                ignoreUnknownSignals: true
                                function onRequestClose() {
                                    root.collapse();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
