pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 05 • TODAY'S TO-DO (+ Integrated Daily Progress) — Cozy Retro Planner view
// =============================================================================
// Visual Source of Truth: Stitch `a._desktop_overview_1920x1080/screen.png`
// - Integrated reactive mustard progress bar directly synced with TodoStore.
// - Inline add-task input, Today/Any due toggle, checkbox toggle, inline edit,
//   and delete with OnDemand keyboard focus ONLY while actively typing.
PaperCard {
    id: root

    property bool embedded: false
    property bool assignTodayDue: true
    property string editingTaskId: ""
    property string editingDraft: ""
    property bool inputFocusActive: false

    signal inputActiveRequested(bool active)

    readonly property bool hasTodayTasks: TodoStore.todayTotalCount > 0

    elevated: !root.embedded
    cardColor: root.embedded ? "transparent" : RetroTokens.surfaceBright
    borderColor: root.embedded ? "transparent" : RetroTokens.primaryContainer
    borderWidth: root.embedded ? 0 : RetroTokens.borderCard
    contentPadding: root.embedded ? 0 : RetroTokens.spaceLg

    implicitWidth: root.embedded ? 488 : 520
    implicitHeight: root.embedded ? 294 : 344

    function setInputState(active) {
        root.inputFocusActive = active;
        root.inputActiveRequested(active);
    }

    function beginAddFocus() {
        todoFocusReleaseTimer.stop();
        root.editingTaskId = "";
        root.setInputState(true);
        Qt.callLater(function() {
            addInput.forceActiveFocus();
        });
    }

    function releaseKeyboardFocus() {
        todoFocusReleaseTimer.stop();
        addInput.focus = false;
        root.editingTaskId = "";
        root.editingDraft = "";
        root.setInputState(false);
    }

    // Grace timer prevents premature focus drop when switching between Add input,
    // inline edit, or waiting for Wayland OnDemand keyboard focus delivery.
    Timer {
        id: todoFocusReleaseTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!addInput.activeFocus && root.editingTaskId.length === 0 && root.inputFocusActive) {
                root.setInputState(false);
            }
        }
    }

    function submitNewTask() {
        const clean = addInput.text.trim();
        if (clean.length === 0) {
            return;
        }
        const due = root.assignTodayDue ? TodoStore.todayKey : "";
        TodoStore.addTask(clean, due);
        addInput.text = "";
    }

    function commitInlineEdit(taskId, newText) {
        const clean = newText.trim();
        if (clean.length > 0) {
            TodoStore.updateTask(taskId, clean);
        }
        root.editingTaskId = "";
        root.editingDraft = "";
        root.setInputState(false);
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: RetroTokens.spaceSm

        // Standalone header (hidden when hosted inside WidgetContainer)
        RowLayout {
            visible: !root.embedded
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "05 • TODAY'S TO-DO"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                font.letterSpacing: 0.4
                Layout.fillWidth: true
            }

            Rectangle {
                implicitWidth: saBadgeTxt.implicitWidth + 12
                implicitHeight: 22
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outlineVariant

                Text {
                    id: saBadgeTxt
                    anchors.centerIn: parent
                    text: "DAILY TASKS"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
            }
        }

        // Corrupt/error banner
        Rectangle {
            visible: TodoStore.errorMessage.length > 0
            Layout.fillWidth: true
            implicitHeight: errTxt.implicitHeight + 8
            radius: RetroTokens.radiusSm
            color: RetroTokens.errorContainer
            border.width: RetroTokens.borderHairline
            border.color: RetroTokens.error

            Text {
                id: errTxt
                anchors.fill: parent
                anchors.margins: 4
                text: TodoStore.errorMessage
                color: RetroTokens.textOnErrorContainer
                font.family: RetroTokens.fontBody
                font.pixelSize: RetroTokens.textBodySm
                wrapMode: Text.WordWrap
            }
        }

        // --- Integrated Daily Progress Bar (Zero Polling) ---
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 10
                radius: 5
                color: RetroTokens.surfaceContainerHigh
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * TodoStore.todayProgressRatio)
                    radius: 4
                    color: TodoStore.todayProgressPercent === 100 ? RetroTokens.olive : RetroTokens.mustard

                    Behavior on width {
                        NumberAnimation { duration: RetroTokens.durationEnter; easing.type: Easing.OutCubic }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.hasTodayTasks
                    ? (TodoStore.todayProgressPercent + "% COMPLETED • "
                        + TodoStore.todayCompletedCount + " OF " + TodoStore.todayTotalCount + " DONE")
                    : "0% COMPLETED • NO TASKS FOR TODAY"
                color: RetroTokens.textMuted
                font.family: RetroTokens.fontMono
                font.pixelSize: RetroTokens.textMonoSm
                font.weight: Font.Medium
            }
        }

        // --- Add Task Input Row ---
        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: (root.inputFocusActive && addInput.activeFocus)
                    ? RetroTokens.primary
                    : RetroTokens.outline

                TextInput {
                    id: addInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    color: RetroTokens.textPrimary
                    selectionColor: RetroTokens.stickyYellow
                    selectedTextColor: RetroTokens.primary
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    clip: true

                    Keys.onReturnPressed: root.submitNewTask()
                    Keys.onEnterPressed: root.submitNewTask()
                    Keys.onEscapePressed: root.releaseKeyboardFocus()
                    onActiveFocusChanged: {
                        if (activeFocus) {
                            todoFocusReleaseTimer.stop();
                            if (!root.inputFocusActive) {
                                root.setInputState(true);
                            }
                        } else if (root.editingTaskId.length === 0) {
                            todoFocusReleaseTimer.restart();
                        }
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Add a task..."
                        color: RetroTokens.textMuted
                        font: addInput.font
                        visible: addInput.text.length === 0
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !addInput.activeFocus
                    cursorShape: Qt.IBeamCursor
                    onClicked: root.beginAddFocus()
                }
            }

            // Today / Any due date chip
            Rectangle {
                implicitWidth: dueTxt.implicitWidth + 14
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: root.assignTodayDue ? RetroTokens.stickyYellow : RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: root.assignTodayDue ? RetroTokens.outline : RetroTokens.outlineVariant

                Text {
                    id: dueTxt
                    anchors.centerIn: parent
                    text: root.assignTodayDue ? "Today" : "Any"
                    color: root.assignTodayDue ? RetroTokens.primary : RetroTokens.textMuted
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelSm
                    font.bold: root.assignTodayDue
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.assignTodayDue = !root.assignTodayDue
                }
            }

            // Add button (+)
            Rectangle {
                id: addBtn
                readonly property bool hovered: addMouse.containsMouse

                implicitWidth: 28
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: addBtn.hovered ? RetroTokens.mustard : RetroTokens.surfaceContainer
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.primary

                Behavior on color { ColorAnimation { duration: RetroTokens.durationState } }

                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: RetroTokens.primary
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 15
                    font.bold: true
                }

                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.submitNewTask()
                }
            }

            // Esc button while typing
            Rectangle {
                visible: root.inputFocusActive
                implicitWidth: escTxt.implicitWidth + 10
                implicitHeight: 28
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceContainerLow
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                Text {
                    id: escTxt
                    anchors.centerIn: parent
                    text: "Esc"
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontMono
                    font.pixelSize: 10
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.releaseKeyboardFocus()
                }
            }
        }

        // --- Empty State ---
        Item {
            visible: TodoStore.tasks.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: "Your planner list is clear"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineSm
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Add a task above to track today's progress."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // --- Hairline-Divided Retro Checklist ---
        ListView {
            id: taskList
            visible: TodoStore.tasks.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            clip: true
            model: TodoStore.tasks

            delegate: Item {
                id: rowItem
                required property var modelData
                required property int index
                readonly property bool isEditing: root.editingTaskId === modelData.id

                width: taskList.width
                implicitHeight: Math.max(34, rowLayout.implicitHeight + 12)

                HoverHandler { id: rowHover }

                // Hairline divider between rows (exact Stitch divide-y style)
                Rectangle {
                    visible: rowItem.index > 0
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: RetroTokens.outlineVariant
                    opacity: 0.65
                }

                RowLayout {
                    id: rowLayout
                    anchors.fill: parent
                    anchors.topMargin: 6
                    anchors.bottomMargin: 6
                    spacing: RetroTokens.spaceSm

                    // Tactile retro checkbox (caramel when checked)
                    Rectangle {
                        implicitWidth: 16
                        implicitHeight: 16
                        radius: 4
                        color: rowItem.modelData.completed ? RetroTokens.caramel : "transparent"
                        border.width: RetroTokens.borderHairline
                        border.color: rowItem.modelData.completed ? RetroTokens.primary : RetroTokens.outline

                        Text {
                            anchors.centerIn: parent
                            text: rowItem.modelData.completed ? "✓" : ""
                            color: RetroTokens.textOnPrimary
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 10
                            font.bold: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: TodoStore.toggleTask(rowItem.modelData.id)
                        }
                    }

                    // Task title or inline editor
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: rowItem.isEditing ? 22 : titleTxt.implicitHeight

                        Text {
                            id: titleTxt
                            visible: !rowItem.isEditing
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowItem.modelData.title
                            color: rowItem.modelData.completed ? RetroTokens.textMuted : RetroTokens.textPrimary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodyMd
                            font.strikeout: rowItem.modelData.completed
                            wrapMode: Text.WordWrap

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: TodoStore.toggleTask(rowItem.modelData.id)
                            }
                        }

                        TextInput {
                            id: inlineEditor
                            visible: rowItem.isEditing
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            color: RetroTokens.textPrimary
                            selectionColor: RetroTokens.stickyYellow
                            selectedTextColor: RetroTokens.primary
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodyMd
                            clip: true

                            onTextEdited: {
                                if (rowItem.isEditing) {
                                    root.editingDraft = text;
                                }
                            }
                            Keys.onReturnPressed: root.commitInlineEdit(rowItem.modelData.id, text)
                            Keys.onEnterPressed: root.commitInlineEdit(rowItem.modelData.id, text)
                            Keys.onEscapePressed: root.releaseKeyboardFocus()
                            onActiveFocusChanged: {
                                if (!activeFocus && rowItem.isEditing) {
                                    root.commitInlineEdit(rowItem.modelData.id, text);
                                }
                            }
                        }
                    }

                    // Contextual edit & delete controls on row hover/editing
                    RowLayout {
                        visible: rowHover.hovered || rowItem.isEditing
                        spacing: 3

                        Rectangle {
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: 4
                            color: RetroTokens.surfaceContainer
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.outlineVariant

                            Text {
                                anchors.centerIn: parent
                                text: rowItem.isEditing ? "✓" : "✎"
                                color: rowItem.isEditing ? RetroTokens.olive : RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (rowItem.isEditing) {
                                        root.commitInlineEdit(rowItem.modelData.id, inlineEditor.text);
                                    } else {
                                        root.editingTaskId = rowItem.modelData.id;
                                        root.editingDraft = rowItem.modelData.title;
                                        inlineEditor.text = rowItem.modelData.title;
                                        root.setInputState(true);
                                        Qt.callLater(function() {
                                            inlineEditor.forceActiveFocus();
                                            inlineEditor.selectAll();
                                        });
                                    }
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: 4
                            color: RetroTokens.surfaceContainer
                            border.width: RetroTokens.borderHairline
                            border.color: RetroTokens.outlineVariant

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: RetroTokens.error
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 11
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (rowItem.isEditing) {
                                        root.releaseKeyboardFocus();
                                    }
                                    TodoStore.removeTask(rowItem.modelData.id);
                                }
                            }
                        }
                    }

                    // Due date label on the right (exact Stitch look)
                    Text {
                        visible: rowItem.modelData.dueDate.length > 0 && !rowItem.isEditing
                        text: rowItem.modelData.dueDate === TodoStore.todayKey
                            ? "Today"
                            : rowItem.modelData.dueDate
                        color: rowItem.modelData.completed
                            ? RetroTokens.textMuted
                            : (rowItem.modelData.dueDate < TodoStore.todayKey ? RetroTokens.terracotta : RetroTokens.secondary)
                        font.family: RetroTokens.fontMono
                        font.pixelSize: RetroTokens.textMonoSm
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }
}
