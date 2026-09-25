#include "SpringPhysicsEngine.h"
#include <algorithm>

namespace {
constexpr qreal TwoPi = 6.28318530717958647692;
}

SpringSolver::SpringSolver(QObject *parent)
    : QObject(parent)
{
    m_tickTimer.setSingleShot(false);
    m_tickTimer.setInterval(8); // ~120 Hz update rate for high-refresh desktop displays
    connect(&m_tickTimer, &QTimer::timeout, this, &SpringSolver::onAnimationTick);
}

void SpringSolver::setResponse(qreal response)
{
    const qreal clamped = std::max(qreal(0.01), response);
    if (!qFuzzyCompare(m_response, clamped)) {
        m_response = clamped;
        emit responseChanged();
    }
}

void SpringSolver::setDampingRatio(qreal dampingRatio)
{
    const qreal clamped = std::max(qreal(0.0), dampingRatio);
    if (!qFuzzyCompare(m_dampingRatio, clamped)) {
        m_dampingRatio = clamped;
        emit dampingRatioChanged();
    }
}

void SpringSolver::setTargetValue(qreal target)
{
    if (qFuzzyCompare(m_targetValue, target)) {
        return;
    }

    if (m_running && m_elapsedTimer.isValid()) {
        const qreal t = m_elapsedTimer.nsecsElapsed() / 1e9;
        m_currentValue = evaluateDisplacement(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);
        m_velocity = evaluateVelocity(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);
        emit currentValueChanged();
        emit velocityChanged();
    }

    m_targetValue = target;
    emit targetValueChanged();

    if (std::abs(m_targetValue - m_currentValue) <= m_epsilon && std::abs(m_velocity) <= m_epsilon) {
        snapToTarget();
        return;
    }

    startAnimation();
}

void SpringSolver::setCurrentValue(qreal val)
{
    if (!qFuzzyCompare(m_currentValue, val)) {
        m_currentValue = val;
        emit currentValueChanged();
    }
}

void SpringSolver::setVelocity(qreal vel)
{
    if (!qFuzzyCompare(m_velocity, vel)) {
        m_velocity = vel;
        emit velocityChanged();
    }
}

void SpringSolver::setEpsilon(qreal eps)
{
    const qreal clamped = std::max(qreal(1e-6), eps);
    if (!qFuzzyCompare(m_epsilon, clamped)) {
        m_epsilon = clamped;
        emit epsilonChanged();
    }
}

void SpringSolver::reset(qreal value, qreal velocity)
{
    stopAnimation(true);
    m_currentValue = value;
    m_targetValue = value;
    m_velocity = velocity;
    m_startX = value;
    m_startVelocity = velocity;
    emit currentValueChanged();
    emit targetValueChanged();
    emit velocityChanged();
}

void SpringSolver::snapToTarget()
{
    stopAnimation(true);
    m_currentValue = m_targetValue;
    m_velocity = 0.0;
    emit currentValueChanged();
    emit velocityChanged();
}

void SpringSolver::startAnimation()
{
    m_startX = m_currentValue;
    m_startVelocity = m_velocity;
    m_elapsedTimer.start();

    if (!m_running) {
        m_running = true;
        emit runningChanged();
    }

    if (m_settled) {
        m_settled = false;
        emit settledChanged();
    }

    if (!m_tickTimer.isActive()) {
        m_tickTimer.start();
    }
}

void SpringSolver::stopAnimation(bool markSettled)
{
    m_tickTimer.stop();

    if (m_running) {
        m_running = false;
        emit runningChanged();
    }

    if (markSettled && !m_settled) {
        m_settled = true;
        emit settledChanged();
        emit settled();
    }
}

void SpringSolver::onAnimationTick()
{
    if (!m_running || !m_elapsedTimer.isValid()) {
        return;
    }

    const qreal t = m_elapsedTimer.nsecsElapsed() / 1e9;
    const qreal x = evaluateDisplacement(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);
    const qreal v = evaluateVelocity(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);

    m_currentValue = x;
    m_velocity = v;
    emit currentValueChanged();
    emit velocityChanged();

    // Settle criteria: within epsilon of target, low velocity, and at least some time elapsed
    if (std::abs(m_targetValue - m_currentValue) <= m_epsilon &&
        std::abs(m_velocity) <= m_epsilon &&
        t > (m_response * 0.4))
    {
        snapToTarget();
    }
}

