pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../themes"

// =============================================================================
// CLIPBOARD — LIGHTWEIGHT ON-DEMAND CLIPHIST MANAGER (Cozy Retro Planner)
// =============================================================================
// - Strictly lazy-loaded inside Dynamic Island (unloaded on close -> 0 idle RAM).
// - Zero polling: queries `cliphist` once on open/refresh via scripts/clipboard-helper.py.
// - Decodes image thumbnails strictly on demand (max 1 ephemeral preview file).
// - Full keyboard navigation: type to filter, Up/Down to select, Enter to copy & close,
//   Delete to remove item, Esc to clear search or close.
FocusScope {
    id: root

    signal requestClose()

    readonly property string helperPath: Quickshell.shellDir + "/../scripts/clipboard-helper.py"

    property bool loading: true
    property bool available: true
    property string errorMessage: ""
    property string statusMessage: ""
    property string filterText: ""
    property var allItems: []
    property var filteredItems: []
    property int selectedIndex: 0
    property bool confirmClear: false

    property string previewClipId: ""
    property string previewImagePath: ""

    function rebuildFiltered() {
        const q = (root.filterText || "").trim().toLowerCase();
        const src = Array.isArray(root.allItems) ? root.allItems : [];
        if (q.length === 0) {
            root.filteredItems = src;
        } else {
            const out = [];
            for (let i = 0; i < src.length; i++) {
                const it = src[i];
                if (it && typeof it.preview === "string" && it.preview.toLowerCase().indexOf(q) !== -1) {
                    out.push(it);
                }
            }
            root.filteredItems = out;
        }
        if (root.selectedIndex >= root.filteredItems.length) {
            root.selectedIndex = Math.max(0, root.filteredItems.length - 1);
        }
        root.syncSelectedPreview();
    }

    function selectedItem() {
        if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredItems.length) {
            return root.filteredItems[root.selectedIndex];
        }
        return null;
    }

    function syncSelectedPreview() {
        const cur = root.selectedItem();
        if (!cur || !cur.isImage) {
            root.previewClipId = "";
            root.previewImagePath = "";
            return;
        }
        if (root.previewClipId === cur.id && root.previewImagePath.length > 0) {
            return;
        }
        root.previewClipId = cur.id;
        root.previewImagePath = "";
        previewProc.exec(["python3", root.helperPath, "preview", cur.id]);
    }

    function refreshList() {
        root.loading = true;
        root.confirmClear = false;
        listProc.exec(["python3", root.helperPath, "list", "--limit", "60"]);
    }

    function copyItem(item) {
        if (!item || !item.id) {
            return;
        }
        root.statusMessage = "Copied to clipboard";
        copyProc.exec(["python3", root.helperPath, "copy", item.id]);
    }

    function deleteItem(item) {
        if (!item || !item.id) {
            return;
        }
        root.confirmClear = false;
        if (root.previewClipId === item.id) {
            root.previewClipId = "";
            root.previewImagePath = "";
        }
        deleteProc.exec(["python3", root.helperPath, "delete", item.id]);
    }

    function clearAll() {
        if (!root.confirmClear) {
            root.confirmClear = true;
            return;
        }
        root.confirmClear = false;
        root.previewClipId = "";
        root.previewImagePath = "";
        clearProc.exec(["python3", root.helperPath, "clear"]);
    }

    function moveSelection(delta) {
        const len = root.filteredItems.length;
        if (len === 0) {
            return;
        }
        root.selectedIndex = (root.selectedIndex + delta + len) % len;
        clipList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
        root.syncSelectedPreview();
    }

    Timer {
        id: focusEnsureTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (root.visible && !searchInput.activeFocus) {
                searchInput.forceActiveFocus();
            }
        }
    }

    Component.onCompleted: {
        root.refreshList();
        searchInput.forceActiveFocus();
        focusEnsureTimer.restart();
    }

    Component.onDestruction: {
        if (listProc.running) listProc.running = false;
        if (previewProc.running) previewProc.running = false;
        if (deleteProc.running) deleteProc.running = false;
        if (clearProc.running) clearProc.running = false;
        if (root.previewImagePath.length > 0) {
            Quickshell.execDetached(["python3", root.helperPath, "cleanup"]);
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const raw = (text || "").trim();
                if (raw.length === 0) {
                    root.allItems = [];
                    root.rebuildFiltered();
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    root.available = parsed.available !== false;
                    root.errorMessage = parsed.error || "";
                    root.allItems = Array.isArray(parsed.items) ? parsed.items : [];
                    root.selectedIndex = 0;
                    root.rebuildFiltered();
                } catch (err) {
                    root.errorMessage = "Failed to parse clipboard history";
                    root.allItems = [];
                    root.rebuildFiltered();
                }
            }
        }
    }

    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed.ok && typeof parsed.path === "string" && parsed.path.length > 0) {
                        root.previewImagePath = parsed.path;
                    }
                } catch (err) {
                    // Ignore malformed preview response
                }
            }
        }
    }

    Process {
        id: copyProc
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.requestClose();
            } else {
                root.statusMessage = "Failed to copy entry";
            }
        }
    }

    Process {
        id: deleteProc
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.statusMessage = "Entry removed";
                root.refreshList();
            }
        }
    }

    Process {
        id: clearProc
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.statusMessage = "Clipboard history cleared";
                root.allItems = [];
                root.rebuildFiltered();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Top Search & Actions Bar ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: searchInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        text: "󰅌"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 14
                    }

                    TextInput {
                        id: searchInput
                        focus: true
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: RetroTokens.textPrimary
                        selectionColor: RetroTokens.stickyYellow
                        selectedTextColor: RetroTokens.primary
                        font.family: RetroTokens.fontBody
                        font.pixelSize: RetroTokens.textBodySm
                        clip: true

                        onTextChanged: {
                            root.filterText = text;
                            root.rebuildFiltered();
                        }

                        Keys.onUpPressed: root.moveSelection(-1)
                        Keys.onDownPressed: root.moveSelection(1)
                        Keys.onReturnPressed: root.copyItem(root.selectedItem())
                        Keys.onEnterPressed: root.copyItem(root.selectedItem())
                        Keys.onDeletePressed: function(event) {
                            if (searchInput.text.length === 0) {
                                root.deleteItem(root.selectedItem());
                                event.accepted = true;
                            }
                        }
                        Keys.onEscapePressed: function(event) {
                            if (searchInput.text.length > 0) {
                                searchInput.text = "";
                                event.accepted = true;
                            } else {
                                root.requestClose();
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Search clipboard history (↑↓ select, Enter copy, Esc close)..."
                            color: RetroTokens.textMuted
                            font: searchInput.font
                            visible: searchInput.text.length === 0
                        }
                    }

                    Text {
                        visible: root.filteredItems.length > 0
                        text: root.filteredItems.length + " item" + (root.filteredItems.length === 1 ? "" : "s")
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 10
                    }
                }
            }

            // Refresh button
            Rectangle {
                id: refreshBtn
                readonly property bool hovered: refreshMouse.containsMouse
                implicitWidth: 30
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: refreshBtn.hovered ? RetroTokens.stickyYellow : RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                Text {
                    anchors.centerIn: parent
                    text: "↻"
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 13
                    font.bold: true
                }

                MouseArea {
                    id: refreshMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refreshList()
                }
            }

            // Two-step Clear All button
            Rectangle {
                id: clearBtn
                visible: root.allItems.length > 0
                readonly property bool hovered: clearMouse.containsMouse
                implicitWidth: clearTxt.implicitWidth + 16
                implicitHeight: 32
                radius: RetroTokens.radiusSm
                color: root.confirmClear
                    ? RetroTokens.errorContainer
                    : (clearBtn.hovered ? RetroTokens.surfaceContainerHigh : RetroTokens.surfaceBright)
                border.width: RetroTokens.borderHairline
                border.color: root.confirmClear ? RetroTokens.error : RetroTokens.outline

                Text {
                    id: clearTxt
                    anchors.centerIn: parent
                    text: root.confirmClear ? "Confirm Clear?" : "Clear All"
                    color: root.confirmClear ? RetroTokens.error : RetroTokens.textPrimary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelSm
                    font.bold: root.confirmClear
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearAll()
                }
            }
        }

        // --- Empty / Unavailable State ---
        Item {
            visible: root.loading || !root.available || root.filteredItems.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 4

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        if (root.loading) return "Reading clipboard history...";
                        if (!root.available) return "cliphist is not installed";
                        if (root.errorMessage.length > 0) return root.errorMessage;
                        if (root.filterText.trim().length > 0) return "No matching clipboard entries";
                        return "Clipboard history is empty";
                    }
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: !root.available
                        ? "Install cliphist and wl-clipboard, then reload Hyprland."
                        : "Copy text or screenshots and press Super + C to paste anytime."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                }
            }
        }

        // --- Main Split: History List + On-Demand Image Preview Pane ---
        RowLayout {
            visible: !root.loading && root.available && root.filteredItems.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm

            ListView {
                id: clipList
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                clip: true
                model: root.filteredItems

                delegate: Rectangle {
                    id: clipRow
                    required property var modelData
                    required property int index

                    readonly property bool selected: root.selectedIndex === index
                    readonly property bool hovered: rowMouse.containsMouse

                    width: clipList.width
                    implicitHeight: 42
                    radius: RetroTokens.radiusSm
                    color: clipRow.selected
                        ? RetroTokens.stickyYellow
                        : (clipRow.hovered ? RetroTokens.stickyCream : RetroTokens.surfaceBright)
                    border.width: clipRow.selected ? RetroTokens.borderCard : RetroTokens.borderHairline
                    border.color: clipRow.selected ? RetroTokens.primary : RetroTokens.outline

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        // Kind icon badge (Image vs Text)
                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 6
                            color: clipRow.modelData.isImage ? RetroTokens.stickyPeach : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: RetroTokens.outlineVariant

                            Text {
                                anchors.centerIn: parent
                                text: clipRow.modelData.isImage ? "󰋩" : "󰈙"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 12
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: clipRow.modelData.preview || ""
                                color: RetroTokens.textPrimary
                                font.family: clipRow.modelData.isImage ? RetroTokens.fontLabel : RetroTokens.fontBody
                                font.pixelSize: RetroTokens.textBodySm
                                font.bold: clipRow.selected || clipRow.modelData.isImage
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                Layout.fillWidth: true
                            }

                            Text {
                                text: "#" + clipRow.modelData.id + " • " + (clipRow.modelData.meta || "")
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 9
                            }
                        }

                        // Copy hint chip on selected/hovered
                        Rectangle {
                            visible: clipRow.selected || clipRow.hovered
                            implicitWidth: copyHintTxt.implicitWidth + 10
                            implicitHeight: 20
                            radius: 4
                            color: RetroTokens.mustard
                            border.width: 1
                            border.color: RetroTokens.primary

                            Text {
                                id: copyHintTxt
                                anchors.centerIn: parent
                                text: "Copy"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontLabel
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        // Delete single entry button
                        Rectangle {
                            id: delItemBtn
                            visible: clipRow.selected || clipRow.hovered
                            readonly property bool hovered: delMouse.containsMouse
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: 4
                            color: delItemBtn.hovered ? RetroTokens.errorContainer : RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: delItemBtn.hovered ? RetroTokens.error : RetroTokens.outlineVariant
                            z: 4

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: RetroTokens.error
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 11
                                font.bold: true
                            }

                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteItem(clipRow.modelData)
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        anchors.rightMargin: 30
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            if (root.selectedIndex !== clipRow.index) {
                                root.selectedIndex = clipRow.index;
                                root.syncSelectedPreview();
                            }
                        }
                        onClicked: root.copyItem(clipRow.modelData)
                    }
                }
            }

            // On-Demand Image Preview Side Card (shown ONLY when an image entry is selected)
            Rectangle {
                visible: root.previewClipId.length > 0
                Layout.preferredWidth: 220
                Layout.fillHeight: true
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Text {
                        text: "IMAGE PREVIEW"
                        color: RetroTokens.textPrimary
                        font.family: RetroTokens.fontHeadline
                        font.pixelSize: 10
                        font.bold: true
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 4
                        color: RetroTokens.surfaceContainer
                        border.width: 1
                        border.color: RetroTokens.outlineVariant
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: root.previewImagePath.length > 0 ? ("file://" + root.previewImagePath) : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            sourceSize.width: 240
                            sourceSize.height: 240
                        }

                        Text {
                            visible: root.previewImagePath.length === 0
                            anchors.centerIn: parent
                            text: "Loading preview..."
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        text: "Click item or press Enter to copy image"
                        color: RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // --- Compact Footer ---
        RowLayout {
            Layout.fillWidth: true

            Text {
                text: root.statusMessage.length > 0
                    ? root.statusMessage
                    : "Backed by cliphist + wl-copy • zero background polling"
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                Layout.fillWidth: true
            }

            Text {
                text: "Super + C"
                color: RetroTokens.secondary
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                font.bold: true
            }
        }
    }
}
