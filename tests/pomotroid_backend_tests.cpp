#include "PomotroidBackend.h"

#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QVariantMap>

class PomotroidBackendTests final : public QObject {
    Q_OBJECT

private:
    QTemporaryDir m_tempDir;

private slots:
    void initTestCase();
    void defaultValues();
    void formatTime();
    void tickUpdates();
    void stateChangedUpdates();
    void tagsAndGoalUpdates();
    void sessionTagsProperty();
    void calendarEventDefaults();
    void calendarEventSnapshotSingle();
    void calendarEventSnapshotMultipleOverlapping();
    void calendarEventSelectionAndCycling();
    void calendarEventStartSession();
};

void PomotroidBackendTests::initTestCase() {
    QVERIFY(m_tempDir.isValid());
    qputenv("TIDE_ISLAND_POMOTROID_TEST_ISOLATED", "1");
    qputenv("XDG_DATA_HOME", m_tempDir.path().toLocal8Bit());
    qputenv("POMOTROID_DB_PATH", m_tempDir.filePath(QStringLiteral("pomotroid.db")).toLocal8Bit());
}

void PomotroidBackendTests::defaultValues() {
    PomotroidBackend backend;
    QCOMPARE(backend.roundType(), QStringLiteral("work"));
    QCOMPARE(backend.elapsedSeconds(), 0);
    QCOMPARE(backend.totalSeconds(), 1500);
    QCOMPARE(backend.remainingSeconds(), 1500);
    QCOMPARE(backend.progress(), 0.0);
    QCOMPARE(backend.isRunning(), false);
    QCOMPARE(backend.isPaused(), false);
    QCOMPARE(backend.roundNumber(), 1);
    QCOMPARE(backend.roundsTotal(), 4);
    QCOMPARE(backend.goalRounds(), 8);
}

void PomotroidBackendTests::formatTime() {
    PomotroidBackend backend;
    QCOMPARE(backend.formatTime(1500), QStringLiteral("25:00"));
    QCOMPARE(backend.formatTime(300), QStringLiteral("05:00"));
    QCOMPARE(backend.formatTime(0), QStringLiteral("00:00"));
    QCOMPARE(backend.formatTime(65), QStringLiteral("01:05"));
}

void PomotroidBackendTests::tickUpdates() {
    PomotroidBackend backend;
    QSignalSpy tickSpy(&backend, &PomotroidBackend::tickChanged);
    QSignalSpy stateSpy(&backend, &PomotroidBackend::timerStateChanged);

    backend.onTick(150, 1500);
    QCOMPARE(tickSpy.count(), 1);
    QCOMPARE(stateSpy.count(), 1);
    QCOMPARE(backend.elapsedSeconds(), 150);
    QCOMPARE(backend.totalSeconds(), 1500);
    QCOMPARE(backend.remainingSeconds(), 1350);
    QCOMPARE(backend.progress(), 0.1);
    QCOMPARE(backend.isRunning(), true);
    QCOMPARE(backend.isPaused(), false);
}

void PomotroidBackendTests::stateChangedUpdates() {
    PomotroidBackend backend;
    QSignalSpy stateSpy(&backend, &PomotroidBackend::timerStateChanged);
    QSignalSpy roundSpy(&backend, &PomotroidBackend::roundMetricsChanged);
    QSignalSpy tagsSpy(&backend, &PomotroidBackend::tagsChanged);

    QVariantMap snap;
    snap[QStringLiteral("round_type")] = QStringLiteral("short-break");
    snap[QStringLiteral("is_running")] = false;
    snap[QStringLiteral("is_paused")] = true;
    snap[QStringLiteral("work_round_number")] = 2;
    snap[QStringLiteral("work_rounds_total")] = 4;
    snap[QStringLiteral("subject")] = QStringLiteral("Physics");
    snap[QStringLiteral("subject_topic")] = QStringLiteral("Optics");
    snap[QStringLiteral("study_type")] = QStringLiteral("Teoria");
    snap[QStringLiteral("notes")] = QStringLiteral("Ch. 3");

    backend.onStateChanged(snap);

    QCOMPARE(stateSpy.count(), 1);
    QCOMPARE(roundSpy.count(), 1);
    QCOMPARE(tagsSpy.count(), 1);

    QCOMPARE(backend.roundType(), QStringLiteral("short-break"));
    QCOMPARE(backend.isRunning(), false);
    QCOMPARE(backend.isPaused(), true);
    QCOMPARE(backend.roundNumber(), 2);
    QCOMPARE(backend.subject(), QStringLiteral("Physics"));
    QCOMPARE(backend.subjectTopic(), QStringLiteral("Optics"));
    QCOMPARE(backend.studyType(), QStringLiteral("Teoria"));
    QCOMPARE(backend.notes(), QStringLiteral("Ch. 3"));
}

