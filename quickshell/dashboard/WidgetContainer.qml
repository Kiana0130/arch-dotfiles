import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../themes"
import "../services"

// Shared Desktop Widget Container (WlrLayer.Bottom) styled with Cozy Retro Planner
// PaperCard + RetroTokens design system.
// - Frame-paced drag & resize (eliminates Wayland layer-shell margin oscillation/blink).
// - Explicit Resize/Edit mode (per-widget toggle or global LayoutStore.editMode) with
//   persistent -/+ size buttons and an unclipped 22x22 inside-corner drag grip.
// - Closing a widget hides it without deleting data; recoverable anytime from Dynamic Island.
PanelWindow {
    id: root

    required property string widgetId
    property string title: widgetId
    property string headerGlyph: ""
    property color headerGlyphColor: RetroTokens.secondary
    property bool showHeader: true
    property bool customChrome: false
    property bool resizable: true

    property int defaultX: 48
    property int defaultY: 64
    property int defaultWidth: 320
    property int defaultHeight: 200
    property int minWidth: 200
    property int minHeight: 140
    property int maxWidth: 960
    property int maxHeight: 760
    property bool inputActive: false

    // Per-widget or global lock prevents accidental drag/resize.
    // LayoutStore.editMode or per-widget resizeMode enables persistent layout controls.
    property bool widgetLocked: false
    property bool resizeMode: false
    readonly property bool isLocked: root.widgetLocked || SettingsStore.widgetsLockedAll
    readonly property bool isEditingLayout: !root.isLocked && (root.resizeMode || LayoutStore.editMode)

    property bool dragging: false
    property bool resizing: false
    property bool hoverSticky: false

    readonly property bool showContextualControls: (SettingsStore.widgetHoverControls && root.hoverSticky)
        || root.dragging
        || root.resizing
        || root.isEditingLayout
        || root.widgetLocked
        || root.inputActive

    // Internal frame-paced drag/resize accumulators (prevents Wayland margin feedback jitter)
    property real _dragStartX: 0
    property real _dragStartY: 0
    property real _dragCurX: 0
    property real _dragCurY: 0

    property real _resizeStartX: 0
    property real _resizeStartY: 0
    property real _resizeCurX: 0
    property real _resizeCurY: 0

    default property alias content: bodyContainer.data
    property alias headerExtras: headerExtrasSlot.data

    property int widgetX: defaultX
    property int widgetY: defaultY
    property int widgetWidth: defaultWidth
    property int widgetHeight: defaultHeight
    property bool widgetVisible: true
    property var assignedScreen: null

    readonly property int maxAllowedWidth: {
        const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
        return Math.min(root.maxWidth, Math.max(root.minWidth, scrW - root.widgetX));
    }
    readonly property int maxAllowedHeight: {
        const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
        return Math.min(root.maxHeight, Math.max(root.minHeight, scrH - root.widgetY));
    }
    readonly property bool canShrink: root.resizable && !root.isLocked
        && (root.widgetWidth > root.minWidth || root.widgetHeight > root.minHeight)
    readonly property bool canGrow: root.resizable && !root.isLocked
        && (root.widgetWidth < root.maxAllowedWidth || root.widgetHeight < root.maxAllowedHeight)

    function applyGeometry() {
        const geom = LayoutStore.getWidgetGeometry(widgetId, {
            x: defaultX,
            y: defaultY,
            width: defaultWidth,
            height: defaultHeight,
            minWidth: minWidth,
            minHeight: minHeight,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        });
        assignedScreen = geom.screen;
        widgetX = geom.x;
        widgetY = geom.y;
        widgetWidth = geom.width;
        widgetHeight = geom.height;
        widgetVisible = geom.visible;
    }

    function persistGeometry() {
        const monitorName = assignedScreen ? assignedScreen.name : "";
        LayoutStore.saveWidgetGeometry(
            widgetId,
            monitorName,
            widgetX,
            widgetY,
            widgetWidth,
            widgetHeight,
            widgetVisible
        );
    }

    function stepResize(deltaW, deltaH) {
        if (!root.resizable || root.isLocked) {
            return;
        }
        const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
        const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
        const nextW = LayoutStore.clamp(root.widgetWidth + deltaW, root.minWidth, Math.min(root.maxWidth, scrW));
        const nextH = LayoutStore.clamp(root.widgetHeight + deltaH, root.minHeight, Math.min(root.maxHeight, scrH - LayoutStore.topRailInset));
        // If growing near the right/bottom edge, shift inward smoothly so grow always works
        const nextX = LayoutStore.clamp(root.widgetX, 0, Math.max(0, scrW - nextW));
        const nextY = LayoutStore.clamp(root.widgetY, LayoutStore.topRailInset, Math.max(LayoutStore.topRailInset, scrH - nextH));
        root.widgetX = nextX;
        root.widgetY = nextY;
        root.widgetWidth = nextW;
        root.widgetHeight = nextH;
        root.persistGeometry();
    }

    function beginDrag(localX, localY) {
        if (root.isLocked || root.resizing) {
            return;
        }
        root._dragStartX = localX;
        root._dragStartY = localY;
        root._dragCurX = localX;
        root._dragCurY = localY;
        root.dragging = true;
        dragSyncTimer.start();
    }

    function updateDrag(localX, localY) {
        if (!root.dragging || root.isLocked) {
            return;
        }
        root._dragCurX = localX;
        root._dragCurY = localY;
    }

    function commitDragStep() {
        if (!root.dragging || root.isLocked) {
            return;
        }
        const dx = Math.round(root._dragCurX - root._dragStartX);
        const dy = Math.round(root._dragCurY - root._dragStartY);
        if (dx === 0 && dy === 0) {
            return;
        }
        const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
        const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
        root.widgetX = LayoutStore.clamp(root.widgetX + dx, 0, Math.max(0, scrW - root.widgetWidth));
        root.widgetY = LayoutStore.clamp(
            root.widgetY + dy,
            LayoutStore.topRailInset,
            Math.max(LayoutStore.topRailInset, scrH - root.widgetHeight)
        );
        // Reset sample anchor so compositor margin shift is never double-counted
        root._dragCurX = root._dragStartX;
        root._dragCurY = root._dragStartY;
    }

    function endDrag() {
        if (!root.dragging) {
            return;
        }
        root.commitDragStep();
        dragSyncTimer.stop();
        root.dragging = false;
        root.persistGeometry();
    }

    function beginResize(localX, localY) {
        if (!root.resizable || root.isLocked || root.dragging) {
            return;
        }
        root._resizeStartX = localX;
        root._resizeStartY = localY;
        root._resizeCurX = localX;
        root._resizeCurY = localY;
        root.resizing = true;
        resizeSyncTimer.start();
    }

    function updateResize(localX, localY) {
        if (!root.resizing || root.isLocked) {
            return;
        }
        root._resizeCurX = localX;
        root._resizeCurY = localY;
    }

    function commitResizeStep() {
        if (!root.resizing || root.isLocked) {
            return;
        }
        const dw = Math.round(root._resizeCurX - root._resizeStartX);
        const dh = Math.round(root._resizeCurY - root._resizeStartY);
        if (dw === 0 && dh === 0) {
            return;
        }
        root.widgetWidth = LayoutStore.clamp(root.widgetWidth + dw, root.minWidth, root.maxAllowedWidth);
        root.widgetHeight = LayoutStore.clamp(root.widgetHeight + dh, root.minHeight, root.maxAllowedHeight);
        root._resizeCurX = root._resizeStartX;
        root._resizeCurY = root._resizeStartY;
    }

    function endResize() {
        if (!root.resizing) {
            return;
        }
        root.commitResizeStep();
        resizeSyncTimer.stop();
        root.resizing = false;
        root.persistGeometry();
    }

    function moveToNextMonitor() {
        const nextScr = LayoutStore.nextScreen(root.assignedScreen);
        if (!nextScr || nextScr === root.assignedScreen) {
            return;
        }
        root.assignedScreen = nextScr;
        root.widgetX = LayoutStore.clamp(root.widgetX, 0, Math.max(0, nextScr.width - root.widgetWidth));
        root.widgetY = LayoutStore.clamp(
            root.widgetY,
            LayoutStore.topRailInset,
            Math.max(LayoutStore.topRailInset, nextScr.height - root.widgetHeight)
        );
        root.persistGeometry();
    }

    function hideWidget() {
        root.resizeMode = false;
        root.inputActive = false;
        root.widgetVisible = false;
        LayoutStore.setWidgetVisible(root.widgetId, false);
    }

    Component.onCompleted: applyGeometry()

    // One compositor-paced tick (~35fps) active ONLY while actively dragging
    Timer {
        id: dragSyncTimer
        interval: 28
        repeat: true
        running: false
        onTriggered: root.commitDragStep()
    }

    // One compositor-paced tick (~35fps) active ONLY while actively drag-resizing
    Timer {
        id: resizeSyncTimer
        interval: 28
        repeat: true
        running: false
        onTriggered: root.commitResizeStep()
    }

    // Smooth hover hold delay so contextual header & resize controls never flicker/vanish
    Timer {
        id: hoverHoldTimer
        interval: SettingsStore.widgetHoverHoldMs
        repeat: false
        onTriggered: {
            if (!cardHover.hovered && !root.dragging && !root.resizing) {
                root.hoverSticky = false;
            }
        }
    }

    Connections {
        target: LayoutStore
        function onStateReloaded() {
            if (!root.dragging && !root.resizing) {
                root.applyGeometry();
            }
        }
        function onWidgetVisibilityChanged(id, visible) {
            if (id === root.widgetId) {
                root.widgetVisible = visible;
            }
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (!root.dragging && !root.resizing) {
                root.applyGeometry();
            }
        }
    }

    // Release OnDemand keyboard focus cleanly when focus-follows-mouse activates
    // an application window outside this bottom-layer desktop widget.
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            if (SettingsStore.autoReleaseWidgetInput && root.inputActive && !cardHover.hovered) {
                root.inputActive = false;
            }
        }
    }

    screen: assignedScreen
    visible: LayoutStore.dashboardVisible && widgetVisible
    color: "transparent"

    implicitWidth: widgetWidth
    implicitHeight: widgetHeight

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "arch-dotfiles-widget-" + widgetId
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: inputActive ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.anchors {
        top: true
        left: true
    }
    WlrLayershell.margins {
        left: widgetX
        top: widgetY
    }

    // Leave subtle margin around PaperCard so zero-blur offset paper shadow is never clipped
    PaperCard {
        id: frame
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        anchors.topMargin: 1
        anchors.bottomMargin: 6

        elevated: !root.customChrome
        cardColor: root.customChrome ? "transparent" : RetroTokens.surfaceBright
        borderColor: root.customChrome
            ? "transparent"
            : ((root.inputActive || root.isEditingLayout || root.dragging || root.resizing)
                ? RetroTokens.mustard
                : RetroTokens.primaryContainer)
        borderWidth: root.customChrome ? 0 : RetroTokens.borderCard
        cardRadius: RetroTokens.radiusLg
        contentPadding: root.customChrome ? 0 : RetroTokens.spaceLg

        // Passive hover detection with sticky hold (never blocks child clicks or inputs)
        HoverHandler {
            id: cardHover
            onHoveredChanged: {
                if (hovered) {
                    hoverHoldTimer.stop();
                    root.hoverSticky = true;
                } else {
                    hoverHoldTimer.restart();
                }
            }
        }

        // Background drag surface covering card edges/padding & empty non-interactive areas
        // (sits behind interactive controls so clicks, inputs, and scrolling are unaffected).
        MouseArea {
            id: frameBgDragMouse
            anchors.fill: parent
            anchors.margins: root.customChrome ? 0 : -RetroTokens.spaceLg
            z: 0
            enabled: !root.isLocked && !root.resizing
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor

            onPressed: function(mouse) { root.beginDrag(mouse.x, mouse.y); }
            onPositionChanged: function(mouse) { root.updateDrag(mouse.x, mouse.y); }
            onReleased: root.endDrag()
            onCanceled: root.endDrag()
        }

        ColumnLayout {
            anchors.fill: parent
            z: 1
            spacing: RetroTokens.spaceMd

            // Draggable Cozy Retro Paper Header (full-width drag strip + buttons on top)
            Item {
                id: headerBar
                visible: root.showHeader && !root.customChrome
                Layout.fillWidth: true
                implicitHeight: Math.max(24, headerRow.implicitHeight)

                // Always-present full-width top drag strip extending into the top/side card padding
                // so dragging works anywhere along the top bar even when contextual buttons appear.
                MouseArea {
                    id: headerStripDragMouse
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: -RetroTokens.spaceLg
                    anchors.rightMargin: -RetroTokens.spaceLg
                    anchors.topMargin: -RetroTokens.spaceLg
                    anchors.bottomMargin: -4
                    z: 0
                    enabled: !root.isLocked && !root.resizing
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    cursorShape: root.isLocked ? Qt.ArrowCursor : (root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

                    onPressed: function(mouse) { root.beginDrag(mouse.x, mouse.y); }
                    onPositionChanged: function(mouse) { root.updateDrag(mouse.x, mouse.y); }
                    onReleased: root.endDrag()
                    onCanceled: root.endDrag()
                }

                RowLayout {
                    id: headerRow
                    anchors.fill: parent
                    z: 2
                    spacing: RetroTokens.spaceSm

                    // Tactile drag grip + title (events fall straight through to headerStripDragMouse)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            visible: !root.isLocked
                            text: "⋮⋮"
                            color: (root.dragging || root.hoverSticky || root.isEditingLayout)
                                ? RetroTokens.primary
                                : RetroTokens.outlineVariant
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: true
                        }

                        Text {
                            id: headerTitleTxt
                            Layout.fillWidth: true
                            text: root.title
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: RetroTokens.textHeadlineSm
                            font.bold: true
                            font.letterSpacing: 0.4
                            elide: Text.ElideRight
                        }
                    }

                    // Widget-specific header badges (always visible when active, e.g. :ss, ICS Ready)
                    RowLayout {
                        id: headerExtrasSlot
                        spacing: RetroTokens.spaceXs
                    }

                    // Optional decorative header glyph (e.g., twilight sun for Flip Clock)
                    Text {
                        visible: root.headerGlyph.length > 0
                        text: root.headerGlyph
                        color: root.headerGlyphColor
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 15
                    }

                    // Contextual secondary window controls (smooth sticky visibility; persistent in edit/resize mode)
                    RowLayout {
                        id: contextualBar
                    spacing: RetroTokens.spaceXs
                    opacity: root.showContextualControls ? 1.0 : 0.0
                    visible: opacity > 0.01

                    Behavior on opacity {
                        NumberAnimation { duration: RetroTokens.durationState }
                    }

                    // Explicit Shrink (-) & Grow (+) step buttons in Resize/Edit mode
                    Rectangle {
                        id: shrinkBtn
                        visible: root.resizable && root.isEditingLayout
                        readonly property bool hovered: shrinkMouse.containsMouse

                        implicitWidth: 22
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: shrinkBtn.hovered && root.canShrink ? RetroTokens.mustard : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: root.canShrink ? RetroTokens.primary : RetroTokens.outlineVariant
                        opacity: root.canShrink ? 1.0 : 0.45

                        Text {
                            anchors.centerIn: parent
                            text: "−"
                            color: RetroTokens.primary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: shrinkMouse
                            anchors.fill: parent
                            enabled: root.canShrink
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stepResize(-40, -30)
                        }
                    }

                    Rectangle {
                        id: growBtn
                        visible: root.resizable && root.isEditingLayout
                        readonly property bool hovered: growMouse.containsMouse

                        implicitWidth: 22
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: growBtn.hovered && root.canGrow ? RetroTokens.mustard : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: root.canGrow ? RetroTokens.primary : RetroTokens.outlineVariant
                        opacity: root.canGrow ? 1.0 : 0.45

                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: RetroTokens.primary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: growMouse
                            anchors.fill: parent
                            enabled: root.canGrow
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stepResize(40, 30)
                        }
                    }

                    // Resize/Edit mode toggle pill
                    Rectangle {
                        id: resizeToggleBtn
                        visible: root.resizable && !root.isLocked
                        readonly property bool hovered: resizeToggleMouse.containsMouse

                        implicitWidth: 22
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: root.isEditingLayout
                            ? RetroTokens.mustard
                            : (resizeToggleBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                        border.width: RetroTokens.borderHairline
                        border.color: root.isEditingLayout ? RetroTokens.primary : RetroTokens.outlineVariant

                        Text {
                            anchors.centerIn: parent
                            text: "⤢"
                            color: root.isEditingLayout ? RetroTokens.primary : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: root.isEditingLayout
                        }

                        MouseArea {
                            id: resizeToggleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.resizeMode = !root.resizeMode
                        }
                    }

                    // Switch monitor pill (shown when 2+ monitors are connected)
                    Rectangle {
                        id: monBtn
                        visible: Quickshell.screens.length > 1
                        readonly property bool hovered: monMouse.containsMouse

                        implicitWidth: monSwitchLabel.implicitWidth + 10
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: monBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: monBtn.hovered ? RetroTokens.primary : RetroTokens.outlineVariant

                        Text {
                            id: monSwitchLabel
                            anchors.centerIn: parent
                            text: "⇄ " + (root.assignedScreen ? root.assignedScreen.name : "")
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: monMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.moveToNextMonitor()
                        }
                    }

                    // Lock / Unlock toggle pill
                    Rectangle {
                        id: lockBtn
                        readonly property bool hovered: lockMouse.containsMouse

                        implicitWidth: 22
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: root.isLocked
                            ? RetroTokens.stickyYellow
                            : (lockBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                        border.width: RetroTokens.borderHairline
                        border.color: root.isLocked ? RetroTokens.primary : RetroTokens.outlineVariant

                        Text {
                            anchors.centerIn: parent
                            text: root.isLocked ? "󰌾" : "󰌿"
                            color: root.isLocked ? RetroTokens.primary : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                        }

                        MouseArea {
                            id: lockMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.widgetLocked = !root.widgetLocked;
                                if (root.widgetLocked) {
                                    root.resizeMode = false;
                                }
                            }
                        }
                    }

                    // Hide widget pill (preserves all data & settings; recoverable via Dynamic Island)
                    Rectangle {
                        id: closeBtn
                        readonly property bool hovered: closeMouse.containsMouse

                        implicitWidth: 22
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: closeBtn.hovered ? RetroTokens.errorContainer : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: closeBtn.hovered ? RetroTokens.error : RetroTokens.outlineVariant

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: closeBtn.hovered ? RetroTokens.error : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hideWidget()
                        }
                    }
                }
                }
            }

            Item {
                id: bodyContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
            }
        }

        // Full-width top-edge drag strip for customChrome widgets (e.g. Open Book Journal)
        // so users can drag anywhere along the top leather edge instead of only a tiny icon.
        MouseArea {
            visible: root.customChrome
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 24
            z: 20
            enabled: !root.isLocked && !root.resizing
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            cursorShape: root.isLocked ? Qt.ArrowCursor : (root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

            onPressed: function(mouse) { root.beginDrag(mouse.x, mouse.y); }
            onPositionChanged: function(mouse) { root.updateDrag(mouse.x, mouse.y); }
            onReleased: root.endDrag()
            onCanceled: root.endDrag()
        }

        // Contextual floating control pill for customChrome widgets (e.g. Open Book Journal)
        Rectangle {
            visible: root.customChrome && opacity > 0.01
            opacity: root.showContextualControls ? 0.96 : 0.0
            z: 50
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.rightMargin: 10
            implicitWidth: customChromeRow.implicitWidth + 12
            implicitHeight: 26
            radius: 13
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary

            Behavior on opacity {
                NumberAnimation { duration: RetroTokens.durationState }
            }

            RowLayout {
                id: customChromeRow
                anchors.centerIn: parent
                spacing: 5

                // Drag handle for customChrome widgets (single frame-paced drag path)
                Rectangle {
                    implicitWidth: 22
                    implicitHeight: 20
                    radius: 4
                    color: root.dragging ? RetroTokens.stickyYellow : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "⋮⋮"
                        color: root.isLocked ? RetroTokens.outlineVariant : RetroTokens.textPrimary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.isLocked && !root.resizing
                        acceptedButtons: Qt.LeftButton
                        preventStealing: true
                        cursorShape: root.isLocked ? Qt.ArrowCursor : (root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

                        onPressed: function(mouse) { root.beginDrag(mouse.x, mouse.y); }
                        onPositionChanged: function(mouse) { root.updateDrag(mouse.x, mouse.y); }
                        onReleased: root.endDrag()
                        onCanceled: root.endDrag()
                    }
                }

                // Shrink / Grow controls in resize mode for customChrome
                Rectangle {
                    visible: root.resizable && root.isEditingLayout
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: RetroTokens.surfaceContainer
                    border.width: 1
                    border.color: root.canShrink ? RetroTokens.primary : RetroTokens.outlineVariant
                    opacity: root.canShrink ? 1.0 : 0.45

                    Text { anchors.centerIn: parent; text: "−"; color: RetroTokens.primary; font.family: RetroTokens.fontMono; font.pixelSize: 11; font.bold: true }
                    MouseArea { anchors.fill: parent; enabled: root.canShrink; cursorShape: Qt.PointingHandCursor; onClicked: root.stepResize(-40, -30) }
                }

                Rectangle {
                    visible: root.resizable && root.isEditingLayout
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: RetroTokens.surfaceContainer
                    border.width: 1
                    border.color: root.canGrow ? RetroTokens.primary : RetroTokens.outlineVariant
                    opacity: root.canGrow ? 1.0 : 0.45

                    Text { anchors.centerIn: parent; text: "+"; color: RetroTokens.primary; font.family: RetroTokens.fontMono; font.pixelSize: 11; font.bold: true }
                    MouseArea { anchors.fill: parent; enabled: root.canGrow; cursorShape: Qt.PointingHandCursor; onClicked: root.stepResize(40, 30) }
                }

                Rectangle {
                    visible: root.resizable && !root.isLocked
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: root.isEditingLayout ? RetroTokens.mustard : "transparent"

                    Text { anchors.centerIn: parent; text: "⤢"; color: root.isEditingLayout ? RetroTokens.primary : RetroTokens.textMuted; font.family: RetroTokens.fontMono; font.pixelSize: 10 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.resizeMode = !root.resizeMode }
                }

                Rectangle {
                    visible: Quickshell.screens.length > 1
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: "transparent"

                    Text { anchors.centerIn: parent; text: "⇄"; color: RetroTokens.textMuted; font.family: RetroTokens.fontMono; font.pixelSize: 10 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.moveToNextMonitor() }
                }

                Rectangle {
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: root.isLocked ? RetroTokens.stickyYellow : "transparent"

                    Text { anchors.centerIn: parent; text: root.isLocked ? "󰌾" : "󰌿"; color: root.isLocked ? RetroTokens.primary : RetroTokens.textMuted; font.family: RetroTokens.fontMono; font.pixelSize: 10 }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.widgetLocked = !root.widgetLocked;
                            if (root.widgetLocked) root.resizeMode = false;
                        }
                    }
                }

                Rectangle {
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 4
                    color: "transparent"

                    Text { anchors.centerIn: parent; text: "×"; color: RetroTokens.error; font.family: RetroTokens.fontMono; font.pixelSize: 12; font.bold: true }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.hideWidget() }
                }
            }
        }
    }

    // Generous, unclipped 22x22 inside-corner drag-resize grip (z: 60 above card content)
    Rectangle {
        id: resizeGrip
        visible: root.resizable && !root.isLocked && opacity > 0.01
        readonly property bool hovered: resizeMouse.containsMouse

        z: 60
        width: 22
        height: 22
        radius: 6
        anchors.right: frame.right
        anchors.bottom: frame.bottom
        anchors.rightMargin: 4
        anchors.bottomMargin: 4
        color: (resizeGrip.hovered || root.resizing || root.isEditingLayout)
            ? RetroTokens.mustard
            : RetroTokens.surfaceContainer
        border.width: RetroTokens.borderHairline
        border.color: (resizeGrip.hovered || root.resizing || root.isEditingLayout)
            ? RetroTokens.primary
            : RetroTokens.outline
        opacity: (root.isEditingLayout || root.resizing)
            ? 0.98
            : (root.showContextualControls ? (resizeGrip.hovered ? 0.98 : 0.82) : 0.0)

        Behavior on opacity {
            NumberAnimation { duration: RetroTokens.durationState }
        }

        Text {
            anchors.centerIn: parent
            text: "⤡"
            color: RetroTokens.primary
            font.family: RetroTokens.fontMono
            font.pixelSize: 11
            font.bold: true
        }

        MouseArea {
            id: resizeMouse
            anchors.fill: parent
            enabled: root.resizable && !root.isLocked && !root.dragging
            acceptedButtons: Qt.LeftButton
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor

            onPressed: function(mouse) { root.beginResize(mouse.x, mouse.y); }
            onPositionChanged: function(mouse) { root.updateResize(mouse.x, mouse.y); }
            onReleased: root.endResize()
            onCanceled: root.endResize()
        }
    }
}
