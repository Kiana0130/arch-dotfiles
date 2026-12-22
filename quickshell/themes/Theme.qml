pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Reactive Matugen Theme & Wallpaper Apply Singleton (Cozy Retro Planner).
// Watches `${XDG_CACHE_HOME:-$HOME/.cache}/arch-dotfiles/theme/colors.json`
// with atomic hot reload and Cozy Retro warm-paper fallbacks.
QtObject {
    id: root

    // --- Default Cozy Retro Planner Fallback Palette ---
    readonly property color defaultBackground: "#F5ECD7"
    readonly property color defaultSurface: "#FFFDF7"
    readonly property color defaultSurfaceAlt: "#F3EBDA"
    readonly property color defaultText: "#2C1D11"
    readonly property color defaultMuted: "#5A4636"
    readonly property color defaultBorder: "#6E5846"
    readonly property color defaultAccent: "#E2AE46"
    readonly property color defaultAccentContainer: "#F7DA88"
    readonly property color defaultOnAccent: "#322011"
    readonly property color defaultSuccess: "#5C6B3C"
    readonly property color defaultWarning: "#C88A4B"
    readonly property color defaultDanger: "#BA1A1A"

    // --- Active Reactive Base Palette ---
    property color background: defaultBackground
    property color surface: defaultSurface
    property color surfaceAlt: defaultSurfaceAlt
    property color text: defaultText
    property color muted: defaultMuted
    property color border: defaultBorder
    property color accent: defaultAccent
    property color accentContainer: defaultAccentContainer
    property color onAccent: defaultOnAccent
    property color success: defaultSuccess
    property color warning: defaultWarning
    property color danger: defaultDanger

    // --- Wallpaper-Derived Matugen Tonal Roles (Consumed by RetroTokens) ---
    property color cozyPrimary: "#7F5700"
    property color cozyPrimaryContainer: "#F7DA88"
    property color cozySecondary: "#C88A4B"
    property color cozySecondaryContainer: "#E2AE46"
    property color cozyTertiary: "#B85D3B"
    property color cozyTertiaryContainer: "#F5DEC4"
    property color cozySurface: "#F9F3E4"
    property color cozySurfaceBright: "#FFFDF7"
    property color cozySurfaceContainer: "#F3EBDA"
    property color cozySurfaceContainerHigh: "#EAE0CA"
    property color cozyOutline: "#6E5846"
    property color cozyOutlineVariant: "#B8A593"
    property color cozyOnSurface: "#2C1D11"
    property color cozyDarkSurface: "#463325"
    property color cozyDarkAccent: "#E2AE46"

    // --- Shared Metric / Font Tokens ---
    readonly property int radiusSmall: 6
    readonly property int radiusMedium: 12
    readonly property int radiusLarge: 18
    readonly property int topRailHeight: 48
    readonly property int topRailCapsuleHeight: 36
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property int fontSizeSmall: 11
    readonly property int fontSizeMedium: 13
    readonly property int fontSizeLarge: 16

    // --- Runtime Matugen Cache Path (Outside Git) ---
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")
    readonly property string matugenThemePath: root.cacheHome + "/arch-dotfiles/theme/colors.json"
    property bool matugenLoaded: false
    property string lastThemeError: ""

    // Persistent wallpaper-apply process owned by Theme singleton so closing
    // Dynamic Island (which unloads Wallpapers.qml) NEVER aborts set-wallpaper.sh.
    property bool applyingWallpaper: false
    property string wallpaperApplyStatus: ""
    property string wallpaperApplyError: ""
    property string lastAppliedOutput: "all"
    property string lastAppliedImage: ""

    signal wallpaperApplied(string outputName, string imagePath)

    function applyWallpaper(scriptPath, imagePath, outputName) {
        if (!scriptPath || !imagePath) {
            return;
        }
        const targetOut = (typeof outputName === "string" && outputName.trim().length > 0) ? outputName.trim() : "all";
        root.lastAppliedOutput = targetOut;
        root.lastAppliedImage = imagePath;
        root.applyingWallpaper = true;
        root.wallpaperApplyError = "";
        root.wallpaperApplyStatus = targetOut === "all"
            ? "Applying wallpaper to all monitors..."
            : ("Applying wallpaper to " + targetOut + "...");
        const args = targetOut === "all"
            ? [scriptPath, imagePath]
            : [scriptPath, "--output", targetOut, imagePath];
        root.wallpaperApplyProcess.exec(args);
    }

    function reloadTheme() {
        // Re-attach FileView watch after atomic rename (new inode) or initial creation
        root.themeFile.watchChanges = false;
        root.themeFile.reload();
        root.themeFile.watchChanges = true;
    }

    function isValidHexColor(val) {
        return typeof val === "string" && /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(val);
    }

    function pickColor(val, fallback) {
        return isValidHexColor(val) ? val : fallback;
    }

    function resetDefaults() {
        background = defaultBackground;
        surface = defaultSurface;
        surfaceAlt = defaultSurfaceAlt;
        text = defaultText;
        muted = defaultMuted;
        border = defaultBorder;
        accent = defaultAccent;
        accentContainer = defaultAccentContainer;
        onAccent = defaultOnAccent;
        success = defaultSuccess;
        warning = defaultWarning;
        danger = defaultDanger;

        cozyPrimary = "#7F5700";
        cozyPrimaryContainer = "#F7DA88";
        cozySecondary = "#C88A4B";
        cozySecondaryContainer = "#E2AE46";
        cozyTertiary = "#B85D3B";
        cozyTertiaryContainer = "#F5DEC4";
        cozySurface = "#F9F3E4";
        cozySurfaceBright = "#FFFDF7";
        cozySurfaceContainer = "#F3EBDA";
        cozySurfaceContainerHigh = "#EAE0CA";
        cozyOutline = "#6E5846";
        cozyOutlineVariant = "#B8A593";
        cozyOnSurface = "#2C1D11";
        cozyDarkSurface = "#463325";
        cozyDarkAccent = "#E2AE46";

        matugenLoaded = false;
    }

    function applyThemeJson(rawText) {
        if (!rawText || rawText.trim().length === 0) {
            resetDefaults();
            return;
        }
        try {
            const parsed = JSON.parse(rawText);
            if (!parsed || typeof parsed !== "object") {
                resetDefaults();
                return;
            }
            const colors = (parsed.colors && typeof parsed.colors === "object") ? parsed.colors : parsed;
            const cozy = (parsed.cozy && typeof parsed.cozy === "object") ? parsed.cozy : ({});

            background = pickColor(colors.background, defaultBackground);
            surface = pickColor(colors.surface, defaultSurface);
            surfaceAlt = pickColor(colors.surfaceAlt, defaultSurfaceAlt);
            text = pickColor(colors.text, defaultText);
            muted = pickColor(colors.muted, defaultMuted);
            border = pickColor(colors.border, defaultBorder);
            accent = pickColor(colors.accent, defaultAccent);
            accentContainer = pickColor(colors.accentContainer, defaultAccentContainer);
            onAccent = pickColor(colors.onAccent, defaultOnAccent);
            success = pickColor(colors.success, defaultSuccess);
            warning = pickColor(colors.warning, defaultWarning);
            danger = pickColor(colors.danger, defaultDanger);

            cozyPrimary = pickColor(cozy.primary, pickColor(colors.accent, "#7F5700"));
            cozyPrimaryContainer = pickColor(cozy.primaryContainer, pickColor(colors.accentContainer, "#F7DA88"));
            cozySecondary = pickColor(cozy.secondary, pickColor(colors.warning, "#C88A4B"));
            cozySecondaryContainer = pickColor(cozy.secondaryContainer, pickColor(colors.accentContainer, "#E2AE46"));
            cozyTertiary = pickColor(cozy.tertiary, "#B85D3B");
            cozyTertiaryContainer = pickColor(cozy.tertiaryContainer, "#F5DEC4");
            cozySurface = pickColor(cozy.surface, "#F9F3E4");
            cozySurfaceBright = pickColor(cozy.surfaceBright, "#FFFDF7");
            cozySurfaceContainer = pickColor(cozy.surfaceContainer, "#F3EBDA");
            cozySurfaceContainerHigh = pickColor(cozy.surfaceContainerHigh, "#EAE0CA");
            cozyOutline = pickColor(cozy.outline, "#6E5846");
            cozyOutlineVariant = pickColor(cozy.outlineVariant, "#B8A593");
            cozyOnSurface = pickColor(cozy.onSurface, "#2C1D11");
            cozyDarkSurface = pickColor(cozy.darkSurface, "#463325");
            cozyDarkAccent = pickColor(cozy.darkAccent, pickColor(colors.accent, "#E2AE46"));

            root.matugenLoaded = true;
            root.lastThemeError = "";
        } catch (err) {
            console.warn("[Theme] Failed to parse Matugen theme JSON, keeping current/fallback palette:", err);
            root.lastThemeError = "Invalid generated theme JSON";
            if (!root.matugenLoaded) {
                root.resetDefaults();
            }
        }
    }

    property Process wallpaperApplyProcess: Process {
        stderr: StdioCollector {
            onStreamFinished: {
                root.wallpaperApplyError = (text || "").trim();
            }
        }
        onExited: function(exitCode) {
            root.applyingWallpaper = false;
            if (exitCode === 0) {
                root.wallpaperApplyStatus = root.lastAppliedOutput === "all"
                    ? "Wallpaper & theme applied to all monitors"
                    : ("Wallpaper & theme applied to " + root.lastAppliedOutput);
                root.wallpaperApplied(root.lastAppliedOutput, root.lastAppliedImage);
                root.reloadTheme();
            } else {
                root.wallpaperApplyStatus = root.wallpaperApplyError.length > 0
                    ? root.wallpaperApplyError
                    : ("set-wallpaper.sh failed (exit " + exitCode + ")");
            }
        }
    }

    property FileView themeFile: FileView {
        path: root.matugenThemePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.applyThemeJson(text())
        onFileChanged: reload()
        onLoadFailed: {
            if (!root.matugenLoaded) {
                root.resetDefaults();
            }
        }
    }
}
