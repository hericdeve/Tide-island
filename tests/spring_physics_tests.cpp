#include "SpringPhysicsEngine.h"
#include <QSignalSpy>
#include <QTest>
#include <cmath>

class SpringPhysicsTests final : public QObject {
    Q_OBJECT

private slots:
    void defaultProperties();
    void analyticalConvergence();
    void overshootPercentage();
    void velocityContinuityOnInterruption();
    void negativeInitialVelocityHandling();
    void criticallyDampedAndOverdamped();
    void timerDrivenExecutionAndSettling();
    void animateMethodWithVelocityAndPromptSettling();
    void stopInterruptsWithoutSettledSignal();
    void organicBouncySettling();
    void analyticalOvershootAndBounding();
    void asymmetricDampingContraction();
};

void SpringPhysicsTests::defaultProperties()
{
    SpringSolver solver;
    QCOMPARE(solver.response(), 0.35);
    QCOMPARE(solver.dampingRatio(), 0.78);
    QCOMPARE(solver.currentValue(), 0.0);
    QCOMPARE(solver.targetValue(), 0.0);
    QCOMPARE(solver.velocity(), 0.0);
    QCOMPARE(solver.epsilon(), 0.001);
    QVERIFY(!solver.isRunning());
    QVERIFY(solver.isSettled());
}

void SpringPhysicsTests::analyticalConvergence()
{
    const qreal x0 = 0.0;
    const qreal xtarget = 200.0;
    const qreal v0 = 0.0;
    const qreal response = 0.35;
    const qreal dampingRatio = 0.78;

    // At t=0, displacement is exactly x0
    QCOMPARE(SpringSolver::evaluateDisplacement(0.0, x0, xtarget, v0, response, dampingRatio), x0);
    QCOMPARE(SpringSolver::evaluateVelocity(0.0, x0, xtarget, v0, response, dampingRatio), v0);

    // At t=1.0s (approx 3x response period), it should be fully converged within 0.01
    const qreal finalX = SpringSolver::evaluateDisplacement(1.0, x0, xtarget, v0, response, dampingRatio);
    const qreal finalV = SpringSolver::evaluateVelocity(1.0, x0, xtarget, v0, response, dampingRatio);

    QVERIFY(std::abs(finalX - xtarget) < 0.01);
    QVERIFY(std::abs(finalV) < 0.05);
}

void SpringPhysicsTests::overshootPercentage()
{
    const qreal x0 = 0.0;
    const qreal xtarget = 100.0;
    const qreal v0 = 0.0;
    const qreal response = 0.35;
    const qreal dampingRatio = 0.78;

    qreal maxVal = 0.0;
    for (int ms = 0; ms <= 600; ms += 2) {
        const qreal t = ms / 1000.0;
        const qreal val = SpringSolver::evaluateDisplacement(t, x0, xtarget, v0, response, dampingRatio);
        if (val > maxVal) {
            maxVal = val;
        }
    }

    // Theoretical overshoot for zeta=0.78 is ~2.0%
    const qreal overshoot = maxVal - xtarget;
    QVERIFY2(overshoot >= 1.5 && overshoot <= 3.0,
             qPrintable(QString("Overshoot was %1%, expected ~2.0%").arg(overshoot)));
}

void SpringPhysicsTests::velocityContinuityOnInterruption()
{
    const qreal x0 = 0.0;
    const qreal xtarget1 = 100.0;
    const qreal v0 = 0.0;
    const qreal response = 0.35;
    const qreal dampingRatio = 0.78;

    // Simulate interruption at t=0.12s
    const qreal interruptT = 0.12;
    const qreal xAtInterrupt = SpringSolver::evaluateDisplacement(interruptT, x0, xtarget1, v0, response, dampingRatio);
    const qreal vAtInterrupt = SpringSolver::evaluateVelocity(interruptT, x0, xtarget1, v0, response, dampingRatio);

    // Velocity should be strongly positive as it is rapidly expanding
    QVERIFY(vAtInterrupt > 100.0);

    // Now redirect towards a new target (e.g. 0.0) from xAtInterrupt with initial velocity vAtInterrupt
    const qreal xtarget2 = 0.0;
    const qreal initialVelOfNewTrajectory = SpringSolver::evaluateVelocity(0.0, xAtInterrupt, xtarget2, vAtInterrupt, response, dampingRatio);

    // The velocity at t=0 of the new trajectory must be IDENTICAL to the instantaneous velocity when interrupted
    QCOMPARE(initialVelOfNewTrajectory, vAtInterrupt);

    // Because of positive momentum, it should continue upwards briefly before reversing towards 0
    const qreal slightlyLaterX = SpringSolver::evaluateDisplacement(0.02, xAtInterrupt, xtarget2, vAtInterrupt, response, dampingRatio);
    QVERIFY(slightlyLaterX > xAtInterrupt);
}

