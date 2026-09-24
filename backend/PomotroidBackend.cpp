#include "PomotroidBackend.h"

#include <QDate>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTime>
#include <QTimer>
#include <QtLogging>
#include <algorithm>

static const QString kServiceName = QStringLiteral("org.pomotroid.Pomodoro");
static const QString kObjectPath = QStringLiteral("/org/pomotroid/Pomodoro");
static const QString kInterfaceName = QStringLiteral("org.pomotroid.Pomodoro");

static QString pomotroidDbPath() {
    const QString custom = QString::fromLocal8Bit(qgetenv("POMOTROID_DB_PATH")).trimmed();
    if (!custom.isEmpty()) {
        return custom;
    }
    const QString xdgData = QString::fromLocal8Bit(qgetenv("XDG_DATA_HOME")).trimmed();
    if (!xdgData.isEmpty()) {
        return xdgData + QStringLiteral("/com.splode.pomotroid/pomotroid.db");
    }
    return QDir::homePath() + QStringLiteral("/.local/share/com.splode.pomotroid/pomotroid.db");
}

static QVariant unwrapDbusVariant(const QVariant &var) {
    if (var.userType() == qMetaTypeId<QDBusVariant>()) {
        return qvariant_cast<QDBusVariant>(var).variant();
    }
    return var;
}

static void callPomotroidVoid(const QString &method, const QList<QVariant> &args = {}) {
    if (qEnvironmentVariableIsSet("TIDE_ISLAND_POMOTROID_TEST_ISOLATED")) {
        return;
    }
    QDBusMessage msg = QDBusMessage::createMethodCall(
        kServiceName,
        kObjectPath,
        kInterfaceName,
        method
    );
    if (!args.isEmpty()) {
        msg.setArguments(args);
    }
    QDBusConnection::sessionBus().send(msg);
}

PomotroidBackend::PomotroidBackend(QObject *parent)
    : QObject(parent) {
    fallbackReadSqlite();
    fallbackEvaluateCalendarEvents();
    setupDBus();

    m_calendarRefreshTimer = new QTimer(this);
    m_calendarRefreshTimer->setInterval(15000);
    connect(m_calendarRefreshTimer, &QTimer::timeout, this, &PomotroidBackend::updateCalendarEventProgress);
    m_calendarRefreshTimer->start();
}

double PomotroidBackend::progress() const {
    if (m_totalSeconds <= 0) {
        return 0.0;
    }
    return qBound(0.0, static_cast<double>(m_elapsedSeconds) / static_cast<double>(m_totalSeconds), 1.0);
}

QString PomotroidBackend::formatTime(int totalSeconds) const {
    const int s = qMax(0, totalSeconds);
    const int mins = s / 60;
    const int secs = s % 60;
    return QStringLiteral("%1:%2")
        .arg(mins, 2, 10, QLatin1Char('0'))
        .arg(secs, 2, 10, QLatin1Char('0'));
}

void PomotroidBackend::setupDBus() {
    if (qEnvironmentVariableIsSet("TIDE_ISLAND_POMOTROID_TEST_ISOLATED")) {
        return;
    }

    m_serviceWatcher = new QDBusServiceWatcher(
        kServiceName,
        QDBusConnection::sessionBus(),
        QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration,
        this
    );

    connect(m_serviceWatcher, &QDBusServiceWatcher::serviceRegistered,
            this, &PomotroidBackend::onServiceRegistered);
    connect(m_serviceWatcher, &QDBusServiceWatcher::serviceUnregistered,
            this, &PomotroidBackend::onServiceUnregistered);

    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("Tick"),
                 this, SLOT(onTick(uint,uint)));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("StateChanged"),
                 this, SLOT(onStateChanged(QVariantMap)));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("TagsChanged"),
                 this, SLOT(onTagsChanged(QString,QString,QString,QString)));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GoalChanged"),
                 this, SLOT(onGoalChanged(uint)));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("CurrentCalendarEventChanged"),
                 this, SLOT(onCurrentCalendarEventChanged(QVariantMap)));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("ScheduleChanged"),
                 this, SLOT(refreshCurrentCalendarEvent()));
    bus.connect(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("EventsChanged"),
                 this, SLOT(refreshCurrentCalendarEvent()));

    if (bus.interface() && bus.interface()->isServiceRegistered(kServiceName)) {
        onServiceRegistered(kServiceName);
    }
}

void PomotroidBackend::onServiceRegistered(const QString &serviceName) {
    if (serviceName != kServiceName) return;
    if (!m_connected) {
        m_connected = true;
        emit connectedChanged();
    }
    requestSnapshot();
    requestCurrentTags();
    queryAutocompleteFromDBus();
    requestCurrentCalendarEvent();
}

void PomotroidBackend::onServiceUnregistered(const QString &serviceName) {
    if (serviceName != kServiceName) return;
    if (m_connected) {
        m_connected = false;
        m_running = false;
        m_paused = false;
        emit connectedChanged();
        emit timerStateChanged();
    }
    m_hasCalendarEvent = false;
    m_calendarEvents.clear();
    m_selectedCalendarEventIndex = 0;
    emit currentCalendarEventChanged();
    fallbackReadSqlite();
    fallbackEvaluateCalendarEvents();
}

