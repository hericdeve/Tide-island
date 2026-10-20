import QtQuick
import QtQuick.Controls
import IslandBackend
import "."
import "../components"

FocusScope {
    id: root

    // ── Standard Widget Contract ─────────────────────────────────────────────
    property var widgetContext: null
    property int slotSpan: 2
    property bool isEditMode: false
    property bool isPageActive: false
    property real baseSlotHeight: (widgetContext && widgetContext.baseSlotHeight > 0)
        ? widgetContext.baseSlotHeight : 140
    property real maxAllowedExpansion: 0

    focus: root.isPageActive

    onIsPageActiveChanged: {
        if (root.isPageActive) {
            Qt.callLater(() => {
                if (root.isPageActive) {
                    root.forceActiveFocus();
                }
            });
        }
    }

    // ── Workspace State ──────────────────────────────────────────────────────
    property string activeSection: "overview" // "overview" | "power" | "scheduler" | "environment" | "processes"
    property string processSearchQuery: ""
    property string processFilter: "attention" // "all" | "attention" | "running" | "optional"

    // Scheduler local selection state
    property string selectedScheduler: ""
    property int selectedSchedulerMode: 0

    onActiveSectionChanged: {
        if (root.activeSection === "processes") {
            PowerManagerService.fetchDashboard(true);
        }
    }

    readonly property bool hasActiveTextInput: {
        return typeof processSearch !== "undefined" && processSearch && processSearch.visible && processSearch.hasActiveFocus;
    }

    // ── Dynamic Height Protocol ──────────────────────────────────────────────
    readonly property real requestedContentWidth: 0
    readonly property real requestedExtraHeight: {
        switch (root.activeSection) {
        case "overview": return 210;
        case "power": return 250;
        case "scheduler": return 280;
        case "environment": return 280;
        case "processes": return 330;
        default: return 180;
        }
    }
    readonly property real requestedContentHeight: root.baseSlotHeight + Math.min(root.maxAllowedExpansion, root.requestedExtraHeight)

    // ── Layout Metrics ───────────────────────────────────────────────────────
    readonly property bool useVerticalRail: width >= 460 && slotSpan >= 2
    readonly property real railWidth: 104
    readonly property real topBarHeight: 36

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
    readonly property string noctaliaLabel: PowerManagerService.noctaliaLabel
    readonly property int noctaliaLevel: PowerManagerService.noctaliaLevel
    readonly property var profiles: PowerManagerService.profiles || []
    readonly property var currentProfileData: PowerManagerService.currentProfileData || ({})
    readonly property var processesList: PowerManagerService.processesList || []
    readonly property int processErrorCount: PowerManagerService.processErrorCount
    readonly property int overriddenProcessCount: PowerManagerService.overriddenProcessCount
    readonly property bool isApplying: PowerManagerService.isApplying
    readonly property bool hasProcessSnapshot: PowerManagerService.hasProcessSnapshot

    // Notice resolution
    readonly property string noticeText: {
        if (PowerManagerService.lastError && PowerManagerService.lastError.length > 0) {
            return PowerManagerService.lastError;
        }
        const warnings = PowerManagerService.configWarnings || [];
        if (warnings.length > 0) {
            const firstWarn = warnings[0];
            return (typeof firstWarn === "string") ? firstWarn : (firstWarn.message || "Configuration warning");
        }
        const subErrs = PowerManagerService.subsystemErrors || ({});
        const errKeys = Object.keys(subErrs);
        if (errKeys.length > 0) {
            const val = subErrs[errKeys[0]];
            return (typeof val === "string") ? (errKeys[0] + ": " + val) : (errKeys[0] + ": subsystem error");
        }
        return "";
    }

    readonly property color noticeColor: {
        if (PowerManagerService.lastError && PowerManagerService.lastError.length > 0) {
            return StyleTokens.danger;
        }
        return StyleTokens.warning;
    }

    function glyphForProfile(profileId) {
        switch (profileId) {
            case 0: return "󰾆"; // Eco / Power-save
            case 1: return "󰾅"; // Balanced / Quiet
            case 2: return "󰓅"; // Performance
            case 3: return "󰊴"; // Gaming
            case 4: return "󰓹"; // Turbo / Extreme
            default: return "󰚥";
        }
    }

    function colorForProfile(profileId) {
        switch (profileId) {
            case 0: return StyleTokens.success;
            case 1: return StyleTokens.accent;
            case 2: return StyleTokens.warning;
            case 3: return StyleTokens.danger;
            case 4: return StyleTokens.danger;
            default: return StyleTokens.textSecondary;
        }
    }

    readonly property string profileGlyph: glyphForProfile(currentProfileId)
    readonly property color profileColor: colorForProfile(currentProfileId)

    // ── Synchronize Scheduler Selection ──────────────────────────────────────
    function syncSchedulerDefaults() {
        const schedModule = PowerManagerService.moduleData("sched_ext");
        const levels = (schedModule.levels || []).filter(l => l.value !== 0 && l.label && l.label.length > 0);
        let defaultSched = "";
        if (schedModule.current_scheduler && schedModule.current_scheduler !== "unknown" && schedModule.current_scheduler !== "") {
            defaultSched = schedModule.current_scheduler;
        } else if (schedModule.configured_profile_scheduler && schedModule.configured_profile_scheduler !== "") {
            defaultSched = schedModule.configured_profile_scheduler;
        } else if (levels.length > 0) {
            defaultSched = levels[0].label;
        }

        if (root.selectedScheduler === "" && defaultSched !== "") {
            root.selectedScheduler = defaultSched;
        }

        if (root.selectedSchedulerMode === 0) {
            if (schedModule.current_mode !== undefined && schedModule.current_mode !== null) {
                root.selectedSchedulerMode = schedModule.current_mode;
            } else if (schedModule.configured_profile_mode !== undefined && schedModule.configured_profile_mode !== null) {
                root.selectedSchedulerMode = schedModule.configured_profile_mode;
            }
        }
    }

    onActiveSchedulerChanged: syncSchedulerDefaults()
    Component.onCompleted: syncSchedulerDefaults()

    // ── Filtered Process Calculation ─────────────────────────────────────────
    readonly property var filteredProcesses: {
        const list = root.processesList || [];
        const q = root.processSearchQuery.trim().toLowerCase();
        const f = root.processFilter;

        let filtered = list.filter(p => {
            // Apply text filter
            if (q.length > 0) {
                const matchLabel = p.label && p.label.toLowerCase().indexOf(q) !== -1;
                const matchId = p.id && p.id.toLowerCase().indexOf(q) !== -1;
                const matchCat = p.category && p.category.toLowerCase().indexOf(q) !== -1;
                if (!matchLabel && !matchId && !matchCat) return false;
            }

            // Apply category filter
            if (f === "attention") {
                const isFailed = (p.last_ok === false) || (p.last_error && p.last_error.length > 0);
                const isOverridden = p.management_state === "overridden";
                const isUnaligned = p.is_aligned === false;
                return isFailed || isOverridden || isUnaligned;
            } else if (f === "running") {
                return !!p.running;
            } else if (f === "optional") {
                return !!p.optional;
            }
            return true; // "all"
        });

        // Sort: failed/error first, then overridden/unaligned, then healthy; secondary by label
        filtered.sort((a, b) => {
            const aFail = (a.last_ok === false) || (a.last_error && a.last_error.length > 0);
            const bFail = (b.last_ok === false) || (b.last_error && b.last_error.length > 0);
            if (aFail !== bFail) return aFail ? -1 : 1;

            const aWarn = (a.management_state === "overridden") || (a.is_aligned === false);
            const bWarn = (b.management_state === "overridden") || (b.is_aligned === false);
            if (aWarn !== bWarn) return aWarn ? -1 : 1;

            const aName = (a.label || a.id || "").toLowerCase();
            const bName = (b.label || b.id || "").toLowerCase();
            return aName.localeCompare(bName);
        });

        return filtered;
    }

    // ── Keyboard Navigation & Actions ────────────────────────────────────────
    function cycleProfile() {
        PowerManagerService.cycleProfile();
    }

    function reconcile() {
        PowerManagerService.reconcileProcesses();
    }

    function adaptProfile() {
        PowerManagerService.adaptProfile();
    }

    function nextSection() {
        const sections = ["overview", "power", "scheduler", "environment", "processes"];
        const idx = sections.indexOf(root.activeSection);
        const nextIdx = (idx + 1) % sections.length;
        root.activeSection = sections[nextIdx];
    }

    Keys.onPressed: function(event) {
        if (root.hasActiveTextInput) {
            return;
        }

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
            root.nextSection();
            event.accepted = true;
        }
    }

    // ── Root UI Container ────────────────────────────────────────────────────
    Column {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 6

        // ── Top Status Line (36px) ───────────────────────────────────────────
        Item {
            id: topBar
            width: parent.width
            height: root.topBarHeight

            Rectangle {
                anchors.fill: parent
                radius: StyleTokens.radiusButton
                color: StyleTokens.module
                border.color: StyleTokens.track
                border.width: 1
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                WidgetIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: root.profileGlyph
                    size: 16
                    color: root.profileColor
                    widgetContext: root.widgetContext
                }

                WidgetTextView {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.currentProfileName
                    role: "title"
                    widgetContext: root.widgetContext
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 14
                    color: StyleTokens.track
                }

                WidgetIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: root.powerSource === "battery" ? "󰂁" : "󰚥"
                    size: 13
                    color: StyleTokens.textTertiary
                    widgetContext: root.widgetContext
                }

                WidgetTextView {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.width >= 340
                    text: root.powerSource === "battery" ? "Battery" : "AC Power"
                    role: "caption"
                    colorOverride: StyleTokens.textTertiary
                    widgetContext: root.widgetContext
                }

                WidgetIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.isApplying
                    glyph: "󰑮"
                    size: 12
                    color: StyleTokens.accent
                    animation: "spin"
                    widgetContext: root.widgetContext
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    buttonStyle: "ghost"
                    icon: "󱐋"
                    widgetContext: root.widgetContext
                    onClicked: root.adaptProfile()
                }

                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    buttonStyle: "ghost"
                    icon: "󰑐"
                    widgetContext: root.widgetContext
                    onClicked: PowerManagerService.fetchDashboard(root.activeSection === "processes")
                }

                WidgetActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "icon"
                    buttonStyle: "ghost"
                    icon: "󰍹"
                    widgetContext: root.widgetContext
                    onClicked: PowerManagerService.launchDesktopDashboard()
                }
            }
        }

        // ── Notice Strip (if error or warning exists) ────────────────────────
        Rectangle {
            id: noticeStrip
            width: parent.width
            height: noticeTextItem.implicitHeight + 8
            visible: root.noticeText.length > 0
            radius: StyleTokens.radiusButton
            color: StyleTokens.cardFillActive
            border.color: root.noticeColor
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6

                WidgetIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰀪"
                    size: 12
                    color: root.noticeColor
                    widgetContext: root.widgetContext
                }

                WidgetTextView {
                    id: noticeTextItem
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 24
                    text: root.noticeText
                    role: "caption"
                    overflowMode: "wrap"
                    colorOverride: root.noticeColor
                    widgetContext: root.widgetContext
                }
            }
        }

        // ── Main Workspace Body (Rail/Bar + Content Pane) ────────────────────
        Item {
            id: mainContainer
            width: parent.width
            height: parent.height - topBar.height - (noticeStrip.visible ? noticeStrip.height + parent.spacing : 0) - parent.spacing

            // ── Horizontal Nav Bar for narrow/single-slot layouts ─────────────
            Row {
                id: horizontalNavBar
                visible: !root.useVerticalRail
                width: parent.width
                height: 28
                spacing: 4

                PowerManagerNavItem {
                    icon: "󰚥"
                    label: "Overview"
                    compact: root.width < 340
                    selected: root.activeSection === "overview"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "overview"
                }

                PowerManagerNavItem {
                    icon: "󰠠"
                    label: "Power"
                    compact: root.width < 340
                    selected: root.activeSection === "power"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "power"
                }

                PowerManagerNavItem {
                    icon: "󰓅"
                    label: "Scheduler"
                    compact: root.width < 340
                    selected: root.activeSection === "scheduler"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "scheduler"
                }

                PowerManagerNavItem {
                    icon: "󰔄"
                    label: "Environment"
                    compact: root.width < 340
                    selected: root.activeSection === "environment"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "environment"
                }

                PowerManagerNavItem {
                    icon: "󰒋"
                    label: "Processes"
                    compact: root.width < 340
                    selected: root.activeSection === "processes"
                    attentionColor: (root.processErrorCount > 0)
                        ? StyleTokens.danger
                        : ((root.overriddenProcessCount > 0) ? StyleTokens.warning : StyleTokens.transparent)
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "processes"
                }
            }

            // ── Vertical Nav Rail for wide/two-slot layouts ───────────────────
            Column {
                id: verticalNavRail
                visible: root.useVerticalRail
                width: root.railWidth
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 4

                PowerManagerNavItem {
                    width: parent.width
                    icon: "󰚥"
                    label: "Overview"
                    selected: root.activeSection === "overview"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "overview"
                }

                PowerManagerNavItem {
                    width: parent.width
                    icon: "󰠠"
                    label: "Power"
                    selected: root.activeSection === "power"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "power"
                }

                PowerManagerNavItem {
                    width: parent.width
                    icon: "󰓅"
                    label: "Scheduler"
                    selected: root.activeSection === "scheduler"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "scheduler"
                }

                PowerManagerNavItem {
                    width: parent.width
                    icon: "󰔄"
                    label: "Environment"
                    selected: root.activeSection === "environment"
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "environment"
                }

                PowerManagerNavItem {
                    width: parent.width
                    icon: "󰒋"
                    label: "Processes"
                    selected: root.activeSection === "processes"
                    attentionColor: (root.processErrorCount > 0)
                        ? StyleTokens.danger
                        : ((root.overriddenProcessCount > 0) ? StyleTokens.warning : StyleTokens.transparent)
                    widgetContext: root.widgetContext
                    onClicked: root.activeSection = "processes"
                }
            }

            // ── Detail Content Area ──────────────────────────────────────────
            Item {
                id: contentPane
                anchors.left: root.useVerticalRail ? verticalNavRail.right : parent.left
                anchors.leftMargin: root.useVerticalRail ? 8 : 0
                anchors.right: parent.right
                anchors.top: root.useVerticalRail ? parent.top : horizontalNavBar.bottom
                anchors.topMargin: root.useVerticalRail ? 0 : 6
                anchors.bottom: parent.bottom

                Flickable {
                    id: contentFlickable
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: contentColumn.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: contentColumn
                        width: parent.width
                        spacing: 8

                        // ═════════════════════════════════════════════════════
                        // SECTION 1: OVERVIEW
                        // ═════════════════════════════════════════════════════
                        Column {
                            width: parent.width
                            spacing: 8
                            visible: root.activeSection === "overview"

                            // Current Profile Status Card
                            WidgetStatusCard {
                                width: parent.width
                                height: 50
                                title: root.currentProfileName
                                icon: root.profileGlyph
                                status: (root.powerSource === "battery" ? "Battery" : "AC") + " Active"
                                statusColor: root.profileColor
                                widgetContext: root.widgetContext
                            }

                            // Profiles Section Header
                            Row {
                                width: parent.width
                                height: 16
                                spacing: 6

                                WidgetTextView {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Power Profiles"
                                    role: "caption"
                                    colorOverride: StyleTokens.textPrimary
                                    widgetContext: root.widgetContext
                                }

                                WidgetTextView {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "(" + root.profiles.length + ")"
                                    role: "caption"
                                    colorOverride: StyleTokens.textTertiary
                                    widgetContext: root.widgetContext
                                }
                            }

                            // Compact 2-Column Profiles Grid
                            Grid {
                                id: profilesGrid
                                width: parent.width
                                columns: (contentPane.width >= 280) ? 2 : 1
                                spacing: 6

                                Repeater {
                                    model: root.profiles
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: (profilesGrid.columns === 2)
                                            ? Math.floor((profilesGrid.width - profilesGrid.spacing) / 2)
                                            : profilesGrid.width
                                        height: 42
                                        icon: root.glyphForProfile(modelData.id)
                                        iconColor: (modelData.id === root.currentProfileId)
                                            ? root.colorForProfile(modelData.id)
                                            : StyleTokens.textSecondary
                                        title: modelData.name || ("Profile " + modelData.id)
                                        subtitle: {
                                            const details = modelData.module_details || {};
                                            const getLabel = function(m) {
                                                if (!m) return "";
                                                if (typeof m === "string") return m;
                                                if (typeof m === "object") {
                                                    if (m.enabled === false) return "";
                                                    return m.level_label || m.label || m.level_description || m.description || "";
                                                }
                                                return "";
                                            };
                                            const parts = [];
                                            const therm = getLabel(details.thermal_profile);
                                            const tlp = getLabel(details.tlp_pd);
                                            const sched = getLabel(details.sched_ext);
                                            const disp = getLabel(details.display);

                                            if (therm.length > 0) {
                                                parts.push(therm);
                                            } else if (tlp.length > 0) {
                                                parts.push(tlp);
                                            }

                                            if (sched.length > 0 && sched !== "Disabled") {
                                                parts.push(sched);
                                            } else if (disp.length > 0) {
                                                const split = disp.split("@");
                                                if (split.length > 1) {
                                                    parts.push(split[1].indexOf("Hz") >= 0 ? split[1] : (split[1] + "Hz"));
                                                }
                                            }
                                            return parts.length > 0 ? parts.join(" • ") : (modelData.description || "");
                                        }
                                        selected: modelData.id === root.currentProfileId
                                        pending: root.isApplying && modelData.id === root.currentProfileId
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setProfile(modelData.id)
                                    }
                                }
                            }

                            // Telemetry Section Header
                            WidgetTextView {
                                width: parent.width
                                text: "Subsystem Telemetry"
                                role: "caption"
                                colorOverride: StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                            }

                            // Four Diagnostic Cards
                            Grid {
                                id: diagnosticsGrid
                                width: parent.width
                                columns: (contentPane.width >= 280) ? 2 : 1
                                spacing: 6

                                // 1. Scheduler Diagnostic
                                WidgetStatusCard {
                                    width: (diagnosticsGrid.columns === 2)
                                        ? Math.floor((diagnosticsGrid.width - diagnosticsGrid.spacing) / 2)
                                        : diagnosticsGrid.width
                                    height: 44
                                    title: "Scheduler"
                                    icon: "󰓅"
                                    status: root.activeScheduler.length > 0
                                        ? (root.activeScheduler + (root.activeSchedulerMode.length > 0 ? " (" + root.activeSchedulerMode + ")" : ""))
                                        : "Default (CFS/EEVDF)"
                                    statusColor: StyleTokens.textSecondary
                                    clickable: true
                                    widgetContext: root.widgetContext
                                    onClicked: root.activeSection = "scheduler"
                                }

                                // 2. Thermal Diagnostic
                                WidgetStatusCard {
                                    width: (diagnosticsGrid.columns === 2)
                                        ? Math.floor((diagnosticsGrid.width - diagnosticsGrid.spacing) / 2)
                                        : diagnosticsGrid.width
                                    height: 44
                                    title: "Thermal"
                                    icon: "󰠠"
                                    status: root.thermalProfileLabel.length > 0 ? root.thermalProfileLabel : "Standard"
                                    statusColor: StyleTokens.textSecondary
                                    clickable: true
                                    widgetContext: root.widgetContext
                                    onClicked: root.activeSection = "power"
                                }

                                // 3. Display Diagnostic
                                WidgetStatusCard {
                                    width: (diagnosticsGrid.columns === 2)
                                        ? Math.floor((diagnosticsGrid.width - diagnosticsGrid.spacing) / 2)
                                        : diagnosticsGrid.width
                                    height: 44
                                    title: "Display"
                                    icon: "󰍹"
                                    status: root.displayModeLabel.length > 0 ? root.displayModeLabel : "Standard"
                                    statusColor: StyleTokens.textSecondary
                                    clickable: true
                                    widgetContext: root.widgetContext
                                    onClicked: root.activeSection = "environment"
                                }

                                // 4. Process Health Diagnostic
                                WidgetStatusCard {
                                    width: (diagnosticsGrid.columns === 2)
                                        ? Math.floor((diagnosticsGrid.width - diagnosticsGrid.spacing) / 2)
                                        : diagnosticsGrid.width
                                    height: 44
                                    title: "Processes"
                                    icon: "󰒋"
                                    status: (root.processErrorCount > 0)
                                        ? (root.processErrorCount + " Errors")
                                        : ((root.overriddenProcessCount > 0)
                                            ? (root.overriddenProcessCount + " Overridden")
                                            : "All Aligned")
                                    statusColor: (root.processErrorCount > 0)
                                        ? StyleTokens.danger
                                        : ((root.overriddenProcessCount > 0) ? StyleTokens.warning : StyleTokens.success)
                                    clickable: true
                                    widgetContext: root.widgetContext
                                    onClicked: root.activeSection = "processes"
                                }
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // SECTION 2: POWER (Thermal & TLP-PD)
                        // ═════════════════════════════════════════════════════
                        Column {
                            width: parent.width
                            spacing: 10
                            visible: root.activeSection === "power"

                            // ACPI Thermal Group
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var thermalMod: PowerManagerService.moduleData("thermal_profile")
                                readonly property bool isAvail: !!thermalMod.available && (thermalMod.enabled !== false)
                                readonly property var levels: thermalMod.levels || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󰠠"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "ACPI Thermal Profile"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: !parent.isAvail || parent.levels.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "ACPI Thermal Unavailable"
                                        subtitle: "No platform thermal governor detected on this hardware."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Repeater {
                                    model: parent.isAvail ? parent.levels : []
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label || ("Level " + modelData.value)
                                        subtitle: modelData.description || ""
                                        selected: modelData.value === root.thermalProfileLevel
                                        pending: root.isApplying && modelData.value === root.thermalProfileLevel
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setThermalLevel(modelData.value)
                                    }
                                }
                            }

                            // TLP-PD Group
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var tlpMod: PowerManagerService.moduleData("tlp_pd")
                                readonly property bool isAvail: !!tlpMod.available && (tlpMod.enabled !== false)
                                readonly property var levels: tlpMod.levels || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󱐋"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "TLP-PD Power Profiles"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: !parent.isAvail || parent.levels.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "TLP-PD Unavailable"
                                        subtitle: "TLP power management daemon is not active."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Repeater {
                                    model: parent.isAvail ? parent.levels : []
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label || ("Level " + modelData.value)
                                        subtitle: modelData.description || ""
                                        selected: modelData.value === root.tlpPdLevel
                                        pending: root.isApplying && modelData.value === root.tlpPdLevel
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setTlpPdLevel(modelData.value)
                                    }
                                }
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // SECTION 3: SCHEDULER (Sched-Ext)
                        // ═════════════════════════════════════════════════════
                        Column {
                            width: parent.width
                            spacing: 8
                            visible: root.activeSection === "scheduler"

                            readonly property var schedMod: PowerManagerService.moduleData("sched_ext")
                            readonly property bool isAvail: !!schedMod.available && (schedMod.enabled !== false)
                            readonly property var schedLevels: (schedMod.levels || []).filter(l => l.value !== 0 && l.label && l.label.length > 0)
                            readonly property var modeProfiles: schedMod.scheduler_mode_profiles || ({})
                            readonly property var currentModes: {
                                if (root.selectedScheduler && modeProfiles[root.selectedScheduler]) {
                                    return modeProfiles[root.selectedScheduler];
                                }
                                return schedMod.mode_options || [];
                            }
                            readonly property var guidance: {
                                const g = schedMod.scheduler_guidance || ({});
                                return (root.selectedScheduler && g[root.selectedScheduler]) ? g[root.selectedScheduler] : null;
                            }

                            // Sched-ext Unavailable Banner
                            Item {
                                width: parent.width
                                height: 34
                                visible: !parent.isAvail

                                PowerManagerOptionRow {
                                    width: parent.width
                                    title: "Sched-Ext Unavailable"
                                    subtitle: "Kernel does not support sched_ext or BPF scheduler subsystem."
                                    enabled: false
                                    widgetContext: root.widgetContext
                                }
                            }

                            // Schedulers List
                            Column {
                                width: parent.width
                                spacing: 4
                                visible: parent.isAvail

                                WidgetTextView {
                                    text: "BPF Schedulers"
                                    role: "caption"
                                    colorOverride: StyleTokens.textPrimary
                                    widgetContext: root.widgetContext
                                }

                                Repeater {
                                    model: parent.parent.schedLevels
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label
                                        subtitle: modelData.description || ""
                                        badge: (modelData.label === root.activeScheduler) ? "Active" : ""
                                        selected: modelData.label === root.selectedScheduler
                                        widgetContext: root.widgetContext
                                        onClicked: {
                                            root.selectedScheduler = modelData.label;
                                        }
                                    }
                                }
                            }

                            // Modes for selected scheduler
                            Column {
                                width: parent.width
                                spacing: 4
                                visible: parent.isAvail && parent.currentModes.length > 0

                                WidgetTextView {
                                    text: "Operating Mode"
                                    role: "caption"
                                    colorOverride: StyleTokens.textPrimary
                                    widgetContext: root.widgetContext
                                }

                                Flow {
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: parent.parent.parent.currentModes
                                        delegate: PowerManagerOptionRow {
                                            required property var modelData
                                            width: (parent.width - 4) / 2
                                            title: modelData.label || ("Mode " + modelData.value)
                                            subtitle: modelData.description || ""
                                            selected: modelData.value === root.selectedSchedulerMode
                                            widgetContext: root.widgetContext
                                            onClicked: {
                                                root.selectedSchedulerMode = modelData.value;
                                            }
                                        }
                                    }
                                }
                            }

                            // Scheduler Guidance Details Box
                            Rectangle {
                                width: parent.width
                                height: guidanceCol.implicitHeight + 12
                                visible: parent.isAvail && parent.guidance !== null
                                radius: StyleTokens.radiusButton
                                color: StyleTokens.module
                                border.color: StyleTokens.track
                                border.width: 1
                                Column {
                                    id: guidanceCol
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 4

                                    WidgetTextView {
                                        width: parent.width
                                        text: parent.parent.parent.guidance ? (parent.parent.parent.guidance.summary || "") : ""
                                        role: "caption"
                                        colorOverride: StyleTokens.textSecondary
                                        overflowMode: "wrap"
                                        widgetContext: root.widgetContext
                                    }

                                    WidgetTextView {
                                        width: parent.width
                                        visible: parent.parent.parent.guidance && parent.parent.parent.guidance.best_for
                                        text: parent.parent.parent.guidance && parent.parent.parent.guidance.best_for
                                            ? ("Best for: " + parent.parent.parent.guidance.best_for.join(", "))
                                            : ""
                                        role: "caption"
                                        colorOverride: StyleTokens.textTertiary
                                        overflowMode: "wrap"
                                        widgetContext: root.widgetContext
                                    }
                                }
                            }

                            // Apply and Disable Controls
                            Row {
                                width: parent.width
                                spacing: 8
                                visible: parent.isAvail

                                WidgetActionButton {
                                    buttonStyle: "secondary"
                                    variant: "capsule"
                                    label: "Apply Scheduler"
                                    icon: "󰑮"
                                    enabled: root.selectedScheduler.length > 0 && !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.applySchedExt(root.selectedScheduler, root.selectedSchedulerMode);
                                    }
                                }

                                WidgetActionButton {
                                    buttonStyle: "danger"
                                    variant: "capsule"
                                    label: "Disable"
                                    icon: "󰚥"
                                    enabled: !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: {
                                        PowerManagerService.stopSchedExt();
                                    }
                                }
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // SECTION 4: ENVIRONMENT
                        // ═════════════════════════════════════════════════════
                        Column {
                            width: parent.width
                            spacing: 10
                            visible: root.activeSection === "environment"

                            // 1. Display Modes
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var displayMod: PowerManagerService.moduleData("display")
                                readonly property bool isAvail: !!displayMod.available && (displayMod.enabled !== false)
                                readonly property var levels: displayMod.levels || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󰍹"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "Display Refresh & Resolution"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: !parent.isAvail || parent.levels.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "Display Module Unavailable"
                                        subtitle: "No display profile control supported on this compositor."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Repeater {
                                    model: parent.isAvail ? parent.levels : []
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label || ("Mode " + modelData.value)
                                        subtitle: modelData.description || ""
                                        selected: modelData.value === root.displayLevel
                                        pending: root.isApplying && modelData.value === root.displayLevel
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setDisplayLevel(modelData.value)
                                    }
                                }
                            }

                            // 2. Window Decorations
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var decorMod: PowerManagerService.moduleData("decorations")
                                readonly property bool isAvail: !!decorMod.available && (decorMod.enabled !== false)
                                readonly property var levels: decorMod.levels || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󰔄"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "Window Decorations & Blur"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: !parent.isAvail || parent.levels.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "Decorations Unavailable"
                                        subtitle: "Hyprland decoration control not available."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Repeater {
                                    model: parent.isAvail ? parent.levels : []
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label || ("Level " + modelData.value)
                                        subtitle: modelData.description || ""
                                        selected: modelData.value === root.decorationsLevel
                                        pending: root.isApplying && modelData.value === root.decorationsLevel
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setDecorationLevel(modelData.value)
                                    }
                                }
                            }

                            // 3. Animation Presets
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var animData: PowerManagerService.animationsData || ({})
                                readonly property var presets: animData.available_presets || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󰑮"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "Hyprland Animation Presets"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: parent.presets.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "Animation Presets Unavailable"
                                        subtitle: "No animation profiles found."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Flow {
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: parent.parent.presets
                                        delegate: PowerManagerOptionRow {
                                            required property var modelData
                                            width: (parent.width - 4) / 2
                                            title: String(modelData)
                                            selected: String(modelData) === root.animationPreset
                                            pending: root.isApplying && String(modelData) === root.animationPreset
                                            widgetContext: root.widgetContext
                                            onClicked: PowerManagerService.setAnimationPreset(String(modelData))
                                        }
                                    }
                                }
                            }

                            // 4. Noctalia Performance Mode
                            Column {
                                width: parent.width
                                spacing: 4

                                readonly property var noctaliaMod: PowerManagerService.moduleData("noctalia")
                                readonly property bool isAvail: !!noctaliaMod.available && (noctaliaMod.enabled !== false)
                                readonly property var levels: noctaliaMod.levels || []

                                Row {
                                    spacing: 6
                                    WidgetIconGlyph {
                                        glyph: "󰓅"
                                        size: 13
                                        color: StyleTokens.textSecondary
                                        widgetContext: root.widgetContext
                                    }
                                    WidgetTextView {
                                        text: "Noctalia Shell Performance Mode"
                                        role: "caption"
                                        colorOverride: StyleTokens.textPrimary
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: 32
                                    visible: !parent.isAvail || parent.levels.length === 0

                                    PowerManagerOptionRow {
                                        width: parent.width
                                        title: "Noctalia Module Unavailable"
                                        subtitle: "Noctalia shell service is not running."
                                        enabled: false
                                        widgetContext: root.widgetContext
                                    }
                                }

                                Repeater {
                                    model: parent.isAvail ? parent.levels : []
                                    delegate: PowerManagerOptionRow {
                                        required property var modelData
                                        width: parent.width
                                        title: modelData.label || ("Mode " + modelData.value)
                                        subtitle: modelData.description || ""
                                        selected: modelData.value === root.noctaliaLevel
                                        pending: root.isApplying && modelData.value === root.noctaliaLevel
                                        widgetContext: root.widgetContext
                                        onClicked: PowerManagerService.setNoctaliaLevel(modelData.value)
                                    }
                                }
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // SECTION 5: PROCESSES
                        // ═════════════════════════════════════════════════════
                        Column {
                            width: parent.width
                            spacing: 6
                            visible: root.activeSection === "processes"

                            // Filter Chips & Bulk Action Controls
                            Row {
                                width: parent.width
                                spacing: 4

                                PowerManagerNavItem {
                                    compact: true
                                    icon: "󰀪"
                                    label: "Attention"
                                    selected: root.processFilter === "attention"
                                    attentionColor: (root.processErrorCount > 0)
                                        ? StyleTokens.danger
                                        : ((root.overriddenProcessCount > 0) ? StyleTokens.warning : StyleTokens.transparent)
                                    widgetContext: root.widgetContext
                                    onClicked: root.processFilter = "attention"
                                }

                                PowerManagerNavItem {
                                    compact: true
                                    icon: "󰒋"
                                    label: "All (" + root.processesList.length + ")"
                                    selected: root.processFilter === "all"
                                    widgetContext: root.widgetContext
                                    onClicked: root.processFilter = "all"
                                }

                                PowerManagerNavItem {
                                    compact: true
                                    icon: "󰐊"
                                    label: "Running"
                                    selected: root.processFilter === "running"
                                    widgetContext: root.widgetContext
                                    onClicked: root.processFilter = "running"
                                }

                                PowerManagerNavItem {
                                    compact: true
                                    icon: "󰅙"
                                    label: "Optional"
                                    selected: root.processFilter === "optional"
                                    widgetContext: root.widgetContext
                                    onClicked: root.processFilter = "optional"
                                }
                            }

                            // Search Field
                            WidgetSearchInput {
                                id: processSearch
                                width: parent.width
                                placeholder: "Filter processes..."
                                text: root.processSearchQuery
                                widgetContext: root.widgetContext
                                onAccepted: (query) => {
                                    root.processSearchQuery = query;
                                }
                                onCleared: {
                                    root.processSearchQuery = "";
                                }
                            }

                            // Bulk Policy Actions
                            Row {
                                width: parent.width
                                spacing: 4

                                WidgetActionButton {
                                    buttonStyle: "secondary"
                                    variant: "capsule"
                                    label: "Reconcile"
                                    icon: "󰑮"
                                    enabled: !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: PowerManagerService.reconcileProcesses()
                                }

                                WidgetActionButton {
                                    buttonStyle: "secondary"
                                    variant: "capsule"
                                    label: "Apply Policy"
                                    icon: "󰚥"
                                    enabled: !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: PowerManagerService.applyProcessPolicy()
                                }

                                WidgetActionButton {
                                    buttonStyle: "secondary"
                                    variant: "capsule"
                                    label: "Start Desired"
                                    icon: "󰐊"
                                    enabled: !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: PowerManagerService.startDesiredProcesses()
                                }

                                WidgetActionButton {
                                    buttonStyle: "danger"
                                    variant: "capsule"
                                    label: "Stop Optional"
                                    icon: "󰅙"
                                    enabled: !root.isApplying
                                    widgetContext: root.widgetContext
                                    onClicked: PowerManagerService.stopOptionalProcesses()
                                }
                            }

                            // Process List View
                            WidgetListView {
                                width: parent.width
                                height: 260
                                loading: !root.hasProcessSnapshot
                                emptyIcon: "󰒋"
                                emptyTitle: "No processes match"
                                emptySubtitle: "Adjust search filter or switch to All."
                                widgetContext: root.widgetContext
                                model: root.filteredProcesses
                                spacing: 2

                                delegate: WidgetListRow {
                                    required property var modelData
                                    width: parent ? parent.width : 200
                                    widgetContext: root.widgetContext

                                    readonly property bool hasError: (modelData.last_ok === false)
                                        || (modelData.last_error && modelData.last_error.length > 0)
                                        || (modelData.is_aligned === false)
                                    readonly property bool isOverridden: modelData.management_state === "overridden"

                                    leadingContent: Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: modelData.running ? StyleTokens.success : StyleTokens.textTertiary

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 12
                                            height: 12
                                            radius: 6
                                            color: StyleTokens.transparent
                                            border.color: hasError
                                                ? StyleTokens.danger
                                                : (isOverridden ? StyleTokens.warning : StyleTokens.transparent)
                                            border.width: (hasError || isOverridden) ? 2 : 0
                                        }
                                    }

                                    title: modelData.label || modelData.id
                                    subtitle: {
                                        if (modelData.last_error && modelData.last_error.length > 0) {
                                            return "Error: " + modelData.last_error;
                                        }
                                        const desired = modelData.desired_state || modelData.desired_action || "";
                                        const actual = modelData.running ? "running" : "stopped";
                                        return (modelData.category || "General") + " • " + actual + (desired ? " (desired: " + desired + ")" : "");
                                    }

                                    hoverActions: Row {
                                        spacing: 2
                                        anchors.verticalCenter: parent.verticalCenter

                                        WidgetActionButton {
                                            variant: "icon"
                                            buttonStyle: "ghost"
                                            icon: modelData.running ? "󰅙" : "󰐊"
                                            widgetContext: root.widgetContext
                                            onClicked: {
                                                PowerManagerService.runProcess(modelData.id, modelData.running ? "stop" : "start");
                                            }
                                        }

                                        WidgetActionButton {
                                            variant: "icon"
                                            buttonStyle: "ghost"
                                            icon: "󰑐"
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
        }
    }
}
