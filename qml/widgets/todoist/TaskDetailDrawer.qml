import QtQuick
import QtQuick.Controls
import IslandBackend
import "../components"

FocusScope {
    id: root

    property var taskData: null
    property var comments: []
    property var widgetContext: null
    property real cornerRadius: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
        ? UserConfig.notchBottomCornerRadius
        : (widgetContext && widgetContext.cornerRadius !== undefined ? widgetContext.cornerRadius : 14)

    signal closeRequested()
    signal completeRequested(string taskId)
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
    property bool commentsExpanded: false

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

    readonly property bool hasActiveTextInput: visible && (
        (typeof commentInput !== "undefined" && commentInput && commentInput.activeFocus)
        || (typeof titleInput !== "undefined" && titleInput && titleInput.activeFocus)
        || (typeof descInput !== "undefined" && descInput && descInput.activeFocus)
    )

    // Expose natural required height dynamically so parent widget can drive responsive notch resizing
    readonly property real naturalRequiredHeight: {
        const headerH = topHeader ? topHeader.height : 32;
        const marginsH = 12;
        const bodyH = docColumn ? docColumn.implicitHeight : 52;
        const footerH = commentsFooter ? commentsFooter.height : 28;
        return Math.round(headerH + marginsH + bodyH + footerH);
    }

    function saveAndClose() {
        const origContent = taskData ? String(taskData.content || "") : "";
        const origDesc = taskData ? String(taskData.description || "") : "";
        const origPrio = taskData ? Number(taskData.priority || 1) : 1;
        const origDue = taskData ? String(taskData.dueString || "") : "";

        const isDirty = (editTitle !== origContent) ||
                        (editDescription !== origDesc) ||
                        (editPriority !== origPrio) ||
                        (editDue !== origDue);

        if (isDirty && root.taskId.length > 0) {
            root.updateRequested(root.taskId, editTitle, editDue, editPriority, editDescription);
        } else {
            root.closeRequested();
        }
    }

    onTaskDataChanged: {
        if (taskData) {
            editTitle = String(taskData.content || "");
            editDescription = String(taskData.description || "");
            editPriority = Number(taskData.priority || 1);
            editDue = String(taskData.dueString || "");
            newCommentText = "";
            commentsExpanded = false;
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
        root.saveAndClose();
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

        // ── 1. Top Header Toolbar (height: 32) ────────────────────────────────
        Item {
            id: topHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 32

            // Left Section: Project Pill, Priority Chip, Due Date Pill
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Project Pill
                Rectangle {
                    id: projectPill
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    width: Math.min(120, projectRow.implicitWidth + 14)
                    radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                    color: StyleTokens.input
                    border.width: 0
                    clip: true

                    Row {
                        id: projectRow
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 7
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: (root.taskData && root.taskData.projectColor) ? root.taskData.projectColor : "#808080"
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "caption"
                            text: (root.taskData && root.taskData.projectName) ? root.taskData.projectName : "Inbox"
                            colorOverride: StyleTokens.textSecondary
                            overflowMode: "elide"
                            width: Math.min(88, implicitWidth)
                            widgetContext: root.widgetContext
                        }
                    }
                }

                // Priority Chip (Click cycles P4 -> P3 -> P2 -> P1)
                Rectangle {
                    id: prioChip
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    width: prioRow.implicitWidth + 14
                    radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                    readonly property color chipColor: root.priorityColors[root.editPriority] || "#808080"
                    color: chipColor
                    border.width: 0

                    Behavior on color { ColorAnimation { duration: 120 } }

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
                            text: root.priorityLabels[root.editPriority] || "P4"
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

                // Due Date Pill (Click cycles options)
                Rectangle {
                    id: duePill
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    width: dueRow.implicitWidth + 14
                    radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                    readonly property bool hasDue: root.editDue.length > 0 && root.editDue.toLowerCase() !== "no date"
                    color: hasDue ? StyleTokens.accent : StyleTokens.input
                    border.width: 0

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        id: dueRow
                        anchors.centerIn: parent
                        spacing: 4

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰥔"
                            size: 11
                            color: duePill.hasDue ? StyleTokens.textOnAccent : StyleTokens.textTertiary
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            id: dueLabel
                            anchors.verticalCenter: parent.verticalCenter
                            role: "caption"
                            text: {
                                if (!root.editDue || root.editDue.toLowerCase() === "no date")
                                    return "No Date";
                                return root.editDue.charAt(0).toUpperCase() + root.editDue.slice(1);
                            }
                            colorOverride: duePill.hasDue ? StyleTokens.textOnAccent : StyleTokens.textPrimary
                            widgetContext: root.widgetContext
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const options = ["today", "tomorrow", "next week", "no date"];
                            const cur = root.editDue ? root.editDue.toLowerCase() : "no date";
                            const idx = options.indexOf(cur);
                            const next = (idx === -1 || idx >= options.length - 1) ? 0 : (idx + 1);
                            root.editDue = options[next];
                            if (root.taskId.length > 0) {
                                root.rescheduleRequested(root.taskId, options[next]);
                            }
                        }
                    }
                }
            }

            // Right Section: Delete Button & Close (Auto-Save) Button
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰆴"
                    buttonStyle: "danger"
                    widgetContext: root.widgetContext
                    radiusOverride: Math.min(height / 2, Math.max(0, root.cornerRadius))
                    onClicked: {
                        if (root.taskId.length > 0) {
                            root.deleteRequested(root.taskId);
                        }
                    }
                }

                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    icon: "󰅖"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    onClicked: root.saveAndClose()
                    radiusOverride: Math.min(height / 2, Math.max(0, root.cornerRadius))
                }
            }
        }

        // ── 2. Collapsible Comments Footer Sheet (Anchored to Bottom) ─────────
        Item {
            id: commentsFooter
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: summaryBar.height + expandableSheet.height

            Column {
                anchors.fill: parent

                // Summary Bar (28px)
                Item {
                    id: summaryBar
                    width: parent.width
                    height: 28

                    // Clickable Toggle Row (Left)
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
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

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰅂"
                            size: 11
                            color: StyleTokens.textTertiary
                            rotation: root.commentsExpanded ? 90 : 0
                            Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            widgetContext: root.widgetContext
                        }
                    }

                    MouseArea {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width - 32
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.commentsExpanded = !root.commentsExpanded;
                        }
                    }

                    // Quick Add Comment Button (Right)
                    WidgetActionButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        variant: "icon"
                        icon: "󰐕"
                        buttonStyle: "ghost"
                        widgetContext: root.widgetContext
                        onClicked: {
                            root.commentsExpanded = true;
                            commentInput.forceActiveFocus();
                        }
                    }
                }

                // Expandable Sheet
                Item {
                    id: expandableSheet
                    width: parent.width
                    height: root.commentsExpanded ? Math.min(100, Math.max(34, commentsCol.implicitHeight + 4)) : 0
                    clip: true

                    Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    Column {
                        id: commentsCol
                        width: parent.width
                        spacing: 6

                        // ListView of existing comments
                        ListView {
                            id: commentList
                            width: parent.width
                            height: Math.min(60, (root.comments ? root.comments.length * 26 : 0))
                            model: root.comments
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            visible: root.comments && root.comments.length > 0

                            delegate: Rectangle {
                                width: commentList.width
                                height: 24
                                radius: Math.max(0, Math.round(root.cornerRadius * 0.35))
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

                        // Add Comment Input Bar + Post Button
                        Row {
                            width: parent.width
                            height: 26
                            spacing: 6

                            Rectangle {
                                width: parent.width - (postCommentBtn.width + parent.spacing)
                                height: parent.height
                                radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                                color: StyleTokens.input
                                border.width: 0

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    WidgetIconGlyph {
                                        anchors.verticalCenter: parent.verticalCenter
                                        glyph: "󰆈"
                                        size: 12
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
                                        Keys.onEscapePressed: function(event) {
                                            event.accepted = true;
                                            root.saveAndClose();
                                        }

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
                                radiusOverride: Math.min(height / 2, Math.max(0, root.cornerRadius))
                                onClicked: {
                                    if (root.taskId.length > 0 && root.newCommentText.trim().length > 0) {
                                        root.addCommentRequested(root.taskId, root.newCommentText.trim());
                                        root.newCommentText = "";
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── 3. Editorial Document Body (Flickable) ─────────────────────────────
        Flickable {
            id: docFlickable
            anchors.top: topHeader.bottom
            anchors.bottom: commentsFooter.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            contentWidth: width
            contentHeight: docColumn.implicitHeight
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
                        const minY = docFlickable.originY;
                        const maxY = Math.max(minY, docFlickable.originY + docFlickable.contentHeight - docFlickable.height);
                        docFlickable.contentY = Math.max(minY, Math.min(maxY, docFlickable.contentY - dy));
                        event.accepted = true;
                    }
                }
            }

            Column {
                id: docColumn
                width: parent.width
                spacing: 8

                // Title Row: Checkbox Circle + Seamless Inline Title Field
                Row {
                    width: parent.width
                    spacing: 8

                    // Completion Circle
                    Item {
                        id: checkContainer
                        width: 20
                        height: 20
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id: checkCircle
                            anchors.fill: parent
                            radius: 10
                            readonly property color prioColor: root.priorityColors[root.editPriority] || "#808080"
                            color: checkMouseArea.containsMouse ? Qt.rgba(prioColor.r, prioColor.g, prioColor.b, 0.2) : StyleTokens.transparent
                            border.width: 1.8
                            border.color: prioColor

                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }

                            WidgetIconGlyph {
                                anchors.centerIn: parent
                                glyph: "󰄬"
                                size: 11
                                color: checkCircle.prioColor
                                visible: checkMouseArea.containsMouse
                                opacity: 0.8
                                widgetContext: root.widgetContext
                            }
                        }

                        MouseArea {
                            id: checkMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            preventStealing: true
                            onClicked: {
                                if (root.taskId.length > 0) {
                                    root.completeRequested(root.taskId);
                                    TodoistBackend.completeTask(root.taskId);
                                    root.closeRequested();
                                }
                            }
                        }
                    }

                    // Seamless Title Input
                    Item {
                        width: parent.width - (checkContainer.width + parent.spacing)
                        height: Math.max(24, titleInput.implicitHeight)
                        anchors.verticalCenter: parent.verticalCenter

                        TextInput {
                            id: titleInput
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: root.textFontFamily
                            font.pixelSize: Math.round(15 * root.titleFontSize / 20.0)
                            font.bold: true
                            color: StyleTokens.textPrimary
                            text: root.editTitle
                            onTextChanged: root.editTitle = text
                            selectByMouse: true
                            onAccepted: descInput.forceActiveFocus()
                            Keys.onTabPressed: function(event) {
                                event.accepted = true;
                                descInput.forceActiveFocus();
                            }
                            Keys.onEscapePressed: function(event) {
                                event.accepted = true;
                                root.saveAndClose();
                            }

                            WidgetTextView {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Task title..."
                                role: "title"
                                colorOverride: StyleTokens.textTertiary
                                visible: titleInput.text.length === 0
                                widgetContext: root.widgetContext
                            }
                        }
                    }
                }

                // Multiline Description / Notes Editor
                Item {
                    width: parent.width - 28
                    anchors.left: parent.left
                    anchors.leftMargin: 28
                    height: Math.max(22, descInput.contentHeight)

                    TextEdit {
                        id: descInput
                        anchors.fill: parent
                        wrapMode: TextEdit.Wrap
                        font.family: root.textFontFamily
                        font.pixelSize: Math.round(13 * root.bodyFontSize / 16.0)
                        color: StyleTokens.textPrimary
                        text: root.editDescription
                        onTextChanged: root.editDescription = text
                        selectByMouse: true
                        Keys.onEscapePressed: function(event) {
                            event.accepted = true;
                            root.saveAndClose();
                        }

                        WidgetTextView {
                            anchors.fill: parent
                            text: "Add description or notes..."
                            role: "caption"
                            colorOverride: StyleTokens.textTertiary
                            visible: descInput.text.length === 0
                            widgetContext: root.widgetContext
                        }
                    }
                }
            }
        }
    }
}