void PomotroidBackend::requestSnapshot() {
    QDBusMessage msg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetSnapshot"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher]() {
        QDBusPendingReply<QVariantMap> reply = *watcher;
        watcher->deleteLater();
        if (reply.isValid()) {
            applySnapshot(reply.value());
        }
    });
}

void PomotroidBackend::requestCurrentTags() {
    QDBusMessage msg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetCurrentTags"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher]() {
        QDBusPendingReply<QVariantMap> reply = *watcher;
        watcher->deleteLater();
        if (reply.isValid()) {
            const QVariantMap map = reply.value();
            const QString s = unwrapDbusVariant(map.value(QStringLiteral("subject"))).toString();
            const QString st = unwrapDbusVariant(map.value(QStringLiteral("subject_topic"))).toString();
            const QString ty = unwrapDbusVariant(map.value(QStringLiteral("study_type"))).toString();
            const QString nt = unwrapDbusVariant(map.value(QStringLiteral("notes"))).toString();
            bool changed = false;
            if (m_subject != s) { m_subject = s; changed = true; }
            if (m_subjectTopic != st) { m_subjectTopic = st; changed = true; }
            if (m_studyType != ty) { m_studyType = ty; changed = true; }
            if (m_notes != nt) { m_notes = nt; changed = true; }
            if (changed) {
                emit tagsChanged();
                fetchTopicsForSubject(m_subject);
            }
        }
    });
}

void PomotroidBackend::applySnapshot(const QVariantMap &snap) {
    bool stateChanged = false;
    bool tickChangedFlag = false;
    bool metricsChanged = false;
    bool tagsChangedFlag = false;
    bool goalChangedFlag = false;

    if (snap.contains(QStringLiteral("round_type"))) {
        const QString rt = unwrapDbusVariant(snap.value(QStringLiteral("round_type"))).toString();
        if (m_roundType != rt) {
            m_roundType = rt;
            stateChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("is_running"))) {
        const bool running = unwrapDbusVariant(snap.value(QStringLiteral("is_running"))).toBool();
        if (m_running != running) {
            m_running = running;
            stateChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("is_paused"))) {
        const bool paused = unwrapDbusVariant(snap.value(QStringLiteral("is_paused"))).toBool();
        if (m_paused != paused) {
            m_paused = paused;
            stateChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("elapsed_secs"))) {
        const int elapsed = unwrapDbusVariant(snap.value(QStringLiteral("elapsed_secs"))).toInt();
        if (m_elapsedSeconds != elapsed) {
            m_elapsedSeconds = elapsed;
            tickChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("total_secs"))) {
        const int total = unwrapDbusVariant(snap.value(QStringLiteral("total_secs"))).toInt();
        if (m_totalSeconds != total) {
            m_totalSeconds = total;
            tickChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("work_round_number"))) {
        const int round = unwrapDbusVariant(snap.value(QStringLiteral("work_round_number"))).toInt();
        if (m_roundNumber != round) {
            m_roundNumber = round;
            metricsChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("work_rounds_total"))) {
        const int total = unwrapDbusVariant(snap.value(QStringLiteral("work_rounds_total"))).toInt();
        if (m_roundsTotal != total) {
            m_roundsTotal = total;
            metricsChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("session_work_count"))) {
        const int count = unwrapDbusVariant(snap.value(QStringLiteral("session_work_count"))).toInt();
        if (m_sessionWorkCount != count) {
            m_sessionWorkCount = count;
            metricsChanged = true;
        }
    }
    if (snap.contains(QStringLiteral("goal_rounds"))) {
        const int goal = unwrapDbusVariant(snap.value(QStringLiteral("goal_rounds"))).toInt();
        if (m_goalRounds != goal) {
            m_goalRounds = goal;
            goalChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("subject"))) {
        const QString s = unwrapDbusVariant(snap.value(QStringLiteral("subject"))).toString();
        if (m_subject != s) {
            m_subject = s;
            tagsChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("subject_topic"))) {
        const QString st = unwrapDbusVariant(snap.value(QStringLiteral("subject_topic"))).toString();
        if (m_subjectTopic != st) {
            m_subjectTopic = st;
            tagsChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("study_type"))) {
        const QString ty = unwrapDbusVariant(snap.value(QStringLiteral("study_type"))).toString();
        if (m_studyType != ty) {
            m_studyType = ty;
            tagsChangedFlag = true;
        }
    }
    if (snap.contains(QStringLiteral("notes"))) {
        const QString n = unwrapDbusVariant(snap.value(QStringLiteral("notes"))).toString();
        if (m_notes != n) {
            m_notes = n;
            tagsChangedFlag = true;
        }
    }

    if (stateChanged) emit timerStateChanged();
    if (tickChangedFlag) emit tickChanged();
    if (metricsChanged) emit roundMetricsChanged();
    if (goalChangedFlag) emit goalRoundsChanged();
    if (tagsChangedFlag) {
        emit tagsChanged();
        fetchTopicsForSubject(m_subject);
    } else if ((m_running || m_paused) && m_subject.trimmed().isEmpty() && m_subjectTopic.trimmed().isEmpty()) {
        fallbackReadActiveSessionFromSqlite();
    }
}

