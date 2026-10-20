import QtQuick
import QtQuick.Controls
import IslandBackend
import "../components"

FocusScope {
    id: root

    // ── Standard Widget Contract ─────────────────────────────────────────────
    property var widgetContext: null
    property int slotSpan: 2
    property bool isEditMode: false
    property bool isPageActive: false
    focus: root.isPageActive

    onIsPageActiveChanged: {
        if (isPageActive) {
            Qt.callLater(() => {
                if (root.isPageActive)
                    root.forceActiveFocus();
            });
        }
    }

    onQuickAddExpandedChanged: {
        if (!quickAddExpanded) {
            if (quickAddBar) quickAddBar.releaseFocus();
            Qt.callLater(() => {
                if (root.isPageActive)
                    root.forceActiveFocus();
            });
        }
    }
    readonly property bool hasActiveTextInput: {
        if (typeof searchInput !== "undefined" && searchInput && searchInput.visible && searchInput.hasActiveFocus) return true;
        if (typeof quickAddBar !== "undefined" && quickAddBar && root.quickAddExpanded && quickAddBar.hasActiveFocus) return true;
        if (typeof detailDrawer !== "undefined" && detailDrawer && detailDrawer.visible && detailDrawer.hasActiveTextInput) return true;
        return false;
    }

    function switchTab(tabId) {
        root.activeTab = tabId;
        TodoistBackend.setCurrentFilter(tabId);
        if (tabId !== "projects" && tabId !== "stats" && typeof taskListView !== "undefined") {
            taskListView.positionViewAtBeginning();
        }
    }

    function cycleNextTab() {
        const tabs = ["today", "upcoming", "inbox", "projects", "stats", "completed"];
        const curIdx = tabs.indexOf(root.activeTab === "project" ? "projects" : root.activeTab);
        const nextIdx = (curIdx + 1) % tabs.length;
        root.switchTab(tabs[nextIdx]);
    }

    function cyclePrevTab() {
        const tabs = ["today", "upcoming", "inbox", "projects", "stats", "completed"];
        const curIdx = tabs.indexOf(root.activeTab === "project" ? "projects" : root.activeTab);
        const prevIdx = (curIdx - 1 + tabs.length) % tabs.length;
        root.switchTab(tabs[prevIdx]);
    }

    function openFirstTaskDetail() {
        if (root.filteredTasks && root.filteredTasks.length > 0) {
            TodoistBackend.inspectTask(root.filteredTasks[0].id);
        }
    }

    function invokeAction(actionId) {
        switch (actionId) {
        case "quickAdd":
            root.quickAddExpanded = true;
            if (quickAddBar) quickAddBar.forceFocus();
            break;
        case "search":
            if (searchInput) searchInput.forceFocus();
            break;
        case "nextTab":
            cycleNextTab();
            break;
        case "prevTab":
            cyclePrevTab();
            break;
        case "refresh":
            TodoistBackend.refresh();
            break;
        case "openPage":
            break;
        }
    }

    Keys.onPressed: (event) => {
        if (!root.isPageActive) return;

        if (root.hasActiveTextInput) {
            if (event.key === Qt.Key_Escape) {
                if (detailDrawer && detailDrawer.visible && detailDrawer.hasActiveTextInput) {
                    TodoistBackend.closeTaskInspection();
                    root.forceActiveFocus();
                    event.accepted = true;
                    return;
                }
                if (root.quickAddExpanded) {
                    root.quickAddExpanded = false;
                    if (quickAddBar) quickAddBar.releaseFocus();
                    root.forceActiveFocus();
                    event.accepted = true;
                    return;
                }
                if (root.searchQuery !== "" || (searchInput && searchInput.hasActiveFocus)) {
                    root.searchQuery = "";
                    if (searchInput) {
                        searchInput.text = "";
                        searchInput.releaseFocus();
                    }
                    root.forceActiveFocus();
                    event.accepted = true;
                    return;
                }
            }
            return;
        }

        if (event.key === Qt.Key_Escape) {
            if (TodoistBackend.inspectedTaskId.length > 0) {
                TodoistBackend.closeTaskInspection();
                root.forceActiveFocus();
                event.accepted = true;
                return;
            }
            if (root.quickAddExpanded) {
                root.quickAddExpanded = false;
                if (quickAddBar) quickAddBar.releaseFocus();
                root.forceActiveFocus();
                event.accepted = true;
                return;
            }
            if (root.searchQuery !== "") {
                root.searchQuery = "";
                if (searchInput) {
                    searchInput.text = "";
                    searchInput.releaseFocus();
                }
                root.forceActiveFocus();
                event.accepted = true;
                return;
            }
            return;
        }

        if (event.modifiers & Qt.ControlModifier) {
            return;
        }

        if (event.key === Qt.Key_Q || event.key === Qt.Key_A) {
            root.quickAddExpanded = !root.quickAddExpanded;
            if (root.quickAddExpanded) {
                if (quickAddBar) quickAddBar.forceFocus();
            } else {
                if (quickAddBar) quickAddBar.releaseFocus();
                root.forceActiveFocus();
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Slash) {
            if (searchInput) {
                searchInput.forceFocus();
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_R) {
            TodoistBackend.refresh();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_D) {
            root.openFirstTaskDetail();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Tab) {
            if (event.modifiers & Qt.ShiftModifier) {
                root.cyclePrevTab();
            } else {
                root.cycleNextTab();
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Backtab) {
            root.cyclePrevTab();
            event.accepted = true;
            return;
        }
    }

    // ── Typography & Metrics ─────────────────────────────────────────────────
    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int titleFontSize: widgetContext ? widgetContext.titleFontSize : 20
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18
    readonly property real cornerRadius: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
        ? UserConfig.notchBottomCornerRadius
        : (widgetContext && widgetContext.cornerRadius !== undefined ? widgetContext.cornerRadius : 14)

    // ── Dynamic Resize Protocol ──────────────────────────────────────────────
    property real maxAllowedExpansion: 152
    property real baseSlotHeight: 138
    readonly property real requestedContentHeight: {
        if (root.inspectionOpen) {
            // Task detail modal natural requirement
            const modalNeeded = detailDrawer.naturalRequiredHeight + 12;
            if (modalNeeded > baseSlotHeight) {
                const extraH = Math.min(maxAllowedExpansion, modalNeeded - baseSlotHeight);
                return baseSlotHeight + extraH;
            }
            return 0;
        }

        const nonTaskOverhead = 90 + (root.quickAddExpanded ? 40 : 0);
        const restingTaskHeight = Math.max(40, baseSlotHeight - nonTaskOverhead);
        const visibleTasks = Math.min(5, Math.max(1, root.filteredTasks ? root.filteredTasks.length : 0));
        const neededTaskHeight = visibleTasks * 38 + Math.max(0, visibleTasks - 1) * 4;
        const extraTaskHeight = Math.max(0, neededTaskHeight - restingTaskHeight);
        const extraTotal = extraTaskHeight + (root.quickAddExpanded ? 40 : 0);
        if (extraTotal > 0) {
            return baseSlotHeight + Math.min(maxAllowedExpansion, extraTotal);
        }
        return 0;
    }
    readonly property real requestedContentWidth: 0

    // ── View State ───────────────────────────────────────────────────────────
    property string activeTab: "today" // "today" | "upcoming" | "inbox" | "projects" | "stats" | "completed"
    property int selectedPriorityFilter: 0 // 0 = all, 4 = P1, 3 = P2, 2 = P3, 1 = P4
    property string searchQuery: ""
    property bool quickAddExpanded: false
    property string quickAddInput: ""
    property string selectedProjectId: ""
    property string selectedProjectName: ""
    property string selectedProjectColor: "#808080"
    property bool inspectionOpen: TodoistBackend.inspectedTaskId.length > 0
    property string lastCompletedTaskId: ""
    property string lastCompletedTaskTitle: ""
    property bool showUndoToast: false

    // Toast Timer
    Timer {
        id: undoToastTimer
        interval: 4500
        repeat: false
        onTriggered: root.showUndoToast = false
    }

    // Connect to Backend Signals
    Connections {
        target: TodoistBackend
        function onTaskCompleted(taskId, taskTitle) {
            root.lastCompletedTaskId = taskId;
            root.lastCompletedTaskTitle = taskTitle;
            root.showUndoToast = true;
            undoToastTimer.restart();
        }
    }

    // Filtered Task List Helper
    readonly property var filteredTasks: {
        const raw = TodoistBackend.tasks || [];
        const q = root.searchQuery.toLowerCase().trim();
        const prio = root.selectedPriorityFilter;

        return raw.filter(function(item) {
            if (!item) return false;
            // Priority Filter
            if (prio > 0 && Number(item.priority || 1) !== prio)
                return false;
            // Search Query Filter
            if (q.length > 0) {
                const content = String(item.content || "").toLowerCase();
                const desc = String(item.description || "").toLowerCase();
                const proj = String(item.projectName || "").toLowerCase();
                if (content.indexOf(q) === -1 && desc.indexOf(q) === -1 && proj.indexOf(q) === -1)
                    return false;
            }
            return true;
        });
    }

    clip: true

    Column {
        id: mainColumn
        anchors.fill: parent
        anchors.margins: 8
        spacing: 6
        visible: opacity > 0.001
        opacity: root.inspectionOpen ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        enabled: !root.inspectionOpen

        // ── Top Header Navigation Bar ─────────────────────────────────────────
        Item {
            id: headerContainer
            width: parent.width
            height: 32

            // Left Section: Brand Glyph, Title, and Tab Strip
            Row {
                id: headerLeftSection
                anchors.left: parent.left
                anchors.right: headerRightControls.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                clip: true

                // Brand Glyph & Title
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰄲"
                        size: 18
                        color: "#de4c4a" // Todoist signature red
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "title"
                        text: "Todoist"
                        widgetContext: root.widgetContext
                    }
                }

                // View Tabs Pill Strip
                Flickable {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: Math.min(tabsRow.implicitWidth, headerLeftSection.width - 95)
                    contentWidth: tabsRow.implicitWidth
                    contentHeight: 28
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: tabsRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Repeater {
                            model: [
                                { id: "today", label: "Today", badge: TodoistBackend.todayTaskCount },
                                { id: "upcoming", label: "Upcoming", badge: TodoistBackend.upcomingTaskCount },
                                { id: "inbox", label: "Inbox", badge: TodoistBackend.inboxTaskCount },
                                { id: "projects", label: "Projects", badge: 0 },
                                { id: "stats", label: "Stats", badge: 0 },
                                { id: "completed", label: "Done", badge: 0 }
                            ]

                            Rectangle {
                                readonly property bool isTabActive: root.activeTab === modelData.id || (modelData.id === "projects" && root.activeTab === "project")
                                height: 26
                                width: tabContentRow.implicitWidth + 22
                                radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                                color: isTabActive ? StyleTokens.accent : (tabMouseArea.containsMouse ? StyleTokens.cardFillHover : StyleTokens.input)
                                border.width: 0
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Row {
                                    id: tabContentRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    WidgetTextView {
                                        id: tabLabelText
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "caption"
                                        text: modelData.label
                                        colorOverride: isTabActive ? StyleTokens.textOnAccent : StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }

                                    // Optional Count Badge
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: modelData.badge > 0
                                        height: 16
                                        width: Math.max(16, badgeText.implicitWidth + 8)
                                        radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                                        color: isTabActive ? Qt.rgba(0, 0, 0, 0.25) : StyleTokens.track
                                        WidgetTextView {
                                            id: badgeText
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: String(modelData.badge)
                                            colorOverride: isTabActive ? StyleTokens.textOnAccent : StyleTokens.textSecondary
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tabMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.activeTab = modelData.id;
                                        TodoistBackend.setCurrentFilter(modelData.id);
                                        if (modelData.id !== "projects" && modelData.id !== "stats") {
                                            taskListView.positionViewAtBeginning();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Header Right Controls
            Row {
                id: headerRightControls
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Refresh Button
                WidgetActionButton {
                    id: refreshButton
                    variant: "icon"
                    icon: "󰑐"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    onClicked: TodoistBackend.refresh()

                    RotationAnimator {
                        target: refreshButton
                        running: TodoistBackend.isSyncing
                        from: 0
                        to: 360
                        loops: Animation.Infinite
                        duration: 850
                        onRunningChanged: {
                            if (!running) refreshButton.rotation = 0;
                        }
                    }
                }

                // Quick Add Toggle
                WidgetActionButton {
                    variant: "icon"
                    icon: root.quickAddExpanded ? "󰅖" : "󰐕"
                    buttonStyle: root.quickAddExpanded ? "secondary" : "primary"
                    widgetContext: root.widgetContext
                    onClicked: {
                        root.quickAddExpanded = !root.quickAddExpanded;
                        if (root.quickAddExpanded && quickAddBar) {
                            quickAddBar.forceFocus();
                        }
                    }
                }
            }
        }

        // ── Search & Priority Filter Row ──────────────────────────────────────
        Row {
            id: searchRow
            width: parent.width
            height: 30
            spacing: 8
            visible: root.activeTab !== "stats" && root.activeTab !== "projects"

            // Project Back / Breadcrumb Button (when viewing a specific project)
            Rectangle {
                id: projectBreadcrumbBtn
                visible: root.activeTab === "project"
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                width: projectBadgeRow.implicitWidth + 20
                radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                color: backMouseArea.containsMouse ? StyleTokens.cardFillHover : StyleTokens.input
                border.width: 0
                scale: backMouseArea.pressed ? 0.96 : (backMouseArea.containsMouse ? 1.02 : 1.0)
                transformOrigin: Item.Center

                Behavior on scale { NumberAnimation { duration: 100 } }
                Behavior on color { ColorAnimation { duration: 120 } }

                Row {
                    id: projectBadgeRow
                    anchors.centerIn: parent
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰁍"
                        size: 14
                        color: StyleTokens.textSecondary
                        widgetContext: root.widgetContext
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: root.selectedProjectColor || TodoistBackend.currentProjectColor || "#808080"
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        text: root.selectedProjectName || TodoistBackend.currentProjectName || "Project"
                        colorOverride: StyleTokens.textPrimary
                        widgetContext: root.widgetContext
                    }
                }

                MouseArea {
                    id: backMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.activeTab = "projects";
                        TodoistBackend.setCurrentFilter("projects");
                    }
                }
            }

            // Search Bar
            WidgetSearchInput {
                id: searchInput
                width: Math.max(120, parent.width - (projectBreadcrumbBtn.visible ? (projectBreadcrumbBtn.width + 8) : 0) - 190)
                inputHeight: 30
                placeholder: "Filter tasks..."
                radiusOverride: Math.min(inputHeight / 2, Math.max(0, root.cornerRadius))
                widgetContext: root.widgetContext
                onTextEdited: function(query) { root.searchQuery = query; }
                onCleared: root.searchQuery = ""
            }

            // Priority Filter Chips
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: [
                        { p: 0, label: "All", color: StyleTokens.track },
                        { p: 4, label: "P1", color: "#de4c4a" },
                        { p: 3, label: "P2", color: "#f2994a" },
                        { p: 2, label: "P3", color: "#4073d6" },
                        { p: 1, label: "P4", color: "#808080" }
                    ]

                    Rectangle {
                        height: 24
                        width: Math.max(32, prioLabelText.implicitWidth + 16)
                        radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                        color: root.selectedPriorityFilter === modelData.p ? modelData.color : (prioMouseArea.containsMouse ? StyleTokens.cardFillHover : StyleTokens.input)
                        border.width: 0
                        Behavior on color { ColorAnimation { duration: 120 } }
                        WidgetTextView {
                            id: prioLabelText
                            anchors.centerIn: parent
                            role: "caption"
                            text: modelData.label
                            colorOverride: root.selectedPriorityFilter === modelData.p ? StyleTokens.textOnAccent : StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }

                        MouseArea {
                            id: prioMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedPriorityFilter = modelData.p
                        }
                    }
                }
            }
        }

        // ── Inline Quick Add Bar (When Expanded) ──────────────────────────────
        WidgetSearchInput {
            id: quickAddBar
            width: parent.width
            inputHeight: 34
            visible: root.quickAddExpanded
            opacity: root.quickAddExpanded ? 1.0 : 0.0
            clip: true
            placeholder: "Add task (e.g. 'Review PR tomorrow p1 #Dev @GCal')"
            icon: "󰐕"
            submitLabel: "Add"
            submitIcon: "󰄬"
            clearOnSubmit: true
            radiusOverride: Math.min(inputHeight / 2, Math.max(0, root.cornerRadius))
            widgetContext: root.widgetContext
            onAccepted: (query) => {
                if (query.trim().length > 0) {
                    TodoistBackend.quickAdd(query.trim());
                    root.quickAddExpanded = false;
                }
            }
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        // ── Main Content Container ────────────────────────────────────────────
        Item {
            id: contentContainer
            width: parent.width
            height: Math.max(60, root.height - 16 - headerContainer.height - 6 - (searchRow.visible ? searchRow.height + 6 : 0) - (quickAddBar.visible ? quickAddBar.height + 6 : 0))
            clip: true

            // ── 1. Stats View ─────────────────────────────────────────────────
            StatsView {
                anchors.fill: parent
                visible: opacity > 0.001
                opacity: root.activeTab === "stats" ? 1.0 : 0.0
                enabled: root.activeTab === "stats"
                statsData: TodoistBackend.stats
                widgetContext: root.widgetContext

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
            }

            // ── 2. Projects Grid View ─────────────────────────────────────────
            GridView {
                id: projectsGrid
                anchors.fill: parent
                visible: opacity > 0.001
                opacity: root.activeTab === "projects" ? 1.0 : 0.0
                enabled: root.activeTab === "projects"
                cellWidth: Math.max(160, parent.width / 3)
                cellHeight: 54
                model: TodoistBackend.projects
                clip: true

                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                    target: null
                    orientation: Qt.Vertical
                    acceptedDevices: PointerDevice.AllDevices
                    onWheel: (event) => {
                        const px = (event.pixelDelta && event.pixelDelta.x !== undefined) ? event.pixelDelta.x : 0;
                        const py = (event.pixelDelta && event.pixelDelta.y !== undefined) ? event.pixelDelta.y : 0;
                        const ax = (event.angleDelta && event.angleDelta.x !== undefined) ? event.angleDelta.x : 0;
                        const ay = (event.angleDelta && event.angleDelta.y !== undefined) ? event.angleDelta.y : 0;
                        const dx = Math.abs(px) > 0.001 ? px : (ax / 120.0 * 80);
                        const dy = Math.abs(py) > 0.001 ? py : (ay / 120.0 * 80);

                        if (Math.abs(dx) > Math.abs(dy) && Math.abs(dx) > 1.0) {
                            return;
                        }

                        if (Math.abs(dy) > 0.001) {
                            const minY = projectsGrid.originY;
                            const maxY = Math.max(minY, projectsGrid.originY + projectsGrid.contentHeight - projectsGrid.height);
                            projectsGrid.contentY = Math.max(minY, Math.min(maxY, projectsGrid.contentY - dy));
                            event.accepted = true;
                        }
                    }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                delegate: Rectangle {
                    width: projectsGrid.cellWidth - 8
                    height: 46
                    radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
                    color: projectMouseArea.containsMouse ? StyleTokens.cardFillHover : StyleTokens.input
                    border.width: 0
                    scale: projectMouseArea.pressed ? 0.98 : (projectMouseArea.containsMouse ? 1.015 : 1.0)
                    transformOrigin: Item.Center
                    Behavior on scale { NumberAnimation { duration: 90 } }
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            radius: 5
                            color: modelData.colorHex || "#808080"
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 30
                            role: "body"
                            text: modelData.name || ""
                            overflowMode: "elide"
                            widgetContext: root.widgetContext
                        }
                    }

                    MouseArea {
                        id: projectMouseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedProjectId = modelData.id;
                            root.selectedProjectName = modelData.name || "";
                            root.selectedProjectColor = modelData.colorHex || "#808080";
                            root.activeTab = "project";
                            TodoistBackend.setCurrentFilter("project:" + modelData.id);
                            taskListView.positionViewAtBeginning();
                        }
                    }
                }
            }

            // ── 3. Task List View ─────────────────────────────────────────────
            WidgetListView {
                id: taskListView
                anchors.fill: parent
                visible: opacity > 0.001
                opacity: (root.activeTab !== "stats" && root.activeTab !== "projects") ? 1.0 : 0.0
                enabled: (root.activeTab !== "stats" && root.activeTab !== "projects")
                model: root.filteredTasks
                spacing: 4
                loading: TodoistBackend.loading
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                emptyIcon: "󰄬"
                emptyIconColor: StyleTokens.success
                emptyTitle: root.activeTab === "completed" ? "No completed tasks yet" : "All Clear!"
                emptySubtitle: root.activeTab === "completed" ? "Tasks you complete will appear here" : "No tasks due. Enjoy your time!"
                widgetContext: root.widgetContext

                delegate: TaskRow {
                    width: taskListView.width
                    taskData: modelData
                    widgetContext: root.widgetContext

                    onTaskClicked: function(taskId) {
                        TodoistBackend.inspectTask(taskId);
                    }
                    onCompleteClicked: function(taskId) {
                        TodoistBackend.completeTask(taskId);
                    }
                    onRescheduleClicked: function(taskId) {
                        TodoistBackend.rescheduleTask(taskId, "tomorrow");
                    }
                    onDeleteClicked: function(taskId) {
                        TodoistBackend.deleteTask(taskId);
                    }
                }
            }

        }
    }

    // ── Task Inspection Drawer ───────────────────────────────────────────
    TaskDetailDrawer {
        id: detailDrawer
        anchors.fill: parent
        anchors.margins: 6
        z: 50
        visible: opacity > 0.001
        opacity: root.inspectionOpen ? 1.0 : 0.0
        taskData: TodoistBackend.inspectedTask
        comments: TodoistBackend.inspectedComments
        widgetContext: root.widgetContext
        cornerRadius: root.cornerRadius

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        onCloseRequested: TodoistBackend.closeInspection()
        onCompleteRequested: function(taskId) {
            TodoistBackend.completeTask(taskId);
            TodoistBackend.closeInspection();
        }
        onUpdateRequested: function(taskId, content, due, prio, desc) {
            TodoistBackend.updateTask(taskId, content, due, prio, desc);
            TodoistBackend.closeInspection();
        }
        onRescheduleRequested: function(taskId, date) {
            TodoistBackend.rescheduleTask(taskId, date);
        }
        onDeleteRequested: function(taskId) {
            TodoistBackend.deleteTask(taskId);
            TodoistBackend.closeInspection();
        }
        onAddCommentRequested: function(taskId, text) {
            TodoistBackend.addComment(taskId, text);
        }
    }
    // ── Floating Undo Toast Banner ────────────────────────────────────────────
    Rectangle {
        id: undoToast
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 10
        height: 32
        width: toastRow.implicitWidth + 24
        radius: Math.min(height / 2, Math.max(0, root.cornerRadius))
        color: StyleTokens.panel
        border.width: 0
        visible: root.showUndoToast
        z: 100

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8

            WidgetIconGlyph {
                anchors.verticalCenter: parent.verticalCenter
                glyph: "󰄬"
                size: 13
                color: StyleTokens.success
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                anchors.verticalCenter: parent.verticalCenter
                role: "body"
                text: "Completed '" + root.lastCompletedTaskTitle + "'"
                colorOverride: StyleTokens.textPrimary
                widgetContext: root.widgetContext
            }

            WidgetActionButton {
                anchors.verticalCenter: parent.verticalCenter
                variant: "capsule"
                label: "Undo"
                buttonStyle: "secondary"
                widgetContext: root.widgetContext
                onClicked: {
                    if (root.lastCompletedTaskId.length > 0) {
                        TodoistBackend.uncompleteTask(root.lastCompletedTaskId);
                        root.showUndoToast = false;
                    }
                }
            }
        }
    }
}
