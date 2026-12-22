import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../themes"
import "../services"

// Shared Desktop Widget Container (WlrLayer.Bottom) styled with Cozy Retro Planner
// PaperCard + RetroTokens design system.
// Preserves drag, resize, lock/unlock, monitor switching, show/hide, and LayoutStore,
// while revealing secondary window chrome contextually on hover so resting cards stay clean.
PanelWindow {
    id: root

    required property string widgetId
    property string title: widgetId
    property string headerGlyph: ""
    property color headerGlyphColor: RetroTokens.secondary
    property bool showHeader: true
    property bool customChrome: false

    property int defaultX: 48
    property int defaultY: 64
    property int defaultWidth: 320
    property int defaultHeight: 200
    property int minWidth: 200
    property int minHeight: 140
    property int maxWidth: 960
    property int maxHeight: 760
    property bool inputActive: false

    // Unlocked by default for free placement; can be toggled via contextual lock button
    // or globally via LayoutStore.toggleEditMode() (Super + Shift + D).
    property bool widgetLocked: false
    readonly property bool isLocked: root.widgetLocked || LayoutStore.editMode
    readonly property bool showContextualControls: cardHover.hovered || root.isLocked || root.inputActive

    default property alias content: bodyContainer.data
    property alias headerExtras: headerExtrasSlot.data

    property int widgetX: defaultX
    property int widgetY: defaultY
    property int widgetWidth: defaultWidth
    property int widgetHeight: defaultHeight
    property bool widgetVisible: true
    property var assignedScreen: null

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

    Component.onCompleted: applyGeometry()

    Connections {
        target: LayoutStore
        function onStateReloaded() {
            root.applyGeometry();
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.applyGeometry();
        }
    }

    // Release OnDemand keyboard focus cleanly when focus-follows-mouse activates
    // an application window outside this bottom-layer desktop widget.
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            if (root.inputActive && !cardHover.hovered) {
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
            : (root.inputActive ? RetroTokens.mustard : RetroTokens.primaryContainer)
        borderWidth: root.customChrome ? 0 : RetroTokens.borderCard
        cardRadius: RetroTokens.radiusLg
        contentPadding: root.customChrome ? 0 : RetroTokens.spaceLg

        // Passive hover detection (never blocks child clicks or text inputs)
        HoverHandler {
            id: cardHover
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: RetroTokens.spaceMd

            // Draggable Cozy Retro Paper Header
            RowLayout {
                visible: root.showHeader && !root.customChrome
                Layout.fillWidth: true
                spacing: RetroTokens.spaceSm

                Text {
                    text: root.title
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                    font.letterSpacing: 0.4
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.isLocked
                        cursorShape: root.isLocked ? Qt.ArrowCursor : Qt.SizeAllCursor

                        property real startX: 0
                        property real startY: 0

                        onPressed: function(mouse) {
                            startX = mouse.x;
                            startY = mouse.y;
                        }

                        onPositionChanged: function(mouse) {
                            if (!pressed || root.isLocked) {
                                return;
                            }
                            const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
                            const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
                            const nextX = root.widgetX + (mouse.x - startX);
                            const nextY = root.widgetY + (mouse.y - startY);
                            root.widgetX = LayoutStore.clamp(Math.round(nextX), 0, Math.max(0, scrW - root.widgetWidth));
                            root.widgetY = LayoutStore.clamp(
                                Math.round(nextY),
                                LayoutStore.topRailInset,
                                Math.max(LayoutStore.topRailInset, scrH - root.widgetHeight)
                            );
                        }

                        onReleased: root.persistGeometry()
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

                // Contextual secondary window controls (hidden at rest, fade in on card hover)
                RowLayout {
                    id: contextualBar
                    spacing: RetroTokens.spaceXs
                    opacity: root.showContextualControls ? 1.0 : 0.0
                    visible: opacity > 0.01

                    Behavior on opacity {
                        NumberAnimation { duration: RetroTokens.durationState }
                    }

                    // Switch monitor pill (shown when 2+ monitors are connected)
                    Rectangle {
                        id: monBtn
                        visible: Quickshell.screens.length > 1
                        readonly property bool hovered: monMouse.containsMouse

                        implicitWidth: monSwitchLabel.implicitWidth + 10
                        implicitHeight: 20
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

                        implicitWidth: 20
                        implicitHeight: 20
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
                            onClicked: root.widgetLocked = !root.widgetLocked
                        }
                    }

                    // Hide widget pill
                    Rectangle {
                        id: closeBtn
                        readonly property bool hovered: closeMouse.containsMouse

                        implicitWidth: 20
                        implicitHeight: 20
                        radius: RetroTokens.radiusSm
                        color: closeBtn.hovered ? RetroTokens.errorContainer : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: closeBtn.hovered ? RetroTokens.error : RetroTokens.outlineVariant

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: closeBtn.hovered ? RetroTokens.error : RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                            font.bold: true
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.widgetVisible = false;
                                LayoutStore.setWidgetVisible(root.widgetId, false);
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

        // Contextual floating control pill for customChrome widgets (e.g. Open Book Journal)
        Rectangle {
            visible: root.customChrome && opacity > 0.01
            opacity: root.showContextualControls ? 0.96 : 0.0
            z: 20
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.rightMargin: 10
            implicitWidth: customChromeRow.implicitWidth + 10
            implicitHeight: 24
            radius: 12
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary

            Behavior on opacity {
                NumberAnimation { duration: RetroTokens.durationState }
            }

            RowLayout {
                id: customChromeRow
                anchors.centerIn: parent
                spacing: 4

                // Drag handle for customChrome widgets
                Text {
                    text: "⋮⋮"
                    color: root.isLocked ? RetroTokens.outlineVariant : RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 11
                    font.bold: true

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        enabled: !root.isLocked
                        cursorShape: root.isLocked ? Qt.ArrowCursor : Qt.SizeAllCursor

                        property real startX: 0
                        property real startY: 0

                        onPressed: function(mouse) {
                            startX = mouse.x;
                            startY = mouse.y;
                        }
                        onPositionChanged: function(mouse) {
                            if (!pressed || root.isLocked) {
                                return;
                            }
                            const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
                            const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
                            root.widgetX = LayoutStore.clamp(Math.round(root.widgetX + (mouse.x - startX)), 0, Math.max(0, scrW - root.widgetWidth));
                            root.widgetY = LayoutStore.clamp(
                                Math.round(root.widgetY + (mouse.y - startY)),
                                LayoutStore.topRailInset,
                                Math.max(LayoutStore.topRailInset, scrH - root.widgetHeight)
                            );
                        }
                        onReleased: root.persistGeometry()
                    }
                }

                Text {
                    visible: Quickshell.screens.length > 1
                    text: "⇄"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.moveToNextMonitor()
                    }
                }

                Text {
                    text: root.isLocked ? "󰌾" : "󰌿"
                    color: root.isLocked ? RetroTokens.secondary : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.widgetLocked = !root.widgetLocked
                    }
                }

                Text {
                    text: "×"
                    color: RetroTokens.error
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 11
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.widgetVisible = false;
                            LayoutStore.setWidgetVisible(root.widgetId, false);
                        }
                    }
                }
            }
        }

        // Tactile bottom-right resize grip (contextual on hover, hidden while locked)
        Rectangle {
            id: resizeGrip
            visible: !root.isLocked && opacity > 0.01
            readonly property bool hovered: resizeMouse.containsMouse

            width: 11
            height: 11
            radius: 3
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: root.customChrome ? 4 : -10
            color: resizeGrip.hovered ? RetroTokens.mustard : RetroTokens.outlineVariant
            border.width: resizeGrip.hovered ? 1 : 0
            border.color: RetroTokens.primary
            opacity: root.showContextualControls ? (resizeGrip.hovered ? 1.0 : 0.72) : 0.0

            Behavior on opacity {
                NumberAnimation { duration: RetroTokens.durationState }
            }

            MouseArea {
                id: resizeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeFDiagCursor

                property real startX: 0
                property real startY: 0

                onPressed: function(mouse) {
                    startX = mouse.x;
                    startY = mouse.y;
                }

                onPositionChanged: function(mouse) {
                    if (!pressed || root.isLocked) {
                        return;
                    }
                    const scrW = root.assignedScreen ? root.assignedScreen.width : 1920;
                    const scrH = root.assignedScreen ? root.assignedScreen.height : 1080;
                    const maxAllowedW = Math.min(root.maxWidth, Math.max(root.minWidth, scrW - root.widgetX));
                    const maxAllowedH = Math.min(root.maxHeight, Math.max(root.minHeight, scrH - root.widgetY));
                    const nextW = root.widgetWidth + (mouse.x - startX);
                    const nextH = root.widgetHeight + (mouse.y - startY);
                    root.widgetWidth = LayoutStore.clamp(Math.round(nextW), root.minWidth, maxAllowedW);
                    root.widgetHeight = LayoutStore.clamp(Math.round(nextH), root.minHeight, maxAllowedH);
                }

                onReleased: root.persistGeometry()
            }
        }
    }
}