void PomotroidBackend::onTick(uint elapsed, uint total) {
    m_elapsedSeconds = static_cast<int>(elapsed);
    m_totalSeconds = static_cast<int>(total);
    if (!m_running) {
        m_running = true;
        m_paused = false;
        emit timerStateChanged();
    }
    emit tickChanged();

    if (m_subject.trimmed().isEmpty() && m_subjectTopic.trimmed().isEmpty()) {
        requestCurrentTags();
        if (m_subject.trimmed().isEmpty() && m_subjectTopic.trimmed().isEmpty()) {
            fallbackReadActiveSessionFromSqlite();
        }
    }
}

void PomotroidBackend::onStateChanged(const QVariantMap &snapshot) {
    applySnapshot(snapshot);
}

void PomotroidBackend::onTagsChanged(const QString &subject, const QString &subjectTopic, const QString &studyType, const QString &notes) {
    m_subject = subject;
    m_subjectTopic = subjectTopic;
    m_studyType = studyType;
    m_notes = notes;
    emit tagsChanged();
    fetchTopicsForSubject(subject);
}

void PomotroidBackend::onGoalChanged(uint goal) {
    m_goalRounds = static_cast<int>(goal);
    emit goalRoundsChanged();
}

void PomotroidBackend::toggleTimer() {
    callPomotroidVoid(QStringLiteral("TimerToggle"));
}

void PomotroidBackend::startTimer() {
    callPomotroidVoid(QStringLiteral("TimerStart"));
}

void PomotroidBackend::pauseTimer() {
    callPomotroidVoid(QStringLiteral("TimerPause"));
}

void PomotroidBackend::resetTimer() {
    callPomotroidVoid(QStringLiteral("TimerReset"));
}

void PomotroidBackend::skipRound() {
    callPomotroidVoid(QStringLiteral("TimerSkip"));
}

void PomotroidBackend::restartRound() {
    callPomotroidVoid(QStringLiteral("TimerRestartRound"));
}

void PomotroidBackend::setTags(const QString &subject, const QString &subjectTopic, const QString &studyType, const QString &notes) {
    m_subject = subject;
    m_subjectTopic = subjectTopic;
    m_studyType = studyType;
    m_notes = notes;
    emit tagsChanged();

    callPomotroidVoid(QStringLiteral("SetTags"), {
        subject,
        subjectTopic,
        studyType,
        notes
    });

    fetchTopicsForSubject(subject);
}

void PomotroidBackend::setGoalRounds(int goal) {
    const int clamped = qMax(1, qMin(999, goal));
    m_goalRounds = clamped;
    emit goalRoundsChanged();

    callPomotroidVoid(QStringLiteral("SetGoalRounds"), {
        static_cast<uint>(clamped)
    });
}

void PomotroidBackend::openMainWindow() {
    callPomotroidVoid(QStringLiteral("OpenMainWindow"));
}

void PomotroidBackend::openStatsWindow() {
    callPomotroidVoid(QStringLiteral("OpenStatsWindow"));
}

void PomotroidBackend::launchPomotroid() {
    if (m_connected) {
        openMainWindow();
        return;
    }

    // Try common installation paths and local cargo build
    const QString home = QDir::homePath();
    const QString debugPath = home + QStringLiteral("/Projects/pomotroid/src-tauri/target/debug/pomotroid");
    const QString releasePath = home + QStringLiteral("/Projects/pomotroid/src-tauri/target/release/pomotroid");

    if (QFileInfo::exists(releasePath)) {
        if (QProcess::startDetached(releasePath, {})) return;
    }
    if (QFileInfo::exists(debugPath)) {
        if (QProcess::startDetached(debugPath, {})) return;
    }

    if (QProcess::startDetached(QStringLiteral("pomotroid"), {})) return;
    QProcess::startDetached(QStringLiteral("gtk-launch"), {QStringLiteral("pomotroid")});
}

void PomotroidBackend::queryAutocompleteFromDBus() {
    if (!m_connected) {
        fallbackReadSqlite();
        return;
    }

    QDBusConnection bus = QDBusConnection::sessionBus();

    // Query subjects
    QDBusMessage subMsg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetSubjects"));
    auto *subWatcher = new QDBusPendingCallWatcher(bus.asyncCall(subMsg), this);
    connect(subWatcher, &QDBusPendingCallWatcher::finished, this, [this, subWatcher]() {
        QDBusPendingReply<QStringList> reply = *subWatcher;
        subWatcher->deleteLater();
        if (reply.isValid() && !reply.value().isEmpty()) {
            m_cachedSubjects = reply.value();
            emit autocompleteChanged();
        }
    });

    // Query study types
    QDBusMessage typeMsg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetStudyTypes"));
    auto *typeWatcher = new QDBusPendingCallWatcher(bus.asyncCall(typeMsg), this);
    connect(typeWatcher, &QDBusPendingCallWatcher::finished, this, [this, typeWatcher]() {
        QDBusPendingReply<QStringList> reply = *typeWatcher;
        typeWatcher->deleteLater();
        if (reply.isValid() && !reply.value().isEmpty()) {
            m_cachedStudyTypes = reply.value();
            emit autocompleteChanged();
        }
    });

    // Query topics for current subject
    fetchTopicsForSubject(m_subject);
}

