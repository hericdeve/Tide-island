# Power Manager Full Mode Redesign Plan

## Context
Redesign only the expanded `Full.qml` presentation of the native Power Manager widget into a larger, calm, feature-complete control surface. Replace the current compressed five-tab strip and wide accent-filled selections with a workspace that uses dynamic height for readable settings and process management, while retaining the existing direct `powerctl` integration and the closed-pill/circle presentations unchanged.

The result must expose every supported power-management surface represented by the dashboard payload: profiles, ACPI thermal profiles, TLP-PD, sched-ext, animations, decorations, display modes, Noctalia, and managed processes. Accent color becomes a small state indicator only; selected rows use neutral surfaces and ordinary actions remain compact, secondary, or ghost controls.

## Approach

### 1. Preserve complete dashboard state and repair action coverage

Update `qml/widgets/power_manager/PowerManagerService.qml` before changing the view so the redesigned UI has a stable, complete model.

- Add `property string noctaliaLabel: ""`, `property int noctaliaLevel: 0`, `property var subsystemErrors: ({})`, `property var configWarnings: []`, and `property bool hasProcessSnapshot: false`. During the successful `dashboardProc.stdout.onStreamFinished` parse, assign `subsystemErrors` from `data.subsystem_errors || data.status.subsystem_errors || ({})` and `configWarnings` from `data.status.config_warnings || []`; derive `noctaliaLabel` from `mods.noctalia.live_level_label || mods.noctalia.current_level_label || ""` and `noctaliaLevel` from `mods.noctalia.live_level`, falling back to `mods.noctalia.current_level` then `0`. Retain prior valid values if `data.ok === false`, `data.status` is missing, or JSON parsing fails; set `lastError` and clear `isApplying` in those cases.
- Add `function moduleData(moduleName)` returning `root.modulesData[moduleName]` when present and `({})` otherwise. `Full.qml` uses this accessor rather than dereferencing nested optional dashboard fields repeatedly.
- Add `function setNoctaliaLevel(level)` invoking `["python3", root._powerctl, "--json", "module", "set", "noctalia", String(level)]`, matching the existing standalone manager’s command.
- Replace `stopSchedExt()` with `["python3", root._powerctl, "--detach", "--json", "sched-ext", "apply", "", "0"]`. The standalone manager disables sched-ext through `sched-ext apply` with an empty scheduler and mode zero; do not send the current unsupported module-setting command.
- Keep all existing public action names and caller behavior (`setProfile`, `adaptProfile`, thermal/TLP/display/decoration/animation methods, `applySchedExt`, and process methods). New UI callers must continue to share the singleton’s single-flight `actionProc` rather than create per-view subprocesses.
- When a lightweight dashboard response contains `processes_skipped: true`, leave `processesList`, `processErrorCount`, and `overriddenProcessCount` unchanged. Only replace those fields after a full dashboard response, then set `hasProcessSnapshot = true` even when the full list is empty. This prevents the process page from being cleared by the 8-second `--no-processes` poll and distinguishes an empty managed-process policy from data that has not arrived. When entering the process section, call `fetchDashboard(true)` to request current process state.

### 2. Add quiet, reusable selection primitives for the redesigned Full view

Create two local QML components because the existing `WidgetActionButton` only provides full-surface `primary` accent selection and cannot represent the requested restrained selected state without changing the global component API.

- Create `qml/widgets/power_manager/PowerManagerNavItem.qml` with these public properties and signal:
  ```qml
  property string icon: ""
  property string label: ""
  property bool selected: false
  property color attentionColor: StyleTokens.transparent
  property bool compact: false
  property var widgetContext: null
  signal clicked()
  ```
  Render a compact rail/tab entry using `WidgetIconGlyph` and `WidgetTextView`. The selected state uses `StyleTokens.cardFillActive` plus a 2px `StyleTokens.accent` edge indicator; unselected state is transparent and gains only hover feedback. `attentionColor` renders as a 6px status dot. Use a `MouseArea` only in this full-mode component; never use bare `Text`.
- Create `qml/widgets/power_manager/PowerManagerOptionRow.qml` with:
  ```qml
  property string title: ""
  property string subtitle: ""
  property string badge: ""
  property bool selected: false
  property bool pending: false
  property bool enabled: true
  property var widgetContext: null
  signal clicked()
  ```
  Use a `StyleTokens.module`/`StyleTokens.cardFillActive` row with title, one-line description, optional badge, a 2px selection rail, and a muted inline spinner while pending. The row remains neutral when selected; do not paint its entire surface with `StyleTokens.accent`, `buttonStyle: "primary"`, or a glow.
