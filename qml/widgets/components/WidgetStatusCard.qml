import QtQuick
import IslandBackend

Rectangle {
    id: root

    property string title: ""
    property string icon: ""
    property string status: ""
    property color statusColor: StyleTokens.success
    property string actionIcon: ""
    property bool clickable: false
    property var widgetContext: null
    default property alias content: contentSlot.data

    readonly property bool hasHeader: title.length > 0 || icon.length > 0 || status.length > 0 || actionIcon.length > 0

    signal clicked()
    signal actionClicked()

    radius: StyleTokens.radiusModule
    color: StyleTokens.module
    border.width: 1
    border.color: StyleTokens.track

    Column {
        anchors.fill: parent
        anchors.margins: 10
        spacing: root.hasHeader ? 8 : 0

        // Header Row (rendered only when title/icon/status/action is set)
        Row {
            id: headerRow
            width: parent.width
            height: 20
            spacing: 6
            visible: root.hasHeader

            WidgetIconGlyph {
                visible: root.icon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                glyph: root.icon
                size: 14
                color: StyleTokens.accent
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - (root.icon.length > 0 ? 20 : 0) - (actionBtn.visible ? 24 : 0) - (statusDot.visible ? 16 : 0))
                text: root.title
                role: "title"
                colorOverride: StyleTokens.textPrimary
                overflowMode: "elide"
                widgetContext: root.widgetContext
            }

            // Status Indicator Dot
            Rectangle {
                id: statusDot
                visible: root.status.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.statusColor
            }

            // Optional Header Action Button
            WidgetActionButton {
                id: actionBtn
                visible: root.actionIcon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                variant: "icon"
                icon: root.actionIcon
                buttonStyle: "ghost"
                widgetContext: root.widgetContext
                onClicked: root.actionClicked()
            }
        }

        // Body Content Slot
        Item {
            id: contentSlot
            width: parent.width
            height: Math.max(0, parent.height - (root.hasHeader ? (headerRow.height + parent.spacing) : 0))
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        preventStealing: true
        onClicked: root.clicked()
    }
}
