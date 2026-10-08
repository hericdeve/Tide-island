pragma Singleton
import QtQuick
import Quickshell

// Frame-timing probe for animation work (animation plan, Phase 0 baseline).
//
// Enable with TIDE_ISLAND_PERF_HUD=1. When disabled, every entry point is an
// early return and the frame driver never runs, so the probe costs nothing in
// normal use.
//
// Two kinds of data are collected on the GUI-thread animation clock (the same
// vsync-locked clock CapsuleMorphSpring runs on):
//   * rolling stats (fps, average/worst frame, janks), published every
//     `statsInterval` seconds so the HUD does not re-layout text every frame;
//   * named spans (begin/end) around transitions such as capsule morphs and
//     page slides. Each finished span is logged as one `[perf]` line and kept
//     in `recentReports`, giving a before/after baseline per phase.
//
// The first frame of a span includes any synchronous work done by the event
// that started it (e.g. a Loader building a panel), which is exactly the
// hitch this probe is meant to expose.
QtObject {
    id: root

    readonly property bool enabled: {
        const value = Quickshell.env("TIDE_ISLAND_PERF_HUD");
        if (value === null || value === undefined)
            return false;
        const normalized = String(value).trim().toLowerCase();
        return normalized !== "" && normalized !== "0" && normalized !== "false" && normalized !== "off";
    }

    // Frames longer than jankFactor × the estimated vsync interval are janks.
    readonly property real jankFactor: 1.5
    // Seconds between publications of the rolling stats below.
    readonly property real statsInterval: 0.5
    // Deltas above this (ms) are treated as the clock being paused (hidden
    // window, suspend) rather than as frames, and are ignored.
    readonly property real pauseThresholdMs: 1000
    readonly property int maxReports: 5

    // Published rolling stats (updated every statsInterval).
    property real fps: 0
    property real avgMs: 0
    property real worstMs: 0
    property real vsyncMs: 1000 / 60
    property int jankTotal: 0
    property int droppedTotal: 0

    // Newest-first finished span summaries, for the HUD.
    property var recentReports: []

    // Internal accumulators. Mutated in place so per-frame updates do not
    // emit change signals.
    property var _spans: ({})
    property int _activeSpanCount: 0
    property var _acc: ({
            elapsed: 0,
            frames: 0,
            sum: 0,
            worst: 0,
            janks: 0,
            dropped: 0,
            history: [],
            historyPos: 0
        })
    readonly property int _historySize: 240

    function begin(id, label) {
        if (!enabled)
            return;
        const existing = _spans[id];
        if (existing) {
            annotate(id, label);
            return;
        }
        _spans[id] = {
            label: label || id,
            startedAt: Date.now(),
            frames: 0,
            sum: 0,
            max: 0,
            first: -1,
            janks: 0,
            dropped: 0,
            samples: []
        };
        _activeSpanCount++;
    }

    // Appends a label segment to a running span (e.g. a morph retargeted
    // mid-flight). No-op when the span is not running.
    function annotate(id, label) {
        if (!enabled || !label)
            return;
        const span = _spans[id];
        if (!span)
            return;
        if (span.label === id || span.label === "resize")
            span.label = label;
        else if (!span.label.endsWith(label))
            span.label = span.label + " | " + label;
    }

    function isActive(id) {
        return enabled && !!_spans[id];
    }

    function end(id, note) {
        if (!enabled)
            return;
        const span = _spans[id];
        if (!span)
            return;
        delete _spans[id];
        _activeSpanCount = Math.max(0, _activeSpanCount - 1);

        const wallMs = Date.now() - span.startedAt;
        const avg = span.frames > 0 ? span.sum / span.frames : 0;
        const sorted = span.samples.slice().sort((a, b) => a - b);
        const p95 = sorted.length > 0
            ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.95))]
            : 0;

        const report = {
            id: id,
            label: span.label,
            note: note || "",
            wallMs: wallMs,
            frames: span.frames,
            firstMs: Math.max(0, span.first),
            avgMs: avg,
            p95Ms: p95,
            maxMs: span.max,
            janks: span.janks,
            dropped: span.dropped
        };

        const reports = recentReports.slice();
        reports.unshift(report);
        if (reports.length > maxReports)
            reports.length = maxReports;
        recentReports = reports;

        console.info("[perf] " + formatReport(report)
            + " | vsync≈" + vsyncMs.toFixed(2) + "ms");
    }

    function formatReport(r) {
        return r.label
            + (r.note ? " (" + r.note + ")" : "")
            + ": " + Math.round(r.wallMs) + "ms, " + r.frames + "f"
            + ", first " + r.firstMs.toFixed(1)
            + ", avg " + r.avgMs.toFixed(1)
            + ", p95 " + r.p95Ms.toFixed(1)
            + ", max " + r.maxMs.toFixed(1)
            + ", janks " + r.janks
            + ", dropped " + r.dropped;
    }

    function resetCounters() {
        jankTotal = 0;
        droppedTotal = 0;
        recentReports = [];
    }

    function _estimateVsync(history) {
        if (history.length < 30)
            return vsyncMs;
        const sorted = history.slice().sort((a, b) => a - b);
        // The 10th percentile tracks the display interval while ignoring the
        // occasional early tick and every late (janky) frame.
        const p10 = sorted[Math.floor(sorted.length * 0.1)];
        return Math.max(3, Math.min(50, p10));
    }

    function _frame(frameTimeSeconds) {
        const ms = frameTimeSeconds * 1000;
        if (!(ms > 0) || ms > pauseThresholdMs)
            return;

        const acc = _acc;
        const jankLimit = vsyncMs * jankFactor;
        const isJank = ms > jankLimit;
        const dropped = isJank ? Math.max(0, Math.round(ms / vsyncMs) - 1) : 0;

        acc.elapsed += ms;
        acc.frames++;
        acc.sum += ms;
        if (ms > acc.worst)
            acc.worst = ms;
        if (isJank) {
            acc.janks++;
            acc.dropped += dropped;
        }
        if (acc.history.length < _historySize) {
            acc.history.push(ms);
        } else {
            acc.history[acc.historyPos] = ms;
            acc.historyPos = (acc.historyPos + 1) % _historySize;
        }

        if (_activeSpanCount > 0) {
            for (const key in _spans) {
                const span = _spans[key];
                span.frames++;
                span.sum += ms;
                if (span.first < 0)
                    span.first = ms;
                if (ms > span.max)
                    span.max = ms;
                if (isJank) {
                    span.janks++;
                    span.dropped += dropped;
                }
                if (span.samples.length < 2000)
                    span.samples.push(ms);
            }
        }

        if (acc.elapsed >= statsInterval * 1000) {
            fps = acc.frames * 1000 / acc.elapsed;
            avgMs = acc.sum / acc.frames;
            worstMs = acc.worst;
            jankTotal += acc.janks;
            droppedTotal += acc.dropped;
            vsyncMs = _estimateVsync(acc.history);
            acc.elapsed = 0;
            acc.frames = 0;
            acc.sum = 0;
            acc.worst = 0;
            acc.janks = 0;
            acc.dropped = 0;
        }
    }

    // Runs once per presented frame while enabled. Note this keeps the scene
    // graph rendering continuously, which is acceptable for a debug HUD.
    property FrameAnimation driver: FrameAnimation {
        running: root.enabled
        onTriggered: root._frame(frameTime)
    }

    Component.onCompleted: {
        if (enabled)
            console.info("[perf] frame probe enabled (TIDE_ISLAND_PERF_HUD). Run with QSG_INFO=1 to confirm the threaded render loop.");
    }
}
