import QtQuick
import IslandBackend
import Quickshell.Services.Mpris
import "../widgets"
import "../island"

Item {
    id: root

    signal controlPressed()
    signal backgroundClicked()
    signal closeRequested()
    signal keyboardFocusRequested()
    signal keyboardFocusReleased()
    signal previousRequested()
    signal pageChanged(int page)
    signal shelfRequested()
    signal widgetLibraryRequested(string mode, int pageIndex, int slotIndex)
    signal timerToggleRequested(int hours, int minutes)
    signal timerResetRequested()
    signal timerDurationRequested(int hours, int minutes)

    readonly property var userConfig: UserConfig

    property int batteryCapacity: -1
    property bool isCharging: false
    property bool cameraMirrorActive: false
    property bool isEditMode: false
    property bool dynamicResizeToastOpen: false
    property int hoveredSlotIndex: -1
    property bool isDraggingWidget: false

    // Page 0 is always the file shelf; widget pages start at index 1
    readonly property bool onShelfPage: currentPage === 0
    readonly property int currentPage: expandedPageStrip ? expandedPageStrip.currentPage : internalCurrentPage
    property int internalCurrentPage: initialPage
    readonly property int shelfExtraHeight: expandedPageStrip ? expandedPageStrip.shelfExtraHeight : 0
    readonly property bool isPageSettling: expandedPageStrip ? (expandedPageStrip.isSettling || expandedPageStrip.isInteractive) : false

    readonly property real requestedContentWidth: {
        if (onShelfPage) return 0;
        if (!expandedPageStrip) return 0;
        const stripReqW = expandedPageStrip.requestedContentWidth;
        const horizPadding = (userConfig && userConfig.notchExpandedPaddingHorizontal !== undefined)
            ? userConfig.notchExpandedPaddingHorizontal * 2 : 16;
        return stripReqW > 0 ? (stripReqW + horizPadding) : 0;
    }

    readonly property real requestedContentHeight: {
        if (onShelfPage) return 0;
        if (!expandedPageStrip) return 0;
        const stripReqH = expandedPageStrip.requestedContentHeight;
        const vertPadding = (userConfig && userConfig.notchExpandedPaddingVertical !== undefined)
            ? userConfig.notchExpandedPaddingVertical * 2 : 12;
        return stripReqH > 0 ? (stripReqH + (statusBar ? statusBar.height : 24) + vertPadding + 5) : 0;
    }

    function grabKeyboardFocus() {
        if (expandedPageStrip) {
            expandedPageStrip.grabKeyboardFocus();
        }
    }
    function findWidgetInstance(widgetId) {
        return expandedPageStrip && expandedPageStrip.findWidgetInstance
            ? expandedPageStrip.findWidgetInstance(widgetId)
            : null;
    }


    function updateExternalDropPoint(point) {
        if (!expandedPageStrip) {
            return;
        }
        if (!point) {
            expandedPageStrip.updateExternalDropPoint(null);
            return;
        }
        const stripPoint = expandedPageStrip.mapFromItem(root, point.x, point.y);
        expandedPageStrip.updateExternalDropPoint(stripPoint);
    }

    function selectByUrls(urls) {
        return expandedPageStrip && expandedPageStrip.selectByUrls ? expandedPageStrip.selectByUrls(urls) : false;
    }

    function isPointInLocalSend(point) {
        if (!expandedPageStrip || !point)
            return false;
        const stripPoint = expandedPageStrip.mapFromItem(root, point.x, point.y);
        return expandedPageStrip.isPointInLocalSend ? expandedPageStrip.isPointInLocalSend(stripPoint) : false;
    }

    function showPage(pageIdx, immediate) {
        if (!expandedPageStrip) return;
        const totalPages = expandedPageStrip.pageCount;
        const clamped = Math.max(0, Math.min(totalPages - 1, pageIdx));
        if (immediate) {
            internalCurrentPage = clamped;
            expandedPageStrip.setPageDirect(clamped);
        } else {
            expandedPageStrip.settlePage(clamped);
        }
    }

    property int initialPage: 0
    // Page selection is reported as soon as a slide begins so the capsule can
    // resize in parallel. That report updates initialPage through the parent;
    // do not treat the resulting same-page echo as an external direct jump,
    // otherwise it stops the slide before its first rendered frame.
    onInitialPageChanged: {
        if (initialPage !== currentPage)
            showPage(initialPage, true);
    }
    property bool showCondition: false
    property string currentArtUrl: ""
    property string currentTrack: ""
    property string currentArtist: ""
    property string lyricsText: ""
    property string timePlayed: "0:00"
    property string timeTotal: "0:00"
    property real trackProgress: 0
    property var activePlayer: null
    property string iconFontFamily: userConfig ? userConfig.iconFontFamily : "Sans Serif"
    property string textFontFamily: userConfig ? userConfig.textFontFamily : "Sans Serif"
    property int timerSelectedHours: 0
    property int timerSelectedMinutes: 5
    property int timerTotalSeconds: 300
    property int timerRemainingSeconds: 0
    property bool timerRunning: false
    property bool timerActive: false
    property real uiScale: userConfig ? Math.max(0.85, Math.min(1.35, (userConfig.notchOpenHeight / 190.0) * (userConfig.bodyFontSize / 16.0))) : 1.0

    readonly property bool isPlaying: activePlayer && activePlayer.playbackState === MprisPlaybackState.Playing

    QtObject {
        id: sharedContextObject
        readonly property var activePlayer: root.activePlayer
        readonly property string currentTrack: root.currentTrack
        readonly property string currentArtist: root.currentArtist
        readonly property string currentArtUrl: root.currentArtUrl
        readonly property string lyricsText: root.lyricsText
        readonly property string timePlayed: root.timePlayed
        readonly property string timeTotal: root.timeTotal
        readonly property real trackProgress: root.trackProgress
        readonly property bool isPlaying: root.isPlaying
        readonly property int batteryCapacity: root.batteryCapacity
        readonly property bool isCharging: root.isCharging
        readonly property string iconFontFamily: root.iconFontFamily
        readonly property string textFontFamily: root.textFontFamily
        readonly property string heroFontFamily: root.userConfig ? root.userConfig.heroFontFamily : "Sans Serif"
        readonly property int bodyFontSize: root.userConfig ? root.userConfig.bodyFontSize : 16
        readonly property int titleFontSize: root.userConfig ? root.userConfig.titleFontSize : 20
        readonly property int iconFontSize: root.userConfig ? root.userConfig.iconFontSize : 18
        readonly property int textScrollSpeed: root.userConfig ? root.userConfig.textScrollSpeed : 17
        readonly property int claudeCodeScrollSpeed: root.userConfig ? root.userConfig.textScrollSpeed : 17
        readonly property real uiScale: root.uiScale
        readonly property bool isEditMode: root.isEditMode
        readonly property int cornerRadius: root.userConfig ? root.userConfig.notchBottomCornerRadius : 14
        readonly property real baseSlotHeight: {
            const vertPadding = (root.userConfig && root.userConfig.notchExpandedPaddingVertical !== undefined)
                ? root.userConfig.notchExpandedPaddingVertical * 2 : 12;
            return Math.max(120, (root.userConfig ? root.userConfig.notchOpenHeight : 190) - (24 + vertPadding + 5));
        }
    }
    readonly property var sharedWidgetContext: sharedContextObject

    anchors.fill: parent
    focus: showCondition

    onShowConditionChanged: {
        if (!showCondition) {
            root.dynamicResizeToastOpen = false;
        }
    }

    Keys.onEscapePressed: event => {
        if (root.dynamicResizeToastOpen) {
            root.dynamicResizeToastOpen = false;
        } else if (root.isEditMode) {
            root.isEditMode = false;
        } else {
            root.closeRequested();
        }
        event.accepted = true;
    }

    Item {
        id: viewport
        anchors.fill: parent
        clip: true

        Column {
            anchors.fill: parent
            anchors.topMargin: (userConfig && userConfig.notchExpandedPaddingVertical !== undefined) ? userConfig.notchExpandedPaddingVertical : 6
            anchors.bottomMargin: (userConfig && userConfig.notchExpandedPaddingVertical !== undefined) ? userConfig.notchExpandedPaddingVertical : 6
            anchors.leftMargin: (userConfig && userConfig.notchExpandedPaddingHorizontal !== undefined) ? userConfig.notchExpandedPaddingHorizontal : 8
            anchors.rightMargin: (userConfig && userConfig.notchExpandedPaddingHorizontal !== undefined) ? userConfig.notchExpandedPaddingHorizontal : 8
            spacing: 5

            // 1. Persistent Top Status Bar
            NotchStatusBar {
                id: statusBar
                width: parent.width
                pages: (userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.expanded) ? userConfig.widgetLayouts.expanded.pages : []
                currentPage: root.currentPage
                isEditMode: root.isEditMode
                cameraMirrorActive: root.cameraMirrorActive
                dynamicResizeToastActive: root.dynamicResizeToastOpen
                batteryCapacity: root.batteryCapacity
                isCharging: root.isCharging
                iconFontFamily: root.iconFontFamily
                textFontFamily: root.textFontFamily

                onPageSelected: (idx) => root.showPage(idx, false)
                onAddPageRequested: {
                    if (userConfig)
                        userConfig.addPage("expanded", "", 3);
                }
                onSetSlotsRequested: (pIdx, sCount) => {
                    if (userConfig && pIdx > 0)
                        userConfig.setPageSlots("expanded", pIdx - 1, sCount);
                }
                onShelfRequested: root.showPage(0, false)
                onCameraToggleRequested: root.cameraMirrorActive = !root.cameraMirrorActive
                onEditModeToggleRequested: root.isEditMode = !root.isEditMode
                onDynamicResizeToggleRequested: root.dynamicResizeToastOpen = !root.dynamicResizeToastOpen
                onSettingsRequested: SystemServices.openConfigApp()
                onClearShelfRequested: FileShelf.clear()
                onCloseRequested: root.closeRequested()
                onMovePageRequested: (fromIdx, toIdx) => {
                    if (userConfig) {
                        userConfig.movePage("expanded", fromIdx, toIdx);
                        root.showPage(toIdx + 1, false);
                    }
                }
            }

            // 2. Unified Viewport: Page 0 is File Shelf, Pages 1+ are Widget Pages
            Item {
                width: parent.width
                height: Math.max(0, parent.height - statusBar.height - parent.spacing)
                clip: true

                ExpandedWidgetPageStrip {
                    id: expandedPageStrip
                    anchors.fill: parent
                    initialPage: root.initialPage
                    pages: (userConfig && userConfig.widgetLayouts && userConfig.widgetLayouts.expanded) ? userConfig.widgetLayouts.expanded.pages : []
                    isEditMode: root.isEditMode
                    cameraMirrorActive: root.cameraMirrorActive
                    widgetContext: root.sharedWidgetContext
                    hoveredSlotIndex: root.hoveredSlotIndex
                    isDraggingWidget: root.isDraggingWidget

                    iconFontFamily: root.iconFontFamily
                    textFontFamily: root.textFontFamily
                    showCondition: root.showCondition
                    batteryCapacity: root.batteryCapacity
                    isCharging: root.isCharging

                    onPageChanged: (newPage) => {
                        root.internalCurrentPage = newPage;
                        root.pageChanged(newPage);
                    }
                    onCloseRequested: root.closeRequested()
                    onCameraToggleRequested: root.cameraMirrorActive = !root.cameraMirrorActive
                    onEditModeToggleRequested: root.isEditMode = !root.isEditMode
                    onAddWidgetRequested: (pIdx, sIdx) => root.widgetLibraryRequested("expanded", pIdx, sIdx)
                    onRemoveSlotWidgetRequested: (pIdx, sIdx) => {
                        if (userConfig)
                            userConfig.removeSlotWidget("expanded", pIdx, sIdx);
                    }
                    onSpanChangeRequested: (pIdx, sIdx, nSpan) => {
                        if (!userConfig || !userConfig.widgetLayouts || !userConfig.widgetLayouts.expanded) return;
                        const pagesArr = userConfig.widgetLayouts.expanded.pages;
                        const p = pagesArr[pIdx];
                        if (p && p.items) {
                            for (let i = 0; i < p.items.length; ++i) {
                                if (p.items[i].slotIndex === sIdx) {
                                    userConfig.setSlotWidget("expanded", pIdx, sIdx, p.items[i].widgetId, nSpan);
                                    break;
                                }
                            }
                        }
                    }
                    onSetSlotsRequested: (pIdx, sCount) => {
                        if (userConfig)
                            userConfig.setPageSlots("expanded", pIdx, sCount);
                    }
                    onDeletePageRequested: (pIdx) => {
                        if (userConfig)
                            userConfig.removePage("expanded", pIdx);
                    }
                    onMovePageRequested: (fromIdx, toIdx) => {
                        if (userConfig) {
                            userConfig.movePage("expanded", fromIdx, toIdx);
                            root.showPage(toIdx + 1, false);
                        }
                    }
                }
            }
        }

        DynamicResizeToast {
            id: resizeToast
            open: root.dynamicResizeToastOpen
            iconFontFamily: root.iconFontFamily
            textFontFamily: root.textFontFamily
            onCloseRequested: root.dynamicResizeToastOpen = false
            onOpenSettingsRequested: {
                root.dynamicResizeToastOpen = false;
                SystemServices.openConfigApp();
            }
        }
    }
}
