pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 03 • STICKY NOTES CLUSTER — Cozy Retro Planner reusable view
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Displays tilted tactile sticky papers (yellow / cream / peach) with
//   push-pin, paperclip, and masking-tape accents.
// - Clicking any sticky note selects and focuses inline title + body editing
//   with autosave directly through untouched NotesStore.
PaperCard {
    id: root

    property bool embedded: false
    property bool editingActive: false
    property bool syncingFromStore: false

    signal inputActiveRequested(bool active)

    elevated: !root.embedded
    cardColor: root.embedded ? "transparent" : RetroTokens.surfaceBright
    borderColor: root.embedded ? "transparent" : RetroTokens.primaryContainer
    borderWidth: root.embedded ? 0 : RetroTokens.borderCard
    contentPadding: root.embedded ? 0 : RetroTokens.spaceLg

    implicitWidth: root.embedded ? 648 : 680
    implicitHeight: root.embedded ? 196 : 244

    // Maps NotesStore's existing validTags ("accent","warning","success","danger")
    // to Cozy Retro sticky paper shades while preserving stored tag values 100%.
    function paperFillFor(colorTag, index) {
        if (colorTag === "warning") return RetroTokens.stickyYellow;
        if (colorTag === "success") return RetroTokens.stickyCream;
        if (colorTag === "danger")  return RetroTokens.stickyPeach;
        // Default "accent" cycles across Stitch's 3 signature sticky shades by slot
        const mod = index % 3;
        if (mod === 0) return RetroTokens.stickyYellow;
        if (mod === 1) return RetroTokens.stickyCream;
        return RetroTokens.stickyPeach;
    }

    function borderFor(isSelected) {
        return isSelected ? RetroTokens.primary : RetroTokens.outline;
    }

    function tiltFor(index, isEditing) {
        if (isEditing) return 0;
        const mod = index % 3;
        if (mod === 0) return -1.8;
        if (mod === 1) return 1.0;
        return 1.8;
    }

    function pinStyleFor(index) {
        // 0 = terracotta push-pin, 1 = paperclip, 2 = masking tape
        return index % 3;
    }

    function cycleTag(noteObj) {
        if (!noteObj) return;
        const tags = NotesStore.validTags;
        const idx = tags.indexOf(noteObj.colorTag);
        const nextTag = tags[(idx + 1) % tags.length];
        NotesStore.updateNote(noteObj.id, noteObj.title, noteObj.content, nextTag, true);
    }

    function beginEditing() {
        root.editingActive = true;
        root.inputActiveRequested(true);
    }

    function finishEditing() {
        root.editingActive = false;
        root.inputActiveRequested(false);
        NotesStore.flushSave();
    }

    Component.onDestruction: NotesStore.flushSave()

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceMd

        // Standalone header (hidden when hosted inside WidgetContainer)
        RowLayout {
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "03 • STICKY NOTES CLUSTER"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                font.letterSpacing: 0.4
                Layout.fillWidth: true
            }

            // Quick note chips + add button (standalone mirror of headerExtras)
            RowLayout {
                spacing: RetroTokens.spaceXs

                Repeater {
                    model: Math.min(3, NotesStore.notes.length)

                    delegate: Rectangle {
                        id: saChip
                        required property int index
                        readonly property var noteObj: NotesStore.notes[index]
                        readonly property bool selected: noteObj && NotesStore.selectedNoteId === noteObj.id

                        implicitWidth: Math.min(76, saChipTxt.implicitWidth + 14)
                        implicitHeight: 22
                        radius: RetroTokens.radiusSm
                        color: saChip.selected ? RetroTokens.stickyYellow : RetroTokens.stickyCream
                        border.width: RetroTokens.borderHairline
                        border.color: saChip.selected ? RetroTokens.primary : RetroTokens.outline

                        Text {
                            id: saChipTxt
                            anchors.centerIn: parent
                            width: parent.width - 10
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: (saChip.noteObj && saChip.noteObj.title.length > 0)
                                ? saChip.noteObj.title
                                : ("Note " + (saChip.index + 1))
                            color: saChip.selected ? RetroTokens.primary : RetroTokens.textPrimary
                            font.family: RetroTokens.fontLabel
                            font.pixelSize: RetroTokens.textLabelSm
                            font.bold: saChip.selected
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (saChip.noteObj) {
                                    NotesStore.selectNote(saChip.noteObj.id);
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    color: RetroTokens.mustard
                    border.width: RetroTokens.borderHairline
                    border.color: RetroTokens.primary

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        color: RetroTokens.primary
                        font.family: RetroTokens.fontMono
                        font.pixelSize: 13
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            NotesStore.addNote("", "", "accent");
                            root.beginEditing();
                        }
                    }
                }
            }
        }

        // Corrupt/error banner (non-destructive fallback notice)
        Rectangle {
            visible: NotesStore.errorMessage.length > 0
            Layout.fillWidth: true
            implicitHeight: notesErrText.implicitHeight + 8
            radius: RetroTokens.radiusSm
            color: RetroTokens.errorContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.error

            Text {
                id: notesErrText
                anchors.fill: parent
                anchors.margins: 4
                text: NotesStore.errorMessage
                color: RetroTokens.textOnErrorContainer
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
                wrapMode: Text.WordWrap
            }
        }

        // Empty state
        Item {
            visible: NotesStore.notes.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: "No sticky notes pinned yet"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Click + above to pin your first warm sticky note."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // Tactile Tilted Sticky Notes Cluster (3 visible across, horizontally scrollable for 4+)
        Flickable {
            id: clusterFlick
            visible: NotesStore.notes.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: Math.max(width, clusterRow.implicitWidth)
            contentHeight: height
            clip: true
            interactive: contentWidth > width + 2

            Row {
                id: clusterRow
                height: clusterFlick.height
                spacing: RetroTokens.spaceMd
                padding: 4

                Repeater {
                    model: NotesStore.notes

                    delegate: Item {
                        id: stickySlot
                        required property var modelData
                        required property int index

                        readonly property bool selected: NotesStore.selectedNoteId === modelData.id
                        readonly property bool isCardEditing: selected && root.editingActive
                        readonly property int pinKind: root.pinStyleFor(index)
                        readonly property real cardWidth: Math.max(170, Math.floor((clusterFlick.width - 8 - (RetroTokens.spaceMd * 2)) / 3))

                        width: stickySlot.cardWidth
                        height: Math.max(96, clusterFlick.height - 10)

                        // Tilted paper body
                        Item {
                            id: paperWrap
                            anchors.fill: parent
                            anchors.topMargin: 6
                            rotation: root.tiltFor(stickySlot.index, stickySlot.isCardEditing)

                            Behavior on rotation {
                                NumberAnimation { duration: RetroTokens.durationState }
                            }

                            // Subtle paper shadow underneath each sticky note
                            Rectangle {
                                anchors.fill: notePaper
                                anchors.topMargin: 3
                                anchors.bottomMargin: -3
                                anchors.leftMargin: 1
                                anchors.rightMargin: -1
                                radius: 2
                                color: RetroTokens.shadowColorNear
                            }

                            Rectangle {
                                id: notePaper
                                anchors.fill: parent
                                radius: 2
                                color: root.paperFillFor(stickySlot.modelData.colorTag, stickySlot.index)
                                border.width: stickySlot.selected ? 2 : 1
                                border.color: root.borderFor(stickySlot.selected)

                                HoverHandler { id: cardHover }

                                // Decorative push-pin (slot 0)
                                Rectangle {
                                    visible: stickySlot.pinKind === 0
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top
                                    anchors.topMargin: -6
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: RetroTokens.terracotta
                                    border.width: 1
                                    border.color: RetroTokens.primary
                                }

                                // Decorative paperclip glyph (slot 1)
                                Text {
                                    visible: stickySlot.pinKind === 1
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.rightMargin: 8
                                    anchors.topMargin: -7
                                    text: "󰁦"
                                    color: RetroTokens.outline
                                    font.family: RetroTokens.fontMono
                                    font.pixelSize: 15
                                }

                                // Decorative masking tape strip (slot 2)
                                Rectangle {
                                    visible: stickySlot.pinKind === 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top
                                    anchors.topMargin: -5
                                    width: 34
                                    height: 9
                                    radius: 1
                                    color: Qt.rgba(0.878, 0.831, 0.729, 0.88)
                                    border.width: 1
                                    border.color: RetroTokens.outlineVariant
                                }

                                // Contextual tiny color-cycle & delete controls on hover/selected
                                Row {
                                    visible: cardHover.hovered || stickySlot.isCardEditing
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 4
                                    anchors.rightMargin: 4
                                    spacing: 3
                                    z: 5

                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 8
                                        color: RetroTokens.surfaceBright
                                        border.width: 1
                                        border.color: RetroTokens.outline

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: RetroTokens.caramel
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.cycleTag(stickySlot.modelData)
                                        }
                                    }

                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 4
                                        color: RetroTokens.surfaceBright
                                        border.width: 1
                                        border.color: RetroTokens.outline

                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: RetroTokens.error
                                            font.family: RetroTokens.fontMono
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (stickySlot.selected) {
                                                    root.finishEditing();
                                                }
                                                NotesStore.removeNote(stickySlot.modelData.id);
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: RetroTokens.spaceMd
                                    anchors.topMargin: 12
                                    spacing: 4

                                    // Note Title (editable inline when selected & editing)
                                    TextInput {
                                        id: cardTitleInput
                                        Layout.fillWidth: true
                                        text: stickySlot.modelData.title
                                        color: RetroTokens.textPrimary
                                        selectionColor: RetroTokens.mustard
                                        selectedTextColor: RetroTokens.primary
                                        font.family: RetroTokens.fontBody
                                        font.pixelSize: RetroTokens.textBodySm
                                        font.bold: true
                                        clip: true
                                        readOnly: !stickySlot.isCardEditing

                                        onTextEdited: {
                                            NotesStore.updateNote(stickySlot.modelData.id, text, cardBodyInput.text, undefined, false);
                                        }
                                        Keys.onEscapePressed: root.finishEditing()
                                        Keys.onReturnPressed: cardBodyInput.forceActiveFocus()
                                    }

                                    // Note Body (multiline inline edit with autosave)
                                    Flickable {
                                        id: bodyFlick
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        contentWidth: width
                                        contentHeight: Math.max(height, cardBodyInput.implicitHeight)
                                        clip: true

                                        TextEdit {
                                            id: cardBodyInput
                                            width: bodyFlick.width
                                            height: Math.max(bodyFlick.height, implicitHeight)
                                            text: stickySlot.modelData.content
                                            color: RetroTokens.textMuted
                                            selectionColor: RetroTokens.mustard
                                            selectedTextColor: RetroTokens.primary
                                            font.family: RetroTokens.fontBody
                                            font.pixelSize: RetroTokens.textBodySm
                                            wrapMode: TextEdit.Wrap
                                            readOnly: !stickySlot.isCardEditing

                                            onTextChanged: {
                                                if (!stickySlot.isCardEditing || text === stickySlot.modelData.content) {
                                                    return;
                                                }
                                                NotesStore.updateNote(stickySlot.modelData.id, cardTitleInput.text, text, undefined, false);
                                            }

                                            Keys.onEscapePressed: root.finishEditing()
                                            onActiveFocusChanged: {
                                                if (!activeFocus && !cardTitleInput.activeFocus && stickySlot.isCardEditing) {
                                                    root.finishEditing();
                                                }
                                            }

                                            Text {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                text: "Write a note..."
                                                color: RetroTokens.outlineVariant
                                                font: cardBodyInput.font
                                                visible: cardBodyInput.text.length === 0
                                            }
                                        }
                                    }
                                }

                                // Click card to select & enter inline editing
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !stickySlot.isCardEditing
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        NotesStore.selectNote(stickySlot.modelData.id);
                                        root.beginEditing();
                                        Qt.callLater(function() {
                                            cardBodyInput.forceActiveFocus();
                                        });
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Footer Row ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: NotesStore.dirty
                    ? "Saving locally..."
                    : ("Saved locally • " + NotesStore.notes.length + " note" + (NotesStore.notes.length === 1 ? "" : "s"))
                color: NotesStore.dirty ? RetroTokens.warning : RetroTokens.textMuted
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
                Layout.fillWidth: true
            }

            Rectangle {
                visible: root.editingActive
                implicitWidth: doneEditTxt.implicitWidth + 12
                implicitHeight: 20
                radius: RetroTokens.radiusSm
                color: RetroTokens.mustard
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary

                Text {
                    id: doneEditTxt
                    anchors.centerIn: parent
                    text: "Done"
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: 10
                    font.bold: true
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.finishEditing()
                }
            }

            Text {
                visible: !root.editingActive
                text: "Autosave active"
                color: RetroTokens.olive
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textMonoSm
                font.weight: Font.Medium
            }
        }
    }
}
