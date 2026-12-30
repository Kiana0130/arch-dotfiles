pragma Singleton

import QtQuick
import "../services"

// Global Design System Tokens — Cozy Retro Planner ("Komorebi")
// Derived verbatim from Google Stitch visual source of truth, harmonized
// dynamically with Matugen (`Theme`) while preserving contrast and warm
// stationery readability across any wallpaper.
// Designed for crisp Qt Quick rendering under QT_QUICK_BACKEND=software (zero GPU blur).
QtObject {
    id: root

    // Blend a Cozy Retro base token with a live Matugen tone only when a valid
    // Matugen palette is loaded and user harmony is enabled via SettingsStore.
    // Calibrated weights + hard ceiling guarantee readable ink/paper contrast
    // even on extreme dark, bright, or high-saturation wallpapers.
    function harmonize(baseColor, dynamicColor, weight) {
        if (!Theme.matugenLoaded || !SettingsStore.dynamicThemeHarmony || weight <= 0) {
            return baseColor;
        }
        const b = Qt.color(baseColor);
        const d = Qt.color(dynamicColor);
        const scaled = weight * SettingsStore.themeHarmonyStrength;
        const cap = weight <= 0.25 ? 0.32 : 0.65;
        const w = Math.max(0.0, Math.min(cap, scaled));
        return Qt.rgba(
            b.r + (d.r - b.r) * w,
            b.g + (d.g - b.g) * w,
            b.b + (d.b - b.b) * w,
            1.0
        );
    }

    // =========================================================================
    // 1. Cozy Retro Signature Accents (Wallpaper-Harmonized via Matugen)
    // =========================================================================
    readonly property color mustard: harmonize("#E2AE46", Theme.cozyDarkAccent, 0.42)
    readonly property color caramel: harmonize("#C88A4B", Theme.cozySecondary, 0.45)
    readonly property color terracotta: harmonize("#B85D3B", Theme.cozyTertiary, 0.45)
    readonly property color olive: harmonize("#5C6B3C", Theme.cozyTertiary, 0.18)

    readonly property color stickyYellow: harmonize("#F7DA88", Theme.cozyPrimaryContainer, 0.25)
    readonly property color stickyCream: harmonize("#FBF5E3", Theme.cozySurfaceBright, 0.20)
    readonly property color stickyPeach: harmonize("#F5DEC4", Theme.cozyTertiaryContainer, 0.28)
    readonly property color leatherCover: harmonize("#C5965E", Theme.cozySecondary, 0.30)

    // Mechanical Flip Clock tile palette (keeps dark contrast for #FAF6EC digits)
    readonly property color flipTile: harmonize("#463325", Theme.cozyDarkSurface, 0.16)
    readonly property color flipTileTop: harmonize("#4E3A2B", Theme.cozyDarkSurface, 0.16)
    readonly property color flipTileBottom: harmonize("#412F22", Theme.cozyDarkSurface, 0.16)
    readonly property color flipHinge: "#24170D"
    readonly property color flipHingeHighlight: harmonize("#5C4534", Theme.cozyOutline, 0.15)
    readonly property color flipDigit: "#FAF6EC"

    // Semantic status colors (protected for high legibility)
    readonly property color success: "#3F6212"
    readonly property color warning: "#A16207"
    readonly property color info: harmonize("#7C5230", Theme.cozyPrimary, 0.25)
    readonly property color error: "#BA1A1A"
    readonly property color textOnError: "#FFFFFF"
    readonly property color errorContainer: "#FFDAD6"
    readonly property color textOnErrorContainer: "#93000A"

    // =========================================================================
    // 2. Primary Warm Ivory / Parchment Surface Palette (Readability-Safe)
    // =========================================================================
    readonly property color primary: harmonize("#322011", Theme.cozyOnSurface, 0.22)
    readonly property color textOnPrimary: "#FFFFFF"
    readonly property color primaryContainer: harmonize("#4A3525", Theme.cozyPrimary, 0.25)
    readonly property color textOnPrimaryContainer: "#FAF6EC"

    readonly property color secondary: harmonize("#7F5700", Theme.cozyPrimary, 0.45)
    readonly property color textOnSecondary: "#FFFFFF"
    readonly property color secondaryContainer: harmonize("#E2AE46", Theme.cozySecondaryContainer, 0.42)
    readonly property color textOnSecondaryContainer: "#2B1B00"

    readonly property color tertiary: harmonize("#733500", Theme.cozyTertiary, 0.45)
    readonly property color textOnTertiary: "#FFFFFF"
    readonly property color tertiaryContainer: harmonize("#F5DEC4", Theme.cozyTertiaryContainer, 0.30)
    readonly property color textOnTertiaryContainer: "#3E1A00"

    readonly property color background: harmonize("#F5ECD7", Theme.cozySurface, 0.18)
    readonly property color textPrimary: harmonize("#2C1D11", Theme.cozyOnSurface, 0.20)
    readonly property color surface: harmonize("#F9F3E4", Theme.cozySurface, 0.16)
    readonly property color surfaceDim: harmonize("#E8DEC8", Theme.cozySurfaceContainerHigh, 0.18)
    readonly property color surfaceBright: harmonize("#FFFDF7", Theme.cozySurfaceBright, 0.14)
    readonly property color surfaceContainerLowest: harmonize("#FFFDF7", Theme.cozySurfaceBright, 0.14)
    readonly property color surfaceContainerLow: harmonize("#FAF5E8", Theme.cozySurface, 0.16)
    readonly property color surfaceContainer: harmonize("#F3EBDA", Theme.cozySurfaceContainer, 0.18)
    readonly property color surfaceContainerHigh: harmonize("#EAE0CA", Theme.cozySurfaceContainerHigh, 0.20)
    readonly property color surfaceContainerHighest: harmonize("#E0D4BA", Theme.cozySurfaceContainerHigh, 0.22)

    readonly property color surfaceVariant: harmonize("#EFE5D0", Theme.cozySurfaceContainer, 0.18)
    readonly property color textMuted: harmonize("#5A4636", Theme.cozyOutline, 0.22)
    readonly property color outline: harmonize("#6E5846", Theme.cozyOutline, 0.25)
    readonly property color outlineVariant: harmonize("#B8A593", Theme.cozyOutlineVariant, 0.25)

    // =========================================================================
    // 3. Optional Dark Espresso Palette (Preserved from Stitch Spec)
    // =========================================================================
    readonly property color darkBackground: "#1D1712"
    readonly property color darkTextPrimary: "#EFE6D5"
    readonly property color darkSurface: "#1D1712"
    readonly property color darkSurfaceContainerLow: "#241D17"
    readonly property color darkSurfaceContainer: "#2B231C"
    readonly property color darkSurfaceContainerHigh: "#352B22"
    readonly property color darkPrimary: "#E1C0AA"
    readonly property color darkSecondary: "#F5BD61"
    readonly property color darkOutline: "#9B8E86"
    readonly property color darkOutlineVariant: "#5C4E44"

    // =========================================================================
    // 4. Typography (Verified Local System Fonts — Zero Extra Packages)
    // =========================================================================
    // Stitch spec -> local Arch Linux equivalent:
    //   Poppins          -> Google Sans (geometric rounded sans)
    //   Lato             -> Noto Sans (humanist clean sans)
    //   Spline Sans Mono -> JetBrainsMono Nerd Font (tabular mono + glyphs)
    readonly property string fontDisplay: "Google Sans"
    readonly property string fontHeadline: "Google Sans"
    readonly property string fontTitle: "Noto Sans"
    readonly property string fontBody: "Noto Sans"
    readonly property string fontLabel: "Google Sans"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    readonly property int textDisplayLg: 46
    readonly property int textDisplayMd: 34
    readonly property int textHeadlineLg: 22
    readonly property int textHeadlineMd: 16
    readonly property int textHeadlineSm: 14
    readonly property int textTitleMd: 14
    readonly property int textTitleSm: 13
    readonly property int textBodyMd: 13
    readonly property int textBodySm: 12
    readonly property int textLabelLg: 13
    readonly property int textLabelMd: 12
    readonly property int textLabelSm: 11
    readonly property int textMicro: 10
    readonly property int textMonoLg: 32
    readonly property int textMonoMd: 13
    readonly property int textMonoSm: 11

    // =========================================================================
    // 5. Spacing, Radius, Borders & Lightweight Layered Shadows (Zero Blur)
    // =========================================================================
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 24
    readonly property int spaceSection: 32

    // Ergonomic hit-target heights (Fitts's Law / desktop action zone)
    readonly property int hitSm: 26
    readonly property int hitMd: 30
    readonly property int hitLg: 34

    readonly property int radiusSm: 6
    readonly property int radiusDefault: 10
    readonly property int radiusMd: 12
    readonly property int radiusLg: 16
    readonly property int radiusXl: 24
    readonly property int radiusFull: 9999

    readonly property int borderHairline: 1
    readonly property int borderCard: 2

    // Zero-blur tactile paper elevation (stacked offset rectangles)
    readonly property int shadowOffsetY: 5
    readonly property int shadowSpread: 2
    readonly property color shadowColorNear: Qt.rgba(0.196, 0.125, 0.067, 0.14)
    readonly property color shadowColorFar: Qt.rgba(0.196, 0.125, 0.067, 0.07)

    // =========================================================================
    // 6. Motion Tokens (Lightweight State Transitions — Respects SettingsStore)
    // =========================================================================
    readonly property int durationPress: SettingsStore.animationsEnabled ? 80 : 0
    readonly property int durationState: SettingsStore.animationsEnabled ? 120 : 0
    readonly property int durationEnter: SettingsStore.animationsEnabled ? 220 : 0
    readonly property int durationExit: SettingsStore.animationsEnabled ? 160 : 0
}
