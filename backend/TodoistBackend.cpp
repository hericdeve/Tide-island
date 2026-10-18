#include "TodoistBackend.h"

#include <QDebug>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>

static QString findTdPath()
{
    const QString overridePath = qEnvironmentVariable("TIDE_ISLAND_TODOIST_TD_PATH");
    if (!overridePath.isEmpty()) {
        if (overridePath == QLatin1String("none") || overridePath == QLatin1String("disabled"))
            return QString();
        if (QFileInfo::exists(overridePath))
            return overridePath;
    }

    QString found = QStandardPaths::findExecutable(QStringLiteral("td"));
    if (!found.isEmpty())
        return found;

    const QString home = QDir::homePath();
    const QStringList candidates = {
        home + QStringLiteral("/.npm-global/bin/td"),
        home + QStringLiteral("/.local/bin/td"),
        home + QStringLiteral("/.nvm/versions/node/current/bin/td"),
        QStringLiteral("/usr/local/bin/td"),
        QStringLiteral("/usr/bin/td")
    };

    for (const QString &c : candidates) {
        if (QFileInfo::exists(c) && QFileInfo(c).isExecutable())
            return c;
    }
    return QString();
}

static QString colorNameToHex(const QString &colorName)
{
    const QString c = colorName.toLower().trimmed();
    if (c == QLatin1String("charcoal") || c == QLatin1String("grey") || c == QLatin1String("gray"))
        return QStringLiteral("#808080");
    if (c == QLatin1String("mint_green") || c == QLatin1String("mint"))
        return QStringLiteral("#2ecc71");
    if (c == QLatin1String("grape") || c == QLatin1String("purple"))
        return QStringLiteral("#8e44ad");
    if (c == QLatin1String("light_blue") || c == QLatin1String("sky_blue"))
        return QStringLiteral("#3498db");
    if (c == QLatin1String("red") || c == QLatin1String("berry_red"))
        return QStringLiteral("#de4c4a");
    if (c == QLatin1String("orange"))
        return QStringLiteral("#f2994a");
    if (c == QLatin1String("yellow"))
        return QStringLiteral("#f1c40f");
    if (c == QLatin1String("green"))
        return QStringLiteral("#27ae60");
    if (c == QLatin1String("blue"))
        return QStringLiteral("#2980b9");
    if (c == QLatin1String("teal"))
        return QStringLiteral("#1abc9c");
    if (c == QLatin1String("lavender"))
        return QStringLiteral("#9b59b6");
    if (c == QLatin1String("magenta") || c == QLatin1String("pink"))
        return QStringLiteral("#e91e63");
    if (c == QLatin1String("salmon"))
        return QStringLiteral("#ff7675");
    if (c == QLatin1String("taupe"))
        return QStringLiteral("#b2bec3");
    return QStringLiteral("#3498db");
}

TodoistBackend::TodoistBackend(QObject *parent)
    : QObject(parent)
{
    m_cliExecutable = findTdPath();

    checkCliAvailability();

    connect(&m_pollTimer, &QTimer::timeout, this, &TodoistBackend::refresh);
    m_pollTimer.start(60000); // Poll every 60 seconds
}

TodoistBackend::~TodoistBackend()
{
    m_pollTimer.stop();
    m_jobQueue.clear();
    if (m_activeProcess) {
        m_activeProcess->disconnect(this);
        if (m_activeProcess->state() != QProcess::NotRunning) {
            m_activeProcess->kill();
            m_activeProcess->waitForFinished(1000);
        }
        delete m_activeProcess;
        m_activeProcess = nullptr;
    }
}

void TodoistBackend::checkCliAvailability()
{
    if (m_cliExecutable.isEmpty()) {
        m_cliExecutable = findTdPath();
    }

    if (m_cliExecutable.isEmpty()) {
        m_ready = false;
        m_lastError = QStringLiteral("Todoist CLI (td) executable not found");
        emit readyChanged();
        emit errorOccurred(m_lastError);
        return;
    }

    runCommand({QStringLiteral("auth"), QStringLiteral("status")}, [this](int exitCode, const QByteArray &out, const QByteArray &err) {
        if (exitCode == 0) {
            m_ready = true;
            emit readyChanged();

            const QString outputStr = QString::fromUtf8(out);
            const QStringList lines = outputStr.split(QLatin1Char('\n'));
            for (const QString &line : lines) {
                if (line.contains(QStringLiteral("Email:"))) {
                    m_authUser = line.section(QStringLiteral("Email:"), 1, 1).trimmed();
                    emit authUserChanged();
                    break;
                }
            }

            refresh();
        } else {
            m_ready = false;
            m_lastError = QString::fromUtf8(err).trimmed();
            if (m_lastError.isEmpty())
                m_lastError = QStringLiteral("Todoist CLI not authenticated");
            emit readyChanged();
            emit errorOccurred(m_lastError);
        }
    });
}
QString TodoistBackend::currentProjectName() const
{
    if (m_currentFilter.startsWith(QLatin1String("project:"))) {
        return resolveProjectName(m_currentFilter.mid(8));
    }
    return QString();
}

