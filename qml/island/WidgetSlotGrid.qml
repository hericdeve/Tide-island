import QtQuick
import IslandBackend
import "../widgets"

Item {
    id: root

    readonly property var userConfig: UserConfig

    property var pageData: null
    property int pageIndex: 0
    property int totalPages: 1
    property bool isEditMode: false
    property bool cameraMirrorActive: false
    property var widgetContext: null
    property int hoveredSlotIndex: -1
    property bool isDraggingWidget: false

    property bool isPageActive: false

    function grabKeyboardFocus() {
        for (let i = 0; i < slotsRepeater.count; ++i) {
            const wrapper = slotsRepeater.itemAt(i);
            if (wrapper && wrapper.slotItem && wrapper.slotItem.grabKeyboardFocus) {
                if (wrapper.slotItem.grabKeyboardFocus()) return true;
            }
        }
        return false;
    }

    function findWidgetInstance(wId) {
        if (!slotsRepeater) return null;
        for (let i = 0; i < slotsRepeater.count; ++i) {
            const wrapper = slotsRepeater.itemAt(i);
            if (wrapper && wrapper.slotItem && wrapper.slotItem.widgetId === wId) {
                return wrapper.slotItem.loadedWidget;
            }
        }
        return null;
    }
    signal removeSlotWidgetRequested(int pageIndex, int slotIndex)
    signal addWidgetRequested(int pageIndex, int slotIndex)
    signal spanChangeRequested(int pageIndex, int slotIndex, int newSpan)
    signal setSlotsRequested(int pageIndex, int newSlotCount)
    signal deletePageRequested(int pageIndex)
    signal movePageRequested(int fromIndex, int toIndex)

    readonly property int slotCount: Math.max(1, Math.min(6, (pageData && pageData.slots !== undefined) ? pageData.slots : 1))
    readonly property var items: (pageData && pageData.items) ? pageData.items : []
    readonly property real spacing: 8
    readonly property real staticBaseWidth: {
        const totalW = userConfig ? userConfig.notchOpenWidth : 640;
        const horizPadding = (userConfig && userConfig.notchExpandedPaddingHorizontal !== undefined)
            ? userConfig.notchExpandedPaddingHorizontal * 2 : 16;
        return Math.max(100, totalW - horizPadding);
    }
    readonly property real staticSlotBaseWidth: Math.max(40, (staticBaseWidth - (slotCount - 1) * spacing) / slotCount)
    readonly property real slotBaseWidth: Math.max(40, (gridContainer.width - (slotCount - 1) * spacing) / slotCount)

    property real requestedContentWidth: 0
    property real requestedContentHeight: 0

    function recalculateRequestedSizes() {
        let extraWidth = 0;
        let maxReqH = 0;
        for (let i = 0; i < slotsRepeater.count; ++i) {
            const wrapper = slotsRepeater.itemAt(i);
            if (wrapper && wrapper.slotItem && !wrapper.coveredBySpan) {
                const reqW = Number(wrapper.slotItem.requestedContentWidth) || 0;
                const slotSpan = Math.max(1, Math.min(wrapper.rawSpan, root.slotCount - wrapper.currentSlotIndex));
                const staticSlotW = slotSpan * root.staticSlotBaseWidth + (slotSpan - 1) * root.spacing;
                if (reqW > staticSlotW) {
                    extraWidth += (reqW - staticSlotW);
                }
                const reqH = Number(wrapper.slotItem.requestedContentHeight) || 0;
                if (reqH > maxReqH) {
                    maxReqH = reqH;
                }
            }
        }
        root.requestedContentWidth = extraWidth > 0 ? (root.staticBaseWidth + extraWidth) : 0;
        root.requestedContentHeight = maxReqH > 0 ? maxReqH : 0;
    }

    onSlotCountChanged: recalculateRequestedSizes()
    onPageDataChanged: recalculateRequestedSizes()

    // Main Slot Grid Container
    Item {
        id: gridContainer
        anchors.fill: parent

        // Helper functions to resolve slots
        function itemAtSlot(index) {
            if (!root.items) return null;
            for (let i = 0; i < root.items.length; ++i) {
                if (root.items[i].slotIndex === index)
                    return root.items[i];
            }
            return null;
        }

        function isSlotCoveredBySpan(index) {
            if (!root.items) return false;
            for (let i = 0; i < root.items.length; ++i) {
                const item = root.items[i];
                const start = item.slotIndex;
                const rawSpan = item.slotSpan || 1;
                const span = Math.max(1, Math.min(rawSpan, root.slotCount - start));
                if (index > start && index < start + span)
                    return true;
            }
            return false;
        }

        // Repeater for all slots
        Repeater {
            id: slotsRepeater
            model: root.slotCount

            Item {
                id: slotWrapper
                readonly property int currentSlotIndex: index
                readonly property var placedItem: gridContainer.itemAtSlot(index)
                readonly property bool coveredBySpan: gridContainer.isSlotCoveredBySpan(index)
                readonly property int rawSpan: placedItem ? (placedItem.slotSpan || 1) : 1
                readonly property int span: Math.max(1, Math.min(rawSpan, root.slotCount - currentSlotIndex))
                readonly property var slotItem: slotComponent

                visible: !coveredBySpan
                x: currentSlotIndex * (root.slotBaseWidth + root.spacing)
                width: span * root.slotBaseWidth + (span - 1) * root.spacing
                height: gridContainer.height

                WidgetSlot {
                    id: slotComponent
                    anchors.fill: parent
                    slotIndex: slotWrapper.currentSlotIndex
                    slotSpan: slotWrapper.span
                    maxSlots: root.slotCount
                    staticWidth: slotWrapper.span * root.staticSlotBaseWidth + (slotWrapper.span - 1) * root.spacing
                    widgetId: slotWrapper.placedItem ? slotWrapper.placedItem.widgetId : ""
                    size: "full"
                    isEditMode: root.isEditMode
                    isDropTarget: root.isDraggingWidget && (
                        slotWrapper.currentSlotIndex === root.hoveredSlotIndex ||
                        (slotWrapper.currentSlotIndex <= root.hoveredSlotIndex && slotWrapper.currentSlotIndex + slotWrapper.span > root.hoveredSlotIndex)
                    )
                    widgetContext: root.widgetContext
                    isPageActive: root.isPageActive

                    onAddWidgetRequested: (sIdx) => root.addWidgetRequested(root.pageIndex, sIdx)
                    onRemoveRequested: (sIdx) => root.removeSlotWidgetRequested(root.pageIndex, sIdx)
                    onSpanChangeRequested: (sIdx, nSpan) => root.spanChangeRequested(root.pageIndex, sIdx, nSpan)

                    Connections {
                        target: slotComponent
                        function onRequestedContentWidthChanged() { root.recalculateRequestedSizes(); }
                        function onRequestedContentHeightChanged() { root.recalculateRequestedSizes(); }
                    }

                    Component.onCompleted: root.recalculateRequestedSizes()
                    Component.onDestruction: root.recalculateRequestedSizes()
                }
            }
        }

        // Webcam Mirror overlay covering the rightmost slot
        Item {
            id: cameraMirrorOverlay
            readonly property int rightmostSlotIndex: root.slotCount - 1
            x: rightmostSlotIndex * (root.slotBaseWidth + root.spacing)
            width: root.slotBaseWidth
            height: gridContainer.height
            visible: root.cameraMirrorActive
            z: 80

            Loader {
                anchors.fill: parent
                active: root.cameraMirrorActive
                source: "WebcamMirrorTile.qml"

                onLoaded: {
                    if (item) {
                        item.isRunning = true;
                        if (root.widgetContext) {
                            item.textFontFamily = root.widgetContext.textFontFamily;
                            item.iconFontFamily = root.widgetContext.iconFontFamily;
                        }
                    }
                }
            }
        }
    }
}
