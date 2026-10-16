import QtQuick
import IslandBackend
import "../perf"

Item {
    id: root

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
        ? Math.max(pagesContainer.fixedPageWidth, pagesContainer.width)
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
        }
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

    // Navigation is deliberately discrete: input never moves the page track.
    // Only an accepted one-page switch animates pageProgress.
    readonly property int settleDuration: userConfig ? userConfig.swipeAnimationDuration : 220
    // This only disambiguates a swipe from a click; it is not a completion
    // threshold, so a short intentional gesture can never snap back.
    readonly property real pageSwipeActivationDistance: 6
    property bool isSettling: false
    property int activeSettleDuration: settleDuration
    // Per-instance PerfProbe span id (several islands may slide at once).
    readonly property string perfSpanId: "page:expanded#" + Math.random().toString(36).slice(2, 7)
    onIsSettlingChanged: {
        if (isSettling)
            PerfProbe.begin(perfSpanId, "page:expanded");
        else
            PerfProbe.end(perfSpanId);
    }
    Component.onDestruction: PerfProbe.end(perfSpanId, "destroyed")

    function settlePage(target, velocityHint) {
        const clampedTarget = Math.max(0, Math.min(pageCount - 1, target));
        if (settleAnimation.running) {
            settleAnimation.stop();
        }

        if (clampedTarget === currentPage && !settleAnimation.running && Math.abs(pageProgress - clampedTarget) < 0.001) {
            isSettling = false;
            pageProgress = clampedTarget;
            updateActivePageRequestedSizes();
            return;
        }

        const travel = Math.max(0.25, Math.min(1.5, Math.abs(clampedTarget - root.pageProgress)));
        const speedBoost = (velocityHint !== undefined && velocityHint > 0)
            ? Math.max(0.65, Math.min(1.0, 14.0 / Math.max(14.0, velocityHint)))
            : 1.0;
        activeSettleDuration = Math.max(135, Math.round(root.settleDuration * Math.min(1.0, travel) * speedBoost));

        isSettling = true;
        root.currentPage = clampedTarget;

        settleAnimation.from = root.pageProgress;
        settleAnimation.to = clampedTarget;
        settleAnimation.start();
    }

    function switchForHorizontalDelta(deltaX, velocityHint) {
        if (Math.abs(deltaX) < pageSwipeActivationDistance) return false;
        settlePage(currentPage + (deltaX < 0 ? 1 : -1), velocityHint);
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
        duration: root.activeSettleDuration
        easing.type: Easing.OutCubic

        onFinished: {
            root.isSettling = false;
            root.pageProgress = to;
            root.currentPage = Math.round(to);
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
        root.updateActivePageRequestedSizes();
        root.pageChanged(currentPage);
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

    onShowEditHeaderChanged: root.updateActivePageRequestedSizes()

    Component.onCompleted: {
        pageProgress = initialPage;
        currentPage = initialPage;
        root.updateActivePageRequestedSizes();
    }

    clip: true

    // Drag proxy retains MouseArea drag capture without moving the page track.
    Item {
        id: pageDragProxy
        x: 0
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

        onPressed: (touchPoints) => {
            startTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
        }

        onReleased: (touchPoints) => {
            const currentTouchX = (touchPoints[0].x + touchPoints[1].x) / 2;
            root.switchForHorizontalDelta(currentTouchX - startTouchX);
        }
    }

    // Two-finger trackpad navigation accumulates intent, then switches once.
    // It never previews a fractional page position or waits for an idle timer.
    property bool trackpadActive: false
    property bool trackpadGestureCommitted: false
    property int trackpadCommittedDir: 0
    property double trackpadCommitTime: 0
    property double trackpadLastEventTime: 0
    property real trackpadMinAbsDxAfterCommit: 9999
    property real trackpadCumulativeDeltaX: 0

    Timer {
        id: trackpadCommitResetTimer
        interval: 110
        repeat: false
        onTriggered: {
            root.trackpadActive = false;
            root.trackpadGestureCommitted = false;
            root.trackpadCommittedDir = 0;
            root.trackpadMinAbsDxAfterCommit = 9999;
            root.trackpadCumulativeDeltaX = 0;
        }
    }

    function resetTrackpadGestureState() {
        trackpadCommitResetTimer.stop();
        trackpadActive = false;
        trackpadGestureCommitted = false;
        trackpadCommittedDir = 0;
        trackpadMinAbsDxAfterCommit = 9999;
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

        const hasPixelDelta = (Math.abs(px) > 0.001 || Math.abs(py) > 0.001);
        const isDiscreteWheel = !hasPixelDelta
            && event.phase === Qt.NoScrollPhase
            && ((rawAx !== 0 && Math.abs(rawAx) % 120 === 0) || (rawAy !== 0 && Math.abs(rawAy) % 120 === 0));

        const dx = Math.abs(px) > 0.001 ? px : ax;
        const dy = Math.abs(py) > 0.001 ? py : ay;

        if (event.phase === Qt.ScrollBegin) {
            resetTrackpadGestureState();
            if (Math.abs(dy) > Math.abs(dx) * 1.15) {
                event.accepted = false;
                return;
            }
            event.accepted = true;
            return;
        }

        if (event.phase === Qt.ScrollEnd) {
            resetTrackpadGestureState();
            event.accepted = true;
            return;
        }

        // Discrete notched mouse wheel: only switch pages on horizontal wheel
        if (isDiscreteWheel) {
            if (Math.abs(rawAx) >= 120) {
                root.settlePage(root.currentPage + (rawAx < 0 ? 1 : -1), 24);
                event.accepted = true;
                return;
            }
            event.accepted = false;
            return;
        }

        if (event.phase === Qt.ScrollMomentum) {
            if (trackpadGestureCommitted || trackpadActive) {
                event.accepted = true;
                return;
            }
            event.accepted = false;
            return;
        }

        const now = Date.now();
        const idleGapMs = now - trackpadLastEventTime;
        trackpadLastEventTime = now;

        if (idleGapMs > 75) {
            trackpadActive = false;
            trackpadGestureCommitted = false;
            trackpadCommittedDir = 0;
            trackpadMinAbsDxAfterCommit = 9999;
            trackpadCumulativeDeltaX = 0;
        }

        // Pass predominantly vertical two-finger scroll down to child ListViews/Flickables
        if (!trackpadActive && !trackpadGestureCommitted && Math.abs(dy) > Math.abs(dx) * 1.15) {
            event.accepted = false;
            return;
        }

        if (trackpadGestureCommitted) {
            const reversed = (trackpadCommittedDir < 0 && dx > 0.8) || (trackpadCommittedDir > 0 && dx < -0.8);
            const reaccelerated = (now - trackpadCommitTime > 85)
                && (Math.abs(dx) > Math.max(6.0, trackpadMinAbsDxAfterCommit * 2.2));
            if (reversed || reaccelerated) {
                trackpadGestureCommitted = false;
                trackpadCommittedDir = 0;
                trackpadMinAbsDxAfterCommit = 9999;
                trackpadActive = true;
                trackpadCumulativeDeltaX = 0;
            } else {
                if (Math.abs(dx) > 0.01)
                    trackpadMinAbsDxAfterCommit = Math.min(trackpadMinAbsDxAfterCommit, Math.abs(dx));
                trackpadCommitResetTimer.restart();
                event.accepted = true;
                return;
            }
        }

        if (Math.abs(dx) < 0.05) {
            event.accepted = trackpadActive;
            return;
        }

        if (!trackpadActive) {
            trackpadActive = true;
            trackpadCumulativeDeltaX = 0;
        }
        trackpadCumulativeDeltaX += dx;
        trackpadCommitResetTimer.restart();

        if (root.switchForHorizontalDelta(trackpadCumulativeDeltaX, Math.abs(dx))) {
            trackpadActive = false;
            trackpadGestureCommitted = true;
            trackpadCommittedDir = trackpadCumulativeDeltaX < 0 ? -1 : 1;
            trackpadCommitTime = now;
            trackpadMinAbsDxAfterCommit = Math.abs(dx);
            trackpadCumulativeDeltaX = 0;
        }
        event.accepted = true;
    }

    // High-z wheel interceptor: receives touchpad 2-finger swipes before child ListViews/Flickables,
    // handling horizontal page swipes while passing vertical scroll events through (event.accepted = false).
    MouseArea {
        id: stripWheelOverlay
        anchors.fill: parent
        z: 1000
        acceptedButtons: Qt.NoButton
        hoverEnabled: false
        onWheel: (wheel) => root.handleTrackpadWheel(wheel)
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
            pageDragProxy.x = 0;
        }

        onReleased: (mouse) => {
            if (drag.active || Math.abs(pageDragProxy.x) > 6) {
                root.switchForHorizontalDelta(pageDragProxy.x);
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
                x: 0
                visible: true
                enabled: root.currentPage === 0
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
                    isPageSettling: root.isSettling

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
                    x: pIdx * root.pageSlideDistance
                    visible: true
                    enabled: pIdx === root.currentPage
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
