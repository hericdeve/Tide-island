import QtQuick
import IslandBackend

Item {
    id: root

    property var pages: []
    property int initialPage: 0
    property int currentPage: initialPage
    property real pageProgress: initialPage
    property bool isEditMode: false
    property bool cameraMirrorActive: false
    property var widgetContext: null
    property int hoveredSlotIndex: -1
    property bool isDraggingWidget: false

    function updateExternalDropPoint(point) {
        if (!fileShelfItem) return;
        if (!point) {
            fileShelfItem.updateExternalDropPoint(null);
            return;
        }
        const shelfPoint = fileShelfItem.mapFromItem(root, point.x, point.y);
        fileShelfItem.updateExternalDropPoint(shelfPoint);
    }

    function isPointInLocalSend(point) {
        if (!fileShelfItem || !point) return false;
        const shelfPoint = fileShelfItem.mapFromItem(root, point.x, point.y);
        return fileShelfItem.isPointInLocalSend ? fileShelfItem.isPointInLocalSend(shelfPoint) : false;
    }

    function selectByUrls(urls) {
        return fileShelfItem && fileShelfItem.selectByUrls ? fileShelfItem.selectByUrls(urls) : false;
    }

    // Shelf integration properties
    property bool showCondition: false
    property string iconFontFamily: ""
    property string textFontFamily: ""
    property int batteryCapacity: -1
    property bool isCharging: false

    signal pageChanged(int newPage)
    signal closeRequested()
    signal cameraToggleRequested()
    signal editModeToggleRequested()
    signal removeSlotWidgetRequested(int pageIndex, int slotIndex)
    signal addWidgetRequested(int pageIndex, int slotIndex)
    signal spanChangeRequested(int pageIndex, int slotIndex, int newSpan)
    signal setSlotsRequested(int pageIndex, int newSlotCount)
    signal deletePageRequested(int pageIndex)
    signal movePageRequested(int fromIndex, int toIndex)

    readonly property int widgetPageCount: pages ? Math.max(1, pages.length) : 1
    // Page 0 is the File Shelf, Pages 1..widgetPageCount are widget pages
    readonly property int pageCount: 1 + widgetPageCount
    readonly property real clampedPageProgress: Math.max(0, Math.min(pageCount - 1, pageProgress))
    readonly property real pageSlideDistance: pagesContainer ? pagesContainer.fixedPageWidth : Math.max(1, width)

    readonly property bool isReorderingShelf: fileShelfItem && fileShelfItem.reorderActive
    readonly property int shelfExtraHeight: fileShelfItem ? fileShelfItem.extraHeight : 0

    readonly property bool showEditHeader: root.isEditMode && root.currentPage > 0 && root.pages && root.pages.length > 0
    readonly property int activePageIndex: root.currentPage - 1
    readonly property var activePageData: (root.pages && activePageIndex >= 0 && activePageIndex < root.pages.length) ? root.pages[activePageIndex] : null

    property real requestedContentWidth: 0
    property real requestedContentHeight: 0

    function grabKeyboardFocus() {
        if (currentPage === 0 && fileShelfItem) {
            fileShelfItem.grabKeyboardFocus();
        }
    }

    function updateActivePageRequestedSizes() {
        if (root.currentPage === 0) {
            root.requestedContentWidth = 0;
            root.requestedContentHeight = 0;
            return;
        }
        const curWrapper = pagesRepeater.itemAt(root.currentPage - 1);
        if (curWrapper && curWrapper.gridItem && curWrapper.gridItem.recalculateRequestedSizes) {
            curWrapper.gridItem.recalculateRequestedSizes();
        }
        root.requestedContentWidth = (curWrapper && curWrapper.gridItem)
            ? Number(curWrapper.gridItem.requestedContentWidth) : 0;
        const gridReqH = (curWrapper && curWrapper.gridItem)
            ? Number(curWrapper.gridItem.requestedContentHeight) : 0;
        root.requestedContentHeight = gridReqH > 0
            ? (gridReqH + (root.showEditHeader ? staticEditHeader.height + 4 : 0))
            : 0;
    }

    readonly property int settleDuration: 240
    property bool isSettling: false

    function settlePage(target, releaseVelocity) {
        const clampedTarget = Math.max(0, Math.min(pageCount - 1, target));
        if (settleAnimation.running) {
            settleAnimation.stop();
        }

        isSettling = true;
        root.currentPage = clampedTarget;

        settleAnimation.from = root.pageProgress;
        settleAnimation.to = clampedTarget;
        settleAnimation.start();
    }

    function setPageDirect(target) {
        if (settleAnimation.running) {
            settleAnimation.stop();
        }
        isSettling = false;
        const clamped = Math.max(0, Math.min(pageCount - 1, target));
        const changed = (currentPage !== clamped);
        currentPage = clamped;
        pageProgress = clamped;
        if (!changed) {
            root.updateActivePageRequestedSizes();
        }
    }

    NumberAnimation {
        id: settleAnimation
        target: root
        property: "pageProgress"
        duration: root.settleDuration
        easing.type: Easing.OutCubic

        onFinished: {
            root.isSettling = false;
            root.pageProgress = to;
            root.currentPage = Math.round(to);
            root.updateActivePageRequestedSizes();
        }
    }

    onPagesChanged: {
        if (!isSettling && !settleAnimation.running) {
            const clamped = Math.max(0, Math.min(pageCount - 1, currentPage));
            if (currentPage !== clamped) {
                currentPage = clamped;
                pageProgress = clamped;
            }
        }
        root.updateActivePageRequestedSizes();
    }

    onCurrentPageChanged: {
        if (!isSettling && !settleAnimation.running) {
            pageProgress = currentPage;
        }
        root.pageChanged(currentPage);
        root.updateActivePageRequestedSizes();
    }

    onInitialPageChanged: {
        if (!isSettling && !settleAnimation.running) {
            const clamped = Math.max(0, Math.min(pageCount - 1, initialPage));
            if (currentPage !== clamped) {
                currentPage = clamped;
                pageProgress = clamped;
            }
        }
    }

    Component.onCompleted: {
        pageProgress = initialPage;
        currentPage = initialPage;
        root.updateActivePageRequestedSizes();
    }

    clip: true

    // Real-time gesture drag tracking proxy
    Item {
        id: pageDragProxy
        x: 0
        property real startProgress: 0
        property double pressTime: 0

        onXChanged: {
            if (pageSwipeMouseArea.drag.active) {
                const deltaPages = -pageDragProxy.x / root.pageSlideDistance;
                root.pageProgress = Math.max(0, Math.min(root.pageCount - 1, startProgress + deltaPages));
            }
        }
    }



    // Direct multi-touch swipe support (when 2 fingers are detected on touch input)
    MultiPointTouchArea {
        id: twoFingerTouchStrip
        anchors.fill: parent
        enabled: !root.isDraggingWidget && !root.isReorderingShelf
        mouseEnabled: false
        minimumTouchPoints: 2
        maximumTouchPoints: 2

        property real startTouchX: 0
        property real startPageProgress: 0
        property double touchStartTime: 0

        onPressed: (touchPoints) => {
            settleAnimation.stop();
            startTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            startPageProgress = root.pageProgress;
            touchStartTime = Date.now();
        }

        onUpdated: (touchPoints) => {
            const currentTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            const deltaPages = -(currentTouchX - startTouchX) / root.pageSlideDistance;
            root.pageProgress = Math.max(0, Math.min(root.pageCount - 1, startPageProgress + deltaPages));
        }

        onReleased: (touchPoints) => {
            const currentTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            const deltaX = currentTouchX - startTouchX;
            const elapsedMs = Math.max(16, Date.now() - touchStartTime);
            const velocityX = deltaX / elapsedMs;
            const swipeDist = 18;
            const swipeVel = 0.12;

            let target = Math.round(root.pageProgress);
            if (velocityX > swipeVel || deltaX > swipeDist) {
                target = Math.floor(startPageProgress) - 1;
            } else if (velocityX < -swipeVel || deltaX < -swipeDist) {
                target = Math.floor(startPageProgress) + 1;
            }
            root.settlePage(Math.max(0, Math.min(root.pageCount - 1, target)));
        }
    }

    // 1:1 macOS-grade Two-Finger Trackpad Gesture Handler
    property bool trackpadActive: false
    property real trackpadStartPageProgress: 0
    property double trackpadLastTime: 0
    property real trackpadVelocityX: 0
    property real trackpadCumulativeDeltaX: 0

    Timer {
        id: trackpadInactivityTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (root.trackpadActive) {
                root.finishTrackpadGesture();
            }
        }
    }

    function finishTrackpadGesture() {
        if (!trackpadActive) return;
        trackpadActive = false;
        trackpadInactivityTimer.stop();

        const swipeDist = 18;
        const swipeVel = 0.12;

        let target = Math.round(root.pageProgress);
        if (trackpadVelocityX > swipeVel || trackpadCumulativeDeltaX > swipeDist) {
            target = Math.floor(trackpadStartPageProgress) - 1;
        } else if (trackpadVelocityX < -swipeVel || trackpadCumulativeDeltaX < -swipeDist) {
            target = Math.floor(trackpadStartPageProgress) + 1;
        }

        root.settlePage(Math.max(0, Math.min(root.pageCount - 1, target)));
    }

    function handleTrackpadWheel(event) {
        if (root.pageCount <= 1 || root.isDraggingWidget || root.isReorderingShelf) return;

        const px = (event.pixelDelta && event.pixelDelta.x !== undefined) ? event.pixelDelta.x : 0;
        const py = (event.pixelDelta && event.pixelDelta.y !== undefined) ? event.pixelDelta.y : 0;
        const ax = (event.angleDelta && event.angleDelta.x !== undefined) ? (event.angleDelta.x / 8) : 0;
        const ay = (event.angleDelta && event.angleDelta.y !== undefined) ? (event.angleDelta.y / 8) : 0;

        const hasPixelDelta = (Math.abs(px) > 0.001 || Math.abs(py) > 0.001);
        const isDiscreteWheel = !hasPixelDelta && event.phase === Qt.NoScrollPhase && (Math.abs(ax) >= 10 || Math.abs(ay) >= 10);

        // Discrete notched mouse wheel: step cleanly 1 page per notch
        if (isDiscreteWheel) {
            const wheelDelta = Math.abs(ax) > Math.abs(ay) ? ax : -ay;
            if (wheelDelta < -5) {
                root.settlePage(root.currentPage + 1);
                event.accepted = true;
            } else if (wheelDelta > 5) {
                root.settlePage(root.currentPage - 1);
                event.accepted = true;
            }
            return;
        }

        const dx = Math.abs(px) > 0.001 ? px : ax;
        const dy = Math.abs(py) > 0.001 ? py : ay;

        if (event.phase === Qt.ScrollBegin) {
            settleAnimation.stop();
            trackpadActive = true;
            trackpadStartPageProgress = root.pageProgress;
            trackpadVelocityX = 0;
            trackpadCumulativeDeltaX = 0;
            trackpadLastTime = Date.now();
            trackpadInactivityTimer.restart();
            event.accepted = true;
            return;
        }

        if (event.phase === Qt.ScrollMomentum || event.phase === Qt.ScrollEnd) {
            if (trackpadActive) {
                finishTrackpadGesture();
            }
            event.accepted = true;
            return;
        }

        // Avoid capturing dominant vertical scrolling intended for child items (lists, notes)
        if (!trackpadActive && Math.abs(dy) > Math.abs(dx) * 1.25) {
            return;
        }

        if (Math.abs(dx) < 0.2) return;

        if (!trackpadActive) {
            settleAnimation.stop();
            trackpadActive = true;
            trackpadStartPageProgress = root.pageProgress;
            trackpadVelocityX = 0;
            trackpadCumulativeDeltaX = 0;
            trackpadLastTime = Date.now();
        }
        trackpadInactivityTimer.restart();
        trackpadCumulativeDeltaX += dx;

        const now = Date.now();
        const dt = Math.max(8, now - trackpadLastTime);
        const instantV = dx / dt;
        trackpadVelocityX = (trackpadVelocityX * 0.4) + (instantV * 0.6);
        trackpadLastTime = now;

        const deltaPages = -dx / root.pageSlideDistance;
        let newProgress = root.pageProgress + deltaPages;
        root.pageProgress = Math.max(0, Math.min(root.pageCount - 1, newProgress));
        event.accepted = true;
    }

    WheelHandler {
        id: stripWheelHandler
        target: null
        orientation: Qt.Horizontal | Qt.Vertical
        acceptedDevices: PointerDevice.AllDevices
        onWheel: (event) => root.handleTrackpadWheel(event)
    }

    // Static Edit Controls Header (pinned at top, stays completely static while pages slide)
    Item {
        id: staticEditHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.showEditHeader ? 24 : 0
        opacity: root.showEditHeader ? 1.0 : 0.0
        clip: true
        visible: height > 0 || opacity > 0.001
        z: 10

        Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        // Left: Move Left and Move Right (compact icons only)
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Move Left Button
            Rectangle {
                visible: root.widgetPageCount > 1
                enabled: root.activePageIndex > 0
                opacity: enabled ? 1.0 : 0.35
                height: 22
                width: 22
                radius: 11
                color: moveLeftMouse.pressed ? "#38ffffff" : (moveLeftMouse.containsMouse ? "#24ffffff" : "#12ffffff")
                border.width: 1
                border.color: moveLeftMouse.containsMouse ? "#33ffffff" : "#1affffff"

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰁍"
                    font.family: root.widgetContext ? root.widgetContext.iconFontFamily : root.iconFontFamily
                    font.pixelSize: 11
                    color: moveLeftMouse.containsMouse ? StyleTokens.textOnHover : StyleTokens.textSecondary
                }

                MouseArea {
                    id: moveLeftMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.activePageIndex > 0) {
                            root.movePageRequested(root.activePageIndex, root.activePageIndex - 1);
                        }
                    }
                }
            }

            // Move Right Button
            Rectangle {
                visible: root.widgetPageCount > 1
                enabled: root.activePageIndex < root.widgetPageCount - 1
                opacity: enabled ? 1.0 : 0.35
                height: 22
                width: 22
                radius: 11
                color: moveRightMouse.pressed ? "#38ffffff" : (moveRightMouse.containsMouse ? "#24ffffff" : "#12ffffff")
                border.width: 1
                border.color: moveRightMouse.containsMouse ? "#33ffffff" : "#1affffff"

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰁔"
                    font.family: root.widgetContext ? root.widgetContext.iconFontFamily : root.iconFontFamily
                    font.pixelSize: 11
                    color: moveRightMouse.containsMouse ? StyleTokens.textOnHover : StyleTokens.textSecondary
                }

                MouseArea {
                    id: moveRightMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.activePageIndex < root.widgetPageCount - 1) {
                            root.movePageRequested(root.activePageIndex, root.activePageIndex + 1);
                        }
                    }
                }
            }
        }

        // Right: Delete Page (compact icon only)
        Rectangle {
            visible: root.activePageData && !root.activePageData.isHome && root.widgetPageCount > 1
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: 22
            radius: 11
            color: delMouse.pressed ? StyleTokens.danger : (delMouse.containsMouse ? Qt.rgba(StyleTokens.danger.r, StyleTokens.danger.g, StyleTokens.danger.b, 0.16) : "#12ffffff")
            border.width: 1
            border.color: delMouse.containsMouse ? StyleTokens.danger : "#1affffff"

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Text {
                anchors.centerIn: parent
                text: "󰅖"
                font.family: root.widgetContext ? root.widgetContext.iconFontFamily : root.iconFontFamily
                font.pixelSize: 10
                color: delMouse.pressed ? StyleTokens.textOnError : (delMouse.containsMouse ? StyleTokens.danger : StyleTokens.textSecondary)
            }

            MouseArea {
                id: delMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.deletePageRequested(root.activePageIndex)
            }
        }
    }

    // Sliding Pages Viewport Container
    MouseArea {
        id: pageSwipeMouseArea
        anchors.top: staticEditHeader.bottom
        anchors.topMargin: root.showEditHeader ? 4 : 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        enabled: root.pageCount > 1 && !root.isDraggingWidget && !root.isReorderingShelf
        drag.target: pageDragProxy
        drag.axis: Drag.XAxis
        drag.filterChildren: true

        Behavior on anchors.topMargin {
            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }

        onPressed: (mouse) => {
            settleAnimation.stop();
            pageDragProxy.x = 0;
            pageDragProxy.startProgress = root.pageProgress;
            pageDragProxy.pressTime = Date.now();
        }

        onReleased: (mouse) => {
            if (drag.active || Math.abs(pageDragProxy.x) > 6) {
                const dx = pageDragProxy.x;
                const elapsedMs = Math.max(16, Date.now() - pageDragProxy.pressTime);
                const velocityX = dx / elapsedMs;
                const swipeDist = 18;
                const swipeVel = 0.12;

                let target = Math.round(root.pageProgress);
                if (velocityX > swipeVel || dx > swipeDist) {
                    target = Math.floor(pageDragProxy.startProgress) - 1;
                } else if (velocityX < -swipeVel || dx < -swipeDist) {
                    target = Math.floor(pageDragProxy.startProgress) + 1;
                }
                root.settlePage(Math.max(0, Math.min(root.pageCount - 1, target)));
            }
            pageDragProxy.x = 0;
        }

        Item {
            id: pagesContainer
            anchors.fill: parent

        // Stabilized Fixed Page Slot Sizing:
        // Keep page container fixed to open notch bounds during horizontal switch
        // so content never warps, stretches, or reflows while sliding.
        readonly property real fixedPageWidth: {
            const openW = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchOpenWidth > 0)
                ? UserConfig.notchOpenWidth : 640;
            const horizPad = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchExpandedPaddingHorizontal !== undefined)
                ? UserConfig.notchExpandedPaddingHorizontal * 2 : 16;
            return Math.max(100, openW - horizPad);
        }
        readonly property real fixedPageHeight: {
            const openH = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchOpenHeight > 0)
                ? UserConfig.notchOpenHeight : 190;
            const vertPad = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchExpandedPaddingVertical !== undefined)
                ? UserConfig.notchExpandedPaddingVertical * 2 : 12;
            const statH = 24;
            const sp = 5;
            return Math.max(60, openH - statH - sp - vertPad);
        }

        Item {
            id: pagesTrack
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: root.pageCount * root.pageSlideDistance
            transform: Translate {
                x: -root.pageProgress * root.pageSlideDistance
            }

            // Page 0: File Shelf Panel
            Item {
                id: shelfWrapper
                readonly property int pIdx: 0

                width: pagesContainer.fixedPageWidth
                height: pagesContainer.fixedPageHeight
                x: 0
                opacity: 1.0
                visible: Math.abs(0 - root.pageProgress) < 1.05
                enabled: (root.currentPage === 0) || (Math.abs(0 - root.pageProgress) < 0.45)

                FileShelfLayer {
                    id: fileShelfItem
                    anchors.fill: parent
                    showStatusBar: false
                    iconFontFamily: root.iconFontFamily
                    textFontFamily: root.textFontFamily
                    showCondition: root.showCondition
                    dropPreviewOnly: false
                    batteryCapacity: root.batteryCapacity
                    isCharging: root.isCharging
                    cameraMirrorActive: root.cameraMirrorActive
                    isEditMode: root.isEditMode
                    currentPage: root.currentPage

                    onCloseRequested: root.closeRequested()
                    onPageSelected: (idx) => root.settlePage(idx)
                    onCameraToggleRequested: root.cameraToggleRequested()
                    onEditModeToggleRequested: root.editModeToggleRequested()
                }
            }

            // Pages 1+: Multi-Page Slot Grid Viewport
            Repeater {
                id: pagesRepeater
                model: root.widgetPageCount

                Item {
                    id: pageWrapper
                    readonly property int widgetIndex: index
                    readonly property int pIdx: index + 1
                    readonly property var gridItem: slotGrid

                    width: pagesContainer.fixedPageWidth
                    height: pagesContainer.fixedPageHeight
                    x: pIdx * root.pageSlideDistance
                    opacity: 1.0
                    visible: Math.abs(pIdx - root.pageProgress) < 1.05
                    enabled: (pIdx === root.currentPage) || (Math.abs(pIdx - root.pageProgress) < 0.45)

                    WidgetSlotGrid {
                        id: slotGrid
                    anchors.fill: parent
                    pageIndex: pageWrapper.widgetIndex
                    totalPages: root.widgetPageCount
                    pageData: (root.pages && root.pages[pageWrapper.widgetIndex]) ? root.pages[pageWrapper.widgetIndex] : null
                    isEditMode: root.isEditMode
                    cameraMirrorActive: root.cameraMirrorActive && (pageWrapper.pIdx === root.currentPage)
                    widgetContext: root.widgetContext
                    hoveredSlotIndex: root.hoveredSlotIndex
                    isDraggingWidget: root.isDraggingWidget && (pageWrapper.pIdx === root.currentPage)

                    onAddWidgetRequested: (pI, sI) => root.addWidgetRequested(pI, sI)
                    onRemoveSlotWidgetRequested: (pI, sI) => root.removeSlotWidgetRequested(pI, sI)
                    onSpanChangeRequested: (pI, sI, nS) => root.spanChangeRequested(pI, sI, nS)
                    onSetSlotsRequested: (pI, sC) => root.setSlotsRequested(pI, sC)
                    onDeletePageRequested: (pI) => root.deletePageRequested(pI)
                    onMovePageRequested: (fI, tI) => root.movePageRequested(fI, tI)

                    Connections {
                        target: slotGrid
                        function onRequestedContentWidthChanged() {
                            if (pageWrapper.pIdx === root.currentPage) {
                                root.updateActivePageRequestedSizes();
                            }
                        }
                        function onRequestedContentHeightChanged() {
                            if (pageWrapper.pIdx === root.currentPage) {
                                root.updateActivePageRequestedSizes();
                            }
                        }
                    }

                    Component.onCompleted: {
                        if (pageWrapper.pIdx === root.currentPage) {
                            root.updateActivePageRequestedSizes();
                        }
                    }
                }
            }
        }
    }
}
}
}
