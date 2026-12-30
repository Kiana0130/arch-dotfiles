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
    property bool keepOpen: false
    property bool overlayVisible: false
    property bool visualExpanded: false
    property bool activeTabReady: false
    property bool widgetsManagerOpen: false
    property bool clipboardOpen: false
    property bool settingsOpen: false
    property bool powerMenuOpen: false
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
        root.widgetsManagerOpen = false;
        root.clipboardOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = false;
        const count = root.utilityTabs.length;
        const nextIdx = (root.activeTabIndex() + delta + count) % count;
        root.activeTab = root.utilityTabs[nextIdx].id;
    }

    function selectTabByIndex(idx) {
        if (idx >= 0 && idx < root.utilityTabs.length) {
            root.widgetsManagerOpen = false;
            root.clipboardOpen = false;
            root.settingsOpen = false;
            root.powerMenuOpen = false;
            root.activeTab = root.utilityTabs[idx].id;
        }
    }

    function formatHeaderClock(dateObj, use24) {
        if (!dateObj || isNaN(dateObj.getTime())) {
            return "--:--";
        }
        const is24 = (use24 !== undefined) ? use24 : ClockStore.use24Hour;
        let h = dateObj.getHours();
        const m = dateObj.getMinutes();
        const mm = m < 10 ? ("0" + m) : String(m);
        if (is24) {
            const hh24 = h < 10 ? ("0" + h) : String(h);
            return hh24 + ":" + mm;
        }
        const suffix = h >= 12 ? " PM" : " AM";
        h = h % 12;
        if (h === 0) h = 12;
        const hh12 = h < 10 ? ("0" + h) : String(h);
        return hh12 + ":" + mm + suffix;
    }

    function formatRailDate(dateObj) {
        if (!dateObj || isNaN(dateObj.getTime())) {
            return "---, --- --";
        }
        const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return days[dateObj.getDay()] + ", " + months[dateObj.getMonth()] + " " + dateObj.getDate();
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
            if (root.keepOpen) {
                return;
            }
            root.collapse(false);
        } else {
            root.openOnScreen(scr);
        }
    }

    function collapse(force) {
        if (root.keepOpen && force !== true) {
            return;
        }
        root.keepOpen = false;
        expandAnimTrigger.stop();
        root.widgetsManagerOpen = false;
        root.clipboardOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = false;
        if (!root.expanded && !root.overlayVisible) {
            return;
        }
        root.expanded = false;
        root.visualExpanded = false;
        collapseHideTimer.restart();
    }

    function toggle() {
        if (root.expanded) {
            if (root.keepOpen) {
                return;
            }
            root.collapse(false);
        } else {
            root.expand();
        }
    }

    function openTab(tabId) {
        root.openTabOnScreen(tabId, null);
    }

    function openTabOnScreen(tabId, scr) {
        root.widgetsManagerOpen = false;
        root.clipboardOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = false;
        for (let i = 0; i < root.utilityTabs.length; i++) {
            if (root.utilityTabs[i].id === tabId) {
                root.activeTab = tabId;
                break;
            }
        }
        root._openOnTarget(scr);
    }

    function openWidgetsManagerOnScreen(scr) {
        root.clipboardOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = false;
        root.widgetsManagerOpen = true;
        root._openOnTarget(scr);
    }

    function openClipboardOnScreen(scr) {
        root.widgetsManagerOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = false;
        root.clipboardOpen = true;
        root._openOnTarget(scr);
    }

    function toggleClipboardOnScreen(scr) {
        if (root.expanded && root.clipboardOpen) {
            root.collapse(false);
        } else {
            root.openClipboardOnScreen(scr);
        }
    }

    function openSettingsOnScreen(scr) {
        root.widgetsManagerOpen = false;
        root.clipboardOpen = false;
        root.powerMenuOpen = false;
        root.settingsOpen = true;
        root._openOnTarget(scr);
    }

    function toggleSettingsOnScreen(scr) {
        if (root.expanded && root.settingsOpen) {
            root.collapse(false);
        } else {
            root.openSettingsOnScreen(scr);
        }
    }

    function openPowerOnScreen(scr) {
        root.widgetsManagerOpen = false;
        root.clipboardOpen = false;
        root.settingsOpen = false;
        root.powerMenuOpen = true;
        root._openOnTarget(scr);
    }

    function togglePowerOnScreen(scr) {
        if (root.expanded && root.powerMenuOpen) {
            root.collapse(false);
        } else {
            root.openPowerOnScreen(scr);
        }
    }

    // Single minute-precision native clock shared by Top Rail & Utility Center header (zero polling)
    SystemClock {
        id: headerClock
        enabled: SettingsStore.topRailVisible || root.expanded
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
                if (root.widgetsManagerOpen) {
                    shellContainer.forceActiveFocus();
                } else {
                    expandedPanelLoader.forceActiveFocus();
                }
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
    //   qs ipc call island toggle|open|close|openTab <tabId>|openClipboard|toggleClipboard|openSettings|toggleSettings|openPower|togglePower|status
    IpcHandler {
        target: "island"
        function toggle(): void { root.toggle(); }
        function open(): void { root.expand(); }
        function close(): void { root.collapse(true); }
        function togglePin(): void { root.keepOpen = !root.keepOpen; }
        function openTab(tabId: string): void { root.openTab(tabId); }
        function openClipboard(): void { root.openClipboardOnScreen(null); }
        function toggleClipboard(): void { root.toggleClipboardOnScreen(null); }
        function openSettings(): void { root.openSettingsOnScreen(null); }
        function toggleSettings(): void { root.toggleSettingsOnScreen(null); }
        function openPower(): void { root.openPowerOnScreen(null); }
        function togglePower(): void { root.togglePowerOnScreen(null); }
        function status(): string {
            return JSON.stringify({
                expanded: root.expanded,
                keepOpen: root.keepOpen,
                clipboardOpen: root.clipboardOpen,
                settingsOpen: root.settingsOpen,
                powerMenuOpen: root.powerMenuOpen,
                widgetsManagerOpen: root.widgetsManagerOpen,
                activeTab: root.activeTab,
                activeSource: root.expanded
                    ? (root.powerMenuOpen
                        ? "PowerMenu.qml"
                        : (root.settingsOpen ? "Settings.qml" : (root.clipboardOpen ? "Clipboard.qml" : root.currentTabSource())))
                    : "",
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
            visible: SettingsStore.topRailVisible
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
                    visible: SettingsStore.dynamicIslandVisible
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
                            readonly property string artUrl: MusicService.trackArtUrl || ""
                            property string _loadedCanvasUrl: ""
                            property bool artReady: false

                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24

                            function syncCanvasImage() {
                                const nextUrl = artMedallion.artUrl;
                                if (!artCanvas.available) {
                                    artMedallion.artReady = false;
                                    return;
                                }
                                if (artMedallion._loadedCanvasUrl.length > 0 && artMedallion._loadedCanvasUrl !== nextUrl) {
                                    artCanvas.unloadImage(artMedallion._loadedCanvasUrl);
                                    artMedallion._loadedCanvasUrl = "";
                                }
                                if (nextUrl.length === 0) {
                                    artMedallion.artReady = false;
                                    artCanvas.requestPaint();
                                    return;
                                }
                                artMedallion._loadedCanvasUrl = nextUrl;
                                if (artCanvas.isImageLoaded(nextUrl)) {
                                    artMedallion.artReady = true;
                                    artCanvas.requestPaint();
                                } else {
                                    artMedallion.artReady = false;
                                    artCanvas.loadImage(nextUrl);
                                }
                            }

                            onArtUrlChanged: artMedallion.syncCanvasImage()

                            Component.onDestruction: {
                                if (artMedallion._loadedCanvasUrl.length > 0 && artCanvas.available) {
                                    artCanvas.unloadImage(artMedallion._loadedCanvasUrl);
                                    artMedallion._loadedCanvasUrl = "";
                                }
                            }

                            // Lightweight hidden aspect-ratio probe (used only to compute PreserveAspectCrop
                            // ratio for 5-arg Canvas.drawImage; zero index-size mismatch possible).
                            Image {
                                id: artRatioProbe
                                visible: false
                                source: artMedallion.artUrl
                                sourceSize: Qt.size(64, 64)
                                asynchronous: true
                                cache: true
                                onStatusChanged: {
                                    if (status === Image.Ready && artMedallion.artReady) {
                                        artCanvas.requestPaint();
                                    }
                                }
                            }

                            // Fallback circular retro sunburst vinyl motif when artwork is absent/loading/failed
                            Rectangle {
                                visible: !artMedallion.artReady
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

                            // True circular-clipped album artwork rendered via Canvas.loadImage
                            // (100% compatible with QT_QUICK_BACKEND=software and GPU renderers, zero ShaderEffect).
                            Canvas {
                                id: artCanvas
                                anchors.fill: parent
                                visible: artMedallion.artReady
                                antialiasing: true

                                onAvailableChanged: {
                                    if (available) {
                                        artMedallion.syncCanvasImage();
                                    }
                                }

                                onImageLoaded: {
                                    const url = artMedallion.artUrl;
                                    if (url.length > 0 && isImageLoaded(url) && !isImageError(url)) {
                                        artMedallion.artReady = true;
                                        requestPaint();
                                    } else {
                                        artMedallion.artReady = false;
                                    }
                                }

                                onPaint: {
                                    const ctx = getContext("2d");
                                    if (!ctx) {
                                        return;
                                    }
                                    ctx.clearRect(0, 0, width, height);
                                    const url = artMedallion.artUrl;
                                    if (url.length === 0 || !isImageLoaded(url) || width <= 0 || height <= 0) {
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

                                    // Aspect-preserving center crop using 5-arg drawImage(url, dx, dy, dw, dh)
                                    // so it can never throw Context2D index size error regardless of image dimensions.
                                    const iw = artRatioProbe.implicitWidth;
                                    const ih = artRatioProbe.implicitHeight;
                                    const ratio = (iw > 0 && ih > 0) ? (iw / ih) : 1.0;
                                    let dw = width;
                                    let dh = height;
                                    if (ratio >= 1.0) {
                                        dh = height;
                                        dw = height * ratio;
                                    } else {
                                        dw = width;
                                        dh = width / ratio;
                                    }
                                    const dx = (width - dw) * 0.5;
                                    const dy = (height - dh) * 0.5;
                                    ctx.drawImage(url, dx, dy, dw, dh);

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

                        // Compact pin / playing / expand glyph
                        Text {
                            text: (root.keepOpen && railWindow.expandedOnThisMonitor)
                                ? "󰐃"
                                : (MusicService.isPlaying
                                    ? "󰝚"
                                    : (railWindow.expandedOnThisMonitor ? "󰅃" : "󰅀"))
                            color: (root.keepOpen && railWindow.expandedOnThisMonitor)
                                ? RetroTokens.secondary
                                : (MusicService.isPlaying ? RetroTokens.caramel : RetroTokens.textMuted)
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

                // RIGHT: System Status + Cozy Retro Clock & Date Capsule
                RowLayout {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: RetroTokens.spaceSm

                    SystemStatus {
                        onOpenControlsRequested: root.openTabOnScreen("controls", railWindow.screen)
                    }

                    PaperCard {
                        id: railClockCard
                        readonly property bool hovered: railClockMouse.containsMouse

                        implicitWidth: railClockRow.implicitWidth + 18
                        implicitHeight: 36
                        elevated: true
                        cardColor: railClockCard.hovered ? RetroTokens.stickyCream : RetroTokens.surfaceBright
                        borderColor: railClockCard.hovered ? RetroTokens.primary : RetroTokens.primaryContainer
                        borderWidth: RetroTokens.borderCard
                        cardRadius: 18
                        contentPadding: 0

                        RowLayout {
                            id: railClockRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: "󰥔"
                                color: RetroTokens.secondary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 12
                            }

                            Text {
                                text: root.formatHeaderClock(headerClock.date, ClockStore.use24Hour)
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoSm
                                font.bold: true
                            }

                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 13
                                color: RetroTokens.outlineVariant
                            }

                            Text {
                                text: root.formatRailDate(headerClock.date)
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: RetroTokens.textLabelSm
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: railClockMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    ClockStore.toggle24Hour();
                                } else {
                                    LayoutStore.toggleDashboardVisible();
                                }
                            }
                        }
                    }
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
        // Exclusive keyboard focus ONLY while open and unpinned; when pinned (keepOpen),
        // switch to OnDemand so other windows can receive clicks & typing while Island stays open.
        WlrLayershell.keyboardFocus: root.expanded
            ? (root.keepOpen
                ? WlrKeyboardFocus.OnDemand
                : (SettingsStore.islandExclusiveFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand))
            : WlrKeyboardFocus.None
        WlrLayershell.anchors {
            top: true
        }
        WlrLayershell.margins {
            top: 52
        }

        // Close on outside click without a fullscreen input-blocking overlay (disabled when pinned)
        HyprlandFocusGrab {
            id: focusGrab
            windows: [expandedWindow]
            active: root.expanded && !root.keepOpen
            onCleared: root.collapse(false)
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
            Keys.onEscapePressed: root.collapse(false)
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

                FocusScope {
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
                                        ? root.activeScreenName
                                        : "Quickshell"
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: RetroTokens.textMonoSm
                                }
                            }

                            // Desktop Widgets Recovery & Layout Manager toggle button
                            Rectangle {
                                id: widgetsMgrBtn
                                readonly property bool hovered: widgetsMgrMouse.containsMouse
                                readonly property bool hasHidden: LayoutStore.hiddenWidgetCount > 0 || !LayoutStore.dashboardVisible

                                implicitWidth: widgetsMgrRow.implicitWidth + 14
                                implicitHeight: RetroTokens.hitSm
                                radius: RetroTokens.radiusSm
                                color: (root.widgetsManagerOpen || widgetsMgrBtn.hasHidden)
                                    ? RetroTokens.mustard
                                    : (widgetsMgrBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (root.widgetsManagerOpen || widgetsMgrBtn.hasHidden || widgetsMgrBtn.hovered)
                                    ? RetroTokens.primary
                                    : RetroTokens.outlineVariant
                                scale: widgetsMgrMouse.pressed ? 0.96 : 1.0

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    id: widgetsMgrRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "󰕰"
                                        color: (root.widgetsManagerOpen || widgetsMgrBtn.hasHidden) ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                    }

                                    Text {
                                        text: !LayoutStore.dashboardVisible
                                            ? "Widgets (Off)"
                                            : (LayoutStore.hiddenWidgetCount > 0
                                                ? ("Widgets (" + LayoutStore.hiddenWidgetCount + " hidden)")
                                                : "Widgets")
                                        color: (root.widgetsManagerOpen || widgetsMgrBtn.hasHidden) ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: RetroTokens.textLabelSm
                                        font.bold: root.widgetsManagerOpen || widgetsMgrBtn.hasHidden
                                    }
                                }

                                MouseArea {
                                    id: widgetsMgrMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.clipboardOpen = false;
                                        root.settingsOpen = false;
                                        root.powerMenuOpen = false;
                                        root.widgetsManagerOpen = !root.widgetsManagerOpen;
                                    }
                                }
                            }

                            // Lightweight Clipboard Manager toggle pill (Super + C)
                            Rectangle {
                                id: clipHeaderBtn
                                readonly property bool hovered: clipHeaderMouse.containsMouse

                                implicitWidth: clipHeaderRow.implicitWidth + 14
                                implicitHeight: RetroTokens.hitSm
                                radius: RetroTokens.radiusSm
                                color: root.clipboardOpen
                                    ? RetroTokens.mustard
                                    : (clipHeaderBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (root.clipboardOpen || clipHeaderBtn.hovered)
                                    ? RetroTokens.primary
                                    : RetroTokens.outlineVariant
                                scale: clipHeaderMouse.pressed ? 0.96 : 1.0

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    id: clipHeaderRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "󰅌"
                                        color: root.clipboardOpen ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                    }

                                    Text {
                                        text: "Clipboard"
                                        color: root.clipboardOpen ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: RetroTokens.textLabelSm
                                        font.bold: root.clipboardOpen
                                    }
                                }

                                MouseArea {
                                    id: clipHeaderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.widgetsManagerOpen = false;
                                        root.settingsOpen = false;
                                        root.powerMenuOpen = false;
                                        root.clipboardOpen = !root.clipboardOpen;
                                    }
                                }
                            }

                            // Centralized Settings toggle pill (Phase 8)
                            Rectangle {
                                id: settingsHeaderBtn
                                readonly property bool hovered: settingsHeaderMouse.containsMouse

                                implicitWidth: settingsHeaderRow.implicitWidth + 14
                                implicitHeight: RetroTokens.hitSm
                                radius: RetroTokens.radiusSm
                                color: root.settingsOpen
                                    ? RetroTokens.mustard
                                    : (settingsHeaderBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (root.settingsOpen || settingsHeaderBtn.hovered)
                                    ? RetroTokens.primary
                                    : RetroTokens.outlineVariant
                                scale: settingsHeaderMouse.pressed ? 0.96 : 1.0

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    id: settingsHeaderRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "󰒓"
                                        color: root.settingsOpen ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 11
                                    }

                                    Text {
                                        text: "Settings"
                                        color: root.settingsOpen ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: RetroTokens.textLabelSm
                                        font.bold: root.settingsOpen
                                    }
                                }

                                MouseArea {
                                    id: settingsHeaderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.widgetsManagerOpen = false;
                                        root.clipboardOpen = false;
                                        root.powerMenuOpen = false;
                                        root.settingsOpen = !root.settingsOpen;
                                    }
                                }
                            }

                            // Compact Power Menu button (Super + X)
                            Rectangle {
                                id: powerHeaderBtn
                                readonly property bool hovered: powerHeaderMouse.containsMouse

                                implicitWidth: 28
                                implicitHeight: RetroTokens.hitSm
                                radius: RetroTokens.radiusSm
                                color: root.powerMenuOpen
                                    ? RetroTokens.errorContainer
                                    : (powerHeaderBtn.hovered ? RetroTokens.errorContainer : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (root.powerMenuOpen || powerHeaderBtn.hovered)
                                    ? RetroTokens.error
                                    : RetroTokens.outlineVariant
                                scale: powerHeaderMouse.pressed ? 0.95 : 1.0

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰐥"
                                    color: (root.powerMenuOpen || powerHeaderBtn.hovered) ? RetroTokens.error : RetroTokens.terracotta
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    id: powerHeaderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.widgetsManagerOpen = false;
                                        root.clipboardOpen = false;
                                        root.settingsOpen = false;
                                        root.powerMenuOpen = !root.powerMenuOpen;
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Header time readout (minute-precision, active only when open)
                            Text {
                                text: root.formatHeaderClock(headerClock.date, ClockStore.use24Hour)
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: RetroTokens.textMonoMd
                                font.weight: Font.DemiBold
                            }

                            // Keep Open (Pin) toggle button — prevents outside clicks / Escape from closing Island
                            Rectangle {
                                id: pinIslandBtn
                                readonly property bool hovered: pinIslandMouse.containsMouse

                                implicitWidth: pinIslandRow.implicitWidth + 14
                                implicitHeight: 28
                                radius: 14
                                color: root.keepOpen
                                    ? RetroTokens.mustard
                                    : (pinIslandBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                                border.width: RetroTokens.borderHairline
                                border.color: (root.keepOpen || pinIslandBtn.hovered) ? RetroTokens.primary : RetroTokens.outline

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }
                                scale: pinIslandMouse.pressed ? 0.96 : 1.0
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    id: pinIslandRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: "󰐃"
                                        color: root.keepOpen ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        text: root.keepOpen ? "Pinned" : "Pin"
                                        color: root.keepOpen ? RetroTokens.primary : RetroTokens.textPrimary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: RetroTokens.textLabelSm
                                        font.bold: root.keepOpen
                                    }
                                }

                                MouseArea {
                                    id: pinIslandMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.keepOpen = !root.keepOpen
                                }
                            }

                            // Collapse pill button (explicitly unpins & closes even while pinned)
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
                                scale: collapseMouse.pressed ? 0.96 : 1.0
                                Behavior on scale { NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic } }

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
                                    onClicked: root.collapse(true)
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
                                        readonly property bool selected: !root.clipboardOpen && !root.settingsOpen && !root.powerMenuOpen && !root.widgetsManagerOpen && root.activeTab === modelData.id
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
                                            onClicked: {
                                                root.widgetsManagerOpen = false;
                                                root.clipboardOpen = false;
                                                root.settingsOpen = false;
                                                root.powerMenuOpen = false;
                                                root.activeTab = tabChip.modelData.id;
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // --- Active Tab Content Container (Strict Lazy Loading + Widgets Recovery) ---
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
                                focus: true
                                visible: !root.widgetsManagerOpen
                                active: root.expanded && !root.widgetsManagerOpen
                                source: (root.expanded && !root.widgetsManagerOpen)
                                    ? Qt.resolvedUrl(root.powerMenuOpen
                                        ? "PowerMenu.qml"
                                        : (root.settingsOpen ? "Settings.qml" : (root.clipboardOpen ? "Clipboard.qml" : root.currentTabSource())))
                                    : ""
                                onLoaded: {
                                    if (root.expanded && !root.widgetsManagerOpen) {
                                        activeTabLoader.forceActiveFocus();
                                    }
                                }
                            }

                            // Cozy Retro Desktop Widgets Recovery & Layout Manager
                            ColumnLayout {
                                visible: root.widgetsManagerOpen
                                anchors.fill: parent
                                anchors.margins: RetroTokens.spaceMd
                                spacing: RetroTokens.spaceSm

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: RetroTokens.spaceSm

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: "DESKTOP WIDGETS & LAYOUT"
                                            color: RetroTokens.textPrimary
                                            font.family: RetroTokens.fontHeadline
                                            font.pixelSize: RetroTokens.textHeadlineSm
                                            font.bold: true
                                        }

                                        Text {
                                            text: "Hiding a widget preserves all notes, tasks, journal entries, and saved positions."
                                            color: RetroTokens.textMuted
                                            font.family: RetroTokens.fontBody
                                            font.pixelSize: RetroTokens.textBodySm
                                        }
                                    }

                                    // Global Layout Edit / Resize Mode toggle
                                    Rectangle {
                                        implicitWidth: editModeTxt.implicitWidth + 16
                                        implicitHeight: 28
                                        radius: RetroTokens.radiusSm
                                        color: LayoutStore.editMode ? RetroTokens.mustard : RetroTokens.surfaceBright
                                        border.width: RetroTokens.borderHairline
                                        border.color: LayoutStore.editMode ? RetroTokens.primary : RetroTokens.outline

                                        Text {
                                            id: editModeTxt
                                            anchors.centerIn: parent
                                            text: LayoutStore.editMode ? "⤢ Resize Mode: ON" : "⤢ Resize Mode: OFF"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontLabel
                                            font.pixelSize: RetroTokens.textLabelSm
                                            font.bold: LayoutStore.editMode
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: LayoutStore.toggleEditMode()
                                        }
                                    }

                                    // Master Dashboard visibility toggle
                                    Rectangle {
                                        implicitWidth: dashVisTxt.implicitWidth + 16
                                        implicitHeight: 28
                                        radius: RetroTokens.radiusSm
                                        color: LayoutStore.dashboardVisible ? RetroTokens.surfaceBright : RetroTokens.stickyYellow
                                        border.width: RetroTokens.borderHairline
                                        border.color: RetroTokens.primary

                                        Text {
                                            id: dashVisTxt
                                            anchors.centerIn: parent
                                            text: LayoutStore.dashboardVisible ? "Dashboard: Shown" : "Dashboard: Hidden"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontLabel
                                            font.pixelSize: RetroTokens.textLabelSm
                                            font.bold: !LayoutStore.dashboardVisible
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: LayoutStore.toggleDashboardVisible()
                                        }
                                    }

                                    // One-click Show All Widgets recovery
                                    Rectangle {
                                        implicitWidth: showAllTxt.implicitWidth + 16
                                        implicitHeight: 28
                                        radius: RetroTokens.radiusSm
                                        color: RetroTokens.mustard
                                        border.width: RetroTokens.borderHairline
                                        border.color: RetroTokens.primary

                                        Text {
                                            id: showAllTxt
                                            anchors.centerIn: parent
                                            text: "Show All"
                                            color: RetroTokens.primary
                                            font.family: RetroTokens.fontLabel
                                            font.pixelSize: RetroTokens.textLabelSm
                                            font.bold: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: LayoutStore.showAllWidgets()
                                        }
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    columnSpacing: RetroTokens.spaceSm
                                    rowSpacing: RetroTokens.spaceSm

                                    Repeater {
                                        model: LayoutStore.widgetCatalog

                                        delegate: Rectangle {
                                            id: widgetRowCard
                                            required property var modelData
                                            readonly property bool isShown: LayoutStore.isWidgetVisible(modelData.id)
                                            readonly property string monLabel: LayoutStore.widgetMonitorName(modelData.id)

                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 54
                                            radius: RetroTokens.radiusDefault
                                            color: widgetRowCard.isShown ? RetroTokens.surfaceBright : RetroTokens.surfaceContainer
                                            border.width: RetroTokens.borderHairline
                                            border.color: widgetRowCard.isShown ? RetroTokens.outline : RetroTokens.terracotta

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 10
                                                spacing: RetroTokens.spaceSm

                                                Rectangle {
                                                    Layout.preferredWidth: 30
                                                    Layout.preferredHeight: 30
                                                    radius: 8
                                                    color: widgetRowCard.isShown ? RetroTokens.stickyCream : RetroTokens.surfaceDim
                                                    border.width: 1
                                                    border.color: RetroTokens.outlineVariant

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: widgetRowCard.modelData.glyph
                                                        color: widgetRowCard.isShown ? RetroTokens.primary : RetroTokens.textMuted
                                                        font.family: RetroTokens.fontMono
                                                        font.pixelSize: 15
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        text: widgetRowCard.modelData.title
                                                        color: RetroTokens.textPrimary
                                                        font.family: RetroTokens.fontBody
                                                        font.pixelSize: RetroTokens.textBodyMd
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }

                                                    Text {
                                                        text: (widgetRowCard.isShown ? "Visible" : "Hidden")
                                                            + (widgetRowCard.monLabel.length > 0 ? (" • " + widgetRowCard.monLabel) : "")
                                                        color: widgetRowCard.isShown ? RetroTokens.olive : RetroTokens.terracotta
                                                        font.family: RetroTokens.fontMono
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Rectangle {
                                                    implicitWidth: toggleWdgTxt.implicitWidth + 16
                                                    implicitHeight: 26
                                                    radius: RetroTokens.radiusSm
                                                    color: widgetRowCard.isShown ? RetroTokens.surfaceContainer : RetroTokens.mustard
                                                    border.width: RetroTokens.borderHairline
                                                    border.color: RetroTokens.primary

                                                    Text {
                                                        id: toggleWdgTxt
                                                        anchors.centerIn: parent
                                                        text: widgetRowCard.isShown ? "Hide" : "Restore"
                                                        color: RetroTokens.primary
                                                        font.family: RetroTokens.fontLabel
                                                        font.pixelSize: RetroTokens.textLabelSm
                                                        font.bold: !widgetRowCard.isShown
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: LayoutStore.toggleWidgetVisible(widgetRowCard.modelData.id)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Connections {
                                target: activeTabLoader.item
                                ignoreUnknownSignals: true
                                function onRequestClose() {
                                    root.collapse(false);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
