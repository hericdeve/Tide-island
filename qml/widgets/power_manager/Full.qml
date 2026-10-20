import QtQuick
import IslandBackend
import "."
import "../components"

Item {
    id: root

    // ── Standard Widget Contract ─────────────────────────────────────────────
    property var widgetContext: null
    property int slotSpan: 2
    property bool isEditMode: false

    property real baseSlotHeight: (widgetContext && widgetContext.baseSlotHeight > 0)
        ? widgetContext.baseSlotHeight : 140
    property string activeTab: "profiles" // "profiles" | "power" | "scheduler" | "tuning" | "processes"
    property string processSearchQuery: ""

    // Pending selection for scheduler tab
    property string selectedScheduler: PowerManagerService.activeScheduler || "scx_bpfland"
    property int selectedSchedulerMode: 1 // Default: Gaming

    // ── Dynamic Expansion Protocol ───────────────────────────────────────────
    readonly property real requestedContentWidth: 0
    readonly property real requestedContentHeight: {
        switch (root.activeTab) {
        case "processes":
            return root.baseSlotHeight + 115; // 255px
        case "scheduler":
            return root.baseSlotHeight + 65;  // 205px
        case "power":
            return root.baseSlotHeight + 55;  // 195px
        case "tuning":
            return root.baseSlotHeight + 55;  // 195px
        default:
            return root.baseSlotHeight;       // 140px
        }
    }

    // ── Responsive Layout Metrics ────────────────────────────────────────────
    readonly property bool compactMode: width < 300 || slotSpan <= 1
    readonly property bool ultraCompactMode: width < 200

    // ── Service Bindings ─────────────────────────────────────────────────────
    readonly property int currentProfileId: PowerManagerService.currentProfileId
    readonly property string currentProfileName: PowerManagerService.currentProfileName
    readonly property string powerSource: PowerManagerService.powerSource
    readonly property string thermalProfileLabel: PowerManagerService.thermalProfileLabel
    readonly property int thermalProfileLevel: PowerManagerService.thermalProfileLevel
    readonly property string tlpPdLabel: PowerManagerService.tlpPdLabel
    readonly property int tlpPdLevel: PowerManagerService.tlpPdLevel
    readonly property string activeScheduler: PowerManagerService.activeScheduler
    readonly property string activeSchedulerMode: PowerManagerService.activeSchedulerMode
    readonly property string animationPreset: PowerManagerService.animationPreset
    readonly property int decorationsLevel: PowerManagerService.decorationsLevel
    readonly property string displayModeLabel: PowerManagerService.displayModeLabel
    readonly property int displayLevel: PowerManagerService.displayLevel
    readonly property var profiles: PowerManagerService.profiles
    readonly property var currentProfileData: PowerManagerService.currentProfileData
    readonly property var defaultsData: PowerManagerService.defaultsData
    readonly property var processesList: PowerManagerService.processesList
    readonly property int processErrorCount: PowerManagerService.processErrorCount
    readonly property int overriddenProcessCount: PowerManagerService.overriddenProcessCount
    readonly property bool isApplying: PowerManagerService.isApplying

    readonly property string profileGlyph: {
        if (currentProfileId <= 0) return "󰚥";
        if (currentProfileId >= 3) return "󰓅";
        return "󰌪";
    }

    readonly property color profileColor: {
        if (currentProfileId <= 0) return StyleTokens.success;
        if (currentProfileId >= 3) return StyleTokens.danger;
        return StyleTokens.accent;
    }

    function getProfileTag(id) {
        switch (id) {
        case 0: return "Saver";
        case 1: return "Quiet";
        case 2: return "Balanced";
        case 3: return "Perf";
        case 4: return "Ultra";
        default: return "P" + id;
        }
    }

    // ── Filtered Process List ────────────────────────────────────────────────
    readonly property var filteredProcesses: {
        const list = root.processesList || [];
        const q = root.processSearchQuery.trim().toLowerCase();
        if (q.length === 0) return list;
        return list.filter(p => {
            return (p.label && p.label.toLowerCase().indexOf(q) !== -1)
                || (p.id && p.id.toLowerCase().indexOf(q) !== -1)
                || (p.category && p.category.toLowerCase().indexOf(q) !== -1);
        });
    }

    // ── Actions & Submap IPC ─────────────────────────────────────────────────
    function cycleProfile() {
        PowerManagerService.cycleProfile();
    }

    function reconcile() {
        PowerManagerService.reconcileProcesses();
    }

    function adaptProfile() {
        PowerManagerService.adaptProfile();
    }

    function switchTab(tab) {
        root.activeTab = tab;
    }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_P) {
            root.cycleProfile();
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            root.reconcile();
            event.accepted = true;
        } else if (event.key === Qt.Key_A) {
            root.adaptProfile();
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            const tabs = ["profiles", "power", "scheduler", "tuning", "processes"];
            const idx = tabs.indexOf(root.activeTab);
            root.activeTab = tabs[(idx + 1) % tabs.length];
            event.accepted = true;
        }
    }

    anchors.fill: parent

    Column {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 5

        // ═════════════════════════════════════════════════════════════════════
        // 1. Header Toolbar Row
        // ═════════════════════════════════════════════════════════════════════
        Item {
            id: headerRow
            width: parent.width
            height: 24

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                WidgetIconGlyph {
                    glyph: root.powerSource === "battery" ? "󰚥" : root.profileGlyph
                    size: 15
                    color: root.profileColor
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                }

                WidgetTextView {
                    text: root.currentProfileName
                    role: "title"
                    colorOverride: StyleTokens.textPrimary
                    overflowMode: "elide"
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Power Source Pill
                Rectangle {
                    visible: !root.ultraCompactMode
                    height: 16
                    width: sourceText.measuredWidth + 8
                    radius: 8
                    color: root.powerSource === "battery" ? Qt.rgba(0.9, 0.6, 0.1, 0.2) : StyleTokens.track
                    anchors.verticalCenter: parent.verticalCenter

                    WidgetTextView {
                        id: sourceText
                        anchors.centerIn: parent
                        text: root.powerSource === "battery" ? "Battery" : "AC"
                        role: "caption"
                        colorOverride: root.powerSource === "battery" ? StyleTokens.warning : StyleTokens.textSecondary
                        widgetContext: root.widgetContext
                    }
                }

                // Detached Action Spinner
                WidgetIconGlyph {
                    visible: root.isApplying
                    glyph: "󰑐"
                    animation: "spin"
                    size: 13
                    color: StyleTokens.accent
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Adapt to Power Source
                WidgetActionButton {
                    visible: !root.compactMode
                    variant: "capsule"
                    icon: "󰁹"
                    label: "Adapt"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        PowerManagerService.adaptProfile();
                    }
                }

                // Desktop GUI Launcher
                WidgetActionButton {
                    variant: "icon"
                    icon: "󰒓"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        PowerManagerService.launchDesktopDashboard();
                    }
                }

                // Refresh Button
                WidgetActionButton {
                    variant: "icon"
                    icon: "󰑐"
                    buttonStyle: "ghost"
                    widgetContext: root.widgetContext
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        PowerManagerService.fetchDashboard(true);
                    }
                }
            }
        }

        // ═════════════════════════════════════════════════════════════════════
        // 2. Navigation Tab Strip
        // ═════════════════════════════════════════════════════════════════════
        Item {
            id: tabStripContainer
            width: parent.width
            height: 24

            Row {
                id: tabStrip
                anchors.fill: parent
                spacing: 4

                readonly property var tabs: [
                    { id: "profiles", label: "Profiles", icon: "󰚥" },
                    { id: "power", label: "Power", icon: "󰏈" },
                    { id: "scheduler", label: "Scheduler", icon: "󰻠" },
                    { id: "tuning", label: "Tuning", icon: "󰀻" },
                    {
                        id: "processes",
                        label: root.processErrorCount > 0 ? ("Procs (" + root.processErrorCount + ")") : "Processes",
                        icon: "󱌢"
                    }
                ]

                Repeater {
                    model: tabStrip.tabs

                    delegate: WidgetActionButton {
                        readonly property bool isActive: root.activeTab === modelData.id
                        readonly property int tabCount: tabStrip.tabs.length
                        readonly property real tabWidth: (tabStrip.width - (tabStrip.spacing * (tabCount - 1))) / Math.max(1, tabCount)

                        width: Math.max(26, tabWidth)
                        height: 24
                        variant: root.compactMode ? "icon" : "capsule"
                        buttonStyle: isActive ? "primary" : "ghost"
                        icon: modelData.icon
                        label: modelData.label
                        widgetContext: root.widgetContext
                        onClicked: {
                            root.activeTab = modelData.id;
                        }
                    }
                }
            }
        }

        // ═════════════════════════════════════════════════════════════════════
        // 3. Tab Views Body
        // ═════════════════════════════════════════════════════════════════════
        Item {
            id: bodyContainer
            width: parent.width
            height: Math.max(50, parent.height - headerRow.height - tabStripContainer.height - (parent.spacing * 2))
            clip: true

            // ── TAB 1: PROFILES OVERVIEW ─────────────────────────────────────
            Column {
                id: profilesView
                anchors.fill: parent
                visible: root.activeTab === "profiles"
                spacing: 6

                // Profile Selector Strip
                Row {
                    id: profileStrip
                    width: parent.width
                    height: 28
                    spacing: 4

                    readonly property var profileList: (root.profiles && root.profiles.length > 0)
                        ? root.profiles
                        : [
                            { id: 0, name: "Profile 0" },
                            { id: 1, name: "Profile 1" },
                            { id: 2, name: "Profile 2" },
                            { id: 3, name: "Profile 3" },
                            { id: 4, name: "Profile 4" }
                        ]

                    Repeater {
                        model: profileStrip.profileList

                        delegate: WidgetActionButton {
                            readonly property bool isSelected: modelData.id === root.currentProfileId
                            readonly property int itemCount: profileStrip.profileList.length
                            readonly property real buttonW: Math.max(28, (profileStrip.width - (profileStrip.spacing * (itemCount - 1))) / Math.max(1, itemCount))

                            width: buttonW
                            height: 28
                            variant: "capsule"
                            buttonStyle: isSelected ? "primary" : "secondary"
                            label: root.compactMode ? ("P" + modelData.id) : ("P" + modelData.id + " " + root.getProfileTag(modelData.id))
                            icon: modelData.id <= 0 ? "󰚥" : (modelData.id >= 3 ? "󰓅" : "󰌪")
                            widgetContext: root.widgetContext
                            onClicked: {
                                PowerManagerService.setProfile(modelData.id);
                            }
                        }
                    }
                }

                // Profile Summary Diagnostics Grid
                Row {
                    width: parent.width
                    height: Math.max(40, parent.height - profileStrip.height - parent.spacing)
                    spacing: 6

                    // Sched-Ext Overview Card
                    WidgetStatusCard {
                        width: root.compactMode ? ((parent.width - parent.spacing) / 2) : ((parent.width - (2 * parent.spacing)) / 3)
                        height: parent.height
                        title: "Scheduler"
                        icon: "󰻠"
                        status: (root.activeScheduler.length > 0 && root.activeScheduler !== "unknown" && root.activeScheduler !== "Disabled") ? "Active" : "Off"
                        statusColor: (root.activeScheduler.length > 0 && root.activeScheduler !== "unknown" && root.activeScheduler !== "Disabled") ? StyleTokens.success : StyleTokens.textMuted
                        widgetContext: root.widgetContext

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            text: (root.activeSchedulerMode.length > 0)
                                ? (root.activeScheduler + " • " + root.activeSchedulerMode)
                                : (root.activeScheduler || "Disabled")
                            role: "caption"
                            overflowMode: "elide"
                            colorOverride: StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }
                    }

                    // Thermal & TLP Overview Card
                    WidgetStatusCard {
                        visible: !root.compactMode
                        width: (parent.width - (2 * parent.spacing)) / 3
                        height: parent.height
                        title: "Thermal"
                        icon: "󰏈"
                        status: root.thermalProfileLabel || "Auto"
                        statusColor: root.thermalProfileLevel >= 3 ? StyleTokens.danger : (root.thermalProfileLevel >= 1 ? StyleTokens.accent : StyleTokens.success)
                        widgetContext: root.widgetContext

                        WidgetProgressBar {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            barHeight: 4
                            value: Math.min(1.0, Math.max(0.1, (root.thermalProfileLevel + 1) / 4.0))
                            fillColor: root.thermalProfileLevel >= 3 ? StyleTokens.danger : (root.thermalProfileLevel >= 1 ? StyleTokens.accent : StyleTokens.success)
                            trackColor: StyleTokens.track
                        }
                    }

                    // Processes Overview Card
                    WidgetStatusCard {
                        width: root.compactMode ? ((parent.width - parent.spacing) / 2) : ((parent.width - (2 * parent.spacing)) / 3)
                        height: parent.height
                        title: "Processes"
                        icon: "󱌢"
                        status: root.processErrorCount > 0
                            ? (root.processErrorCount + " Err")
                            : (root.overriddenProcessCount > 0 ? (root.overriddenProcessCount + " Ovr") : "OK")
                        statusColor: root.processErrorCount > 0
                            ? StyleTokens.danger
                            : (root.overriddenProcessCount > 0 ? StyleTokens.warning : StyleTokens.success)
                        actionIcon: (root.processErrorCount > 0 || root.overriddenProcessCount > 0) ? "󰑐" : ""
                        widgetContext: root.widgetContext
                        onActionClicked: {
                            PowerManagerService.reconcileProcesses();
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            text: root.processErrorCount > 0
                                ? (root.processErrorCount + " issue(s)")
                                : (root.overriddenProcessCount > 0
                                    ? (root.overriddenProcessCount + " overridden")
                                    : "All policies aligned")
                            role: "caption"
                            overflowMode: "elide"
                            colorOverride: root.processErrorCount > 0 ? StyleTokens.danger : (root.overriddenProcessCount > 0 ? StyleTokens.warning : StyleTokens.textSecondary)
                            widgetContext: root.widgetContext
                        }
                    }
                }
            }

            // ── TAB 2: POWER & THERMALS ──────────────────────────────────────
            Column {
                id: powerView
                anchors.fill: parent
                visible: root.activeTab === "power"
                spacing: 6

                // ACPI Thermal Profile Card
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 6
                            WidgetIconGlyph {
                                glyph: "󰏈"
                                size: 13
                                color: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "ACPI Platform Thermal Profile"
                                role: "caption"
                                colorOverride: StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "• " + root.thermalProfileLabel
                                role: "caption"
                                colorOverride: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            id: thermalStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var levels: [
                                { level: 0, label: "Low Power" },
                                { level: 1, label: "Quiet" },
                                { level: 2, label: "Balanced" },
                                { level: 3, label: "Performance" }
                            ]

                            Repeater {
                                model: thermalStrip.levels
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: modelData.level === root.thermalProfileLevel
                                    width: (thermalStrip.width - (thermalStrip.spacing * 3)) / 4
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData.label
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.setThermalLevel(modelData.level);
                                    }
                                }
                            }
                        }
                    }
                }

                // TLP-PD Power Profile Card
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 6
                            WidgetIconGlyph {
                                glyph: "󰚥"
                                size: 13
                                color: StyleTokens.success
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "TLP Power Management"
                                role: "caption"
                                colorOverride: StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "• " + root.tlpPdLabel
                                role: "caption"
                                colorOverride: StyleTokens.success
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            id: tlpStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var levels: [
                                { level: 0, label: "Power Saver" },
                                { level: 1, label: "Balanced" },
                                { level: 2, label: "Performance" }
                            ]

                            Repeater {
                                model: tlpStrip.levels
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: modelData.level === root.tlpPdLevel
                                    width: (tlpStrip.width - (tlpStrip.spacing * 2)) / 3
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData.label
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.setTlpPdLevel(modelData.level);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 3: SCHED-EXT SCHEDULER ───────────────────────────────────
            Column {
                id: schedulerView
                anchors.fill: parent
                visible: root.activeTab === "scheduler"
                spacing: 6

                // Active Status & Action Bar
                Item {
                    width: parent.width
                    height: 26

                    Row {
                        anchors.left: parent.left
                        anchors.right: schedActionsRow.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        WidgetIconGlyph {
                            glyph: "󰻠"
                            size: 15
                            color: StyleTokens.accent
                            widgetContext: root.widgetContext
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        WidgetTextView {
                            text: (root.activeScheduler.length > 0 && root.activeScheduler !== "unknown" && root.activeScheduler !== "Disabled")
                                ? (root.activeScheduler + " (" + root.activeSchedulerMode + ")")
                                : "Sched-Ext Disabled"
                            role: "body"
                            colorOverride: StyleTokens.textPrimary
                            overflowMode: "elide"
                            widgetContext: root.widgetContext
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        id: schedActionsRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        WidgetActionButton {
                            variant: "capsule"
                            icon: "󰐊"
                            label: "Apply"
                            buttonStyle: "primary"
                            widgetContext: root.widgetContext
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: {
                                PowerManagerService.applySchedExt(root.selectedScheduler, root.selectedSchedulerMode);
                            }
                        }

                        WidgetActionButton {
                            variant: "capsule"
                            icon: "󰓛"
                            label: "Stop"
                            buttonStyle: "secondary"
                            widgetContext: root.widgetContext
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: {
                                PowerManagerService.stopSchedExt();
                            }
                        }
                    }
                }

                // Schedulers Selection Strip
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        WidgetTextView {
                            text: "Select Scheduler Target"
                            role: "caption"
                            colorOverride: StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }

                        Row {
                            id: schedListStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var schedulers: [
                                "scx_bpfland",
                                "scx_flash",
                                "scx_lavd",
                                "scx_cosmos",
                                "scx_rustland"
                            ]

                            Repeater {
                                model: schedListStrip.schedulers
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: root.selectedScheduler === modelData
                                    width: (schedListStrip.width - (schedListStrip.spacing * 4)) / 5
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData.replace(/^scx_/, "")
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        root.selectedScheduler = modelData;
                                    }
                                }
                            }
                        }
                    }
                }

                // Modes Selection Strip
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        WidgetTextView {
                            text: "Select Mode Profile"
                            role: "caption"
                            colorOverride: StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }

                        Row {
                            id: schedModeStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var modes: [
                                { mode: 0, label: "Auto" },
                                { mode: 1, label: "Gaming" },
                                { mode: 2, label: "Power Save" },
                                { mode: 3, label: "Low Latency" },
                                { mode: 4, label: "Server" }
                            ]

                            Repeater {
                                model: schedModeStrip.modes
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: root.selectedSchedulerMode === modelData.mode
                                    width: (schedModeStrip.width - (schedModeStrip.spacing * 4)) / 5
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData.label
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        root.selectedSchedulerMode = modelData.mode;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 4: TUNING (DISPLAY & ANIMATIONS) ──────────────────────────
            Column {
                id: tuningView
                anchors.fill: parent
                visible: root.activeTab === "tuning"
                spacing: 6

                // Display Modes Card
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 6
                            WidgetIconGlyph {
                                glyph: "󰍹"
                                size: 13
                                color: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "Display Refresh & Resolution"
                                role: "caption"
                                colorOverride: StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "• " + root.displayModeLabel
                                role: "caption"
                                colorOverride: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            id: displayStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var modes: [
                                { level: 0, label: "60 Hz (Power Save)" },
                                { level: 2, label: "165 Hz (Smooth)" }
                            ]

                            Repeater {
                                model: displayStrip.modes
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: modelData.level === root.displayLevel
                                    width: (displayStrip.width - displayStrip.spacing) / 2
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData.label
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.setDisplayLevel(modelData.level);
                                    }
                                }
                            }
                        }
                    }
                }

                // Hyprland Animation Presets Card
                Rectangle {
                    width: parent.width
                    height: 52
                    radius: StyleTokens.radiusModule
                    color: StyleTokens.module
                    border.width: 1
                    border.color: StyleTokens.track

                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 6
                            WidgetIconGlyph {
                                glyph: "󰑐"
                                size: 13
                                color: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "Hyprland Animations"
                                role: "caption"
                                colorOverride: StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            WidgetTextView {
                                text: "• " + root.animationPreset
                                role: "caption"
                                colorOverride: StyleTokens.accent
                                widgetContext: root.widgetContext
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            id: animStrip
                            width: parent.width
                            height: 24
                            spacing: 4

                            readonly property var presets: [
                                "disable",
                                "spring",
                                "dynamic",
                                "fast",
                                "high"
                            ]

                            Repeater {
                                model: animStrip.presets
                                delegate: WidgetActionButton {
                                    readonly property bool isSelected: modelData === root.animationPreset
                                    width: (animStrip.width - (animStrip.spacing * 4)) / 5
                                    height: 24
                                    variant: "capsule"
                                    buttonStyle: isSelected ? "primary" : "secondary"
                                    label: modelData
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.setAnimationPreset(modelData);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 5: PROCESSES (PROCESS MANAGEMENT) ────────────────────────
            Column {
                id: processesView
                anchors.fill: parent
                visible: root.activeTab === "processes"
                spacing: 6

                // Toolbar with Search and Bulk Actions
                Item {
                    width: parent.width
                    height: 28

                    WidgetSearchInput {
                        id: processSearch
                        anchors.left: parent.left
                        anchors.right: bulkActionsRow.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        placeholder: "Filter processes..."
                        text: root.processSearchQuery
                        widgetContext: root.widgetContext
                        onTextEdited: function(query) {
                            root.processSearchQuery = query;
                        }
                        onCleared: {
                            root.processSearchQuery = "";
                        }
                    }

                    Row {
                        id: bulkActionsRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        WidgetActionButton {
                            variant: "capsule"
                            icon: "󰑐"
                            label: "Reconcile"
                            buttonStyle: root.processErrorCount > 0 ? "primary" : "secondary"
                            widgetContext: root.widgetContext
                            onClicked: {
                                PowerManagerService.reconcileProcesses();
                            }
                        }

                        WidgetActionButton {
                            variant: "icon"
                            icon: "󰄲"
                            buttonStyle: "ghost"
                            widgetContext: root.widgetContext
                            onClicked: {
                                PowerManagerService.applyProcessPolicy();
                            }
                        }

                        WidgetActionButton {
                            variant: "icon"
                            icon: "󰐊"
                            buttonStyle: "ghost"
                            widgetContext: root.widgetContext
                            onClicked: {
                                PowerManagerService.startDesiredProcesses();
                            }
                        }

                        WidgetActionButton {
                            variant: "icon"
                            icon: "󰓛"
                            buttonStyle: "ghost"
                            widgetContext: root.widgetContext
                            onClicked: {
                                PowerManagerService.stopOptionalProcesses();
                            }
                        }
                    }
                }

                // Scrollable Process List
                WidgetListView {
                    id: processListView
                    width: parent.width
                    height: Math.max(60, parent.height - 34)
                    model: root.filteredProcesses
                    emptyIcon: "󱌢"
                    emptyTitle: "No matching processes"
                    emptySubtitle: "All managed processes are filtered or absent."
                    widgetContext: root.widgetContext

                    delegate: WidgetListRow {
                        width: processListView.width
                        widgetContext: root.widgetContext

                        title: modelData.label
                        subtitle: modelData.category + " • " + (modelData.running ? "Running" : "Stopped")
                            + (modelData.management_state === "overridden" ? " (Overridden)" : "")
                            + (modelData.last_error ? (" • " + modelData.last_error) : "")

                        leadingContent: Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: {
                                if (modelData.last_ok === false || (modelData.last_error && modelData.last_error.length > 0)) {
                                    return StyleTokens.danger;
                                }
                                if (modelData.management_state === "overridden") {
                                    return StyleTokens.warning;
                                }
                                if (modelData.running) {
                                    return StyleTokens.success;
                                }
                                return StyleTokens.textMuted;
                            }
                        }

                        hoverActions: Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            WidgetActionButton {
                                variant: "icon"
                                icon: modelData.running ? "󰓛" : "󰐊"
                                buttonStyle: "ghost"
                                widgetContext: root.widgetContext
                                onClicked: {
                                    const nextAction = modelData.running ? "stop" : "start";
                                    PowerManagerService.runProcess(modelData.id, nextAction);
                                }
                            }

                            WidgetActionButton {
                                variant: "icon"
                                icon: "󰑐"
                                buttonStyle: "ghost"
                                widgetContext: root.widgetContext
                                onClicked: {
                                    PowerManagerService.runProcess(modelData.id, "restart");
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