void PomotroidBackendTests::tagsAndGoalUpdates() {
    PomotroidBackend backend;
    QSignalSpy tagsSpy(&backend, &PomotroidBackend::tagsChanged);
    QSignalSpy goalSpy(&backend, &PomotroidBackend::goalRoundsChanged);

    backend.onTagsChanged(QStringLiteral("Math"), QStringLiteral("Calculus"), QStringLiteral("Exercicio"), QStringLiteral("Problem Set 1"));
    QCOMPARE(tagsSpy.count(), 1);
    QCOMPARE(backend.subject(), QStringLiteral("Math"));
    QCOMPARE(backend.subjectTopic(), QStringLiteral("Calculus"));
    QCOMPARE(backend.studyType(), QStringLiteral("Exercicio"));
    QCOMPARE(backend.notes(), QStringLiteral("Problem Set 1"));

    backend.onGoalChanged(12);
    QCOMPARE(goalSpy.count(), 1);
    QCOMPARE(backend.goalRounds(), 12);
}

void PomotroidBackendTests::sessionTagsProperty() {
    PomotroidBackend backend;
    QSignalSpy tagsSpy(&backend, &PomotroidBackend::tagsChanged);

    // Initial state: clear tags
    backend.onTagsChanged(QString(), QString(), QString(), QString());
    QCOMPARE(backend.hasSessionTags(), false);

    // Setting subject makes hasSessionTags true
    backend.onTagsChanged(QStringLiteral("Algorithms"), QString(), QString(), QString());
    QCOMPARE(backend.hasSessionTags(), true);
    QCOMPARE(backend.subject(), QStringLiteral("Algorithms"));

    // Setting topic with empty subject makes hasSessionTags true
    backend.onTagsChanged(QString(), QStringLiteral("Graphs"), QString(), QString());
    QCOMPARE(backend.hasSessionTags(), true);
    QCOMPARE(backend.subjectTopic(), QStringLiteral("Graphs"));

    // Setting whitespace only makes hasSessionTags false
    backend.onTagsChanged(QStringLiteral("   "), QStringLiteral("  "), QString(), QString());
    QCOMPARE(backend.hasSessionTags(), false);

    // Snapshot update propagates hasSessionTags correctly
    QVariantMap snap;
    snap[QStringLiteral("subject")] = QStringLiteral("Databases");
    snap[QStringLiteral("subject_topic")] = QStringLiteral("SQL");
    snap[QStringLiteral("study_type")] = QStringLiteral("Pratica");
    backend.onStateChanged(snap);
    QCOMPARE(backend.hasSessionTags(), true);
    QCOMPARE(backend.subject(), QStringLiteral("Databases"));
    QCOMPARE(backend.subjectTopic(), QStringLiteral("SQL"));
}

void PomotroidBackendTests::calendarEventDefaults() {
    PomotroidBackend backend;
    // Clear any database-loaded live event to test baseline state
    QVariantMap empty;
    empty[QStringLiteral("has_event")] = false;
    backend.onCurrentCalendarEventChanged(empty);

    QCOMPARE(backend.hasCalendarEvent(), false);
    QCOMPARE(backend.calendarEventCount(), 0);
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
    QCOMPARE(backend.calendarEvents().isEmpty(), true);
    QCOMPARE(backend.calendarEventName(), QString());
    QCOMPARE(backend.calendarEventSubject(), QString());
    QCOMPARE(backend.calendarEventTopic(), QString());
    QCOMPARE(backend.calendarEventStudyType(), QString());
    QCOMPARE(backend.calendarEventNotes(), QString());
    QCOMPARE(backend.calendarEventStartTime(), QString());
    QCOMPARE(backend.calendarEventEndTime(), QString());
    QCOMPARE(backend.calendarEventRemainingSeconds(), 0);
    QCOMPARE(backend.calendarEventTotalSeconds(), 0);
    QCOMPARE(backend.calendarEventProgress(), 0.0);
    QCOMPARE(backend.calendarEventColor(), QString());
}