void PomotroidBackend::fetchTopicsForSubject(const QString &subject) {
    if (m_connected) {
        QDBusMessage msg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetTopics"));
        msg.setArguments({subject});
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher]() {
            QDBusPendingReply<QStringList> reply = *watcher;
            watcher->deleteLater();
            if (reply.isValid()) {
                m_cachedTopics = reply.value();
                emit autocompleteChanged();
            }
        });
    } else {
        fallbackReadSqlite();
    }
}

void PomotroidBackend::refreshAutocomplete() {
    if (m_connected) {
        queryAutocompleteFromDBus();
    } else {
        fallbackReadSqlite();
    }
}

void PomotroidBackend::fallbackReadSqlite() {
    const QString dbPath = pomotroidDbPath();
    if (!QFileInfo::exists(dbPath)) {
        if (m_cachedStudyTypes.isEmpty()) {
            m_cachedStudyTypes = {
                QStringLiteral("Teoria"),
                QStringLiteral("Exercicio"),
                QStringLiteral("Leitura"),
                QStringLiteral("Revisao"),
                QStringLiteral("FlashCards")
            };
            emit autocompleteChanged();
        }
        return;
    }

    // Read distinct subjects
    {
        QProcess proc;
        proc.start(QStringLiteral("sqlite3"), {
            dbPath,
            QStringLiteral("SELECT DISTINCT name FROM subjects WHERE name != '' UNION SELECT DISTINCT subject FROM rounds WHERE subject IS NOT NULL AND subject != '' UNION SELECT DISTINCT subject FROM study_sessions WHERE subject IS NOT NULL AND subject != '' ORDER BY 1;")
        });
        if (proc.waitForFinished(1000)) {
            const QString out = QString::fromUtf8(proc.readAllStandardOutput());
            const QStringList list = out.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
            if (!list.isEmpty()) {
                m_cachedSubjects = list;
            }
        }
    }

    // Read distinct study types
    {
        QProcess proc;
        proc.start(QStringLiteral("sqlite3"), {
            dbPath,
            QStringLiteral("SELECT DISTINCT study_type FROM rounds WHERE study_type IS NOT NULL AND study_type != '' UNION SELECT DISTINCT study_type FROM study_sessions WHERE study_type IS NOT NULL AND study_type != '' ORDER BY 1;")
        });
        if (proc.waitForFinished(1000)) {
            const QString out = QString::fromUtf8(proc.readAllStandardOutput());
            const QStringList list = out.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
            if (!list.isEmpty()) {
                m_cachedStudyTypes = list;
            }
        }
        if (m_cachedStudyTypes.isEmpty()) {
            m_cachedStudyTypes = {
                QStringLiteral("Teoria"),
                QStringLiteral("Exercicio"),
                QStringLiteral("Leitura"),
                QStringLiteral("Revisao"),
                QStringLiteral("FlashCards")
            };
        }
    }

    // Read distinct topics
    {
        QProcess proc;
        QString sql;
        if (m_subject.trimmed().isEmpty()) {
            sql = QStringLiteral("SELECT DISTINCT subject_topic FROM rounds WHERE subject_topic IS NOT NULL AND subject_topic != '' UNION SELECT DISTINCT subject_topic FROM study_sessions WHERE subject_topic IS NOT NULL AND subject_topic != '' ORDER BY 1;");
        } else {
            QString safeSubject = m_subject;
            safeSubject.replace(QLatin1Char('\''), QStringLiteral("''"));
            sql = QStringLiteral("SELECT DISTINCT subject_topic FROM rounds WHERE subject = '%1' AND subject_topic IS NOT NULL AND subject_topic != '' UNION SELECT DISTINCT subject_topic FROM study_sessions WHERE subject = '%1' AND subject_topic IS NOT NULL AND subject_topic != '' ORDER BY 1;").arg(safeSubject);
        }

        proc.start(QStringLiteral("sqlite3"), {dbPath, sql});
        if (proc.waitForFinished(1000)) {
            const QString out = QString::fromUtf8(proc.readAllStandardOutput());
            const QStringList list = out.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
            m_cachedTopics = list;
        }
    }

    emit autocompleteChanged();
}

void PomotroidBackend::fallbackReadActiveSessionFromSqlite() {
    if (!m_running && !m_paused) {
        return;
    }
    const QString dbPath = pomotroidDbPath();
    if (!QFileInfo::exists(dbPath)) return;

    QProcess proc;
    proc.start(QStringLiteral("sqlite3"), {
        dbPath,
        QStringLiteral("SELECT COALESCE(r.subject, s.subject, ''), COALESCE(r.subject_topic, s.subject_topic, ''), COALESCE(r.study_type, s.study_type, ''), COALESCE(r.notes, s.notes, '') FROM rounds r LEFT JOIN study_sessions s ON r.study_session_id = s.id WHERE r.ended_at IS NULL AND r.completed = 0 ORDER BY r.id DESC LIMIT 1;")
    });
    if (proc.waitForFinished(1000)) {
        const QString out = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
        if (!out.isEmpty()) {
            const QStringList parts = out.split(QLatin1Char('|'));
            if (parts.size() >= 4) {
                const QString s = parts.at(0).trimmed();
                const QString st = parts.at(1).trimmed();
                const QString ty = parts.at(2).trimmed();
                const QString nt = parts.at(3).trimmed();
                if (!s.isEmpty() || !st.isEmpty() || !ty.isEmpty() || !nt.isEmpty()) {
                    bool changed = false;
                    if (m_subject != s) { m_subject = s; changed = true; }
                    if (m_subjectTopic != st) { m_subjectTopic = st; changed = true; }
                    if (m_studyType != ty) { m_studyType = ty; changed = true; }
                    if (m_notes != nt) { m_notes = nt; changed = true; }
                    if (changed) {
                        emit tagsChanged();
                        fetchTopicsForSubject(m_subject);
                    }
                }
            }
        }
    }
}

