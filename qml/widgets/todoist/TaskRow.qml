import QtQuick
import IslandBackend
import "../components"

WidgetListRow {
    id: root

    property var taskData: null
    property var widgetContext: null

    signal taskClicked(string taskId)
    signal completeClicked(string taskId)
    signal rescheduleClicked(string taskId)
    signal deleteClicked(string taskId)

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
    readonly property real cornerRadius: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
        ? UserConfig.notchBottomCornerRadius
        : (widgetContext && widgetContext.cornerRadius !== undefined ? widgetContext.cornerRadius : 14)

    implicitHeight: 38
    height: implicitHeight
    radius: Math.min(height / 2, Math.max(0, Math.round(root.cornerRadius * 0.5)))
    clickable: true
    onClicked: {
        if (root.taskId.length > 0) {
            root.taskClicked(root.taskId);
        }
    }

    // ── 1. Leading Interactive Priority Checkbox ─────────────────────────────
    leadingContent: Item {
        id: checkContainer
        width: 24
        height: 24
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
            preventStealing: true
            onClicked: {
                if (root.taskId.length > 0) {
                    root.completeClicked(root.taskId);
                }
            }
        }
    }

    // ── 2. Quick Hover Actions (fades in on row hover) ────────────────────────
    hoverActions: [
        WidgetActionButton {
            variant: "icon"
            icon: "󰃭"
            buttonStyle: "ghost"
            widgetContext: root.widgetContext
            onClicked: root.rescheduleClicked(root.taskId)
        },
        WidgetActionButton {
            variant: "icon"
            icon: "󰆴"
            buttonStyle: "ghost"
            widgetContext: root.widgetContext
            onClicked: root.deleteClicked(root.taskId)
        },
        WidgetActionButton {
            variant: "icon"
            icon: "󰅂"
            buttonStyle: "ghost"
            widgetContext: root.widgetContext
            onClicked: root.taskClicked(root.taskId)
        }
    ]

    // ── 3. Middle Body Content (Task Text & Metadata) ────────────────────────
    Column {
        id: contentColumn
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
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
