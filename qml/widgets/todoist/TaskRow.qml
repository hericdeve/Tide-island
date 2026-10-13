import QtQuick
import IslandBackend
import "../components"

Rectangle {
    id: root

    property var taskData: null
    property var widgetContext: null
    property bool isHovered: rowMouseArea.containsMouse

    signal taskClicked(string taskId)
    signal completeClicked(string taskId)
    signal rescheduleClicked(string taskId)
    signal deleteClicked(string taskId)

    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property string taskId: taskData ? String(taskData.id || "") : ""
    readonly property string taskContent: taskData ? String(taskData.content || "") : ""
    readonly property string taskDescription: taskData ? String(taskData.description || "") : ""
    readonly property int taskPriority: taskData ? Number(taskData.priority || 1) : 1
    readonly property string priorityColor: taskData ? String(taskData.priorityColor || "#808080") : "#808080"
    readonly property string dueString: taskData ? String(taskData.dueString || "") : ""
    readonly property bool isOverdue: taskData ? Boolean(taskData.isOverdue) : false
    readonly property string projectName: taskData ? String(taskData.projectName || "") : ""
    readonly property string projectColor: taskData ? String(taskData.projectColor || "#808080") : "#808080"
    readonly property var taskLabels: (taskData && taskData.labels) ? taskData.labels : []
    readonly property bool isCompleted: taskData ? Boolean(taskData.completed) : false
    implicitHeight: 38
    height: implicitHeight
    radius: 6
    color: isHovered ? StyleTokens.cardFillHover : StyleTokens.transparent
    border.width: isHovered ? 1.0 : 0.0
    border.color: StyleTokens.inputBorder
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.width { NumberAnimation { duration: 120 } }

    MouseArea {
        id: rowMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.taskId.length > 0) {
                root.taskClicked(root.taskId);
            }
        }
    }

    Item {
        id: rowContainer
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8

        // ── Interactive Priority Checkbox ─────────────────────────────────────
        Item {
            id: checkContainer
            width: 24
            height: 24
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                id: checkCircle
                anchors.centerIn: parent
                width: 20
                height: 20
                radius: 10
                color: checkMouseArea.containsMouse ? Qt.rgba(checkColor.r, checkColor.g, checkColor.b, 0.2) : (root.isCompleted ? checkColor : StyleTokens.transparent)
                border.width: 1.8
                border.color: checkColor

                readonly property color checkColor: root.priorityColor !== "" ? root.priorityColor : StyleTokens.track

                Behavior on color { ColorAnimation { duration: 120 } }

                WidgetIconGlyph {
                    anchors.centerIn: parent
                    glyph: "󰄬"
                    size: 11
                    color: StyleTokens.textOnAccent
                    visible: root.isCompleted || checkMouseArea.containsMouse
                    opacity: root.isCompleted ? 1.0 : 0.6
                    widgetContext: root.widgetContext
                }
            }

            MouseArea {
                id: checkMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.taskId.length > 0) {
                        root.completeClicked(root.taskId);
                    }
                }
            }
        }

        // ── Quick Hover Actions Row ───────────────────────────────────────────
        Row {
            id: actionsRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            opacity: (root.isHovered || detailBtn.isHovered || delBtn.isHovered || reschedBtn.isHovered) ? 1.0 : 0.0
            visible: opacity > 0.0

            Behavior on opacity { NumberAnimation { duration: 140 } }

            WidgetActionButton {
                id: reschedBtn
                variant: "icon"
                icon: "󰃭"
                buttonStyle: "ghost"
                widgetContext: root.widgetContext
                onClicked: root.rescheduleClicked(root.taskId)
            }

            WidgetActionButton {
                id: delBtn
                variant: "icon"
                icon: "󰆴"
                buttonStyle: "ghost"
                widgetContext: root.widgetContext
                onClicked: root.deleteClicked(root.taskId)
            }

            WidgetActionButton {
                id: detailBtn
                variant: "icon"
                icon: "󰅂"
                buttonStyle: "ghost"
                widgetContext: root.widgetContext
                onClicked: root.taskClicked(root.taskId)
            }
        }

        // ── Task Text & Metadata Column ───────────────────────────────────────
        Column {
            id: contentColumn
            anchors.left: checkContainer.right
            anchors.leftMargin: 10
            anchors.right: actionsRow.visible ? actionsRow.left : parent.right
            anchors.rightMargin: actionsRow.visible ? 6 : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            clip: true

            // Task Content
            WidgetTextView {
                width: parent.width
                role: "body"
                text: root.taskContent
                overflowMode: "elide"
                maximumLineCount: 1
                colorOverride: root.isCompleted ? StyleTokens.textTertiary : StyleTokens.textPrimary
                widgetContext: root.widgetContext
            }

            // Metadata Row (Due date, Project, Labels)
            Row {
                width: parent.width
                spacing: 8
                clip: true

                // Due Date Badge
                Row {
                    spacing: 3
                    visible: root.dueString.length > 0

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: root.isOverdue ? "󰀦" : "󰥔"
                        size: 10
                        color: root.isOverdue ? StyleTokens.danger : (root.dueString.toLowerCase().indexOf("today") !== -1 ? StyleTokens.accent : StyleTokens.textTertiary)
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        text: root.dueString
                        colorOverride: root.isOverdue ? StyleTokens.danger : (root.dueString.toLowerCase().indexOf("today") !== -1 ? StyleTokens.accent : StyleTokens.textTertiary)
                        widgetContext: root.widgetContext
                    }
                }

                // Project Chip
                Row {
                    spacing: 4
                    visible: root.projectName.length > 0 && root.projectName !== "Inbox"

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: root.projectColor
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        text: root.projectName
                        colorOverride: StyleTokens.textSecondary
                        overflowMode: "elide"
                        widgetContext: root.widgetContext
                    }
                }

                // First Label Tag (if any)
                Row {
                    spacing: 3
                    visible: root.taskLabels && root.taskLabels.length > 0

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰓹"
                        size: 9
                        color: StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        text: (root.taskLabels && root.taskLabels.length > 0) ? String(root.taskLabels[0]) : ""
                        colorOverride: StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }
                }
            }
        }
    }
}
