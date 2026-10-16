import QtQuick

// Vsync-driven analytic spring for the capsule geometry. Width, height and
// radius share one clock and one set of spring parameters per transition, so
// the shape scales coherently instead of each axis easing on its own timeline.
// Retargeting mid-flight rebases from the current position *and* velocity, so
// interrupted expand/collapse gestures keep their momentum.
QtObject {
    id: root

    property real targetWidth: 0
    property real targetHeight: 0
    property real targetRadius: 0

    // When set, the axis follows its target 1:1 (interactive drags).
    property bool snapWidth: false
    property bool snapHeight: false

    // Spring parameters. response = undamped period in seconds.
    property real responseScale: 1.0
    property real expandResponse: 0.42
    property real expandDampingRatio: 0.82
    property real collapseResponse: 0.34
    property real collapseDampingRatio: 1.0
    property real overshootLimit: 12
    property bool allowOvershoot: true

    property real positionEpsilon: 0.4
    property real velocityEpsilon: 6.0

    readonly property real width: _cur0
    readonly property real height: _cur1
    readonly property real radius: _cur2
    // Assigned imperatively (not bound to driver.running) so handlers reacting
    // to a settle may retarget the spring without creating a binding loop.
    property bool running: false
    // Fraction of the way from the last markOrigin() geometry to the current
    // target along the dominant axis, clamped to [0, 1]. Content reveals are
    // driven from this so they stay locked to the border on every frame.
    property real transitionProgress: 1
    // Seconds (scaled by responseScale) used for transitionProgress when a
    // tracked transition has no geometric travel.
    property real minimumTransitionTime: 0.22

    property real originWidth: 0
    property real originHeight: 0
    property real _progressClock: 0
    property int _progressAxis: -1
    property bool _ready: false
    property bool _dirty: false
    property real _cur0: 0
    property real _cur1: 0
    property real _cur2: 0
    property real _vel0: 0
    property real _vel1: 0
    property real _vel2: 0
    property real _x0_0: 0
    property real _x0_1: 0
    property real _x0_2: 0
    property real _v0_0: 0
    property real _v0_1: 0
    property real _v0_2: 0
    property real _target0: 0
    property real _target1: 0
    property real _target2: 0
    property real _t: 0
    property real _omega: 1
    property real _zeta: 1
    property real _evalPos: 0
    property real _evalVel: 0

    function snapToTargets() {
        _dirty = false;
        _target0 = targetWidth;
        _target1 = targetHeight;
        _target2 = targetRadius;
        _vel0 = 0; _vel1 = 0; _vel2 = 0;
        _cur0 = _target0; _cur1 = _target1; _cur2 = _target2;
        originWidth = _cur0;
        originHeight = _cur1;
        transitionProgress = 1;
        _stop();
    }

    // Starts a new tracked transition from the current on-screen geometry.
    // Always ticks at least once so same-size transitions still settle.
    function markOrigin() {
        originWidth = _cur0;
        originHeight = _cur1;
        _progressClock = 0;
        _progressAxis = -1;
        transitionProgress = 0;
        if (!driver.running)
            _dirty = true;
        _start();
    }

    function _updateProgress(dt) {
        _progressClock += dt;
        const dw = _target0 - originWidth;
        const dh = _target1 - originHeight;
        if (_progressAxis < 0 && (Math.abs(dw) >= 1.0 || Math.abs(dh) >= 1.0)) {
            _progressAxis = Math.abs(dw) >= Math.abs(dh) ? 0 : 1;
        }
        const axis = _progressAxis >= 0 ? _progressAxis : (Math.abs(dw) >= Math.abs(dh) ? 0 : 1);
        const total = axis === 0 ? dw : dh;
        let p;
        if (Math.abs(total) < 1.0) {
            // No geometric travel (e.g. swapping equally sized panels): fall back
            // to a short clock so content still cross-fades instead of popping.
            p = _progressClock / Math.max(0.01, minimumTransitionTime * Math.max(0.1, responseScale));
        } else {
            const curVal = axis === 0 ? _cur0 : _cur1;
            const origVal = axis === 0 ? originWidth : originHeight;
            p = (curVal - origVal) / total;
        }
        transitionProgress = Math.max(transitionProgress, Math.max(0, Math.min(1, p)));
    }

    function _start() {
        if (!driver.running)
            driver.start();
        if (!running)
            running = true;
    }

    function _stop() {
        driver.stop();
        if (running)
            running = false;
    }

    function _overshootFraction(zeta) {
        if (zeta >= 1.0 - 1e-7)
            return 0.0;
        return Math.exp(-Math.PI * zeta / Math.sqrt(1.0 - zeta * zeta));
    }

    function _clampedZeta(travel, baseZeta) {
        if (travel <= 1e-5 || overshootLimit <= 1e-5 || baseZeta >= 1.0 - 1e-7)
            return baseZeta;
        if (travel * _overshootFraction(baseZeta) <= overshootLimit)
            return baseZeta;
        const share = Math.log(Math.max(overshootLimit, 0.001) / travel);
        const zeta = -share / Math.sqrt(Math.PI * Math.PI + share * share);
        return Math.max(baseZeta, Math.min(0.999, zeta));
    }

    function _setTarget(axis, value, snap) {
        if (axis === 0) _target0 = value;
        else if (axis === 1) _target1 = value;
        else _target2 = value;

        if (!_ready || snap) {
            if (axis === 0) { _cur0 = value; _vel0 = 0; if (driver.running) { _x0_0 = value; _v0_0 = 0; } }
            else if (axis === 1) { _cur1 = value; _vel1 = 0; if (driver.running) { _x0_1 = value; _v0_1 = 0; } }
            else { _cur2 = value; _vel2 = 0; if (driver.running) { _x0_2 = value; _v0_2 = 0; } }
            return;
        }

        _dirty = true;
        _start();
    }

    function _rebase() {
        _dirty = false;
        _x0_0 = _cur0; _x0_1 = _cur1; _x0_2 = _cur2;
        _v0_0 = _vel0; _v0_1 = _vel1; _v0_2 = _vel2;
        _t = 0;

        const hasTrackedOrigin = transitionProgress < 1 && (originWidth > 0 || originHeight > 0);
        const refW = hasTrackedOrigin ? originWidth : _cur0;
        const refH = hasTrackedOrigin ? originHeight : _cur1;
        const growing = (_target0 * _target1 > refW * refH + 1.0)
            || (_target0 > refW + positionEpsilon && _target1 >= refH - positionEpsilon)
            || (_target1 > refH + positionEpsilon && _target0 >= refW - positionEpsilon);
        const scale = Math.max(0.1, responseScale);
        let response;
        let zeta;
        if (growing) {
            response = expandResponse * scale;
            zeta = expandDampingRatio;
            if (allowOvershoot) {
                const travel = Math.max(Math.abs(_target0 - refW), Math.abs(_target1 - refH));
                zeta = _clampedZeta(travel, zeta);
            } else {
                zeta = Math.max(zeta, 1.0);
            }
        } else {
            response = collapseResponse * scale;
            zeta = collapseDampingRatio;
        }
        _omega = 2.0 * Math.PI / Math.max(0.01, response);
        _zeta = Math.max(0.0, zeta);
    }

    function _evaluate(x0, v0, target, t) {
        const w = _omega;
        const z = _zeta;
        const y0 = x0 - target;
        if (z < 1.0 - 1e-4) {
            const wd = w * Math.sqrt(1.0 - z * z);
            const decay = Math.exp(-z * w * t);
            const b = (v0 + z * w * y0) / wd;
            const c = Math.cos(wd * t);
            const s = Math.sin(wd * t);
            const y = decay * (y0 * c + b * s);
            _evalPos = target + y;
            _evalVel = -z * w * y + decay * wd * (b * c - y0 * s);
            return;
        }
        if (z <= 1.0 + 1e-4) {
            const decay = Math.exp(-w * t);
            const b = v0 + w * y0;
            _evalPos = target + decay * (y0 + b * t);
            _evalVel = decay * (b - w * (y0 + b * t));
            return;
        }
        const wd = w * Math.sqrt(z * z - 1.0);
        const l1 = -z * w + wd;
        const l2 = -z * w - wd;
        const c1 = (v0 - l2 * y0) / (l1 - l2);
        const c2 = y0 - c1;
        const e1 = Math.exp(l1 * t);
        const e2 = Math.exp(l2 * t);
        _evalPos = target + c1 * e1 + c2 * e2;
        _evalVel = c1 * l1 * e1 + c2 * l2 * e2;
    }

    function _tick(frameTime) {
        if (_dirty)
            _rebase();

        const dt = (frameTime > 0 && frameTime < 0.1) ? frameTime : 1.0 / 120.0;
        _t += dt;

        _evaluate(_x0_0, _v0_0, _target0, _t);
        const c0 = _evalPos; const v0 = _evalVel;
        _evaluate(_x0_1, _v0_1, _target1, _t);
        const c1 = _evalPos; const v1 = _evalVel;
        _evaluate(_x0_2, _v0_2, _target2, _t);
        const c2 = _evalPos; const v2 = _evalVel;

        const settled = Math.abs(c0 - _target0) <= positionEpsilon && Math.abs(v0) <= velocityEpsilon
            && Math.abs(c1 - _target1) <= positionEpsilon && Math.abs(v1) <= velocityEpsilon
            && Math.abs(c2 - _target2) <= positionEpsilon && Math.abs(v2) <= velocityEpsilon;

        if (settled) {
            _vel0 = 0; _vel1 = 0; _vel2 = 0;
            _cur0 = _target0; _cur1 = _target1; _cur2 = _target2;
            if (transitionProgress < 1) {
                _updateProgress(dt);
                if (transitionProgress < 1)
                    return;
            }
            transitionProgress = 1;
            _stop();
            return;
        }
        _vel0 = v0; _vel1 = v1; _vel2 = v2;
        _cur0 = c0; _cur1 = c1; _cur2 = c2;
        _updateProgress(dt);
    }

    onTargetWidthChanged: _setTarget(0, targetWidth, snapWidth)
    onTargetHeightChanged: _setTarget(1, targetHeight, snapHeight)
    onTargetRadiusChanged: _setTarget(2, targetRadius, false)

    property FrameAnimation driver: FrameAnimation {
        running: false
        onTriggered: root._tick(frameTime)
    }

    Component.onCompleted: {
        snapToTargets();
        _ready = true;
    }
}
