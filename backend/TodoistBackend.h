#pragma once

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QProcess>
#include <QQueue>
#include <QHash>
#include <QSet>
#include <QStandardPaths>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqml.h>
#include <functional>

class TodoistBackend final : public QObject {
    Q_OBJECT
    QML_NAMED_ELEMENT(TodoistBackend)
    QML_SINGLETON

    Q_PROPERTY(bool ready READ isReady NOTIFY readyChanged FINAL)
    Q_PROPERTY(bool loading READ isLoading NOTIFY loadingChanged FINAL)
    Q_PROPERTY(bool isSyncing READ isSyncing NOTIFY syncingChanged FINAL)
    Q_PROPERTY(QString authUser READ authUser NOTIFY authUserChanged FINAL)
    Q_PROPERTY(QString currentFilter READ currentFilter WRITE setCurrentFilter NOTIFY currentFilterChanged FINAL)
    Q_PROPERTY(QString currentProjectName READ currentProjectName NOTIFY currentFilterChanged FINAL)
    Q_PROPERTY(QString currentProjectColor READ currentProjectColor NOTIFY currentFilterChanged FINAL)
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY tasksChanged FINAL)
    Q_PROPERTY(QVariantList projects READ projects NOTIFY projectsChanged FINAL)
    Q_PROPERTY(QVariantList labels READ labels NOTIFY labelsChanged FINAL)
    Q_PROPERTY(QVariantList sections READ sections NOTIFY sectionsChanged FINAL)
    Q_PROPERTY(QVariantMap stats READ stats NOTIFY statsChanged FINAL)
    Q_PROPERTY(int todayTaskCount READ todayTaskCount NOTIFY countsChanged FINAL)
    Q_PROPERTY(int overdueTaskCount READ overdueTaskCount NOTIFY countsChanged FINAL)
    Q_PROPERTY(int upcomingTaskCount READ upcomingTaskCount NOTIFY countsChanged FINAL)
    Q_PROPERTY(int inboxTaskCount READ inboxTaskCount NOTIFY countsChanged FINAL)
    Q_PROPERTY(QString lastError READ lastError NOTIFY errorOccurred FINAL)
    Q_PROPERTY(QString inspectedTaskId READ inspectedTaskId NOTIFY inspectedTaskIdChanged FINAL)
    Q_PROPERTY(QVariantMap inspectedTask READ inspectedTask NOTIFY inspectedTaskChanged FINAL)
    Q_PROPERTY(QVariantList inspectedComments READ inspectedComments NOTIFY inspectedCommentsChanged FINAL)

public:
    explicit TodoistBackend(QObject *parent = nullptr);
    ~TodoistBackend() override;

    bool isReady() const { return m_ready; }
    bool isLoading() const { return m_loading; }
    bool isSyncing() const { return m_activeProcess != nullptr || !m_jobQueue.isEmpty(); }
    QString authUser() const { return m_authUser; }
    QString currentFilter() const { return m_currentFilter; }
    QString currentProjectName() const;
    QString currentProjectColor() const;
    QVariantList tasks() const { return m_tasks; }
    QVariantList projects() const { return m_projects; }
    QVariantList labels() const { return m_labels; }
    QVariantList sections() const { return m_sections; }
    QVariantMap stats() const { return m_stats; }
    int todayTaskCount() const { return m_todayCount; }
    int overdueTaskCount() const { return m_overdueCount; }
    int upcomingTaskCount() const { return m_upcomingCount; }
    int inboxTaskCount() const { return m_inboxCount; }
    QString lastError() const { return m_lastError; }
    QString inspectedTaskId() const { return m_inspectedTaskId; }
    QVariantMap inspectedTask() const { return m_inspectedTask; }
    QVariantList inspectedComments() const { return m_inspectedComments; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setCurrentFilter(const QString &filter);
    Q_INVOKABLE void quickAdd(const QString &text);
    Q_INVOKABLE void addTask(const QString &content,
                             const QString &due,
                             int priority,
                             const QString &projectId,
                             const QString &description,
                             const QStringList &labels);
    Q_INVOKABLE void completeTask(const QString &taskId);
    Q_INVOKABLE void uncompleteTask(const QString &taskId);
    Q_INVOKABLE void deleteTask(const QString &taskId);
    Q_INVOKABLE void updateTask(const QString &taskId,
                                const QString &content,
                                const QString &due,
                                int priority,
                                const QString &description);
    Q_INVOKABLE void rescheduleTask(const QString &taskId, const QString &date);
    Q_INVOKABLE void inspectTask(const QString &taskId);
    Q_INVOKABLE void closeInspection();
    Q_INVOKABLE void addComment(const QString &taskId, const QString &commentText);
    Q_INVOKABLE void openInBrowser(const QString &taskId);
    Q_INVOKABLE void createProject(const QString &name, const QString &color);
    Q_INVOKABLE QString colorToHex(const QString &colorName) const;
    Q_INVOKABLE QString resolveProjectName(const QString &projectId) const;
    Q_INVOKABLE QString resolveProjectColor(const QString &projectId) const;

signals:
    void readyChanged();
    void loadingChanged();
    void syncingChanged();
    void authUserChanged();
    void currentFilterChanged();
    void tasksChanged();
    void projectsChanged();
    void labelsChanged();
    void sectionsChanged();
    void statsChanged();
    void countsChanged();
    void errorOccurred(const QString &errorMessage);
    void inspectedTaskIdChanged();
    void inspectedTaskChanged();
    void inspectedCommentsChanged();
    void taskCompleted(const QString &taskId, const QString &taskTitle);
    void taskAdded(const QString &taskId, const QString &taskTitle);

private:
    struct CommandJob {
        QStringList args;
        std::function<void(int exitCode, const QByteArray &out, const QByteArray &err)> callback;
    };

    void checkCliAvailability();
    void runCommand(const QStringList &args,
                    std::function<void(int exitCode, const QByteArray &out, const QByteArray &err)> callback,
                    bool priority = false);
    void processNextJob();
    void cancelPendingFilterFetches();
    void updateLoadingState();
    void fetchTasksForCurrentFilter(bool priority = false);
    void fetchAllTasks();
    void fetchProjects();
    void fetchLabels();
    void fetchStats();
    void fetchGlobalCounts();
    void parseTasksJson(const QByteArray &jsonBytes, const QString &filterKey);
    QVariantMap parseTaskObject(const QJsonObject &obj) const;

    QString m_cliExecutable;
    bool m_ready = false;
    bool m_loading = false;
    QString m_authUser;
    QString m_currentFilter = QStringLiteral("today");
    QVariantList m_tasks;
    QVariantList m_projects;
    QVariantList m_labels;
    QVariantList m_sections;
    QVariantMap m_stats;
    int m_todayCount = 0;
    int m_overdueCount = 0;
    int m_upcomingCount = 0;
    int m_inboxCount = 0;
    QString m_lastError;
    QString m_inspectedTaskId;
    QVariantMap m_inspectedTask;
    QVariantList m_inspectedComments;

    QMap<QString, QString> m_projectIdToName;
    QMap<QString, QString> m_projectIdToColor;
    QHash<QString, QVariantList> m_tasksCache;
    QList<QVariantMap> m_allTasks;
    QSet<QString> m_pendingFilterFetches;

    QQueue<CommandJob> m_jobQueue;
    QProcess *m_activeProcess = nullptr;
    QTimer m_pollTimer;
};