void SpringPhysicsTests::negativeInitialVelocityHandling()
{
    const qreal x0 = 50.0;
    const qreal xtarget = 200.0;
    const qreal v0 = -400.0; // Pushed backwards against target
    const qreal response = 0.35;
    const qreal dampingRatio = 0.78;

    // At early t (e.g. 4ms before the massive spring force of ~48,000 px/s^2 reverses it),
    // position should dip below 50 due to negative velocity
    const qreal earlyX = SpringSolver::evaluateDisplacement(0.004, x0, xtarget, v0, response, dampingRatio);
    QVERIFY(earlyX < 50.0);

    // Eventually converges to 200 without NaN or instability
    const qreal lateX = SpringSolver::evaluateDisplacement(1.2, x0, xtarget, v0, response, dampingRatio);
    QVERIFY(!std::isnan(lateX));
    QVERIFY(std::abs(lateX - xtarget) < 0.01);
}

void SpringPhysicsTests::criticallyDampedAndOverdamped()
{
    const qreal x0 = 0.0;
    const qreal xtarget = 100.0;
    const qreal v0 = 0.0;
    const qreal response = 0.35;

    // Critically damped (zeta = 1.0) must never overshoot 100.0
    for (int ms = 0; ms <= 800; ms += 5) {
        const qreal t = ms / 1000.0;
        const qreal val = SpringSolver::evaluateDisplacement(t, x0, xtarget, v0, response, 1.0);
        QVERIFY2(val <= 100.0001, qPrintable(QString("Critically damped overshot target at t=%1: %2").arg(t).arg(val)));
    }

    // Overdamped (zeta = 1.5) must never overshoot 100.0
    for (int ms = 0; ms <= 800; ms += 5) {
        const qreal t = ms / 1000.0;
        const qreal val = SpringSolver::evaluateDisplacement(t, x0, xtarget, v0, response, 1.5);
        QVERIFY2(val <= 100.0001, qPrintable(QString("Overdamped overshot target at t=%1: %2").arg(t).arg(val)));
    }
}

void SpringPhysicsTests::timerDrivenExecutionAndSettling()
{
    SpringSolver solver;
    solver.setResponse(0.2); // Snappy response for test
    solver.setDampingRatio(0.78);
    solver.reset(0.0);

    QSignalSpy settledSpy(&solver, &SpringSolver::settled);
    solver.setTargetValue(80.0);

    QVERIFY(solver.isRunning());
    QVERIFY(!solver.isSettled());

    // Wait for animation to settle
    QVERIFY(settledSpy.wait(1500));
    QCOMPARE(solver.currentValue(), 80.0);
    QVERIFY(!solver.isRunning());
    QVERIFY(solver.isSettled());
}

void SpringPhysicsTests::animateMethodWithVelocityAndPromptSettling()
{
    SpringSolver solver;
    solver.setResponse(0.32);
    solver.setDampingRatio(0.78);
    solver.setEpsilon(0.005);

    QSignalSpy settledSpy(&solver, &SpringSolver::settled);
    QElapsedTimer timer;
    timer.start();

    // Settle from page 0.0 to page 1.0 with initial flick velocity of 3.0 pages/sec
    solver.animate(0.0, 1.0, 3.0);

    QVERIFY(solver.isRunning());
    QVERIFY(!solver.isSettled());

    // Must settle promptly without dragging on (well under 800ms)
    QVERIFY(settledSpy.wait(800));
    const qint64 elapsedMs = timer.elapsed();

    // Verify settled promptly and accurately
    QVERIFY2(elapsedMs <= 600, qPrintable(QString("Settling took too long: %1 ms").arg(elapsedMs)));
    QCOMPARE(solver.currentValue(), 1.0);
    QVERIFY(!solver.isRunning());
    QVERIFY(solver.isSettled());
}

