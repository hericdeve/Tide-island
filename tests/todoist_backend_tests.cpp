#include "TodoistBackend.h"

#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QVariantList>
#include <QVariantMap>

class TodoistBackendTests final : public QObject {
    Q_OBJECT

private:
    QTemporaryDir m_tempDir;
    QString m_mockTdPath;

private slots:
    void initTestCase();
    void cleanupTestCase();
    void defaultValues();
    void colorToHexMapping();
    void filterSwitching();
    void cliSync();
    void cliUnavailable();
    void projectCachingAndInstantSwitching();
};

void TodoistBackendTests::initTestCase() {
    QVERIFY(m_tempDir.isValid());
    m_mockTdPath = m_tempDir.filePath(QStringLiteral("mock_td.sh"));

    QFile file(m_mockTdPath);
    QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Text));

    const char mockScript[] =
        "#!/bin/sh\n"
        "cmd=\"$1\"\n"
        "sub=\"$2\"\n"
        "\n"
        "if [ \"$cmd\" = \"auth\" ] && [ \"$sub\" = \"status\" ]; then\n"
        "    printf '✓ Authenticated (default)\\n  Email: test@example.com\\n  Name:  Test User\\n  Mode:  read-write\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "if [ \"$cmd\" = \"project\" ] && [ \"$sub\" = \"list\" ]; then\n"
        "    printf '{\"results\":[{\"id\":\"proj1\",\"name\":\"Work\",\"color\":\"berry_red\",\"isFavorite\":true,\"url\":\"https://todoist.com/app/project/proj1\"}]}\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "if [ \"$cmd\" = \"label\" ] && [ \"$sub\" = \"list\" ]; then\n"
        "    printf '{\"results\":[{\"id\":\"lbl1\",\"name\":\"urgent\",\"color\":\"red\",\"isFavorite\":false}]}\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "if [ \"$cmd\" = \"stats\" ]; then\n"
        "    printf '{\"karma\":12500,\"karmaTrend\":\"up\",\"completedCount\":42,\"goals\":{\"dailyGoal\":5,\"weeklyGoal\":30,\"currentDailyStreak\":{\"count\":3}}}\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "if [ \"$cmd\" = \"today\" ] || [ \"$cmd\" = \"upcoming\" ] || [ \"$cmd\" = \"inbox\" ] || [ \"$cmd\" = \"task\" ]; then\n"
        "    printf '{\"results\":[{\"id\":\"task-123\",\"content\":\"Test Task 1\",\"description\":\"Test description\",\"priority\":4,\"due\":{\"isRecurring\":false,\"string\":\"today\",\"date\":\"2026-10-17\"},\"projectId\":\"proj1\",\"labels\":[\"urgent\"],\"url\":\"https://todoist.com/showTask?id=task-123\"}]}\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "if [ \"$cmd\" = \"completed\" ]; then\n"
        "    printf '{\"results\":[]}\\n'\n"
        "    exit 0\n"
        "fi\n"
        "\n"
        "printf '{\"results\":[]}\\n'\n"
        "exit 0\n";

    file.write(mockScript);
    file.close();
    QVERIFY(file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner |
                                QFileDevice::ReadUser | QFileDevice::ExeUser));

    qputenv("TIDE_ISLAND_TODOIST_TD_PATH", m_mockTdPath.toLocal8Bit());
}

void TodoistBackendTests::cleanupTestCase() {
    qunsetenv("TIDE_ISLAND_TODOIST_TD_PATH");
}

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

void TodoistBackendTests::cliSync() {
    TodoistBackend backend;
    QSignalSpy readySpy(&backend, &TodoistBackend::readyChanged);

    // Wait for async mock CLI auth check
    QVERIFY(readySpy.wait(2000));
    QVERIFY(backend.isReady());
    QCOMPARE(backend.authUser(), QStringLiteral("test@example.com"));

    QSignalSpy tasksSpy(&backend, &TodoistBackend::tasksChanged);
    QVERIFY(tasksSpy.wait(2000));
    QCOMPARE(backend.tasks().size(), 1);

    // Verify first task structure
    const QVariantMap firstTask = backend.tasks().first().toMap();
    QCOMPARE(firstTask.value(QStringLiteral("id")).toString(), QStringLiteral("task-123"));
    QCOMPARE(firstTask.value(QStringLiteral("content")).toString(), QStringLiteral("Test Task 1"));
    QCOMPARE(firstTask.value(QStringLiteral("priority")).toInt(), 4);
    QCOMPARE(firstTask.value(QStringLiteral("priorityColor")).toString(), QStringLiteral("#de4c4a"));
    QCOMPARE(firstTask.value(QStringLiteral("projectName")).toString(), QStringLiteral("Work"));
}
void TodoistBackendTests::projectCachingAndInstantSwitching() {
    TodoistBackend backend;
    QSignalSpy readySpy(&backend, &TodoistBackend::readyChanged);
    QVERIFY(readySpy.wait(2000));
    QVERIFY(backend.isReady());

    QSignalSpy tasksSpy(&backend, &TodoistBackend::tasksChanged);
    QVERIFY(tasksSpy.wait(2000));

    // Switch to project filter
    backend.setCurrentFilter(QStringLiteral("project:proj1"));
    QCOMPARE(backend.currentFilter(), QStringLiteral("project:proj1"));
    QCOMPARE(backend.currentProjectName(), QStringLiteral("Work"));
    QCOMPARE(backend.currentProjectColor(), QStringLiteral("#de4c4a"));

    // Tasks should be immediately available from cache without loading delay
    QCOMPARE(backend.tasks().size(), 1);
    QVERIFY(!backend.isLoading());

    // Switching to projects overview grid should not trigger task loading
    backend.setCurrentFilter(QStringLiteral("projects"));
    QCOMPARE(backend.currentFilter(), QStringLiteral("projects"));
    QVERIFY(!backend.isLoading());
}


void TodoistBackendTests::cliUnavailable() {
    qputenv("TIDE_ISLAND_TODOIST_TD_PATH", "disabled");
    TodoistBackend backend;
    QVERIFY(!backend.isReady());
    QVERIFY(!backend.lastError().isEmpty());
    // Restore mock path
    qputenv("TIDE_ISLAND_TODOIST_TD_PATH", m_mockTdPath.toLocal8Bit());
}

QTEST_MAIN(TodoistBackendTests)
#include "todoist_backend_tests.moc"