QVariantMap PomotroidBackend::CalendarEventItem::toMap() const {
    QVariantMap map;
    map[QStringLiteral("id")] = id;
    map[QStringLiteral("name")] = name;
    map[QStringLiteral("subject")] = subject;
    map[QStringLiteral("subject_topic")] = subjectTopic;
    map[QStringLiteral("study_type")] = studyType;
    map[QStringLiteral("notes")] = notes;
    map[QStringLiteral("event_type")] = eventType;
    map[QStringLiteral("start_time")] = startTime;
    map[QStringLiteral("end_time")] = endTime;
    map[QStringLiteral("start_minute")] = startMinute;
    map[QStringLiteral("end_minute")] = endMinute;
    map[QStringLiteral("remaining_seconds")] = remainingSeconds;
    map[QStringLiteral("total_seconds")] = totalSeconds;
    map[QStringLiteral("progress")] = progress;
    map[QStringLiteral("color")] = color;
    return map;
}

PomotroidBackend::CalendarEventItem PomotroidBackend::CalendarEventItem::fromMap(const QVariantMap &map) {
    CalendarEventItem item;
    item.id = unwrapDbusVariant(map.value(QStringLiteral("id"))).toLongLong();
    item.name = unwrapDbusVariant(map.value(QStringLiteral("name"))).toString();
    item.subject = unwrapDbusVariant(map.value(QStringLiteral("subject"))).toString();
    if (item.name.isEmpty()) {
        item.name = item.subject;
    }
    item.subjectTopic = unwrapDbusVariant(map.value(QStringLiteral("subject_topic"))).toString();
    item.studyType = unwrapDbusVariant(map.value(QStringLiteral("study_type"))).toString();
    item.notes = unwrapDbusVariant(map.value(QStringLiteral("notes"))).toString();
    item.eventType = unwrapDbusVariant(map.value(QStringLiteral("event_type"))).toString();
    item.startTime = unwrapDbusVariant(map.value(QStringLiteral("start_time"))).toString();
    item.endTime = unwrapDbusVariant(map.value(QStringLiteral("end_time"))).toString();
    item.startMinute = unwrapDbusVariant(map.value(QStringLiteral("start_minute"))).toInt();
    item.endMinute = unwrapDbusVariant(map.value(QStringLiteral("end_minute"))).toInt();
    item.remainingSeconds = unwrapDbusVariant(map.value(QStringLiteral("remaining_seconds"))).toInt();
    item.totalSeconds = unwrapDbusVariant(map.value(QStringLiteral("total_seconds"))).toInt();
    item.progress = unwrapDbusVariant(map.value(QStringLiteral("progress"))).toDouble();
    item.color = unwrapDbusVariant(map.value(QStringLiteral("color"))).toString();
    return item;
}

QVariantList PomotroidBackend::calendarEvents() const {
    QVariantList list;
    list.reserve(m_calendarEvents.size());
    for (const auto &item : m_calendarEvents) {
        list.append(item.toMap());
    }
    return list;
}

const PomotroidBackend::CalendarEventItem *PomotroidBackend::currentEventItem() const {
    if (!m_hasCalendarEvent || m_calendarEvents.isEmpty()) return nullptr;
    const int idx = qBound(0, m_selectedCalendarEventIndex, m_calendarEvents.size() - 1);
    return &m_calendarEvents.at(idx);
}

QString PomotroidBackend::calendarEventName() const {
    const auto *ev = currentEventItem();
    return ev ? ev->name : QString();
}

QString PomotroidBackend::calendarEventSubject() const {
    const auto *ev = currentEventItem();
    return ev ? ev->subject : QString();
}

QString PomotroidBackend::calendarEventTopic() const {
    const auto *ev = currentEventItem();
    return ev ? ev->subjectTopic : QString();
}

QString PomotroidBackend::calendarEventStudyType() const {
    const auto *ev = currentEventItem();
    return ev ? ev->studyType : QString();
}

QString PomotroidBackend::calendarEventNotes() const {
    const auto *ev = currentEventItem();
    return ev ? ev->notes : QString();
}

QString PomotroidBackend::calendarEventStartTime() const {
    const auto *ev = currentEventItem();
    return ev ? ev->startTime : QString();
}

QString PomotroidBackend::calendarEventEndTime() const {
    const auto *ev = currentEventItem();
    return ev ? ev->endTime : QString();
}

int PomotroidBackend::calendarEventRemainingSeconds() const {
    const auto *ev = currentEventItem();
    return ev ? ev->remainingSeconds : 0;
}

int PomotroidBackend::calendarEventTotalSeconds() const {
    const auto *ev = currentEventItem();
    return ev ? ev->totalSeconds : 0;
}

