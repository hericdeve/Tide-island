import QtQuick
import IslandBackend

Rectangle {
    id: root

    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property string accessoryText: ""
    property bool showChevron: false
    property bool clickable: true
    property bool selected: false
    property var widgetContext: null

    property alias leadingContent: leadingSlot.data
    default property alias bodyContent: customBodySlot.data
    property alias hoverActions: hoverActionsRow.data
    property alias trailingContent: trailingSlot.data

    readonly property bool hasCustomBody: customBodySlot.children.length > 0
    readonly property bool hasCustomLeading: leadingSlot.children.length > 0
    readonly property bool hasHoverActions: hoverActionsRow.children.length > 0
    readonly property bool isHovered: root.clickable && (rowHoverHandler.hovered || mouseArea.containsMouse)
    signal clicked()

    implicitHeight: subtitle.length > 0 ? 42 : 36
    height: implicitHeight
    radius: (widgetContext && widgetContext.cornerRadius !== undefined)
        ? Math.min(height / 2, Math.max(0, widgetContext.cornerRadius))
        : ((typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
            ? Math.min(height / 2, Math.max(0, UserConfig.notchBottomCornerRadius))
            : StyleTokens.radiusButton)
    color: {
        if (selected) return StyleTokens.cardFillActive;
        if (isHovered) return StyleTokens.cardFillHover;
        return StyleTokens.transparent;
    }
    border.width: 0

    Behavior on color { ColorAnimation { duration: 120 } }

    HoverHandler {
        id: rowHoverHandler
        enabled: root.clickable
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: true
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        preventStealing: true
        onClicked: root.clicked()
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8

        // 1. Leading Area: Custom Leading Slot OR Standard Leading Icon
        Item {
            id: leadingSlot
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: root.hasCustomLeading ? childrenRect.width : (leadIcon.visible ? leadIcon.width : 0)
            height: parent.height

            WidgetIconGlyph {
                id: leadIcon
                visible: !root.hasCustomLeading && root.icon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                glyph: root.icon
                size: 14
                color: root.selected ? StyleTokens.accent : StyleTokens.textSecondary
                widgetContext: root.widgetContext
            }
        }

        // 2. Trailing Area: Hover Actions + Trailing Content + Accessory Text + Chevron
        Row {
            id: trailingRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Hover action buttons (fade in on hover)
            Row {
                id: hoverActionsRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                visible: root.hasHoverActions && opacity > 0.001
                opacity: root.isHovered ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }

            // Always visible trailing custom slot
            Item {
                id: trailingSlot
                anchors.verticalCenter: parent.verticalCenter
                width: childrenRect.width
                height: childrenRect.height
            }

            // Accessory text
            WidgetTextView {
                id: accessoryLabel
                visible: root.accessoryText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                role: "caption"
                text: root.accessoryText
                colorOverride: StyleTokens.textSecondary
                widgetContext: root.widgetContext
            }

            // Chevron
            WidgetIconGlyph {
                id: chevronIcon
                visible: root.showChevron
                anchors.verticalCenter: parent.verticalCenter
                glyph: "󰅂"
                size: 12
                color: StyleTokens.textTertiary
                widgetContext: root.widgetContext
            }
        }

        // 3. Middle Area: Custom Body Slot OR Standard (Title + Subtitle)
        Item {
            id: middleContainer
            anchors.left: leadingSlot.right
            anchors.leftMargin: (leadingSlot.width > 0) ? 8 : 0
            anchors.right: trailingRow.left
            anchors.rightMargin: (trailingRow.width > 0) ? 6 : 0
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            clip: true

            Item {
                id: customBodySlot
                anchors.fill: parent
                visible: root.hasCustomBody
            }

            Column {
                id: standardBody
                visible: !root.hasCustomBody
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 2

                WidgetTextView {
                    width: parent.width
                    text: root.title
                    role: "body"
                    colorOverride: root.selected ? StyleTokens.textPrimaryBright : StyleTokens.textPrimary
                    overflowMode: "elide"
                    widgetContext: root.widgetContext
                }

                WidgetTextView {
                    visible: root.subtitle.length > 0
                    width: parent.width
                    text: root.subtitle
                    role: "caption"
                    colorOverride: StyleTokens.textTertiary
                    overflowMode: "elide"
                    widgetContext: root.widgetContext
                }
            }
        }
    }
}