void SpringSolver::step(qreal dt)
{
    if (!m_running) {
        startAnimation();
    }

    const qreal t = dt;
    const qreal x = evaluateDisplacement(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);
    const qreal v = evaluateVelocity(t, m_startX, m_targetValue, m_startVelocity, m_response, m_dampingRatio);

    m_currentValue = x;
    m_velocity = v;
    m_startX = x;
    m_startVelocity = v;
    if (m_elapsedTimer.isValid()) {
        m_elapsedTimer.restart();
    }

    emit currentValueChanged();
    emit velocityChanged();

    if (std::abs(m_targetValue - m_currentValue) <= m_epsilon && std::abs(m_velocity) <= m_epsilon) {
        snapToTarget();
    }
}

qreal SpringSolver::evaluateDisplacement(qreal t, qreal x0, qreal xtarget, qreal v0, qreal response, qreal dampingRatio)
{
    if (t <= 0.0) {
        return x0;
    }

    const qreal T0 = std::max(qreal(0.001), response);
    const qreal zeta = std::max(qreal(0.0), dampingRatio);
    const qreal omegaN = TwoPi / T0;
    const qreal y0 = x0 - xtarget;

    if (zeta < 1.0 - 1e-7) {
        // Underdamped (standard Apple spring)
        const qreal omegaD = omegaN * std::sqrt(1.0 - zeta * zeta);
        const qreal decay = std::exp(-zeta * omegaN * t);
        const qreal A = y0;
        const qreal B = (v0 + zeta * omegaN * y0) / omegaD;
        const qreal y = decay * (A * std::cos(omegaD * t) + B * std::sin(omegaD * t));
        return xtarget + y;
    } else if (std::abs(zeta - 1.0) <= 1e-7) {
        // Critically damped
        const qreal decay = std::exp(-omegaN * t);
        const qreal A = y0;
        const qreal B = v0 + omegaN * y0;
        const qreal y = decay * (A + B * t);
        return xtarget + y;
    } else {
        // Overdamped
        const qreal omegaD = omegaN * std::sqrt(zeta * zeta - 1.0);
        const qreal lambda1 = -zeta * omegaN + omegaD;
        const qreal lambda2 = -zeta * omegaN - omegaD;
        const qreal c1 = (v0 - lambda2 * y0) / (lambda1 - lambda2);
        const qreal c2 = y0 - c1;
        const qreal y = c1 * std::exp(lambda1 * t) + c2 * std::exp(lambda2 * t);
        return xtarget + y;
    }
}

qreal SpringSolver::evaluateVelocity(qreal t, qreal x0, qreal xtarget, qreal v0, qreal response, qreal dampingRatio)
{
    if (t <= 0.0) {
        return v0;
    }

    const qreal T0 = std::max(qreal(0.001), response);
    const qreal zeta = std::max(qreal(0.0), dampingRatio);
    const qreal omegaN = TwoPi / T0;
    const qreal y0 = x0 - xtarget;

    if (zeta < 1.0 - 1e-7) {
        const qreal omegaD = omegaN * std::sqrt(1.0 - zeta * zeta);
        const qreal decay = std::exp(-zeta * omegaN * t);
        const qreal A = y0;
        const qreal B = (v0 + zeta * omegaN * y0) / omegaD;
        const qreal y = decay * (A * std::cos(omegaD * t) + B * std::sin(omegaD * t));
        const qreal yPrime = -zeta * omegaN * y + decay * (-A * omegaD * std::sin(omegaD * t) + B * omegaD * std::cos(omegaD * t));
        return yPrime;
    } else if (std::abs(zeta - 1.0) <= 1e-7) {
        const qreal decay = std::exp(-omegaN * t);
        const qreal A = y0;
        const qreal B = v0 + omegaN * y0;
        return decay * (B - omegaN * (A + B * t));
    } else {
        const qreal omegaD = omegaN * std::sqrt(zeta * zeta - 1.0);
        const qreal lambda1 = -zeta * omegaN + omegaD;
        const qreal lambda2 = -zeta * omegaN - omegaD;
        const qreal c1 = (v0 - lambda2 * y0) / (lambda1 - lambda2);
        const qreal c2 = y0 - c1;
        return c1 * lambda1 * std::exp(lambda1 * t) + c2 * lambda2 * std::exp(lambda2 * t);
    }
}