double PomotroidBackend::calendarEventProgress() const {
    const auto *ev = currentEventItem();
    return ev ? ev->progress : 0.0;
}

QString PomotroidBackend::calendarEventColor() const {
    const auto *ev = currentEventItem();
    return ev ? ev->color : QString();
}

void PomotroidBackend::selectCalendarEvent(int index) {
    if (m_calendarEvents.isEmpty()) return;
    const int clamped = qBound(0, index, m_calendarEvents.size() - 1);
    if (m_selectedCalendarEventIndex != clamped) {
        m_selectedCalendarEventIndex = clamped;
        emit currentCalendarEventChanged();
    }
}

void PomotroidBackend::nextCalendarEvent() {
    if (m_calendarEvents.size() <= 1) return;
    m_selectedCalendarEventIndex = (m_selectedCalendarEventIndex + 1) % m_calendarEvents.size();
    emit currentCalendarEventChanged();
}

void PomotroidBackend::previousCalendarEvent() {
    if (m_calendarEvents.size() <= 1) return;
    m_selectedCalendarEventIndex = (m_selectedCalendarEventIndex - 1 + m_calendarEvents.size()) % m_calendarEvents.size();
    emit currentCalendarEventChanged();
}

void PomotroidBackend::startEventSession(int index) {
    if (index >= 0 && index < m_calendarEvents.size()) {
        m_selectedCalendarEventIndex = index;
    }
    const auto *ev = currentEventItem();
    if (ev) {
        setTags(ev->subject, ev->subjectTopic, ev->studyType, ev->notes);
    }
    startTimer();
}

void PomotroidBackend::startCustomSession() {
    startTimer();
}

void PomotroidBackend::refreshCurrentCalendarEvent() {
    requestCurrentCalendarEvent();
}

void PomotroidBackend::onCurrentCalendarEventChanged(const QVariantMap &eventData) {
    if (eventData.isEmpty()) {
        requestCurrentCalendarEvent();
    } else {
        applyCalendarEventMap(eventData);
    }
}

void PomotroidBackend::updateCalendarEventProgress() {
    if (m_running || m_paused) return;

    if (!m_hasCalendarEvent || m_calendarEvents.isEmpty()) {
        requestCurrentCalendarEvent();
        return;
    }

    const QTime nowTime = QTime::currentTime();
    const int currentMinute = nowTime.hour() * 60 + nowTime.minute();
    const int currentSecond = nowTime.second();

    bool needsRefresh = false;
    for (int i = 0; i < m_calendarEvents.size(); ++i) {
        auto &item = m_calendarEvents[i];
        int effectiveEnd = (item.endMinute <= item.startMinute) ? (item.endMinute + 1440) : item.endMinute;
        if (currentMinute < item.startMinute || currentMinute >= effectiveEnd) {
            needsRefresh = true;
            break;
        }
        item.remainingSeconds = qMax(0, (effectiveEnd - currentMinute) * 60 - currentSecond);
        item.progress = item.totalSeconds > 0 ? qBound(0.0, 1.0 - static_cast<double>(item.remainingSeconds) / static_cast<double>(item.totalSeconds), 1.0) : 0.0;
    }

    if (needsRefresh) {
        requestCurrentCalendarEvent();
    } else {
        emit currentCalendarEventChanged();
    }
}

void PomotroidBackend::requestCurrentCalendarEvent() {
    if (!m_connected) {
        fallbackEvaluateCalendarEvents();
        return;
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetCurrentCalendarEvents"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher]() {
        QDBusPendingReply<QVariantMap> reply = *watcher;
        watcher->deleteLater();
        if (reply.isValid()) {
            applyCalendarEventMap(reply.value());
        } else {
            // Try single event method or fallback
            QDBusMessage singleMsg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetCurrentCalendarEvent"));
            auto *singleWatcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(singleMsg), this);
            connect(singleWatcher, &QDBusPendingCallWatcher::finished, this, [this, singleWatcher]() {
                QDBusPendingReply<QVariantMap> singleReply = *singleWatcher;
                singleWatcher->deleteLater();
                if (singleReply.isValid()) {
                    applyCalendarEventMap(singleReply.value());
                } else {
                    fallbackEvaluateCalendarEvents();
                }
            });
        }
    });
}

void PomotroidBackend::applyCalendarEventMap(const QVariantMap &snap) {
    bool hasEv = unwrapDbusVariant(snap.value(QStringLiteral("has_event"))).toBool();
    QList<CalendarEventItem> parsedList;

    if (hasEv) {
        if (snap.contains(QStringLiteral("events"))) {
            const QVariant rawEvents = unwrapDbusVariant(snap.value(QStringLiteral("events")));
            const QVariantList list = rawEvents.toList();
            for (const QVariant &itemVar : list) {
                const QVariantMap itemMap = unwrapDbusVariant(itemVar).toMap();
                if (!itemMap.isEmpty()) {
                    parsedList.append(CalendarEventItem::fromMap(itemMap));
                }
            }
        }
        if (parsedList.isEmpty()) {
            if (snap.contains(QStringLiteral("primary"))) {
                const QVariantMap prim = unwrapDbusVariant(snap.value(QStringLiteral("primary"))).toMap();
                if (!prim.isEmpty()) {
                    parsedList.append(CalendarEventItem::fromMap(prim));
                }
            } else {
                parsedList.append(CalendarEventItem::fromMap(snap));
            }
        }
    }

    if (parsedList.isEmpty()) {
        if (m_hasCalendarEvent || !m_calendarEvents.isEmpty()) {
            m_hasCalendarEvent = false;
            m_calendarEvents.clear();
            m_selectedCalendarEventIndex = 0;
            emit currentCalendarEventChanged();
        }
        return;
    }

    m_hasCalendarEvent = true;
    m_calendarEvents = parsedList;
    if (m_selectedCalendarEventIndex >= m_calendarEvents.size()) {
        m_selectedCalendarEventIndex = 0;
    }
    emit currentCalendarEventChanged();
}

