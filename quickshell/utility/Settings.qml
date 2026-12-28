pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// SETTINGS — CENTRALIZED COZY RETRO PREFERENCES PANEL (Phase 8)
// =============================================================================
// - Strictly lazy-loaded inside Dynamic Island (0 idle RAM when closed).
// - Category pages are ALSO lazy-loaded via `categoryLoader` so only the
//   active category's controls are instantiated in memory.
// - Event-driven bindings directly to SettingsStore, LayoutStore, ClockStore,
//   NotificationService, ScreenTimeService, and Theme (zero polling).
FocusScope {
    id: root

    signal requestClose()

    property string activeCategory: "appearance"
    property bool confirmReset: false

    readonly property var categories: [
        { id: "appearance", label: "Appearance", glyph: "󰏘", subtitle: "Theme harmony, window opacity & blur" },
        { id: "desktop",    label: "Desktop",    glyph: "󰍹", subtitle: "Top Rail, Island & workspace bar" },
        { id: "widgets",    label: "Widgets",    glyph: "󰕰", subtitle: "Visibility, lock & resize controls" },
        { id: "clock",      label: "Clock",      glyph: "󰥔", subtitle: "12H/24H format, seconds & timezone" },
        { id: "behavior",   label: "Behavior",   glyph: "󰒓", subtitle: "Focus, hover timing & motion" }
    ]

    function currentCategoryMeta() {
        for (let i = 0; i < root.categories.length; i++) {
            if (root.categories[i].id === root.activeCategory) {
                return root.categories[i];
            }
        }
        return root.categories[0];
    }

    function componentForCategory(catId) {
        if (catId === "desktop") return desktopPageComponent;
        if (catId === "widgets") return widgetsPageComponent;
        if (catId === "clock") return clockPageComponent;
        if (catId === "behavior") return behaviorPageComponent;
        return appearancePageComponent;
    }

    Keys.onEscapePressed: function(event) {
        if (root.confirmReset) {
            root.confirmReset = false;
            event.accepted = true;
            return;
        }
        root.requestClose();
        event.accepted = true;
    }

    // Reusable Cozy Retro toggle setting row
    component ToggleRow: Rectangle {
        id: trow
        property string title: ""
        property string description: ""
        property bool checked: false
        property bool enabledRow: true
        signal toggled(bool nextValue)

        Layout.fillWidth: true
        implicitHeight: Math.max(46, rowContent.implicitHeight + 16)
        radius: RetroTokens.radiusSm
        color: rowHover.hovered && trow.enabledRow ? RetroTokens.stickyCream : RetroTokens.surfaceBright
        border.width: RetroTokens.borderHairline
        border.color: rowHover.hovered && trow.enabledRow ? RetroTokens.primary : RetroTokens.outlineVariant
        opacity: trow.enabledRow ? 1.0 : 0.52

        Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

        HoverHandler { id: rowHover }

        RowLayout {
            id: rowContent
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: RetroTokens.spaceMd

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: trow.title
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodyMd
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    visible: trow.description.length > 0
                    text: trow.description
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            // Tactile Cozy Retro switch pill
            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 24
                radius: 12
                color: trow.checked ? RetroTokens.mustard : RetroTokens.surfaceContainerHigh
                border.width: RetroTokens.borderHairline
                border.color: trow.checked ? RetroTokens.primary : RetroTokens.outline

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    anchors.verticalCenter: parent.verticalCenter
                    x: trow.checked ? (parent.width - width - 3) : 3
                    color: trow.checked ? RetroTokens.primary : RetroTokens.surfaceBright
                    border.width: 1
                    border.color: RetroTokens.primary

                    Behavior on x { NumberAnimation { duration: RetroTokens.durationState; easing.type: Easing.OutCubic } }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: trow.enabledRow
            cursorShape: Qt.PointingHandCursor
            onClicked: trow.toggled(!trow.checked)
        }
    }

    // Reusable Cozy Retro segmented option row
    component SegmentedRow: Rectangle {
        id: srow
        property string title: ""
        property string description: ""
        property var options: [] // [{ label, value }]
        property var currentValue: null
        property bool enabledRow: true
        signal selected(var value)

        Layout.fillWidth: true
        implicitHeight: segLayout.implicitHeight + 16
        radius: RetroTokens.radiusSm
        color: RetroTokens.surfaceBright
        border.width: RetroTokens.borderHairline
        border.color: RetroTokens.outlineVariant
        opacity: srow.enabledRow ? 1.0 : 0.52

        ColumnLayout {
            id: segLayout
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: RetroTokens.spaceSm

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: srow.title
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textBodyMd
                        font.bold: true
                    }

                    Text {
                        visible: srow.description.length > 0
                        text: srow.description
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontBody
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }

                RowLayout {
                    spacing: 4

                    Repeater {
                        model: srow.options

                        delegate: Rectangle {
                            id: segChip
                            required property var modelData
                            readonly property bool active: srow.currentValue === modelData.value
                            readonly property bool hovered: segMouse.containsMouse

                            implicitWidth: segTxt.implicitWidth + 16
                            implicitHeight: 26
                            radius: RetroTokens.radiusSm
                            color: segChip.active
                                ? RetroTokens.mustard
                                : (segChip.hovered && srow.enabledRow ? RetroTokens.stickyCream : RetroTokens.surfaceContainer)
                            border.width: RetroTokens.borderHairline
                            border.color: segChip.active ? RetroTokens.primary : RetroTokens.outlineVariant

                            Text {
                                id: segTxt
                                anchors.centerIn: parent
                                text: segChip.modelData.label
                                color: segChip.active ? RetroTokens.primary : RetroTokens.textPrimary
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: 11
                                font.bold: segChip.active
                            }

                            MouseArea {
                                id: segMouse
                                anchors.fill: parent
                                enabled: srow.enabledRow
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: srow.selected(segChip.modelData.value)
                            }
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceMd

        // --- LEFT SIDEBAR: Categories + Storage Status + Reset ---
        Rectangle {
            Layout.preferredWidth: 178
            Layout.fillHeight: true
            radius: RetroTokens.radiusMd
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.outline

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "SETTINGS"
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontHeadline
                        font.pixelSize: RetroTokens.textHeadlineSm
                        font.bold: true
                        font.letterSpacing: 0.4
                    }

                    Text {
                        text: "Cozy Retro Desktop"
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: RetroTokens.outlineVariant
                }

                // Category navigation buttons
                Repeater {
                    model: root.categories

                    delegate: Rectangle {
                        id: catBtn
                        required property var modelData
                        readonly property bool selected: root.activeCategory === modelData.id
                        readonly property bool hovered: catMouse.containsMouse

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: RetroTokens.radiusSm
                        color: catBtn.selected
                            ? RetroTokens.mustard
                            : (catBtn.hovered ? RetroTokens.stickyCream : "transparent")
                        border.width: catBtn.selected ? RetroTokens.borderHairline : 0
                        border.color: RetroTokens.primary

                        Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: catBtn.modelData.glyph
                                color: catBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 13
                            }

                            Text {
                                text: catBtn.modelData.label
                                color: catBtn.selected ? RetroTokens.primary : RetroTokens.textPrimary
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: RetroTokens.textLabelMd
                                font.bold: catBtn.selected
                                Layout.fillWidth: true
                            }
                        }

                        MouseArea {
                            id: catMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.confirmReset = false;
                                root.activeCategory = catBtn.modelData.id;
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: RetroTokens.outlineVariant
                }

                Text {
                    Layout.fillWidth: true
                    text: SettingsStore.corrupted
                        ? "Recovered defaults"
                        : "Saved in ~/.config/arch-dotfiles"
                    color: SettingsStore.corrupted ? RetroTokens.terracotta : RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                }

                // Two-step confirmed Reset Defaults (preferences only; never deletes widget data)
                Rectangle {
                    id: resetBtn
                    readonly property bool hovered: resetMouse.containsMouse
                    Layout.fillWidth: true
                    implicitHeight: 28
                    radius: RetroTokens.radiusSm
                    color: root.confirmReset
                        ? RetroTokens.errorContainer
                        : (resetBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceContainer)
                    border.width: RetroTokens.borderHairline
                    border.color: root.confirmReset ? RetroTokens.error : RetroTokens.outlineVariant

                    Text {
                        anchors.centerIn: parent
                        text: root.confirmReset ? "Confirm Reset?" : "Reset Defaults"
                        color: root.confirmReset ? RetroTokens.error : RetroTokens.textPrimary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 11
                        font.bold: root.confirmReset
                    }

                    MouseArea {
                        id: resetMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.confirmReset) {
                                root.confirmReset = true;
                            } else {
                                root.confirmReset = false;
                                SettingsStore.resetDefaults();
                            }
                        }
                    }
                }
            }
        }

        // --- RIGHT CONTENT PANE: Active Lazy-Loaded Category Page ---
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm

            // Category header strip
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.currentCategoryMeta().glyph
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 16
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: root.currentCategoryMeta().label
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontHeadline
                        font.pixelSize: RetroTokens.textHeadlineSm
                        font.bold: true
                    }

                    Text {
                        text: root.currentCategoryMeta().subtitle
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontBody
                        font.pixelSize: 11
                    }
                }
            }

            // Corrupt recovery notice (only shown when relevant)
            Rectangle {
                visible: SettingsStore.errorMessage.length > 0
                Layout.fillWidth: true
                implicitHeight: errMsgTxt.implicitHeight + 10
                radius: RetroTokens.radiusSm
                color: RetroTokens.errorContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.error

                Text {
                    id: errMsgTxt
                    anchors.fill: parent
                    anchors.margins: 5
                    text: SettingsStore.errorMessage
                    color: RetroTokens.textOnErrorContainer
                    font.family: RetroTokens.fontBody
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
            }

            // Scrollable host with strictly lazy-loaded active category component
            Flickable {
                id: pageFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: Math.max(height, categoryLoader.implicitHeight)
                clip: true

                Loader {
                    id: categoryLoader
                    width: pageFlick.width
                    sourceComponent: root.componentForCategory(root.activeCategory)
                }
            }
        }
    }

    // =========================================================================
    // Category 1: APPEARANCE (Lazy Component)
    // =========================================================================
    Component {
        id: appearancePageComponent

        ColumnLayout {
            spacing: 8

            ToggleRow {
                title: "Dynamic Matugen Wallpaper Harmony"
                description: "Blend Cozy Retro accents and paper tint with tones extracted from your wallpaper while preserving high ink readability."
                checked: SettingsStore.dynamicThemeHarmony
                onToggled: function(v) { SettingsStore.setDynamicThemeHarmony(v); }
            }

            SegmentedRow {
                title: "Wallpaper Accent Strength"
                description: "Controls how strongly Matugen wallpaper tones harmonize into RetroTokens."
                enabledRow: SettingsStore.dynamicThemeHarmony
                currentValue: SettingsStore.themeHarmonyStrength
                options: [
                    { label: "Subtle", value: 0.5 },
                    { label: "Balanced", value: 1.0 },
                    { label: "Vivid", value: 1.4 }
                ]
                onSelected: function(v) { SettingsStore.setThemeHarmonyStrength(v); }
            }

            ToggleRow {
                title: "Stepped Paper Card Shadows"
                description: "Zero-blur layered offset shadows beneath Cozy Retro stationery cards and floating capsules."
                checked: SettingsStore.cardShadowsEnabled
                onToggled: function(v) { SettingsStore.setCardShadowsEnabled(v); }
            }

            ToggleRow {
                title: "Window Transparency"
                description: "Make active & inactive app windows slightly translucent (fullscreen stays 100% solid; press Super + O to toggle opaque per window)."
                checked: SettingsStore.windowTransparencyEnabled
                onToggled: function(v) { SettingsStore.setWindowTransparencyEnabled(v); }
            }

            SegmentedRow {
                title: "Window Opacity Level"
                description: "Active / inactive opacity preset applied live to Hyprland (Minimal 96/90%, Subtle 92/86%, Glass 85/78%)."
                enabledRow: SettingsStore.windowTransparencyEnabled
                currentValue: SettingsStore.windowOpacityPreset
                options: [
                    { label: "Minimal", value: "minimal" },
                    { label: "Subtle",  value: "subtle" },
                    { label: "Glass",   value: "glass" }
                ]
                onSelected: function(v) { SettingsStore.setWindowOpacityPreset(v); }
            }

            ToggleRow {
                title: "Lightweight Window Blur"
                description: "Low-overhead 1-pass Hyprland blur (size 4, passes 1) behind translucent windows so text stays readable."
                enabledRow: SettingsStore.windowTransparencyEnabled
                checked: SettingsStore.windowBlurEnabled
                onToggled: function(v) { SettingsStore.setWindowBlurEnabled(v); }
            }

            // Live Matugen status & hot-reload card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: matugenRow.implicitHeight + 16
                radius: RetroTokens.radiusSm
                color: RetroTokens.stickyCream
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                RowLayout {
                    id: matugenRow
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: RetroTokens.spaceSm

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: Theme.matugenLoaded
                                ? "Matugen Palette: Active (Hot-Reload Enabled)"
                                : "Matugen Palette: Using Cozy Retro Fallback"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                            font.bold: true
                        }

                        Text {
                            text: "Applies to Quickshell & Hyprland borders only. External apps (GTK/Qt/Brave/VS Code) are untouched."
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        id: reloadMatBtn
                        readonly property bool hovered: reloadMatMouse.containsMouse
                        implicitWidth: reloadMatTxt.implicitWidth + 16
                        implicitHeight: 28
                        radius: RetroTokens.radiusSm
                        color: reloadMatBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.primary

                        Text {
                            id: reloadMatTxt
                            anchors.centerIn: parent
                            text: "↻ Reload"
                            color: RetroTokens.primary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: 11
                            font.bold: true
                        }

                        MouseArea {
                            id: reloadMatMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theme.reloadTheme()
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Category 2: DESKTOP (Lazy Component)
    // =========================================================================
    Component {
        id: desktopPageComponent

        ColumnLayout {
            spacing: 8

            ToggleRow {
                title: "Floating Top Rail"
                description: "Show the 48 px top bar on every monitor. Even when hidden, Super + A / Space / C still open Dynamic Island."
                checked: SettingsStore.topRailVisible
                onToggled: function(v) { SettingsStore.setTopRailVisible(v); }
            }

            ToggleRow {
                title: "Dynamic Island Pill"
                description: "Show the centered music & utility capsule on the Floating Top Rail."
                enabledRow: SettingsStore.topRailVisible
                checked: SettingsStore.dynamicIslandVisible
                onToggled: function(v) { SettingsStore.setDynamicIslandVisible(v); }
            }

            ToggleRow {
                title: "Productivity Dashboard Layer"
                description: "Master visibility for desktop planner widgets (same as Super + D)."
                checked: LayoutStore.dashboardVisible
                onToggled: function(v) { LayoutStore.setDashboardVisible(v); }
            }

            ToggleRow {
                title: "Workspace Monitor Prefix"
                description: "Display output name prefix (e.g. DP-1, eDP-1) inside the Workspace Indicator capsule."
                enabledRow: SettingsStore.topRailVisible
                checked: SettingsStore.workspaceShowMonitorLabel
                onToggled: function(v) { SettingsStore.setWorkspaceShowMonitorLabel(v); }
            }

            ToggleRow {
                title: "Workspace Scroll-Wheel Switching"
                description: "Scroll over the Workspace Indicator pill to cycle workspaces on that monitor."
                enabledRow: SettingsStore.topRailVisible
                checked: SettingsStore.workspaceScrollEnabled
                onToggled: function(v) { SettingsStore.setWorkspaceScrollEnabled(v); }
            }
        }
    }

    // =========================================================================
    // Category 3: WIDGETS (Lazy Component — Bound Directly to LayoutStore)
    // =========================================================================
    Component {
        id: widgetsPageComponent

        ColumnLayout {
            spacing: 8

            ToggleRow {
                title: "Layout Edit / Resize Mode"
                description: "Show persistent − / + resize buttons and 22×22 corner grips on all unlocked widgets (same as Super + Shift + D)."
                checked: LayoutStore.editMode
                onToggled: function(v) {
                    if (LayoutStore.editMode !== v) {
                        LayoutStore.toggleEditMode();
                    }
                }
            }

            ToggleRow {
                title: "Lock All Desktop Widgets"
                description: "Prevent accidental dragging or resizing across every widget without losing saved positions."
                checked: SettingsStore.widgetsLockedAll
                onToggled: function(v) { SettingsStore.setWidgetsLockedAll(v); }
            }

            ToggleRow {
                title: "Reveal Header Controls on Hover"
                description: "Fade in monitor switch, lock, resize, and hide buttons when hovering a widget card."
                checked: SettingsStore.widgetHoverControls
                onToggled: function(v) { SettingsStore.setWidgetHoverControls(v); }
            }

            // Per-widget recovery header + Show All
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2

                Text {
                    text: LayoutStore.hiddenWidgetCount > 0
                        ? ("WIDGET VISIBILITY (" + LayoutStore.hiddenWidgetCount + " HIDDEN)")
                        : "WIDGET VISIBILITY (ALL SHOWN)"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: 11
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    id: showAllWdgBtn
                    readonly property bool hovered: showAllWdgMouse.containsMouse
                    implicitWidth: showAllWdgTxt.implicitWidth + 16
                    implicitHeight: 24
                    radius: RetroTokens.radiusSm
                    color: showAllWdgBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.primary

                    Text {
                        id: showAllWdgTxt
                        anchors.centerIn: parent
                        text: "Show All"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: 10
                        font.bold: true
                    }

                    MouseArea {
                        id: showAllWdgMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: LayoutStore.showAllWidgets()
                    }
                }
            }

            // 2-Column widget catalog toggles
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: LayoutStore.widgetCatalog

                    delegate: Rectangle {
                        id: wdgTile
                        required property var modelData
                        readonly property bool shown: LayoutStore.isWidgetVisible(modelData.id)
                        readonly property string monName: LayoutStore.widgetMonitorName(modelData.id)

                        Layout.fillWidth: true
                        implicitHeight: 42
                        radius: RetroTokens.radiusSm
                        color: wdgTile.shown ? RetroTokens.surfaceBright : RetroTokens.surfaceContainer
                        border.width: RetroTokens.borderHairline
                        border.color: wdgTile.shown ? RetroTokens.outlineVariant : RetroTokens.terracotta

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: wdgTile.modelData.glyph
                                color: wdgTile.shown ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 13
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: wdgTile.modelData.title
                                    color: RetroTokens.textPrimary
                                    font.family: RetroTokens.fontBody
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: (wdgTile.shown ? "Visible" : "Hidden")
                                        + (wdgTile.monName.length > 0 ? (" • " + wdgTile.monName) : "")
                                    color: wdgTile.shown ? RetroTokens.olive : RetroTokens.terracotta
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 9
                                }
                            }

                            Rectangle {
                                implicitWidth: wdgActTxt.implicitWidth + 12
                                implicitHeight: 22
                                radius: 4
                                color: wdgTile.shown ? RetroTokens.surfaceContainer : RetroTokens.mustard
                                border.width: 1
                                border.color: RetroTokens.primary

                                Text {
                                    id: wdgActTxt
                                    anchors.centerIn: parent
                                    text: wdgTile.shown ? "Hide" : "Restore"
                                    color: RetroTokens.primary
                                    font.family: RetroTokens.fontLabel
                                    font.pixelSize: 10
                                    font.bold: !wdgTile.shown
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: LayoutStore.toggleWidgetVisible(wdgTile.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Category 4: CLOCK (Lazy Component — Bound Directly to ClockStore)
    // =========================================================================
    Component {
        id: clockPageComponent

        ColumnLayout {
            spacing: 8

            SegmentedRow {
                title: "Clock Time Format"
                description: "Applies immediately to Flip Clock and the Utility Center header readout."
                currentValue: ClockStore.use24Hour
                options: [
                    { label: "12-Hour", value: false },
                    { label: "24-Hour", value: true }
                ]
                onSelected: function(v) { ClockStore.setUse24Hour(v === true); }
            }

            ToggleRow {
                title: "Show Seconds (:ss)"
                description: "Updates Flip Clock every second when enabled; minute-only mode uses fewer wakeups."
                checked: ClockStore.showSeconds
                onToggled: function(v) { ClockStore.setShowSeconds(v); }
            }

            // Timezone label override (bound directly to ClockStore.timezoneOverride)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: tzCol.implicitHeight + 16
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                ColumnLayout {
                    id: tzCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Timezone Label"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodyMd
                            font.bold: true
                        }

                        Text {
                            text: "Active display label: " + ClockStore.detectTimezoneLabel(new Date())
                                + (ClockStore.timezoneOverride.length > 0 ? " (custom)" : " (auto-detected)")
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: [
                                { label: "Auto", value: "" },
                                { label: "WIB",  value: "WIB" },
                                { label: "WITA", value: "WITA" },
                                { label: "WIT",  value: "WIT" },
                                { label: "UTC",  value: "UTC" }
                            ]

                            delegate: Rectangle {
                                id: tzChip
                                required property var modelData
                                readonly property bool active: ClockStore.timezoneOverride === modelData.value

                                implicitWidth: tzChipTxt.implicitWidth + 14
                                implicitHeight: 26
                                radius: RetroTokens.radiusSm
                                color: tzChip.active ? RetroTokens.mustard : RetroTokens.surfaceContainer
                                border.width: RetroTokens.borderHairline
                                border.color: tzChip.active ? RetroTokens.primary : RetroTokens.outlineVariant

                                Text {
                                    id: tzChipTxt
                                    anchors.centerIn: parent
                                    text: tzChip.modelData.label
                                    color: tzChip.active ? RetroTokens.primary : RetroTokens.textPrimary
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 10
                                    font.bold: tzChip.active
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        ClockStore.setTimezoneOverride(tzChip.modelData.value);
                                        tzInput.text = tzChip.modelData.value;
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 26
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.surfaceContainerLow
                            border.width: RetroTokens.borderHairline
                            border.color: tzInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                            TextInput {
                                id: tzInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 11
                                maximumLength: 16
                                clip: true
                                Component.onCompleted: text = ClockStore.timezoneOverride

                                Keys.onReturnPressed: ClockStore.setTimezoneOverride(text)
                                Keys.onEnterPressed: ClockStore.setTimezoneOverride(text)
                                Keys.onEscapePressed: function(event) {
                                    tzInput.focus = false;
                                    event.accepted = true;
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "Custom label..."
                                    color: RetroTokens.textMuted
                                    font: tzInput.font
                                    visible: tzInput.text.length === 0
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth: applyTzTxt.implicitWidth + 14
                            implicitHeight: 26
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.mustard
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.primary

                            Text {
                                id: applyTzTxt
                                anchors.centerIn: parent
                                text: "Set"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClockStore.setTimezoneOverride(tzInput.text)
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Category 5: BEHAVIOR (Lazy Component)
    // =========================================================================
    Component {
        id: behaviorPageComponent

        ColumnLayout {
            spacing: 8

            ToggleRow {
                title: "Lightweight UI Animations"
                description: "Enable smooth state transitions across capsules, buttons, and Dynamic Island. Disable for instant response."
                checked: SettingsStore.animationsEnabled
                onToggled: function(v) { SettingsStore.setAnimationsEnabled(v); }
            }

            SegmentedRow {
                title: "Widget Hover Control Hold"
                description: "How long contextual widget header controls stay visible after your pointer leaves the card."
                currentValue: SettingsStore.widgetHoverHoldMs
                options: [
                    { label: "200 ms", value: 200 },
                    { label: "420 ms", value: 420 },
                    { label: "700 ms", value: 700 }
                ]
                onSelected: function(v) { SettingsStore.setWidgetHoverHoldMs(Number(v)); }
            }

            ToggleRow {
                title: "Auto-Release Widget Input on App Focus"
                description: "Release keyboard focus from desktop widgets automatically when focus-follows-mouse activates an app window."
                checked: SettingsStore.autoReleaseWidgetInput
                onToggled: function(v) { SettingsStore.setAutoReleaseWidgetInput(v); }
            }

            ToggleRow {
                title: "Immediate Keyboard Focus on Overlay Open"
                description: "Use exclusive layer focus while Dynamic Island / Clipboard / Search is open so you can type without moving the mouse."
                checked: SettingsStore.islandExclusiveFocus
                onToggled: function(v) { SettingsStore.setIslandExclusiveFocus(v); }
            }

            ToggleRow {
                title: "Do Not Disturb (Notifications)"
                description: "Silence unread notification counters in the Dynamic Island capsule."
                checked: NotificationService.dndEnabled
                onToggled: function(v) {
                    if (NotificationService.dndEnabled !== v) {
                        NotificationService.toggleDnd();
                    }
                }
            }

            ToggleRow {
                title: "Pause Screen Time Tracking"
                description: "Temporarily pause event-driven Hyprland application usage logging."
                checked: ScreenTimeService.trackingPaused
                onToggled: function(v) { ScreenTimeService.setPaused(v); }
            }
        }
    }
}