- Add both types to `qml/widgets/power_manager/qmldir`. Keep the widget manifest’s existing taxonomy; these helper components compose the existing `WidgetTextView` and `WidgetIconGlyph` primitives and do not introduce a new element category.

### 3. Replace the cramped tab strip with a responsive power-management workspace

Rewrite `qml/widgets/power_manager/Full.qml` as a `FocusScope`; remove the current fixed 24px five-button tab strip, the hard-coded scheduler/preset arrays, and all selection controls using `buttonStyle: "primary"`.

- Keep the standard widget properties (`widgetContext`, `slotSpan`, `isEditMode`, `baseSlotHeight`, `maxAllowedExpansion`, `isPageActive`) and add `focus: isPageActive`. Follow `todoist/Full.qml`’s focus pattern: call `forceActiveFocus()` after activation, expose `readonly property bool hasActiveTextInput: processSearch.hasActiveFocus`, and do not consume `P`, `R`, `A`, or `Tab` while the process search input owns focus.
- Maintain keyboard behavior outside text entry: `P` calls `cycleProfile()`, `R` calls `reconcile()`, `A` calls `adaptProfile()`, and `Tab` advances through exactly `overview`, `power`, `scheduler`, `environment`, and `processes`.
- Use `activeSection` with those five literals; default to `"overview"`. Replace the existing `activeTab`/`switchTab` state cleanly—do not retain aliases or duplicate tab state.
- Use a 36px top status line: profile glyph/name, current power source, a small applying spinner, and compact ghost icon actions for adapt, refresh, and launch-desktop-dashboard. On narrow layouts, hide labels before removing actions. Define `noticeText` as `lastError` first, otherwise the first string/message from `configWarnings`, otherwise the first value in `subsystemErrors`; render it below the header as one muted, wrapping notice strip. Use danger text only for `lastError`, warning text for a config warning, and do not let any notice replace the section content.
- For `width >= 460` and `slotSpan >= 2`, use a 104px vertical navigation rail at the left and a top-aligned content pane at the right. For narrower or one-slot layouts, replace it with a 28px horizontal icon-first navigation bar; all multi-column panes collapse to one column. Both variants use `PowerManagerNavItem`, preserve the active section, and show a warning/danger attention dot on the affected section.
- Set `requestedContentWidth: 0`. Full-mode width remains governed by widget slot span and the host’s fixed-width page behavior.

### 4. Use dynamic height deliberately, with scroll-safe fallback

Make each section request substantially more vertical room without assuming a hard-coded notch baseline.

- Keep `baseSlotHeight` bound to `widgetContext.baseSlotHeight` with a `140` fallback for isolated QML preview; declare `property real maxAllowedExpansion: 0` so `WidgetSlot` can bind its computed user setting.
- Define section extra-height requests exactly as follows: overview `180`, power `250`, scheduler `280`, environment `280`, and processes `330` logical pixels. Bind `requestedContentHeight` to `baseSlotHeight + Math.min(maxAllowedExpansion, requestedExtraHeight)`. This honors the host cap computed by `WidgetSlot` and avoids an absolute-height assumption when the user changes open-notch height or padding.
- Keep every section’s primary layout anchored to the top. Give the detail body a vertical `Flickable`/`WidgetListView` bounded by its allocated height so that, when the user disables dynamic resizing or caps it below the desired extra height, controls remain reachable by scrolling rather than clipping or overlapping another widget on the page.
- Do not modify `WidgetSlotGrid.qml`, `ExpandedWidgetPageStrip.qml`, or global dynamic-resize settings. The existing pipeline already consumes `requestedContentHeight`, uses the page maximum across slots, and caps it by the user-configured full-mode allowance. The new Full view must therefore tolerate being taller than neighboring widgets and must not vertically center its main content.

### 5. Build the Overview and Power sections around readable policy state

Implement the first two workspace sections from dashboard-provided arrays rather than hard-coded profile or level names.