void PomotroidBackendTests::calendarEventSnapshotSingle() {
    PomotroidBackend backend;
    QSignalSpy eventSpy(&backend, &PomotroidBackend::currentCalendarEventChanged);

    QVariantMap eventMap;
    eventMap[QStringLiteral("has_event")] = true;
    eventMap[QStringLiteral("id")] = 101;
    eventMap[QStringLiteral("name")] = QStringLiteral("Calculus Lecture");
    eventMap[QStringLiteral("subject")] = QStringLiteral("Math");
    eventMap[QStringLiteral("subject_topic")] = QStringLiteral("Integrals");
    eventMap[QStringLiteral("study_type")] = QStringLiteral("Teoria");
    eventMap[QStringLiteral("notes")] = QStringLiteral("Chapter 5 notes");
    eventMap[QStringLiteral("event_type")] = QStringLiteral("block");
    eventMap[QStringLiteral("start_time")] = QStringLiteral("10:00");
    eventMap[QStringLiteral("end_time")] = QStringLiteral("11:30");
    eventMap[QStringLiteral("start_minute")] = 600;
    eventMap[QStringLiteral("end_minute")] = 690;
    eventMap[QStringLiteral("remaining_seconds")] = 2700;
    eventMap[QStringLiteral("total_seconds")] = 5400;
    eventMap[QStringLiteral("progress")] = 0.5;
    eventMap[QStringLiteral("color")] = QStringLiteral("#4285f4");

    backend.onCurrentCalendarEventChanged(eventMap);

    QCOMPARE(eventSpy.count(), 1);
    QCOMPARE(backend.hasCalendarEvent(), true);
    QCOMPARE(backend.calendarEventCount(), 1);
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Calculus Lecture"));
    QCOMPARE(backend.calendarEventSubject(), QStringLiteral("Math"));
    QCOMPARE(backend.calendarEventTopic(), QStringLiteral("Integrals"));
    QCOMPARE(backend.calendarEventStudyType(), QStringLiteral("Teoria"));
    QCOMPARE(backend.calendarEventNotes(), QStringLiteral("Chapter 5 notes"));
    QCOMPARE(backend.calendarEventStartTime(), QStringLiteral("10:00"));
    QCOMPARE(backend.calendarEventEndTime(), QStringLiteral("11:30"));
    QCOMPARE(backend.calendarEventRemainingSeconds(), 2700);
    QCOMPARE(backend.calendarEventTotalSeconds(), 5400);
    QCOMPARE(backend.calendarEventProgress(), 0.5);
    QCOMPARE(backend.calendarEventColor(), QStringLiteral("#4285f4"));

    // Verify clearing event
    QVariantMap emptyMap;
    emptyMap[QStringLiteral("has_event")] = false;
    backend.onCurrentCalendarEventChanged(emptyMap);
    QCOMPARE(eventSpy.count(), 2);
    QCOMPARE(backend.hasCalendarEvent(), false);
    QCOMPARE(backend.calendarEventCount(), 0);
    QCOMPARE(backend.calendarEventName(), QString());
}

void PomotroidBackendTests::calendarEventSnapshotMultipleOverlapping() {
    PomotroidBackend backend;
    QSignalSpy eventSpy(&backend, &PomotroidBackend::currentCalendarEventChanged);

    QVariantMap ev1;
    ev1[QStringLiteral("id")] = 1;
    ev1[QStringLiteral("name")] = QStringLiteral("Physics Midterm");
    ev1[QStringLiteral("subject")] = QStringLiteral("Physics");
    ev1[QStringLiteral("event_type")] = QStringLiteral("exam");
    ev1[QStringLiteral("start_time")] = QStringLiteral("14:00");
    ev1[QStringLiteral("end_time")] = QStringLiteral("16:00");
    ev1[QStringLiteral("remaining_seconds")] = 3600;
    ev1[QStringLiteral("total_seconds")] = 7200;
    ev1[QStringLiteral("progress")] = 0.5;

    QVariantMap ev2;
    ev2[QStringLiteral("id")] = 2;
    ev2[QStringLiteral("name")] = QStringLiteral("Lab Session");
    ev2[QStringLiteral("subject")] = QStringLiteral("Chemistry");
    ev2[QStringLiteral("event_type")] = QStringLiteral("block");
    ev2[QStringLiteral("start_time")] = QStringLiteral("14:30");
    ev2[QStringLiteral("end_time")] = QStringLiteral("15:30");
    ev2[QStringLiteral("remaining_seconds")] = 1800;
    ev2[QStringLiteral("total_seconds")] = 3600;
    ev2[QStringLiteral("progress")] = 0.5;

    QVariantList list;
    list.append(ev1);
    list.append(ev2);

    QVariantMap payload;
    payload[QStringLiteral("has_event")] = true;
    payload[QStringLiteral("count")] = 2;
    payload[QStringLiteral("events")] = list;
    payload[QStringLiteral("primary")] = ev1;

    backend.onCurrentCalendarEventChanged(payload);

    QCOMPARE(eventSpy.count(), 1);
    QCOMPARE(backend.hasCalendarEvent(), true);
    QCOMPARE(backend.calendarEventCount(), 2);
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Physics Midterm"));
    QCOMPARE(backend.calendarEventSubject(), QStringLiteral("Physics"));
}

