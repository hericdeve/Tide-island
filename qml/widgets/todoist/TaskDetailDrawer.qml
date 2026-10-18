import QtQuick
import QtQuick.Controls
import IslandBackend
import "../components"

FocusScope {
    id: root

    property var taskData: null
    property var comments: []
    property var widgetContext: null

    signal closeRequested()
    signal updateRequested(string taskId, string content, string due, int priority, string description)
    signal rescheduleRequested(string taskId, string date)
    signal deleteRequested(string taskId)
    signal addCommentRequested(string taskId, string text)

    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int titleFontSize: widgetContext ? widgetContext.titleFontSize : 20
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property string taskId: taskData ? String(taskData.id || "") : ""
    property string editTitle: taskData ? String(taskData.content || "") : ""
    property string editDescription: taskData ? String(taskData.description || "") : ""
    property int editPriority: taskData ? Number(taskData.priority || 1) : 1
    property string editDue: taskData ? String(taskData.dueString || "") : ""
    property string newCommentText: ""

    // Expose natural required height so parent widget can drive dynamic notch expansion
    readonly property real naturalRequiredHeight: 280

    onTaskDataChanged: {
        if (taskData) {
            editTitle = String(taskData.content || "");
            editDescription = String(taskData.description || "");
            editPriority = Number(taskData.priority || 1);
            editDue = String(taskData.dueString || "");
        }
    }

    onVisibleChanged: {
        if (visible) {
            root.forceActiveFocus();
            titleInput.forceActiveFocus();
        }
    }

    Keys.onEscapePressed: function(event) {
        event.accepted = true;
        root.closeRequested();
    }

    Item {
        id: cardContainer
        anchors.fill: parent
        clip: true

        // Eat clicks, hovers, and wheel scrolls so nothing propagates underneath
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: function(wheel) { wheel.accepted = true; }
            onClicked: {}
        }

        // ── 1. Top Header Row ─────────────────────────────────────────────────
        Item {
            id: topHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                WidgetIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰄲"
                    size: 16
                    color: StyleTokens.accent
                    widgetContext: root.widgetContext
                }

                WidgetTextView {
                    anchors.verticalCenter: parent.verticalCenter
                    role: "title"
                    text: "Task Details"
                    widgetContext: root.widgetContext
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // Priority Cycle Button (Cycles P4 -> P3 -> P2 -> P1 on click)
                Rectangle {
                    id: prioBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: 24
                    width: prioRow.implicitWidth + 14
                    radius: 6
                    readonly property var priorityColors: ({
                        1: "#808080",
                        2: "#4073d6",
                        3: "#f2994a",
                        4: "#de4c4a"
                    })
                    readonly property var priorityLabels: ({
                        1: "P4",
                        2: "P3",
                        3: "P2",
                        4: "P1"
                    })
                    color: priorityColors[root.editPriority] || "#808080"
                    border.width: 1
                    border.color: priorityColors[root.editPriority] || "#808080"

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    Row {
                        id: prioRow
                        anchors.centerIn: parent
                        spacing: 3

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰈺"
                            size: 11
                            color: StyleTokens.textOnAccent
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "caption"
                            text: prioBtn.priorityLabels[root.editPriority] || "P4"
                            colorOverride: StyleTokens.textOnAccent
                            widgetContext: root.widgetContext
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.editPriority = (root.editPriority >= 4) ? 1 : (root.editPriority + 1);
                        }
                    }
                }

                // Header Close Button (Icon Only - cancels any action)
                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰅖"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    onClicked: root.closeRequested()
                }
            }
        }

        // ── 2. Bottom Input Bars Container (Anchored to Bottom) ───────────────
        Column {
            id: bottomInputsContainer
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 6

            // Task Title Input Bar + Icon-Only Save ("󰄬") & Delete ("󰆴") Buttons
            Row {
                width: parent.width
                height: 28
                spacing: 6

                Rectangle {
                    width: parent.width - (saveBtn.width + delBtn.width + parent.spacing * 2)
                    height: parent.height
                    radius: StyleTokens.radiusPrompt
                    color: StyleTokens.input
                    border.width: titleInput.activeFocus ? 1.5 : 1.0
                    border.color: titleInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰄲"
                            size: 13
                            color: titleInput.activeFocus ? StyleTokens.accent : StyleTokens.textTertiary
                            widgetContext: root.widgetContext
                        }

                        TextInput {
                            id: titleInput
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 20
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: root.textFontFamily
                            font.pixelSize: Math.round(13 * root.bodyFontSize / 16.0)
                            font.bold: true
                            color: StyleTokens.textPrimary
                            text: root.editTitle
                            onTextChanged: root.editTitle = text
                            onAccepted: saveBtn.clicked()
                            selectByMouse: true

                            WidgetTextView {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Task title..."
                                role: "caption"
                                colorOverride: StyleTokens.textTertiary
                                visible: titleInput.text.length === 0
                                widgetContext: root.widgetContext
                            }
                        }
                    }
                }

                WidgetActionButton {
                    id: saveBtn
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰄬"
                    buttonStyle: "primary"
                    widgetContext: root.widgetContext
                    onClicked: {
                        if (root.taskId.length > 0) {
                            root.updateRequested(root.taskId, root.editTitle, root.editDue, root.editPriority, root.editDescription);
                        }
                    }
                }

                WidgetActionButton {
                    id: delBtn
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰆴"
                    buttonStyle: "danger"
                    widgetContext: root.widgetContext
                    onClicked: {
                        if (root.taskId.length > 0) {
                            root.deleteRequested(root.taskId);
                        }
                    }
                }
            }

            // Task Description Input Bar
            Rectangle {
                width: parent.width
                height: 28
                radius: StyleTokens.radiusPrompt
                color: StyleTokens.input
                border.width: descInput.activeFocus ? 1.5 : 1.0
                border.color: descInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰈙"
                        size: 13
                        color: descInput.activeFocus ? StyleTokens.accent : StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }

                    TextInput {
                        id: descInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 20
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: root.textFontFamily
                        font.pixelSize: Math.round(12 * root.bodyFontSize / 16.0)
                        color: StyleTokens.textPrimary
                        text: root.editDescription
                        onTextChanged: root.editDescription = text
                        onAccepted: saveBtn.clicked()
                        selectByMouse: true

                        WidgetTextView {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Description (optional)..."
                            role: "caption"
                            colorOverride: StyleTokens.textTertiary
                            visible: descInput.text.length === 0
                            widgetContext: root.widgetContext
                        }
                    }
                }
            }

            // Add Comment Input Bar + Icon-Only Post ("󰆈") Button
            Row {
                width: parent.width
                height: 28
                spacing: 6

                Rectangle {
                    width: parent.width - (postCommentBtn.width + parent.spacing)
                    height: parent.height
                    radius: StyleTokens.radiusPrompt
                    color: StyleTokens.input
                    border.width: commentInput.activeFocus ? 1.5 : 1.0
                    border.color: commentInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰆈"
                            size: 13
                            color: commentInput.activeFocus ? StyleTokens.accent : StyleTokens.textTertiary
                            widgetContext: root.widgetContext
                        }

                        TextInput {
                            id: commentInput
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 20
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: root.textFontFamily
                            font.pixelSize: Math.round(12 * root.bodyFontSize / 16.0)
                            color: StyleTokens.textPrimary
                            text: root.newCommentText
                            onTextChanged: root.newCommentText = text
                            onAccepted: postCommentBtn.clicked()
                            selectByMouse: true

                            WidgetTextView {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Add a comment..."
                                role: "caption"
                                colorOverride: StyleTokens.textTertiary
                                visible: commentInput.text.length === 0
                                widgetContext: root.widgetContext
                            }
                        }
                    }
                }

                WidgetActionButton {
                    id: postCommentBtn
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰆈"
                    buttonStyle: "secondary"
                    widgetContext: root.widgetContext
                    onClicked: {
                        if (root.taskId.length > 0 && root.newCommentText.trim().length > 0) {
                            root.addCommentRequested(root.taskId, root.newCommentText.trim());
                            root.newCommentText = "";
                        }
                    }
                }
            }
        }

        // ── 3. Middle Scrollable Content (Due Dates & Comments History) ───────
        Flickable {
            id: scrollArea
            anchors.top: topHeader.bottom
            anchors.bottom: bottomInputsContainer.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            contentWidth: width
            contentHeight: middleColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            WheelHandler {
                target: null
                orientation: Qt.Vertical
                acceptedDevices: PointerDevice.AllDevices
                onWheel: (event) => {
                    const px = (event.pixelDelta && event.pixelDelta.x !== undefined) ? event.pixelDelta.x : 0;
                    const py = (event.pixelDelta && event.pixelDelta.y !== undefined) ? event.pixelDelta.y : 0;
                    const ax = (event.angleDelta && event.angleDelta.x !== undefined) ? event.angleDelta.x : 0;
                    const ay = (event.angleDelta && event.angleDelta.y !== undefined) ? event.angleDelta.y : 0;
                    const dx = Math.abs(px) > 0.001 ? px : (ax / 120.0 * 80);
                    const dy = Math.abs(py) > 0.001 ? py : (ay / 120.0 * 80);

                    if (Math.abs(dx) > Math.abs(dy) && Math.abs(dx) > 1.0) {
                        return;
                    }

                    if (Math.abs(dy) > 0.001) {
                        const minY = scrollArea.originY;
                        const maxY = Math.max(minY, scrollArea.originY + scrollArea.contentHeight - scrollArea.height);
                        scrollArea.contentY = Math.max(minY, Math.min(maxY, scrollArea.contentY - dy));
                        event.accepted = true;
                    }
                }
            }

            Column {
                id: middleColumn
                width: parent.width
                spacing: 8

                // Due Date Quick Chips Row
                Row {
                    width: parent.width
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰥔"
                        size: 13
                        color: StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }

                    Repeater {
                        model: ["today", "tomorrow", "next week", "no date"]

                        Rectangle {
                            height: 22
                            width: chipText.implicitWidth + 14
                            radius: 6
                            color: root.editDue.toLowerCase() === modelData ? StyleTokens.accent : StyleTokens.buttonFill
                            border.width: 1
                            border.color: StyleTokens.inputBorder

                            WidgetTextView {
                                id: chipText
                                anchors.centerIn: parent
                                role: "caption"
                                text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                                colorOverride: root.editDue.toLowerCase() === modelData ? StyleTokens.textOnAccent : StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.editDue = modelData;
                                    if (root.taskId.length > 0) {
                                        root.rescheduleRequested(root.taskId, modelData);
                                    }
                                }
                            }
                        }
                    }
                }

                // Comments Header
                Row {
                    width: parent.width
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰆈"
                        size: 13
                        color: StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        text: "Comments (" + (root.comments ? root.comments.length : 0) + ")"
                        colorOverride: StyleTokens.textSecondary
                        widgetContext: root.widgetContext
                    }
                }

                // Scrollable Comments List
                ListView {
                    id: commentListView
                    width: parent.width
                    height: Math.min(84, Math.max(0, (root.comments ? root.comments.length : 0) * 26))
                    opacity: (root.comments && root.comments.length > 0) ? 1.0 : 0.0
                    model: root.comments
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    delegate: Rectangle {
                        width: commentListView.width
                        height: 24
                        radius: 4
                        color: StyleTokens.cardFillHover

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            WidgetTextView {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 64
                                role: "caption"
                                text: modelData.content || ""
                                overflowMode: "elide"
                                widgetContext: root.widgetContext
                            }

                            WidgetTextView {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                text: (modelData.postedAt || "").slice(0, 10)
                                colorOverride: StyleTokens.textTertiary
                                widgetContext: root.widgetContext
                            }
                        }
                    }
                }
            }
        }
    }
}
