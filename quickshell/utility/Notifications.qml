pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../themes"
import "../services"

// =============================================================================
// 07 • NOTIFICATIONS — COZY RETRO NOTIFICATION CENTER
// =============================================================================
// - Preserves integrated NotificationServer, protocol actions, inline reply,
//   DND toggle, read/unread state, 50-item bounded history, and strict privacy
//   (never logs notification body text).
// - Groups history cleanly by application with warm Cozy Retro cards.
Item {
    id: root

    signal requestClose()

    readonly property var groupedHistory: {
        const list = Array.isArray(NotificationService.history) ? NotificationService.history : [];
        const order = [];
        const groups = {};
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            const app = it.appName || "System";
            if (!groups[app]) {
                groups[app] = { appName: app, items: [] };
                order.push(app);
            }
            groups[app].items.push(it);
        }
        const out = [];
        for (let j = 0; j < order.length; j++) {
            out.push(groups[order[j]]);
        }
        return out;
    }

    function urgencyColor(urgencyStr) {
        if (urgencyStr === "critical") return RetroTokens.error;
        if (urgencyStr === "low") return RetroTokens.outlineVariant;
        return RetroTokens.mustard;
    }

    function shortTime(isoStr) {
        if (typeof isoStr !== "string" || isoStr.length < 16) return "";
        const d = new Date(isoStr);
        if (isNaN(d.getTime())) return "";
        return Qt.formatTime(d, "HH:mm");
    }

    Component.onCompleted: NotificationService.markAllRead()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: RetroTokens.spaceMd
        spacing: RetroTokens.spaceSm

        // --- Header Toolbar ---
        RowLayout {
            Layout.fillWidth: true
            spacing: RetroTokens.spaceSm

            Text {
                text: "NOTIFICATION CENTER (" + NotificationService.history.length + "/" + NotificationService.maxHistoryItems + ")"
                color: RetroTokens.textPrimary
                font.family: RetroTokens.fontHeadline
                font.pixelSize: RetroTokens.textHeadlineSm
                font.bold: true
                Layout.fillWidth: true
            }

            Rectangle {
                implicitWidth: dndLabel.implicitWidth + 16
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: NotificationService.dndEnabled ? RetroTokens.mustard : RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: NotificationService.dndEnabled ? RetroTokens.primary : RetroTokens.outline

                Text {
                    id: dndLabel
                    anchors.centerIn: parent
                    text: NotificationService.dndEnabled ? "󰂛 DND: On" : "󰂚 DND: Off"
                    color: NotificationService.dndEnabled ? RetroTokens.primary : RetroTokens.textPrimary
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelSm
                    font.bold: NotificationService.dndEnabled
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.toggleDnd()
                }
            }

            Rectangle {
                implicitWidth: clearNotifLabel.implicitWidth + 14
                implicitHeight: 26
                radius: RetroTokens.radiusSm
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline
                opacity: (NotificationService.history.length > 0 || NotificationService.liveNotifications.length > 0) ? 1.0 : 0.42

                Text {
                    id: clearNotifLabel
                    anchors.centerIn: parent
                    text: "Clear All"
                    color: RetroTokens.error
                    font.family: RetroTokens.fontLabel
                    font.pixelSize: RetroTokens.textLabelSm
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.clearHistory()
                }
            }
        }

        // --- Active Live Notifications (Actions + Inline Reply Preserved) ---
        ColumnLayout {
            visible: NotificationService.liveNotifications.length > 0
            Layout.fillWidth: true
            spacing: 5

            Text {
                text: "ACTIVE LIVE (" + NotificationService.liveNotifications.length + ")"
                color: RetroTokens.secondary
                font.family: RetroTokens.fontMono
                font.pixelSize: 10
                font.bold: true
            }

            Repeater {
                model: NotificationService.liveNotifications

                delegate: Rectangle {
                    id: liveCard
                    required property var modelData
                    readonly property string urg: NotificationService.urgencyLabel(modelData.urgency)

                    Layout.fillWidth: true
                    implicitHeight: liveCol.implicitHeight + 14
                    radius: RetroTokens.radiusSm
                    color: RetroTokens.stickyYellow
                    border.width: RetroTokens.borderHairline
                    border.color: liveCard.urg === "critical" ? RetroTokens.error : RetroTokens.primary

                    ColumnLayout {
                        id: liveCol
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: liveCard.modelData.appName || "App"
                                color: RetroTokens.secondary
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Text {
                                text: liveCard.modelData.summary || ""
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontTitle
                                font.pixelSize: RetroTokens.textBodySm
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                implicitWidth: 20
                                implicitHeight: 20
                                radius: 4
                                color: RetroTokens.surfaceBright
                                border.width: 1
                                border.color: RetroTokens.outline

                                Text { anchors.centerIn: parent; text: "×"; color: RetroTokens.error; font.family: RetroTokens.fontMono; font.pixelSize: 11; font.bold: true }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: NotificationService.dismissLive(liveCard.modelData) }
                            }
                        }

                        Text {
                            visible: (liveCard.modelData.body || "").length > 0
                            text: liveCard.modelData.body || ""
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontBody
                            font.pixelSize: RetroTokens.textBodySm
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        // Protocol action pills
                        RowLayout {
                            visible: liveCard.modelData.actions && liveCard.modelData.actions.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: liveCard.modelData.actions

                                delegate: Rectangle {
                                    id: actionBtn
                                    required property var modelData

                                    implicitWidth: actTxt.implicitWidth + 14
                                    implicitHeight: 22
                                    radius: 4
                                    color: RetroTokens.mustard
                                    border.width: 1
                                    border.color: RetroTokens.primary

                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: actionBtn.modelData.text || actionBtn.modelData.identifier
                                        color: RetroTokens.primary
                                        font.family: RetroTokens.fontLabel
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NotificationService.invokeAction(actionBtn.modelData)
                                    }
                                }
                            }
                        }

                        // Inline reply box
                        Rectangle {
                            visible: liveCard.modelData.hasInlineReply === true
                            Layout.fillWidth: true
                            implicitHeight: 26
                            radius: 4
                            color: RetroTokens.surfaceBright
                            border.width: 1
                            border.color: replyInput.activeFocus ? RetroTokens.primary : RetroTokens.outline

                            TextInput {
                                id: replyInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: RetroTokens.textPrimary
                                font.family: RetroTokens.fontBody
                                font.pixelSize: RetroTokens.textBodySm
                                clip: true

                                Keys.onReturnPressed: {
                                    if (NotificationService.sendReply(liveCard.modelData, text)) {
                                        text = "";
                                    }
                                }
                                Keys.onEnterPressed: {
                                    if (NotificationService.sendReply(liveCard.modelData, text)) {
                                        text = "";
                                    }
                                }
                                Keys.onEscapePressed: function(event) {
                                    replyInput.focus = false;
                                    event.accepted = true;
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: liveCard.modelData.inlineReplyPlaceholder || "Type reply and press Enter..."
                                    color: RetroTokens.textMuted
                                    font: replyInput.font
                                    visible: replyInput.text.length === 0
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Empty State ---
        Item {
            visible: NotificationService.history.length === 0 && NotificationService.liveNotifications.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: "All Caught Up"
                    color: RetroTokens.textPrimary
                    font.family: RetroTokens.fontHeadline
                    font.pixelSize: RetroTokens.textHeadlineMd
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Integrated Quickshell NotificationServer is active. Bounded to " + NotificationService.maxHistoryItems + " entries locally."
                    color: RetroTokens.textMuted
                    font.family: RetroTokens.fontBody
                    font.pixelSize: RetroTokens.textBodySm
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    Layout.maximumWidth: 420
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // --- Grouped Notification History (Grouped by Application) ---
        ListView {
            id: groupList
            visible: root.groupedHistory.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: RetroTokens.spaceSm
            clip: true
            model: root.groupedHistory

            delegate: Rectangle {
                id: appGroupCard
                required property var modelData
                property bool collapsed: false

                width: groupList.width
                implicitHeight: groupCol.implicitHeight + 14
                radius: RetroTokens.radiusMd
                color: RetroTokens.surfaceBright
                border.width: RetroTokens.borderHairline
                border.color: RetroTokens.outline

                ColumnLayout {
                    id: groupCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    // App Group Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: appGroupCard.collapsed ? "▸" : "▾"
                            color: RetroTokens.textMuted
                            font.family: RetroTokens.fontMono
                            font.pixelSize: 11
                        }

                        Text {
                            text: appGroupCard.modelData.appName
                            color: RetroTokens.textPrimary
                            font.family: RetroTokens.fontHeadline
                            font.pixelSize: RetroTokens.textTitleSm
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            implicitWidth: cntTxt.implicitWidth + 10
                            implicitHeight: 18
                            radius: 9
                            color: RetroTokens.surfaceContainer
                            border.width: 1
                            border.color: RetroTokens.outlineVariant

                            Text {
                                id: cntTxt
                                anchors.centerIn: parent
                                text: String(appGroupCard.modelData.items.length)
                                color: RetroTokens.textMuted
                                font.family: RetroTokens.fontMono
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: appGroupCard.collapsed = !appGroupCard.collapsed
                        }
                    }

                    // Notifications within this app group
                    ColumnLayout {
                        visible: !appGroupCard.collapsed
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: appGroupCard.modelData.items

                            delegate: Rectangle {
                                id: histItem
                                required property var modelData

                                Layout.fillWidth: true
                                implicitHeight: histCol.implicitHeight + 10
                                radius: RetroTokens.radiusSm
                                color: RetroTokens.stickyCream
                                border.width: 1
                                border.color: RetroTokens.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 8

                                    Rectangle {
                                        Layout.preferredWidth: 3
                                        Layout.fillHeight: true
                                        radius: 1.5
                                        color: root.urgencyColor(histItem.modelData.urgency)
                                    }

                                    ColumnLayout {
                                        id: histCol
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                text: histItem.modelData.summary || "(No subject)"
                                                color: RetroTokens.textPrimary
                                                font.family: RetroTokens.fontTitle
                                                font.pixelSize: RetroTokens.textBodySm
                                                font.bold: true
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: root.shortTime(histItem.modelData.timestamp)
                                                color: RetroTokens.textMuted
                                                font.family: RetroTokens.fontMono
                                                font.pixelSize: 10
                                            }
                                        }

                                        Text {
                                            visible: histItem.modelData.body.length > 0
                                            text: histItem.modelData.body
                                            color: RetroTokens.textMuted
                                            font.family: RetroTokens.fontBody
                                            font.pixelSize: RetroTokens.textBodySm
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: 20
                                        implicitHeight: 20
                                        radius: 4
                                        color: "transparent"

                                        Text { anchors.centerIn: parent; text: "×"; color: RetroTokens.textMuted; font.family: RetroTokens.fontMono; font.pixelSize: 12 }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NotificationService.removeHistoryItem(histItem.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
