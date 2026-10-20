import QtQuick
import IslandBackend
import ".."
import "../components"

Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string badge: ""
    property bool selected: false
    property bool pending: false
    property bool enabled: true
    property var widgetContext: null

    signal clicked()

    implicitWidth: 200
    implicitHeight: subtitle.length > 0 ? 44 : 34

    opacity: enabled ? 1.0 : 0.45

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: StyleTokens.radiusButton
        color: root.selected
            ? StyleTokens.cardFillActive
            : (mouseArea.containsMouse && root.enabled ? StyleTokens.cardFillHover : StyleTokens.module)
        border.color: root.selected ? StyleTokens.accent : StyleTokens.track
        border.width: root.selected ? 1.5 : 1

        // 2px selection rail
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 2
            radius: 1
            color: StyleTokens.accent
            visible: root.selected
        }
    }

    Row {
        id: contentRow
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: contentRow.width - rightItems.width - contentRow.spacing
            spacing: 2

            WidgetTextView {
                text: root.title
                role: "caption"
                colorOverride: root.selected ? StyleTokens.textPrimary : StyleTokens.textSecondary
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                visible: root.subtitle.length > 0
                text: root.subtitle
                role: "caption"
                colorOverride: StyleTokens.textTertiary
                overflowMode: "elide"
                widgetContext: root.widgetContext
            }
        }

        Row {
            id: rightItems
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Badge
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.badge.length > 0
                height: 16
                width: badgeText.implicitWidth + 8
                radius: 4
                color: StyleTokens.cardFillActive
                border.color: StyleTokens.track
                border.width: 1

                WidgetTextView {
                    id: badgeText
                    anchors.centerIn: parent
                    text: root.badge
                    role: "caption"
                    colorOverride: StyleTokens.textTertiary
                    widgetContext: root.widgetContext
                }
            }

            // Inline spinner for pending state
            WidgetIconGlyph {
                id: spinner
                anchors.verticalCenter: parent.verticalCenter
                visible: root.pending
                glyph: "󰑮"
                size: 13
                color: StyleTokens.accent
                animation: "spin"
                widgetContext: root.widgetContext
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.enabled) {
                root.clicked();
            }
        }
    }
}