void PomotroidBackendTests::calendarEventSelectionAndCycling() {
    PomotroidBackend backend;

    QVariantMap ev1;
    ev1[QStringLiteral("id")] = 10;
    ev1[QStringLiteral("name")] = QStringLiteral("Event Alpha");
    ev1[QStringLiteral("subject")] = QStringLiteral("Alpha");

    QVariantMap ev2;
    ev2[QStringLiteral("id")] = 20;
    ev2[QStringLiteral("name")] = QStringLiteral("Event Beta");
    ev2[QStringLiteral("subject")] = QStringLiteral("Beta");

    QVariantMap ev3;
    ev3[QStringLiteral("id")] = 30;
    ev3[QStringLiteral("name")] = QStringLiteral("Event Gamma");
    ev3[QStringLiteral("subject")] = QStringLiteral("Gamma");

    QVariantList list;
    list.append(ev1);
    list.append(ev2);
    list.append(ev3);

    QVariantMap payload;
    payload[QStringLiteral("has_event")] = true;
    payload[QStringLiteral("count")] = 3;
    payload[QStringLiteral("events")] = list;

    backend.onCurrentCalendarEventChanged(payload);
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Alpha"));

    // Cycle next -> 1
    backend.nextCalendarEvent();
    QCOMPARE(backend.selectedCalendarEventIndex(), 1);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Beta"));

    // Cycle next -> 2
    backend.nextCalendarEvent();
    QCOMPARE(backend.selectedCalendarEventIndex(), 2);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Gamma"));

    // Cycle next wraps around -> 0
    backend.nextCalendarEvent();
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Alpha"));

    // Cycle previous wraps around -> 2
    backend.previousCalendarEvent();
    QCOMPARE(backend.selectedCalendarEventIndex(), 2);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Gamma"));

    // Direct selection
    backend.selectCalendarEvent(1);
    QCOMPARE(backend.selectedCalendarEventIndex(), 1);
    QCOMPARE(backend.calendarEventName(), QStringLiteral("Event Beta"));

    // Out-of-bounds selection clamped
    backend.selectCalendarEvent(99);
    QCOMPARE(backend.selectedCalendarEventIndex(), 2);
    backend.selectCalendarEvent(-5);
    QCOMPARE(backend.selectedCalendarEventIndex(), 0);
}

void PomotroidBackendTests::calendarEventStartSession() {
    PomotroidBackend backend;

    QVariantMap ev;
    ev[QStringLiteral("id")] = 77;
    ev[QStringLiteral("name")] = QStringLiteral("Algorithms Practice");
    ev[QStringLiteral("subject")] = QStringLiteral("Computer Science");
    ev[QStringLiteral("subject_topic")] = QStringLiteral("Dynamic Programming");
    ev[QStringLiteral("study_type")] = QStringLiteral("Exercicio");
    ev[QStringLiteral("notes")] = QStringLiteral("Leetcode hard problems");

    QVariantMap payload;
    payload[QStringLiteral("has_event")] = true;
    payload[QStringLiteral("count")] = 1;
    payload[QStringLiteral("primary")] = ev;

    backend.onCurrentCalendarEventChanged(payload);

    QSignalSpy tagsSpy(&backend, &PomotroidBackend::tagsChanged);
    backend.startEventSession();

    QCOMPARE(tagsSpy.count(), 1);
    QCOMPARE(backend.subject(), QStringLiteral("Computer Science"));
    QCOMPARE(backend.subjectTopic(), QStringLiteral("Dynamic Programming"));
    QCOMPARE(backend.studyType(), QStringLiteral("Exercicio"));
    QCOMPARE(backend.notes(), QStringLiteral("Leetcode hard problems"));
}

QTEST_MAIN(PomotroidBackendTests)
#include "pomotroid_backend_tests.moc"
