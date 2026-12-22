pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// 03 • STICKY NOTES CLUSTER — Cozy Retro Planner production widget.
// Hosts StickyNotesView inside WidgetContainer with quick note selector chips
// and "+" button in headerExtras, backed by untouched NotesStore.
WidgetContainer {
    id: root

    widgetId: "sticky-notes"
    title: "03 • STICKY NOTES CLUSTER"
    defaultX: 468
    defaultY: 64
    defaultWidth: 680
    defaultHeight: 244
    minWidth: 420
    minHeight: 210

    headerExtras: [
        RowLayout {
            spacing: RetroTokens.spaceXs

            Repeater {
                model: Math.min(3, NotesStore.notes.length)

                delegate: Rectangle {
                    id: hdrNoteChip
                    required property int index
                    readonly property var noteObj: NotesStore.notes[index]
                    readonly property bool selected: noteObj && NotesStore.selectedNoteId === noteObj.id

                    implicitWidth: Math.min(74, hdrNoteTxt.implicitWidth + 14)
                    implicitHeight: 22
                    radius: RetroTokens.radiusSm
                    color: hdrNoteChip.selected ? RetroTokens.stickyYellow : RetroTokens.stickyCream
                    border.width: RetroTokens.borderHairline
                    border.color: hdrNoteChip.selected ? RetroTokens.primary : RetroTokens.outline

                    Text {
                        id: hdrNoteTxt
                        anchors.centerIn: parent
                        width: parent.width - 10
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: (hdrNoteChip.noteObj && hdrNoteChip.noteObj.title.length > 0)
                            ? hdrNoteChip.noteObj.title
                            : ("Note " + (hdrNoteChip.index + 1))
                        color: hdrNoteChip.selected ? RetroTokens.primary : RetroTokens.textPrimary
                        font.family: RetroTokens.fontLabel
                        font.pixelSize: RetroTokens.textLabelSm
                        font.bold: hdrNoteChip.selected
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (hdrNoteChip.noteObj) {
                                NotesStore.selectNote(hdrNoteChip.noteObj.id);
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: addNoteBtn
                readonly property bool hovered: addNoteMouse.containsMouse

                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: addNoteBtn.hovered ? RetroTokens.caramel : RetroTokens.mustard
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
                    id: addNoteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        NotesStore.addNote("", "", "accent");
                        stickyView.beginEditing();
                    }
                }
            }
        }
    ]

    StickyNotesView {
        id: stickyView
        anchors.fill: parent
        embedded: true
        onInputActiveRequested: function(active) {
            root.inputActive = active;
        }
    }
}