void SpringPhysicsTests::stopInterruptsWithoutSettledSignal()
{
    SpringSolver solver;
    solver.setResponse(0.35);
    solver.setDampingRatio(0.78);

    QSignalSpy settledSpy(&solver, &SpringSolver::settled);
    solver.animate(0.0, 1.0, 0.0);

    QVERIFY(solver.isRunning());

    // User interrupts by touching down
    solver.stop(false);

    QVERIFY(!solver.isRunning());
    QCOMPARE(settledSpy.count(), 0);
}

void SpringPhysicsTests::organicBouncySettling()
{
    SpringSolver solver;
    solver.setResponse(0.35);
    solver.setDampingRatio(0.34); // Island capsule quality bounce
    solver.setEpsilon(0.005);

    QSignalSpy settledSpy(&solver, &SpringSolver::settled);
    qreal peakDisplacement = 0.0;
    connect(&solver, &SpringSolver::currentValueChanged, this, [&solver, &peakDisplacement]() {
        if (solver.currentValue() > peakDisplacement) {
            peakDisplacement = solver.currentValue();
        }
    });

    solver.animate(0.0, 1.0, 0.0);

    QVERIFY(solver.isRunning());
    QVERIFY(settledSpy.wait(1200));

    // Must exhibit signature ~30% organic bouncy overshoot (between 25% and 38%)
    QVERIFY2(peakDisplacement >= 1.25 && peakDisplacement <= 1.38,
             qPrintable(QString("Expected peak overshoot ~1.30, got %1").arg(peakDisplacement)));

    // Must settle accurately to 1.0
    QCOMPARE(solver.currentValue(), 1.0);
    QVERIFY(solver.isSettled());
}

void SpringPhysicsTests::analyticalOvershootAndBounding()
{
    // zeta = 0.34 gives ~30.6% overshoot
    const qreal rawOvershoot = SpringSolver::overshoot(0.34);
    QVERIFY2(rawOvershoot >= 0.28 && rawOvershoot <= 0.34,
             qPrintable(QString("Expected raw overshoot ~0.306, got %1").arg(rawOvershoot)));

    // Critically damped or overdamped produces 0 overshoot
    QCOMPARE(SpringSolver::overshoot(1.0), 0.0);
    QCOMPARE(SpringSolver::overshoot(1.2), 0.0);

    // If travel = 500px, 30.6% would be ~153px overshoot!
    // Bounding to max 12px should increase damping ratio significantly
    const qreal clampedZeta = SpringSolver::clampedDampingRatio(500.0, 12.0, 0.34);
    QVERIFY2(clampedZeta > 0.34, qPrintable(QString("Expected clamped zeta > 0.34, got %1").arg(clampedZeta)));

    const qreal boundedOvershoot = SpringSolver::overshoot(clampedZeta);
    const qreal overshootPx = 500.0 * boundedOvershoot;
    QVERIFY2(overshootPx <= 12.05,
             qPrintable(QString("Expected overshoot <= 12.0px, got %1px").arg(overshootPx)));
}

void SpringPhysicsTests::asymmetricDampingContraction()
{
    SpringSolver solver;
    solver.setResponse(0.35);
    solver.setDampingRatio(0.34);
    solver.setAsymmetricDamping(true);
    solver.setContractionDamping(0.98);
    solver.setEpsilon(0.005);

    QSignalSpy settledSpy(&solver, &SpringSolver::settled);

    // Track minimum displacement during collapse from 100.0 to 0.0
    qreal minDisplacement = 100.0;
    connect(&solver, &SpringSolver::currentValueChanged, this, [&solver, &minDisplacement]() {
        if (solver.currentValue() < minDisplacement) {
            minDisplacement = solver.currentValue();
        }
    });

    solver.animate(100.0, 0.0, 0.0);
    QVERIFY(solver.isRunning());
    QVERIFY(settledSpy.wait(1200));

    // When collapsing with 0.98 contraction damping, it must NOT undershoot past -0.5
    QVERIFY2(minDisplacement >= -0.5,
             qPrintable(QString("Expected no undershoot, got min %1").arg(minDisplacement)));
    QCOMPARE(solver.currentValue(), 0.0);
}

QTEST_MAIN(SpringPhysicsTests)
#include "spring_physics_tests.moc"
