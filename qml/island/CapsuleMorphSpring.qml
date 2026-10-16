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

    readonly property real width: _cur[0]
    readonly property real height: _cur[1]
    readonly property real radius: _cur[2]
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

    property var _origin: [0, 0]
    property real _progressClock: 0
    property int _progressAxis: -1
    property bool _ready: false
    property bool _dirty: false
    property var _cur: [0, 0, 0]
    property var _vel: [0, 0, 0]
    property var _x0: [0, 0, 0]
    property var _v0: [0, 0, 0]
    property var _target: [0, 0, 0]
    property real _t: 0
    property real _omega: 1
    property real _zeta: 1

    function snapToTargets() {
        _dirty = false;
        _target = [targetWidth, targetHeight, targetRadius];
        _vel = [0, 0, 0];
        _cur = _target.slice();
        transitionProgress = 1;
        _stop();
    }

    // Starts a new tracked transition from the current on-screen geometry.
    // Always ticks at least once so same-size transitions still settle.
    function markOrigin() {
        _origin = [_cur[0], _cur[1]];
        _progressClock = 0;
        _progressAxis = -1;
        transitionProgress = 0;
        if (!driver.running)
            _dirty = true;
        _start();
    }

    function _updateProgress(dt) {
        _progressClock += dt;
        const dw = _target[0] - _origin[0];
        const dh = _target[1] - _origin[1];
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
            p = (_cur[axis] - _origin[axis]) / total;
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
        const next = _target.slice();
        next[axis] = value;
        _target = next;

        if (!_ready || snap) {
            const cur = _cur.slice();
            const vel = _vel.slice();
            cur[axis] = value;
            vel[axis] = 0;
            _cur = cur;
            _vel = vel;
            if (driver.running) {
                const x0 = _x0.slice();
                const v0 = _v0.slice();
                x0[axis] = value;
                v0[axis] = 0;
                _x0 = x0;
                _v0 = v0;
            }
            return;
        }

        _dirty = true;
        _start();
    }

    function _rebase() {
        _dirty = false;
        _x0 = _cur.slice();
        _v0 = _vel.slice();
        _t = 0;

        const hasTrackedOrigin = transitionProgress < 1 && (_origin[0] > 0 || _origin[1] > 0);
        const refW = hasTrackedOrigin ? _origin[0] : _cur[0];
        const refH = hasTrackedOrigin ? _origin[1] : _cur[1];
        const growing = (_target[0] * _target[1] > refW * refH + 1.0)
            || (_target[0] > refW + positionEpsilon && _target[1] >= refH - positionEpsilon)
            || (_target[1] > refH + positionEpsilon && _target[0] >= refW - positionEpsilon);
        const scale = Math.max(0.1, responseScale);
        let response;
        let zeta;
        if (growing) {
            response = expandResponse * scale;
            zeta = expandDampingRatio;
            if (allowOvershoot) {
                const travel = Math.max(Math.abs(_target[0] - refW), Math.abs(_target[1] - refH));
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
            return [target + y, -z * w * y + decay * wd * (b * c - y0 * s)];
        }
        if (z <= 1.0 + 1e-4) {
            const decay = Math.exp(-w * t);
            const b = v0 + w * y0;
            return [target + decay * (y0 + b * t), decay * (b - w * (y0 + b * t))];
        }
        const wd = w * Math.sqrt(z * z - 1.0);
        const l1 = -z * w + wd;
        const l2 = -z * w - wd;
        const c1 = (v0 - l2 * y0) / (l1 - l2);
        const c2 = y0 - c1;
        const e1 = Math.exp(l1 * t);
        const e2 = Math.exp(l2 * t);
        return [target + c1 * e1 + c2 * e2, c1 * l1 * e1 + c2 * l2 * e2];
    }

    function _tick(frameTime) {
        if (_dirty)
            _rebase();

        const dt = (frameTime > 0 && frameTime < 0.1) ? frameTime : 1.0 / 120.0;
        _t += dt;

        const cur = [0, 0, 0];
        const vel = [0, 0, 0];
        let settled = true;
        for (let axis = 0; axis < 3; axis++) {
            const r = _evaluate(_x0[axis], _v0[axis], _target[axis], _t);
            cur[axis] = r[0];
            vel[axis] = r[1];
            if (Math.abs(r[0] - _target[axis]) > positionEpsilon || Math.abs(r[1]) > velocityEpsilon)
                settled = false;
        }

        if (settled) {
            _vel = [0, 0, 0];
            _cur = _target.slice();
            if (transitionProgress < 1) {
                _updateProgress(dt);
                if (transitionProgress < 1)
                    return;
            }
            transitionProgress = 1;
            _stop();
            return;
        }
        _vel = vel;
        _cur = cur;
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
