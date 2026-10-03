#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>
#include <QtQml/qqml.h>
#include <cmath>

class SpringSolver : public QObject {
    Q_OBJECT
    QML_NAMED_ELEMENT(SpringSolver)

    Q_PROPERTY(qreal response READ response WRITE setResponse NOTIFY responseChanged FINAL)
    Q_PROPERTY(qreal dampingRatio READ dampingRatio WRITE setDampingRatio NOTIFY dampingRatioChanged FINAL)
    Q_PROPERTY(qreal targetValue READ targetValue WRITE setTargetValue NOTIFY targetValueChanged FINAL)
    Q_PROPERTY(qreal currentValue READ currentValue WRITE setCurrentValue NOTIFY currentValueChanged FINAL)
    Q_PROPERTY(qreal velocity READ velocity WRITE setVelocity NOTIFY velocityChanged FINAL)
    Q_PROPERTY(qreal epsilon READ epsilon WRITE setEpsilon NOTIFY epsilonChanged FINAL)
    Q_PROPERTY(bool running READ isRunning NOTIFY runningChanged FINAL)
    Q_PROPERTY(bool settled READ isSettled NOTIFY settledChanged FINAL)
    Q_PROPERTY(qreal maxOvershoot READ maxOvershoot WRITE setMaxOvershoot NOTIFY maxOvershootChanged FINAL)
    Q_PROPERTY(bool asymmetricDamping READ asymmetricDamping WRITE setAsymmetricDamping NOTIFY asymmetricDampingChanged FINAL)
    Q_PROPERTY(qreal contractionDamping READ contractionDamping WRITE setContractionDamping NOTIFY contractionDampingChanged FINAL)

public:
    explicit SpringSolver(QObject *parent = nullptr);
    ~SpringSolver() override = default;

    qreal response() const { return m_response; }
    void setResponse(qreal response);

    qreal dampingRatio() const { return m_dampingRatio; }
    void setDampingRatio(qreal dampingRatio);

    qreal targetValue() const { return m_targetValue; }
    void setTargetValue(qreal target);

    qreal currentValue() const { return m_currentValue; }
    void setCurrentValue(qreal val);

    qreal velocity() const { return m_velocity; }
    void setVelocity(qreal vel);

    qreal epsilon() const { return m_epsilon; }
    void setEpsilon(qreal eps);

    qreal maxOvershoot() const { return m_maxOvershoot; }
    void setMaxOvershoot(qreal maxOvershoot);

    bool asymmetricDamping() const { return m_asymmetricDamping; }
    void setAsymmetricDamping(bool enabled);

    qreal contractionDamping() const { return m_contractionDamping; }
    void setContractionDamping(qreal damping);

    bool isRunning() const { return m_running; }
    bool isSettled() const { return m_settled; }

    Q_INVOKABLE void reset(qreal value, qreal velocity = 0.0);
    Q_INVOKABLE void snapToTarget();
    Q_INVOKABLE void step(qreal dt);
    Q_INVOKABLE void animate(qreal from, qreal to, qreal initialVelocity = 0.0);
    Q_INVOKABLE void animateTo(qreal target, qreal initialVelocity = 0.0);
    Q_INVOKABLE void stop(bool markSettled = false);

    // Static analytical solver utilities
    static qreal evaluateDisplacement(qreal t, qreal x0, qreal xtarget, qreal v0, qreal response, qreal dampingRatio);
    static qreal evaluateVelocity(qreal t, qreal x0, qreal xtarget, qreal v0, qreal response, qreal dampingRatio);

    // Analytical overshoot calculation and dynamic bounce bounding
    Q_INVOKABLE static qreal overshoot(qreal dampingRatio);
    Q_INVOKABLE static qreal clampedDampingRatio(qreal travel, qreal maxOvershoot, qreal baseDampingRatio);

signals:
    void responseChanged();
    void dampingRatioChanged();
    void targetValueChanged();
    void currentValueChanged();
    void velocityChanged();
    void epsilonChanged();
    void runningChanged();
    void settledChanged();
    void settled();
    void maxOvershootChanged();
    void asymmetricDampingChanged();
    void contractionDampingChanged();

private slots:
    void onAnimationTick();

private:
    void startAnimation();
    void stopAnimation(bool markSettled = true);
    qreal effectiveDampingRatio() const;

    qreal m_response{0.35};       // T0 in seconds (Apple default ~0.35s)
    qreal m_dampingRatio{0.78};   // zeta (Apple Bouncy ~0.78)
    qreal m_targetValue{0.0};
    qreal m_currentValue{0.0};
    qreal m_velocity{0.0};
    qreal m_epsilon{0.001};
    qreal m_maxOvershoot{0.0};    // 0 = unconstrained; > 0 = clamp overshoot in px
    bool m_asymmetricDamping{false};
    qreal m_contractionDamping{0.98}; // Critically damped default on contraction
    bool m_running{false};
    bool m_settled{true};

    // State for analytical ODE integration across continuous time
    qreal m_startX{0.0};
    qreal m_startVelocity{0.0};
    qreal m_activeDampingRatio{0.78};
    QElapsedTimer m_elapsedTimer;
    QTimer m_tickTimer;
};