QString TodoistBackend::currentProjectColor() const
{
    if (m_currentFilter.startsWith(QLatin1String("project:"))) {
        return resolveProjectColor(m_currentFilter.mid(8));
    }
    return QStringLiteral("#808080");
}


void TodoistBackend::runCommand(const QStringList &args,
                                std::function<void(int exitCode, const QByteArray &out, const QByteArray &err)> callback,
                                bool priority)
{
    if (m_cliExecutable.isEmpty()) {
        m_cliExecutable = findTdPath();
    }
    if (m_cliExecutable.isEmpty()) {
        if (callback) callback(-1, QByteArray(), "CLI not found");
        return;
    }

    if (priority) {
        m_jobQueue.prepend({args, callback});
    } else {
        m_jobQueue.enqueue({args, callback});
    }

    emit syncingChanged();

    if (!m_activeProcess) {
        processNextJob();
    }
}

void TodoistBackend::cancelPendingFilterFetches()
{
    QQueue<CommandJob> kept;
    while (!m_jobQueue.isEmpty()) {
        CommandJob job = m_jobQueue.dequeue();
        bool isFilterJob = false;
        if (!job.args.isEmpty()) {
            const QString &first = job.args.at(0);
            if (first == QLatin1String("today") || first == QLatin1String("upcoming") || first == QLatin1String("inbox")) {
                isFilterJob = true;
            } else if (first == QLatin1String("task") && job.args.contains(QLatin1String("list"))) {
                isFilterJob = true;
            }
        }
        if (!isFilterJob) {
            kept.enqueue(job);
        }
    }
    m_jobQueue = kept;
}

void TodoistBackend::updateLoadingState()
{
    const bool shouldBeLoading = m_pendingFilterFetches.contains(m_currentFilter)
                                 && !m_tasksCache.contains(m_currentFilter);

    if (m_loading != shouldBeLoading) {
        m_loading = shouldBeLoading;
        emit loadingChanged();
    }
}

void TodoistBackend::processNextJob()
{
    if (m_jobQueue.isEmpty()) {
        emit syncingChanged();
        updateLoadingState();
        return;
    }

    CommandJob job = m_jobQueue.dequeue();
    emit syncingChanged();

    QProcess *proc = new QProcess(this);
    proc->setProgram(m_cliExecutable);
    proc->setArguments(job.args);
    m_activeProcess = proc;

    connect(proc, &QProcess::finished, this, [this, proc, job](int exitCode, QProcess::ExitStatus) {
        const QByteArray out = proc->readAllStandardOutput();
        const QByteArray err = proc->readAllStandardError();
        if (m_activeProcess == proc) {
            m_activeProcess = nullptr;
        }
        proc->deleteLater();

        if (job.callback) {
            job.callback(exitCode, out, err);
        }

        processNextJob();
    });

    proc->start();
}

void TodoistBackend::refresh()
{
    if (!m_ready) {
        checkCliAvailability();
        return;
    }

    fetchProjects();
    fetchLabels();
    fetchStats();
    fetchGlobalCounts();
    fetchAllTasks();
    fetchTasksForCurrentFilter(false);
}

