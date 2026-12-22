pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 03 • FILE SHELF — QUICK ACCESS (Cozy Retro Planner)
// =============================================================================
// Visual Source of Truth: Stitch `d_e` & `f` Pinned File Shelf
// - Stores favorite file & folder path shortcuts ONLY (never copies file contents).
// - Type-specific icons, xdg-open, wl-copy path, missing-path warning badge.
// - Reuses untouched FileShelfStore and existing persisted references.
Item {
    id: root

    signal requestClose()

    function submitPath() {
        const clean = pathInput.text.trim();
        if (clean.length === 0) return;
        FileShelfStore.addPath(clean, "");
        pathInput.text = "";
    }

    function iconForItem(item, available) {
        if (!available) return "󰀪";
        if (item.kind === "dir") return "󰉋";
        const p = (item.path || "").toLowerCase();
        if (p.endsWith(".pdf")) return "󰈦";
        if (p.endsWith(".md") || p.endsWith(".txt") || p.endsWith(".org")) return "󰈙";
        if (p.endsWith(".qml") || p.endsWith(".lua") || p.endsWith(".py") || p.endsWith(".sh") || p.endsWith(".json") || p.endsWith(".toml") || p.endsWith(".conf")) return "󰆍";
        if (p.endsWith(".png") || p.endsWith(".jpg") || p.endsWith(".jpeg") || p.endsWith(".webp") || p.endsWith(".svg")) return "󰈟";
        if (p.endsWith(".mp3") || p.endsWith(".flac") || p.endsWith(".wav") || p.endsWith(".ogg")) return "󰈣";
        if (p.endsWith(".mp4") || p.endsWith(".mkv") || p.endsWith(".webm")) return "󰈫";
        if (p.endsWith(".zip") || p.endsWith(".tar.gz") || p.endsWith(".zst") || p.endsWith(".7z")) return "󰀼";
        return "󰈔";
    }

    function badgeBgForItem(item, available) {
        if (!available) return RetroTokens.errorContainer;
        if (item.kind === "dir") return RetroTokens.stickyYellow;
        const p = (item.path || "").toLowerCase();
        if (p.endsWith(".pdf")) return RetroTokens.stickyPeach;
        if (p.endsWith(".qml") || p.endsWith(".lua") || p.endsWith(".py") || p.endsWith(".conf")) return Qt.rgba(0.361, 0.420, 0.235, 0.22);
        return RetroTokens.surfaceContainer;
    }

    function badgeInkForItem(item, available) {
        if (!available) return RetroTokens.error;
        if (item.kind === "dir") return RetroTokens.primary;
        const p = (item.path || "").toLowerCase();
        if (p.endsWith(".pdf")) return RetroTokens.terracotta;
        if (p.endsWith(".qml") || p.endsWith(".lua") || p.endsWith(".py") || p.endsWith(".conf")) return RetroTokens.olive;
        return RetroTokens.secondary;
    }

    Component.onCompleted: FileShelfStore.checkAvailability()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // Error banner
        Rectangle {
            visible: FileShelfStore.errorMessage.length > 0
            Layout.fillWidth: true
            implicitHeight: shelfErrTxt.implicitHeight + 8
            radius: RetroTokens.radiusSm
            color: RetroTokens.errorContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.error

            Text {
                id: shelfErrTxt
                anchors.fill: parent
                anchors.margins: 4
                text: FileShelfStore.errorMessage
                color: RetroTokens.textOnErrorContainer
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
                wrapMode: Text.WordWrap
            }
        }

        // Top Bar: Description + Pin Path Input + Refresh
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: pathInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                TextInput {
                    id: pathInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: RetroTokens.textPrimary
                    selectionColor: RetroTokens.stickyYellow
                    selectedTextColor: RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: RetroTokens.textBodySm
                    clip: true

                    Keys.onReturnPressed: root.submitPath()
                    Keys.onEnterPressed: root.submitPath()
                    Keys.onEscapePressed: root.requestClose()

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Pin favorite path (e.g. ~/Documents/PCD or ~/.config/hypr)..."
                        color: RetroTokens.textMuted
                        font: pathInput.font
                        visible: pathInput.text.length === 0
                    }
                }
            }

            Rectangle {
                id: pinBtn
                readonly property bool hovered: pinMouse.containsMouse

                implicitWidth: 68
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: pinBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary

                Text {
                    anchors.centerIn: parent
                    text: "󰐃 Pin"
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelMd
                    font.bold: true
                }

                MouseArea {
                    id: pinMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.submitPath()
                }
            }

            Rectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                Text {
                    anchors.centerIn: parent
                    text: "↻"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 14
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: FileShelfStore.checkAvailability()
                }
            }
        }

        // Empty state
        Item {
            visible: FileShelfStore.items.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: "Quick Access Shelf is Empty"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineMd
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Pin frequent folders & files above or from Search. Stores lightweight path shortcuts only — never duplicates file contents."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    Layout.maximumWidth: 460
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // 2-Column Pinned Quick Access Cards (exact Stitch File Shelf look)
        GridView {
            id: shelfGrid
            visible: FileShelfStore.items.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            cellWidth: Math.floor(width / 2)
            cellHeight: 62
            clip: true
            model: FileShelfStore.items

            delegate: Item {
                id: shelfCell
                required property var modelData
                readonly property bool available: {
                    const m = FileShelfStore.availabilityMap;
                    if (m && m.hasOwnProperty(modelData.path)) {
                        return m[modelData.path].exists === true;
                    }
                    return true;
                }

                width: shelfGrid.cellWidth
                height: shelfGrid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: RetroTokens.radiusSm
                    color: shelfCell.available ? RetroTokens.stickyCream : RetroTokens.surfaceBright
                    border.width: RetroTokens.borderHairline
                    border.color: shelfCell.available ? RetroTokens.outline : RetroTokens.error

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        // Type icon badge
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: RetroTokens.radiusSm
                            color: root.badgeBgForItem(shelfCell.modelData, shelfCell.available)
                            border.width: RetroTokens.borderHairline
                            border.color: shelfCell.available ? RetroTokens.primary : RetroTokens.error

                            Text {
                                anchors.centerIn: parent
                                text: root.iconForItem(shelfCell.modelData, shelfCell.available)
                                color: root.badgeInkForItem(shelfCell.modelData, shelfCell.available)
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 17
                            }
                        }

                        // Label + Path / Missing status
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: shelfCell.modelData.label
                                color: shelfCell.available ? RetroTokens.textPrimary : RetroTokens.error
                                font.family: RetroTokens.fontTitle
                                font.pixelSize: RetroTokens.textTitleSm
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: shelfCell.available
                                    ? shelfCell.modelData.path
                                    : ("Missing: " + shelfCell.modelData.path)
                                color: shelfCell.available ? RetroTokens.textMuted : RetroTokens.error
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }

                        // Action buttons: Open | Copy | Unpin
                        RowLayout {
                            spacing: 4

                            Rectangle {
                                visible: shelfCell.available
                                implicitWidth: 44
                                implicitHeight: 24
                                radius: 4
                                color: RetroTokens.surfaceContainer
                                border.width: 1
                                border.color: RetroTokens.outline

                                Text {
                                    anchors.centerIn: parent
                                    text: "Open"
                                    color: RetroTokens.textPrimary
                                    font.family: RetroTokens.fontLabel
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (FileShelfStore.openItem(shelfCell.modelData.path)) {
                                            root.requestClose();
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: 26
                                implicitHeight: 24
                                radius: 4
                                color: RetroTokens.surfaceBright
                                border.width: 1
                                border.color: RetroTokens.outlineVariant

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰆏"
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: FileShelfStore.copyPath(shelfCell.modelData.path)
                                }
                            }

                            Rectangle {
                                implicitWidth: 22
                                implicitHeight: 24
                                radius: 4
                                color: "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: RetroTokens.textMuted
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: FileShelfStore.removeItem(shelfCell.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Compact status footer
        Text {
            visible: FileShelfStore.statusMessage.length > 0
            text: FileShelfStore.statusMessage
            color: RetroTokens.textMuted
            font.family: RetroTokens.fontMono
            font.pixelSize: 10
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
}
