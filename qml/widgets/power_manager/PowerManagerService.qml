pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    readonly property string _powerctl: {
        const local = Quickshell.env("XDG_LOCAL_HOME") || (Quickshell.env("HOME") + "/.local");
        return local + "/bin/powerctl";
    }
    readonly property string _sentinelFile: {
        const stateHome = Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state");
        return stateHome + "/powerctl/powerctl_last_op.json";
    }

    // ── Primary Power State ──────────────────────────────────────────────────
    property bool isLoaded: false
    property bool isApplying: false
    property string powerSource: "ac"
    property int currentProfileId: -1
    property string currentProfileName: "Unknown"
    property string thermalProfileLabel: ""
    property int thermalProfileLevel: 0
    property string tlpPdLabel: ""
    property int tlpPdLevel: 0
    property string activeScheduler: ""
    property string activeSchedulerMode: ""
    property string animationPreset: ""
    property int decorationsLevel: 2
    property string displayModeLabel: ""
    property int displayLevel: 2
    property string noctaliaLabel: ""
    property int noctaliaLevel: 0

    // ── Rich Subsystem Data ──────────────────────────────────────────────────
    property var profiles: []
    property var modulesData: ({})
    property var animationsData: ({})
    property var currentProfileData: ({})
    property var defaultsData: ({})
    property var subsystemErrors: ({})
    property var configWarnings: []
    property var processesList: []
    property int processErrorCount: 0
    property int overriddenProcessCount: 0
    property bool hasProcessSnapshot: false
    property string lastError: ""
    property int _pollTicks: 0

    Component.onCompleted: {
        fetchDashboard(true);
    }

    // ── Query Operations ─────────────────────────────────────────────────────
    function fetchDashboard(includeProcesses) {
        if (dashboardProc.running) return;

        const cmd = ["python3", root._powerctl, "--json", "dashboard"];
        if (!includeProcesses) {
            cmd.push("--no-processes");
        }
        dashboardProc.command = cmd;
        dashboardProc.running = true;
    }

    function moduleData(moduleName) {
        return (root.modulesData && root.modulesData[moduleName]) ? root.modulesData[moduleName] : ({});
    }
    // ── Profile Operations ───────────────────────────────────────────────────
    function setProfile(profileId) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--detach", "--json", "set", String(profileId)];
        actionProc.running = true;
    }

    function cycleProfile() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--detach", "--json", "cycle"];
        actionProc.running = true;
    }

    function adaptProfile() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--detach", "--json", "adapt"];
        actionProc.running = true;
    }

    // ── Subsystem Tuning Operations ──────────────────────────────────────────
    function setThermalLevel(level) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "module", "set", "thermal_profile", String(level)];
        actionProc.running = true;
    }

    function setTlpPdLevel(level) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "module", "set", "tlp_pd", String(level)];
        actionProc.running = true;
    }

    function setDecorationLevel(level) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "module", "set", "decorations", String(level)];
        actionProc.running = true;
    }

    function setDisplayLevel(level) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "module", "set", "display", String(level)];
        actionProc.running = true;
    }

    function setNoctaliaLevel(level) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "module", "set", "noctalia", String(level)];
        actionProc.running = true;
    }

    function setAnimationPreset(preset) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "animations", "preset", "set", preset];
        actionProc.running = true;
    }

    function applySchedExt(scheduler, mode) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--detach", "--json", "sched-ext", "apply", scheduler, String(mode)];
        actionProc.running = true;
    }

    function stopSchedExt() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--detach", "--json", "sched-ext", "apply", "", "0"];
        actionProc.running = true;
    }

    // ── Process Management Operations ────────────────────────────────────────
    function reconcileProcesses() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "process", "reconcile"];
        actionProc.running = true;
    }

    function applyProcessPolicy() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "process", "apply-policy"];
        actionProc.running = true;
    }

    function startDesiredProcesses() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "process", "start-desired"];
        actionProc.running = true;
    }

    function stopOptionalProcesses() {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "process", "stop-optional"];
        actionProc.running = true;
    }

    function runProcess(processId, action) {
        if (actionProc.running) return;
        root.isApplying = true;
        actionProc.command = ["python3", root._powerctl, "--json", "process", "run", processId, action];
        actionProc.running = true;
    }

    // ── Desktop Dashboard Launch ─────────────────────────────────────────────
    function launchDesktopDashboard() {
        const shellPath = Quickshell.env("HOME") + "/Projects/Quickshell/power-manager/shell.qml";
        if (desktopGuiProc.running) {
            desktopGuiProc.running = false;
        }
        desktopGuiProc.command = ["quickshell", "-p", shellPath];
        desktopGuiProc.running = true;
    }

    // ── Background Processes ─────────────────────────────────────────────────
    Process {
        id: dashboardProc
        command: []
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    if (!data || data.ok === false || !data.status) {
                        root.lastError = (data && data.error) ? data.error : "Failed to load dashboard state";
                        root.isApplying = false;
                        return;
                    }

                    root.powerSource = data.status.power_source || "ac";
                    root.modulesData = data.status.modules || ({});
                    root.defaultsData = data.status.defaults || ({});
                    root.subsystemErrors = data.subsystem_errors || data.status.subsystem_errors || ({});
                    root.configWarnings = data.status.config_warnings || [];

                    if (data.status.current_profile) {
                        root.currentProfileData = data.status.current_profile;
                        root.currentProfileId = (data.status.current_profile.id !== undefined)
                            ? data.status.current_profile.id : -1;
                        root.currentProfileName = data.status.current_profile.name
                            || ("Profile " + root.currentProfileId);
                    }
                    if (data.status.modules) {
                        const mods = data.status.modules;
                        if (mods.thermal_profile) {
                            root.thermalProfileLabel = mods.thermal_profile.live_level_label
                                || mods.thermal_profile.current_level_label || "";
                            root.thermalProfileLevel = (mods.thermal_profile.live_level !== undefined && mods.thermal_profile.live_level !== null)
                                ? mods.thermal_profile.live_level
                                : ((mods.thermal_profile.current_level !== undefined) ? mods.thermal_profile.current_level : 0);
                        }
                        if (mods.tlp_pd) {
                            root.tlpPdLabel = mods.tlp_pd.live_level_label
                                || mods.tlp_pd.current_level_label || "";
                            root.tlpPdLevel = (mods.tlp_pd.live_level !== undefined && mods.tlp_pd.live_level !== null)
                                ? mods.tlp_pd.live_level
                                : ((mods.tlp_pd.current_level !== undefined) ? mods.tlp_pd.current_level : 0);
                        }
                        if (mods.sched_ext) {
                            root.activeScheduler = mods.sched_ext.current_scheduler || "";
                            root.activeSchedulerMode = mods.sched_ext.current_mode_label || "";
                        }
                        if (mods.decorations) {
                            root.decorationsLevel = (mods.decorations.current_level !== undefined)
                                ? mods.decorations.current_level : 2;
                        }
                        if (mods.display) {
                            root.displayModeLabel = mods.display.live_level_label
                                || mods.display.current_level_label || "";
                            root.displayLevel = (mods.display.live_level !== undefined && mods.display.live_level !== null)
                                ? mods.display.live_level
                                : ((mods.display.current_level !== undefined) ? mods.display.current_level : 2);
                        }
                        if (mods.noctalia) {
                            root.noctaliaLabel = mods.noctalia.live_level_label
                                || mods.noctalia.current_level_label || "";
                            root.noctaliaLevel = (mods.noctalia.live_level !== undefined && mods.noctalia.live_level !== null)
                                ? mods.noctalia.live_level
                                : ((mods.noctalia.current_level !== undefined) ? mods.noctalia.current_level : 0);
                        }
                    }
                    if (data.animations) {
                        root.animationsData = data.animations;
                        root.animationPreset = data.animations.active_preset || "";
                    }
                    if (data.profiles && Array.isArray(data.profiles)) {
                        root.profiles = data.profiles;
                    }

                    if (!data.processes_skipped && data.processes && Array.isArray(data.processes)) {
                        let errs = 0;
                        let ovrs = 0;
                        const list = [];
                        for (let i = 0; i < data.processes.length; i++) {
                            const p = data.processes[i];
                            const hasError = (p.last_ok === false) || (p.last_error && p.last_error.length > 0) || !p.is_aligned;
                            if (hasError) errs++;
                            if (p.management_state === "overridden") ovrs++;
                            list.push({
                                id: p.id,
                                label: p.label || p.id,
                                category: p.category || "General",
                                running: !!p.running,
                                desired_action: p.desired_action || "",
                                desired_state: p.desired_state || "",
                                management_state: p.management_state || "managed",
                                is_aligned: p.is_aligned !== false,
                                last_ok: p.last_ok,
                                last_error: p.last_error || "",
                                type: p.type || "process",
                                optional: !!p.optional
                            });
                        }
                        root.processesList = list;
                        root.processErrorCount = errs;
                        root.overriddenProcessCount = ovrs;
                        root.hasProcessSnapshot = true;
                    }
                    root.isLoaded = true;
                    root.isApplying = false;
                    root.lastError = "";
                } catch (e) {
                    root.lastError = "Dashboard parse error: " + e.message;
                    root.isApplying = false;
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root.lastError = "powerctl exited with code " + code;
                root.isApplying = false;
            }
        }
    }

    Process {
        id: actionProc
        command: []
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.fetchDashboard(true);
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root.lastError = "powerctl action exited with code " + code;
                root.isApplying = false;
            }
        }
    }

    Process {
        id: desktopGuiProc
        command: []
        running: false
    }

    FileView {
        id: sentinelWatcher
        path: root._sentinelFile
        watchChanges: true
        preload: false
        printErrors: false

        onFileChanged: {
            root.fetchDashboard(true);
        }
    }

    Timer {
        id: pollTimer
        interval: 8000
        repeat: true
        running: true
        onTriggered: {
            root._pollTicks++;
            root.fetchDashboard(root._pollTicks % 4 === 0);
        }
    }
}
