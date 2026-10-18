import QtQuick
import Quickshell
import IslandBackend
import "."

Item {
    id: root

    property string widgetId: ""
    property string size: "full" // "full" | "minimum" | "circle"
    property int slotIndex: 0
    property int slotSpan: 1
    property int maxSlots: 6
    property real staticWidth: 0
    property bool isEditMode: false
    property bool isDropTarget: false
    property var widgetContext: null
    property bool isPageActive: false
    readonly property var loadedWidget: widgetLoader.item

    function grabKeyboardFocus() {
        if (widgetLoader.item && widgetLoader.item.forceActiveFocus) {
            widgetLoader.item.forceActiveFocus();
            return true;
        }
        return false;
    }

    readonly property real baseSlotHeight: {
        const vertPadding = (UserConfig && UserConfig.notchExpandedPaddingVertical !== undefined)
            ? UserConfig.notchExpandedPaddingVertical * 2 : 12;
        return Math.max(120, (UserConfig ? UserConfig.notchOpenHeight : 190) - (24 + vertPadding + 5));
    }
    readonly property real maxAllowedExpansion: {
        const maxPct = (UserConfig && UserConfig.dynamicResizeEnabledFull !== false && UserConfig.dynamicResizeMaxPctFull !== undefined)
            ? UserConfig.dynamicResizeMaxPctFull : 40;
        return Math.round((UserConfig ? UserConfig.notchOpenHeight : 190) * (maxPct / 100.0));
    }
    signal removeRequested(int slotIndex)
    signal addWidgetRequested(int slotIndex)
    signal spanChangeRequested(int slotIndex, int newSpan)

    readonly property string componentSource: widgetId !== "" ? WidgetRegistry.getComponentUrl(widgetId, size) : ""
    readonly property bool hasWidget: widgetId !== "" && componentSource !== ""

    readonly property real requestedContentWidth: (widgetLoader.item && widgetLoader.item.requestedContentWidth !== undefined)
        ? Number(widgetLoader.item.requestedContentWidth) : 0
    readonly property real requestedContentHeight: (widgetLoader.item && widgetLoader.item.requestedContentHeight !== undefined)
        ? Number(widgetLoader.item.requestedContentHeight) : 0

    function updateRequestedSizes() {}

    clip: false

    // 1. Empty slot placeholder (shown in edit mode when slot is unoccupied)
    Rectangle {
        id: emptyPlaceholder
        anchors.fill: parent
        anchors.margins: 4
        radius: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
            ? Math.max(0, UserConfig.notchBottomCornerRadius)
            : 12
        visible: opacity > 0.001
        opacity: (!root.hasWidget && root.isEditMode) ? 1.0 : 0.0
        scale: (!root.hasWidget && root.isEditMode) ? 1.0 : 0.90
        transformOrigin: Item.Center
        color: addMouse.containsMouse ? "#14ffffff" : "#08ffffff"
        border.width: 1
        border.color: addMouse.containsMouse ? "#40ffffff" : "#1affffff"

        Behavior on opacity { NumberAnimation { duration: root.isEditMode ? 240 : 160; easing.type: Easing.OutCubic } }
        Behavior on scale {
            NumberAnimation {
                duration: root.isEditMode ? 280 : 160
                easing.type: root.isEditMode ? Easing.OutBack : Easing.InCubic
                easing.overshoot: 1.15
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰐕"
                font.family: root.widgetContext ? root.widgetContext.iconFontFamily : "Sans Serif"
                font.pixelSize: 22
                color: addMouse.containsMouse ? StyleTokens.textOnHover : StyleTokens.textSecondary
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Add Widget"
                font.family: root.widgetContext ? root.widgetContext.textFontFamily : "Sans Serif"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: addMouse.containsMouse ? StyleTokens.textOnHover : StyleTokens.textSecondary
            }
        }

        MouseArea {
            id: addMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.addWidgetRequested(root.slotIndex)
        }
    }

    // 2. Active widget container with iOS home screen editing wiggle effect
    Item {
        id: jiggleContainer
        anchors.fill: parent
        visible: root.hasWidget
        clip: true

        // Wiggle parameters (subtle, gentle iOS home screen dancing effect)
        readonly property real maxAngle: (root.slotSpan > 1 ? 0.45 : 0.7) * (root.slotIndex % 2 === 0 ? 1.0 : -1.0)
        property real angleAmplitude: 0
        readonly property int rotDuration: 150 + ((root.slotIndex * 37) % 25)
        readonly property int transDuration: 175 + ((root.slotIndex * 43) % 30)

        Binding {
            target: jiggleContainer
            property: "angleAmplitude"
            value: root.isEditMode ? jiggleContainer.maxAngle : 0
        }

        Behavior on angleAmplitude {
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        property real currentRotation: 0
        property real xOffset: 0
        property real yOffset: 0

        transformOrigin: Item.Center
        rotation: currentRotation

        transform: Translate {
            x: jiggleContainer.xOffset
            y: jiggleContainer.yOffset
        }

        // Active widget loader
        Loader {
            id: widgetLoader
            anchors.fill: parent
            active: root.hasWidget
            asynchronous: false
            source: root.componentSource

            onLoaded: {
                if (item) {
                    if (item.widgetContext !== undefined)
                        item.widgetContext = root.widgetContext;
                    if (item.slotSpan !== undefined)
                        item.slotSpan = root.slotSpan;
                    if (item.isEditMode !== undefined)
                        item.isEditMode = root.isEditMode;
                    if (item.baseSlotHeight !== undefined)
                        item.baseSlotHeight = root.baseSlotHeight;
                    if (item.maxAllowedExpansion !== undefined)
                        item.maxAllowedExpansion = root.maxAllowedExpansion;
                }
                    if (item.isPageActive !== undefined)
                        item.isPageActive = root.isPageActive;
            }

            onStatusChanged: {
                if (status === Loader.Ready || status === Loader.Null) {
                    root.updateRequestedSizes();
                }
            }

            Binding {
                target: widgetLoader.item
                property: "widgetContext"
                value: root.widgetContext
                when: widgetLoader.item && widgetLoader.item.widgetContext !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "slotSpan"
                value: root.slotSpan
                when: widgetLoader.item && widgetLoader.item.slotSpan !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "isEditMode"
                value: root.isEditMode
                when: widgetLoader.item && widgetLoader.item.isEditMode !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "staticWidth"
                value: root.staticWidth
                when: widgetLoader.item && widgetLoader.item.staticWidth !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "baseSlotHeight"
                value: root.baseSlotHeight
                when: widgetLoader.item && widgetLoader.item.baseSlotHeight !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "maxAllowedExpansion"
                value: root.maxAllowedExpansion
                when: widgetLoader.item && widgetLoader.item.maxAllowedExpansion !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "isPageActive"
                value: root.isPageActive
                when: widgetLoader.item && widgetLoader.item.isPageActive !== undefined
            }

            Binding {
                target: widgetLoader.item
                property: "focus"
                value: root.isPageActive
                when: widgetLoader.item && widgetLoader.item.focus !== undefined && root.isPageActive
            }
        }

        // 3. Edit mode overlay for occupied slots (borderless with jiggling action buttons & badge)
        Item {
            id: editOverlay
            anchors.fill: parent
            visible: opacity > 0.001
            opacity: (root.hasWidget && root.isEditMode) ? 1.0 : 0.0
            z: 99

            Behavior on opacity {
                NumberAnimation {
                    duration: root.isEditMode ? 220 : 150
                    easing.type: Easing.OutCubic
                }
            }

            // Slot badge at top-left
            Rectangle {
                id: slotBadge
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 4
                width: badgeText.implicitWidth + 10
                height: 18
                radius: 9
                color: "#2c2c2e"
                scale: (root.hasWidget && root.isEditMode) ? 1.0 : 0.75
                transformOrigin: Item.TopLeft

                Behavior on scale {
                    NumberAnimation {
                        duration: root.isEditMode ? 260 : 150
                        easing.type: root.isEditMode ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.25
                    }
                }

                Text {
                    id: badgeText
                    anchors.centerIn: parent
                    text: {
                        const info = WidgetRegistry.getWidget(root.widgetId);
                        return (info ? info.name : root.widgetId) + (root.slotSpan > 1 ? " (" + root.slotSpan + " slots)" : "");
                    }
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: "#e5e5ea"
                }
            }

            // Action buttons row at top-right
            Row {
                id: actionButtonsRow
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 4
                spacing: 4
                scale: (root.hasWidget && root.isEditMode) ? 1.0 : 0.75
                transformOrigin: Item.TopRight

                Behavior on scale {
                    NumberAnimation {
                        duration: root.isEditMode ? 280 : 150
                        easing.type: root.isEditMode ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.3
                    }
                }

                // Span expand button
                Rectangle {
                    width: 18
                    height: 18
                    radius: StyleTokens.radiusButton
                    color: spanExpandMouse.containsMouse ? "#48484a" : "#2c2c2e"
                    visible: root.size === "full" && (root.slotSpan + root.slotIndex < root.maxSlots)

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: "white"
                    }

                    MouseArea {
                        id: spanExpandMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.spanChangeRequested(root.slotIndex, root.slotSpan + 1)
                    }
                }

                // Span shrink button
                Rectangle {
                    width: 18
                    height: 18
                    radius: StyleTokens.radiusButton
                    color: spanShrinkMouse.containsMouse ? "#48484a" : "#2c2c2e"
                    visible: root.size === "full" && root.slotSpan > 1

                    Text {
                        anchors.centerIn: parent
                        text: "-"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: "white"
                    }

                    MouseArea {
                        id: spanShrinkMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.spanChangeRequested(root.slotIndex, root.slotSpan - 1)
                    }
                }

                // Remove button
                Rectangle {
                    width: 18
                    height: 18
                    radius: StyleTokens.radiusButton
                    color: removeMouse.containsMouse ? "#ff453a" : "#2c2c2e"

                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        font.family: root.widgetContext ? root.widgetContext.iconFontFamily : "Sans Serif"
                        font.pixelSize: 10
                        color: "white"
                    }

                    MouseArea {
                        id: removeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.removeRequested(root.slotIndex)
                    }
                }
            }
        }
    }

    // Rotation jiggle animation
    SequentialAnimation {
        id: rotAnim
        running: root.isEditMode && root.hasWidget
        loops: Animation.Infinite

        NumberAnimation {
            target: jiggleContainer
            property: "currentRotation"
            from: -jiggleContainer.angleAmplitude
            to: jiggleContainer.angleAmplitude
            duration: jiggleContainer.rotDuration
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: jiggleContainer
            property: "currentRotation"
            from: jiggleContainer.angleAmplitude
            to: -jiggleContainer.angleAmplitude
            duration: jiggleContainer.rotDuration
            easing.type: Easing.InOutSine
        }
    }

    // Translation jiggle animation (runs with slight frequency offset for organic motion)
    SequentialAnimation {
        id: transAnim
        running: root.isEditMode && root.hasWidget
        loops: Animation.Infinite

        ParallelAnimation {
            NumberAnimation {
                target: jiggleContainer
                property: "xOffset"
                from: -(root.slotIndex % 2 === 0 ? 0.35 : -0.35)
                to: (root.slotIndex % 2 === 0 ? 0.35 : -0.35)
                duration: jiggleContainer.transDuration
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: jiggleContainer
                property: "yOffset"
                from: -0.45
                to: 0.45
                duration: Math.round(jiggleContainer.transDuration * 1.08)
                easing.type: Easing.InOutQuad
            }
        }
        ParallelAnimation {
            NumberAnimation {
                target: jiggleContainer
                property: "xOffset"
                from: (root.slotIndex % 2 === 0 ? 0.35 : -0.35)
                to: -(root.slotIndex % 2 === 0 ? 0.35 : -0.35)
                duration: jiggleContainer.transDuration
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: jiggleContainer
                property: "yOffset"
                from: 0.45
                to: -0.45
                duration: Math.round(jiggleContainer.transDuration * 1.08)
                easing.type: Easing.InOutQuad
            }
        }
    }

    // Smooth reset when exiting edit mode
    ParallelAnimation {
        id: resetAnim
        NumberAnimation {
            target: jiggleContainer
            property: "currentRotation"
            to: 0
            duration: 150
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: jiggleContainer
            property: "xOffset"
            to: 0
            duration: 150
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: jiggleContainer
            property: "yOffset"
            to: 0
            duration: 150
            easing.type: Easing.OutQuad
        }
    }

    onIsEditModeChanged: {
        if (!isEditMode) {
            rotAnim.stop();
            transAnim.stop();
            resetAnim.restart();
        }
    }

    // 4. Drag & Drop target highlight
    Rectangle {
        id: dropTargetHighlight
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        visible: root.isDropTarget
        color: "#14ffffff"
        border.width: 1.5
        border.color: "#66ffffff"
        z: 110

        SequentialAnimation on border.color {
            running: root.isDropTarget
            loops: Animation.Infinite
            ColorAnimation { from: "#59ffffff"; to: "#bfffffff"; duration: 450 }
            ColorAnimation { from: "#bfffffff"; to: "#59ffffff"; duration: 450 }
        }

        Row {
            anchors.centerIn: parent
            spacing: 6

            Text {
                text: "󰐕"
                font.family: root.widgetContext ? root.widgetContext.iconFontFamily : "Sans Serif"
                font.pixelSize: 14
                color: "white"
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: "Drop Here"
                font.family: root.widgetContext ? root.widgetContext.textFontFamily : "Sans Serif"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: "white"
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