void PomotroidBackend::fallbackEvaluateCalendarEvents() {
    if (m_connected) {
        QDBusMessage blocksMsg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetTodayScheduledBlocks"));
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(blocksMsg), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher]() {
            QDBusPendingReply<QString> reply = *watcher;
            watcher->deleteLater();
            const QString blocksJson = reply.isValid() ? reply.value() : QString();

            QDBusMessage evMsg = QDBusMessage::createMethodCall(kServiceName, kObjectPath, kInterfaceName, QStringLiteral("GetSubjectEvents"));
            auto *evWatcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(evMsg), this);
            connect(evWatcher, &QDBusPendingCallWatcher::finished, this, [this, evWatcher, blocksJson]() {
                QDBusPendingReply<QString> evReply = *evWatcher;
                evWatcher->deleteLater();
                const QString evJson = evReply.isValid() ? evReply.value() : QString();
                evaluateCalendarEventsFromJson(blocksJson, evJson);
            });
        });
    } else {
        const QString dbPath = pomotroidDbPath();
        if (!QFileInfo::exists(dbPath)) {
            if (m_hasCalendarEvent) {
                m_hasCalendarEvent = false;
                m_calendarEvents.clear();
                m_selectedCalendarEventIndex = 0;
                emit currentCalendarEventChanged();
            }
            return;
        }

        const int todayDow = (QDate::currentDate().dayOfWeek() - 1);
        const QString todayYmd = QDate::currentDate().toString(QStringLiteral("yyyy-MM-dd"));

        QString blocksJson;
        {
            QProcess proc;
            proc.start(QStringLiteral("sqlite3"), {
                dbPath,
                QStringLiteral("SELECT json_group_array(json_object('id', id, 'subject', subject, 'day_of_week', day_of_week, 'start_minute', start_minute, 'end_minute', end_minute, 'subject_topic', subject_topic, 'study_type', study_type, 'notes', round_tags, 'is_exception', is_exception)) FROM scheduled_blocks WHERE day_of_week = %1;").arg(todayDow)
            });
            if (proc.waitForFinished(1000)) {
                blocksJson = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
            }
        }

        QString evJson;
        {
            QProcess proc;
            proc.start(QStringLiteral("sqlite3"), {
                dbPath,
                QStringLiteral("SELECT json_group_array(json_object('id', id, 'subject', subject, 'name', name, 'event_type', event_type, 'event_date', event_date, 'event_time', event_time, 'end_time', end_time, 'is_all_day', is_all_day, 'is_completed', is_completed, 'notes', notes)) FROM subject_events WHERE event_date = '%1' AND is_completed = 0;").arg(todayYmd)
            });
            if (proc.waitForFinished(1000)) {
                evJson = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
            }
        }

        evaluateCalendarEventsFromJson(blocksJson, evJson);
    }
}

