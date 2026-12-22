pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 04 • OPEN BOOK DAILY JOURNAL — Cozy Retro Planner reusable view
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Warm leather-cover frame (#C5965E) with two-page ruled notebook spread
//   and 7 spiral binding rings down the spine.
// - Left page: Date navigation (< DEC 23 • DAILY NOTES >) + daily notes editor.
// - Right page: Mood & Reflection (Calm / Focus / Good / Tired) + reflection notes.
// - Stored seamlessly in untouched JournalStore (YYYY-MM-DD.json).
Item {
    id: root

    property bool syncingFromStore: false
    property bool editingActive: false
    signal inputActiveRequested(bool active)

    readonly property string reflectionDelimiter: "\n\n--- Reflection ---\n"

    readonly property var moodItems: [
        { id: "Calm",  label: "Calm",  glyph: "󰞅" },
        { id: "Focus", label: "Focus", glyph: "󰓾" },
        { id: "Good",  label: "Good",  glyph: "󰌵" },
        { id: "Tired", label: "Tired", glyph: "󰖔" }
    ]

    implicitWidth: 680
    implicitHeight: 248

    function normalizedMood(rawMood) {
        if (rawMood === "Focused") return "Focus";
        return rawMood || "";
    }

    function formattedShortDate(dateKey) {
        const d = JournalStore.parseDateKey(dateKey);
        const months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        return months[d.getMonth()] + " " + d.getDate();
    }

    function loadEntryIntoPages() {
        root.syncingFromStore = true;
        const full = JournalStore.content || "";
        const idx = full.indexOf(root.reflectionDelimiter);
        if (idx !== -1) {
            leftPageEditor.text = full.slice(0, idx);
            rightPageEditor.text = full.slice(idx + root.reflectionDelimiter.length);
        } else {
            leftPageEditor.text = full;
            rightPageEditor.text = "";
        }
        root.syncingFromStore = false;
    }

    function pushPagesToStore(immediate) {
        if (root.syncingFromStore) {
            return;
        }
        const left = leftPageEditor.text || "";
        const right = rightPageEditor.text || "";
        const combined = right.trim().length > 0
            ? (left + root.reflectionDelimiter + right)
            : left;
        JournalStore.setEntry(combined, JournalStore.mood, immediate === true);
    }

    function beginEdit(targetEditor) {
        journalFocusReleaseTimer.stop();
        root.editingActive = true;
        root.inputActiveRequested(true);
        Qt.callLater(function() {
            targetEditor.forceActiveFocus();
        });
    }

    function finishEdit() {
        journalFocusReleaseTimer.stop();
        leftPageEditor.focus = false;
        rightPageEditor.focus = false;
        root.editingActive = false;
        root.inputActiveRequested(false);
        JournalStore.flushSave();
    }

    // Grace timer so switching focus between Left & Right pages (or waiting for
    // Wayland OnDemand keyboard focus delivery) never aborts active typing.
    Timer {
        id: journalFocusReleaseTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (root.editingActive && !leftPageEditor.activeFocus && !rightPageEditor.activeFocus) {
                root.finishEdit();
            }
        }
    }

    Component.onCompleted: root.loadEntryIntoPages()
    Component.onDestruction: JournalStore.flushSave()

    Connections {
        target: JournalStore
        function onEntryReloaded() {
            root.loadEntryIntoPages();
        }
    }

    // Zero-blur stepped paper shadow underneath leather book
    Rectangle {
        anchors.fill: leatherCover
        anchors.topMargin: RetroTokens.shadowOffsetY
        anchors.bottomMargin: -RetroTokens.shadowOffsetY
        anchors.leftMargin: -1
        anchors.rightMargin: -1
        radius: RetroTokens.radiusLg + 1
        color: RetroTokens.shadowColorFar
    }
    Rectangle {
        anchors.fill: leatherCover
        anchors.topMargin: 3
        anchors.bottomMargin: -3
        radius: RetroTokens.radiusLg
        color: RetroTokens.shadowColorNear
    }

    // Outer Leather Book Cover (#C5965E, 2px espresso border)
    Rectangle {
        id: leatherCover
        anchors.fill: parent
        radius: RetroTokens.radiusLg
        color: RetroTokens.leatherCover
        border.width: RetroTokens.borderCard
        border.color: root.editingActive ? RetroTokens.mustard : RetroTokens.primary

        // Inner Open Ivory Notebook Spread
        Rectangle {
            id: paperSpread
            anchors.fill: parent
            anchors.margins: RetroTokens.spaceSm
            radius: RetroTokens.radiusMd
            color: RetroTokens.surfaceBright
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.primary
            clip: true

            // Lightweight horizontal ruled notebook lines across both pages
            Column {
                anchors.fill: parent
                anchors.topMargin: 36
                spacing: 25

                Repeater {
                    model: 12
                    delegate: Rectangle {
                        width: paperSpread.width
                        height: 1
                        color: RetroTokens.surfaceDim
                    }
                }
            }

            // Center vertical crease line
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: 1
                color: RetroTokens.outlineVariant
            }

            // Two-Page Content Split
            RowLayout {
                anchors.fill: parent
                spacing: 0

                // --- LEFT PAGE: DAILY NOTES ---
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    Layout.leftMargin: RetroTokens.spaceLg
                    Layout.rightMargin: RetroTokens.spaceXl
                    Layout.topMargin: RetroTokens.spaceMd
                    Layout.bottomMargin: RetroTokens.spaceMd
                    spacing: RetroTokens.spaceSm

                    // Date navigation bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Rectangle {
                            id: prevDayBtn
                            readonly property bool hovered: prevDayMouse.containsMouse
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: RetroTokens.radiusSm
                            color: prevDayBtn.hovered ? RetroTokens.surfaceContainer : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "‹"
                                color: prevDayBtn.hovered ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 14
                                font.bold: true
                            }
                            MouseArea {
                                id: prevDayMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: JournalStore.stepDate(-1)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: root.formattedShortDate(JournalStore.selectedDate) + " • DAILY NOTES"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: RetroTokens.textLabelMd
                            font.bold: true
                            font.letterSpacing: 0.4
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            visible: JournalStore.selectedDate !== JournalStore.todayKey()
                            implicitWidth: todayChipTxt.implicitWidth + 10
                            implicitHeight: 20
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.stickyYellow
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.primary

                            Text {
                                id: todayChipTxt
                                anchors.centerIn: parent
                                text: "Today"
                                color: RetroTokens.primary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: JournalStore.selectToday()
                            }
                        }

                        Rectangle {
                            id: nextDayBtn
                            readonly property bool hovered: nextDayMouse.containsMouse
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: RetroTokens.radiusSm
                            color: nextDayBtn.hovered ? RetroTokens.surfaceContainer : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "›"
                                color: nextDayBtn.hovered ? RetroTokens.primary : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 14
                                font.bold: true
                            }
                            MouseArea {
                                id: nextDayMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: JournalStore.stepDate(1)
                            }
                        }
                    }

                    // Corrupt banner if needed
                    Text {
                        visible: JournalStore.errorMessage.length > 0
                        Layout.fillWidth: true
                        text: JournalStore.errorMessage
                        color: RetroTokens.error
                        font.family: RetroTokens.fontBody
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    // Left Page Daily Notes Editor
                    Flickable {
                        id: leftFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: Math.max(height, leftPageEditor.implicitHeight)
                        clip: true

                        TextEdit {
                            id: leftPageEditor
                            width: leftFlick.width
                            height: Math.max(leftFlick.height, implicitHeight)
                            color: RetroTokens.textPrimary
                            selectionColor: RetroTokens.stickyYellow
                            selectedTextColor: RetroTokens.primary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                            wrapMode: TextEdit.Wrap

                            onTextChanged: root.pushPagesToStore(false)
                            Keys.onEscapePressed: root.finishEdit()
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    journalFocusReleaseTimer.stop();
                                    if (!root.editingActive) {
                                        root.editingActive = true;
                                        root.inputActiveRequested(true);
                                    }
                                } else if (!rightPageEditor.activeFocus && root.editingActive) {
                                    journalFocusReleaseTimer.restart();
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                width: parent.width
                                text: "• Click to write daily notes for " + JournalStore.selectedDate + "..."
                                color: RetroTokens.textMuted
                                font: leftPageEditor.font
                                wrapMode: Text.WordWrap
                                visible: leftPageEditor.text.length === 0
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !leftPageEditor.activeFocus
                            cursorShape: Qt.IBeamCursor
                            onClicked: root.beginEdit(leftPageEditor)
                        }
                    }

                    // Left page autosave status footer
                    Text {
                        Layout.fillWidth: true
                        text: JournalStore.dirty
                            ? "Autosaving locally..."
                            : (JournalStore.hasEntry ? "Autosaved locally" : "Empty entry — autosaves on edit")
                        color: JournalStore.dirty ? RetroTokens.warning : RetroTokens.textMuted
                        font.family: RetroTokens.fontMono
                        font.pixelSize: RetroTokens.textMonoSm
                        elide: Text.ElideRight
                    }
                }

                // --- RIGHT PAGE: MOOD & REFLECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    Layout.leftMargin: RetroTokens.spaceXl
                    Layout.rightMargin: RetroTokens.spaceLg
                    Layout.topMargin: RetroTokens.spaceMd
                    Layout.bottomMargin: RetroTokens.spaceMd
                    spacing: RetroTokens.spaceSm

                    // Right page header + mustard bookmark icon
                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "MOOD & REFLECTION"
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: RetroTokens.textLabelMd
                            font.bold: true
                            font.letterSpacing: 0.4
                            Layout.fillWidth: true
                        }

                        Text {
                            text: "󰃀"
                            color: RetroTokens.mustard
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 15
                        }
                    }

                    // 4-Column Tactile Mood Picker (Calm / Focus / Good / Tired)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: root.moodItems

                            delegate: Rectangle {
                                id: moodBtn
                                required property var modelData
                                readonly property bool selected: root.normalizedMood(JournalStore.mood) === modelData.id
                                readonly property bool hovered: moodMouse.containsMouse

                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: RetroTokens.radiusSm
                                color: moodBtn.selected
                                    ? RetroTokens.stickyYellow
                                    : (moodBtn.hovered ? RetroTokens.surfaceContainer : RetroTokens.surfaceContainerLow)
                                border.width: RetroTokens.borderHairline
                                border.color: moodBtn.selected
                                    ? RetroTokens.primary
                                    : (moodBtn.hovered ? RetroTokens.primary : RetroTokens.outlineVariant)

                                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: moodBtn.modelData.glyph
                                        color: moodBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontMono
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: moodBtn.modelData.label
                                        color: moodBtn.selected ? RetroTokens.primary : RetroTokens.textMuted
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: 10
                                        font.bold: moodBtn.selected
                                    }
                                }

                                MouseArea {
                                    id: moodMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const nextMood = moodBtn.selected ? "" : moodBtn.modelData.id;
                                        JournalStore.setEntry(JournalStore.content, nextMood, true);
                                    }
                                }
                            }
                        }
                    }

                    // Right Page Reflection Editor
                    Flickable {
                        id: rightFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: Math.max(height, rightPageEditor.implicitHeight)
                        clip: true

                        TextEdit {
                            id: rightPageEditor
                            width: rightFlick.width
                            height: Math.max(rightFlick.height, implicitHeight)
                            color: RetroTokens.textPrimary
                            selectionColor: RetroTokens.stickyYellow
                            selectedTextColor: RetroTokens.primary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                            wrapMode: TextEdit.Wrap

                            onTextChanged: root.pushPagesToStore(false)
                            Keys.onEscapePressed: root.finishEdit()
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    journalFocusReleaseTimer.stop();
                                    if (!root.editingActive) {
                                        root.editingActive = true;
                                        root.inputActiveRequested(true);
                                    }
                                } else if (!leftPageEditor.activeFocus && root.editingActive) {
                                    journalFocusReleaseTimer.restart();
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                width: parent.width
                                text: "Today I am grateful for..."
                                color: RetroTokens.textMuted
                                font: rightPageEditor.font
                                wrapMode: Text.WordWrap
                                visible: rightPageEditor.text.length === 0
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !rightPageEditor.activeFocus
                            cursorShape: Qt.IBeamCursor
                            onClicked: root.beginEdit(rightPageEditor)
                        }
                    }

                    // Done button while actively typing
                    RowLayout {
                        visible: root.editingActive
                        Layout.fillWidth: true

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: doneJournalTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: RetroTokens.radiusSm
                            color: RetroTokens.mustard
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.primary

                            Text {
                                id: doneJournalTxt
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
                                onClicked: root.finishEdit()
                            }
                        }
                    }
                }
            }

            // 7 Spiral Spine Binding Rings down the center
            ColumnLayout {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 16
                anchors.bottomMargin: 16
                z: 10

                Repeater {
                    model: 7
                    delegate: Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 7
                        radius: 3.5
                        color: RetroTokens.surfaceDim
                        border.width: RetroTokens.borderHairline
                        border.color: RetroTokens.primary
                    }
                }
            }
        }
    }
}
