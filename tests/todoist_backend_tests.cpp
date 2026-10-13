#include "TodoistBackend.h"

#include <QSignalSpy>
#include <QTest>
#include <QVariantList>
#include <QVariantMap>

class TodoistBackendTests final : public QObject {
    Q_OBJECT

private slots:
    void defaultValues();
    void colorToHexMapping();
    void filterSwitching();
    void liveCliSync();
};

void TodoistBackendTests::defaultValues() {
    TodoistBackend backend;
    QCOMPARE(backend.currentFilter(), QStringLiteral("today"));
    QCOMPARE(backend.inspectedTaskId(), QString());
    QVERIFY(backend.inspectedTask().isEmpty());
    QVERIFY(backend.inspectedComments().isEmpty());
}

void TodoistBackendTests::colorToHexMapping() {
    TodoistBackend backend;
    QCOMPARE(backend.colorToHex(QStringLiteral("red")), QStringLiteral("#de4c4a"));
    QCOMPARE(backend.colorToHex(QStringLiteral("mint_green")), QStringLiteral("#2ecc71"));
    QCOMPARE(backend.colorToHex(QStringLiteral("grape")), QStringLiteral("#8e44ad"));
    QCOMPARE(backend.colorToHex(QStringLiteral("charcoal")), QStringLiteral("#808080"));
    QCOMPARE(backend.colorToHex(QStringLiteral("orange")), QStringLiteral("#f2994a"));
    QCOMPARE(backend.colorToHex(QStringLiteral("blue")), QStringLiteral("#2980b9"));
}

void TodoistBackendTests::filterSwitching() {
    TodoistBackend backend;
    QSignalSpy spy(&backend, &TodoistBackend::currentFilterChanged);

    backend.setCurrentFilter(QStringLiteral("upcoming"));
    QCOMPARE(backend.currentFilter(), QStringLiteral("upcoming"));
    QCOMPARE(spy.count(), 1);

    backend.setCurrentFilter(QStringLiteral("inbox"));
    QCOMPARE(backend.currentFilter(), QStringLiteral("inbox"));
    QCOMPARE(spy.count(), 2);

    backend.setCurrentFilter(QStringLiteral("completed"));
    QCOMPARE(backend.currentFilter(), QStringLiteral("completed"));
    QCOMPARE(spy.count(), 3);
}

void TodoistBackendTests::liveCliSync() {
    TodoistBackend backend;
    QSignalSpy readySpy(&backend, &TodoistBackend::readyChanged);

    // Wait for initial async CLI auth check
    QVERIFY(readySpy.wait(3000));
    QVERIFY(backend.isReady());
    QVERIFY(!backend.authUser().isEmpty());

    QSignalSpy tasksSpy(&backend, &TodoistBackend::tasksChanged);
    QVERIFY(tasksSpy.wait(3000));
    QVERIFY(backend.tasks().size() > 0);

    // Verify first task structure
    const QVariantMap firstTask = backend.tasks().first().toMap();
    QVERIFY(!firstTask.value(QStringLiteral("id")).toString().isEmpty());
    QVERIFY(!firstTask.value(QStringLiteral("content")).toString().isEmpty());
    QVERIFY(firstTask.contains(QStringLiteral("priority")));
    QVERIFY(firstTask.contains(QStringLiteral("priorityColor")));
}

QTEST_MAIN(TodoistBackendTests)
#include "todoist_backend_tests.moc"
