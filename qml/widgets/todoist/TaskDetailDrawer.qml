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
    signal openBrowserRequested(string taskId)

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

    Rectangle {
        id: cardBg
        anchors.fill: parent
        color: StyleTokens.module
        radius: StyleTokens.radiusModule
        border.width: 1.0
        border.color: StyleTokens.inputBorder
        clip: true

        // Eat clicks, hovers, and wheel scrolls so nothing propagates underneath
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: function(wheel) { wheel.accepted = true; }
            onClicked: {}
        }

        // ── Top Header Row ────────────────────────────────────────────────────
        Item {
            id: topHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 10
            anchors.leftMargin: 12
            anchors.rightMargin: 12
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

                // Priority Selection Chips
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: [
                            { p: 4, label: "P1", color: "#de4c4a" },
                            { p: 3, label: "P2", color: "#f2994a" },
                            { p: 2, label: "P3", color: "#4073d6" },
                            { p: 1, label: "P4", color: "#808080" }
                        ]

                        Rectangle {
                            width: 28
                            height: 22
                            radius: 6
                            color: root.editPriority === modelData.p ? modelData.color : StyleTokens.input
                            border.width: 1
                            border.color: root.editPriority === modelData.p ? modelData.color : StyleTokens.inputBorder

                            WidgetTextView {
                                anchors.centerIn: parent
                                role: "caption"
                                text: modelData.label
                                colorOverride: root.editPriority === modelData.p ? StyleTokens.textOnAccent : StyleTokens.textSecondary
                                widgetContext: root.widgetContext
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.editPriority = modelData.p
                            }
                        }
                    }
                }

                // Header Close Button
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

        // ── Bottom Action Buttons Bar ─────────────────────────────────────────
        Row {
            id: bottomActions
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottomMargin: 10
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 30
            spacing: 8

            WidgetActionButton {
                variant: "capsule"
                icon: "󰅖"
                label: "Cancel"
                buttonStyle: "secondary"
                widgetContext: root.widgetContext
                onClicked: root.closeRequested()
            }

            WidgetActionButton {
                variant: "capsule"
                icon: "󰄬"
                label: "Save"
                buttonStyle: "primary"
                widgetContext: root.widgetContext
                onClicked: {
                    if (root.taskId.length > 0) {
                        root.updateRequested(root.taskId, root.editTitle, root.editDue, root.editPriority, root.editDescription);
                    }
                }
            }

            WidgetActionButton {
                variant: "capsule"
                icon: "󰖟"
                label: "Browser"
                buttonStyle: "secondary"
                widgetContext: root.widgetContext
                onClicked: {
                    if (root.taskId.length > 0) {
                        root.openBrowserRequested(root.taskId);
                    }
                }
            }

            WidgetActionButton {
                variant: "capsule"
                icon: "󰆴"
                label: "Delete"
                buttonStyle: "danger"
                widgetContext: root.widgetContext
                onClicked: {
                    if (root.taskId.length > 0) {
                        root.deleteRequested(root.taskId);
                    }
                }
            }
        }

        // ── Static Add Comment Bar (Anchored Above Bottom Actions) ────────────
        Column {
            id: staticCommentFooter
            anchors.bottom: bottomActions.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottomMargin: 8
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 6

            Rectangle {
                width: parent.width
                height: 1
                color: StyleTokens.track
            }

            Row {
                width: parent.width
                height: 28
                spacing: 6

                Rectangle {
                    width: parent.width - 64
                    height: 28
                    radius: StyleTokens.radiusPrompt
                    color: StyleTokens.input
                    border.width: 1
                    border.color: commentInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                    TextInput {
                        id: commentInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: root.textFontFamily
                        font.pixelSize: Math.round(12 * root.bodyFontSize / 16.0)
                        color: StyleTokens.textPrimary
                        text: root.newCommentText
                        onTextChanged: root.newCommentText = text
                        onAccepted: postCommentBtn.clicked()
                    }
                }

                WidgetActionButton {
                    id: postCommentBtn
                    variant: "capsule"
                    icon: "󰆈"
                    label: "Post"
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

        // ── Middle Scrollable Form Content ────────────────────────────────────
        Flickable {
            id: scrollArea
            anchors.top: topHeader.bottom
            anchors.bottom: staticCommentFooter.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 8
            anchors.bottomMargin: 6
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            contentWidth: width
            contentHeight: formColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            WheelHandler {
                target: scrollArea
                onWheel: function(event) {
                    const delta = event.angleDelta.y;
                    if (delta > 0) {
                        scrollArea.flick(0, 300);
                    } else if (delta < 0) {
                        scrollArea.flick(0, -300);
                    }
                }
            }

            Column {
                id: formColumn
                width: parent.width
                spacing: 8

                // ── Title Input Field ─────────────────────────────────────────────────
                Rectangle {
                    width: parent.width
                    height: 32
                    radius: StyleTokens.radiusPrompt
                    color: StyleTokens.input
                    border.width: titleInput.activeFocus ? 1.5 : 1.0
                    border.color: titleInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                    TextInput {
                        id: titleInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: root.textFontFamily
                        font.pixelSize: Math.round(13 * root.bodyFontSize / 16.0)
                        font.bold: true
                        color: StyleTokens.textPrimary
                        text: root.editTitle
                        onTextChanged: root.editTitle = text
                        selectByMouse: true
                        focus: true
                    }
                }

                // ── Description Input Field ───────────────────────────────────────────
                Rectangle {
                    width: parent.width
                    height: 48
                    radius: StyleTokens.radiusPrompt
                    color: StyleTokens.input
                    border.width: descInput.activeFocus ? 1.5 : 1.0
                    border.color: descInput.activeFocus ? StyleTokens.accent : StyleTokens.inputBorder

                    TextEdit {
                        id: descInput
                        anchors.fill: parent
                        anchors.margins: 6
                        font.family: root.textFontFamily
                        font.pixelSize: Math.round(12 * root.bodyFontSize / 16.0)
                        color: StyleTokens.textSecondary
                        text: root.editDescription
                        onTextChanged: root.editDescription = text
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                    }
                }

                // ── Due Date Quick Chips Row ──────────────────────────────────────────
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

                // ── Comments List ─────────────────────────────────────────────────────
                // ── Comments List & Add Comment Row ───────────────────────────────────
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

                // Scrollable Comments
                ListView {
                    id: commentListView
                    width: parent.width
                    height: Math.min(72, Math.max(0, (root.comments ? root.comments.length : 0) * 24))
                    opacity: (root.comments && root.comments.length > 0) ? 1.0 : 0.0
                    model: root.comments
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    delegate: Rectangle {
                        width: commentListView.width
                        height: 22
                        radius: 4
                        color: StyleTokens.cardFillHover

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            WidgetTextView {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 60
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