void PomotroidBackend::evaluateCalendarEventsFromJson(const QString &blocksJson, const QString &evJson) {
    const QTime nowTime = QTime::currentTime();
    const int currentMinute = nowTime.hour() * 60 + nowTime.minute();
    const int currentSecond = nowTime.second();
    const QDate today = QDate::currentDate();
    const int todayDow = (today.dayOfWeek() - 1);
    const QString todayYmd = today.toString(QStringLiteral("yyyy-MM-dd"));

    QList<CalendarEventItem> activeEvents;

    auto formatMin = [](int min) -> QString {
        int m = (min % 1440 + 1440) % 1440;
        int h = m / 60;
        int remM = m % 60;
        return QStringLiteral("%1:%2")
            .arg(h, 2, 10, QLatin1Char('0'))
            .arg(remM, 2, 10, QLatin1Char('0'));
    };

    auto parseTimeToMin = [](const QString &t) -> int {
        if (t.trimmed().isEmpty()) return -1;
        const QStringList parts = t.split(QLatin1Char(':'));
        if (parts.size() >= 2) {
            return parts[0].toInt() * 60 + parts[1].toInt();
        }
        return -1;
    };

    // 1. Process Subject Events
    if (!evJson.isEmpty()) {
        const QJsonDocument doc = QJsonDocument::fromJson(evJson.toUtf8());
        if (doc.isArray()) {
            const QJsonArray arr = doc.array();
            for (const QJsonValue &val : arr) {
                if (!val.isObject()) continue;
                const QJsonObject obj = val.toObject();
                if (obj.value(QStringLiteral("is_completed")).toBool()) continue;
                if (obj.value(QStringLiteral("event_date")).toString() != todayYmd) continue;

                const bool isAllDay = obj.value(QStringLiteral("is_all_day")).toBool();
                int sMin = 0;
                int eMin = 1440;

                if (!isAllDay) {
                    const QString sTime = obj.value(QStringLiteral("event_time")).toString();
                    const QString eTime = obj.value(QStringLiteral("end_time")).toString();
                    sMin = parseTimeToMin(sTime);
                    eMin = parseTimeToMin(eTime);
                    if (sMin < 0) sMin = 0;
                    if (eMin < 0 || eMin <= sMin) eMin = sMin + 60;
                }

                int effectiveEnd = (eMin <= sMin) ? (eMin + 1440) : eMin;
                if (currentMinute >= sMin && currentMinute < effectiveEnd) {
                    CalendarEventItem item;
                    item.id = obj.value(QStringLiteral("id")).toInteger();
                    item.name = obj.value(QStringLiteral("name")).toString();
                    item.subject = obj.value(QStringLiteral("subject")).toString();
                    if (item.name.isEmpty()) item.name = item.subject;
                    item.eventType = obj.value(QStringLiteral("event_type")).toString();
                    if (item.eventType.isEmpty()) item.eventType = QStringLiteral("event");
                    item.notes = obj.value(QStringLiteral("notes")).toString();
                    item.startMinute = sMin;
                    item.endMinute = eMin;
                    item.startTime = formatMin(sMin);
                    item.endTime = formatMin(eMin);
                    item.totalSeconds = (effectiveEnd - sMin) * 60;
                    item.remainingSeconds = qMax(0, (effectiveEnd - currentMinute) * 60 - currentSecond);
                    item.progress = item.totalSeconds > 0 ? qBound(0.0, 1.0 - static_cast<double>(item.remainingSeconds) / static_cast<double>(item.totalSeconds), 1.0) : 0.0;
                    activeEvents.append(item);
                }
            }
        }
    }

    // 2. Process Scheduled Blocks
    if (!blocksJson.isEmpty()) {
        const QJsonDocument doc = QJsonDocument::fromJson(blocksJson.toUtf8());
        if (doc.isArray()) {
            const QJsonArray arr = doc.array();
            for (const QJsonValue &val : arr) {
                if (!val.isObject()) continue;
                const QJsonObject obj = val.toObject();
                int dow = obj.value(QStringLiteral("day_of_week")).toInt();
                if (dow != todayDow) continue;

                int sMin = obj.value(QStringLiteral("start_minute")).toInt();
                int eMin = obj.value(QStringLiteral("end_minute")).toInt();
                int effectiveEnd = (eMin <= sMin) ? (eMin + 1440) : eMin;

                if (currentMinute >= sMin && currentMinute < effectiveEnd) {
                    CalendarEventItem item;
                    item.id = obj.value(QStringLiteral("id")).toInteger();
                    item.subject = obj.value(QStringLiteral("subject")).toString();
                    item.name = item.subject;
                    item.subjectTopic = obj.value(QStringLiteral("subject_topic")).toString();
                    item.studyType = obj.value(QStringLiteral("study_type")).toString();
                    item.notes = obj.value(QStringLiteral("notes")).toString();
                    item.eventType = obj.value(QStringLiteral("is_exception")).toBool() ? QStringLiteral("exception") : QStringLiteral("block");
                    item.startMinute = sMin;
                    item.endMinute = eMin;
                    item.startTime = formatMin(sMin);
                    item.endTime = formatMin(eMin);
                    item.totalSeconds = (effectiveEnd - sMin) * 60;
                    item.remainingSeconds = qMax(0, (effectiveEnd - currentMinute) * 60 - currentSecond);
                    item.progress = item.totalSeconds > 0 ? qBound(0.0, 1.0 - static_cast<double>(item.remainingSeconds) / static_cast<double>(item.totalSeconds), 1.0) : 0.0;
                    activeEvents.append(item);
                }
            }
        }
    }

    // 3. Priority Sort for Overlapping Events
    std::sort(activeEvents.begin(), activeEvents.end(), [](const CalendarEventItem &a, const CalendarEventItem &b) {
        auto typeWeight = [](const QString &t) {
            if (t == QStringLiteral("exam")) return 10;
            if (t == QStringLiteral("quiz")) return 9;
            if (t == QStringLiteral("assignment")) return 8;
            if (t == QStringLiteral("exception")) return 7;
            if (t == QStringLiteral("block")) return 5;
            return 1;
        };
        int wA = typeWeight(a.eventType);
        int wB = typeWeight(b.eventType);
        if (wA != wB) return wA > wB;
        if (a.remainingSeconds != b.remainingSeconds) return a.remainingSeconds < b.remainingSeconds;
        return a.id < b.id;
    });

    QVariantMap result;
    if (activeEvents.isEmpty()) {
        result[QStringLiteral("has_event")] = false;
        result[QStringLiteral("count")] = 0;
        result[QStringLiteral("events")] = QVariantList();
    } else {
        result[QStringLiteral("has_event")] = true;
        result[QStringLiteral("count")] = activeEvents.size();
        QVariantList list;
        for (const auto &item : activeEvents) {
            list.append(item.toMap());
        }
        result[QStringLiteral("events")] = list;
        result[QStringLiteral("primary")] = activeEvents.first().toMap();
    }

    applyCalendarEventMap(result);
}
