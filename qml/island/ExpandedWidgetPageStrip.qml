import QtQuick
import IslandBackend
import "../perf"

Item {
    id: root

    readonly property var userConfig: UserConfig

    property var pages: []
    property int initialPage: 0
    property int currentPage: initialPage
    // Keep this imperative rather than binding it to initialPage. A page switch
    // commits currentPage before animating so outer sizing can begin in
    // parallel; a binding would jump pageProgress to the destination first and
    // leave the slide with identical from/to values.
    property real pageProgress: 0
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
    readonly property real pageSlideDistance: pagesContainer
        ? (pagesContainer.fixedPageWidth + pagesContainer.maxExtraPageWidth + 24)
        : Math.max(1, width)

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
        } else if (pagesRepeater && currentPage > 0) {
            const pageWrapper = pagesRepeater.itemAt(currentPage - 1);
            if (pageWrapper && pageWrapper.gridItem && pageWrapper.gridItem.grabKeyboardFocus) {
                pageWrapper.gridItem.grabKeyboardFocus();
            }
        }
    }

    function findWidgetInstance(widgetId) {
        if (!pagesRepeater) return null;
        for (let p = 0; p < pagesRepeater.count; ++p) {
            const pageWrapper = pagesRepeater.itemAt(p);
            if (pageWrapper && pageWrapper.gridItem && pageWrapper.gridItem.findWidgetInstance) {
                const item = pageWrapper.gridItem.findWidgetInstance(widgetId);
                if (item) return item;
            }
        }
        return null;
    }

    function updateActivePageRequestedSizes() {
        if (root.currentPage === 0) {
            root.requestedContentWidth = 0;
            root.requestedContentHeight = 0;
            return;
        }
        const curWrapper = pagesRepeater.itemAt(root.currentPage - 1);
        if (curWrapper && curWrapper.gridItem
                && curWrapper.gridItem.requestedContentWidth === 0
                && curWrapper.gridItem.requestedContentHeight === 0
                && curWrapper.gridItem.recalculateRequestedSizes) {
            curWrapper.gridItem.recalculateRequestedSizes();
        }
        root.requestedContentWidth = (curWrapper && curWrapper.gridItem)
            ? Number(curWrapper.gridItem.requestedContentWidth) : 0;
        const gridReqH = (curWrapper && curWrapper.gridItem)
            ? Number(curWrapper.gridItem.requestedContentHeight) : 0;
        root.requestedContentHeight = gridReqH > 0
            ? (gridReqH + (root.showEditHeader ? 28 : 0))
            : 0;
    }

    // Navigation settling duration & interactive tracking.
    readonly property int settleDuration: userConfig ? userConfig.swipeAnimationDuration : 220
    readonly property real pageSwipeActivationDistance: 12
    readonly property real pageSwipeThreshold: (userConfig && userConfig.pageSwipeThreshold > 0)
        ? (userConfig.pageSwipeThreshold / 100.0) : 0.22
    property bool isSettling: false
    property bool isInteractive: false
    readonly property bool isPageSettling: isSettling || isInteractive
    // Per-instance PerfProbe span id (several islands may slide at once).
    readonly property string perfSpanId: "page:expanded#" + Math.random().toString(36).slice(2, 7)
    readonly property bool gestureActive: isSettling || isInteractive
    onGestureActiveChanged: {
        if (gestureActive)
            PerfProbe.begin(perfSpanId, "page:expanded");
        else
            PerfProbe.end(perfSpanId);
    }
    Component.onDestruction: PerfProbe.end(perfSpanId, "destroyed")

    function settlePage(target) {
        const clampedTarget = Math.max(0, Math.min(pageCount - 1, target));
        if (settleAnimation.running) {
            settleAnimation.stop();
        }

        if (clampedTarget === currentPage && Math.abs(clampedTarget - root.pageProgress) < 0.001) {
            isSettling = false;
            pageProgress = clampedTarget;
            updateActivePageRequestedSizes();
            return;
        }

        isSettling = true;
        root.currentPage = clampedTarget;

        settleAnimation.from = root.pageProgress;
        settleAnimation.to = clampedTarget;
        settleAnimation.start();
    }

    function switchForHorizontalDelta(deltaX) {
        if (Math.abs(deltaX) < pageSwipeActivationDistance) return false;
        settlePage(currentPage + (deltaX < 0 ? 1 : -1));
        return true;
    }

    function setPageDirect(target) {
        const clamped = Math.max(0, Math.min(pageCount - 1, target));
        if (isSettling && currentPage === clamped) {
            // Ignore direct sync echoes when already sliding to this page
            return;
        }
        if (settleAnimation.running) {
            settleAnimation.stop();
        }
        isSettling = false;
        isInteractive = false;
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
        }
    }

    onPagesChanged: {
        if (!isSettling && !isInteractive && !settleAnimation.running) {
            const clamped = Math.max(0, Math.min(pageCount - 1, currentPage));
            if (currentPage !== clamped) {
                currentPage = clamped;
                pageProgress = clamped;
            }
        }
        root.updateActivePageRequestedSizes();
    }

    onCurrentPageChanged: {
        if (!isSettling && !isInteractive && !settleAnimation.running) {
            pageProgress = currentPage;
        }
        root.updateActivePageRequestedSizes();
        root.pageChanged(currentPage);
    }

    onInitialPageChanged: {
        if (!isSettling && !isInteractive && !settleAnimation.running) {
            const clamped = Math.max(0, Math.min(pageCount - 1, initialPage));
            if (currentPage !== clamped) {
                currentPage = clamped;
                pageProgress = clamped;
            }
        }
    }

    onShowEditHeaderChanged: root.updateActivePageRequestedSizes()

    Component.onCompleted: {
        pageProgress = initialPage;
        currentPage = initialPage;
        root.updateActivePageRequestedSizes();
    }

    clip: true

    // Interactive drag proxy tracks real-time horizontal drag offset
    Item {
        id: pageDragProxy
        x: 0

        onXChanged: {
            if (pageSwipeMouseArea.drag.active && root.pageSlideDistance > 0) {
                if (Math.abs(x) > 6) {
                    root.isInteractive = true;
                }
                if (root.isInteractive) {
                    root.pageProgress = Math.max(0, Math.min(root.pageCount - 1,
                        pageSwipeMouseArea.dragStartProgress - (x / root.pageSlideDistance)));
                }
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
        property real startTouchProgress: 0
        property int startTouchPage: 0

        onPressed: (touchPoints) => {
            if (touchPoints.length < 2) return;
            startTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            startTouchProgress = root.clampedPageProgress;
            startTouchPage = root.currentPage;
            if (settleAnimation.running) {
                settleAnimation.stop();
                root.isSettling = false;
            }
        }

        onUpdated: (touchPoints) => {
            if (touchPoints.length < 2 || root.pageSlideDistance <= 0) return;
            const currentTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            const deltaX = currentTouchX - startTouchX;
            if (Math.abs(deltaX) > 6) {
                root.isInteractive = true;
            }
            if (root.isInteractive) {
                root.pageProgress = Math.max(0, Math.min(root.pageCount - 1,
                    startTouchProgress - (deltaX / root.pageSlideDistance)));
            }
        }

        onReleased: (touchPoints) => {
            if (root.isInteractive) {
                const deltaProg = root.pageProgress - startTouchPage;
                let targetPage = startTouchPage;
                const thresh = root.pageSwipeThreshold;
                if (deltaProg > thresh) {
                    targetPage = Math.min(root.pageCount - 1, startTouchPage + 1);
                } else if (deltaProg < -thresh) {
                    targetPage = Math.max(0, startTouchPage - 1);
                }
                root.isInteractive = false;
                root.settlePage(targetPage);
            }
            root.isInteractive = false;
        }

        onCanceled: () => {
            if (root.isInteractive) {
                root.isInteractive = false;
                root.settlePage(startTouchPage);
            }
            root.isInteractive = false;
        }
    }

    // Two-finger trackpad navigation accumulates intent, then switches once.
    // It never previews a fractional page position or waits for an idle timer.
    property bool trackpadActive: false
    property bool trackpadGestureCommitted: false
    property bool trackpadScrollEndSeen: false
    property int trackpadCommittedDir: 0
    property double trackpadCommitTime: 0
    property double trackpadLastEventTime: 0
    property real trackpadMinAbsDx: 9999
    property real trackpadCumulativeDeltaX: 0

    Timer {
        id: trackpadCooldownTimer
        interval: 160
        repeat: false
        onTriggered: {
            root.trackpadActive = false;
            root.trackpadGestureCommitted = false;
            root.trackpadScrollEndSeen = false;
            root.trackpadCommittedDir = 0;
            root.trackpadMinAbsDx = 9999;
            root.trackpadCumulativeDeltaX = 0;
        }
    }

    function resetTrackpadState() {
        trackpadCooldownTimer.stop();
        trackpadActive = false;
        trackpadGestureCommitted = false;
        trackpadScrollEndSeen = false;
        trackpadCommittedDir = 0;
        trackpadMinAbsDx = 9999;
        trackpadCumulativeDeltaX = 0;
    }

    function handleTrackpadWheel(event) {
        if (root.pageCount <= 1 || root.isDraggingWidget || root.isReorderingShelf) {
            event.accepted = false;
            return;
        }

        const rawAx = (event.angleDelta && event.angleDelta.x !== undefined) ? event.angleDelta.x : 0;
        const rawAy = (event.angleDelta && event.angleDelta.y !== undefined) ? event.angleDelta.y : 0;
        const px = (event.pixelDelta && event.pixelDelta.x !== undefined) ? event.pixelDelta.x : 0;
        const py = (event.pixelDelta && event.pixelDelta.y !== undefined) ? event.pixelDelta.y : 0;
        const ax = rawAx / 8.0;
        const ay = rawAy / 8.0;
        const dx = Math.abs(px) > 0.001 ? px : ax;
        const dy = Math.abs(py) > 0.001 ? py : ay;
        const now = Date.now();

        // Finger lift: do NOT clear trackpadGestureCommitted so post-ScrollEnd kinetic inertia
        // frames cannot trigger additional page switches from the same physical swipe.
        if (event.phase === Qt.ScrollEnd) {
            trackpadActive = false;
            trackpadCumulativeDeltaX = 0;
            trackpadScrollEndSeen = true;
            if (trackpadGestureCommitted)
                trackpadCooldownTimer.restart();
            event.accepted = trackpadGestureCommitted;
            return;
        }

        if (event.phase === Qt.ScrollMomentum) {
            if (trackpadGestureCommitted)
                trackpadCooldownTimer.restart();
            event.accepted = true;
            return;
        }

        if (event.phase === Qt.ScrollBegin) {
            if (!trackpadGestureCommitted || trackpadScrollEndSeen || (now - trackpadCommitTime > 120)) {
                resetTrackpadState();
            }
            event.accepted = Math.abs(dx) >= Math.abs(dy);
            return;
        }

        const idleGapMs = now - trackpadLastEventTime;
        trackpadLastEventTime = now;
        if (idleGapMs > 160) {
            resetTrackpadState();
        }

        // Pass vertical scrolling straight through to child ListViews/Flickables
        if (!trackpadActive && !trackpadGestureCommitted && Math.abs(dy) > Math.abs(dx) * 1.2) {
            event.accepted = false;
            return;
        }

        if (Math.abs(dx) < 0.1) {
            event.accepted = trackpadActive || trackpadGestureCommitted;
            return;
        }

        if (trackpadGestureCommitted) {
            const reversed = (trackpadCommittedDir < 0 && dx > 2.0) || (trackpadCommittedDir > 0 && dx < -2.0);
            const newFlickAfterDecay = (now - trackpadCommitTime > 140)
                && (trackpadMinAbsDx < 2.5)
                && (Math.abs(dx) > Math.max(8.0, trackpadMinAbsDx * 3.5));
            if (reversed || newFlickAfterDecay) {
                trackpadGestureCommitted = false;
                trackpadScrollEndSeen = false;
                trackpadCommittedDir = 0;
                trackpadMinAbsDx = 9999;
                trackpadActive = true;
                trackpadCumulativeDeltaX = 0;
            } else {
                trackpadMinAbsDx = Math.min(trackpadMinAbsDx, Math.abs(dx));
                trackpadCooldownTimer.restart();
                event.accepted = true;
                return;
            }
        }

        if (!trackpadActive) {
            trackpadActive = true;
            trackpadCumulativeDeltaX = 0;
        } else if ((trackpadCumulativeDeltaX < 0 && dx > 0.5) || (trackpadCumulativeDeltaX > 0 && dx < -0.5)) {
            trackpadCumulativeDeltaX = 0;
        }

        trackpadCumulativeDeltaX += dx;
        trackpadCooldownTimer.restart();

        if (root.switchForHorizontalDelta(trackpadCumulativeDeltaX)) {
            trackpadActive = false;
            trackpadGestureCommitted = true;
            trackpadScrollEndSeen = false;
            trackpadCommittedDir = trackpadCumulativeDeltaX < 0 ? -1 : 1;
            trackpadCommitTime = now;
            trackpadMinAbsDx = Math.abs(dx);
            trackpadCumulativeDeltaX = 0;
        }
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

        property real dragStartProgress: 0
        property int dragStartPage: 0

        onPressed: (mouse) => {
            pageDragProxy.x = 0;
            dragStartProgress = root.clampedPageProgress;
            dragStartPage = root.currentPage;
            if (settleAnimation.running) {
                settleAnimation.stop();
                root.isSettling = false;
            }
        }

        onReleased: (mouse) => {
            if (drag.active || root.isInteractive || Math.abs(pageDragProxy.x) > 6) {
                const deltaProg = root.pageProgress - dragStartPage;
                let targetPage = dragStartPage;
                const thresh = root.pageSwipeThreshold;
                if (deltaProg > thresh) {
                    targetPage = Math.min(root.pageCount - 1, dragStartPage + 1);
                } else if (deltaProg < -thresh) {
                    targetPage = Math.max(0, dragStartPage - 1);
                }
                root.isInteractive = false;
                root.settlePage(targetPage);
            }
            pageDragProxy.x = 0;
            root.isInteractive = false;
        }

        onCanceled: () => {
            if (root.isInteractive) {
                root.isInteractive = false;
                root.settlePage(dragStartPage);
            }
            pageDragProxy.x = 0;
            root.isInteractive = false;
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
        readonly property real maxExtraPageWidth: {
            const openW = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchOpenWidth > 0)
                ? UserConfig.notchOpenWidth : 640;
            const enabled = (typeof UserConfig !== "undefined" && UserConfig) ? UserConfig.dynamicResizeEnabledFull === true : false;
            const pct = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.dynamicResizeMaxPctFull !== undefined)
                ? UserConfig.dynamicResizeMaxPctFull : 0;
            return enabled ? Math.round(openW * pct / 100.0) : 0;
        }
        readonly property real maxExtraPageHeight: {
            const openH = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchOpenHeight > 0)
                ? UserConfig.notchOpenHeight : 190;
            const enabled = (typeof UserConfig !== "undefined" && UserConfig) ? UserConfig.dynamicResizeEnabledFull === true : false;
            const pct = (typeof UserConfig !== "undefined" && UserConfig && UserConfig.dynamicResizeMaxPctFull !== undefined)
                ? UserConfig.dynamicResizeMaxPctFull : 0;
            return enabled ? Math.round(openH * pct / 100.0) : 0;
        }
        function clampedPageWidth(reqW) {
            if (!reqW || reqW <= fixedPageWidth) return fixedPageWidth;
            return Math.min(fixedPageWidth + maxExtraPageWidth, reqW);
        }
        function clampedPageHeight(reqH) {
            const editOffset = root.showEditHeader ? 28 : 0;
            const baseAvailH = Math.max(60, fixedPageHeight - editOffset);
            if (!reqH || reqH <= baseAvailH) return baseAvailH;
            return Math.min(baseAvailH + maxExtraPageHeight, reqH);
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
                height: pagesContainer.fixedPageHeight + root.shelfExtraHeight
                x: Math.max(0, Math.round((pagesContainer.width - width) / 2))
                opacity: Math.max(0, 1 - Math.abs(pIdx - root.clampedPageProgress))
                visible: true
                enabled: opacity > 0.001
                layer.enabled: false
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
                    isPageSettling: root.isSettling || root.isInteractive
                    isPageActive: (root.currentPage === 0) && root.showCondition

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

                    width: pagesContainer.clampedPageWidth(slotGrid.requestedContentWidth)
                    height: pagesContainer.clampedPageHeight(slotGrid.requestedContentHeight)
                    x: pIdx * root.pageSlideDistance + Math.max(0, Math.round((pagesContainer.width - width) / 2))
                    opacity: Math.max(0, 1 - Math.abs(pIdx - root.clampedPageProgress))
                    visible: true
                    enabled: opacity > 0.001
                    layer.enabled: false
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
                    isPageActive: (pageWrapper.pIdx === root.currentPage) && root.showCondition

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
