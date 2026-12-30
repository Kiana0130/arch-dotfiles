pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

// =============================================================================
// RetroButton — Reusable Cozy Retro Interactive Button / Action Chip
// =============================================================================
// Implements all 6 UI/UX principles with zero software-rendering overhead:
//  1. Visual Hierarchy : variant ("primary" | "secondary" | "ghost" | "danger" | "success")
//  2. Spacing System   : Strict RetroTokens.space* padding
//  3. Type Scale       : RetroTokens.fontLabel / fontMono + textLabelSm / textLabelMd / textMicro
//  4. Semantic Color   : Built-in semantic palette mapping
//  5. Ergonomic Target : Default hitSm (26px) / hitMd (30px) / hitLg (34px)
//  6. Micro-Interaction: Smooth hover tint + tactile press scale (respects SettingsStore)
Rectangle {
    id: btn

    property string text: ""
    property string icon: ""
    property string variant: "secondary" // "primary" | "secondary" | "ghost" | "danger" | "success"
    property bool active: false
    property bool enabledButton: true
    property int controlHeight: RetroTokens.hitSm
    property int horizontalPadding: RetroTokens.spaceMd
    property int fontSize: RetroTokens.textLabelSm
    property bool monoFont: false
    property bool pill: false

    readonly property bool hovered: btnMouse.containsMouse && btn.enabledButton
    readonly property bool pressed: btnMouse.pressed && btn.enabledButton

    signal clicked()

    implicitWidth: Math.max(btn.controlHeight, btnRow.implicitWidth + btn.horizontalPadding * 2)
    implicitHeight: btn.controlHeight
    radius: btn.pill ? Math.round(btn.controlHeight / 2) : RetroTokens.radiusSm

    color: {
        if (btn.variant === "danger") {
            if (btn.active || btn.hovered) return RetroTokens.errorContainer;
            return RetroTokens.surfaceContainer;
        }
        if (btn.variant === "success") {
            if (btn.active) return RetroTokens.success;
            return btn.hovered ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer;
        }
        if (btn.variant === "primary" || btn.active) {
            return btn.hovered ? RetroTokens.caramel : RetroTokens.mustard;
        }
        if (btn.variant === "ghost") {
            return btn.hovered ? RetroTokens.stickyCream : "transparent";
        }
        // "secondary"
        return btn.hovered ? RetroTokens.stickyCream : RetroTokens.surfaceContainer;
    }

    border.width: (btn.variant === "ghost" && !btn.active && !btn.hovered) ? 0 : RetroTokens.borderHairline
    border.color: {
        if (btn.variant === "danger") {
            return (btn.active || btn.hovered) ? RetroTokens.error : RetroTokens.outlineVariant;
        }
        if (btn.variant === "success" && btn.active) {
            return RetroTokens.success;
        }
        if (btn.variant === "primary" || btn.active || btn.hovered) {
            return RetroTokens.primary;
        }
        return RetroTokens.outline;
    }

    opacity: btn.enabledButton ? 1.0 : 0.45
    scale: btn.pressed ? 0.96 : 1.0

    Behavior on color {
        ColorAnimation { duration: RetroTokens.durationState }
    }
    Behavior on scale {
        NumberAnimation { duration: RetroTokens.durationPress; easing.type: Easing.OutCubic }
    }

    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: RetroTokens.spaceXs

        Text {
            visible: btn.icon.length > 0
            text: btn.icon
            color: {
                if (btn.variant === "danger") return RetroTokens.error;
                if (btn.variant === "success" && btn.active) return RetroTokens.textOnPrimary;
                if (btn.variant === "primary" || btn.active) return RetroTokens.primary;
                return RetroTokens.textMuted;
            }
            font.family: RetroTokens.fontMono
            font.pixelSize: btn.fontSize + 1
        }

        Text {
            visible: btn.text.length > 0
            text: btn.text
            color: {
                if (btn.variant === "danger") return RetroTokens.error;
                if (btn.variant === "success" && btn.active) return RetroTokens.textOnPrimary;
                if (btn.variant === "primary" || btn.active) return RetroTokens.primary;
                return RetroTokens.textPrimary;
            }
            font.family: btn.monoFont ? RetroTokens.fontMono : RetroTokens.fontLabel
            font.pixelSize: btn.fontSize
            font.bold: btn.variant === "primary" || btn.active || btn.variant === "danger"
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        enabled: btn.enabledButton
        hoverEnabled: true
        cursorShape: btn.enabledButton ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: btn.clicked()
    }
}