- **Overview:** render the current profile as a quiet status card, then a responsive profile matrix made from `profiles`. Each `PowerManagerOptionRow` shows `name`, `description`, and a concise policy summary assembled from its `module_details` labels; clicking it calls `PowerManagerService.setProfile(modelData.id)`. Mark the current profile with the neutral selected surface and small accent rail only.
- Under the profile matrix, show four compact diagnostic cards: scheduler (`current_scheduler` plus mode), thermal live label, display live/current label, and process health. Clicking a diagnostic changes `activeSection` to its associated section. Process health uses `danger` only for error status, `warning` for overrides, and `success` for healthy status dots.
- **Power:** build independent ACPI Thermal and TLP-PD groups from `PowerManagerService.moduleData("thermal_profile").levels` and `moduleData("tlp_pd").levels`. Each available level is a `PowerManagerOptionRow` with its dashboard `label` and `description`; select it immediately with `setThermalLevel(value)` or `setTlpPdLevel(value)`. Use `live_level` where present, otherwise `current_level`, to choose the selected row.
- If a module is absent, unavailable, or disabled, replace its selector with a concise muted unavailable row. Never fabricate levels or issue a command for an absent module.

### 6. Make Scheduler and Environment complete rather than demo-sized

Replace hard-coded option arrays with all values supplied by the dashboard and expose every existing desktop-overlay module.

- **Scheduler:** derive scheduler choices from `moduleData("sched_ext").levels`, filtering only value `0`; derive modes from `scheduler_mode_profiles[selectedScheduler]` and fall back to `mode_options` when a scheduler-specific list is absent. Initialize the pending scheduler from a live scheduler when non-empty/non-`"unknown"`, otherwise the configured profile scheduler, otherwise the first nonzero level. Initialize the mode from the live/configured mode with `0` as fallback.
- Show the selected scheduler’s `scheduler_guidance[selectedScheduler].summary`, `best_for`, and selected mode description/flags in a compact details region. Choosing scheduler or mode changes only local pending state. A compact secondary “Apply” control calls `applySchedExt(selectedScheduler, selectedMode)`; a compact danger-styled “Disable” control calls the corrected `stopSchedExt()`. Neither action uses an accent-filled primary button.
- **Environment:** render four independent groups from live dashboard data: Display (`moduleData("display").levels` → `setDisplayLevel`), Decorations (`moduleData("decorations").levels` → `setDecorationLevel`), Animations (`animationsData.available_presets` → `setAnimationPreset`), and Noctalia (`moduleData("noctalia").levels` → `setNoctaliaLevel`). Use dashboard live/current labels and enabled/available flags to choose selection and availability; do not limit display choices to 60/165 Hz or animation choices to a five-item shortlist.
- Each group is top-aligned and internally scrollable in narrow/capped-height cases. Use `PowerManagerOptionRow` for individual choice levels and `WidgetStatusCard` for group headers. Retain clear current-state text even when the module cannot be changed.

### 7. Expand process management without losing direct actions

Replace the current bare search-and-list process tab with a filterable operational view, using the full dashboard process collection only.

- Add `property string processFilter: "attention"` and a `filteredProcesses` helper that applies the existing text search plus exactly four filters: `"all"`, `"attention"` (failed, overridden, unaligned, or `last_error`), `"running"`, and `"optional"`. Sort matching processes by health severity (failed/error, overridden/unaligned, then healthy) and then `label` so actionable failures appear first.
- Place compact neutral filter chips and summary counts above `WidgetSearchInput`; use `PowerManagerNavItem`-style subdued selection treatment rather than primary-colored filter buttons. Entering the Processes section requests a full dashboard refresh; bind `WidgetListView.loading` to `!PowerManagerService.hasProcessSnapshot` so the standard loading state remains only until the first full process snapshot arrives.
- Keep `WidgetListView` and `WidgetListRow` for the scrollable list. Each row displays status dot, process name/category, desired-versus-actual state, override/error text, and compact hover actions. Start/stop calls `runProcess(id, "start"|"stop")`; restart calls `runProcess(id, "restart")`.
- Retain bulk operations as compact secondary/ghost controls: Reconcile → `reconcileProcesses()`, Apply policy → `applyProcessPolicy()`, Start desired → `startDesiredProcesses()`, and Stop optional → `stopOptionalProcesses()`. Use `StyleTokens.danger` only on the compact stop-optional action and actual error state; no large filled red or accent call-to-action.

## Critical Files & Anchors