void TodoistBackend::setCurrentFilter(const QString &filter)
{
    if (m_currentFilter == filter)
        return;

    m_currentFilter = filter;
    emit currentFilterChanged();

    if (filter == QLatin1String("projects") || filter == QLatin1String("stats")) {
        updateLoadingState();
        return;
    }

    // 1. Instant Cache Check
    if (m_tasksCache.contains(filter)) {
        m_tasks = m_tasksCache.value(filter);
        emit tasksChanged();
    } else if (filter.startsWith(QLatin1String("project:"))) {
        const QString projId = filter.mid(8);
        QVariantList projTasks;
        for (const auto &tv : m_allTasks) {
            if (tv.value(QStringLiteral("projectId")).toString() == projId) {
                projTasks.append(tv);
            }
        }
        if (!projTasks.isEmpty() || !m_allTasks.isEmpty()) {
            m_tasksCache[filter] = projTasks;
            m_tasks = projTasks;
            emit tasksChanged();
        } else {
            m_tasks.clear();
            emit tasksChanged();
        }
    } else {
        m_tasks.clear();
        emit tasksChanged();
    }

    updateLoadingState();

    // 2. Background revalidation
    fetchTasksForCurrentFilter(true);
}

void TodoistBackend::fetchProjects()
{
    runCommand({QStringLiteral("project"), QStringLiteral("list"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        QVariantList list;
        m_projectIdToName.clear();
        m_projectIdToColor.clear();

        for (const QJsonValue &val : arr) {
            const QJsonObject obj = val.toObject();
            const QString id = obj.value(QStringLiteral("id")).toString();
            const QString name = obj.value(QStringLiteral("name")).toString();
            const QString color = obj.value(QStringLiteral("color")).toString();
            const bool isFav = obj.value(QStringLiteral("isFavorite")).toBool();
            const QString url = obj.value(QStringLiteral("url")).toString();

            m_projectIdToName[id] = name;
            m_projectIdToColor[id] = colorNameToHex(color);

            QVariantMap p;
            p[QStringLiteral("id")] = id;
            p[QStringLiteral("name")] = name;
            p[QStringLiteral("color")] = color;
            p[QStringLiteral("colorHex")] = colorNameToHex(color);
            p[QStringLiteral("isFavorite")] = isFav;
            p[QStringLiteral("url")] = url;
            list.append(p);
        }

        m_projects = list;
        emit projectsChanged();

        for (const QVariant &pv : m_projects) {
            const QString pId = pv.toMap().value(QStringLiteral("id")).toString();
            const QString projKey = QStringLiteral("project:") + pId;
            if (!m_tasksCache.contains(projKey)) {
                QVariantList projTasks;
                for (const auto &tv : m_allTasks) {
                    if (tv.value(QStringLiteral("projectId")).toString() == pId) {
                        projTasks.append(tv);
                    }
                }
                m_tasksCache[projKey] = projTasks;
            }
        }
    });
}

void TodoistBackend::fetchLabels()
{
    runCommand({QStringLiteral("label"), QStringLiteral("list"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        QVariantList list;

        for (const QJsonValue &val : arr) {
            const QJsonObject obj = val.toObject();
            QVariantMap l;
            l[QStringLiteral("id")] = obj.value(QStringLiteral("id")).toString();
            l[QStringLiteral("name")] = obj.value(QStringLiteral("name")).toString();
            l[QStringLiteral("color")] = obj.value(QStringLiteral("color")).toString();
            l[QStringLiteral("colorHex")] = colorNameToHex(obj.value(QStringLiteral("color")).toString());
            list.append(l);
        }

        m_labels = list;
        emit labelsChanged();
    });
}

void TodoistBackend::fetchStats()
{
    runCommand({QStringLiteral("stats"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonObject rootObj = doc.object();
        QVariantMap s;
        s[QStringLiteral("karma")] = rootObj.value(QStringLiteral("karma")).toInt();
        s[QStringLiteral("karmaTrend")] = rootObj.value(QStringLiteral("karmaTrend")).toString();
        s[QStringLiteral("completedCount")] = rootObj.value(QStringLiteral("completedCount")).toInt();

        const QJsonObject goals = rootObj.value(QStringLiteral("goals")).toObject();
        s[QStringLiteral("dailyGoal")] = goals.value(QStringLiteral("dailyGoal")).toInt(5);
        s[QStringLiteral("weeklyGoal")] = goals.value(QStringLiteral("weeklyGoal")).toInt(30);

        const QJsonObject dailyStreak = goals.value(QStringLiteral("currentDailyStreak")).toObject();
        s[QStringLiteral("dailyStreakCount")] = dailyStreak.value(QStringLiteral("count")).toInt();

        m_stats = s;
        emit statsChanged();
    });
}

void TodoistBackend::fetchGlobalCounts()
{
    runCommand({QStringLiteral("today"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        int todayC = 0;
        int overdueC = 0;
        const QString todayStr = QDate::currentDate().toString(Qt::ISODate);

        for (const QJsonValue &val : arr) {
            const QJsonObject obj = val.toObject();
            const QJsonObject due = obj.value(QStringLiteral("due")).toObject();
            const QString dueDate = due.value(QStringLiteral("date")).toString();
            if (!dueDate.isEmpty() && dueDate < todayStr) {
                overdueC++;
            } else {
                todayC++;
            }
        }

        m_todayCount = todayC;
        m_overdueCount = overdueC;
        emit countsChanged();
    });

    runCommand({QStringLiteral("upcoming"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        m_upcomingCount = arr.size();
        emit countsChanged();
    });

    runCommand({QStringLiteral("inbox"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        m_inboxCount = arr.size();
        emit countsChanged();
    });
}
void TodoistBackend::fetchAllTasks()
{
    runCommand({QStringLiteral("task"), QStringLiteral("list"), QStringLiteral("--json")},
               [this](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        QList<QVariantMap> allList;
        QHash<QString, QVariantList> projectBuckets;

        for (const QJsonValue &val : arr) {
            if (!val.isObject()) continue;
            const QVariantMap task = parseTaskObject(val.toObject());
            allList.append(task);
            const QString pId = task.value(QStringLiteral("projectId")).toString();
            if (!pId.isEmpty()) {
                projectBuckets[pId].append(task);
            }
        }

        m_allTasks = allList;

        // Pre-populate project caches
        for (auto it = projectBuckets.begin(); it != projectBuckets.end(); ++it) {
            const QString projKey = QStringLiteral("project:") + it.key();
            m_tasksCache[projKey] = it.value();
            if (m_currentFilter == projKey) {
                m_tasks = it.value();
                emit tasksChanged();
            }
        }

        for (const QVariant &pv : m_projects) {
            const QString pId = pv.toMap().value(QStringLiteral("id")).toString();
            const QString projKey = QStringLiteral("project:") + pId;
            if (!m_tasksCache.contains(projKey)) {
                m_tasksCache[projKey] = QVariantList();
                if (m_currentFilter == projKey) {
                    m_tasks = QVariantList();
                    emit tasksChanged();
                }
            }
        }

        updateLoadingState();
    });
}


void TodoistBackend::fetchTasksForCurrentFilter(bool priority)
{
    if (m_currentFilter == QLatin1String("projects") || m_currentFilter == QLatin1String("stats")) {
        return;
    }

    QStringList args;
    if (m_currentFilter == QLatin1String("today")) {
        args = {QStringLiteral("today"), QStringLiteral("--json")};
    } else if (m_currentFilter == QLatin1String("upcoming")) {
        args = {QStringLiteral("upcoming"), QStringLiteral("--json")};
    } else if (m_currentFilter == QLatin1String("inbox")) {
        args = {QStringLiteral("inbox"), QStringLiteral("--json")};
    } else if (m_currentFilter == QLatin1String("completed")) {
        args = {QStringLiteral("completed"), QStringLiteral("list"), QStringLiteral("--json"), QStringLiteral("--limit"), QStringLiteral("50")};
    } else if (m_currentFilter.startsWith(QLatin1String("project:"))) {
        const QString projId = m_currentFilter.mid(8);
        args = {QStringLiteral("task"), QStringLiteral("list"), QStringLiteral("--project"), projId, QStringLiteral("--json")};
    } else if (m_currentFilter.startsWith(QLatin1String("label:"))) {
        const QString labelName = m_currentFilter.mid(6);
        args = {QStringLiteral("task"), QStringLiteral("list"), QStringLiteral("--filter"), QStringLiteral("@%1").arg(labelName), QStringLiteral("--json")};
    } else {
        args = {QStringLiteral("today"), QStringLiteral("--json")};
    }

    const QString requestedFilter = m_currentFilter;
    m_pendingFilterFetches.insert(requestedFilter);
    updateLoadingState();

    if (priority) {
        cancelPendingFilterFetches();
    }

    runCommand(args, [this, requestedFilter](int exitCode, const QByteArray &out, const QByteArray &err) {
        if (exitCode != 0) {
            m_pendingFilterFetches.remove(requestedFilter);
            updateLoadingState();
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
            return;
        }

        parseTasksJson(out, requestedFilter);
    }, priority);
}

void TodoistBackend::parseTasksJson(const QByteArray &jsonBytes, const QString &filterKey)
{
    const QJsonDocument doc = QJsonDocument::fromJson(jsonBytes);
    if (!doc.isObject()) {
        m_pendingFilterFetches.remove(filterKey);
        updateLoadingState();
        return;
    }

    const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
    QVariantList list;

    for (const QJsonValue &val : arr) {
        if (!val.isObject()) continue;
        list.append(parseTaskObject(val.toObject()));
    }

    if (!filterKey.isEmpty()) {
        m_tasksCache[filterKey] = list;
    }

    if (m_currentFilter == filterKey) {
        m_tasks = list;
        emit tasksChanged();
    }

    m_pendingFilterFetches.remove(filterKey);
    updateLoadingState();
}

QVariantMap TodoistBackend::parseTaskObject(const QJsonObject &obj) const
{
    QVariantMap t;
    const QString id = obj.value(QStringLiteral("id")).toString();
    const QString content = obj.value(QStringLiteral("content")).toString();
    const QString description = obj.value(QStringLiteral("description")).toString();
    const int priority = obj.value(QStringLiteral("priority")).toInt(1);
    const QString projId = obj.value(QStringLiteral("projectId")).toString();
    const QString sectionId = obj.value(QStringLiteral("sectionId")).toString();
    const QString url = obj.value(QStringLiteral("url")).toString();

    const QJsonObject dueObj = obj.value(QStringLiteral("due")).toObject();
    const QString dueDate = dueObj.value(QStringLiteral("date")).toString();
    const QString dueString = dueObj.value(QStringLiteral("string")).toString();
    const bool isRecurring = dueObj.value(QStringLiteral("isRecurring")).toBool();

    const QString todayStr = QDate::currentDate().toString(Qt::ISODate);
    const bool isOverdue = !dueDate.isEmpty() && dueDate < todayStr;

    QString priorityText = QStringLiteral("p4");
    QString priorityColor = QStringLiteral("#808080");
    if (priority == 4) {
        priorityText = QStringLiteral("p1");
        priorityColor = QStringLiteral("#de4c4a"); // Red / Urgent
    } else if (priority == 3) {
        priorityText = QStringLiteral("p2");
        priorityColor = QStringLiteral("#f2994a"); // Orange / High
    } else if (priority == 2) {
        priorityText = QStringLiteral("p3");
        priorityColor = QStringLiteral("#4073d6"); // Blue / Medium
    }

    QStringList labels;
    const QJsonArray labelsArr = obj.value(QStringLiteral("labels")).toArray();
    for (const QJsonValue &lv : labelsArr) {
        labels.append(lv.toString());
    }

    t[QStringLiteral("id")] = id;
    t[QStringLiteral("content")] = content;
    t[QStringLiteral("description")] = description;
    t[QStringLiteral("priority")] = priority;
    t[QStringLiteral("priorityText")] = priorityText;
    t[QStringLiteral("priorityColor")] = priorityColor;
    t[QStringLiteral("dueDate")] = dueDate;
    t[QStringLiteral("dueString")] = dueString;
    t[QStringLiteral("isRecurring")] = isRecurring;
    t[QStringLiteral("isOverdue")] = isOverdue;
    t[QStringLiteral("projectId")] = projId;
    t[QStringLiteral("projectName")] = resolveProjectName(projId);
    t[QStringLiteral("projectColor")] = resolveProjectColor(projId);
    t[QStringLiteral("sectionId")] = sectionId;
    t[QStringLiteral("labels")] = labels;
    t[QStringLiteral("url")] = url;
    t[QStringLiteral("completed")] = (m_currentFilter == QLatin1String("completed"));

    return t;
}

QString TodoistBackend::resolveProjectName(const QString &projectId) const
{
    return m_projectIdToName.value(projectId, QStringLiteral("Inbox"));
}

QString TodoistBackend::resolveProjectColor(const QString &projectId) const
{
    return m_projectIdToColor.value(projectId, QStringLiteral("#808080"));
}

void TodoistBackend::quickAdd(const QString &text)
{
    const QString trimmed = text.trimmed();
    if (trimmed.isEmpty()) return;

    runCommand({QStringLiteral("task"), QStringLiteral("qa"), trimmed, QStringLiteral("--json")},
               [this, trimmed](int exitCode, const QByteArray &out, const QByteArray &err) {
        if (exitCode == 0) {
            emit taskAdded(QString(), trimmed);
            refresh();
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::addTask(const QString &content,
                             const QString &due,
                             int priority,
                             const QString &projectId,
                             const QString &description,
                             const QStringList &labels)
{
    const QString trimmed = content.trimmed();
    if (trimmed.isEmpty()) return;

    QStringList args = {QStringLiteral("task"), QStringLiteral("add"), trimmed};

    if (!due.trimmed().isEmpty()) {
        args << QStringLiteral("--due") << due.trimmed();
    }

    if (priority >= 1 && priority <= 4) {
        const QString pFlag = QStringLiteral("p%1").arg(5 - priority); // 4->p1, 3->p2, 2->p3, 1->p4
        args << QStringLiteral("--priority") << pFlag;
    }

    if (!projectId.trimmed().isEmpty()) {
        args << QStringLiteral("--project") << projectId.trimmed();
    }

    if (!description.trimmed().isEmpty()) {
        args << QStringLiteral("--description") << description.trimmed();
    }

    if (!labels.isEmpty()) {
        args << QStringLiteral("--labels") << labels.join(QLatin1Char(','));
    }

    args << QStringLiteral("--json");

    runCommand(args, [this, trimmed](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            emit taskAdded(QString(), trimmed);
            refresh();
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::completeTask(const QString &taskId)
{
    if (taskId.isEmpty()) return;

    QString taskTitle;
    for (int i = 0; i < m_tasks.size(); ++i) {
        QVariantMap t = m_tasks.at(i).toMap();
        if (t.value(QStringLiteral("id")).toString() == taskId) {
            taskTitle = t.value(QStringLiteral("content")).toString();
            m_tasks.removeAt(i);
            emit tasksChanged();
            break;
        }
    }
    // Also remove from m_tasksCache
    for (auto it = m_tasksCache.begin(); it != m_tasksCache.end(); ++it) {
        QVariantList &list = it.value();
        for (int i = 0; i < list.size(); ++i) {
            if (list.at(i).toMap().value(QStringLiteral("id")).toString() == taskId) {
                list.removeAt(i);
                break;
            }
        }
    }

    for (int i = 0; i < m_allTasks.size(); ++i) {
        if (m_allTasks.at(i).value(QStringLiteral("id")).toString() == taskId) {
            m_allTasks.removeAt(i);
            break;
        }
    }

    emit taskCompleted(taskId, taskTitle);

    runCommand({QStringLiteral("task"), QStringLiteral("complete"), taskId},
               [this](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode != 0) {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
            refresh();
        } else {
            fetchStats();
            fetchGlobalCounts();
        }
    });
}

void TodoistBackend::uncompleteTask(const QString &taskId)
{
    if (taskId.isEmpty()) return;

    runCommand({QStringLiteral("task"), QStringLiteral("uncomplete"), QStringLiteral("id:%1").arg(taskId)},
               [this](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            refresh();
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::deleteTask(const QString &taskId)
{
    if (taskId.isEmpty()) return;

    for (int i = 0; i < m_tasks.size(); ++i) {
        QVariantMap t = m_tasks.at(i).toMap();
        if (t.value(QStringLiteral("id")).toString() == taskId) {
            m_tasks.removeAt(i);
            emit tasksChanged();
            break;
        }
    }
    for (auto it = m_tasksCache.begin(); it != m_tasksCache.end(); ++it) {
        QVariantList &list = it.value();
        for (int i = 0; i < list.size(); ++i) {
            if (list.at(i).toMap().value(QStringLiteral("id")).toString() == taskId) {
                list.removeAt(i);
                break;
            }
        }
    }

    for (int i = 0; i < m_allTasks.size(); ++i) {
        if (m_allTasks.at(i).value(QStringLiteral("id")).toString() == taskId) {
            m_allTasks.removeAt(i);
            break;
        }
    }

    if (m_inspectedTaskId == taskId) {
        closeInspection();
    }

    runCommand({QStringLiteral("task"), QStringLiteral("delete"), taskId},
               [this](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode != 0) {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
            refresh();
        } else {
            fetchGlobalCounts();
        }
    });
}

void TodoistBackend::updateTask(const QString &taskId,
                                const QString &content,
                                const QString &due,
                                int priority,
                                const QString &description)
{
    if (taskId.isEmpty()) return;

    QStringList args = {QStringLiteral("task"), QStringLiteral("update"), taskId};

    if (!content.trimmed().isEmpty()) {
        args << QStringLiteral("--content") << content.trimmed();
    }
    if (!due.trimmed().isEmpty()) {
        if (due == QLatin1String("none") || due == QLatin1String("no date")) {
            args << QStringLiteral("--no-due");
        } else {
            args << QStringLiteral("--due") << due.trimmed();
        }
    }
    if (priority >= 1 && priority <= 4) {
        const QString pFlag = QStringLiteral("p%1").arg(5 - priority);
        args << QStringLiteral("--priority") << pFlag;
    }
    if (!description.isEmpty()) {
        args << QStringLiteral("--description") << description;
    }

    args << QStringLiteral("--json");

    runCommand(args, [this, taskId](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            refresh();
            if (m_inspectedTaskId == taskId) {
                inspectTask(taskId);
            }
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::rescheduleTask(const QString &taskId, const QString &date)
{
    if (taskId.isEmpty() || date.isEmpty()) return;

    runCommand({QStringLiteral("task"), QStringLiteral("reschedule"), taskId, date},
               [this](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            refresh();
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::inspectTask(const QString &taskId)
{
    if (taskId.isEmpty()) {
        closeInspection();
        return;
    }

    m_inspectedTaskId = taskId;
    emit inspectedTaskIdChanged();

    for (const QVariant &item : m_tasks) {
        const QVariantMap m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == taskId) {
            m_inspectedTask = m;
            emit inspectedTaskChanged();
            break;
        }
    }

    runCommand({QStringLiteral("comment"), QStringLiteral("list"), taskId, QStringLiteral("--json")},
               [this, taskId](int exitCode, const QByteArray &out, const QByteArray &) {
        if (exitCode != 0 || m_inspectedTaskId != taskId) return;

        const QJsonDocument doc = QJsonDocument::fromJson(out);
        if (!doc.isObject()) return;

        const QJsonArray arr = doc.object().value(QStringLiteral("results")).toArray();
        QVariantList commentsList;
        for (const QJsonValue &val : arr) {
            const QJsonObject cObj = val.toObject();
            QVariantMap c;
            c[QStringLiteral("id")] = cObj.value(QStringLiteral("id")).toString();
            c[QStringLiteral("content")] = cObj.value(QStringLiteral("content")).toString();
            c[QStringLiteral("postedAt")] = cObj.value(QStringLiteral("postedAt")).toString();
            commentsList.append(c);
        }

        m_inspectedComments = commentsList;
        emit inspectedCommentsChanged();
    });
}

void TodoistBackend::closeInspection()
{
    m_inspectedTaskId.clear();
    m_inspectedTask.clear();
    m_inspectedComments.clear();
    emit inspectedTaskIdChanged();
    emit inspectedTaskChanged();
    emit inspectedCommentsChanged();
}

void TodoistBackend::addComment(const QString &taskId, const QString &commentText)
{
    const QString trimmed = commentText.trimmed();
    if (taskId.isEmpty() || trimmed.isEmpty()) return;

    runCommand({QStringLiteral("comment"), QStringLiteral("add"), taskId, QStringLiteral("--content"), trimmed, QStringLiteral("--json")},
               [this, taskId](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            inspectTask(taskId);
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

void TodoistBackend::openInBrowser(const QString &taskId)
{
    if (taskId.isEmpty()) return;

    for (const QVariant &item : m_tasks) {
        const QVariantMap m = item.toMap();
        if (m.value(QStringLiteral("id")).toString() == taskId) {
            const QString url = m.value(QStringLiteral("url")).toString();
            if (!url.isEmpty()) {
                QDesktopServices::openUrl(QUrl(url));
                return;
            }
        }
    }

    runCommand({QStringLiteral("task"), QStringLiteral("browse"), taskId}, nullptr);
}

void TodoistBackend::createProject(const QString &name, const QString &color)
{
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty()) return;

    QStringList args = {QStringLiteral("project"), QStringLiteral("create"), trimmed};
    if (!color.isEmpty()) {
        args << QStringLiteral("--color") << color;
    }
    args << QStringLiteral("--json");

    runCommand(args, [this](int exitCode, const QByteArray &, const QByteArray &err) {
        if (exitCode == 0) {
            fetchProjects();
        } else {
            m_lastError = QString::fromUtf8(err).trimmed();
            emit errorOccurred(m_lastError);
        }
    });
}

QString TodoistBackend::colorToHex(const QString &colorName) const
{
    return colorNameToHex(colorName);
}
