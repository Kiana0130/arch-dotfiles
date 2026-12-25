import QtQuick
import "../services"

// Cozy Retro Planner warm-ivory stationery card primitive.
// Uses lightweight stepped offset shadows (zero GPU blur) so it renders crisply
// and fast even under QT_QUICK_BACKEND=software.
Item {
    id: root

    property color cardColor: RetroTokens.surfaceBright
    property color borderColor: RetroTokens.primaryContainer
    property int borderWidth: RetroTokens.borderCard
    property int cardRadius: RetroTokens.radiusLg
    property int contentPadding: RetroTokens.spaceLg
    property bool elevated: true

    default property alias contentData: innerContainer.data

    implicitWidth: innerContainer.implicitWidth + (root.contentPadding * 2)
    implicitHeight: innerContainer.implicitHeight + (root.contentPadding * 2)

    // Soft far stepped paper shadow (zero blur shader)
    Rectangle {
        visible: root.elevated && SettingsStore.cardShadowsEnabled
        anchors.fill: cardSurface
        anchors.topMargin: RetroTokens.shadowOffsetY
        anchors.bottomMargin: -RetroTokens.shadowOffsetY
        anchors.leftMargin: -1
        anchors.rightMargin: -1
        radius: root.cardRadius + 1
        color: RetroTokens.shadowColorFar
    }

    // Crisp near paper shadow
    Rectangle {
        visible: root.elevated && SettingsStore.cardShadowsEnabled
        anchors.fill: cardSurface
        anchors.topMargin: 3
        anchors.bottomMargin: -3
        radius: root.cardRadius
        color: RetroTokens.shadowColorNear
    }

    // Warm ivory paper surface
    Rectangle {
        id: cardSurface
        anchors.fill: parent
        radius: root.cardRadius
        color: root.cardColor
        border.width: root.borderWidth
        border.color: root.borderColor

        Item {
            id: innerContainer
            anchors.fill: parent
            anchors.margins: root.contentPadding
        }
    }
}
