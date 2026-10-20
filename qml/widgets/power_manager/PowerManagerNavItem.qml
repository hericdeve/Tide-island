import QtQuick
import IslandBackend
import ".."
import "../components"

Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool selected: false
    property color attentionColor: StyleTokens.transparent
    property bool compact: false
    property var widgetContext: null

    signal clicked()

    implicitWidth: compact ? 36 : 100
    implicitHeight: compact ? 28 : 34

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: StyleTokens.radiusButton
        color: root.selected
            ? StyleTokens.cardFillActive
            : (mouseArea.containsMouse ? StyleTokens.cardFillHover : StyleTokens.transparent)
        border.color: root.selected ? StyleTokens.track : StyleTokens.transparent
        border.width: root.selected ? 1 : 0

        // Subtle accent rail on left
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
        anchors.centerIn: parent
        anchors.left: root.compact ? undefined : parent.left
        anchors.leftMargin: root.compact ? 0 : 8
        spacing: 6

        WidgetIconGlyph {
            id: navIcon
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.icon
            size: root.compact ? 13 : 14
            color: root.selected ? StyleTokens.textPrimary : StyleTokens.textSecondary
            widgetContext: root.widgetContext
        }

        WidgetTextView {
            id: navLabel
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.compact && root.label.length > 0
            text: root.label
            role: "caption"
            colorOverride: root.selected ? StyleTokens.textPrimary : StyleTokens.textSecondary
            widgetContext: root.widgetContext
        }

        // Status / attention dot
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            radius: 3
            color: root.attentionColor
            visible: root.attentionColor !== StyleTokens.transparent
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.clicked();
        }
    }
}