| Path | Anchor | Reason |
|---|---|---|
| `qml/widgets/power_manager/Full.qml` | Current `activeTab`, `requestedContentHeight`, and five view blocks | Replace the compressed hard-coded sections with the responsive workspace, all dynamic sizing, and focus behavior. |
| `qml/widgets/power_manager/PowerManagerService.qml` | `modulesData`, action methods, `dashboardProc.stdout.onStreamFinished` | Preserve every dashboard field, fix sched-ext disable, add Noctalia, and prevent lightweight polls from erasing cached processes. |
| `qml/widgets/power_manager/PowerManagerNavItem.qml` | New file | Provides the calm selected navigation treatment absent from `WidgetActionButton`. |
| `qml/widgets/power_manager/PowerManagerOptionRow.qml` | New file | Provides reusable information-rich selections without large accent-filled controls. |
| `qml/widgets/power_manager/qmldir` | Local type declarations | Register the two new local UI helpers consumed by `Full.qml`. |

## Verification

1. From the repository root, validate all changed QML files and widget metadata:
   ```bash
   qmllint qml/widgets/power_manager/*.qml
   python3 scripts/audit_widgets.py --verify power_manager
   python3 scripts/audit_widgets.py --verify-all
   ```
   Expected: no QML diagnostics; the widget and all repository widgets pass, including zero bare-`Text` and view-interaction violations.

2. Confirm that the read-only dashboard shape drives dynamic selectors before launching UI:
   ```bash
   ~/.local/bin/powerctl --json dashboard --no-processes | python3 -c '
   import json, sys
   data = json.load(sys.stdin)
   mods = data["status"]["modules"]
   assert data["profiles"]
   assert isinstance(mods, dict)
   assert data["animations"]["available_presets"]
   assert mods.get("sched_ext", {}).get("levels")
   assert mods.get("sched_ext", {}).get("mode_options")
   print("power-manager dashboard schema OK; modules:", ", ".join(sorted(mods)))
   '
   ```
   Expected: `power-manager dashboard schema OK; modules: ...`. Any unavailable module is allowed to be absent or disabled; its section must render the specified unavailable state rather than a fabricated selector.

3. Start the real shell and check changed QML paths for runtime diagnostics while excluding the known host-portal registration warning:
   ```bash
   timeout 4s quickshell -p shell.qml 2>&1 \
     | grep -E "@qml/widgets/power_manager|Error|Warning" \
     | grep -v "qt.qpa.services" || true
   ```
   Expected: no output naming `qml/widgets/power_manager` and no new QML errors/warnings.

4. Manual visual smoke with full dynamic resizing enabled in Tide Island settings: place Power Manager in a two-slot expanded page, open it, and navigate Overview → Power → Scheduler → Environment → Processes. Expected observable behavior:
   - Each section grows from the actual configured base notch height by its requested allowance without clipped header, rail, or controls; when the user cap is lower, the section body scrolls while header/navigation remain visible.
   - Selected navigation, profiles, filters, and level rows use neutral selected surfaces plus thin accents only—no wide `StyleTokens.accent` selection button.
   - Overview exposes profile and health state; Power exposes every advertised thermal/TLP level; Scheduler shows every supplied scheduler/mode and guidance; Environment exposes every supplied display/decoration/animation/Noctalia option; Processes shows full data after refresh, filters, and per-process/bulk controls.

5. In the Processes section, enter a unique process label substring into the search field, then press `P`, `R`, `A`, and `Tab`. Expected: the input receives those characters and the section does not switch or execute a power action while it owns focus. Clear/release search focus and repeat `Tab`; expected: it advances the active section. Click only the non-mutating Refresh icon and verify the process list repopulates without being erased by the following lightweight dashboard poll.

## Assumptions & Contingencies

- The full-mode dynamic-resize user setting can be disabled or capped below the requested extra height. The widget must request `min(maxAllowedExpansion, desiredExtraHeight)` and make every section body scrollable; it must not add a competing host-level sizing mechanism.
- `powerctl` may omit, disable, or mark modules unavailable on another machine. Render each group only from its returned `levels`/availability data; show a neutral unavailable state and skip its action callback when data is absent.
- The dashboard supplies scheduler labels as the scheduler command names accepted by `powerctl sched-ext apply`, as the current standalone manager already does. If a returned scheduler level has no usable nonzero label, disable Apply and show the module’s live summary rather than inventing a scheduler.
- Minimum and Circle remain intact. This redesign touches only the expanded view, its data completeness, and local helper types; it does not alter widget registration, closed-pill width behavior, or the global dynamic-resize pipeline.
