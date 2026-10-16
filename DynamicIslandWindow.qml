import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import IslandBackend
import "qml/common"
import "qml/controlcenter"
import "qml/connectivity"
import "qml/island"
import "qml/perf"
import "qml/widgets"
import "qml/workspace"

PanelWindow {
    id: root
    property var shellRootController: null
    property string overviewPhase: "closed"
    property bool overviewPreloading: false
    readonly property bool overviewPreparing: overviewPhase === "preparing"
    readonly property bool overviewVisible: overviewPhase === "preparing" || overviewPhase === "opening" || overviewPhase === "open"
    readonly property bool overviewMounted: overviewPhase !== "closed" || overviewPreloading
    readonly property bool overviewLoaderActive: !compositorIsNiri
        && (overviewMounted || overviewUnloadGraceTimer.running)
    readonly property bool overviewDataReady: overviewLoader.item
        ? !!overviewLoader.item.overviewDataReady
        : false
    readonly property bool overviewWallpaperReady: overviewWallpaperCache.ready
    readonly property bool overviewVisualReady: overviewDataReady && overviewWallpaperReady
    readonly property bool overviewContentVisible: (overviewPhase === "opening" || overviewPhase === "open")
        && overviewVisualReady
    readonly property bool compositorIsNiri: CompositorBackend.compositor === "niri"
    readonly property int compositorRevision: CompositorBackend.revision
    readonly property string screenOutputName: screen && screen.name !== undefined ? String(screen.name) : ""
    // PerfProbe is shared by every island window; key spans by output.
    readonly property string perfMorphSpanId: "morph@" + screenOutputName
    readonly property var hyprlandIntegration: hyprlandIntegrationLoader.item
    readonly property var hyprMonitor: hyprlandIntegration ? hyprlandIntegration.monitor : null
    readonly property string hyprMonitorName: hyprlandIntegration ? hyprlandIntegration.monitorName : ""
    readonly property string compositorOutputName: compositorIsNiri ? screenOutputName : hyprMonitorName
    readonly property bool monitorFocused: {
        compositorRevision;
        return compositorIsNiri
            ? CompositorBackend.isOutputFocused(screenOutputName)
            : (hyprlandIntegration ? hyprlandIntegration.monitorFocused : false);
    }
    // The control center stays resident once pre-warmed, so only its on-screen
    // instance (or a mounted detail panel) may claim focus for a prompt.
    readonly property bool connectivityPromptActive: controlCenterLoader.item
        && (islandContainer.controlCenterLayerVisible || root.anyConnectivityDetailMounted)
        ? controlCenterLoader.item.hasConnectivityPrompt
        : false
    readonly property var controlCenterRef: controlCenterLoader.item
    readonly property int currentMonitorWorkspaceId: {
        compositorRevision;
        return compositorIsNiri
            ? CompositorBackend.activeWorkspaceIndexForOutput(screenOutputName)
            : (hyprlandIntegration ? hyprlandIntegration.workspaceId : 1);
    }
    readonly property bool screenRecordingActive: shellRootController
        && shellRootController.screenRecordingActive !== undefined
        ? !!shellRootController.screenRecordingActive
        : false
    property bool autoHideVisible: false
    property bool autoHidePointerInside: false
    property bool autoHideForcedHidden: false
    property string autoHideRevealSource: "none"

    readonly property var userConfig: UserConfig
    readonly property string notchPosition: userConfig.notchPosition || "top-center"
    readonly property bool isBottom: notchPosition === "bottom-center" || notchPosition === "bottom-left" || notchPosition === "bottom-right"
    readonly property bool isLeftAligned: notchPosition === "top-left" || notchPosition === "bottom-left"
    readonly property bool isRightAligned: notchPosition === "top-right" || notchPosition === "bottom-right"
    readonly property real capsuleSideMargin: (userConfig && userConfig.islandSideMargin !== undefined) ? Math.max(0, userConfig.islandSideMargin) : 16

    WeatherService {
        id: fallbackWeatherService
        weatherEnabled: (!root.shellRootController || !root.shellRootController.weatherService)
            && (userConfig ? userConfig.weatherEnabled : true)
    }

    readonly property var weatherService: (root.shellRootController && root.shellRootController.weatherService)
        ? root.shellRootController.weatherService
        : fallbackWeatherService

    Loader {
        id: hyprlandIntegrationLoader

        active: !root.compositorIsNiri
        asynchronous: false
        source: active ? "qml/island/HyprlandWindowIntegration.qml" : ""
    }

    Binding {
        target: hyprlandIntegrationLoader.item
        property: "screenObject"
        value: root.screen
        when: hyprlandIntegrationLoader.item !== null
    }

    color: StyleTokens.transparent
    anchors {
        top: !root.isBottom
        bottom: root.isBottom
        left: true
        right: true
    }
    mask: Region {
        // Input is the union of the island's visible surfaces plus a compact top
        // gesture strip. The gesture strip must not grow with expanded content.
        Region {
            x: Math.floor(root.topGestureInputX)
            y: root.isBottom ? Math.floor(root.height - root.topGestureInputHeight) : 0
            width: Math.ceil(root.topGestureInputWidth)
            height: Math.ceil(root.topGestureInputHeight)
        }

        // Keep input active across the entire window when dragging a widget from the library
        Region {
            intersection: Intersection.Combine
            x: 0
            y: 0
            width: islandContainer.isDraggingWidgetFromLibrary ? root.width : 0
            height: islandContainer.isDraggingWidgetFromLibrary ? root.height : 0
        }

        // Keep input active over floating staging tray when staging a widget
        Region {
            intersection: Intersection.Combine
            x: stagingTrayItem.visible ? Math.floor(stagingTrayItem.x) : 0
            y: stagingTrayItem.visible ? Math.floor(stagingTrayItem.y) : 0
            width: stagingTrayItem.visible ? Math.ceil(stagingTrayItem.width) : 0
            height: stagingTrayItem.visible ? Math.ceil(stagingTrayItem.height) : 0
        }

        // Keep input active over autohide edge reveal strip
        Region {
            intersection: Intersection.Combine
            x: Math.floor(root.autoHideRevealX)
            y: root.isBottom ? Math.floor(root.height - root.autoHideRevealHeight) : 0
            width: root.autoHideEnabled ? Math.ceil(root.autoHideRevealWidth) : 0
            height: root.autoHideEnabled ? Math.ceil(root.autoHideRevealHeight) : 0
        }

        Region {
            intersection: Intersection.Combine
            x: Math.floor(mainCapsule.maskX - 12)
            y: Math.floor(mainCapsule.maskY - (root.isBottom ? 12 : 0))
            width: Math.ceil(mainCapsule.maskWidth + 24)
            height: Math.ceil(mainCapsule.maskHeight + 12)
        }

        Region {
            intersection: Intersection.Combine
            x: Math.floor(fileShelfBubble.x)
            y: Math.floor(fileShelfBubble.y)
            width: fileShelfBubble.visible ? Math.ceil(fileShelfBubble.width) : 0
            height: fileShelfBubble.visible ? Math.ceil(fileShelfBubble.height) : 0
        }

        Region {
            intersection: Intersection.Combine
            x: Math.floor(timerBubble.x)
            y: Math.floor(timerBubble.y)
            width: timerBubble.visible ? Math.ceil(timerBubble.width) : 0
            height: timerBubble.visible ? Math.ceil(timerBubble.height) : 0
        }

        // Add existing detail shells
        Region {
            intersection: Intersection.Combine
            x: Math.floor(wifiConnectivityDetailShell.x)
            y: Math.floor(wifiConnectivityDetailShell.y)
            width: wifiConnectivityDetailShell.visible ? Math.ceil(wifiConnectivityDetailShell.width) : 0
            height: wifiConnectivityDetailShell.visible ? Math.ceil(wifiConnectivityDetailShell.height) : 0
        }

        Region {
            intersection: Intersection.Combine
            x: Math.floor(bluetoothConnectivityDetailShell.x)
            y: Math.floor(bluetoothConnectivityDetailShell.y)
            width: bluetoothConnectivityDetailShell.visible ? Math.ceil(bluetoothConnectivityDetailShell.width) : 0
            height: bluetoothConnectivityDetailShell.visible ? Math.ceil(bluetoothConnectivityDetailShell.height) : 0
        }

        Region {
            intersection: Intersection.Combine
            x: Math.floor(powerConnectivityDetailShell.x)
            y: Math.floor(powerConnectivityDetailShell.y)
            width: powerConnectivityDetailShell.visible ? Math.ceil(powerConnectivityDetailShell.width) : 0
            height: powerConnectivityDetailShell.visible ? Math.ceil(powerConnectivityDetailShell.height) : 0
        }
    }
    readonly property real capsuleTopMargin: (userConfig.notchMode === "notch") ? 0 : Math.max(0, userConfig.islandTopMargin)
    readonly property real capsuleBottomMargin: (userConfig.notchMode === "notch") ? 0 : Math.max(0, userConfig.islandTopMargin)
    readonly property real capsuleVerticalMargin: root.isBottom ? root.capsuleBottomMargin : root.capsuleTopMargin
    readonly property real maxExpandedEnvelopeHeight: {
        const baseH = (userConfig && userConfig.notchOpenHeight !== undefined) ? Number(userConfig.notchOpenHeight) : 190;
        const maxPct = (userConfig && userConfig.dynamicResizeMaxPctFull !== undefined) ? Number(userConfig.dynamicResizeMaxPctFull) : 40;
        const validBaseH = (isFinite(baseH) && baseH > 0) ? baseH : 190;
        const validMaxPct = (isFinite(maxPct) && maxPct >= 0) ? maxPct : 40;
        return Math.ceil(root.capsuleVerticalMargin + Math.max(460, validBaseH * (1.0 + validMaxPct / 100.0) + 120));
    }
    readonly property real capsuleWindowHeight: Math.ceil(
        root.capsuleVerticalMargin + Math.max(
            root.maxExpandedEnvelopeHeight,
            mainCapsule.targetHeight
        ) + 12
    )
    readonly property real connectivityDetailWindowHeight: root.anyConnectivityDetailMounted
        ? Math.ceil(root.capsuleVerticalMargin + root.connectivityDetailHeight + 12)
        : 0
    readonly property real overviewWindowHeight: root.overviewVisible
        ? Math.ceil(root.capsuleVerticalMargin + root.overviewCapsuleHeight + 8)
        : 0
    readonly property real requestedWindowHeight: Math.max(
        root.notificationCenterWindowHeight,
        root.capsuleWindowHeight,
        root.connectivityDetailWindowHeight,
        root.overviewWindowHeight,
        Math.ceil(root.controlCenterWindowHeight),
        islandContainer.isDraggingWidgetFromLibrary ? 560 : 0,
        islandContainer.widgetStagingActive ? Math.ceil(root.capsuleVerticalMargin + mainCapsule.targetHeight + 14 + (stagingTrayItem.height > 0 ? stagingTrayItem.height : 76) + 24) : 0
    )
    // Maintain a stable baseline window height (notchOpenHeight) so normal
    // capsule expand/collapse cycles do not trigger Wayland layer-shell surface
    // resizes or buffer reallocations, eliminating post-collapse flicker.
    // The Wayland input mask ensures regions outside the capsule remain click-through.
    // Larger overlay modes (launcher, staging, overview) grow immediately and shrink
    // after an exit grace period.
    property real retainedWindowHeight: 0
    implicitHeight: Math.max(root.requestedWindowHeight, root.retainedWindowHeight)

    function reconcileWindowHeight() {
        if (root.requestedWindowHeight >= root.retainedWindowHeight) {
            windowShrinkTimer.stop();
            root.retainedWindowHeight = root.requestedWindowHeight;
            return;
        }

        windowShrinkTimer.restart();
    }

    onRequestedWindowHeightChanged: root.reconcileWindowHeight()
    Component.onCompleted: {
        root.retainedWindowHeight = root.requestedWindowHeight;
        if (userConfig.notchMode === "circle") {
            islandContainer.islandState = "normal";
            islandContainer.restingState = "normal";
            mainCapsule.displayedWidth = userConfig.notchCircleClosedSize;
        }
    }

    exclusiveZone: root.baseExclusiveZone > 0 ? Math.ceil(root.baseExclusiveZone * root.exclusiveZoneProgress) : -1
    exclusionMode: root.baseExclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
    WlrLayershell.namespace: "tide-island"
    WlrLayershell.layer: {
        if (userConfig.islandLayer === "overlay")
            return WlrLayer.Overlay;
        if (islandContainer.wallpaperPickerLayerVisible
                || islandContainer.applicationLauncherLayerVisible
                || islandContainer.fileShelfLayerVisible
                || islandContainer.clipboardLayerVisible
                || islandContainer.weatherLayerVisible
                || islandContainer.calendarLayerVisible
                || islandContainer.islandState === "widget_library"
                || islandContainer.isDraggingWidgetFromLibrary
                || islandContainer.widgetStagingActive)
            return WlrLayer.Overlay;
        return WlrLayer.Top;
    }
    WlrLayershell.keyboardFocus: {
        if (islandContainer.controlCenterLayerVisible
                || islandContainer.wallpaperPickerLayerVisible
                || islandContainer.applicationLauncherLayerVisible
                || islandContainer.clipboardLayerVisible
                || islandContainer.weatherLayerVisible
                || islandContainer.calendarLayerVisible)
            return WlrKeyboardFocus.Exclusive;
        if (islandContainer.fileShelfLayerVisible
                || islandContainer.islandState === "widget_library")
            return WlrKeyboardFocus.OnDemand;
        // Keep keyboard focus on the overview until an overview action closes it.
        // Click-to-focus closes the overview before focusing the selected client.
        if (root.monitorFocused && root.overviewVisible)
            return WlrKeyboardFocus.Exclusive;
        if (islandContainer.expandedPlayerKeyboardFocusRequested)
            return WlrKeyboardFocus.OnDemand;
        if (root.monitorFocused && root.connectivityPromptActive)
            return WlrKeyboardFocus.OnDemand;
        if (capsuleHoverHandler.hovered)
            return WlrKeyboardFocus.OnDemand;
        return WlrKeyboardFocus.None;
    }
    readonly property string iconFontFamily: userConfig.iconFontFamily
    readonly property string textFontFamily: userConfig.textFontFamily
    readonly property string heroFontFamily: userConfig.heroFontFamily
    readonly property string timeFontFamily: userConfig.timeFontFamily
    readonly property int bodyFontSize: userConfig.bodyFontSize
    readonly property int titleFontSize: userConfig.titleFontSize
    readonly property int iconFontSize: userConfig.iconFontSize
    readonly property string defaultSplitIcon: "\ud83c\udfa7"
    readonly property string notificationStatusIcon: "\uf0f3"
    readonly property real overviewWindowCornerRadius: 12
    readonly property int dynamicIslandAcceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton | userConfig.mouseButtonsMask([
        1,
        2,
        userConfig.dynamicIslandPrimaryButton,
        userConfig.dynamicIslandSecondaryButton,
        userConfig.dynamicIslandMiddleButton
    ])
    readonly property int configuredHoverExpandAction: {
        const action = Number(userConfig.hoverExpandAction);
        return isNaN(action) ? 0 : Math.max(0, Math.min(3, Math.round(action)));
    }
    readonly property real baseExclusiveZone: userConfig.islandExclusiveZone
    readonly property bool hoverExpandEnabled: configuredHoverExpandAction > 0 && !autoHideEnabled
    readonly property bool islandPointerInside: {
        if (capsuleHoverHandler.hovered)
            return true;
        if (wifiConnectivityDetailShell.mounted && wifiConnectivityDetailShell.hovered)
            return true;
        if (bluetoothConnectivityDetailShell.mounted && bluetoothConnectivityDetailShell.hovered)
            return true;
        if (powerConnectivityDetailShell.mounted && powerConnectivityDetailShell.hovered)
            return true;
        return false;
    }
    readonly property bool topGestureInputActive: !root.overviewVisible && islandContainer.canShowSideSwipe
    readonly property bool autoHideRuntimeEnabled: !shellRootController
        || shellRootController.islandAutoHideRuntimeEnabled === undefined
        || !!shellRootController.islandAutoHideRuntimeEnabled
    readonly property bool autoHideEnabled: userConfig.islandAutoHideEnabled && autoHideRuntimeEnabled
    readonly property bool autoHideRestingState: islandContainer.islandState === "normal"
        || islandContainer.islandState === "custom"
        || islandContainer.islandState === "lyrics"
    readonly property bool autoHideCanHideNow: autoHideEnabled
        && autoHideRestingState
        && !root.overviewVisible
        && !root.connectivityPromptActive
        && !root.anyConnectivityDetailMounted
    readonly property bool autoHideMustShow: !autoHideRestingState
        || root.overviewVisible
        || root.connectivityPromptActive
        || root.anyConnectivityDetailMounted
    readonly property bool isFullscreenActive: hyprlandIntegration ? !!hyprlandIntegration.isFullscreen : false
    readonly property bool fullscreenAutoHide: userConfig.hideNotchInFullscreen
        && isFullscreenActive
        && !islandContainer.expandedLayerVisible
        && !root.overviewVisible
        && autoHideRevealSource !== "edge"
    readonly property bool autoHideTargetVisible: !fullscreenAutoHide && (autoHideMustShow
        || (!autoHideForcedHidden && (!autoHideEnabled || autoHideVisible)))
    readonly property bool autoHideSuppressesTransientReveal: (autoHideEnabled || autoHideForcedHidden)
        && !autoHideTargetVisible
    property real autoHideProgress: autoHideTargetVisible ? 1 : 0
    readonly property bool exclusiveZoneTargetActive: (!autoHideEnabled && autoHideTargetVisible)
        || (autoHideRevealSource === "edge" && autoHideTargetVisible)
        || islandContainer.notificationLayerVisible
    property real exclusiveZoneProgress: exclusiveZoneTargetActive ? 1 : 0
    readonly property real autoHideRevealWidth: Math.min(root.width, Math.max(mainCapsule.displayedWidth + 60, userConfig.islandWidth + 120, 240))
    readonly property real autoHideRevealHeight: autoHideEnabled ? 12 : 0
    readonly property real autoHideRevealX: {
        if (root.isLeftAligned)
            return root.capsuleSideMargin;
        if (root.isRightAligned)
            return root.width - autoHideRevealWidth - root.capsuleSideMargin;
        return Math.max(
            0,
            Math.min(root.width - autoHideRevealWidth, root.width * userConfig.islandPositionX / 100 - autoHideRevealWidth / 2)
        );
    }
    readonly property real topGestureInputX: 0
    readonly property real topGestureInputWidth: topGestureInputActive ? root.width : 0
    readonly property real topGestureInputHeight: topGestureInputActive ? root.baseExclusiveZone : 0

    // Dynamic Opacity for Circle Mode
    readonly property bool circleDynamicOpacityActive: userConfig
        && !!userConfig.circleDynamicOpacityEnabled
        && userConfig.notchMode === "circle"
    readonly property bool isRestingCircle: userConfig
        && userConfig.notchMode === "circle"
        && islandContainer.islandState === "normal"
    readonly property bool circleWidgetFocusedOrHovered: {
        if (!isRestingCircle)
            return true;
        if (capsuleHoverHandler.hovered || capsuleMouseArea.pressed)
            return true;
        if (typeof fileShelfBubbleMouseArea !== "undefined" && fileShelfBubbleMouseArea && fileShelfBubbleMouseArea.containsMouse)
            return true;
        if (typeof timerBubbleMouseArea !== "undefined" && timerBubbleMouseArea && timerBubbleMouseArea.containsMouse)
            return true;
        if (islandContainer.widgetStagingActive || islandContainer.isDraggingWidgetFromLibrary)
            return true;
        if (circleClosedLoader && circleClosedLoader.item) {
            if (circleClosedLoader.item.isHovered
                    || circleClosedLoader.item.isEditMode
                    || circleClosedLoader.item.isDropTargetActive)
                return true;
        }
        return false;
    }
    readonly property real targetCircleOpacity: (!circleDynamicOpacityActive || !isRestingCircle || circleWidgetFocusedOrHovered)
        ? 1.0
        : Math.max(0.02, Math.min(1.0, (userConfig ? userConfig.circleDynamicOpacityInactive : 40) / 100.0))
    property real animatedCircleOpacity: targetCircleOpacity
    Behavior on animatedCircleOpacity {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    readonly property real overviewCapsuleWidth: islandContainer.overviewView ? islandContainer.overviewView.width : 760
    readonly property real overviewCapsuleHeight: islandContainer.overviewView ? islandContainer.overviewView.height : 308
    readonly property real overviewCapsuleRadius: islandContainer.overviewView
        ? islandContainer.overviewView.largeWorkspaceRadius + islandContainer.overviewView.outerPadding
        : 44
    readonly property color overviewCapsuleColor: islandContainer.overviewView
        ? islandContainer.overviewView.cardColor
        : StyleTokens.overviewCard
    readonly property color overviewCapsuleBorderColor: islandContainer.overviewView
        ? islandContainer.overviewView.cardBorderColor
        : StyleTokens.overviewBorder
    property bool wifiConnectivityDetailOpen: false
    property bool wifiConnectivityDetailMounted: false
    property bool bluetoothConnectivityDetailOpen: false
    property bool bluetoothConnectivityDetailMounted: false
    property bool powerConnectivityDetailOpen: false
    property bool powerConnectivityDetailMounted: false
    readonly property bool anyConnectivityDetailMounted: wifiConnectivityDetailMounted || bluetoothConnectivityDetailMounted || powerConnectivityDetailMounted
    readonly property real connectivityDetailWidth: 318
    readonly property real connectivityDetailHeight: 404
    readonly property real controlCenterMaximumExtraHeight: controlCenterLoader.item
        ? controlCenterLoader.item.controlCenterMaximumExtraHeight
        : 120
    readonly property real controlCenterWindowHeight: islandContainer.controlCenterLayerVisible
        ? root.capsuleVerticalMargin + 320 + root.controlCenterMaximumExtraHeight + 12
        : 0

    readonly property real notificationCenterWindowHeight: islandContainer.notificationCenterLayerVisible
        ? root.capsuleVerticalMargin + (notificationCenterLoader.item ? notificationCenterLoader.item.contentHeight : 400) + 6
        : 0
    readonly property real connectivityDetailGap: 16
    readonly property int connectivityDetailAnimationDuration: 360
    readonly property string overviewWallpaperSource: overviewWallpaperCache.effectiveSource
    property string wallpaperPickerActiveWallpaper: userConfig.wallpaperPath

    Behavior on autoHideProgress {
        NumberAnimation {
            duration: root.autoHideTargetVisible ? 120 : 300
            easing.type: root.autoHideTargetVisible ? Easing.OutCubic : Easing.InCubic
        }
    }

    Behavior on exclusiveZoneProgress {
        NumberAnimation {
            duration: root.exclusiveZoneTargetActive ? 120 : 300
            easing.type: root.exclusiveZoneTargetActive ? Easing.OutCubic : Easing.InCubic
        }
    }

    function setAutoHideRevealSource(source) {
        if (source === undefined || source === null)
            return;

        const nextSource = String(source);
        autoHideRevealSource = nextSource === "edge" || nextSource === "state" || nextSource === "manual"
            ? nextSource
            : "manual";
    }

    function showAutoHiddenIsland(source) {
        setAutoHideRevealSource(source);
        autoHideForcedHidden = false;
        if (!autoHideEnabled) {
            autoHideHideTimer.stop();
            autoHideVisible = true;
            return;
        }

        autoHideHideTimer.stop();
        autoHideVisible = true;
    }

    function scheduleAutoHide() {
        if (!autoHideEnabled) {
            autoHideHideTimer.stop();
            autoHideVisible = true;
            return;
        }

        if (!autoHideCanHideNow) {
            autoHideHideTimer.stop();
            showAutoHiddenIsland("state");
            return;
        }

        if (autoHidePointerInside) {
            autoHideHideTimer.stop();
            return;
        }

        autoHideHideTimer.interval = Math.max(100, Math.min(10000, userConfig.islandAutoHideDelayMs));
        autoHideHideTimer.restart();
    }

    function hideAutoHiddenIsland(force) {
        if (force === undefined) force = false;
        if (!autoHideEnabled) {
            autoHideHideTimer.stop();
            if (!force && autoHideMustShow)
                return;
            autoHideForcedHidden = true;
            autoHideRevealSource = "none";
            autoHideVisible = false;
            return;
        }

        if (!force && (!autoHideCanHideNow || autoHidePointerInside))
            return;

        autoHideHideTimer.stop();
        autoHideForcedHidden = false;
        autoHideRevealSource = "none";
        autoHideVisible = false;
    }

    function toggleAutoHiddenIsland() {
        if (autoHideTargetVisible)
            hideAutoHiddenIsland(false);
        else
            showAutoHiddenIsland("manual");
    }

    function showIslandWindow() {
        showAutoHiddenIsland("manual");
    }

    function hideIslandWindow() {
        autoHidePointerInside = false;
        hideAutoHiddenIsland(false);
    }

    function toggleIslandWindow() {
        toggleAutoHiddenIsland();
    }

    function refreshAutoHideWindow() {
        if (autoHideEnabled)
            scheduleAutoHide();
        else
            showAutoHiddenIsland("manual");
    }

    function beginOverviewOpening() {
        if (!overviewPreparing) return;
        if (overviewLoader.status !== Loader.Ready || !overviewVisualReady) return;
        overviewPreloading = false;
        overviewPhase = "opening";
        overviewRevealTimer.restart();
    }

    function prepareOverview() {
        if (compositorIsNiri) return;
        if (overviewPhase !== "closed") return;
        overviewUnloadGraceTimer.stop();
        overviewPreloading = true;
        overviewPreloadExpireTimer.restart();
    }

    function cancelPreparedOverview() {
        if (compositorIsNiri) return;
        if (overviewPhase !== "closed") return;
        overviewPreloadExpireTimer.stop();
        overviewPreloading = false;
    }

    function openOverview() {
        if (compositorIsNiri)
            return;
        if (overviewPhase !== "closed") return;
        overviewUnloadGraceTimer.stop();
        overviewPreloadExpireTimer.stop();
        overviewPreloading = true;
        overviewPhase = "preparing";
        if (overviewLoader.status === Loader.Ready) {
            beginOverviewOpening();
        }
    }

    function closeOverview() {
        if (compositorIsNiri)
            return;
        if (!overviewMounted) return;
        if (overviewLoader.status === Loader.Ready)
            overviewUnloadGraceTimer.restart();
        overviewRevealTimer.stop();
        overviewPreloadExpireTimer.stop();
        islandContainer.restoreRestingCapsule(true);
        overviewPreloading = false;
        overviewPhase = "closed";
    }

    function closeOverviewEverywhere() {
        if (shellRootController && shellRootController.closeOverviewAll) {
            shellRootController.closeOverviewAll();
            return;
        }

        closeOverview();
    }

    function setConnectivityDetailVisible(kind, open) {
        const nextOpen = !!open;

        if (kind === "wifi") {
            if (nextOpen) {
                wifiConnectivityDetailCleanupTimer.stop();
                wifiConnectivityDetailMounted = true;
                wifiConnectivityDetailOpen = true;
            } else {
                if (!wifiConnectivityDetailMounted && !wifiConnectivityDetailOpen)
                    return;
                wifiConnectivityDetailOpen = false;
                wifiConnectivityDetailCleanupTimer.restart();
            }
            return;
        }

        if (kind === "power") {
            if (nextOpen) {
                powerConnectivityDetailCleanupTimer.stop();
                powerConnectivityDetailMounted = true;
                powerConnectivityDetailOpen = true;
            } else {
                if (!powerConnectivityDetailMounted && !powerConnectivityDetailOpen)
                    return;
                powerConnectivityDetailOpen = false;
                powerConnectivityDetailCleanupTimer.restart();
            }
            return;
        }

        if (kind === "bluetooth") {
            if (nextOpen) {
                bluetoothConnectivityDetailCleanupTimer.stop();
                bluetoothConnectivityDetailMounted = true;
                bluetoothConnectivityDetailOpen = true;
            } else {
                if (!bluetoothConnectivityDetailMounted && !bluetoothConnectivityDetailOpen)
                    return;
                bluetoothConnectivityDetailOpen = false;
                bluetoothConnectivityDetailCleanupTimer.restart();
            }
        }
    }

    function closeAllConnectivityDetails() {
        setConnectivityDetailVisible("wifi", false);
        setConnectivityDetailVisible("bluetooth", false);
        setConnectivityDetailVisible("power", false);
    }

    function openOverviewEverywhere() {
        if (shellRootController && shellRootController.openOverviewAll) {
            shellRootController.openOverviewAll();
            return;
        }

        openOverview();
    }

    function prepareOverviewEverywhere() {
        if (shellRootController && shellRootController.prepareOverviewAll) {
            shellRootController.prepareOverviewAll();
            return;
        }

        prepareOverview();
    }

    function cancelPreparedOverviewEverywhere() {
        if (shellRootController && shellRootController.cancelPreparedOverviewAll) {
            shellRootController.cancelPreparedOverviewAll();
            return;
        }

        cancelPreparedOverview();
    }

    function toggleOverviewEverywhere() {
        if (compositorIsNiri)
            return;

        if (shellRootController && shellRootController.toggleOverviewAll) {
            shellRootController.toggleOverviewAll();
            return;
        }

        if (overviewMounted)
            closeOverviewEverywhere();
        else
            openOverviewEverywhere();
    }

    function prewarmWallpaperCache() {
        overviewWallpaperCache.prewarm();
    }

    function handleWallpaperApplySucceeded(filePath) {
        wallpaperPickerActiveWallpaper = filePath;
        if (shellRootController && shellRootController.refreshOverviewWallpaperCaches)
            shellRootController.refreshOverviewWallpaperCaches(filePath);
        else
            prewarmWallpaperCache();
    }

    function showNotification(appName, summary, body) {
        islandContainer.showNotificationCapsule(appName, summary, body);
    }

    function showClockWindow() {
        islandContainer.showTimeCapsule();
        showAutoHiddenIsland("manual");
        scheduleAutoHide();
    }
    function showCustomInfoWindow() {
        islandContainer.showCustomCapsule();
        showAutoHiddenIsland("manual");
        scheduleAutoHide();
    }
    function showLyricsWindow() {
        islandContainer.showLyricsCapsule();
        showAutoHiddenIsland("manual");
        scheduleAutoHide();
    }

    function swipeRightWindow() {
        if (islandContainer.restingState === "lyrics")
            islandContainer.showTimeCapsule();
        else if (islandContainer.restingState === "normal") {
            if (islandContainer.hasCustomLeftItems)
                islandContainer.showCustomCapsule();
            else
                islandContainer.showLyricsCapsule();
        }
        else
            islandContainer.showLyricsCapsule();

        showAutoHiddenIsland("manual");
        scheduleAutoHide();
    }

    function swipeLeftWindow() {
        if (islandContainer.restingState === "custom")
            islandContainer.showTimeCapsule();
        else if (islandContainer.restingState === "normal")
            islandContainer.showLyricsCapsule();
        else if (islandContainer.hasCustomLeftItems)
            islandContainer.showCustomCapsule();
        else
            islandContainer.showTimeCapsule();

        showAutoHiddenIsland("manual");
        scheduleAutoHide();
    }

    function togglePlayerWindow() {
        if (islandContainer.islandState === "expanded")
            islandContainer.smartRestoreState();
        else
            islandContainer.showExpandedPlayer(false);
    }

    function showTimerWindow() {
        islandContainer.showExpandedTimerPage();
    }

    function toggleControlCenterWindow() {
        if (islandContainer.islandState === "control_center")
            islandContainer.smartRestoreState();
        else {
            islandContainer.showControlCenter();
            if (controlCenterLoader.item)
                controlCenterLoader.item.powerViewActive = false;
        }
    }

    function togglePowerMenuWindow() {
        if (islandContainer.islandState === "control_center"
                && controlCenterLoader.item
                && controlCenterLoader.item.powerViewActive) {
            islandContainer.smartRestoreState();
            return;
        }

        islandContainer.showControlCenter();
        if (controlCenterLoader.item)
            controlCenterLoader.item.powerViewActive = true;
    }

    function toggleNotificationCenterWindow() {
        if (islandContainer.islandState === "notification_center")
            islandContainer.smartRestoreState();
        else
            islandContainer.showNotificationCenter();
    }

    function toggleWallpaperPickerWindow() {
        if (islandContainer.islandState === "wallpaper_picker")
            islandContainer.smartRestoreState();
        else
            islandContainer.showWallpaperPicker();
    }

    function toggleApplicationLauncherWindow() {
        if (islandContainer.islandState === "application_launcher")
            islandContainer.smartRestoreState();
        else
            islandContainer.showApplicationLauncher();
    }

    function toggleFileShelfWindow() {
        if (islandContainer.islandState === "expanded" && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0)
            islandContainer.smartRestoreState();
        else
            islandContainer.showExpandedPlayer(false, 0);
    }

    function toggleClipboardWindow() {
        if (islandContainer.islandState === "clipboard")
            islandContainer.smartRestoreState();
        else
            islandContainer.showClipboard();
    }

    function showClipboardWindow() {
        islandContainer.showClipboard();
    }

    function closeClipboardWindow() {
        if (islandContainer.islandState === "clipboard")
            islandContainer.smartRestoreState();
    }

    function toggleWeatherWindow() {
        if (islandContainer.islandState === "weather")
            islandContainer.smartRestoreState();
        else
            islandContainer.showWeather();
    }

    function showWeatherWindow() {
        islandContainer.showWeather();
    }

    function closeWeatherWindow() {
        if (islandContainer.islandState === "weather")
            islandContainer.smartRestoreState();
    }

    function toggleCalendarWindow() {
        if (islandContainer.islandState === "calendar")
            islandContainer.smartRestoreState();
        else
            islandContainer.showCalendar();
    }

    function showCalendarWindow() {
        islandContainer.showCalendar();
    }

    function closeCalendarWindow() {
        if (islandContainer.islandState === "calendar")
            islandContainer.smartRestoreState();
    }

    onOverviewVisibleChanged: {
        if (overviewVisible && monitorFocused) overviewFocusTimer.restart();
        if (overviewVisible)
            showAutoHiddenIsland("state");
        else
            scheduleAutoHide();
    }
    onConnectivityPromptActiveChanged: {
        if (connectivityPromptActive && monitorFocused)
            connectivityPromptFocusTimer.restart();
        if (connectivityPromptActive)
            showAutoHiddenIsland("state");
        else
            scheduleAutoHide();
    }
    onAutoHideEnabledChanged: {
        if (autoHideEnabled)
            scheduleAutoHide();
        else
            showAutoHiddenIsland("manual");
    }
    onAutoHideCanHideNowChanged: {
        if (autoHideCanHideNow)
            scheduleAutoHide();
        else
            showAutoHiddenIsland("state");
    }
    onHoverExpandEnabledChanged: {
        if (!hoverExpandEnabled) {
            hoverExpandDelayTimer.stop();
            hoverCollapseDelayTimer.stop();
            if (islandContainer.hoverExpandedActive) {
                islandContainer.hoverExpandedActive = false;
                islandContainer.smartRestoreState();
            }
        }
    }
    onOverviewVisualReadyChanged: {
        if (overviewVisualReady) beginOverviewOpening();
    }
    onOverviewContentVisibleChanged: {
        if (overviewContentVisible && monitorFocused)
            overviewFocusTimer.restart();
    }
    onMonitorFocusedChanged: {
        if (overviewVisible && monitorFocused) overviewFocusTimer.restart();
        if (connectivityPromptActive && monitorFocused) connectivityPromptFocusTimer.restart();
    }

    Timer {
        id: overviewFocusTimer
        interval: 0
        repeat: false
        onTriggered: root.focusOverview()
    }

    Timer {
        id: connectivityPromptFocusTimer
        interval: 0
        repeat: false
        onTriggered: islandContainer.forceActiveFocus()
    }

    Timer {
        id: expandedPlayerFocusTimer
        interval: 0
        repeat: false
        onTriggered: root.focusExpandedPlayer()
    }

    Timer {
        id: windowShrinkTimer
        interval: 1000
        repeat: false
        onTriggered: root.retainedWindowHeight = root.requestedWindowHeight
    }

    Timer {
        id: autoHideHideTimer
        interval: Math.max(100, Math.min(10000, userConfig.islandAutoHideDelayMs))
        repeat: false
        onTriggered: root.hideAutoHiddenIsland(false)
    }

    function focusWallpaperPicker() {
        islandContainer.forceActiveFocus();
        if (wallpaperPickerLoader.item && wallpaperPickerLoader.item.grabKeyboardFocus)
            wallpaperPickerLoader.item.grabKeyboardFocus();
    }

    function focusOverview() {
        islandContainer.forceActiveFocus();
        const view = islandContainer.overviewView;
        if (view && view.grabKeyboardFocus)
            view.grabKeyboardFocus();
    }

    function focusExpandedPlayer() {
        if (expandedPlayerLoader.item && expandedPlayerLoader.item.grabKeyboardFocus)
            expandedPlayerLoader.item.grabKeyboardFocus();
    }

    function focusApplicationLauncher() {
        islandContainer.forceActiveFocus();
        if (applicationLauncherLoader.item && applicationLauncherLoader.item.grabKeyboardFocus)
            applicationLauncherLoader.item.grabKeyboardFocus();
    }

    function focusFileShelf() {
        islandContainer.forceActiveFocus();
        if (fileShelfLoader.item && fileShelfLoader.item.grabKeyboardFocus)
            fileShelfLoader.item.grabKeyboardFocus();
    }

    function focusClipboard() {
        islandContainer.forceActiveFocus();
        if (clipboardLoader.item && clipboardLoader.item.grabKeyboardFocus)
            clipboardLoader.item.grabKeyboardFocus();
    }

    function dragCarriesFiles(dragEvent) {
        if (!dragEvent)
            return false;
        if (dragEvent.hasUrls || dragEvent.hasText)
            return true;

        const formats = dragEvent.formats || [];
        return formats.indexOf("text/uri-list") >= 0
            || formats.indexOf("x-special/gnome-copied-files") >= 0
            || formats.indexOf("application/x-tide-island-shelf-item") >= 0
            || formats.indexOf("text/plain") >= 0
            || formats.indexOf("text/plain;charset=utf-8") >= 0
            || formats.indexOf("UTF8_STRING") >= 0;
    }

    function addFilesFromDrop(dropEvent) {
        if (!dropEvent)
            return 0;

        const formats = dropEvent.formats || [];

        // If the drag originated internally from Tide Island's own file shelf, do not re-add or create text file
        if (formats.indexOf("application/x-tide-island-shelf-item") >= 0)
            return 0;

        const hasFilePayload = Boolean(dropEvent.hasUrls && dropEvent.urls && dropEvent.urls.length > 0)
            || formats.indexOf("text/uri-list") >= 0
            || formats.indexOf("x-special/gnome-copied-files") >= 0;

        let added = 0;
        if (dropEvent.hasUrls)
            added += FileShelf.addUrls(dropEvent.urls);

        if (added === 0 && formats.indexOf("text/uri-list") >= 0)
            added += FileShelf.addUriList(dropEvent.getDataAsString("text/uri-list"));
        if (added === 0 && formats.indexOf("x-special/gnome-copied-files") >= 0)
            added += FileShelf.addUriList(dropEvent.getDataAsString("x-special/gnome-copied-files"));

        // If the drop carried files or file URIs, never fall through to creating a text snippet file
        if (hasFilePayload)
            return added;

        if (added === 0) {
            let text = "";
            if (formats.indexOf("text/plain;charset=utf-8") >= 0)
                text = dropEvent.getDataAsString("text/plain;charset=utf-8");
            else if (formats.indexOf("text/plain") >= 0)
                text = dropEvent.getDataAsString("text/plain");
            else if (formats.indexOf("UTF8_STRING") >= 0)
                text = dropEvent.getDataAsString("UTF8_STRING");
            else if (dropEvent.hasText && dropEvent.text)
                text = dropEvent.text;

            const trimmed = text ? text.trim() : "";
            if (trimmed.length > 0) {
                // If the plain text is an Obsidian URI, wikilink, or path that resolves to a file, add it
                const resolved = FileShelf.resolveToFilePath(trimmed);
                if (resolved && resolved.length > 0) {
                    const fileAdded = FileShelf.addUrls([resolved]);
                    if (fileAdded > 0)
                        return fileAdded;
                    return 0;
                }
                // If the plain text is a file URL or path, try adding as file; do not create text file
                if (trimmed.startsWith("file://") || (trimmed.startsWith("/") && !trimmed.includes("\n"))) {
                    const fileAdded = FileShelf.addUrls([trimmed]);
                    if (fileAdded > 0)
                        return fileAdded;
                    return 0;
                }
                added += FileShelf.addTextSnippet(trimmed);
            }
        }
        return added;
    }

    Timer {
        id: overviewRevealTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.overviewPhase === "opening") root.overviewPhase = "open";
        }
    }

    Timer {
        id: overviewPreloadExpireTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.overviewPhase === "closed")
                root.overviewPreloading = false;
        }
    }

    Timer {
        id: overviewUnloadGraceTimer
        interval: 260
        repeat: false
    }

    Timer {
        id: overlayUnloadGraceTimer
        interval: 260
        repeat: false
    }

    Timer {
        id: wifiConnectivityDetailCleanupTimer
        interval: root.connectivityDetailAnimationDuration
        repeat: false
        onTriggered: root.wifiConnectivityDetailMounted = false
    }

    Timer {
        id: bluetoothConnectivityDetailCleanupTimer
        interval: root.connectivityDetailAnimationDuration
        repeat: false
        onTriggered: root.bluetoothConnectivityDetailMounted = false
    }

    Timer {
        id: powerConnectivityDetailCleanupTimer
        interval: root.connectivityDetailAnimationDuration
        repeat: false
        onTriggered: root.powerConnectivityDetailMounted = false
    }

    OverviewWallpaperCacheController {
        id: overviewWallpaperCache

        active: root.overviewLoaderActive
        wallpaperPath: userConfig.wallpaperCustomCommandEnabled === true && root.wallpaperPickerActiveWallpaper !== ""
            ? root.wallpaperPickerActiveWallpaper
            : userConfig.wallpaperPath
        hyprMonitor: root.hyprMonitor
        screenObject: root.screen
    }

    IslandClock {
        id: timeObj
        clockFormat: userConfig.clockFormat
    }

    // --- 灵动岛主容器与全局状态 ---
    FocusScope {
        id: islandContainer
        anchors.fill: parent
        focus: controlCenterLayerVisible
            || wallpaperPickerLayerVisible
            || applicationLauncherLayerVisible
            || fileShelfLayerVisible
            || clipboardLayerVisible
            || weatherLayerVisible
            || calendarLayerVisible
            || expandedPlayerKeyboardFocusRequested
            || (root.monitorFocused && (root.overviewVisible || root.connectivityPromptActive))
            || islandState === "widget_library"

        property string islandState: "normal"
        property string splitIcon: root.defaultSplitIcon
        property real osdProgress: -1.0
        property bool osdProgressAnimationEnabled: true
        property string osdCustomText: ""
        property int currentWs: root.currentMonitorWorkspaceId > 0 ? root.currentMonitorWorkspaceId : 1
        readonly property int batteryCapacity: systemState.batteryCapacity
        readonly property bool isCharging: systemState.isCharging
        readonly property real currentVolume: systemState.currentVolume
        readonly property bool isMuted: systemState.isMuted
        readonly property real currentBrightness: systemState.currentBrightness
        readonly property real currentCpuUsage: systemState.currentCpuUsage
        readonly property real currentRamUsage: systemState.currentRamUsage
        property string notificationAppName: ""
        property string notificationSummary: ""
        property string notificationBody: ""
        property bool notificationExpanded: false
        property bool isEmergencyAlert: false
        property real customCapsuleWidth: userConfig.islandWidth
        property real lyricsCapsuleWidth: userConfig.islandWidth
        property string transientCapsuleIcon: ""
        property real transientCapsuleProgress: -1.0
        property string transientCapsuleText: ""
        property string restingState: normalizeRestingState(userConfig.dynamicIslandRestingState)
        property string workspaceOriginSide: "none"
        property string splitOriginSide: "none"
        property var bluetoothExpandedDevice: null
        property var notificationHistoryModel: ListModel {}
        readonly property var cavaLevels: systemState.cavaLevels
        property real swipeTransitionProgress: 0
        property bool expandedByPlayerAutoOpen: false
        property bool sideSwipeSettling: false
        property bool sideSwipeDragging: false
        property bool hoverExpandedActive: false
        property bool expandedPlayerKeyboardFocusRequested: false
        property bool openTimerPageWhenExpanded: false
        property int targetExpandedPage: 0
        property int rememberedPlayerPage: {
            const exp = (userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.expanded) ? userConfig.widgetLayouts.expanded : null;
            return (exp && exp.activePageIndex !== undefined) ? exp.activePageIndex : 0;
        }
        property int timerSelectedHours: 0
        property int timerSelectedMinutes: 5
        property int timerTotalSeconds: 300
        property int timerRemainingSeconds: 0
        property bool timerRunning: false
        property bool timerActive: false
        property bool timerCompletionAnimating: false
        property real timerCompletionPulse: 0
        property real timerCompletionFlash: 0
        property bool fileShelfOpenedManually: false
        property int preFileShelfPage: 0
        readonly property int defaultAutoHideInterval: 1250
        readonly property int notificationAutoHideInterval: 4200
        readonly property int bluetoothExpandedAutoHideInterval: 2500
        readonly property int swipeAnimationDuration: (userConfig && userConfig.swipeAnimationDuration > 0)
            ? userConfig.swipeAnimationDuration : 220
        readonly property bool showsMediaInNormal: restingState === "lyrics"
            || (restingState === "normal" && !!currentTrack)
            || (restingState === "custom" && !hasCustomLeftItems && !!currentTrack)
        readonly property bool fileShelfLayerInteractive: !root.overviewVisible
            && (islandState === "file_shelf" || islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool clipboardLayerInteractive: !root.overviewVisible
            && (islandState === "clipboard" || islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool weatherLayerInteractive: !root.overviewVisible
            && (islandState === "weather" || islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool calendarLayerInteractive: !root.overviewVisible
            && (islandState === "calendar" || islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool fileShelfOverlayActive: fileShelfLayerInteractive && fileShelfLoader.item && fileShelfLoader.item.hasVisibleCards
        readonly property bool fileShelfAcceptingDrop: islandFileDropArea.containsDrag
            && !root.overviewVisible
            && (islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property real timerProgress: timerActive && timerTotalSeconds > 0
            ? Math.max(0, Math.min(1, timerRemainingSeconds / timerTotalSeconds))
            : 0
        readonly property bool timerBubbleWanted: (timerActive && timerRemainingSeconds > 0 || timerCompletionAnimating)
            && !root.overviewVisible
            && (islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool fileShelfBubbleWanted: FileShelf.count > 0
            && !root.overviewVisible
            && (islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool fileShelfCanAutoOpen: !root.overviewVisible
            && (islandState === "normal" || islandState === "lyrics" || islandState === "custom")
        readonly property bool blocksTransientSplit: islandState === "expanded"
            || islandState === "bluetooth_expanded"
            || islandState === "control_center"
            || islandState === "notification"
            || islandState === "wallpaper_picker"
            || islandState === "application_launcher"
            || islandState === "file_shelf"
            || islandState === "clipboard"
            || islandState === "weather"
            || islandState === "calendar"
        readonly property bool splitShowsProgress: islandState === "split" && osdProgress >= 0
        readonly property bool splitShowsText: islandState === "split" && osdProgress < 0 && osdCustomText !== ""
        readonly property bool splitShowsIconOnly: islandState === "split" && osdProgress < 0 && osdCustomText === ""
        readonly property bool splitUsesExtendedLayout: splitShowsProgress || splitShowsText
        readonly property real splitCapsuleWidth: Math.max(userConfig.notchClosedWidth + 95, 280)
        readonly property bool canShowSideSwipe: userConfig.notchMode !== "circle"
            && (islandState === "custom"
                || islandState === "lyrics"
                || (islandState === "long_capsule" && workspaceOriginSide === "none"))
        readonly property real rightSwipeProgress: Math.max(0, swipeTransitionProgress)
        readonly property var customLeftItems: systemState.customLeftItems
        readonly property bool hasCustomLeftItems: systemState.hasCustomLeftItems
        readonly property bool customSwipeVisible: !root.overviewVisible
            && hasCustomLeftItems
            && (
                capsuleMouseArea.sideSwipeInteractive
                ? swipeTransitionProgress < 0
                : (
                    islandState === "custom"
                    || (islandState === "split" && splitOriginSide === "left")
                    || (islandState === "long_capsule"
                        && (workspaceOriginSide === "left" || swipeTransitionProgress < 0))
                )
            )
        readonly property bool lyricsSwipeVisible: !root.overviewVisible && (
            capsuleMouseArea.sideSwipeInteractive
            ? swipeTransitionProgress > 0.01
            : (
                islandState === "lyrics"
                || (islandState === "split" && splitOriginSide === "right")
                || (islandState === "long_capsule"
                    && (workspaceOriginSide === "right" || swipeTransitionProgress > 0))
            )
        )
        readonly property bool expandedLayerVisible: !root.overviewVisible && islandState === "expanded"
        readonly property bool bluetoothExpandedLayerVisible: !root.overviewVisible && islandState === "bluetooth_expanded"
        readonly property bool notificationLayerVisible: !root.overviewVisible && islandState === "notification"
        property string preNotificationIslandState: "normal"
        property int preNotificationMinimumPage: -1
        property int preNotificationCirclePage: -1
        property int targetMinimumPageOnClose: -1
        property int targetCirclePageOnClose: -1
        readonly property bool controlCenterLayerVisible: !root.overviewVisible && islandState === "control_center"
        readonly property bool notificationCenterLayerVisible: !root.overviewVisible && islandState === "notification_center"
        readonly property bool widgetLibraryLayerVisible: !root.overviewVisible && islandState === "widget_library"
        readonly property bool wallpaperPickerLayerVisible: !root.overviewVisible && islandState === "wallpaper_picker"
        readonly property bool applicationLauncherLayerVisible: !root.overviewVisible && islandState === "application_launcher"
        readonly property bool fileShelfLayerVisible: !root.overviewVisible && islandState === "file_shelf"
        readonly property bool clipboardLayerVisible: !root.overviewVisible && islandState === "clipboard"
        readonly property bool weatherLayerVisible: !root.overviewVisible && islandState === "weather"
        readonly property bool calendarLayerVisible: !root.overviewVisible && islandState === "calendar"
        readonly property var activePlayer: mediaController.activePlayer
        readonly property string lyricsDisplayText: mediaController.displayText
        readonly property string currentTrack: mediaController.currentTrack
        readonly property string currentArtist: mediaController.currentArtist
        readonly property string currentArtUrl: mediaController.currentArtUrl
        readonly property real trackProgress: mediaController.trackProgress
        readonly property string timePlayed: mediaController.timePlayed
        readonly property string timeTotal: mediaController.timeTotal
        readonly property bool screenRecordingActive: root.screenRecordingActive
        readonly property var bluetoothDevices: bluetoothConnectionTracker.devices
        readonly property var overviewView: overviewLoader.item && overviewLoader.item.overviewView
            ? overviewLoader.item.overviewView
            : null

        property string previousIslandState: "normal"
        property bool contentRevealed: false
        property bool closedContentRevealed: true

        // --- Morph-locked content choreography ---
        // Content opacity/scale are pure functions of capsuleMorph.transitionProgress
        // (0 → 1 geometric progress of the current expand/collapse/switch), so the
        // reveal stays frame-locked to the border instead of drifting on timers.
        // Outgoing content clears before incoming content starts (no double exposure).
        readonly property real morphProgress: capsuleMorph.transitionProgress
        readonly property real expandedRevealStart: 0.35
        readonly property real outgoingFadeEnd: 0.22
        property string outgoingContentState: ""
        property real outgoingContentStartOpacity: 1.0

        function smoothRamp(edge0, edge1, x) {
            const t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)));
            return t * t * (3 - 2 * t);
        }

        readonly property real incomingContentReveal: smoothRamp(expandedRevealStart, 1.0, morphProgress)
        readonly property real outgoingContentOpacity: outgoingContentStartOpacity * (1.0 - smoothRamp(0.0, outgoingFadeEnd, morphProgress))
        readonly property real closedContentReveal: smoothRamp(0.45, 1.0, morphProgress)
        // True from the start of an expanded → closed collapse until the capsule settles.
        property bool collapseInFlight: false
        // Opacity the closed content had when the current collapse began (non-zero
        // when a collapse interrupts an expand), so the fade-in resumes instead of
        // dropping to 0 first.
        property real closedIncomingStartOpacity: 0.0
        // Closed state being left by an in-flight closed → expanded morph. Its
        // content fades out over the first part of the morph, like expanded panels.
        property string closedOutgoingState: ""
        property real closedOutgoingStartOpacity: 1.0
        readonly property real closedOutgoingOpacity: closedOutgoingStartOpacity * (1.0 - smoothRamp(0.0, outgoingFadeEnd, morphProgress))
        // Overshoot is reserved for opening from a closed state; panel swaps,
        // page resizes and closed-state width changes settle without bounce.
        property bool expandBounce: false
        readonly property real closedContentFactor: collapseInFlight
            ? closedIncomingStartOpacity + (1.0 - closedIncomingStartOpacity) * closedContentReveal
            : 1.0

        // Opacity for a closed-state layer. `restingOpacity` is what the layer shows
        // at rest; `visibleStates` lists the closed states the layer is shown in.
        function closedLayerOpacity(restingOpacity, visibleStates) {
            if (closedOutgoingState !== "" && visibleStates.indexOf(closedOutgoingState) >= 0)
                return closedOutgoingOpacity;
            return restingOpacity;
        }
        readonly property bool closedLayerMorphDriven: collapseInFlight || closedOutgoingState !== ""

        function expandedContentOpacity(layerVisible, stateName) {
            if (layerVisible)
                return incomingContentReveal;
            return stateName === outgoingContentState ? outgoingContentOpacity : 0.0;
        }

        // Keeps a layer mounted while it fades out. previousIslandState still names
        // the old state until onIslandStateChanged finishes, which closes the gap
        // before outgoingContentState is assigned (avoids an unload/reload blip).
        function isContentOutgoing(stateName) {
            return outgoingContentState === stateName
                || (previousIslandState === stateName && islandState !== stateName);
        }

        function expandedContentScale(layerVisible) {
            return layerVisible ? 0.94 + 0.06 * incomingContentReveal : 1.0;
        }

        readonly property bool isExpandedState: islandState === "expanded"
            || islandState === "bluetooth_expanded"
            || islandState === "control_center"
            || islandState === "notification_center"
            || islandState === "wallpaper_picker"
            || islandState === "application_launcher"
            || islandState === "widget_library"
            || islandState === "file_shelf"
            || islandState === "clipboard"
            || islandState === "weather"
            || islandState === "calendar"

        readonly property bool isClosedState: islandState === "normal"
            || islandState === "custom"
            || islandState === "lyrics"

        // --- Panel pre-warming ---
        // Building a panel on the first frame of a morph is the classic cause of a
        // first-open hitch. Heavy panels are therefore instantiated one at a time
        // while the island is idle (closed and not animating) and then stay
        // resident, hidden and disabled. The panels gate their own work (scans,
        // processes, focus) on showCondition, so a resident panel costs memory but
        // not CPU. The file shelf and widget library are deliberately excluded:
        // the shelf type is already warm inside the expanded player and a hidden
        // instance would intercept drops; the library instantiates every widget
        // preview, which would keep their timers running in the background.
        Timer {
            id: panelPrewarmTimer
            interval: 300
            repeat: true
            property int nextIndex: 0
            readonly property var queue: [
                controlCenterLoader,
                notificationCenterLoader,
                bluetoothExpandedLoader,
                calendarLoader,
                weatherLoader,
                clipboardLoader,
                applicationLauncherLoader,
                wallpaperPickerLoader
            ]
            // Starts after the expanded player has warmed, i.e. once startup work
            // is done.
            running: expandedPlayerLoader.warm && nextIndex < queue.length
            onTriggered: {
                if (capsuleMorph.running || !islandContainer.isClosedState || root.overviewVisible)
                    return;
                while (nextIndex < queue.length) {
                    const loader = queue[nextIndex++];
                    if (loader && !loader.warm) {
                        loader.warm = true;
                        return;
                    }
                }
            }
        }

        function checkMorphSettled() {
            if (!mainCapsule.isMorphing)
                handleMorphSettled();
        }

        function handleMorphSettled() {
            outgoingContentState = "";
            collapseInFlight = false;
            closedIncomingStartOpacity = 0.0;
            closedOutgoingState = "";
            expandBounce = false;
            if (isExpandedState) {
                contentRevealed = true;
                closedContentRevealed = false;
            } else if (isClosedState) {
                contentRevealed = false;
                closedContentRevealed = true;
                dynamicResizeEngine.updateRequestedSizes(true);
            } else {
                contentRevealed = true;
                closedContentRevealed = false;
            }
        }

        onIslandStateChanged: {
            const wasExpanded = previousIslandState === "expanded"
                || previousIslandState === "bluetooth_expanded"
                || previousIslandState === "control_center"
                || previousIslandState === "notification_center"
                || previousIslandState === "wallpaper_picker"
                || previousIslandState === "application_launcher"
                || previousIslandState === "widget_library"
                || previousIslandState === "file_shelf"
                || previousIslandState === "clipboard"
                || previousIslandState === "weather"
                || previousIslandState === "calendar";

            if (wasExpanded && previousIslandState !== islandState) {
                // Fade the outgoing layer from wherever it is now, so an interrupted
                // reveal never flashes back to full opacity.
                outgoingContentStartOpacity = incomingContentReveal;
                outgoingContentState = previousIslandState;
            }

            expandBounce = isExpandedState && !wasExpanded;

            if (isExpandedState && !wasExpanded) {
                // Closed content fades out from its current opacity on the morph
                // clock. Captured before collapseInFlight is cleared so a re-expand
                // during a collapse continues from the partially revealed value.
                const closedWasShowing = closedContentRevealed
                    && Math.abs(swipeTransitionProgress) < 0.01;
                const closedStartOpacity = closedOutgoingState !== ""
                    ? closedOutgoingOpacity
                    : (closedWasShowing ? closedContentFactor : 0.0);
                closedOutgoingStartOpacity = closedStartOpacity;
                closedOutgoingState = previousIslandState;
                collapseInFlight = false;
                closedIncomingStartOpacity = 0.0;
                contentRevealed = true;
                closedContentRevealed = false;
                if (expandedLayerVisible && expandedPlayerLoader.item) {
                    expandedPlayerLoader.syncExpandedState();
                }
                capsuleMorph.markOrigin();
            } else if (!isExpandedState && wasExpanded) {
                // A collapse that interrupts an expand resumes the closed content
                // from its current opacity instead of restarting at 0.
                const closedStartOpacity = closedOutgoingState !== "" ? closedOutgoingOpacity : 0.0;
                capsuleMorph.markOrigin();
                closedIncomingStartOpacity = closedStartOpacity;
                collapseInFlight = true;
                closedOutgoingState = "";
                contentRevealed = false;
                closedContentRevealed = true;
            } else if (isExpandedState && wasExpanded && previousIslandState !== islandState) {
                contentRevealed = true;
                capsuleMorph.markOrigin();
            }

            if (PerfProbe.enabled && previousIslandState !== islandState)
                PerfProbe.annotate(root.perfMorphSpanId, previousIslandState + "→" + islandState);

            if (previousIslandState !== "normal" && islandState === "normal") {
                overlayUnloadGraceTimer.restart();
            }
            previousIslandState = islandState;
        }

        onExpandedLayerVisibleChanged: {
            if (!expandedLayerVisible)
                expandedPlayerKeyboardFocusRequested = false;
        }

        onControlCenterLayerVisibleChanged: {
            if (!controlCenterLayerVisible) {
                if (controlCenterLoader.item)
                    controlCenterLoader.item.closeConnectivityPanels();
                else
                    root.closeAllConnectivityDetails();
            }
        }

        onFileShelfLayerVisibleChanged: {
            if (!fileShelfLayerVisible)
                fileShelfOpenedManually = false;
        }

        onCustomLeftItemsChanged: {
            if (restingState === "custom" && !hasCustomLeftItems) {
                restingState = "normal";

                if (islandState === "custom"
                        || (islandState === "split" && splitOriginSide === "left")
                        || (islandState === "long_capsule" && workspaceOriginSide === "left")) {
                    restoreRestingCapsule(true);
                } else {
                    applyRestingVisuals();
                }
            } else if (restingState === "custom") {
                syncCustomCapsuleWidth();
            }
        }

        Connections {
            target: userConfig

            function onNotchModeChanged() {
                if (userConfig.notchMode === "circle") {
                    islandContainer.restingState = "normal";
                    if (islandContainer.islandState !== "expanded"
                            && islandContainer.islandState !== "bluetooth_expanded"
                            && islandContainer.islandState !== "control_center"
                            && islandContainer.islandState !== "notification_center"
                            && islandContainer.islandState !== "wallpaper_picker"
                            && islandContainer.islandState !== "application_launcher"
                            && islandContainer.islandState !== "widget_library"
                            && islandContainer.islandState !== "file_shelf"
                            && islandContainer.islandState !== "notification") {
                        islandContainer.islandState = "normal";
                        mainCapsule.displayedWidth = userConfig.notchCircleClosedSize;
                    }
                } else {
                    if (islandContainer.islandState === "normal") {
                        mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                    }
                }
            }
        }

        Connections {
            target: LocalSend

            function onFileSent(filePath) {
                FileShelf.removeFilePath(filePath);
            }

            function onFileReceived(filePath) {
                FileShelf.addUrls([filePath]);
                if (islandContainer.islandState !== "expanded" && islandContainer.islandState !== "file_shelf") {
                    const fileName = String(filePath).split("/").pop();
                    root.showNotification("LocalSend", "File received", fileName);
                }
            }
        }

        IslandMprisController {
            id: mediaController

            expanded: islandContainer.islandState === "expanded"
            clientId: "island-mpris-" + root.screenOutputName
        }

        BluetoothConnectionTracker {
            id: bluetoothConnectionTracker

            onAdapterChanged: islandContainer.bluetoothExpandedDevice = null

            onNewConnection: function(device) {
                islandContainer.showBluetoothExpanded(device);
            }
        }

        IslandSystemState {
            id: systemState

            weatherService: root.weatherService
            configuredLeftSwipeItems: userConfig.dynamicIslandLeftSwipeItems
            timeText: timeObj.currentTime
            dateText: timeObj.currentDateLabel
            currentTrack: islandContainer.currentTrack
            currentArtUrl: islandContainer.currentArtUrl
            currentWorkspace: islandContainer.currentWs
            customSwipeActive: customSwipeLoader.active
            lyricsCavaActive: islandContainer.lyricsSwipeVisible
                && islandContainer.rightSwipeProgress > 0.001

            onTransientRequested: function(icon, progress, text) {
                islandContainer.showTransientCapsule(icon, progress, text);
            }
        }

        CompositorWorkspaceTracker {
            id: workspaceTracker

            compositor: CompositorBackend.compositor
            hyprMonitor: root.hyprMonitor
            hyprMonitorName: root.hyprMonitorName
            outputName: root.compositorOutputName
            monitorFocused: root.monitorFocused

            onWorkspaceSynced: function(workspaceId) {
                islandContainer.currentWs = workspaceId;
            }

            onWorkspaceActivated: function(workspaceId) {
                if (userConfig && !userConfig.workspaceNotificationEnabled) {
                    islandContainer.currentWs = workspaceId;
                    return;
                }

                if (userConfig.islandShowWorkspaceOnAutoHide) {
                    root.showAutoHiddenIsland();
                }

                islandContainer.showWorkspaceCapsule(workspaceId);
            }
        }

        Behavior on osdProgress {
            enabled: islandContainer.osdProgressAnimationEnabled

            SmoothedAnimation { velocity: 1.2; duration: 180; easing.type: Easing.InOutQuad }
        }
        Behavior on swipeTransitionProgress {
            enabled: !islandContainer.sideSwipeDragging && !capsuleMouseArea.sideSwipeInteractive

            NumberAnimation {
                duration: islandContainer.swipeAnimationDuration
                easing.type: Easing.OutCubic
            }
        }

        Keys.onPressed: (event) => {
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
                const pasted = FileShelf.pasteFromClipboard();
                if (pasted > 0) {
                    islandContainer.showExpandedPlayer(false, 0);
                    event.accepted = true;
                    return;
                }
            }

            if (event.key === Qt.Key_Escape) {
                if (root.overviewVisible) {
                    root.closeOverviewEverywhere();
                    event.accepted = true;
                    return;
                }

                if (islandContainer.clipboardLayerVisible) {
                    islandContainer.smartRestoreState();
                    event.accepted = true;
                    return;
                }

                if (islandContainer.weatherLayerVisible) {
                    islandContainer.smartRestoreState();
                    event.accepted = true;
                    return;
                }

                if (islandContainer.calendarLayerVisible) {
                    islandContainer.smartRestoreState();
                    event.accepted = true;
                    return;
                }

                if (islandContainer.expandedLayerVisible) {
                    islandContainer.smartRestoreState();
                    event.accepted = true;
                    return;
                }

                if (islandContainer.controlCenterLayerVisible) {
                    islandContainer.smartRestoreState();
                    event.accepted = true;
                    return;
                }
            }

            if (!root.overviewVisible) return;

            const view = islandContainer.overviewView;
            if (event.key === Qt.Key_H) {
                if (view)
                    view.focusAdjacentWorkspace(0, -1);
                event.accepted = true;
            } else if (event.key === Qt.Key_J) {
                if (view)
                    view.focusAdjacentWorkspace(1, 0);
                event.accepted = true;
            } else if (event.key === Qt.Key_K) {
                if (view)
                    view.focusAdjacentWorkspace(-1, 0);
                event.accepted = true;
            } else if (event.key === Qt.Key_L) {
                if (view)
                    view.focusAdjacentWorkspace(0, 1);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier)) || event.key === Qt.Key_Backtab) {
                if (root.hyprlandIntegration)
                    root.hyprlandIntegration.focusWorkspace("r-1");
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                if (root.hyprlandIntegration)
                    root.hyprlandIntegration.focusWorkspace("r+1");
                event.accepted = true;
            }
        }

        function handleConfiguredClickAction(actionName) {
            switch (actionName) {
            case "":
            case "none":
                return;
            case "toggleExpandedPlayer":
                if (islandState === "expanded") {
                    autoHideTimer.stop();
                    smartRestoreState();
                } else {
                    showExpandedPlayer(false);
                }
                return;
            case "openExpandedPlayer":
                showExpandedPlayer(false);
                return;
            case "closeExpandedPlayer":
                if (islandState === "expanded")
                    smartRestoreState();
                return;
            case "toggleNotificationCenter":
                if (islandState === "notification_center")
                    smartRestoreState();
                else
                    showNotificationCenter();
                return;
            case "openNotificationCenter":
                showNotificationCenter();
                return;
            case "closeNotificationCenter":
                if (islandState === "notification_center")
                    smartRestoreState();
                return;
            case "toggleControlCenter":
            case "toggleWidgetLibrary":
                if (islandState === "widget_library")
                    smartRestoreState();
                else
                    showWidgetLibrary();
                return;
            case "openControlCenter":
            case "openWidgetLibrary":
                showWidgetLibrary();
                return;
            case "closeControlCenter":
            case "closeWidgetLibrary":
                if (islandState === "widget_library")
                    smartRestoreState();
                return;
            case "toggleOverview":
                root.toggleOverviewEverywhere();
                return;
            case "openOverview":
                root.openOverviewEverywhere();
                return;
            case "closeOverview":
                root.closeOverviewEverywhere();
                return;
            case "toggleLyrics":
                if (restingState === "lyrics")
                    showTimeCapsule();
                else
                    showLyricsCapsule();
                return;
            case "showLyrics":
                showLyricsCapsule();
                return;
            case "showTime":
                showTimeCapsule();
                return;
            case "restoreRestingCapsule":
                smartRestoreState();
                return;
            case "toggleClipboard":
                if (islandState === "clipboard")
                    smartRestoreState();
                else
                    showClipboard();
                return;
            case "openClipboard":
            case "showClipboard":
                showClipboard();
                return;
            case "closeClipboard":
                if (islandState === "clipboard")
                    smartRestoreState();
                return;
            case "toggleWeather":
                if (islandState === "weather")
                    smartRestoreState();
                else
                    showWeather();
                return;
            case "openWeather":
            case "showWeather":
                showWeather();
                return;
            case "closeWeather":
                if (islandState === "weather")
                    smartRestoreState();
                return;
            case "toggleCalendar":
                if (islandState === "calendar")
                    smartRestoreState();
                else
                    showCalendar();
                return;
            case "openCalendar":
            case "showCalendar":
                showCalendar();
                return;
            case "closeCalendar":
                if (islandState === "calendar")
                    smartRestoreState();
                return;
            default:
            }
        }

        function executeClickCommand(command) {
            const trimmed = (command || "").trim();
            if (!trimmed) {
                return;
            }
            const lower = trimmed.toLowerCase();
            if (lower === "library" || lower === "openlibrary" || lower === "widget_library" || lower === "openwidgetlibrary") {
                showWidgetLibrary();
                return;
            }
            if (lower === "togglelibrary" || lower === "togglewidgetlibrary") {
                if (islandState === "widget_library")
                    smartRestoreState();
                else
                    showWidgetLibrary();
                return;
            }
            if (lower === "controlcenter" || lower === "opencontrolcenter" || lower === "control_center" || lower === "opencontrol_center") {
                showControlCenter();
                return;
            }
            if (lower === "togglecontrolcenter" || lower === "togglecontrol_center") {
                if (islandState === "control_center")
                    smartRestoreState();
                else
                    showControlCenter();
                return;
            }
            if (lower === "expanded" || lower === "expandedplayer" || lower === "openexpanded" || lower === "openexpandedplayer") {
                showExpandedPlayer(false);
                return;
            }
            if (lower === "toggleexpanded" || lower === "toggleexpandedplayer") {
                if (islandState === "expanded") {
                    autoHideTimer.stop();
                    smartRestoreState();
                } else {
                    showExpandedPlayer(false);
                }
                return;
            }
            if (lower === "notifications" || lower === "notification_center" || lower === "opennotificationcenter") {
                showNotificationCenter();
                return;
            }
            if (lower === "togglenotifications" || lower === "togglenotificationcenter") {
                if (islandState === "notification_center")
                    smartRestoreState();
                else
                    showNotificationCenter();
                return;
            }
            if (lower === "overview" || lower === "openoverview") {
                root.openOverviewEverywhere();
                return;
            }
            if (lower === "toggleoverview") {
                root.toggleOverviewEverywhere();
                return;
            }
            if (lower === "clipboard" || lower === "openclipboard") {
                showClipboard();
                return;
            }
            if (lower === "toggleclipboard") {
                if (islandState === "clipboard")
                    smartRestoreState();
                else
                    showClipboard();
                return;
            }
            if (lower === "weather" || lower === "openweather") {
                showWeather();
                return;
            }
            if (lower === "toggleweather") {
                if (islandState === "weather")
                    smartRestoreState();
                else
                    showWeather();
                return;
            }
            if (lower === "calendar" || lower === "opencalendar") {
                showCalendar();
                return;
            }
            if (lower === "togglecalendar") {
                if (islandState === "calendar")
                    smartRestoreState();
                else
                    showCalendar();
                return;
            }
            if (lower === "power" || lower === "powermenu" || lower === "togglepower" || lower === "togglepowermenu") {
                root.togglePowerMenuWindow();
                return;
            }
            if (lower === "wallpaper" || lower === "wallpaperpicker" || lower === "togglewallpaper" || lower === "togglewallpaperpicker") {
                root.toggleWallpaperPickerWindow();
                return;
            }
            if (lower === "launcher" || lower === "applauncher" || lower === "applicationlauncher" || lower === "togglelauncher" || lower === "toggleapplicationlauncher") {
                root.toggleApplicationLauncherWindow();
                return;
            }
            if (lower === "fileshelf" || lower === "shelf" || lower === "togglefileshelf" || lower === "toggleshelf") {
                root.toggleFileShelfWindow();
                return;
            }
            if (lower === "settings" || lower === "opensettings" || lower === "config") {
                SystemServices.openConfigApp();
                return;
            }
            if (["toggleExpandedPlayer", "openExpandedPlayer", "closeExpandedPlayer",
                 "toggleNotificationCenter", "openNotificationCenter", "closeNotificationCenter",
                 "toggleControlCenter", "toggleWidgetLibrary", "openControlCenter", "openWidgetLibrary",
                 "closeControlCenter", "closeWidgetLibrary", "toggleOverview", "openOverview", "closeOverview",
                 "toggleLyrics", "showLyrics", "showTime", "restoreRestingCapsule",
                 "toggleClipboard", "openClipboard", "closeClipboard", "showClipboard",
                 "toggleWeather", "openWeather", "closeWeather", "showWeather",
                 "toggleCalendar", "openCalendar", "closeCalendar", "showCalendar"].indexOf(trimmed) !== -1) {
                handleConfiguredClickAction(trimmed);
                return;
            }
            SystemServices.executeCommand(trimmed);
        }

        function clamp01(value) {
            return Math.max(0, Math.min(1, value));
        }

        function normalizeRestingState(nextState) {
            if (userConfig.notchMode === "circle") return "normal";
            if (nextState === "lyrics") return "lyrics";
            if (nextState === "custom" && hasCustomLeftItems) return "custom";
            return "normal";
        }

        function restingStateProgress(nextState) {
            switch (normalizeRestingState(nextState)) {
            case "custom":
                return -1;
            case "lyrics":
                return 1;
            default:
                return 0;
            }
        }

        function restingStateSide(nextState) {
            switch (normalizeRestingState(nextState)) {
            case "custom":
                return "left";
            case "lyrics":
                return "right";
            default:
                return "none";
            }
        }

        function swipeRestProgressForState() {
            switch (islandState) {
            case "custom":
                return -1;
            case "lyrics":
                return 1;
            default:
                return 0;
            }
        }

        function currentTransientOriginSide() {
            switch (islandState) {
            case "custom":
                return "left";
            case "lyrics":
                return "right";
            case "long_capsule":
                return workspaceOriginSide;
            case "split":
                return splitOriginSide;
            default:
                return "none";
            }
        }

        function setOsdProgress(nextProgress, animate) {
            osdProgressAnimationReset.stop();
            osdProgressAnimationEnabled = animate;
            osdProgress = nextProgress;
            if (!animate) osdProgressAnimationReset.restart();
        }

        function abortSideTransientMode() {
            sideTransientRestoreTimer.stop();
            workspaceOriginSide = "none";
            splitOriginSide = "none";
        }

        function clearTransientCapsule() {
            setOsdProgress(-1.0, false);
            osdCustomText = "";
            notificationAppName = "";
            notificationSummary = "";
            notificationBody = "";
            notificationExpanded = false;
            bluetoothExpandedDevice = null;
        }

        function cleanNotificationText(text) {
            return String(text === undefined || text === null ? "" : text)
                .replace(/<[^>]*>/g, " ")
                .replace(/&nbsp;/g, " ")
                .replace(/&amp;/g, "&")
                .replace(/&quot;/g, "\"")
                .replace(/&lt;/g, "<")
                .replace(/&gt;/g, ">")
                .replace(/\s+/g, " ")
                .trim();
        }

        function prepareRestingCapsuleGeometry() {
            if (restingState === "custom")
                syncCustomCapsuleWidth();
            if (restingState === "lyrics")
                syncLyricsCapsuleWidth();
        }

        function applyRestingVisuals() {
            prepareRestingCapsuleGeometry();
            swipeTransitionProgress = restingStateProgress(restingState);
        }

        function sideSwipeRestProgressForProgress(progressValue) {
            if (progressValue <= -0.5) return -1;
            if (progressValue >= 0.5) return 1;
            return 0;
        }

        function sideSwipeNormalRestWidth() {
            const clockAllowance = (userConfig && userConfig.minimumAlwaysShowClock && userConfig.notchMode !== "circle") ? 60 : 0;
            return (islandContainer.currentTrack !== ""
                ? Math.round(userConfig.notchClosedWidth + 2 * Math.max(0, userConfig.notchClosedHeight - 12) + 20)
                : userConfig.notchClosedWidth) + clockAllowance;
        }

        function sideSwipeRestWidthForProgress(progressValue) {
            if (progressValue <= -0.5) return customCapsuleWidth;
            if (progressValue >= 0.5) return lyricsCapsuleWidth;
            return sideSwipeNormalRestWidth();
        }

        function customSideSwipeDragDistance() {
            const view = customSwipeLoader.item;
            if (view && view.dragDistance > 0) return view.dragDistance;
            return Math.max(sideSwipeNormalRestWidth(), customCapsuleWidth + 4);
        }

        function lyricsSideSwipeDragDistance() {
            const view = lyricsSwipeLoader.item;
            if (view && view.dragDistance > 0) return view.dragDistance;
            return Math.max(sideSwipeNormalRestWidth(), lyricsCapsuleWidth + 2);
        }

        function sideSwipeDragDistanceForDirection(direction) {
            if (direction === "left") return customSideSwipeDragDistance();
            if (direction === "right") return lyricsSideSwipeDragDistance();
            return sideSwipeNormalRestWidth();
        }

        function advanceSideSwipeProgress(currentProgress, deltaX, swipeAnchorProgress) {
            const anchor = swipeAnchorProgress !== undefined ? swipeAnchorProgress : currentProgress;
            let minProgress = hasCustomLeftItems ? -1 : 0;
            let maxProgress = 1;

            if (anchor <= -0.5) {
                // Starting from Custom: can only move right towards Normal (capped at 0, no skipping to Lyrics)
                maxProgress = 0;
            } else if (anchor >= 0.5) {
                // Starting from Lyrics: can only move left towards Normal (floored at 0, no skipping to Custom)
                minProgress = 0;
            }

            let nextProgress = Math.max(minProgress, Math.min(maxProgress, currentProgress));
            let remainingDelta = deltaX;

            if (remainingDelta > 0) {
                if (nextProgress < 0) {
                    const leftDistance = Math.max(1, sideSwipeDragDistanceForDirection("left"));
                    const progressToCenter = Math.min(-nextProgress, remainingDelta / leftDistance);
                    nextProgress += progressToCenter;
                    remainingDelta -= progressToCenter * leftDistance;
                }

                if (remainingDelta > 0 && nextProgress < maxProgress) {
                    const rightDistance = Math.max(1, sideSwipeDragDistanceForDirection("right"));
                    nextProgress = Math.min(maxProgress, nextProgress + remainingDelta / rightDistance);
                }
            } else if (remainingDelta < 0) {
                if (nextProgress > 0) {
                    const rightDistance = Math.max(1, sideSwipeDragDistanceForDirection("right"));
                    const progressToCenter = Math.min(nextProgress, -remainingDelta / rightDistance);
                    nextProgress -= progressToCenter;
                    remainingDelta += progressToCenter * rightDistance;
                }

                if (remainingDelta < 0 && nextProgress > minProgress) {
                    const leftDistance = Math.max(1, sideSwipeDragDistanceForDirection("left"));
                    nextProgress = Math.max(minProgress, nextProgress + remainingDelta / leftDistance);
                }
            }

            return Math.max(minProgress, Math.min(maxProgress, nextProgress));
        }

        function resolveSideSwipeSettle(startProgress, finalProgress, swipeVelocity) {
            let settleAction = "";
            let settleProgress = sideSwipeRestProgressForProgress(startProgress);
            let settleWidth = sideSwipeRestWidthForProgress(startProgress);
            const activationThreshold = (userConfig && userConfig.notchSideSwipeThreshold > 0)
                ? (userConfig.notchSideSwipeThreshold / 100.0)
                : 0.28;
            const velocity = swipeVelocity !== undefined ? swipeVelocity : 0;
            const flickVel = (userConfig && userConfig.pageSwipeVelocity > 0)
                ? userConfig.pageSwipeVelocity
                : 0.35;
            const flickRight = velocity > flickVel;
            const flickLeft = velocity < -flickVel;

            if (startProgress <= -0.5) {
                // Starting from Custom: can ONLY settle to Normal (time) or stay in Custom!
                if (finalProgress >= -(1.0 - activationThreshold) || flickRight) {
                    settleAction = "time";
                    settleProgress = 0;
                    settleWidth = sideSwipeNormalRestWidth();
                } else {
                    settleAction = "custom";
                    settleProgress = -1;
                    settleWidth = customCapsuleWidth;
                }
            } else if (startProgress >= 0.5) {
                // Starting from Lyrics: can ONLY settle to Normal (time) or stay in Lyrics!
                if (finalProgress <= (1.0 - activationThreshold) || flickLeft) {
                    settleAction = "time";
                    settleProgress = 0;
                    settleWidth = sideSwipeNormalRestWidth();
                } else {
                    settleAction = "lyrics";
                    settleProgress = 1;
                    settleWidth = lyricsCapsuleWidth;
                }
            } else {
                // Starting from Normal: can settle to Lyrics (+1), Custom (-1), or stay in Normal (0)!
                if (finalProgress >= activationThreshold || flickRight) {
                    settleAction = "lyrics";
                    settleProgress = 1;
                    settleWidth = lyricsCapsuleWidth;
                } else if (hasCustomLeftItems && (finalProgress <= -activationThreshold || flickLeft)) {
                    settleAction = "custom";
                    settleProgress = -1;
                    settleWidth = customCapsuleWidth;
                } else {
                    settleAction = "time";
                    settleProgress = 0;
                    settleWidth = sideSwipeNormalRestWidth();
                }
            }

            return {
                action: settleAction,
                progress: settleProgress,
                width: settleWidth
            };
        }

        function beginSideSwipeSettle(targetWidth) {
            sideSwipeSettling = true;
            mainCapsule.displayedWidth = targetWidth;
            sideSwipeSettleReset.restart();
        }

        function cancelSideSwipeSettle() {
            sideSwipeSettleReset.stop();
            sideSwipeSettling = false;
        }

        function finishSideSwipeSettle() {
            sideSwipeSettling = false;
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
        }

        function restartAutoHideTimer(duration) {
            autoHideTimer.interval = duration === undefined ? defaultAutoHideInterval : duration;
            autoHideTimer.restart();
        }

        function stopAutoHideTimer() {
            autoHideTimer.stop();
            autoHideTimer.interval = defaultAutoHideInterval;
        }

        function requestExpandedPlayerKeyboardFocus() {
            const shouldGrabFocus = !expandedPlayerKeyboardFocusRequested;
            expandedPlayerKeyboardFocusRequested = true;
            if (shouldGrabFocus)
                expandedPlayerFocusTimer.restart();
        }

        function releaseExpandedPlayerKeyboardFocus() {
            expandedPlayerKeyboardFocusRequested = false;
        }

        function clampTimerInput(value, minValue, maxValue) {
            const parsed = parseInt(value, 10);
            if (isNaN(parsed)) return minValue;
            return Math.max(minValue, Math.min(maxValue, parsed));
        }

        function syncTimerDuration(hours, minutes) {
            cancelTimerCompletionAnimation();
            timerSelectedHours = clampTimerInput(hours, 0, 23);
            timerSelectedMinutes = clampTimerInput(minutes, 0, 59);
            timerTotalSeconds = timerSelectedHours * 3600 + timerSelectedMinutes * 60;
            timerRemainingSeconds = 0;
            timerRunning = false;
            timerActive = false;
        }

        function toggleTimer(hours, minutes) {
            if (timerCompletionAnimating)
                cancelTimerCompletionAnimation();

            if (timerRunning) {
                timerRunning = false;
                return;
            }

            if (!timerActive || timerRemainingSeconds <= 0) {
                syncTimerDuration(hours, minutes);
                timerRemainingSeconds = timerTotalSeconds;
                timerActive = timerRemainingSeconds > 0;
            }

            if (timerRemainingSeconds > 0)
                timerRunning = true;
        }

        function resetTimer() {
            cancelTimerCompletionAnimation();
            timerRemainingSeconds = 0;
            timerRunning = false;
            timerActive = false;
        }

        function startTimerCompletionAnimation() {
            timerCompletionPulse = 0;
            timerCompletionFlash = 0;
            timerCompletionAnimating = true;
        }

        function cancelTimerCompletionAnimation() {
            timerCompletionAnimating = false;
            timerCompletionPulse = 0;
            timerCompletionFlash = 0;
        }

        function showExpandedTimerPage() {
            openTimerPageWhenExpanded = true;
            showExpandedPlayer(false);
            if (expandedPlayerLoader.item && expandedPlayerLoader.item.openTimerPage) {
                expandedPlayerLoader.item.openTimerPage();
                openTimerPageWhenExpanded = false;
            }
        }

        function showTransientCapsule(icon, progress, customText) {
            if (progress === undefined)    progress = -1.0;
            if (customText === undefined)  customText = "";

            if (root.autoHideSuppressesTransientReveal) return;
            if (blocksTransientSplit) return;

            const nextProgress = progress >= 0 ? progress : -1.0;
            const animateProgress = islandState === "split" && osdProgress >= 0 && nextProgress >= 0;
            const animateFromSide = currentTransientOriginSide();

            abortSideTransientMode();
            splitIcon = icon;
            osdCustomText = customText;
            setOsdProgress(nextProgress, animateProgress);
            splitOriginSide = animateFromSide;
            islandState = "split";
            swipeTransitionProgress = 0;
            restartAutoHideTimer();
        }

        function showNotificationCapsule(appName, summary, body) {
            const cleanedAppName = cleanNotificationText(appName);
            const cleanedSummary = cleanNotificationText(summary);
            const cleanedBody = cleanNotificationText(body);
            const resolvedSummary = cleanedSummary !== ""
                ? cleanedSummary
                : (cleanedBody !== "" ? cleanedBody : "New notification");

            // Store in notification history regardless of whether notch popup is enabled
            if (notificationHistoryModel) {
                notificationHistoryModel.insert(0, {
                    appName: cleanedAppName !== "" ? cleanedAppName : "Notification",
                    summary: resolvedSummary,
                    body: cleanedSummary !== "" ? cleanedBody : "",
                    timestamp: new Date()
                });
                if (notificationHistoryModel.count > 50)
                    notificationHistoryModel.remove(50, notificationHistoryModel.count - 50);
            }

            if (userConfig && !userConfig.notchNotificationsEnabled)
                return;

            if (root.overviewVisible || islandState === "control_center"
                    || islandState === "expanded" || islandState === "file_shelf") return;

            if (islandState !== "notification") {
                preNotificationIslandState = islandState;
                preNotificationMinimumPage = (closedWidgetLoader && closedWidgetLoader.item)
                    ? closedWidgetLoader.item.currentPageIndex
                    : ((userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.minimum && userConfig.widgetLayouts.minimum.activePageIndex !== undefined)
                        ? userConfig.widgetLayouts.minimum.activePageIndex : 0);
                preNotificationCirclePage = (circleClosedLoader && circleClosedLoader.item)
                    ? circleClosedLoader.item.currentPageIndex
                    : ((userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.circle && userConfig.widgetLayouts.circle.activePageIndex !== undefined)
                        ? userConfig.widgetLayouts.circle.activePageIndex : 0);
            }

            abortSideTransientMode();
            clearTransientCapsule();
            notificationAppName = cleanedAppName !== "" ? cleanedAppName : "Notification";
            notificationSummary = resolvedSummary;
            notificationBody = cleanedSummary !== "" ? cleanedBody : "";
            notificationExpanded = false;
            islandState = "notification";
            restartAutoHideTimer(notificationAutoHideInterval);
        }

        function toggleNotificationExpansionIfNeeded() {
            if (islandState !== "notification" || !notificationLoader.item || !notificationLoader.item.hasOverflowContent)
                return false;

            if (notificationExpanded) {
                smartRestoreState();
                return true;
            }

            notificationExpanded = true;
            stopAutoHideTimer();
            return true;
        }

        function suppressCapsuleClick(cancelPreparedOverview) {
            if (cancelPreparedOverview === undefined) cancelPreparedOverview = false;
            if (cancelPreparedOverview && capsuleMouseArea.preparedOverviewOnPress) {
                root.cancelPreparedOverviewEverywhere();
                capsuleMouseArea.preparedOverviewOnPress = false;
            }
            capsuleMouseArea.suppressNextClick = true;
            swipeSuppressReset.restart();
        }

        function restoreRestingCapsule(forceImmediate) {
            if (forceImmediate === undefined) forceImmediate = false;
            const normalizedRestingState = normalizeRestingState(restingState);
            const targetSide = restingStateSide(normalizedRestingState);
            const shouldAnimateToSide = targetSide !== "none"
                && ((islandState === "long_capsule" && workspaceOriginSide === targetSide)
                    || (islandState === "split" && splitOriginSide === targetSide));

            if (!forceImmediate && shouldAnimateToSide) {
                expandedByPlayerAutoOpen = false;
                prepareRestingCapsuleGeometry();
                swipeTransitionProgress = restingStateProgress(normalizedRestingState);
                stopAutoHideTimer();
                sideTransientRestoreTimer.restart();
                return;
            }

            const wasExpanded = islandState === "expanded";
            const targetMinPage = (wasExpanded && normalizedRestingState === "normal") ? resolveMinimumTargetPage() : -1;

            abortSideTransientMode();
            if (targetMinPage >= 0) {
                if (userConfig && userConfig.notchMode === "circle") {
                    targetCirclePageOnClose = targetMinPage;
                    if (userConfig) userConfig.setActivePage("circle", targetMinPage);
                    if (circleClosedLoader && circleClosedLoader.item) {
                        if (circleClosedLoader.item.setPageDirect)
                            circleClosedLoader.item.setPageDirect(targetMinPage);
                        else
                            circleClosedLoader.item.currentPageIndex = targetMinPage;
                    }
                } else {
                    targetMinimumPageOnClose = targetMinPage;
                    if (userConfig) userConfig.setActivePage("minimum", targetMinPage);
                    if (closedWidgetLoader && closedWidgetLoader.item) {
                        if (closedWidgetLoader.item.setPageDirect)
                            closedWidgetLoader.item.setPageDirect(targetMinPage);
                        else
                            closedWidgetLoader.item.currentPageIndex = targetMinPage;
                    }
                }
            }
            dynamicResizeEngine.updateRequestedSizes(true);
            prepareRestingCapsuleGeometry();
            islandState = normalizedRestingState;

            clearTransientCapsule();
            applyRestingVisuals();
            expandedByPlayerAutoOpen = false;
            stopAutoHideTimer();
        }

        function setRestingState(nextState) {
            restingState = normalizeRestingState(nextState);
        }

        function restoreAfterNotification() {
            stopAutoHideTimer();
            notificationExpanded = false;

            const savedMinPage = preNotificationMinimumPage;
            const savedCirclePage = preNotificationCirclePage;

            preNotificationIslandState = "normal";
            preNotificationMinimumPage = -1;
            preNotificationCirclePage = -1;

            restoreRestingCapsule();

            if (userConfig && userConfig.notchMode === "circle") {
                const targetP = savedCirclePage >= 0 ? savedCirclePage : 0;
                if (userConfig) {
                    userConfig.setActivePage("circle", targetP);
                }
                if (circleClosedLoader && circleClosedLoader.item) {
                    if (circleClosedLoader.item.setPageDirect)
                        circleClosedLoader.item.setPageDirect(targetP);
                    else
                        circleClosedLoader.item.currentPageIndex = targetP;
                }
            } else {
                const targetP = savedMinPage >= 0 ? savedMinPage : 0;
                if (userConfig) {
                    userConfig.setActivePage("minimum", targetP);
                }
                if (closedWidgetLoader && closedWidgetLoader.item) {
                    if (closedWidgetLoader.item.setPageDirect)
                        closedWidgetLoader.item.setPageDirect(targetP);
                    else
                        closedWidgetLoader.item.currentPageIndex = targetP;
                }
            }
        }

        function smartRestoreState() {
            if (widgetStagingActive)
                return;

            if (islandState === "notification") {
                restoreAfterNotification();
                return;
            }

            restoreRestingCapsule();
        }

        function showRestingCapsule(nextState) {
            setRestingState(nextState);
            restoreRestingCapsule();
            stopAutoHideTimer();
        }

        function resolveMinimumTargetPage(explicitPage) {
            let curExpPage = explicitPage;
            if (curExpPage === undefined || curExpPage === null || curExpPage < 0) {
                curExpPage = (expandedPlayerLoader && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage !== undefined)
                    ? expandedPlayerLoader.item.currentPage
                    : targetExpandedPage;
            }

            let candidateWidgetIds = [];
            if (curExpPage === 0) {
                candidateWidgetIds.push("media_player");
            } else {
                const expPages = (userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.expanded && userConfig.widgetLayouts.expanded.pages) || [];
                const pIdx = curExpPage - 1;
                if (pIdx >= 0 && pIdx < expPages.length) {
                    const items = expPages[pIdx].items || [];
                    for (let i = 0; i < items.length; ++i) {
                        if (items[i] && items[i].widgetId) {
                            candidateWidgetIds.push(items[i].widgetId);
                        }
                    }
                }
            }

            if (candidateWidgetIds.length === 0)
                return -1;

            if (userConfig && userConfig.notchMode === "circle") {
                const circlePages = (userConfig.widgetLayouts && userConfig.widgetLayouts.circle && userConfig.widgetLayouts.circle.pages) || [];
                for (let w = 0; w < candidateWidgetIds.length; ++w) {
                    const wid = candidateWidgetIds[w];
                    for (let cIdx = 0; cIdx < circlePages.length; ++cIdx) {
                        const items = circlePages[cIdx].items || [];
                        for (let i = 0; i < items.length; ++i) {
                            if (items[i] && items[i].widgetId === wid) {
                                return cIdx;
                            }
                        }
                    }
                }
            } else {
                const minPages = (userConfig.widgetLayouts && userConfig.widgetLayouts.minimum && userConfig.widgetLayouts.minimum.pages) || [];
                for (let w = 0; w < candidateWidgetIds.length; ++w) {
                    const wid = candidateWidgetIds[w];
                    for (let mIdx = 0; mIdx < minPages.length; ++mIdx) {
                        const items = minPages[mIdx].items || [];
                        for (let i = 0; i < items.length; ++i) {
                            if (items[i] && items[i].widgetId === wid) {
                                return mIdx;
                            }
                        }
                    }
                    if (wid === "clock" && minPages.length > 0) {
                        return 0;
                    }
                }
            }

            return -1;
        }

        function resolveExpandedTargetPage() {
            if (openTimerPageWhenExpanded) {
                return 1;
            }

            let activeWidgetIds = [];
            if (userConfig && userConfig.notchMode === "circle") {
                const circlePages = (userConfig.widgetLayouts && userConfig.widgetLayouts.circle && userConfig.widgetLayouts.circle.pages) || [];
                const curIdx = (circleClosedLoader && circleClosedLoader.item)
                    ? circleClosedLoader.item.currentPageIndex
                    : ((userConfig.widgetLayouts && userConfig.widgetLayouts.circle && userConfig.widgetLayouts.circle.activePageIndex !== undefined)
                        ? userConfig.widgetLayouts.circle.activePageIndex : 0);
                if (curIdx >= 0 && curIdx < circlePages.length) {
                    const items = circlePages[curIdx].items || [];
                    if (items.length > 0 && items[0] && items[0].widgetId) {
                        activeWidgetIds.push(items[0].widgetId);
                    }
                }
            } else {
                const minPages = (userConfig.widgetLayouts && userConfig.widgetLayouts.minimum && userConfig.widgetLayouts.minimum.pages) || [];
                const curIdx = (closedWidgetLoader && closedWidgetLoader.item)
                    ? closedWidgetLoader.item.currentPageIndex
                    : ((userConfig.widgetLayouts && userConfig.widgetLayouts.minimum && userConfig.widgetLayouts.minimum.activePageIndex !== undefined)
                        ? userConfig.widgetLayouts.minimum.activePageIndex : 0);
                if (curIdx >= 0 && curIdx < minPages.length) {
                    const items = minPages[curIdx].items || [];
                    for (let i = 0; i < items.length; ++i) {
                        if (items[i] && items[i].widgetId) {
                            activeWidgetIds.push(items[i].widgetId);
                        }
                    }
                }
            }

            const expPages = (userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.expanded && userConfig.widgetLayouts.expanded.pages) || [];
            if (activeWidgetIds.length > 0) {
                for (let w = 0; w < activeWidgetIds.length; ++w) {
                    const wid = activeWidgetIds[w];
                    for (let pIdx = 0; pIdx < expPages.length; ++pIdx) {
                        const items = expPages[pIdx].items || [];
                        for (let i = 0; i < items.length; ++i) {
                            if (items[i] && items[i].widgetId === wid) {
                                return pIdx + 1;
                            }
                        }
                    }
                }
            }

            if (userConfig && userConfig.playerRememberLastPane) {
                const maxPage = Math.max(1, expPages.length);
                return Math.max(1, Math.min(maxPage, islandContainer.rememberedPlayerPage));
            }

            return 1;
        }

        function showExpandedPlayer(autoOpened, explicitTargetPage) {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            if (explicitTargetPage !== undefined && explicitTargetPage >= 0) {
                targetExpandedPage = explicitTargetPage;
            } else {
                targetExpandedPage = resolveExpandedTargetPage();
            }
            if (expandedPlayerLoader.item && expandedPlayerLoader.item.showPage) {
                expandedPlayerLoader.item.showPage(targetExpandedPage, true);
            }
            dynamicResizeEngine.updateRequestedSizesFull(true);
            islandState = "expanded";
            expandedByPlayerAutoOpen = !!autoOpened;
            if (autoOpened) restartAutoHideTimer();
            else stopAutoHideTimer();
        }

        function showBluetoothExpanded(device) {
            if (!device || root.overviewVisible || islandState === "control_center"
                    || islandState === "notification" || islandState === "file_shelf")
                return;

            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            bluetoothExpandedDevice = device;
            islandState = "bluetooth_expanded";
            expandedByPlayerAutoOpen = false;
            restartAutoHideTimer(bluetoothExpandedAutoHideInterval);
        }

        function showControlCenter() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "control_center";
            stopAutoHideTimer();
        }

        property string widgetLibraryTargetMode: "expanded"
        property int widgetLibraryTargetPageIndex: 0
        property int widgetLibraryTargetSlotIndex: 0
        property bool widgetLibraryPreEditMode: false

        // Staging workflow for Widget Placement
        property bool widgetStagingActive: false
        property string stagedWidgetId: ""
        property string stagedSizeType: "full"
        property int stagedSlotSpan: 1
        property string preStagingNotchMode: "notch"
        property string preStagingIslandState: "normal"

        // Staged widget context for live preview loader in floating staging tray
        readonly property var stagingWidgetContext: ({
            activePlayer: islandContainer.activePlayer,
            currentTrack: islandContainer.currentTrack,
            currentArtist: islandContainer.currentArtist,
            currentArtUrl: islandContainer.currentArtUrl,
            lyricsText: islandContainer.lyricsDisplayText,
            timePlayed: islandContainer.timePlayed,
            timeTotal: islandContainer.timeTotal,
            trackProgress: islandContainer.trackProgress,
            isPlaying: islandContainer.activePlayer ? islandContainer.activePlayer.playbackState === MprisPlaybackState.Playing : false,
            batteryCapacity: islandContainer.batteryCapacity,
            isCharging: islandContainer.isCharging,
            currentCpuUsage: islandContainer.currentCpuUsage,
            currentRamUsage: islandContainer.currentRamUsage,
            currentTime: timeObj.currentTime,
            currentDateLabel: timeObj.currentDateLabel,
            iconFontFamily: root.iconFontFamily,
            textFontFamily: root.textFontFamily,
            heroFontFamily: root.heroFontFamily,
            bodyFontSize: root.bodyFontSize,
            titleFontSize: root.titleFontSize,
            iconFontSize: root.iconFontSize,
            textScrollSpeed: userConfig.textScrollSpeed,
            claudeCodeScrollSpeed: userConfig.textScrollSpeed,
            faceScale: 0.85,
            circleDiameter: 48,
            uiScale: 1.0,
            isEditMode: false
        })

        function stageWidgetForPlacement(widgetId, sizeType, slotSpan) {
            preStagingNotchMode = userConfig.notchMode;
            preStagingIslandState = (islandState === "widget_library") ? "normal" : islandState;

            stagedWidgetId = widgetId;
            stagedSizeType = sizeType;
            stagedSlotSpan = slotSpan || 1;
            widgetStagingActive = true;
            isDraggingWidgetFromLibrary = false;
            draggedWidgetData = null;
            hoveredSlotIndex = -1;

            const targetPage = widgetLibraryTargetPageIndex >= 0 ? widgetLibraryTargetPageIndex : 0;
            const keepEditMode = widgetLibraryPreEditMode;

            if (sizeType === "full") {
                targetExpandedPage = targetPage;
                islandState = "expanded";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (expandedPlayerLoader.item) {
                    if (expandedPlayerLoader.item.showPage)
                        expandedPlayerLoader.item.showPage(targetPage, true);
                    if (keepEditMode)
                        expandedPlayerLoader.item.isEditMode = true;
                }
            } else if (sizeType === "minimum") {
                if (userConfig.notchMode === "circle") {
                    userConfig.setNotchMode(preStagingNotchMode === "pill" ? "pill" : "notch");
                }
                islandState = "normal";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (closedWidgetLoader.item) {
                    closedWidgetLoader.item.isEditMode = keepEditMode;
                    if (closedWidgetLoader.item.setPageDirect)
                        closedWidgetLoader.item.setPageDirect(targetPage);
                    else
                        closedWidgetLoader.item.currentPageIndex = targetPage;
                }
            } else if (sizeType === "circle") {
                userConfig.setNotchMode("circle");
                islandState = "normal";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (circleClosedLoader.item) {
                    circleClosedLoader.item.isEditMode = keepEditMode;
                    if (circleClosedLoader.item.setPageDirect)
                        circleClosedLoader.item.setPageDirect(targetPage);
                    else
                        circleClosedLoader.item.currentPageIndex = targetPage;
                }
            }
        }

        function cancelWidgetStaging() {
            widgetStagingActive = false;
            stagedWidgetId = "";
            stagedSizeType = "full";
            stagedSlotSpan = 1;
            isDraggingWidgetFromLibrary = false;
            draggedWidgetData = null;
            hoveredSlotIndex = -1;
            if (userConfig && userConfig.notchMode !== preStagingNotchMode) {
                userConfig.setNotchMode(preStagingNotchMode);
            }
            islandState = preStagingIslandState;
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            restoreRestingCapsule(true);
        }

        function commitStagedWidgetToSlot(pageIndex, slotIndex) {
            if (!widgetStagingActive || stagedWidgetId === "") return;
            if (stagedSizeType === "full") {
                userConfig.setSlotWidget("expanded", pageIndex, slotIndex, stagedWidgetId, stagedSlotSpan);
            } else if (stagedSizeType === "minimum") {
                userConfig.setSlotWidget("minimum", pageIndex, slotIndex, stagedWidgetId, 1);
            } else if (stagedSizeType === "circle") {
                userConfig.setSlotWidget("circle", pageIndex, 0, stagedWidgetId, 1);
            }
            widgetStagingActive = false;
            stagedWidgetId = "";
            stagedSizeType = "full";
            stagedSlotSpan = 1;
            isDraggingWidgetFromLibrary = false;
            draggedWidgetData = null;
            hoveredSlotIndex = -1;
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            restoreRestingCapsule(true);
        }

        // Drag-and-drop from Widget Library into notch
        property bool isDraggingWidgetFromLibrary: false
        property var draggedWidgetData: null
        property point dragPointerPos: Qt.point(0, 0)
        property int hoveredSlotIndex: -1
        property string preDragIslandState: "normal"
        property string preDragNotchMode: "pill"
        property int preDragExpandedPage: 0

        function handleWidgetDragStarted(widgetId, sizeType, slotSpan, winX, winY) {
            preDragIslandState = islandState;
            preDragNotchMode = userConfig.notchMode;
            preDragExpandedPage = rememberedPlayerPage;

            draggedWidgetData = {
                widgetId: widgetId,
                sizeType: sizeType,
                slotSpan: slotSpan || 1
            };
            dragPointerPos = Qt.point(winX, winY);
            isDraggingWidgetFromLibrary = true;

            if (sizeType === "full") {
                // Show expanded notch on the page the user was on when opening library
                targetExpandedPage = (widgetLibraryTargetMode === "expanded" && widgetLibraryTargetPageIndex >= 0)
                    ? widgetLibraryTargetPageIndex : preDragExpandedPage;
                islandState = "expanded";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (expandedPlayerLoader.item && expandedPlayerLoader.item.showPage) {
                    expandedPlayerLoader.item.showPage(targetExpandedPage, true);
                }
            } else if (sizeType === "minimum") {
                // Show closed/pill notch
                if (userConfig.notchMode === "circle") {
                    userConfig.setNotchMode(preDragNotchMode === "pill" ? "pill" : "notch");
                }
                islandState = "normal";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (closedWidgetLoader.item) {
                    const targetP = (widgetLibraryTargetMode === "minimum" && widgetLibraryTargetPageIndex >= 0)
                        ? widgetLibraryTargetPageIndex : 0;
                    if (closedWidgetLoader.item.setPageDirect)
                        closedWidgetLoader.item.setPageDirect(targetP);
                    else
                        closedWidgetLoader.item.currentPageIndex = targetP;
                }
            } else if (sizeType === "circle") {
                // Show circle notch
                userConfig.setNotchMode("circle");
                islandState = "normal";
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                if (circleClosedLoader.item) {
                    const targetP = (widgetLibraryTargetMode === "circle" && widgetLibraryTargetPageIndex >= 0)
                        ? widgetLibraryTargetPageIndex : 0;
                    if (circleClosedLoader.item.setPageDirect)
                        circleClosedLoader.item.setPageDirect(targetP);
                    else
                        circleClosedLoader.item.currentPageIndex = targetP;
                }
            }
            updateDragHitTest(winX, winY);
        }

        function handleWidgetDragMoved(winX, winY) {
            dragPointerPos = Qt.point(winX, winY);
            updateDragHitTest(winX, winY);
        }

        function isPointOverCapsule(winX, winY) {
            const capX = mainCapsule.x;
            const capY = mainCapsule.y;
            const capW = mainCapsule.width;
            const capH = mainCapsule.height;
            return winX >= capX - 30 && winX <= capX + capW + 30
                && winY >= capY - 30 && winY <= capY + capH + 30;
        }

        function updateDragHitTest(winX, winY) {
            if (!isPointOverCapsule(winX, winY)) {
                hoveredSlotIndex = -1;
                return;
            }

            if (draggedWidgetData && draggedWidgetData.sizeType === "full") {
                const capX = mainCapsule.x;
                const capW = mainCapsule.width;
                const contentX = capX + 16;
                const contentW = Math.max(100, capW - 32);
                const currentPages = (userConfig.widgetLayouts && userConfig.widgetLayouts.expanded)
                    ? userConfig.widgetLayouts.expanded.pages : [];
                const curPageIdx = Math.max(0, Math.min((currentPages ? currentPages.length - 1 : 0), rememberedPlayerPage));
                const curPage = (currentPages && currentPages.length > 0) ? currentPages[curPageIdx] : null;
                const slots = (curPage && curPage.slots) ? curPage.slots : 3;
                const relX = winX - contentX;
                const slotW = contentW / slots;
                const sIdx = Math.max(0, Math.min(slots - 1, Math.floor(relX / slotW)));
                hoveredSlotIndex = sIdx;
            } else {
                hoveredSlotIndex = 0;
            }
        }

        function handleWidgetDragEnded(winX, winY) {
            if (!isDraggingWidgetFromLibrary || !draggedWidgetData) {
                isDraggingWidgetFromLibrary = false;
                draggedWidgetData = null;
                return;
            }

            const wData = draggedWidgetData;
            const hit = isPointOverCapsule(winX, winY);

            if (hit) {
                if (wData.sizeType === "full") {
                    const targetPage = widgetLibraryTargetMode === "expanded" && widgetLibraryTargetPageIndex >= 0
                        ? widgetLibraryTargetPageIndex : rememberedPlayerPage;
                    const targetSlot = hoveredSlotIndex >= 0 ? hoveredSlotIndex : 0;
                    userConfig.setSlotWidget("expanded", targetPage, targetSlot, wData.widgetId, wData.slotSpan);
                } else if (wData.sizeType === "minimum") {
                    const targetPage = widgetLibraryTargetMode === "minimum" && widgetLibraryTargetPageIndex >= 0
                        ? widgetLibraryTargetPageIndex : (closedWidgetLoader.item ? closedWidgetLoader.item.currentPageIndex : 0);
                    userConfig.setSlotWidget("minimum", targetPage, 0, wData.widgetId, 1);
                    restoreRestingCapsule(true);
                } else if (wData.sizeType === "circle") {
                    const targetPage = widgetLibraryTargetPageIndex >= 0
                        ? widgetLibraryTargetPageIndex : (circleClosedLoader.item ? circleClosedLoader.item.currentPageIndex : 0);
                    userConfig.setSlotWidget("circle", targetPage, 0, wData.widgetId, 1);
                    restoreRestingCapsule(true);
                }
            } else {
                if (userConfig && userConfig.notchMode !== preDragNotchMode) {
                    userConfig.setNotchMode(preDragNotchMode);
                }
                islandState = preDragIslandState;
                mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            }

            isDraggingWidgetFromLibrary = false;
            draggedWidgetData = null;
            hoveredSlotIndex = -1;
        }

        function showWidgetLibrary(mode, pageIndex, slotIndex) {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            widgetLibraryTargetMode = mode !== undefined ? mode : (userConfig.notchMode === "circle" ? "circle" : (islandContainer.islandState === "expanded" ? "expanded" : "minimum"));
            if (pageIndex !== undefined) {
                widgetLibraryTargetPageIndex = pageIndex;
            } else if (widgetLibraryTargetMode === "circle" && circleClosedLoader.item) {
                widgetLibraryTargetPageIndex = circleClosedLoader.item.currentPageIndex;
            } else if (widgetLibraryTargetMode === "expanded") {
                widgetLibraryTargetPageIndex = (expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage !== undefined)
                    ? expandedPlayerLoader.item.currentPage : rememberedPlayerPage;
            } else if (widgetLibraryTargetMode === "minimum" && closedWidgetLoader.item) {
                widgetLibraryTargetPageIndex = closedWidgetLoader.item.currentPageIndex;
            } else {
                widgetLibraryTargetPageIndex = 0;
            }
            widgetLibraryTargetSlotIndex = slotIndex !== undefined ? slotIndex : 0;

            if (widgetLibraryTargetMode === "circle") {
                widgetLibraryPreEditMode = circleClosedLoader.item ? circleClosedLoader.item.isEditMode : false;
            } else if (widgetLibraryTargetMode === "minimum") {
                widgetLibraryPreEditMode = closedWidgetLoader.item ? closedWidgetLoader.item.isEditMode : false;
            } else if (widgetLibraryTargetMode === "expanded") {
                widgetLibraryPreEditMode = expandedPlayerLoader.item ? expandedPlayerLoader.item.isEditMode : false;
            } else {
                widgetLibraryPreEditMode = false;
            }
            if (pageIndex !== undefined) {
                widgetLibraryPreEditMode = true;
            }

            islandState = "widget_library";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showNotificationCenter() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "notification_center";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }


        function showWallpaperPicker() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "wallpaper_picker";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showApplicationLauncher() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "application_launcher";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showFileShelf(manuallyOpened) {
            showExpandedPlayer(false, 0);
        }

        function closeAutoOpenedFileShelf() {
            if (islandState === "expanded" && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0 && !fileShelfOpenedManually)
                smartRestoreState();
        }

        function showClipboard() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "clipboard";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showWeather() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "weather";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showCalendar() {
            cancelSideSwipeSettle();
            abortSideTransientMode();
            clearTransientCapsule();
            islandState = "calendar";
            mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
            stopAutoHideTimer();
        }

        function showCustomCapsule() {
            if (!hasCustomLeftItems) {
                showTimeCapsule();
                return;
            }

            systemState.refreshMissingValues();
            showRestingCapsule("custom");
        }

        function showLyricsCapsule() {
            showRestingCapsule("lyrics");
        }

        function showTimeCapsule() {
            showRestingCapsule("normal");
        }

        function showWorkspaceCapsule(wsId) {
            currentWs = wsId;
            if (userConfig && !userConfig.workspaceNotificationEnabled) return;
            if (root.autoHideSuppressesTransientReveal) return;
            if (islandState === "control_center" || islandState === "notification") return;
            const animateFromSide = currentTransientOriginSide();
            clearTransientCapsule();
            sideTransientRestoreTimer.stop();
            workspaceOriginSide = animateFromSide;
            splitOriginSide = "none";
            islandState = "long_capsule";
            swipeTransitionProgress = 0;
            restartAutoHideTimer();
        }

        Timer { id: autoHideTimer; interval: islandContainer.defaultAutoHideInterval; onTriggered: islandContainer.smartRestoreState() }
        Timer {
            id: islandTimerTick
            interval: 1000
            repeat: true
            running: islandContainer.timerRunning
            onTriggered: {
                const nextRemainingSeconds = Math.max(0, islandContainer.timerRemainingSeconds - 1);
                if (nextRemainingSeconds <= 0) {
                    islandContainer.startTimerCompletionAnimation();
                    islandContainer.timerRemainingSeconds = 0;
                    islandContainer.timerRunning = false;
                    islandContainer.timerActive = false;
                } else {
                    islandContainer.timerRemainingSeconds = nextRemainingSeconds;
                }
            }
        }
        Timer {
            id: osdProgressAnimationReset
            interval: 0
            onTriggered: islandContainer.osdProgressAnimationEnabled = true
        }
        Timer {
            id: sideTransientRestoreTimer
            interval: islandContainer.swipeAnimationDuration
            onTriggered: {
                islandContainer.workspaceOriginSide = "none";
                islandContainer.splitOriginSide = "none";
                islandContainer.prepareRestingCapsuleGeometry();
                islandContainer.islandState = islandContainer.normalizeRestingState(islandContainer.restingState);
                islandContainer.clearTransientCapsule();
                islandContainer.applyRestingVisuals();
                islandContainer.expandedByPlayerAutoOpen = false;
            }
        }
        Timer {
            id: sideSwipeSettleReset
            interval: islandContainer.swipeAnimationDuration + 10
            onTriggered: islandContainer.finishSideSwipeSettle()
        }
        Timer {
            id: hoverExpandDelayTimer
            interval: userConfig.notchHoverOpenDelayMs
            repeat: false
            onTriggered: {
                if (!root.islandPointerInside) return;
                if (!root.hoverExpandEnabled) return;

                const current = islandContainer.islandState;
                let target = "expanded";
                if (root.configuredHoverExpandAction === 2)
                    target = "control_center";
                else if (root.configuredHoverExpandAction === 3)
                    target = "widget_library";

                if (current === target) return;
                if (current !== "normal" && current !== "custom" && current !== "lyrics")
                    return;

                islandContainer.hoverExpandedActive = true;
                if (root.configuredHoverExpandAction === 2)
                    islandContainer.showControlCenter();
                else if (root.configuredHoverExpandAction === 3)
                    islandContainer.showWidgetLibrary();
                else
                    islandContainer.showExpandedPlayer(false);
            }
        }
        Timer {
            id: hoverCollapseDelayTimer
            interval: userConfig.notchHoverCloseDelayMs
            repeat: false
            onTriggered: {
                if (root.islandPointerInside) return;
                if (root.anyConnectivityDetailMounted) return;
                if (controlCenterLoader.item && controlCenterLoader.item.activeInteraction) return;
                if (widgetLibraryLoader.item && widgetLibraryLoader.item.activeInteraction) return;
                if (!islandContainer.hoverExpandedActive) return;
                islandContainer.hoverExpandedActive = false;
                islandContainer.smartRestoreState();
            }
        }

        function syncCustomCapsuleWidth() {
            const view = customSwipeLoader.item;
            if (!view) return;
            customCapsuleWidth = Math.max(userConfig.notchClosedWidth, Math.max(220, Math.min(root.width - 48, view.preferredWidth)));
        }

        function syncLyricsCapsuleWidth() {
            const view = lyricsSwipeLoader.item;
            if (!view) return;
            lyricsCapsuleWidth = Math.max(userConfig.notchClosedWidth, Math.max(220, Math.min(root.width - 48, view.preferredWidth)));
        }

        onCurrentTrackChanged: {
            if (userConfig.disableAutoExpandOnTrackChange) return;
            if (currentTrack !== ""
                    && islandState !== "control_center"
                    && islandState !== "notification"
                    && islandState !== "bluetooth_expanded"
                    && islandState !== "file_shelf") {
                if (root.autoHideSuppressesTransientReveal) return;
                if (islandState === "expanded" && !expandedByPlayerAutoOpen) return;
                showExpandedPlayer(true);
            }
        }

        // --- UI 渲染：灵动岛主干 ---
        Rectangle {
            id: mainCapsule
            z: 5
            readonly property int morphDuration: Math.round(380 * Math.sqrt(4.0 / Math.max(1.0, userConfig ? userConfig.islandSpringStiffness : 4.0)))

            // Dynamic Resizing Engine: manages universal adaptive expansion across full, minimum, and circle modes
            Item {
                id: dynamicResizeEngine

                readonly property string currentMode: {
                    if (root.overviewVisible) return "";
                    if (islandContainer.islandState === "expanded" || islandContainer.islandState === "bluetooth_expanded") {
                        return "full";
                    }
                    if (userConfig && userConfig.notchMode === "circle") {
                        if (islandContainer.islandState === "normal" || islandContainer.islandState === "default"
                                || (islandContainer.islandState !== "expanded"
                                    && islandContainer.islandState !== "bluetooth_expanded"
                                    && islandContainer.islandState !== "control_center"
                                    && islandContainer.islandState !== "notification_center"
                                    && islandContainer.islandState !== "wallpaper_picker"
                                    && islandContainer.islandState !== "application_launcher"
                                    && islandContainer.islandState !== "file_shelf"
                                    && islandContainer.islandState !== "notification"
                                    && islandContainer.islandState !== "long_capsule"
                                    && islandContainer.islandState !== "split"
                                    && (islandContainer.islandState !== "widget_library" || islandContainer.isDraggingWidgetFromLibrary))) {
                            return "circle";
                        }
                        return "";
                    }
                    if (islandContainer.islandState === "normal" && Math.abs(islandContainer.swipeTransitionProgress) < 0.01) {
                        return "minimum";
                    }
                    return "";
                }

                // --- FULL MODE TRACK (Expanded Island) ---
                readonly property bool enabledFull: userConfig ? userConfig.dynamicResizeEnabledFull === true : false
                readonly property int maxExpansionPctFull: (userConfig && userConfig.dynamicResizeMaxPctFull !== undefined) ? userConfig.dynamicResizeMaxPctFull : 0
                readonly property real baseWidthFull: userConfig ? userConfig.notchOpenWidth : 640
                readonly property real baseHeightFull: userConfig ? userConfig.notchOpenHeight : 190
                property real requestedWidthFull: 0
                property real requestedHeightFull: 0
                readonly property real maxWidthFull: Math.round(baseWidthFull * (1.0 + maxExpansionPctFull / 100.0))
                readonly property real maxHeightFull: Math.round(baseHeightFull * (1.0 + maxExpansionPctFull / 100.0))
                readonly property real overflowWFull: Math.max(0, requestedWidthFull - baseWidthFull)
                readonly property real overflowHFull: Math.max(0, requestedHeightFull - baseHeightFull)
                readonly property real targetExtraWidthFull: (enabledFull && baseWidthFull > 0 && overflowWFull > 0)
                    ? Math.min(overflowWFull, maxWidthFull - baseWidthFull) : 0
                readonly property real targetExtraHeightFull: (enabledFull && baseHeightFull > 0 && overflowHFull > 0)
                    ? Math.min(overflowHFull, maxHeightFull - baseHeightFull) : 0
                property real activeExtraWidthFull: 0
                property real activeExtraHeightFull: 0

                // --- MINIMUM MODE TRACK (Closed Notch) ---
                readonly property bool enabledMinimum: userConfig ? userConfig.dynamicResizeEnabledMinimum === true : false
                readonly property int maxExpansionPctMinimum: (userConfig && userConfig.dynamicResizeMaxPctMinimum !== undefined) ? userConfig.dynamicResizeMaxPctMinimum : 0
                readonly property real baseWidthMinimum: {
                    const clockAllowance = (userConfig && userConfig.minimumAlwaysShowClock && userConfig.notchMode !== "circle") ? 60 : 0;
                    return (islandContainer.currentTrack !== ""
                        ? Math.round((userConfig ? userConfig.notchClosedWidth : 185) + 2 * Math.max(0, (userConfig ? userConfig.notchClosedHeight : 32) - 12) + 20)
                        : (userConfig ? userConfig.notchClosedWidth : 185)) + clockAllowance;
                }
                readonly property real baseHeightMinimum: userConfig ? userConfig.notchClosedHeight : 32
                property real requestedWidthMinimum: 0
                property real requestedHeightMinimum: 0
                readonly property real maxWidthMinimum: Math.round(baseWidthMinimum * (1.0 + maxExpansionPctMinimum / 100.0))
                readonly property real maxHeightMinimum: Math.round(baseHeightMinimum * (1.0 + maxExpansionPctMinimum / 100.0))
                readonly property real overflowWMinimum: Math.max(0, requestedWidthMinimum - baseWidthMinimum)
                readonly property real overflowHMinimum: Math.max(0, requestedHeightMinimum - baseHeightMinimum)
                readonly property real targetExtraWidthMinimum: (enabledMinimum && baseWidthMinimum > 0 && overflowWMinimum > 0)
                    ? Math.min(overflowWMinimum, maxWidthMinimum - baseWidthMinimum) : 0
                readonly property real targetExtraHeightMinimum: (enabledMinimum && baseHeightMinimum > 0 && overflowHMinimum > 0)
                    ? Math.min(overflowHMinimum, maxHeightMinimum - baseHeightMinimum) : 0
                property real activeExtraWidthMinimum: 0
                property real activeExtraHeightMinimum: 0

                // --- CIRCLE MODE TRACK (Closed Circle) ---
                readonly property bool enabledCircle: userConfig ? userConfig.dynamicResizeEnabledCircle === true : false
                readonly property int maxExpansionPctCircle: (userConfig && userConfig.dynamicResizeMaxPctCircle !== undefined) ? userConfig.dynamicResizeMaxPctCircle : 0
                readonly property real baseWidthCircle: userConfig ? userConfig.notchCircleClosedSize : 44
                readonly property real baseHeightCircle: userConfig ? userConfig.notchCircleClosedSize : 44
                property real requestedWidthCircle: 0
                property real requestedHeightCircle: 0
                readonly property real maxWidthCircle: Math.round(baseWidthCircle * (1.0 + maxExpansionPctCircle / 100.0))
                readonly property real maxHeightCircle: Math.round(baseHeightCircle * (1.0 + maxExpansionPctCircle / 100.0))
                readonly property real overflowWCircle: Math.max(0, requestedWidthCircle - baseWidthCircle)
                readonly property real overflowHCircle: Math.max(0, requestedHeightCircle - baseHeightCircle)
                readonly property real targetExtraWidthCircle: (enabledCircle && baseWidthCircle > 0 && overflowWCircle > 0)
                    ? Math.min(overflowWCircle, maxWidthCircle - baseWidthCircle) : 0
                readonly property real targetExtraHeightCircle: (enabledCircle && baseHeightCircle > 0 && overflowHCircle > 0)
                    ? Math.min(overflowHCircle, maxHeightCircle - baseHeightCircle) : 0
                property real activeExtraWidthCircle: 0
                property real activeExtraHeightCircle: 0

                // Backward-compatibility aliases
                readonly property real activeExtraWidth: {
                    if (currentMode === "full") return activeExtraWidthFull;
                    if (currentMode === "circle") return activeExtraWidthCircle;
                    return activeExtraWidthMinimum;
                }
                readonly property real activeExtraHeight: {
                    if (currentMode === "full") return activeExtraHeightFull;
                    if (currentMode === "circle") return activeExtraHeightCircle;
                    return activeExtraHeightMinimum;
                }
                readonly property real targetExtraWidth: {
                    if (currentMode === "full") return targetExtraWidthFull;
                    if (currentMode === "circle") return targetExtraWidthCircle;
                    return targetExtraWidthMinimum;
                }
                readonly property real targetExtraHeight: {
                    if (currentMode === "full") return targetExtraHeightFull;
                    if (currentMode === "circle") return targetExtraHeightCircle;
                    return targetExtraHeightMinimum;
                }

                Timer {
                    id: shrinkSettleTimerFull
                    interval: 50
                    repeat: false
                    onTriggered: {
                        dynamicResizeEngine.activeExtraWidthFull = dynamicResizeEngine.targetExtraWidthFull;
                        dynamicResizeEngine.activeExtraHeightFull = dynamicResizeEngine.targetExtraHeightFull;
                    }
                }

                Timer {
                    id: shrinkSettleTimerMinimum
                    interval: 50
                    repeat: false
                    onTriggered: {
                        dynamicResizeEngine.activeExtraWidthMinimum = dynamicResizeEngine.targetExtraWidthMinimum;
                        dynamicResizeEngine.activeExtraHeightMinimum = dynamicResizeEngine.targetExtraHeightMinimum;
                    }
                }

                Timer {
                    id: shrinkSettleTimerCircle
                    interval: 50
                    repeat: false
                    onTriggered: {
                        dynamicResizeEngine.activeExtraWidthCircle = dynamicResizeEngine.targetExtraWidthCircle;
                        dynamicResizeEngine.activeExtraHeightCircle = dynamicResizeEngine.targetExtraHeightCircle;
                    }
                }

                function updateActiveDimensionsFull(immediate) {
                    const targetW = targetExtraWidthFull;
                    const targetH = targetExtraHeightFull;
                    const pageSwitching = !!immediate
                        || !islandContainer.expandedLayerVisible
                        || (expandedPlayerLoader.item && expandedPlayerLoader.item.isPageSettling);
                    const shrinkingW = targetW < activeExtraWidthFull - 3;
                    const shrinkingH = targetH < activeExtraHeightFull - 3;

                    if (pageSwitching || (!shrinkingW && !shrinkingH)) {
                        shrinkSettleTimerFull.stop();
                        activeExtraWidthFull = targetW;
                        activeExtraHeightFull = targetH;
                        return;
                    }
                    if (!shrinkingW) {
                        activeExtraWidthFull = targetW;
                    }
                    if (!shrinkingH) {
                        activeExtraHeightFull = targetH;
                    }
                    if (!shrinkSettleTimerFull.running) {
                        shrinkSettleTimerFull.restart();
                    }
                }

                function updateActiveDimensionsMinimum(immediate) {
                    const targetW = targetExtraWidthMinimum;
                    const targetH = targetExtraHeightMinimum;
                    const pageSwitching = !!immediate
                        || islandContainer.islandState !== "normal"
                        || (closedWidgetLoader.item && closedWidgetLoader.item.isSettling);
                    const shrinkingW = targetW < activeExtraWidthMinimum - 3;
                    const shrinkingH = targetH < activeExtraHeightMinimum - 3;

                    if (pageSwitching || (!shrinkingW && !shrinkingH)) {
                        shrinkSettleTimerMinimum.stop();
                        activeExtraWidthMinimum = targetW;
                        activeExtraHeightMinimum = targetH;
                        return;
                    }
                    if (!shrinkingW) {
                        activeExtraWidthMinimum = targetW;
                    }
                    if (!shrinkingH) {
                        activeExtraHeightMinimum = targetH;
                    }
                    if (!shrinkSettleTimerMinimum.running) {
                        shrinkSettleTimerMinimum.restart();
                    }
                }

                function updateActiveDimensionsCircle(immediate) {
                    const targetW = targetExtraWidthCircle;
                    const targetH = targetExtraHeightCircle;
                    const pageSwitching = !!immediate || islandContainer.islandState !== "normal";
                    const shrinkingW = targetW < activeExtraWidthCircle - 3;
                    const shrinkingH = targetH < activeExtraHeightCircle - 3;

                    if (pageSwitching || (!shrinkingW && !shrinkingH)) {
                        shrinkSettleTimerCircle.stop();
                        activeExtraWidthCircle = targetW;
                        activeExtraHeightCircle = targetH;
                        return;
                    }
                    if (!shrinkingW) {
                        activeExtraWidthCircle = targetW;
                    }
                    if (!shrinkingH) {
                        activeExtraHeightCircle = targetH;
                    }
                    if (!shrinkSettleTimerCircle.running) {
                        shrinkSettleTimerCircle.restart();
                    }
                }

                function updateRequestedSizesFull(immediate) {
                    let rw = 0;
                    let rh = 0;
                    if (expandedPlayerLoader.item) {
                        rw = Number(expandedPlayerLoader.item.requestedContentWidth) || 0;
                        rh = Number(expandedPlayerLoader.item.requestedContentHeight) || 0;
                    }
                    requestedWidthFull = rw;
                    requestedHeightFull = rh;
                    updateActiveDimensionsFull(immediate);
                }

                function updateRequestedSizesMinimum(immediate) {
                    let rw = 0;
                    let rh = 0;
                    if (closedWidgetLoader.item) {
                        rw = Number(closedWidgetLoader.item.requestedContentWidth) || 0;
                        rh = Number(closedWidgetLoader.item.requestedContentHeight) || 0;
                    }
                    requestedWidthMinimum = rw;
                    requestedHeightMinimum = rh;
                    updateActiveDimensionsMinimum(immediate);
                }

                function updateRequestedSizesCircle(immediate) {
                    let rw = 0;
                    let rh = 0;
                    if (circleClosedLoader.item) {
                        rw = Number(circleClosedLoader.item.requestedContentWidth) || 0;
                        rh = Number(circleClosedLoader.item.requestedContentHeight) || 0;
                    }
                    requestedWidthCircle = rw;
                    requestedHeightCircle = rh;
                    updateActiveDimensionsCircle(immediate);
                }

                function updateRequestedSizes(immediate) {
                    updateRequestedSizesFull(immediate);
                    updateRequestedSizesMinimum(immediate);
                    updateRequestedSizesCircle(immediate);
                }

                onTargetExtraWidthFullChanged: updateActiveDimensionsFull()
                onTargetExtraHeightFullChanged: updateActiveDimensionsFull()
                onTargetExtraWidthMinimumChanged: updateActiveDimensionsMinimum()
                onTargetExtraHeightMinimumChanged: updateActiveDimensionsMinimum()
                onTargetExtraWidthCircleChanged: updateActiveDimensionsCircle()
                onTargetExtraHeightCircleChanged: updateActiveDimensionsCircle()
            }

            Connections {
                target: closedWidgetLoader.item
                ignoreUnknownSignals: true
                function onRequestedContentWidthChanged() { dynamicResizeEngine.updateRequestedSizesMinimum(); }
                function onRequestedContentHeightChanged() { dynamicResizeEngine.updateRequestedSizesMinimum(); }
            }

            Connections {
                target: circleClosedLoader.item
                ignoreUnknownSignals: true
                function onRequestedContentWidthChanged() { dynamicResizeEngine.updateRequestedSizesCircle(); }
                function onRequestedContentHeightChanged() { dynamicResizeEngine.updateRequestedSizesCircle(); }
            }

            Connections {
                target: expandedPlayerLoader.item
                ignoreUnknownSignals: true
                function onRequestedContentWidthChanged() { dynamicResizeEngine.updateRequestedSizesFull(); }
                function onRequestedContentHeightChanged() { dynamicResizeEngine.updateRequestedSizesFull(); }
                function onCurrentPageChanged() { dynamicResizeEngine.updateRequestedSizesFull(true); }
            }
            readonly property bool notificationHistorySurface: islandContainer.islandState === "notification_center"
            readonly property bool borderEnabled: userConfig.notchBorderEnabled === true
            property real outlineWidth: root.overviewContentVisible || notificationHistorySurface
                ? 1
                : (borderEnabled ? Math.max(1, userConfig.notchBorderWidth) : 0)
            property color outlineColor: root.overviewContentVisible
                ? root.overviewCapsuleBorderColor
                : (notificationHistorySurface
                    ? (StyleTokens.isDark ? "#1affffff" : "#1a000000")
                    : (borderEnabled ? (StyleTokens.isDark ? "#33ffffff" : "#26000000") : StyleTokens.clearBlack))
            property real displayedWidth: baseTargetWidth
            readonly property real baseTargetWidth: {
                if (root.overviewVisible) return root.overviewCapsuleWidth;

                if (userConfig.notchMode === "circle") {
                    switch (islandContainer.islandState) {
                    case "control_center":
                        return 420;
                    case "notification_center":
                        return 410;
                    case "wallpaper_picker":
                    case "application_launcher":
                        return 1100;
                    case "widget_library":
                        return Math.min(root.width - 48, 700);
                    case "file_shelf":
                        return userConfig.notchOpenWidth;
                    case "expanded":
                    case "bluetooth_expanded":
                        return userConfig.notchOpenWidth + dynamicResizeEngine.activeExtraWidthFull;
                    case "notification":
                        if (!notificationLoader.item) return 272;
                        return Math.max(
                            notificationLoader.item.minimumWidth,
                            Math.min(root.width - 48, notificationLoader.item.maximumWidth, notificationLoader.item.preferredWidth)
                        );
                    case "long_capsule":
                        return Math.max(userConfig.notchCircleClosedSize + 110, 190);
                    case "split":
                        return islandContainer.splitCapsuleWidth;
                    default:
                        return userConfig.notchCircleClosedSize + dynamicResizeEngine.activeExtraWidthCircle;
                    }
                }

                if (sideTransientRestoreTimer.running) {
                    if (islandContainer.restingState === "lyrics"
                            && ((islandContainer.islandState === "split" && islandContainer.splitOriginSide === "right")
                                || (islandContainer.islandState === "long_capsule" && islandContainer.workspaceOriginSide === "right"))) {
                        return islandContainer.lyricsCapsuleWidth;
                    }

                    if (islandContainer.restingState === "custom"
                            && ((islandContainer.islandState === "split" && islandContainer.splitOriginSide === "left")
                                || (islandContainer.islandState === "long_capsule" && islandContainer.workspaceOriginSide === "left"))) {
                        return islandContainer.customCapsuleWidth;
                    }
                }

                switch (islandContainer.islandState) {
                case "split":
                    return islandContainer.splitCapsuleWidth;
                case "long_capsule":
                    return Math.max(userConfig.notchClosedWidth, 220);
                case "custom":
                    return Math.max(userConfig.notchClosedWidth, islandContainer.customCapsuleWidth);
                case "lyrics":
                    return Math.max(userConfig.notchClosedWidth, islandContainer.lyricsCapsuleWidth);
                case "control_center":
                    return 420;
                case "notification_center":
                    return 410;
                case "wallpaper_picker":
                case "application_launcher":
                    return 1100;
                case "widget_library":
                    return Math.min(root.width - 48, 700);
                case "file_shelf":
                    return userConfig.notchOpenWidth;
                case "clipboard":
                    return 520;
                case "weather":
                    return 460;
                case "calendar":
                    return 420;
                case "expanded":
                case "bluetooth_expanded":
                    return userConfig.notchOpenWidth + dynamicResizeEngine.activeExtraWidthFull;
                case "notification":
                    if (!notificationLoader.item) return 272;
                    return Math.max(
                        notificationLoader.item.minimumWidth,
                        Math.min(root.width - 48, notificationLoader.item.maximumWidth, notificationLoader.item.preferredWidth)
                    );
                default:
                    const clockAllowance = (userConfig && userConfig.minimumAlwaysShowClock && userConfig.notchMode !== "circle") ? 60 : 0;
                    const standardClosedWidth = (islandContainer.currentTrack !== ""
                        ? Math.round(userConfig.notchClosedWidth + 2 * Math.max(0, userConfig.notchClosedHeight - 12) + 20)
                        : userConfig.notchClosedWidth) + clockAllowance;
                    return standardClosedWidth + dynamicResizeEngine.activeExtraWidthMinimum;
                }
            }
            readonly property real targetHeight: {
                if (root.overviewVisible) return root.overviewCapsuleHeight;

                switch (islandContainer.islandState) {
                case "control_center":
                    return controlCenterLoader.item && controlCenterLoader.item.powerViewActive
                        ? 150
                        : 320 + (controlCenterLoader.item ? controlCenterLoader.item.controlCenterExtraHeight : 32);
                case "notification_center":
                    return notificationCenterLoader.item ? notificationCenterLoader.item.contentHeight : 200;
                case "wallpaper_picker":
                case "application_launcher":
                    return 260;
                case "widget_library":
                    return 520;
                case "file_shelf":
                    return userConfig.notchOpenHeight + (fileShelfLoader.item ? fileShelfLoader.item.extraHeight : 0);
                case "clipboard":
                    return clipboardLoader.item && clipboardLoader.item.imgFullPreview ? 400 : 350;
                case "weather":
                case "calendar":
                    return 340;
                case "expanded":
                case "bluetooth_expanded": {
                    const shelfExtra = (expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0 && expandedPlayerLoader.item.shelfExtraHeight)
                        ? expandedPlayerLoader.item.shelfExtraHeight : 0;
                    return userConfig.notchOpenHeight + dynamicResizeEngine.activeExtraHeightFull + shelfExtra;
                }
                case "notification":
                    return notificationLoader.item
                        ? Math.max(56, notificationLoader.item.preferredHeight)
                        : 56;
                default:
                    if (userConfig.notchMode === "circle")
                        return userConfig.notchCircleClosedSize + dynamicResizeEngine.activeExtraHeightCircle;
                    return userConfig.notchClosedHeight + dynamicResizeEngine.activeExtraHeightMinimum;
                }
            }
            readonly property real targetRadius: {
                if (root.overviewVisible) return root.overviewCapsuleRadius;

                switch (islandContainer.islandState) {
                case "control_center":
                    return 34;
                case "notification_center":
                    return mainCapsule.targetHeight * 36 / 165;
                case "wallpaper_picker":
                case "application_launcher":
                case "clipboard":
                case "weather":
                case "calendar":
                    return 34;
                case "widget_library":
                    return 26;
                case "file_shelf":
                case "expanded":
                case "bluetooth_expanded":
                    return (userConfig.notchMode === "notch")
                        ? (userConfig.notchBottomCornerRadius + 6)
                        : (userConfig.notchBottomCornerRadius * 2);
                case "notification":
                    return islandContainer.notificationExpanded ? 28 : mainCapsule.targetHeight / 2;
                default:
                    if (userConfig.notchMode === "circle")
                        return mainCapsule.targetHeight / 2;
                    return (userConfig.notchMode === "notch") ? userConfig.notchBottomCornerRadius : (mainCapsule.targetHeight / 2);
                }
            }
            function sideSwipeWidthForProgress(progressValue) {
                const clockAllowance = (userConfig && userConfig.minimumAlwaysShowClock && userConfig.notchMode !== "circle") ? 60 : 0;
                const normalWidth = (islandContainer.currentTrack !== ""
                    ? Math.round(userConfig.notchClosedWidth + 2 * Math.max(0, userConfig.notchClosedHeight - 12) + 20)
                    : userConfig.notchClosedWidth) + clockAllowance;
                if (progressValue < 0)
                    return normalWidth + (islandContainer.customCapsuleWidth - normalWidth)
                        * islandContainer.clamp01(-progressValue);
                if (progressValue > 0)
                    return normalWidth + (islandContainer.lyricsCapsuleWidth - normalWidth)
                        * islandContainer.clamp01(progressValue);
                return normalWidth;
            }
            readonly property real sideSwipePreviewWidth: mainCapsule.sideSwipeWidthForProgress(
                islandContainer.swipeTransitionProgress
            )
            color: root.overviewContentVisible
                ? root.overviewCapsuleColor
                : ((userConfig.notchMode === "notch")
                    ? StyleTokens.transparent
                    : (notificationHistorySurface
                        ? (StyleTokens.isDark ? "#080808" : "#f0f0f0")
                        : Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)))
            y: root.isBottom
                ? (parent ? parent.height - height - root.capsuleBottomMargin + (1 - root.autoHideProgress) * (height + root.capsuleBottomMargin + 8) : 0)
                : (root.capsuleTopMargin - (1 - root.autoHideProgress) * (height + root.capsuleTopMargin + 8))
            x: {
                if (!parent) return 0;
                if (root.isLeftAligned)
                    return root.capsuleSideMargin;
                if (root.isRightAligned)
                    return parent.width - displayedWidth - root.capsuleSideMargin;
                return userConfig.islandPositionX === 50
                    ? parent.width * 0.5 - width / 2
                    : parent.width * userConfig.islandPositionX / 100 - width / 2;
            }
            clip: true
            // displayedWidth / targetHeight / targetRadius are the geometry *targets*;
            // capsuleMorph integrates them on the vsync clock with one shared spring.
            width: capsuleMorph.width
            height: capsuleMorph.height
            radius: capsuleMorph.radius
            readonly property real maskWidth: isMorphing
                ? Math.max(displayedWidth, capsuleMorph.originWidth) + (islandContainer.expandBounce ? capsuleMorph.overshootLimit : 0)
                : displayedWidth
            readonly property real maskHeight: isMorphing
                ? Math.max(targetHeight, capsuleMorph.originHeight) + (islandContainer.expandBounce ? capsuleMorph.overshootLimit : 0)
                : targetHeight
            readonly property real maskX: {
                if (!parent) return 0;
                if (root.isLeftAligned)
                    return root.capsuleSideMargin;
                if (root.isRightAligned)
                    return parent.width - maskWidth - root.capsuleSideMargin;
                return userConfig.islandPositionX === 50
                    ? parent.width * 0.5 - maskWidth / 2
                    : parent.width * userConfig.islandPositionX / 100 - maskWidth / 2;
            }
            readonly property real maskY: root.isBottom
                ? (parent ? parent.height - maskHeight - root.capsuleBottomMargin : 0)
                : root.capsuleTopMargin
            opacity: root.autoHideProgress * root.animatedCircleOpacity
            scale: 0.96 + root.autoHideProgress * 0.04
            transformOrigin: root.isBottom ? Item.Bottom : Item.Top

            CapsuleMorphSpring {
                id: capsuleMorph
                targetWidth: mainCapsule.displayedWidth
                targetHeight: mainCapsule.targetHeight
                targetRadius: mainCapsule.targetRadius
                snapWidth: islandContainer.sideSwipeDragging || capsuleMouseArea.sideSwipeInteractive
                snapHeight: !!(controlCenterLoader.item && controlCenterLoader.item.batteryDrawerMoving)
                responseScale: Math.sqrt(4.0 / Math.max(1.0, userConfig ? userConfig.islandSpringStiffness : 4.0))
                allowOvershoot: islandContainer.expandBounce
            }

            readonly property bool isMorphing: capsuleMorph.running
            onIsMorphingChanged: {
                if (isMorphing) {
                    PerfProbe.begin(root.perfMorphSpanId, "resize");
                } else {
                    PerfProbe.end(root.perfMorphSpanId);
                    islandContainer.checkMorphSettled();
                }
            }

            onBaseTargetWidthChanged: {
                if (!capsuleMouseArea.sideSwipeInteractive && !islandContainer.sideSwipeDragging && !islandContainer.sideSwipeSettling)
                    displayedWidth = baseTargetWidth;
            }
            Behavior on color { ColorAnimation { duration: 280; easing.type: Easing.InOutQuad } }
            Behavior on outlineWidth { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
            Behavior on outlineColor { ColorAnimation { duration: 260; easing.type: Easing.InOutQuad } }
            border.width: (userConfig.notchMode === "notch") && !root.overviewContentVisible ? 0 : outlineWidth
            border.color: outlineColor

            NotchSurface {
                id: notchSurfaceItem
                anchors.fill: parent
                z: -2
                visible: (userConfig.notchMode === "notch") && !root.overviewContentVisible
                transform: Scale { yScale: root.isBottom ? -1 : 1; origin.y: notchSurfaceItem.height / 2 }
                color: mainCapsule.notificationHistorySurface
                    ? (StyleTokens.isDark ? "#080808" : "#f0f0f0")
                    : Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)
                borderColor: mainCapsule.outlineColor
                borderWidth: mainCapsule.outlineWidth
                morphDuration: mainCapsule.morphDuration
                topCornerRadius: userConfig.notchTopCornerRadius
                bottomCornerRadius: mainCapsule.radius
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Math.max(parent.radius - 1, 0)
                color: StyleTokens.transparent
                border.width: 1
                border.color: StyleTokens.overviewInnerBorder
                opacity: root.overviewContentVisible ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: root.overviewContentVisible ? 260 : 140
                        easing.type: Easing.InOutQuad
                    }
                }
            }


            HoverHandler {
                id: capsuleHoverHandler
                enabled: true

                onHoveredChanged: {
                    if (hovered) {
                        islandContainer.forceActiveFocus();
                        if (root.autoHideEnabled) {
                            root.autoHidePointerInside = true;
                            root.showAutoHiddenIsland();
                        }
                        if (root.hoverExpandEnabled) {
                            hoverCollapseDelayTimer.stop();
                            hoverExpandDelayTimer.restart();
                        }
                    } else {
                        if (root.autoHideEnabled) {
                            root.autoHidePointerInside = false;
                            root.scheduleAutoHide();
                        }
                        if (root.hoverExpandEnabled) {
                            hoverExpandDelayTimer.stop();
                            hoverCollapseDelayTimer.restart();
                        }
                    }
                }
            }

            MouseArea {
                id: capsuleMouseArea
                anchors.fill: parent
                z: -1
                enabled: !root.overviewVisible && twoFingerTouchArea.touchPoints.length < 2
                acceptedButtons: root.dynamicIslandAcceptedButtons
                preventStealing: swipeArmed
                hoverEnabled: false
                property real swipeStartX: 0
                property real swipeStartY: 0
                property real swipeStartProgress: 0
                property real swipeLastX: 0
                readonly property real sideSwipeVerticalTolerance: 24
                property bool swipeArmed: false
                property bool swipeMoved: false
                property bool sideSwipeInteractive: false
                property bool suppressNextClick: false
                property bool preparedOverviewOnPress: false

                Timer {
                    id: swipeSuppressReset
                    interval: 180
                    repeat: false
                    onTriggered: capsuleMouseArea.suppressNextClick = false
                }

                onPressed: (mouse) => {
                    const mappedPoint = capsuleMouseArea.mapToItem(islandContainer, mouse.x, mouse.y);
                    swipeStartX = mappedPoint.x;
                    swipeStartY = mappedPoint.y;
                    islandContainer.cancelSideSwipeSettle();
                    swipeArmed = mouse.button === Qt.LeftButton
                        && islandContainer.canShowSideSwipe;
                    swipeStartProgress = islandContainer.swipeTransitionProgress;
                    swipeLastX = mappedPoint.x;
                    swipeMoved = false;
                    sideSwipeInteractive = swipeArmed;
                    islandContainer.sideSwipeDragging = swipeArmed;
                    islandContainer.swipeTransitionProgress = swipeStartProgress;

                    let pressedAction = "";
                    if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandPrimaryButton)) {
                        pressedAction = userConfig.dynamicIslandPrimaryAction;
                    } else if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandSecondaryButton)) {
                        pressedAction = userConfig.dynamicIslandSecondaryAction;
                    } else if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandMiddleButton)) {
                        pressedAction = userConfig.dynamicIslandMiddleAction;
                    }

                    preparedOverviewOnPress = pressedAction === "openOverview"
                        || (pressedAction === "toggleOverview" && root.overviewPhase === "closed");
                    if (preparedOverviewOnPress)
                        root.prepareOverviewEverywhere();
                }

                onPositionChanged: (mouse) => {
                    if (!pressed || !swipeArmed || suppressNextClick || twoFingerTouchArea.touchPoints.length >= 2) return;

                    const mappedPoint = capsuleMouseArea.mapToItem(islandContainer, mouse.x, mouse.y);
                    const deltaX = mappedPoint.x - swipeLastX;
                    const deltaY = Math.abs(mappedPoint.y - swipeStartY);
                    const adjustedDeltaX = deltaY < sideSwipeVerticalTolerance ? deltaX : 0;
                    const nextProgress = islandContainer.advanceSideSwipeProgress(
                        islandContainer.swipeTransitionProgress,
                        adjustedDeltaX,
                        swipeStartProgress
                    );

                    swipeMoved = swipeMoved || Math.abs(nextProgress - swipeStartProgress) > 0.04 || deltaY > 18;
                    swipeLastX = mappedPoint.x;
                    islandContainer.swipeTransitionProgress = nextProgress;
                    mainCapsule.displayedWidth = mainCapsule.sideSwipePreviewWidth;
                }

                onReleased: {
                    if (swipeMoved) {
                        if (preparedOverviewOnPress)
                            root.cancelPreparedOverviewEverywhere();
                        preparedOverviewOnPress = false;
                        suppressNextClick = true;
                        swipeSuppressReset.restart();
                    }
                    let settleResult = {
                        action: "",
                        progress: islandContainer.sideSwipeRestProgressForProgress(swipeStartProgress),
                        width: islandContainer.sideSwipeRestWidthForProgress(swipeStartProgress)
                    };

                    if (swipeArmed)
                        settleResult = islandContainer.resolveSideSwipeSettle(
                            swipeStartProgress,
                            islandContainer.swipeTransitionProgress
                        );

                    sideSwipeInteractive = false;
                    islandContainer.sideSwipeDragging = false;

                    if (swipeArmed)
                        islandContainer.beginSideSwipeSettle(settleResult.width);
                    else
                        mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;

                    if (swipeArmed) {
                        switch (settleResult.action) {
                        case "time":
                            islandContainer.showTimeCapsule();
                            break;
                        case "custom":
                            islandContainer.showCustomCapsule();
                            break;
                        case "lyrics":
                            islandContainer.showLyricsCapsule();
                            break;
                        default:
                            islandContainer.swipeTransitionProgress = settleResult.progress;
                        }
                    } else {
                        islandContainer.swipeTransitionProgress = settleResult.progress;
                    }
                    swipeArmed = false;
                    swipeMoved = false;
                }

                onCanceled: {
                    if (preparedOverviewOnPress)
                        root.cancelPreparedOverviewEverywhere();
                    swipeArmed = false;
                    swipeMoved = false;
                    sideSwipeInteractive = false;
                    islandContainer.sideSwipeDragging = false;
                    suppressNextClick = false;
                    preparedOverviewOnPress = false;
                    swipeSuppressReset.stop();
                    mainCapsule.displayedWidth = mainCapsule.baseTargetWidth;
                    islandContainer.swipeTransitionProgress = islandContainer.swipeRestProgressForState();
                }

                onClicked: (mouse) => {
                    islandContainer.hoverExpandedActive = false;
                    hoverExpandDelayTimer.stop();
                    hoverCollapseDelayTimer.stop();

                    if (suppressNextClick) {
                        swipeSuppressReset.stop();
                        suppressNextClick = false;
                        preparedOverviewOnPress = false;
                        return;
                    }

                    if (mouse.button === Qt.RightButton) {
                        preparedOverviewOnPress = false;
                        const rightCmd = (userConfig && userConfig.notchRightClickCommand !== undefined && userConfig.notchRightClickCommand !== "")
                            ? userConfig.notchRightClickCommand : "library";
                        islandContainer.executeClickCommand(rightCmd);
                        return;
                    }

                    if (mouse.button === Qt.MiddleButton) {
                        preparedOverviewOnPress = false;
                        const midCmd = (userConfig && userConfig.notchMiddleClickCommand !== undefined)
                            ? userConfig.notchMiddleClickCommand : "";
                        islandContainer.executeClickCommand(midCmd);
                        return;
                    }

                    if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandPrimaryButton)) {
                        if (islandContainer.toggleNotificationExpansionIfNeeded()) {
                            if (preparedOverviewOnPress)
                                root.cancelPreparedOverviewEverywhere();
                            preparedOverviewOnPress = false;
                            return;
                        }

                        preparedOverviewOnPress = false;
                        islandContainer.handleConfiguredClickAction(userConfig.dynamicIslandPrimaryAction);
                        return;
                    }

                    if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandSecondaryButton)) {
                        preparedOverviewOnPress = false;
                        islandContainer.handleConfiguredClickAction(userConfig.dynamicIslandSecondaryAction);
                        return;
                    }

                    if (mouse.button === userConfig.mouseButton(userConfig.dynamicIslandMiddleButton)) {
                        preparedOverviewOnPress = false;
                        islandContainer.handleConfiguredClickAction(userConfig.dynamicIslandMiddleAction);
                        return;
                    }
                }
            }

            MultiPointTouchArea {
                id: twoFingerTouchArea
                anchors.fill: parent
                z: 0
                enabled: !root.overviewVisible && islandContainer.canShowSideSwipe
                mouseEnabled: false
                minimumTouchPoints: 2
                maximumTouchPoints: 2

                property real swipeStartX: 0
                property real swipeStartProgress: 0
                property bool swipeMoved: false

                onPressed: (touchPoints) => {
                    const centerPoint = islandContainer.mapFromItem(twoFingerTouchArea,
                        (touchPoints[0].x + touchPoints[1].x) / 2,
                        (touchPoints[0].y + touchPoints[1].y) / 2);
                    swipeStartX = centerPoint.x;
                    swipeStartProgress = islandContainer.swipeTransitionProgress;
                    swipeMoved = false;
                    islandContainer.sideSwipeDragging = true;
                    islandContainer.cancelSideSwipeSettle();
                }

                onUpdated: (touchPoints) => {
                    const centerPoint = islandContainer.mapFromItem(twoFingerTouchArea,
                        (touchPoints[0].x + touchPoints[1].x) / 2,
                        (touchPoints[0].y + touchPoints[1].y) / 2);

                    const deltaX = (centerPoint.x - swipeStartX) * 1.4;
                    const nextProgress = islandContainer.advanceSideSwipeProgress(
                        swipeStartProgress,
                        deltaX,
                        swipeStartProgress
                    );

                    if (Math.abs(nextProgress - swipeStartProgress) > 0.03) {
                        swipeMoved = true;
                    }

                    islandContainer.swipeTransitionProgress = nextProgress;
                    mainCapsule.displayedWidth = mainCapsule.sideSwipePreviewWidth;
                }

                onReleased: {
                    islandContainer.sideSwipeDragging = false;
                    if (swipeMoved) {
                        const settleResult = islandContainer.resolveSideSwipeSettle(
                            swipeStartProgress,
                            islandContainer.swipeTransitionProgress
                        );

                        islandContainer.beginSideSwipeSettle(settleResult.width);

                        switch (settleResult.action) {
                        case "time":
                            islandContainer.showTimeCapsule();
                            break;
                        case "custom":
                            islandContainer.showCustomCapsule();
                            break;
                        case "lyrics":
                            islandContainer.showLyricsCapsule();
                            break;
                        default:
                            islandContainer.swipeTransitionProgress = settleResult.progress;
                        }
                    } else {
                        islandContainer.swipeTransitionProgress = islandContainer.sideSwipeRestProgressForProgress(swipeStartProgress);
                    }
                    swipeMoved = false;
                }

                onCanceled: {
                    islandContainer.sideSwipeDragging = false;
                    islandContainer.swipeTransitionProgress = islandContainer.sideSwipeRestProgressForProgress(swipeStartProgress);
                    swipeMoved = false;
                }
            }



            Loader {
                id: customSwipeLoader
                anchors.fill: parent
                active: islandContainer.customSwipeVisible
                    && userConfig.notchMode !== "circle"
                asynchronous: false
                visible: active

                onLoaded: islandContainer.syncCustomCapsuleWidth()

                sourceComponent: Component {
                    SwipeCustomInfoLayer {
                        items: islandContainer.customLeftItems
                        cavaLevels: islandContainer.cavaLevels
                        timeText: timeObj.currentTime
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.heroFontFamily
                        timeFontFamily: root.heroFontFamily
                        textPixelSize: root.bodyFontSize
                        iconPixelSize: root.iconFontSize
                        minimumWidth: Math.max(userConfig.notchClosedWidth, 220)
                        maximumWidth: Math.max(Math.max(userConfig.notchClosedWidth, 220), root.width - 48)
                        transitionProgress: islandContainer.swipeTransitionProgress
                        recordingActive: islandContainer.screenRecordingActive
                        showSecondaryText: islandContainer.workspaceOriginSide !== "left"
                            && islandContainer.splitOriginSide !== "left"
                        showCondition: true
                        onPreferredWidthChanged: islandContainer.syncCustomCapsuleWidth()
                    }
                }
            }

            Loader {
                id: lyricsSwipeLoader
                anchors.fill: parent
                active: islandContainer.lyricsSwipeVisible
                    && userConfig.notchMode !== "circle"
                    && ((!userConfig.showBoringFace && islandContainer.currentTrack === "") || islandContainer.swipeTransitionProgress > 0.01)
                asynchronous: false
                visible: active

                onLoaded: islandContainer.syncLyricsCapsuleWidth()

                sourceComponent: Component {
                    SwipeLyricsLayer {
                        lyricText: islandContainer.lyricsDisplayText
                        currentArtUrl: islandContainer.currentArtUrl
                        cavaLevels: islandContainer.cavaLevels
                        timeText: timeObj.currentTime
                        textFontFamily: root.textFontFamily
                        timeFontFamily: root.timeFontFamily
                        textPixelSize: root.bodyFontSize
                        minimumWidth: userConfig.notchClosedWidth
                        maximumWidth: Math.max(userConfig.notchClosedWidth, root.width - 48)
                        transitionProgress: islandContainer.rightSwipeProgress
                        recordingActive: islandContainer.screenRecordingActive
                        showSecondaryText: islandContainer.workspaceOriginSide !== "right"
                            && islandContainer.splitOriginSide !== "right"
                        showCondition: true
                        onPreferredWidthChanged: islandContainer.syncLyricsCapsuleWidth()
                    }
                }
            }

            // Legacy closed notch live activity layer (superseded by widget-based ClosedWidgetLayer)
            Loader {
                id: notchLiveActivityLoader
                anchors.fill: parent
                active: false
                asynchronous: false
                visible: false

                sourceComponent: Component {
                    NotchLiveActivityLayer {
                        currentArtUrl: islandContainer.currentArtUrl
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        isPlaying: islandContainer.activePlayer ? islandContainer.activePlayer.playbackState === MprisPlaybackState.Playing : false
                        cavaLevels: islandContainer.cavaLevels
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                    }
                }
            }

            // Legacy closed notch face animation (boring_face is now a Circle widget)
            Loader {
                id: boringFaceLoader
                anchors.centerIn: parent
                active: false
                asynchronous: false
                visible: false

                sourceComponent: Component {
                    BoringFaceAnimation {}
                }
            }

            // Widget-based closed notch layer — renders Minimum widgets from widgetLayouts.minimum.
            Loader {
                id: closedWidgetLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real restingWidth: (islandContainer.currentTrack !== ""
                    ? Math.round((userConfig ? userConfig.notchClosedWidth : 185) + 2 * Math.max(0, (userConfig ? userConfig.notchClosedHeight : 32) - 12) + 20)
                    : (userConfig ? userConfig.notchClosedWidth : 185)) + ((userConfig && userConfig.minimumAlwaysShowClock && userConfig.notchMode !== "circle") ? 60 : 0)
                readonly property real targetLoaderWidth: restingWidth + dynamicResizeEngine.activeExtraWidthMinimum
                readonly property real targetLoaderHeight: (userConfig ? userConfig.notchClosedHeight : 32) + dynamicResizeEngine.activeExtraHeightMinimum
                property real heldWidth: targetLoaderWidth
                property real heldHeight: targetLoaderHeight
                onTargetLoaderWidthChanged: {
                    if (targetLoaderWidth >= heldWidth || islandContainer.islandState !== "normal" || mainCapsule.width <= targetLoaderWidth + 1)
                        heldWidth = targetLoaderWidth;
                }
                onTargetLoaderHeightChanged: {
                    if (targetLoaderHeight >= heldHeight || islandContainer.islandState !== "normal" || mainCapsule.height <= targetLoaderHeight + 1)
                        heldHeight = targetLoaderHeight;
                }
                Connections {
                    target: mainCapsule
                    function onIsMorphingChanged() {
                        if (!mainCapsule.isMorphing) {
                            closedWidgetLoader.heldWidth = closedWidgetLoader.targetLoaderWidth;
                            closedWidgetLoader.heldHeight = closedWidgetLoader.targetLoaderHeight;
                        }
                    }
                }
                width: Math.max(targetLoaderWidth, heldWidth)
                height: Math.max(targetLoaderHeight, heldHeight)
                property bool warm: false
                active: !root.overviewVisible
                    && userConfig.notchMode !== "circle"
                    && (warm || (islandContainer.islandState === "normal" || islandContainer.islandState === "notification"))
                asynchronous: false
                visible: opacity > 0.001
                layer.enabled: visible && mainCapsule.isMorphing && (islandContainer.closedOutgoingState !== "" || islandContainer.collapseInFlight || islandContainer.outgoingContentState !== "")
                layer.smooth: true
                enabled: (islandContainer.islandState === "normal" || islandContainer.islandState === "notification") && islandContainer.closedContentRevealed && opacity > 0.001
                opacity: islandContainer.closedLayerOpacity(
                    ((islandContainer.islandState === "normal" || islandContainer.islandState === "notification")
                        && islandContainer.closedContentRevealed
                        && Math.abs(islandContainer.swipeTransitionProgress) < 0.01) ? islandContainer.closedContentFactor : 0.0,
                    ["normal", "notification"])
                Behavior on opacity {
                    // Expand/collapse values come from the morph progress every frame;
                    // only at-rest gate changes (side swipes, overview) animate.
                    enabled: !islandContainer.closedLayerMorphDriven
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                z: (islandContainer.islandState === "normal" || islandContainer.islandState === "notification") ? 2 : 0

                onActiveChanged: dynamicResizeEngine.updateRequestedSizes()
                onLoaded: {
                    warm = true;
                    if (item) {
                        if (islandContainer.widgetStagingActive && islandContainer.stagedSizeType === "minimum") {
                            item.isEditMode = islandContainer.widgetLibraryPreEditMode;
                            const targetP = islandContainer.widgetLibraryTargetPageIndex >= 0
                                ? islandContainer.widgetLibraryTargetPageIndex : 0;
                            if (item.setPageDirect)
                                item.setPageDirect(targetP);
                            else
                                item.currentPageIndex = targetP;
                        } else if (islandContainer.preNotificationMinimumPage >= 0) {
                            if (item.setPageDirect)
                                item.setPageDirect(islandContainer.preNotificationMinimumPage);
                            else
                                item.currentPageIndex = islandContainer.preNotificationMinimumPage;
                        } else if (islandContainer.targetMinimumPageOnClose >= 0) {
                            if (item.setPageDirect)
                                item.setPageDirect(islandContainer.targetMinimumPageOnClose);
                            else
                                item.currentPageIndex = islandContainer.targetMinimumPageOnClose;
                            islandContainer.targetMinimumPageOnClose = -1;
                        }
                    }
                    dynamicResizeEngine.updateRequestedSizes();
                }

                sourceComponent: Component {
                    ClosedWidgetLayer {
                        showCondition: true
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        currentArtUrl: islandContainer.currentArtUrl
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        isPlaying: islandContainer.activePlayer ? islandContainer.activePlayer.playbackState === MprisPlaybackState.Playing : false
                        trackProgress: islandContainer.trackProgress
                        currentTime: timeObj.currentTime
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        isDropTargetActive: islandContainer.isDraggingWidgetFromLibrary
                            && islandContainer.draggedWidgetData !== null
                            && islandContainer.draggedWidgetData.sizeType === "minimum"
                        onExpandRequested: islandContainer.showExpandedPlayer(false)
                        onWidgetLibraryRequested: function(mode, pageIndex, slotIndex) {
                            islandContainer.showWidgetLibrary(mode, pageIndex, slotIndex);
                        }
                        onCommandActionRequested: function(command) {
                            islandContainer.executeClickCommand(command);
                        }
                    }
                }
            }

            Loader {
                id: circleClosedLoader
                anchors.centerIn: parent
                readonly property real baseCircleSize: userConfig ? userConfig.notchCircleClosedSize : 44
                readonly property real targetLoaderWidth: baseCircleSize + dynamicResizeEngine.activeExtraWidthCircle
                readonly property real targetLoaderHeight: baseCircleSize + dynamicResizeEngine.activeExtraHeightCircle
                property real heldWidth: targetLoaderWidth
                property real heldHeight: targetLoaderHeight
                onTargetLoaderWidthChanged: {
                    if (targetLoaderWidth >= heldWidth || islandContainer.islandState !== "normal" || mainCapsule.width <= targetLoaderWidth + 1)
                        heldWidth = targetLoaderWidth;
                }
                onTargetLoaderHeightChanged: {
                    if (targetLoaderHeight >= heldHeight || islandContainer.islandState !== "normal" || mainCapsule.height <= targetLoaderHeight + 1)
                        heldHeight = targetLoaderHeight;
                }
                Connections {
                    target: mainCapsule
                    function onIsMorphingChanged() {
                        if (!mainCapsule.isMorphing) {
                            circleClosedLoader.heldWidth = circleClosedLoader.targetLoaderWidth;
                            circleClosedLoader.heldHeight = circleClosedLoader.targetLoaderHeight;
                        }
                    }
                }
                width: Math.max(targetLoaderWidth, heldWidth)
                height: Math.max(targetLoaderHeight, heldHeight)
                property bool warm: false
                active: !root.overviewVisible
                    && userConfig.notchMode === "circle"
                    && (warm || (islandContainer.islandState !== "expanded"
                        && islandContainer.islandState !== "bluetooth_expanded"
                        && islandContainer.islandState !== "control_center"
                        && islandContainer.islandState !== "notification_center"
                        && islandContainer.islandState !== "wallpaper_picker"
                        && islandContainer.islandState !== "application_launcher"
                        && islandContainer.islandState !== "file_shelf"
                        && islandContainer.islandState !== "long_capsule"
                        && islandContainer.islandState !== "split"
                        && (islandContainer.islandState !== "widget_library" || islandContainer.isDraggingWidgetFromLibrary)))
                asynchronous: false
                visible: opacity > 0.001 && islandContainer.islandState !== "notification"
                layer.enabled: visible && mainCapsule.isMorphing && (islandContainer.closedOutgoingState !== "" || islandContainer.collapseInFlight || islandContainer.outgoingContentState !== "")
                layer.smooth: true
                enabled: islandContainer.islandState === "normal" && islandContainer.closedContentRevealed && opacity > 0.001
                opacity: islandContainer.closedLayerOpacity(
                    (userConfig.notchMode === "circle"
                        && islandContainer.islandState === "normal"
                        && islandContainer.closedContentRevealed
                        && Math.abs(islandContainer.swipeTransitionProgress) < 0.01) ? islandContainer.closedContentFactor : 0.0,
                    userConfig.notchMode === "circle" ? ["normal"] : [])
                Behavior on opacity {
                    // Expand/collapse values come from the morph progress every frame;
                    // only at-rest gate changes (side swipes, overview) animate.
                    enabled: !islandContainer.closedLayerMorphDriven
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                z: islandContainer.islandState === "normal" ? 2 : 0

                onActiveChanged: dynamicResizeEngine.updateRequestedSizes()
                onLoaded: {
                    warm = true;
                    if (item) {
                        if (islandContainer.widgetStagingActive && islandContainer.stagedSizeType === "circle") {
                            item.isEditMode = islandContainer.widgetLibraryPreEditMode;
                            const targetP = islandContainer.widgetLibraryTargetPageIndex >= 0
                                ? islandContainer.widgetLibraryTargetPageIndex : 0;
                            if (item.setPageDirect)
                                item.setPageDirect(targetP);
                            else
                                item.currentPageIndex = targetP;
                        } else if (islandContainer.preNotificationCirclePage >= 0) {
                            if (item.setPageDirect)
                                item.setPageDirect(islandContainer.preNotificationCirclePage);
                            else
                                item.currentPageIndex = islandContainer.preNotificationCirclePage;
                        } else if (islandContainer.targetCirclePageOnClose >= 0) {
                            if (item.setPageDirect)
                                item.setPageDirect(islandContainer.targetCirclePageOnClose);
                            else
                                item.currentPageIndex = islandContainer.targetCirclePageOnClose;
                            islandContainer.targetCirclePageOnClose = -1;
                        }
                    }
                    dynamicResizeEngine.updateRequestedSizes();
                }

                sourceComponent: Component {
                    CircleWidgetLayer {
                        currentArtUrl: islandContainer.currentArtUrl
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        isPlaying: islandContainer.activePlayer ? islandContainer.activePlayer.playbackState === MprisPlaybackState.Playing : false
                        trackProgress: islandContainer.trackProgress
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        currentCpuUsage: islandContainer.currentCpuUsage
                        currentRamUsage: islandContainer.currentRamUsage
                        currentTime: timeObj.currentTime
                        currentDateLabel: timeObj.currentDateLabel
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        isDropTargetActive: islandContainer.isDraggingWidgetFromLibrary
                            && islandContainer.draggedWidgetData !== null
                            && islandContainer.draggedWidgetData.sizeType === "circle"
                        onExpandRequested: islandContainer.showExpandedPlayer(false)
                        onWidgetLibraryRequested: function(mode, pageIndex, slotIndex) {
                            islandContainer.showWidgetLibrary(mode, pageIndex, slotIndex);
                        }
                        onCommandActionRequested: function(command) {
                            islandContainer.executeClickCommand(command);
                        }
                    }
                }
            }

            Loader {
                id: splitIconLoader
                anchors.fill: parent
                active: !root.overviewVisible && islandContainer.splitShowsIconOnly
                asynchronous: false
                visible: active

                sourceComponent: Component {
                    SplitIconLayer {
                        iconText: islandContainer.splitIcon
                        iconFontFamily: root.iconFontFamily
                        transitionProgress: islandContainer.swipeTransitionProgress
                        slideDirection: islandContainer.splitOriginSide
                        showCondition: true
                    }
                }
            }

            Loader {
                id: osdLayerLoader
                anchors.fill: parent
                active: !root.overviewVisible && islandContainer.splitUsesExtendedLayout
                asynchronous: false
                visible: active

                sourceComponent: Component {
                    OsdLayer {
                        iconText: islandContainer.splitIcon
                        progress: islandContainer.osdProgress
                        customText: islandContainer.osdCustomText
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        transitionProgress: islandContainer.swipeTransitionProgress
                        slideDirection: islandContainer.splitOriginSide
                        showCondition: true
                    }
                }
            }

            Loader {
                id: workspaceLayerLoader
                anchors.fill: parent
                active: !root.overviewVisible
                    && islandContainer.islandState === "long_capsule"
                    && (islandContainer.workspaceOriginSide !== "none"
                        || Math.abs(islandContainer.swipeTransitionProgress) < 0.001)
                asynchronous: false
                visible: active

                sourceComponent: Component {
                    WorkspaceLayer {
                        workspaceId: islandContainer.currentWs
                        displayText: "Workspace " + islandContainer.currentWs
                        textFontFamily: root.textFontFamily
                        textPixelSize: root.bodyFontSize
                        animateVisibility: islandContainer.restingState === "normal"
                        transitionProgress: islandContainer.swipeTransitionProgress
                        showCondition: true
                        slideDirection: islandContainer.workspaceOriginSide
                    }
                }
            }

            Loader {
                id: expandedPlayerLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real targetLoaderWidth: (userConfig ? userConfig.notchOpenWidth : 640) + dynamicResizeEngine.activeExtraWidthFull
                readonly property real targetLoaderHeight: {
                    const baseH = userConfig ? userConfig.notchOpenHeight : 190;
                    const shelfExtra = (item && item.currentPage === 0 && item.shelfExtraHeight)
                        ? item.shelfExtraHeight : 0;
                    return baseH + dynamicResizeEngine.activeExtraHeightFull + shelfExtra;
                }
                property real heldWidth: targetLoaderWidth
                property real heldHeight: targetLoaderHeight
                onTargetLoaderWidthChanged: {
                    if (targetLoaderWidth >= heldWidth || !islandContainer.expandedLayerVisible || islandContainer.closedOutgoingState !== "" || mainCapsule.width <= targetLoaderWidth + 1)
                        heldWidth = targetLoaderWidth;
                }
                onTargetLoaderHeightChanged: {
                    if (targetLoaderHeight >= heldHeight || !islandContainer.expandedLayerVisible || islandContainer.closedOutgoingState !== "" || mainCapsule.height <= targetLoaderHeight + 1)
                        heldHeight = targetLoaderHeight;
                }
                Connections {
                    target: mainCapsule
                    function onIsMorphingChanged() {
                        if (!mainCapsule.isMorphing) {
                            expandedPlayerLoader.heldWidth = expandedPlayerLoader.targetLoaderWidth;
                            expandedPlayerLoader.heldHeight = expandedPlayerLoader.targetLoaderHeight;
                        }
                    }
                }
                width: Math.max(targetLoaderWidth, heldWidth)
                height: Math.max(targetLoaderHeight, heldHeight)
                property bool warm: false
                active: islandContainer.expandedLayerVisible || warm
                asynchronous: false
                visible: opacity > 0.001
                layer.enabled: visible && mainCapsule.isMorphing && (islandContainer.closedOutgoingState !== "" || islandContainer.collapseInFlight || islandContainer.outgoingContentState !== "")
                layer.smooth: true
                enabled: islandContainer.expandedLayerVisible && islandContainer.contentRevealed && opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.expandedLayerVisible, "expanded")
                scale: islandContainer.expandedContentScale(islandContainer.expandedLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                z: islandContainer.expandedLayerVisible ? 2 : 0
                onActiveChanged: dynamicResizeEngine.updateRequestedSizes()

                Timer {
                    id: expandedPreloadTimer
                    interval: 350
                    running: true
                    repeat: false
                    onTriggered: expandedPlayerLoader.warm = true
                }

                function syncExpandedState() {
                    if (!item) return;
                    if (islandContainer.openTimerPageWhenExpanded && item.openTimerPage) {
                        item.openTimerPage();
                        islandContainer.openTimerPageWhenExpanded = false;
                    } else if (item.showPage) {
                        item.showPage(islandContainer.targetExpandedPage, true);
                    }
                    if (islandContainer.widgetStagingActive && islandContainer.stagedSizeType === "full") {
                        if (islandContainer.widgetLibraryPreEditMode)
                            item.isEditMode = true;
                    }
                    root.focusExpandedPlayer();
                    dynamicResizeEngine.updateRequestedSizes();
                    islandFileDropArea.refreshDropTarget();
                }

                onLoaded: {
                    if (islandContainer.expandedLayerVisible && islandContainer.contentRevealed) {
                        syncExpandedState();
                    } else {
                        dynamicResizeEngine.updateRequestedSizes();
                    }
                }

                Connections {
                    target: islandContainer
                    function onExpandedLayerVisibleChanged() {
                        if (islandContainer.expandedLayerVisible && islandContainer.contentRevealed) {
                            expandedPlayerLoader.syncExpandedState();
                        }
                    }
                }

                sourceComponent: Component {
                    ExpandedPlayerLayer {
                        initialPage: islandContainer.targetExpandedPage
                        onPageChanged: function(page) {
                            islandContainer.targetExpandedPage = page;
                            if (userConfig && userConfig.playerRememberLastPane) {
                                islandContainer.rememberedPlayerPage = page;
                                if (!expandedPlayerLoader.item || !expandedPlayerLoader.item.isPageSettling)
                                    userConfig.setActivePage("expanded", page);
                            }
                        }
                        onIsPageSettlingChanged: {
                            if (!isPageSettling && userConfig && userConfig.playerRememberLastPane) {
                                userConfig.setActivePage("expanded", islandContainer.targetExpandedPage);
                            }
                        }
                        hoveredSlotIndex: islandContainer.hoveredSlotIndex
                        isDraggingWidget: islandContainer.isDraggingWidgetFromLibrary && islandContainer.draggedWidgetData !== null && islandContainer.draggedWidgetData.sizeType === "full"
                        currentArtUrl: islandContainer.currentArtUrl
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        lyricsText: islandContainer.lyricsDisplayText
                        timePlayed: islandContainer.timePlayed
                        timeTotal: islandContainer.timeTotal
                        trackProgress: islandContainer.trackProgress
                        activePlayer: islandContainer.activePlayer
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        timerSelectedHours: islandContainer.timerSelectedHours
                        timerSelectedMinutes: islandContainer.timerSelectedMinutes
                        timerTotalSeconds: islandContainer.timerTotalSeconds
                        timerRemainingSeconds: islandContainer.timerRemainingSeconds
                        timerRunning: islandContainer.timerRunning
                        timerActive: islandContainer.timerActive
                        showCondition: islandContainer.expandedLayerVisible
                        onControlPressed: islandContainer.suppressCapsuleClick()
                        onBackgroundClicked: islandContainer.smartRestoreState()
                        onCloseRequested: islandContainer.smartRestoreState()
                        onWidgetLibraryRequested: function(mode, pageIndex, slotIndex) {
                            islandContainer.showWidgetLibrary(mode, pageIndex, slotIndex);
                        }
                        onShelfRequested: islandContainer.showFileShelf(true)
                        onKeyboardFocusRequested: islandContainer.requestExpandedPlayerKeyboardFocus()
                        onKeyboardFocusReleased: islandContainer.releaseExpandedPlayerKeyboardFocus()
                        onPreviousRequested: mediaController.previous()
                        onTimerToggleRequested: function(hours, minutes) {
                            islandContainer.toggleTimer(hours, minutes);
                        }
                        onTimerResetRequested: islandContainer.resetTimer()
                        onTimerDurationRequested: function(hours, minutes) {
                            if (!islandContainer.timerActive)
                                islandContainer.syncTimerDuration(hours, minutes);
                        }
                    }
                }
            }

            Loader {
                id: bluetoothExpandedLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: (userConfig ? userConfig.notchOpenWidth : 640) + dynamicResizeEngine.activeExtraWidthFull
                height: (userConfig ? userConfig.notchOpenHeight : 190) + dynamicResizeEngine.activeExtraHeightFull
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.bluetoothExpandedLayerVisible || islandContainer.isContentOutgoing("bluetooth_expanded")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.bluetoothExpandedLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.bluetoothExpandedLayerVisible, "bluetooth_expanded")
                scale: islandContainer.expandedContentScale(islandContainer.bluetoothExpandedLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                sourceComponent: Component {
                    BluetoothExpandedLayer {
                        device: islandContainer.bluetoothExpandedDevice
                        volumeLevel: islandContainer.currentVolume
                        iconText: ""
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        showCondition: islandContainer.bluetoothExpandedLayerVisible
                    }
                }
            }

            Loader {
                id: notificationLoader
                anchors.fill: parent
                active: islandContainer.notificationLayerVisible || (overlayUnloadGraceTimer.running && islandContainer.previousIslandState === "notification")
                asynchronous: false
                visible: opacity > 0.001
                opacity: islandContainer.notificationLayerVisible ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                sourceComponent: Component {
                    NotificationLayer {
                        appName: islandContainer.notificationAppName
                        summary: islandContainer.notificationSummary
                        body: islandContainer.notificationBody
                        expanded: islandContainer.notificationExpanded
                        toggleButton: userConfig.mouseButton(userConfig.dynamicIslandPrimaryButton)
                        iconText: root.notificationStatusIcon
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        showCondition: islandContainer.notificationLayerVisible
                        onExpansionToggleRequested: {
                            islandContainer.suppressCapsuleClick(true);
                            islandContainer.toggleNotificationExpansionIfNeeded();
                        }
                    }
                }
            }

            Loader {
                id: controlCenterLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 420
                height: item && item.powerViewActive ? 150 : 320 + (item ? item.controlCenterExtraHeight : 32)
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.controlCenterLayerVisible || root.anyConnectivityDetailMounted || islandContainer.isContentOutgoing("control_center")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !(islandContainer.controlCenterLayerVisible || root.anyConnectivityDetailMounted)
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.controlCenterLayerVisible, "control_center")
                scale: islandContainer.expandedContentScale(islandContainer.controlCenterLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                sourceComponent: Component {
                    ControlCenterLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        sliderIntroDelay: mainCapsule.morphDuration
                        currentTime: timeObj.currentTime
                        currentDateLabel: timeObj.currentDateLabel
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        volumeLevel: islandContainer.currentVolume
                        brightnessLevel: islandContainer.currentBrightness
                        currentWorkspace: islandContainer.currentWs
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        nightLightEnabled: root.shellRootController && root.shellRootController.nightLightEnabled !== undefined
                            ? root.shellRootController.nightLightEnabled
                            : false
                        showCondition: islandContainer.controlCenterLayerVisible
                        onFocusModeChanged: function(enabled) {
                            if (root.shellRootController && root.shellRootController.focusEnabled !== undefined)
                                root.shellRootController.focusEnabled = enabled;
                        }
                        onNightLightModeChanged: function(enabled) {
                            if (root.shellRootController && root.shellRootController.nightLightEnabled !== undefined)
                                root.shellRootController.nightLightEnabled = enabled;
                        }
                        onRequestNotification: function(appName, summary, body) {
                            islandContainer.showNotificationCapsule(appName, summary, body);
                        }
                        onConnectivityPanelRequested: function(kind, open) {
                            root.setConnectivityDetailVisible(kind, open);
                        }
                        weatherService: root.weatherService
                        onWeatherRequested: islandContainer.showWeather()
                        onCalendarRequested: islandContainer.showCalendar()
                        onClipboardRequested: islandContainer.showClipboard()
                    }
                }
            }

            Loader {
                id: notificationCenterLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 410
                height: item ? item.contentHeight : 200
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.notificationCenterLayerVisible || islandContainer.isContentOutgoing("notification_center")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.notificationCenterLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.notificationCenterLayerVisible, "notification_center")
                scale: islandContainer.expandedContentScale(islandContainer.notificationCenterLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                sourceComponent: Component {
                    NotificationCenterLayer {
                        notificationModel: islandContainer.notificationHistoryModel
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily

                        onClearAllRequested: {
                            islandContainer.notificationHistoryModel.clear();
                        }
                    }
                }
            }

            Loader {
                id: widgetLibraryLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(root.width - 48, 700)
                height: 520
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                active: islandContainer.islandState === "widget_library" || islandContainer.isDraggingWidgetFromLibrary || islandContainer.isContentOutgoing("widget_library")
                asynchronous: false
                visible: opacity > 0.001
                opacity: ((islandContainer.isDraggingWidgetFromLibrary ? 0.0 : 1.0)) * islandContainer.expandedContentOpacity(islandContainer.widgetLibraryLayerVisible, "widget_library")
                scale: islandContainer.expandedContentScale(islandContainer.widgetLibraryLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                z: 100

                sourceComponent: Component {
                    WidgetLibraryLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        targetMode: islandContainer.widgetLibraryTargetMode
                        targetPageIndex: islandContainer.widgetLibraryTargetPageIndex
                        targetSlotIndex: islandContainer.widgetLibraryTargetSlotIndex
                        showCondition: islandContainer.islandState === "widget_library"
                        currentArtUrl: islandContainer.currentArtUrl
                        currentTrack: islandContainer.currentTrack
                        currentArtist: islandContainer.currentArtist
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        currentCpuUsage: islandContainer.currentCpuUsage
                        currentRamUsage: islandContainer.currentRamUsage
                        currentTime: timeObj.currentTime
                        currentDateLabel: timeObj.currentDateLabel
                        onCloseRequested: islandContainer.smartRestoreState()
                        onWidgetStaged: function(widgetId, sizeType, slotSpan) {
                            islandContainer.stageWidgetForPlacement(widgetId, sizeType, slotSpan);
                        }
                        onWidgetDragStarted: function(widgetId, sizeType, slotSpan, winX, winY) {
                            islandContainer.handleWidgetDragStarted(widgetId, sizeType, slotSpan, winX, winY);
                        }
                        onWidgetDragMoved: function(winX, winY) {
                            islandContainer.handleWidgetDragMoved(winX, winY);
                        }
                        onWidgetDragEnded: function(winX, winY) {
                            islandContainer.handleWidgetDragEnded(winX, winY);
                        }
                    }
                }
            }

            Loader {
                id: wallpaperPickerLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 1100
                height: 260
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.wallpaperPickerLayerVisible || islandContainer.isContentOutgoing("wallpaper_picker")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.wallpaperPickerLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.wallpaperPickerLayerVisible, "wallpaper_picker")
                scale: islandContainer.expandedContentScale(islandContainer.wallpaperPickerLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: if (islandContainer.wallpaperPickerLayerVisible) root.focusWallpaperPicker()

                sourceComponent: Component {
                    WallpaperPickerLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        activeWallpaper: root.wallpaperPickerActiveWallpaper
                        showCondition: islandContainer.wallpaperPickerLayerVisible
                        onWallpaperApplied: filePath => root.wallpaperPickerActiveWallpaper = filePath
                        onWallpaperApplySucceeded: filePath => root.handleWallpaperApplySucceeded(filePath)
                        onCloseRequested: islandContainer.smartRestoreState()
                    }
                }
            }

            Loader {
                id: applicationLauncherLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 1100
                height: 260
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.applicationLauncherLayerVisible || islandContainer.isContentOutgoing("application_launcher")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.applicationLauncherLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.applicationLauncherLayerVisible, "application_launcher")
                scale: islandContainer.expandedContentScale(islandContainer.applicationLauncherLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: if (islandContainer.applicationLauncherLayerVisible) root.focusApplicationLauncher()

                sourceComponent: Component {
                    ApplicationLauncherLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        showCondition: islandContainer.applicationLauncherLayerVisible
                        onCloseRequested: islandContainer.smartRestoreState()
                    }
                }
            }

            Loader {
                id: fileShelfLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: (userConfig && userConfig.notchExpandedPaddingVertical !== undefined) ? userConfig.notchExpandedPaddingVertical : 6
                anchors.bottomMargin: (userConfig && userConfig.notchExpandedPaddingVertical !== undefined) ? userConfig.notchExpandedPaddingVertical : 6
                width: Math.max(100, (userConfig ? userConfig.notchOpenWidth : 640) - 2 * ((userConfig && userConfig.notchExpandedPaddingHorizontal !== undefined) ? userConfig.notchExpandedPaddingHorizontal : 8))
                height: Math.max(60, (userConfig ? userConfig.notchOpenHeight : 190) + (item ? item.extraHeight : 0) - 2 * ((userConfig && userConfig.notchExpandedPaddingVertical !== undefined) ? userConfig.notchExpandedPaddingVertical : 6))
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                active: islandContainer.fileShelfLayerVisible || islandContainer.isContentOutgoing("file_shelf")
                asynchronous: false
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.fileShelfLayerVisible, "file_shelf")
                scale: islandContainer.expandedContentScale(islandContainer.fileShelfLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: {
                    if (islandContainer.fileShelfOpenedManually)
                        root.focusFileShelf();
                }

                sourceComponent: Component {
                    FileShelfLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        showCondition: islandContainer.fileShelfLayerVisible
                        dropPreviewOnly: !islandContainer.fileShelfOpenedManually
                        batteryCapacity: islandContainer.batteryCapacity
                        isCharging: islandContainer.isCharging
                        cameraMirrorActive: expandedPlayerLoader.item ? expandedPlayerLoader.item.cameraMirrorActive : false
                        isEditMode: expandedPlayerLoader.item ? expandedPlayerLoader.item.isEditMode : false
                        currentPage: expandedPlayerLoader.item ? expandedPlayerLoader.item.currentPage : 0
                        onCloseRequested: islandContainer.smartRestoreState()
                        onShelfRequested: {
                            islandContainer.showExpandedPlayer(false, islandContainer.preFileShelfPage);
                        }
                        onPageSelected: (idx) => {
                            islandContainer.showExpandedPlayer(false, idx);
                        }
                        onCameraToggleRequested: {
                            if (expandedPlayerLoader.item) {
                                expandedPlayerLoader.item.cameraMirrorActive = !expandedPlayerLoader.item.cameraMirrorActive;
                            }
                        }
                        onEditModeToggleRequested: {
                            if (expandedPlayerLoader.item) {
                                expandedPlayerLoader.item.isEditMode = !expandedPlayerLoader.item.isEditMode;
                            }
                        }
                    }
                }
            }

            Loader {
                id: clipboardLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 520
                height: item && item.imgFullPreview ? 400 : 350
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.clipboardLayerVisible || islandContainer.isContentOutgoing("clipboard")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.clipboardLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.clipboardLayerVisible, "clipboard")
                scale: islandContainer.expandedContentScale(islandContainer.clipboardLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: if (islandContainer.clipboardLayerVisible) root.focusClipboard()

                sourceComponent: Component {
                    ClipboardLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        showCondition: islandContainer.clipboardLayerVisible
                        onCloseRequested: islandContainer.smartRestoreState()
                    }
                }
            }

            Loader {
                id: weatherLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 460
                height: 340
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.weatherLayerVisible || islandContainer.isContentOutgoing("weather")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.weatherLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.weatherLayerVisible, "weather")
                scale: islandContainer.expandedContentScale(islandContainer.weatherLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: if (islandContainer.weatherLayerVisible) islandContainer.forceActiveFocus()

                sourceComponent: Component {
                    WeatherLayer {
                        weatherService: root.weatherService
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        showCondition: islandContainer.weatherLayerVisible
                        onCloseRequested: islandContainer.smartRestoreState()
                    }
                }
            }

            Loader {
                id: calendarLoader
                anchors.top: !root.isBottom ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.horizontalCenter: parent.horizontalCenter
                width: 420
                height: 340
                layer.enabled: visible && mainCapsule.isMorphing
                layer.smooth: true
                // Pre-warmed while idle (see panelPrewarmTimer) and kept resident.
                property bool warm: false
                active: warm || islandContainer.calendarLayerVisible || islandContainer.isContentOutgoing("calendar")
                // Idle pre-warm incubates across frames; opening the panel flips this
                // to false, which forces any in-flight load to finish synchronously so
                // `item` is ready in the same turn as the state change.
                asynchronous: !islandContainer.calendarLayerVisible
                visible: opacity > 0.001
                opacity: islandContainer.expandedContentOpacity(islandContainer.calendarLayerVisible, "calendar")
                scale: islandContainer.expandedContentScale(islandContainer.calendarLayerVisible)
                transformOrigin: root.isBottom ? Item.Bottom : Item.Top
                Behavior on opacity {
                    // Morph-driven values are written directly every frame; only
                    // at-rest gate changes (overview, drag-from-library) animate.
                    enabled: !capsuleMorph.running
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                onLoaded: if (islandContainer.calendarLayerVisible) islandContainer.forceActiveFocus()

                sourceComponent: Component {
                    CalendarLayer {
                        iconFontFamily: root.iconFontFamily
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        showCondition: islandContainer.calendarLayerVisible
                        onCloseRequested: islandContainer.smartRestoreState()
                    }
                }
            }

            DropArea {
                id: islandFileDropArea
                z: 10000
                anchors.fill: parent
                anchors.bottomMargin: !(islandContainer.expandedLayerVisible && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0) ? -32 : 0
                anchors.leftMargin: !(islandContainer.expandedLayerVisible && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0) ? -32 : 0
                anchors.rightMargin: !(islandContainer.expandedLayerVisible && expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage === 0) ? -32 : 0
                enabled: islandContainer.expandedLayerVisible
                    || islandContainer.fileShelfCanAutoOpen

                property point lastDragPoint: Qt.point(-1, -1)
                property bool hasDrag: false

                function refreshDropTarget() {
                    if (!hasDrag || lastDragPoint.x < 0)
                        return;
                    const expanded = expandedPlayerLoader.item;
                    const shelf = fileShelfLoader.item;
                    if (expanded && (expanded.currentPage === undefined || expanded.currentPage === 0)) {
                        const expandedPoint = islandFileDropArea.mapToItem(expanded, lastDragPoint.x, lastDragPoint.y);
                        expanded.updateExternalDropPoint(expandedPoint);
                    } else if (shelf) {
                        const shelfPoint = islandFileDropArea.mapToItem(shelf, lastDragPoint.x, lastDragPoint.y);
                        shelf.updateExternalDropPoint(shelfPoint);
                    }
                }

                onEntered: drag => {
                    if (!root.dragCarriesFiles(drag)) {
                        drag.accepted = false;
                        return;
                    }

                    hasDrag = true;
                    lastDragPoint = Qt.point(drag.x, drag.y);

                    if (!islandContainer.expandedLayerVisible || (expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage !== 0))
                        islandContainer.showExpandedPlayer(false, 0);
                    root.showAutoHiddenIsland("state");

                    const expanded = expandedPlayerLoader.item;
                    const shelf = fileShelfLoader.item;
                    if (expanded && expanded.currentPage === 0) {
                        const expandedPoint = islandFileDropArea.mapToItem(expanded, drag.x, drag.y);
                        expanded.updateExternalDropPoint(expandedPoint);
                        if (expanded.isPointInLocalSend && expanded.isPointInLocalSend(expandedPoint)) {
                            drag.accepted = false;
                            return;
                        }
                    } else if (shelf) {
                        const shelfPoint = islandFileDropArea.mapToItem(shelf, drag.x, drag.y);
                        shelf.updateExternalDropPoint(shelfPoint);
                        if (shelf.isPointInLocalSend && shelf.isPointInLocalSend(shelfPoint)) {
                            drag.accepted = false;
                            return;
                        }
                    }
                    drag.accept(Qt.CopyAction);
                }

                onPositionChanged: drag => {
                    hasDrag = true;
                    lastDragPoint = Qt.point(drag.x, drag.y);

                    const expanded = expandedPlayerLoader.item;
                    const shelf = fileShelfLoader.item;
                    if (expanded && expanded.currentPage === 0) {
                        const expandedPoint = islandFileDropArea.mapToItem(expanded, drag.x, drag.y);
                        expanded.updateExternalDropPoint(expandedPoint);
                        if (expanded.isPointInLocalSend && expanded.isPointInLocalSend(expandedPoint)) {
                            drag.accepted = false;
                            return;
                        }
                    } else if (shelf) {
                        const shelfPoint = islandFileDropArea.mapToItem(shelf, drag.x, drag.y);
                        shelf.updateExternalDropPoint(shelfPoint);
                        if (shelf.isPointInLocalSend && shelf.isPointInLocalSend(shelfPoint)) {
                            drag.accepted = false;
                            return;
                        }
                    }
                    drag.accept(Qt.CopyAction);
                }

                onExited: {
                    hasDrag = false;
                    lastDragPoint = Qt.point(-1, -1);
                    const expanded = expandedPlayerLoader.item;
                    const shelf = fileShelfLoader.item;
                    if (expanded)
                        expanded.updateExternalDropPoint(null);
                    if (shelf)
                        shelf.updateExternalDropPoint(null);
                    islandContainer.closeAutoOpenedFileShelf();
                }

                onDropped: drop => {
                    hasDrag = false;
                    lastDragPoint = Qt.point(-1, -1);
                    if (!root.dragCarriesFiles(drop)) {
                        drop.accepted = false;
                        return;
                    }

                    const expanded = expandedPlayerLoader.item;
                    const shelf = fileShelfLoader.item;
                    if (expanded && expanded.currentPage === 0) {
                        const expandedPoint = islandFileDropArea.mapToItem(expanded, drop.x, drop.y);
                        if (expanded.isPointInLocalSend && expanded.isPointInLocalSend(expandedPoint)) {
                            drop.accepted = false;
                            return;
                        }
                    } else if (shelf) {
                        const shelfPoint = islandFileDropArea.mapToItem(shelf, drop.x, drop.y);
                        if (shelf.isPointInLocalSend && shelf.isPointInLocalSend(shelfPoint)) {
                            drop.accepted = false;
                            return;
                        }
                    }

                    if (expanded)
                        expanded.updateExternalDropPoint(null);
                    if (shelf)
                        shelf.updateExternalDropPoint(null);

                    const added = root.addFilesFromDrop(drop);
                    if (added === 0) {
                        const targetShelf = (expanded && expanded.currentPage === 0) ? expanded : shelf;
                        if (targetShelf && targetShelf.selectByUrls) {
                            if (drop.hasUrls && drop.urls)
                                targetShelf.selectByUrls(drop.urls);
                            else if (drop.formats && drop.formats.indexOf("application/x-tide-island-shelf-item") >= 0)
                                targetShelf.selectByUrls([drop.getDataAsString("application/x-tide-island-shelf-item")]);
                            else if (drop.formats && drop.formats.indexOf("text/uri-list") >= 0)
                                targetShelf.selectByUrls([drop.getDataAsString("text/uri-list")]);
                        }
                    }

                    drop.accept(Qt.CopyAction);
                    islandContainer.fileShelfOpenedManually = true;
                    islandContainer.stopAutoHideTimer();
                }
            }

            Rectangle {
                z: 9999
                anchors.fill: parent
                radius: mainCapsule.radius
                color: StyleTokens.transparent
                border.width: 0
                visible: false
            }

            Loader {
                id: overviewLoader

                anchors.fill: parent
                active: root.overviewLoaderActive
                asynchronous: false
                visible: root.overviewContentVisible

                onStatusChanged: {
                    if (status === Loader.Ready && root.overviewPreparing) {
                        root.beginOverviewOpening();
                        root.focusOverview();
                    }
                }

                sourceComponent: Component {
                    WorkspaceOverviewScene {
                        screen: root.screen
                        showCondition: root.overviewVisible
                        previewsEnabled: root.overviewContentVisible
                        textFontFamily: root.textFontFamily
                        heroFontFamily: root.heroFontFamily
                        wallpaperPath: root.overviewWallpaperSource
                        windowCornerRadius: root.overviewWindowCornerRadius
                        onCloseRequested: root.closeOverviewEverywhere()
                    }
                }
            }

        }

        Item {
            id: fileShelfBubble

            readonly property int bubbleSize: 36

            width: bubbleSize
            height: bubbleSize
            x: {
                if (root.isLeftAligned) {
                    return mainCapsule.x + mainCapsule.width + 8;
                }
                if (root.isRightAligned) {
                    return (timerBubble.mounted && timerBubble.reveal > 0.1)
                        ? (mainCapsule.x - width - timerBubble.width - 16)
                        : (mainCapsule.x - width - 8);
                }
                return mainCapsule.x - width - 8;
            }
            y: mainCapsule.y + mainCapsule.height / 2 - height / 2
            z: 6
            visible: islandContainer.fileShelfBubbleWanted
            opacity: root.autoHideProgress * root.animatedCircleOpacity
            scale: fileShelfBubbleMouseArea.pressed ? 0.92 : (fileShelfBubbleMouseArea.containsMouse ? 1.08 : (0.96 + root.autoHideProgress * 0.04))
            transformOrigin: Item.Center

            Behavior on opacity {
                NumberAnimation { duration: StyleTokens.durationFast }
            }
            Behavior on scale {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: (userConfig && userConfig.islandBackgroundOpacity !== undefined)
                    ? Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)
                    : StyleTokens.panel
                border.width: 1
                border.color: StyleTokens.inputBorder

                Behavior on color { ColorAnimation { duration: 180 } }
                Behavior on border.color { ColorAnimation { duration: 180 } }

                Text {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -0.5
                    text: "󰤱"
                    color: StyleTokens.textPrimary
                    font.family: root.iconFontFamily
                    font.pixelSize: 15

                    Behavior on color { ColorAnimation { duration: 180 } }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: -2
                    anchors.bottomMargin: -2
                    width: Math.max(17, countText.implicitWidth + 8)
                    height: 17
                    radius: height / 2
                    color: StyleTokens.accent
                    border.width: 2
                    border.color: (userConfig && userConfig.islandBackgroundOpacity !== undefined)
                        ? Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)
                        : StyleTokens.panel

                    Behavior on border.color { ColorAnimation { duration: 180 } }

                    Text {
                        id: countText
                        anchors.centerIn: parent
                        text: FileShelf.count > 99 ? "99+" : String(FileShelf.count)
                        color: StyleTokens.textOnAccent
                        font.family: root.textFontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }
                }
            }

            MouseArea {
                id: fileShelfBubbleMouseArea
                anchors.fill: parent
                enabled: fileShelfBubble.visible && root.autoHideProgress > 0.5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    islandContainer.showFileShelf(true);
                    root.showAutoHiddenIsland("state");
                }
            }
        }

        Item {
            id: timerBubble

            property bool mounted: islandContainer.timerBubbleWanted
            property real reveal: islandContainer.timerBubbleWanted ? 1 : 0
            readonly property int bubbleSize: 34
            readonly property real shownX: {
                if (root.isRightAligned) {
                    return mainCapsule.x - width - 8;
                }
                if (root.isLeftAligned) {
                    return fileShelfBubble.visible
                        ? (mainCapsule.x + mainCapsule.width + fileShelfBubble.width + 16)
                        : (mainCapsule.x + mainCapsule.width + 8);
                }
                return mainCapsule.x + mainCapsule.width + 8;
            }
            readonly property real hiddenX: {
                if (root.isRightAligned) {
                    return mainCapsule.x - width * 0.38;
                }
                return mainCapsule.x + mainCapsule.width - width * 0.62;
            }
            readonly property real centerY: mainCapsule.y + mainCapsule.height / 2 - height / 2

            width: bubbleSize
            height: bubbleSize
            x: hiddenX + (shownX - hiddenX) * reveal
            y: centerY + (1 - reveal) * 10
            z: 6
            visible: mounted
            opacity: reveal * root.autoHideProgress * root.animatedCircleOpacity
            scale: (0.55 + reveal * 0.45) * (0.96 + root.autoHideProgress * 0.04) * (1 + islandContainer.timerCompletionPulse * 0.12)
            transformOrigin: Item.Center

            Connections {
                target: islandContainer

                function onTimerBubbleWantedChanged() {
                    timerBubbleShowAnimation.stop();
                    timerBubbleHideAnimation.stop();

                    if (islandContainer.timerBubbleWanted) {
                        timerBubble.mounted = true;
                        timerBubbleShowAnimation.restart();
                    } else {
                        timerBubbleHideAnimation.restart();
                    }
                }

                function onTimerProgressChanged() {
                    timerBubbleRing.requestPaint();
                }

                function onTimerRemainingSecondsChanged() {
                    timerBubbleRing.requestPaint();
                }

                function onTimerTotalSecondsChanged() {
                    timerBubbleRing.requestPaint();
                }

                function onTimerCompletionAnimatingChanged() {
                    timerBubbleRing.requestPaint();
                }

                function onTimerCompletionFlashChanged() {
                    timerBubbleRing.requestPaint();
                }
            }

            NumberAnimation {
                id: timerBubbleShowAnimation

                target: timerBubble
                property: "reveal"
                from: timerBubble.reveal
                to: 1
                duration: 360
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                id: timerBubbleHideAnimation

                target: timerBubble
                property: "reveal"
                from: timerBubble.reveal
                to: 0
                duration: 280
                easing.type: Easing.InCubic
                onStopped: {
                    if (!islandContainer.timerBubbleWanted && timerBubble.reveal <= 0.001)
                        timerBubble.mounted = false;
                }
            }

            SequentialAnimation {
                id: timerBubbleCompletionAnimation

                running: islandContainer.timerCompletionAnimating

                onStarted: {
                    timerBubbleShowAnimation.stop();
                    timerBubbleHideAnimation.stop();
                    timerBubble.mounted = true;
                    timerBubble.reveal = 1;
                }

                onStopped: {
                    if (islandContainer.timerCompletionAnimating)
                        islandContainer.timerCompletionAnimating = false;
                    islandContainer.timerCompletionPulse = 0;
                    islandContainer.timerCompletionFlash = 0;
                    timerBubbleRing.requestPaint();
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: islandContainer
                        property: "timerCompletionPulse"
                        from: 0
                        to: 1
                        duration: 140
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        target: islandContainer
                        property: "timerCompletionFlash"
                        from: 0
                        to: 1
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: islandContainer
                        property: "timerCompletionPulse"
                        from: 1
                        to: 0
                        duration: 380
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        target: islandContainer
                        property: "timerCompletionFlash"
                        from: 1
                        to: 0
                        duration: 380
                        easing.type: Easing.InOutQuad
                    }
                }

                PauseAnimation {
                    duration: 380
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: width / 2
                color: (userConfig && userConfig.islandBackgroundOpacity !== undefined)
                    ? Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)
                    : StyleTokens.panel

                Behavior on color { ColorAnimation { duration: 180 } }
            }

            Canvas {
                id: timerBubbleRing

                anchors.fill: parent
                anchors.margins: 1

                Component.onCompleted: requestPaint()
                onVisibleChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const centerX = width / 2;
                    const centerY = height / 2;
                    const completionActive = islandContainer.timerCompletionAnimating;
                    const flash = Math.max(0, Math.min(1, islandContainer.timerCompletionFlash));
                    const lineWidth = completionActive ? 3 + flash : 3;
                    const radius = Math.min(width, height) / 2 - lineWidth / 2;
                    const progress = Math.max(0, Math.min(1, islandContainer.timerProgress));
                    const startAngle = -Math.PI / 2;
                    const endAngle = startAngle - Math.PI * 2 * progress;

                    ctx.clearRect(0, 0, width, height);
                    ctx.lineCap = "round";
                    ctx.lineWidth = lineWidth;

                    ctx.beginPath();
                    ctx.strokeStyle = StyleTokens.isDark ? "#303036" : "#d1d1d6";
                    ctx.arc(centerX, centerY, radius, 0, Math.PI * 2);
                    ctx.stroke();

                    if (completionActive) {
                        if (flash > 0) {
                            ctx.beginPath();
                            ctx.lineWidth = lineWidth + 1.5;
                            ctx.strokeStyle = "rgba(255, 204, 0, " + (0.18 * flash) + ")";
                            ctx.arc(centerX, centerY, radius, 0, Math.PI * 2);
                            ctx.stroke();
                        }

                        ctx.beginPath();
                        ctx.lineWidth = lineWidth;
                        ctx.strokeStyle = "rgba(255, 204, 0, " + (0.72 + 0.28 * flash) + ")";
                        ctx.arc(centerX, centerY, radius, 0, Math.PI * 2);
                        ctx.stroke();
                    } else if (progress > 0) {
                        ctx.beginPath();
                        ctx.strokeStyle = "#ffcc00";
                        ctx.arc(centerX, centerY, radius, startAngle, endAngle, true);
                        ctx.stroke();
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -1
                text: "󰔛"
                color: StyleTokens.textPrimary
                font.pixelSize: root.iconFontSize - 1
                font.family: root.iconFontFamily
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter

                Behavior on color { ColorAnimation { duration: 180 } }
            }

            MouseArea {
                id: timerBubbleMouseArea
                anchors.fill: parent
                enabled: timerBubble.mounted && root.autoHideProgress > 0.5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    if (root.autoHideEnabled) {
                        root.autoHidePointerInside = true;
                        root.showAutoHiddenIsland();
                    }
                }
                onExited: {
                    if (root.autoHideEnabled) {
                        root.autoHidePointerInside = false;
                        root.scheduleAutoHide();
                    }
                }
                onClicked: islandContainer.showExpandedTimerPage()
            }
        }

        ConnectivityDetailShell {
            id: wifiConnectivityDetailShell

            open: root.wifiConnectivityDetailOpen
            mounted: root.wifiConnectivityDetailMounted
            rightSide: root.isLeftAligned ? true : (root.isRightAligned ? false : false)
            panelKind: "wifi"
            provider: controlCenterLoader.item
            mainCapsule: mainCapsule
            availableWidth: root.width
            detailWidth: root.connectivityDetailWidth
            detailHeight: root.connectivityDetailHeight
            detailGap: root.connectivityDetailGap
            iconFontFamily: root.iconFontFamily
            textFontFamily: root.textFontFamily
            heroFontFamily: root.heroFontFamily
        }

        ConnectivityDetailShell {
            id: bluetoothConnectivityDetailShell

            open: root.bluetoothConnectivityDetailOpen
            mounted: root.bluetoothConnectivityDetailMounted
            rightSide: root.isLeftAligned ? true : (root.isRightAligned ? false : true)
            panelKind: "bluetooth"
            provider: controlCenterLoader.item
            mainCapsule: mainCapsule
            availableWidth: root.width
            detailWidth: root.connectivityDetailWidth
            detailHeight: root.connectivityDetailHeight
            detailGap: root.connectivityDetailGap
            iconFontFamily: root.iconFontFamily
            textFontFamily: root.textFontFamily
            heroFontFamily: root.heroFontFamily
        }

        ConnectivityDetailShell {
            id: powerConnectivityDetailShell

            open: root.powerConnectivityDetailOpen
            mounted: root.powerConnectivityDetailMounted
            rightSide: root.isLeftAligned ? true : (root.isRightAligned ? false : true)
            panelKind: "power"
            provider: controlCenterLoader.item
            mainCapsule: mainCapsule
            availableWidth: root.width
            detailWidth: 260
            detailHeight: 88
            detailGap: root.connectivityDetailGap
            iconFontFamily: root.iconFontFamily
            textFontFamily: root.textFontFamily
            heroFontFamily: root.heroFontFamily
        }

        // Drag proxy / ghost following pointer during widget library drag
        Item {
            id: dragGhostBadge
            z: 99999
            visible: islandContainer.isDraggingWidgetFromLibrary && islandContainer.draggedWidgetData !== null
            x: Math.round(islandContainer.dragPointerPos.x - width / 2)
            y: Math.round(islandContainer.dragPointerPos.y - height - 14)
            width: ghostRow.implicitWidth + 24
            height: 34

            Rectangle {
                anchors.fill: parent
                radius: 17
                color: "#161618"
                border.width: 1
                border.color: "#26ffffff"
                opacity: 0.96

                Row {
                    id: ghostRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (!islandContainer.draggedWidgetData) return "";
                            const w = WidgetRegistry.getWidget(islandContainer.draggedWidgetData.widgetId);
                            return w ? w.name : islandContainer.draggedWidgetData.widgetId;
                        }
                        font.family: root.textFontFamily
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: "white"
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: sizeBadgeText.implicitWidth + 10
                        height: 18
                        radius: 9
                        color: "#1fffffff"
                        border.width: 1
                        border.color: "#26ffffff"

                        Text {
                            id: sizeBadgeText
                            anchors.centerIn: parent
                            text: {
                                if (!islandContainer.draggedWidgetData) return "";
                                const st = islandContainer.draggedWidgetData.sizeType;
                                return st === "full" ? "Full" : (st === "minimum" ? "Min" : "Circle");
                            }
                            font.family: root.textFontFamily
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: "white"
                        }
                    }
                }
            }
        }

        // Floating Staging Tray: Holds staged widget beneath the notch while user navigates pages
        Item {
            id: stagingTrayItem
            z: 95
            visible: islandContainer.widgetStagingActive && islandContainer.stagedWidgetId !== ""
            opacity: visible ? 1.0 : 0.0
            scale: visible ? 1.0 : 0.94
            width: trayContentRow.implicitWidth + 24
            height: trayContentRow.implicitHeight + 16
            x: Math.max(16, Math.min(root.width - width - 16, Math.round(mainCapsule.x + mainCapsule.width / 2 - width / 2)))
            y: root.isBottom
                ? Math.round(mainCapsule.y - height - 12)
                : Math.round(mainCapsule.y + mainCapsule.height + 12)

            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: Math.min(22, height / 2)
                color: "#161618"
                border.width: 1
                border.color: "#1fffffff"
                clip: true

                Row {
                    id: trayContentRow
                    anchors.centerIn: parent
                    spacing: 12

                    // 1. Only the widget example
                    Rectangle {
                        id: widgetPreviewBox
                        anchors.verticalCenter: parent.verticalCenter
                        width: {
                            if (islandContainer.stagedSizeType === "circle") return 48;
                            if (islandContainer.stagedSizeType === "minimum") return 200;
                            return islandContainer.stagedSlotSpan >= 2 ? 260 : 190;
                        }
                        height: {
                            if (islandContainer.stagedSizeType === "circle") return 48;
                            if (islandContainer.stagedSizeType === "minimum") return 36;
                            return 60;
                        }
                        radius: islandContainer.stagedSizeType === "circle" ? 24 : (islandContainer.stagedSizeType === "minimum" ? 18 : 12)
                        color: "#000000"
                        border.width: 1
                        border.color: "#14ffffff"
                        clip: true

                        Loader {
                            anchors.fill: parent
                            anchors.margins: islandContainer.stagedSizeType === "full" ? 3 : 0
                            source: (islandContainer.stagedWidgetId !== "")
                                ? WidgetRegistry.getComponentUrl(islandContainer.stagedWidgetId, islandContainer.stagedSizeType)
                                : ""

                            onLoaded: {
                                if (item) {
                                    item.widgetContext = islandContainer.stagingWidgetContext;
                                    item.slotSpan = islandContainer.stagedSlotSpan;
                                    item.isEditMode = false;
                                }
                            }
                            onStatusChanged: {
                                if (status === Loader.Ready && item) {
                                    item.widgetContext = islandContainer.stagingWidgetContext;
                                    item.slotSpan = islandContainer.stagedSlotSpan;
                                    item.isEditMode = false;
                                }
                            }

                        }
                    }

                    // 2. Up to 3 subtle buttons to add to the 3 possible slots
                    Row {
                        id: slotButtonsRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        readonly property int slotCount: {
                            if (islandContainer.stagedSizeType === "circle") return 1;
                            if (!userConfig || !userConfig.widgetLayouts) return 3;
                            const mode = islandContainer.stagedSizeType === "full" ? "expanded" : "minimum";
                            const layout = userConfig.widgetLayouts[mode];
                            if (!layout || !layout.pages || layout.pages.length === 0) return 3;
                            const pageIdx = (mode === "expanded")
                                ? ((expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage !== undefined)
                                    ? expandedPlayerLoader.item.currentPage : islandContainer.targetExpandedPage)
                                : (closedWidgetLoader.item ? closedWidgetLoader.item.currentPageIndex : 0);
                            const page = layout.pages[Math.max(0, Math.min(layout.pages.length - 1, pageIdx))];
                            return Math.min(3, Math.max(1, page && page.slots !== undefined ? page.slots : 3));
                        }

                        Repeater {
                            model: slotButtonsRow.slotCount

                            Rectangle {
                                readonly property int slotIndex: index
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(54, slotBtnText.implicitWidth + 16)
                                height: 30
                                radius: 8
                                color: slotBtnMouse.pressed
                                    ? "#38ffffff"
                                    : (slotBtnMouse.containsMouse ? "#24ffffff" : "#14ffffff")
                                border.width: 1
                                border.color: slotBtnMouse.containsMouse ? "#33ffffff" : "#14ffffff"

                                Text {
                                    id: slotBtnText
                                    anchors.centerIn: parent
                                    text: islandContainer.stagedSizeType === "circle" ? "Place Widget" : ("Slot " + (parent.slotIndex + 1))
                                    font.family: root.textFontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: slotBtnMouse.containsMouse ? "#ffffff" : "#c4c4c8"
                                }

                                MouseArea {
                                    id: slotBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        let targetPage = 0;
                                        if (islandContainer.stagedSizeType === "full") {
                                            targetPage = (expandedPlayerLoader.item && expandedPlayerLoader.item.currentPage !== undefined)
                                                ? expandedPlayerLoader.item.currentPage
                                                : islandContainer.targetExpandedPage;
                                        } else if (islandContainer.stagedSizeType === "minimum") {
                                            targetPage = closedWidgetLoader.item ? closedWidgetLoader.item.currentPageIndex : 0;
                                        } else if (islandContainer.stagedSizeType === "circle") {
                                            targetPage = circleClosedLoader.item ? circleClosedLoader.item.currentPageIndex : 0;
                                        }
                                        islandContainer.commitStagedWidgetToSlot(targetPage, parent.slotIndex);
                                    }
                                }
                            }
                        }
                    }

                    // 3. Subtle close/cancel button
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        height: 26
                        radius: 13
                        color: cancelStageMouse.pressed
                            ? "#33ffffff"
                            : (cancelStageMouse.containsMouse ? "#1fffffff" : "#0fffffff")
                        border.width: 1
                        border.color: cancelStageMouse.containsMouse ? "#2effffff" : "#0fffffff"

                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: root.iconFontFamily
                            font.pixelSize: 11
                            color: cancelStageMouse.containsMouse ? "#ffffff" : "#88888e"
                        }

                        MouseArea {
                            id: cancelStageMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: islandContainer.cancelWidgetStaging()
                        }
                    }
                }
            }
        }
    }

    MouseArea {
        id: autoHideRevealArea

        x: root.autoHideRevealX
        y: root.isBottom ? root.height - height : 0
        z: -1
        width: root.autoHideRevealWidth
        height: root.autoHideRevealHeight
        enabled: root.autoHideEnabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onEntered: {
            root.autoHidePointerInside = true;
            root.showAutoHiddenIsland("edge");
        }

        onExited: {
            if (!capsuleHoverHandler.hovered) {
                root.autoHidePointerInside = false;
                root.scheduleAutoHide();
            }
        }

        onPressed: {
            root.autoHidePointerInside = true;
            root.showAutoHiddenIsland("edge");
        }
    }

    IslandRootGestureArea {
        anchors.fill: parent
        enabled: root.topGestureInputActive
        islandController: islandContainer
        capsule: mainCapsule
    }

    // Floating drag proxy item following mouse when dragging widget from library
    Item {
        id: widgetDragProxy
        visible: islandContainer.isDraggingWidgetFromLibrary && islandContainer.draggedWidgetData !== null
        z: 999999
        width: 140
        height: 38
        x: islandContainer.dragPointerPos.x - width / 2
        y: islandContainer.dragPointerPos.y - height / 2

        Rectangle {
            anchors.fill: parent
            radius: 19
            color: "#161618"
            border.width: 1
            border.color: "#2effffff"
            opacity: 0.96

            Row {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: root.iconFontFamily
                    font.pixelSize: 14
                    color: "white"
                    text: {
                        if (!islandContainer.draggedWidgetData) return "";
                        const info = WidgetRegistry.getWidget(islandContainer.draggedWidgetData.widgetId);
                        return info ? info.icon : "󰐕";
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: {
                            if (!islandContainer.draggedWidgetData) return "";
                            const info = WidgetRegistry.getWidget(islandContainer.draggedWidgetData.widgetId);
                            return info ? info.name : islandContainer.draggedWidgetData.widgetId;
                        }
                        font.family: root.textFontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: "white"
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        text: {
                            if (!islandContainer.draggedWidgetData) return "";
                            const st = islandContainer.draggedWidgetData.sizeType;
                            return st === "full" ? "Full size" : (st === "minimum" ? "Minimum" : "Circle dial");
                        }
                        font.family: root.textFontFamily
                        font.pixelSize: 9
                        color: "#a1a1aa"
                    }
                }
            }
        }
    }
}
