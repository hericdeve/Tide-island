#include "UserConfigBackend.h"
#include "StyleTokensBackend.h"

#include <QJsonArray>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

class UserConfigBackendTests final : public QObject {
    Q_OBJECT

private:
    QTemporaryDir m_tempDir;

private slots:
    void initTestCase();
    void defaultNotchPosition();
    void setValidNotchPositions();
    void setInvalidNotchPositionFallsBack();
    void notchPositionCaseAndTrimHandling();
    void notchBorderEnabledDefaultsAndToggles();
    void notchBorderWidthDefaultsAndBounds();
    void setActivePagePersistence();
    void movePageReordersAndUpdatesActivePage();
    void movePageInvalidIndicesNoOp();
    void setSlotWidgetClampsSpanToPageSlots();
    void setPageSlotsClampsExistingSpansAndRemovesOutOfBounds();
    void playerRememberLastPaneDefaultsAndPersists();
    void setSlotWidgetDeduplicatesAcrossPagesInSameMode();
    void differentModesCanHaveSameWidget();
    void claudeMinimumShowsLastMessageDefaultsAndPersists();
    void dynamicResizeEnabledDefaultsAndPersists();
    void dynamicResizeMaxPctDefaultsAndClamping();
    void circleDynamicOpacityDefaultsAndClamping();
    void islandMarginsDefaultsAndClamping();
    void notchContentPaddingDefaultsAndClamping();
    void barOverlayDefaultsAndClamping();
    void themeStyleDefaultsAndAssignment();
    void notchNotificationsEnabledDefaultsAndPersists();
    void workspaceNotificationEnabledDefaultsAndPersists();
    void aiAgentsSettingsDefaultsAndPersists();
    void minimumAlwaysShowClockDefaultsAndPersists();
    void minimumHomePageClockIsFixedAndCannotBeRemoved();
    void styleTokensContrastAndThemeBindings();
    void statusBarItemsDefaultsAndPersists();
    void scrollTextOnlyOnHoverDefaultsAndPersists();
    void textScrollSpeedDefaultsAndPersists();
    void notchClickCommandsDefaultsAndPersists();
    void swipeSettingsDefaultsAndClamping();
    void animationSettingsDefaultsAndClamping();
};

void UserConfigBackendTests::initTestCase()
{
    QVERIFY(m_tempDir.isValid());
    qputenv("XDG_CONFIG_HOME", m_tempDir.path().toLocal8Bit());
}

void UserConfigBackendTests::defaultNotchPosition()
{
    UserConfigBackend config;
    QCOMPARE(config.notchPosition(), QStringLiteral("top-center"));
}

void UserConfigBackendTests::setValidNotchPositions()
{
    UserConfigBackend config;
    QSignalSpy spy(&config, &UserConfigBackend::notchPositionChanged);

    const QStringList validPositions = {
        QStringLiteral("bottom-center"),
        QStringLiteral("top-left"),
        QStringLiteral("top-right"),
        QStringLiteral("bottom-left"),
        QStringLiteral("bottom-right"),
        QStringLiteral("top-center")
    };

    for (const QString &pos : validPositions) {
        config.setNotchPosition(pos);
        QCOMPARE(config.notchPosition(), pos);
    }

    QCOMPARE(spy.count(), validPositions.size());
}

void UserConfigBackendTests::setInvalidNotchPositionFallsBack()
{
    UserConfigBackend config;
    config.setNotchPosition(QStringLiteral("top-left"));
    QCOMPARE(config.notchPosition(), QStringLiteral("top-left"));

    config.setNotchPosition(QStringLiteral("invalid-position"));
    QCOMPARE(config.notchPosition(), QStringLiteral("top-center"));

    config.setNotchPosition(QStringLiteral(""));
    QCOMPARE(config.notchPosition(), QStringLiteral("top-center"));
}

void UserConfigBackendTests::notchPositionCaseAndTrimHandling()
{
    UserConfigBackend config;
    config.setNotchPosition(QStringLiteral("  TOP-RIGHT  "));
    QCOMPARE(config.notchPosition(), QStringLiteral("top-right"));

    config.setNotchPosition(QStringLiteral("Bottom-Left"));
    QCOMPARE(config.notchPosition(), QStringLiteral("bottom-left"));
}

void UserConfigBackendTests::notchBorderEnabledDefaultsAndToggles()
{
    UserConfigBackend config;
    QCOMPARE(config.notchBorderEnabled(), false);

    QSignalSpy spy(&config, &UserConfigBackend::notchBorderEnabledChanged);

    config.setNotchBorderEnabled(true);
    QCOMPARE(config.notchBorderEnabled(), true);
    QCOMPARE(spy.count(), 1);

    config.setNotchBorderEnabled(false);
    QCOMPARE(config.notchBorderEnabled(), false);
    QCOMPARE(spy.count(), 2);
}

void UserConfigBackendTests::notchBorderWidthDefaultsAndBounds()
{
    UserConfigBackend config;
    QCOMPARE(config.notchBorderWidth(), 1);

    QSignalSpy spy(&config, &UserConfigBackend::notchBorderWidthChanged);

    config.setNotchBorderWidth(3);
    QCOMPARE(config.notchBorderWidth(), 3);
    QCOMPARE(spy.count(), 1);

    // Setting same value doesn't emit
    config.setNotchBorderWidth(3);
    QCOMPARE(spy.count(), 1);

    // Clamping lower bound (min 1)
    config.setNotchBorderWidth(0);
    QCOMPARE(config.notchBorderWidth(), 1);
    QCOMPARE(spy.count(), 2);

    config.setNotchBorderWidth(-5);
    QCOMPARE(config.notchBorderWidth(), 1);
    QCOMPARE(spy.count(), 2);

    // Clamping upper bound (max 10)
    config.setNotchBorderWidth(20);
    QCOMPARE(config.notchBorderWidth(), 10);
    QCOMPARE(spy.count(), 3);
}

void UserConfigBackendTests::setActivePagePersistence()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    // Default expanded activePageIndex is 0
    QJsonObject expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(-1), 0);

    // Add a second page to expanded
    config.addPage(QStringLiteral("expanded"), QStringLiteral("Page 2"), 3);

    // Set active page to index 1 (should NOT emit widgetLayoutsChanged to avoid in-flight morph jitter)
    QSignalSpy spy(&config, &UserConfigBackend::widgetLayoutsChanged);
    config.setActivePage(QStringLiteral("expanded"), 1);
    QCOMPARE(spy.count(), 0);

    expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(-1), 1);

    // Out of bounds index should be rejected without changes
    config.setActivePage(QStringLiteral("expanded"), 99);
    QCOMPARE(spy.count(), 0);
    config.setActivePage(QStringLiteral("expanded"), -1);
    QCOMPARE(spy.count(), 0);

    // Setting same index should be no-op
    config.setActivePage(QStringLiteral("expanded"), 1);
    QCOMPARE(spy.count(), 0);

    // Verify persistence across reload
    QCoreApplication::processEvents();
    UserConfigBackend configReloaded;
    expanded = configReloaded.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(-1), 1);
}

void UserConfigBackendTests::movePageReordersAndUpdatesActivePage()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    // Add two extra pages: so pages are [Home, Page 2, Page 3]
    config.addPage(QStringLiteral("expanded"), QStringLiteral("Page 2"), 3);
    config.addPage(QStringLiteral("expanded"), QStringLiteral("Page 3"), 3);

    QJsonObject expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QJsonArray pages = expanded.value(QStringLiteral("pages")).toArray();
    QCOMPARE(pages.size(), 3);
    QCOMPARE(pages[0].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Home"));
    QCOMPARE(pages[1].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 2"));
    QCOMPARE(pages[2].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 3"));

    // Set active page to Page 2 (index 1)
    config.setActivePage(QStringLiteral("expanded"), 1);
    expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(), 1);

    // Move Page 2 (index 1) to end (index 2): [Home, Page 3, Page 2]
    config.movePage(QStringLiteral("expanded"), 1, 2);
    expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    pages = expanded.value(QStringLiteral("pages")).toArray();
    QCOMPARE(pages[0].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Home"));
    QCOMPARE(pages[1].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 3"));
    QCOMPARE(pages[2].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 2"));
    // activePageIndex should track Page 2 to index 2
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(), 2);

    // Now move Page 2 (index 2) to front (index 0): [Page 2, Home, Page 3]
    config.movePage(QStringLiteral("expanded"), 2, 0);
    expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    pages = expanded.value(QStringLiteral("pages")).toArray();
    QCOMPARE(pages[0].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 2"));
    QCOMPARE(pages[1].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Home"));
    QCOMPARE(pages[2].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 3"));
    // activePageIndex should track Page 2 to index 0
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(), 0);

    // Verify persistence across new instance
    UserConfigBackend configReloaded;
    expanded = configReloaded.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    pages = expanded.value(QStringLiteral("pages")).toArray();
    QCOMPARE(pages[0].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 2"));
    QCOMPARE(pages[1].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Home"));
    QCOMPARE(pages[2].toObject().value(QStringLiteral("title")).toString(), QStringLiteral("Page 3"));
    QCOMPARE(expanded.value(QStringLiteral("activePageIndex")).toInt(), 0);
}

void UserConfigBackendTests::movePageInvalidIndicesNoOp()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    QJsonObject expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    const QJsonArray origPages = expanded.value(QStringLiteral("pages")).toArray();

    config.movePage(QStringLiteral("expanded"), -1, 0);
    config.movePage(QStringLiteral("expanded"), 0, 99);
    config.movePage(QStringLiteral("expanded"), 0, 0);
    config.movePage(QStringLiteral("nonexistent"), 0, 1);

    expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    QCOMPARE(expanded.value(QStringLiteral("pages")).toArray(), origPages);
}

void UserConfigBackendTests::setSlotWidgetClampsSpanToPageSlots()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    // Create a 1-slot page
    config.addPage(QStringLiteral("expanded"), QStringLiteral("SingleSlotPage"), 1);
    const QJsonObject expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    const QJsonArray pages = expanded.value(QStringLiteral("pages")).toArray();
    const int newPageIndex = pages.size() - 1;

    // Adding a 2-slot widget (like pomodoro or media player) to slot 0 on a 1-slot page should clamp span to 1
    config.setSlotWidget(QStringLiteral("expanded"), newPageIndex, 0, QStringLiteral("pomodoro"), 2);
    QJsonObject updatedPage = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(newPageIndex).toObject();
    QJsonArray items = updatedPage.value(QStringLiteral("items")).toArray();
    QCOMPARE(items.size(), 1);
    QCOMPARE(items[0].toObject().value(QStringLiteral("slotSpan")).toInt(), 1);

    // On a 3-slot page, slot 2 with span 2 should clamp to 1
    config.setPageSlots(QStringLiteral("expanded"), newPageIndex, 3);
    config.setSlotWidget(QStringLiteral("expanded"), newPageIndex, 2, QStringLiteral("pomodoro"), 2);
    updatedPage = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(newPageIndex).toObject();
    items = updatedPage.value(QStringLiteral("items")).toArray();
    for (const auto &val : items) {
        const QJsonObject it = val.toObject();
        if (it.value(QStringLiteral("slotIndex")).toInt() == 2) {
            QCOMPARE(it.value(QStringLiteral("slotSpan")).toInt(), 1);
        }
    }

    // On a 3-slot page, slot 0 with span 2 should stay 2
    config.setSlotWidget(QStringLiteral("expanded"), newPageIndex, 0, QStringLiteral("pomodoro"), 2);
    updatedPage = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(newPageIndex).toObject();
    items = updatedPage.value(QStringLiteral("items")).toArray();
    for (const auto &val : items) {
        const QJsonObject it = val.toObject();
        if (it.value(QStringLiteral("slotIndex")).toInt() == 0) {
            QCOMPARE(it.value(QStringLiteral("slotSpan")).toInt(), 2);
        }
    }
}

void UserConfigBackendTests::setPageSlotsClampsExistingSpansAndRemovesOutOfBounds()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    config.addPage(QStringLiteral("expanded"), QStringLiteral("TestPage"), 3);
    const QJsonObject expanded = config.widgetLayouts().value(QStringLiteral("expanded")).toObject();
    const QJsonArray pages = expanded.value(QStringLiteral("pages")).toArray();
    const int pageIndex = pages.size() - 1;

    // Place item at slot 0 (span 2) and slot 2 (span 1)
    config.setSlotWidget(QStringLiteral("expanded"), pageIndex, 0, QStringLiteral("pomodoro"), 2);
    config.setSlotWidget(QStringLiteral("expanded"), pageIndex, 2, QStringLiteral("clock"), 1);

    // Reduce page slots from 3 to 1
    config.setPageSlots(QStringLiteral("expanded"), pageIndex, 1);

    const QJsonObject updatedPage = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(pageIndex).toObject();
    QCOMPARE(updatedPage.value(QStringLiteral("slots")).toInt(), 1);
    const QJsonArray items = updatedPage.value(QStringLiteral("items")).toArray();
    // Out-of-bounds item at slot 2 must have been removed
    QCOMPARE(items.size(), 1);
    // Item at slot 0 must have its span clamped to 1
    QCOMPARE(items[0].toObject().value(QStringLiteral("slotIndex")).toInt(), 0);
    QCOMPARE(items[0].toObject().value(QStringLiteral("slotSpan")).toInt(), 1);
}

void UserConfigBackendTests::playerRememberLastPaneDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.playerRememberLastPane(), false);

    QSignalSpy spy(&config, &UserConfigBackend::playerRememberLastPaneChanged);
    config.setPlayerRememberLastPane(true);
    QCOMPARE(config.playerRememberLastPane(), true);
    QCOMPARE(spy.count(), 1);

    // Setting same value is no-op
    config.setPlayerRememberLastPane(true);
    QCOMPARE(spy.count(), 1);

    // Persists across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.playerRememberLastPane(), true);

    reloaded.setPlayerRememberLastPane(false);
    QCOMPARE(reloaded.playerRememberLastPane(), false);
}

void UserConfigBackendTests::setSlotWidgetDeduplicatesAcrossPagesInSameMode()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    // In expanded mode, add a second page
    config.addPage(QStringLiteral("expanded"), QStringLiteral("Page 2"), 3);
    const int page2Index = 1;

    // Place pomodoro on page 0 slot 0
    config.setSlotWidget(QStringLiteral("expanded"), 0, 0, QStringLiteral("pomodoro"), 2);
    // Verify it is on page 0
    QJsonObject page0 = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(0).toObject();
    bool foundOnPage0 = false;
    for (const auto &val : page0.value(QStringLiteral("items")).toArray()) {
        if (val.toObject().value(QStringLiteral("widgetId")).toString() == QStringLiteral("pomodoro"))
            foundOnPage0 = true;
    }
    QVERIFY(foundOnPage0);

    // Now place pomodoro on page 1 slot 0
    config.setSlotWidget(QStringLiteral("expanded"), page2Index, 0, QStringLiteral("pomodoro"), 2);

    // Verify it was removed from page 0 and is now on page 1
    page0 = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(0).toObject();
    foundOnPage0 = false;
    for (const auto &val : page0.value(QStringLiteral("items")).toArray()) {
        if (val.toObject().value(QStringLiteral("widgetId")).toString() == QStringLiteral("pomodoro"))
            foundOnPage0 = true;
    }
    QVERIFY(!foundOnPage0);

    const QJsonObject page1 = config.widgetLayouts().value(QStringLiteral("expanded")).toObject().value(QStringLiteral("pages")).toArray().at(page2Index).toObject();
    bool foundOnPage1 = false;
    for (const auto &val : page1.value(QStringLiteral("items")).toArray()) {
        if (val.toObject().value(QStringLiteral("widgetId")).toString() == QStringLiteral("pomodoro"))
            foundOnPage1 = true;
    }
    QVERIFY(foundOnPage1);
}

void UserConfigBackendTests::differentModesCanHaveSameWidget()
{
    UserConfigBackend config;
    config.resetWidgetLayouts();

    // Place pomodoro in expanded mode
    config.setSlotWidget(QStringLiteral("expanded"), 0, 0, QStringLiteral("pomodoro"), 2);
    // Place pomodoro in circle mode
    config.setSlotWidget(QStringLiteral("circle"), 0, 0, QStringLiteral("pomodoro"), 1);
    // Place pomodoro in minimum mode (on page 1, as page 0 is fixed Home clock)
    config.addPage(QStringLiteral("minimum"), QStringLiteral("Page 2"), 1);
    config.setSlotWidget(QStringLiteral("minimum"), 1, 0, QStringLiteral("pomodoro"), 1);

    // Verify pomodoro exists in all three modes
    const auto hasPomodoro = [&](const QString &mode) {
        const QJsonObject modeObj = config.widgetLayouts().value(mode).toObject();
        const QJsonArray pages = modeObj.value(QStringLiteral("pages")).toArray();
        for (const auto &pVal : pages) {
            for (const auto &iVal : pVal.toObject().value(QStringLiteral("items")).toArray()) {
                if (iVal.toObject().value(QStringLiteral("widgetId")).toString() == QStringLiteral("pomodoro"))
                    return true;
            }
        }
        return false;
    };

    QVERIFY(hasPomodoro(QStringLiteral("expanded")));
    QVERIFY(hasPomodoro(QStringLiteral("circle")));
    QVERIFY(hasPomodoro(QStringLiteral("minimum")));
}

void UserConfigBackendTests::claudeMinimumShowsLastMessageDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.claudeMinimumShowsLastMessage(), false);

    QSignalSpy spy(&config, &UserConfigBackend::claudeMinimumShowsLastMessageChanged);
    config.setClaudeMinimumShowsLastMessage(true);
    QCOMPARE(config.claudeMinimumShowsLastMessage(), true);
    QCOMPARE(spy.count(), 1);

    // Setting same value is no-op
    config.setClaudeMinimumShowsLastMessage(true);
    QCOMPARE(spy.count(), 1);

    // Persists across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.claudeMinimumShowsLastMessage(), true);

    reloaded.setClaudeMinimumShowsLastMessage(false);
    QCOMPARE(reloaded.claudeMinimumShowsLastMessage(), false);
}

void UserConfigBackendTests::dynamicResizeEnabledDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.dynamicResizeEnabledFull(), true);
    QCOMPARE(config.dynamicResizeEnabledMinimum(), true);
    QCOMPARE(config.dynamicResizeEnabledCircle(), false);

    QSignalSpy spyFull(&config, &UserConfigBackend::dynamicResizeEnabledFullChanged);
    QSignalSpy spyMin(&config, &UserConfigBackend::dynamicResizeEnabledMinimumChanged);
    QSignalSpy spyCircle(&config, &UserConfigBackend::dynamicResizeEnabledCircleChanged);

    config.setDynamicResizeEnabledFull(false);
    config.setDynamicResizeEnabledMinimum(false);
    config.setDynamicResizeEnabledCircle(true);

    QCOMPARE(config.dynamicResizeEnabledFull(), false);
    QCOMPARE(config.dynamicResizeEnabledMinimum(), false);
    QCOMPARE(config.dynamicResizeEnabledCircle(), true);

    QCOMPARE(spyFull.count(), 1);
    QCOMPARE(spyMin.count(), 1);
    QCOMPARE(spyCircle.count(), 1);

    // Test polymorphic setDynamicResizeEnabled
    config.setDynamicResizeEnabled(QStringLiteral("full"), true);
    config.setDynamicResizeEnabled(QStringLiteral("minimum"), true);
    config.setDynamicResizeEnabled(QStringLiteral("circle"), false);

    QCOMPARE(config.dynamicResizeEnabledFull(), true);
    QCOMPARE(config.dynamicResizeEnabledMinimum(), true);
    QCOMPARE(config.dynamicResizeEnabledCircle(), false);

    // Persists across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.dynamicResizeEnabledFull(), true);
    QCOMPARE(reloaded.dynamicResizeEnabledMinimum(), true);
    QCOMPARE(reloaded.dynamicResizeEnabledCircle(), false);

    reloaded.setDynamicResizeEnabledCircle(true);
    UserConfigBackend reloaded2;
    QCOMPARE(reloaded2.dynamicResizeEnabledCircle(), true);
    reloaded2.setDynamicResizeEnabledCircle(false);
}

void UserConfigBackendTests::dynamicResizeMaxPctDefaultsAndClamping()
{
    UserConfigBackend config;
    QCOMPARE(config.dynamicResizeMaxPctFull(), 40);
    QCOMPARE(config.dynamicResizeMaxPctMinimum(), 50);
    QCOMPARE(config.dynamicResizeMaxPctCircle(), 60);

    QSignalSpy spyFull(&config, &UserConfigBackend::dynamicResizeMaxPctFullChanged);
    QSignalSpy spyMin(&config, &UserConfigBackend::dynamicResizeMaxPctMinimumChanged);
    QSignalSpy spyCircle(&config, &UserConfigBackend::dynamicResizeMaxPctCircleChanged);

    config.setDynamicResizeMaxPctFull(75);
    config.setDynamicResizeMaxPctMinimum(80);
    config.setDynamicResizeMaxPctCircle(90);

    QCOMPARE(config.dynamicResizeMaxPctFull(), 75);
    QCOMPARE(config.dynamicResizeMaxPctMinimum(), 80);
    QCOMPARE(config.dynamicResizeMaxPctCircle(), 90);

    QCOMPARE(spyFull.count(), 1);
    QCOMPARE(spyMin.count(), 1);
    QCOMPARE(spyCircle.count(), 1);

    // Test clamping bounds [10, 200]
    config.setDynamicResizeMaxPctFull(5); // clamps to 10
    QCOMPARE(config.dynamicResizeMaxPctFull(), 10);

    config.setDynamicResizeMaxPctMinimum(250); // clamps to 200
    QCOMPARE(config.dynamicResizeMaxPctMinimum(), 200);

    // Test polymorphic setDynamicResizeMaxPct
    config.setDynamicResizeMaxPct(QStringLiteral("circle"), 120);
    QCOMPARE(config.dynamicResizeMaxPctCircle(), 120);

    // Persists across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.dynamicResizeMaxPctFull(), 10);
    QCOMPARE(reloaded.dynamicResizeMaxPctMinimum(), 200);
    QCOMPARE(reloaded.dynamicResizeMaxPctCircle(), 120);
}

void UserConfigBackendTests::circleDynamicOpacityDefaultsAndClamping()
{
    UserConfigBackend config;
    QCOMPARE(config.circleDynamicOpacityEnabled(), false);
    QCOMPARE(config.circleDynamicOpacityInactive(), 40);

    QSignalSpy spyEnabled(&config, &UserConfigBackend::circleDynamicOpacityEnabledChanged);
    QSignalSpy spyInactive(&config, &UserConfigBackend::circleDynamicOpacityInactiveChanged);

    config.setCircleDynamicOpacityEnabled(true);
    config.setCircleDynamicOpacityInactive(25);

    QCOMPARE(config.circleDynamicOpacityEnabled(), true);
    QCOMPARE(config.circleDynamicOpacityInactive(), 25);
    QCOMPARE(spyEnabled.count(), 1);
    QCOMPARE(spyInactive.count(), 1);

    // Clamping [0, 100]
    config.setCircleDynamicOpacityInactive(-10);
    QCOMPARE(config.circleDynamicOpacityInactive(), 0);

    config.setCircleDynamicOpacityInactive(150);
    QCOMPARE(config.circleDynamicOpacityInactive(), 100);

    // Persists across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.circleDynamicOpacityEnabled(), true);
    QCOMPARE(reloaded.circleDynamicOpacityInactive(), 100);

    // Cleanup
    reloaded.setCircleDynamicOpacityEnabled(false);
    reloaded.setCircleDynamicOpacityInactive(40);
}

void UserConfigBackendTests::islandMarginsDefaultsAndClamping()
{
    UserConfigBackend config;
    QCOMPARE(config.islandTopMargin(), 4);
    QCOMPARE(config.islandSideMargin(), 16);

    const QString configPath = config.userConfigPath();
    QFile file(configPath);
    QVERIFY(file.open(QIODevice::ReadWrite));
    QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    QJsonObject obj = doc.isObject() ? doc.object() : QJsonObject();
    obj[QStringLiteral("islandTopMargin")] = 0;
    obj[QStringLiteral("islandSideMargin")] = 24;
    file.seek(0);
    file.resize(0);
    file.write(QJsonDocument(obj).toJson());
    file.close();

    config.reload();
    QCOMPARE(config.islandTopMargin(), 0);
    QCOMPARE(config.islandSideMargin(), 24);
}

void UserConfigBackendTests::notchContentPaddingDefaultsAndClamping()
{
    UserConfigBackend config;
    QCOMPARE(config.notchClosedPaddingHorizontal(), 12);
    QCOMPARE(config.notchExpandedPaddingHorizontal(), 8);
    QCOMPARE(config.notchExpandedPaddingVertical(), 6);

    const QString configPath = config.userConfigPath();
    QFile file(configPath);
    QVERIFY(file.open(QIODevice::ReadWrite));
    QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    QJsonObject obj = doc.isObject() ? doc.object() : QJsonObject();
    obj[QStringLiteral("notchClosedPaddingHorizontal")] = 20;
    obj[QStringLiteral("notchExpandedPaddingHorizontal")] = 14;
    obj[QStringLiteral("notchExpandedPaddingVertical")] = 10;
    file.seek(0);
    file.resize(0);
    file.write(QJsonDocument(obj).toJson());
    file.close();

    config.reload();
    QCOMPARE(config.notchClosedPaddingHorizontal(), 20);
    QCOMPARE(config.notchExpandedPaddingHorizontal(), 14);
    QCOMPARE(config.notchExpandedPaddingVertical(), 10);

    // Test out of bounds clamping: negative values clamp to 0, excessive values clamp to max
    QVERIFY(file.open(QIODevice::ReadWrite));
    obj[QStringLiteral("notchClosedPaddingHorizontal")] = -5;
    obj[QStringLiteral("notchExpandedPaddingHorizontal")] = 100;
    obj[QStringLiteral("notchExpandedPaddingVertical")] = 80;
    file.seek(0);
    file.resize(0);
    file.write(QJsonDocument(obj).toJson());
    file.close();

    config.reload();
    QCOMPARE(config.notchClosedPaddingHorizontal(), 0);
    QCOMPARE(config.notchExpandedPaddingHorizontal(), 40);
    QCOMPARE(config.notchExpandedPaddingVertical(), 30);

    // Cleanup to defaults
    QVERIFY(file.open(QIODevice::ReadWrite));
    obj[QStringLiteral("notchClosedPaddingHorizontal")] = 12;
    obj[QStringLiteral("notchExpandedPaddingHorizontal")] = 8;
    obj[QStringLiteral("notchExpandedPaddingVertical")] = 6;
    file.seek(0);
    file.resize(0);
    file.write(QJsonDocument(obj).toJson());
    file.close();
    config.reload();
}

void UserConfigBackendTests::barOverlayDefaultsAndClamping()
{
    UserConfigBackend config;
    QCOMPARE(config.barBackgroundOverlayEnabled(), false);
    QCOMPARE(config.barOverlayHeight(), 40);
    QCOMPARE(config.barOverlayOnlyWhenMaximized(), true);

    QSignalSpy spyEnabled(&config, &UserConfigBackend::barBackgroundOverlayEnabledChanged);
    QSignalSpy spyHeight(&config, &UserConfigBackend::barOverlayHeightChanged);
    QSignalSpy spyMaximizedOnly(&config, &UserConfigBackend::barOverlayOnlyWhenMaximizedChanged);

    config.setBarBackgroundOverlayEnabled(true);
    config.setBarOverlayHeight(48);
    config.setBarOverlayOnlyWhenMaximized(false);

    QCOMPARE(config.barBackgroundOverlayEnabled(), true);
    QCOMPARE(config.barOverlayHeight(), 48);
    QCOMPARE(config.barOverlayOnlyWhenMaximized(), false);
    QCOMPARE(spyEnabled.count(), 1);
    QCOMPARE(spyHeight.count(), 1);
    QCOMPARE(spyMaximizedOnly.count(), 1);

    // Bounds clamping
    config.setBarOverlayHeight(0);
    QCOMPARE(config.barOverlayHeight(), 1);

    config.setBarOverlayHeight(600);
    QCOMPARE(config.barOverlayHeight(), 500);

    // Reload persistence
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.barBackgroundOverlayEnabled(), true);
    QCOMPARE(reloaded.barOverlayHeight(), 500);
    QCOMPARE(reloaded.barOverlayOnlyWhenMaximized(), false);

    // Cleanup
    reloaded.setBarBackgroundOverlayEnabled(false);
    reloaded.setBarOverlayHeight(40);
    reloaded.setBarOverlayOnlyWhenMaximized(true);
}

void UserConfigBackendTests::themeStyleDefaultsAndAssignment()
{
    UserConfigBackend config;
    QCOMPARE(config.themeStyle(), QStringLiteral("black"));

    QSignalSpy spy(&config, &UserConfigBackend::themeStyleChanged);

    config.setThemeStyle(QStringLiteral("white"));
    QCOMPARE(config.themeStyle(), QStringLiteral("white"));
    QCOMPARE(spy.count(), 1);

    config.setThemeStyle(QStringLiteral("noctalia"));
    QCOMPARE(config.themeStyle(), QStringLiteral("noctalia"));
    QCOMPARE(spy.count(), 2);

    // Fallback on invalid value
    config.setThemeStyle(QStringLiteral("invalid_custom_theme"));
    QCOMPARE(config.themeStyle(), QStringLiteral("black"));
    QCOMPARE(spy.count(), 3);

    // Reload persistence
    config.setThemeStyle(QStringLiteral("white"));
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.themeStyle(), QStringLiteral("white"));

    // Cleanup
    reloaded.setThemeStyle(QStringLiteral("black"));
}

void UserConfigBackendTests::notchNotificationsEnabledDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.notchNotificationsEnabled(), true);

    QSignalSpy spy(&config, &UserConfigBackend::notchNotificationsEnabledChanged);

    config.setNotchNotificationsEnabled(false);
    QCOMPARE(config.notchNotificationsEnabled(), false);
    QCOMPARE(spy.count(), 1);

    // Setting same value shouldn't emit signal
    config.setNotchNotificationsEnabled(false);
    QCOMPARE(spy.count(), 1);

    // Reload persistence
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.notchNotificationsEnabled(), false);

    // Turn back on
    reloaded.setNotchNotificationsEnabled(true);
    QCOMPARE(reloaded.notchNotificationsEnabled(), true);

    UserConfigBackend reloaded2;
    QCOMPARE(reloaded2.notchNotificationsEnabled(), true);
}

void UserConfigBackendTests::workspaceNotificationEnabledDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.workspaceNotificationEnabled(), true);

    QSignalSpy spy(&config, &UserConfigBackend::workspaceNotificationEnabledChanged);

    config.setWorkspaceNotificationEnabled(false);
    QCOMPARE(config.workspaceNotificationEnabled(), false);
    QCOMPARE(spy.count(), 1);

    // Setting same value shouldn't emit signal
    config.setWorkspaceNotificationEnabled(false);
    QCOMPARE(spy.count(), 1);

    // Reload persistence
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.workspaceNotificationEnabled(), false);

    // Turn back on
    reloaded.setWorkspaceNotificationEnabled(true);
    QCOMPARE(reloaded.workspaceNotificationEnabled(), true);

    UserConfigBackend reloaded2;
    QCOMPARE(reloaded2.workspaceNotificationEnabled(), true);
}

void UserConfigBackendTests::aiAgentsSettingsDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.aiAgentsPreferredProvider(), QStringLiteral("auto"));
    QCOMPARE(config.aiAgentsMinimumShowsLastMessage(), false);
    QCOMPARE(config.aiAgentsAutoExpandOnConsent(), true);
    QCOMPARE(config.aiAgentsTerminalCommand(), QString());

    QSignalSpy providerSpy(&config, &UserConfigBackend::aiAgentsPreferredProviderChanged);
    QSignalSpy minSpy(&config, &UserConfigBackend::aiAgentsMinimumShowsLastMessageChanged);
    QSignalSpy consentSpy(&config, &UserConfigBackend::aiAgentsAutoExpandOnConsentChanged);
    QSignalSpy termSpy(&config, &UserConfigBackend::aiAgentsTerminalCommandChanged);

    config.setAiAgentsPreferredProvider(QStringLiteral("opencode"));
    config.setAiAgentsMinimumShowsLastMessage(true);
    config.setAiAgentsAutoExpandOnConsent(false);
    config.setAiAgentsTerminalCommand(QStringLiteral("ghostty"));

    QCOMPARE(config.aiAgentsPreferredProvider(), QStringLiteral("opencode"));
    QCOMPARE(config.aiAgentsMinimumShowsLastMessage(), true);
    QCOMPARE(config.aiAgentsAutoExpandOnConsent(), false);
    QCOMPARE(config.aiAgentsTerminalCommand(), QStringLiteral("ghostty"));

    QCOMPARE(providerSpy.count(), 1);
    QCOMPARE(minSpy.count(), 1);
    QCOMPARE(consentSpy.count(), 1);
    QCOMPARE(termSpy.count(), 1);

    // Persistence check
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.aiAgentsPreferredProvider(), QStringLiteral("opencode"));
    QCOMPARE(reloaded.aiAgentsMinimumShowsLastMessage(), true);
    QCOMPARE(reloaded.aiAgentsAutoExpandOnConsent(), false);
    QCOMPARE(reloaded.aiAgentsTerminalCommand(), QStringLiteral("ghostty"));
}

void UserConfigBackendTests::minimumAlwaysShowClockDefaultsAndPersists()
{
    UserConfigBackend config;
    QCOMPARE(config.minimumAlwaysShowClock(), false);

    QSignalSpy spy(&config, &UserConfigBackend::minimumAlwaysShowClockChanged);

    config.setMinimumAlwaysShowClock(true);
    QCOMPARE(config.minimumAlwaysShowClock(), true);
    QCOMPARE(spy.count(), 1);

    // Setting same value shouldn't emit signal
    config.setMinimumAlwaysShowClock(true);
    QCOMPARE(spy.count(), 1);

    // Reload persistence
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.minimumAlwaysShowClock(), true);

    // Turn back off
    reloaded.setMinimumAlwaysShowClock(false);
    QCOMPARE(reloaded.minimumAlwaysShowClock(), false);

    UserConfigBackend reloaded2;
    QCOMPARE(reloaded2.minimumAlwaysShowClock(), false);
}

void UserConfigBackendTests::minimumHomePageClockIsFixedAndCannotBeRemoved()
{
    UserConfigBackend config;
    const QJsonObject layouts = config.widgetLayouts();
    const QJsonObject minObj = layouts.value(QStringLiteral("minimum")).toObject();
    const QJsonArray pages = minObj.value(QStringLiteral("pages")).toArray();
    QVERIFY(!pages.isEmpty());
    const QJsonObject homePage = pages[0].toObject();
    QCOMPARE(homePage.value(QStringLiteral("isHome")).toBool(), true);
    const QJsonArray items = homePage.value(QStringLiteral("items")).toArray();
    QVERIFY(!items.isEmpty());
    QCOMPARE(items[0].toObject().value(QStringLiteral("widgetId")).toString(), QStringLiteral("clock"));

    // Attempting to remove slot 0 on page 0 of minimum mode is ignored
    config.removeSlotWidget(QStringLiteral("minimum"), 0, 0);
    const QJsonObject layoutsAfterRemove = config.widgetLayouts();
    const QJsonArray pagesAfterRemove = layoutsAfterRemove.value(QStringLiteral("minimum")).toObject().value(QStringLiteral("pages")).toArray();
    const QJsonArray itemsAfterRemove = pagesAfterRemove[0].toObject().value(QStringLiteral("items")).toArray();
    QCOMPARE(itemsAfterRemove[0].toObject().value(QStringLiteral("widgetId")).toString(), QStringLiteral("clock"));

    // Attempting to overwrite slot 0 on page 0 with another widget is rejected
    config.setSlotWidget(QStringLiteral("minimum"), 0, 0, QStringLiteral("pomodoro"), 1);
    const QJsonObject layoutsAfterSet = config.widgetLayouts();
    const QJsonArray pagesAfterSet = layoutsAfterSet.value(QStringLiteral("minimum")).toObject().value(QStringLiteral("pages")).toArray();
    const QJsonArray itemsAfterSet = pagesAfterSet[0].toObject().value(QStringLiteral("items")).toArray();
    QCOMPARE(itemsAfterSet[0].toObject().value(QStringLiteral("widgetId")).toString(), QStringLiteral("clock"));

    // Adding another page with another widget does not deduplicate home page clock
    config.addPage(QStringLiteral("minimum"), QStringLiteral("Custom"), 1);
    config.setSlotWidget(QStringLiteral("minimum"), 1, 0, QStringLiteral("clock"), 1);
    const QJsonObject layoutsAfterAdd = config.widgetLayouts();
    const QJsonArray pagesAfterAdd = layoutsAfterAdd.value(QStringLiteral("minimum")).toObject().value(QStringLiteral("pages")).toArray();
    const QJsonArray homeItemsAfterAdd = pagesAfterAdd[0].toObject().value(QStringLiteral("items")).toArray();
    QCOMPARE(homeItemsAfterAdd[0].toObject().value(QStringLiteral("widgetId")).toString(), QStringLiteral("clock"));

    // Clean up added page
    config.removePage(QStringLiteral("minimum"), 1);
}

void UserConfigBackendTests::styleTokensContrastAndThemeBindings()
{
    UserConfigBackend config;
    StyleTokensBackend tokens;

    // Test Black theme tokens
    config.setThemeStyle(QStringLiteral("black"));
    tokens.reloadTheme();
    QCOMPARE(tokens.textOnAccent(), QColor(Qt::white));
    QCOMPARE(tokens.textOnPrimary(), QColor(Qt::white));
    QCOMPARE(tokens.textOnError(), QColor(Qt::white));
    QCOMPARE(tokens.textOnHover(), QColor(Qt::white));
    QCOMPARE(tokens.textHighlighted(), QColor(Qt::white));
    QCOMPARE(tokens.textOnButtonFill(), QColor(QStringLiteral("#1c1c1e")));

    // Test White theme tokens
    config.setThemeStyle(QStringLiteral("white"));
    tokens.reloadTheme();
    QCOMPARE(tokens.textOnAccent(), QColor(Qt::white));
    QCOMPARE(tokens.textOnPrimary(), QColor(Qt::white));
    QCOMPARE(tokens.textOnError(), QColor(Qt::white));
    QCOMPARE(tokens.textOnHover(), QColor(Qt::black));
    QCOMPARE(tokens.textHighlighted(), QColor(Qt::white));
    QCOMPARE(tokens.textOnButtonFill(), QColor(Qt::white));

    // Test Noctalia theme tokens
    config.setThemeStyle(QStringLiteral("noctalia"));
    tokens.reloadTheme();
    QVERIFY(tokens.textOnAccent().isValid());
    QVERIFY(tokens.textOnPrimary().isValid());
    QVERIFY(tokens.textOnError().isValid());
    QVERIFY(tokens.textOnHover().isValid());
    QVERIFY(tokens.textOnSecondary().isValid());
    QVERIFY(tokens.textOnTertiary().isValid());
    QCOMPARE(tokens.textOnAccent(), tokens.textOnPrimary());
    QCOMPARE(tokens.textHighlighted(), tokens.textOnPrimary());
    QCOMPARE(tokens.textOnButtonFill(), tokens.textOnPrimary());
    QVERIFY(tokens.panel().isValid());

    const QString themeCachePath = QDir::homePath() + QStringLiteral("/.cache/quickshell/theme.json");
    QFile themeFile(themeCachePath);
    if (themeFile.exists() && themeFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QJsonObject themeJson = QJsonDocument::fromJson(themeFile.readAll()).object();
        const QString expectedBg = themeJson.value(QStringLiteral("terminalBackground")).toString().trimmed();
        if (!expectedBg.isEmpty()) {
            QCOMPARE(tokens.panel(), QColor(expectedBg));
        }
    }

    // Clean up
    config.setThemeStyle(QStringLiteral("black"));
    tokens.reloadTheme();
}

void UserConfigBackendTests::statusBarItemsDefaultsAndPersists()
{
    UserConfigBackend config;

    // Check defaults
    QCOMPARE(config.statusBarShowBattery(), true);
    QCOMPARE(config.statusBarShowCamera(), true);
    QCOMPARE(config.statusBarShowNotchMode(), true);
    QCOMPARE(config.statusBarShowDynamicResize(), true);
    QCOMPARE(config.statusBarShowEditMode(), true);
    QCOMPARE(config.statusBarShowSettings(), true);

    QSignalSpy batterySpy(&config, &UserConfigBackend::statusBarShowBatteryChanged);
    QSignalSpy cameraSpy(&config, &UserConfigBackend::statusBarShowCameraChanged);
    QSignalSpy notchModeSpy(&config, &UserConfigBackend::statusBarShowNotchModeChanged);

    config.setStatusBarShowBattery(false);
    QCOMPARE(batterySpy.count(), 1);
    QCOMPARE(config.statusBarShowBattery(), false);

    config.setStatusBarShowCamera(false);
    QCOMPARE(cameraSpy.count(), 1);
    QCOMPARE(config.statusBarShowCamera(), false);

    config.setStatusBarShowNotchMode(false);
    QCOMPARE(notchModeSpy.count(), 1);
    QCOMPARE(config.statusBarShowNotchMode(), false);

    // Verify persistence across new instance
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.statusBarShowBattery(), false);
    QCOMPARE(reloaded.statusBarShowCamera(), false);
    QCOMPARE(reloaded.statusBarShowNotchMode(), false);
    QCOMPARE(reloaded.statusBarShowDynamicResize(), true);

    // Restore defaults
    config.setStatusBarShowBattery(true);
    config.setStatusBarShowCamera(true);
    config.setStatusBarShowNotchMode(true);
    QCOMPARE(config.statusBarShowBattery(), true);
    QCOMPARE(config.statusBarShowCamera(), true);
    QCOMPARE(config.statusBarShowNotchMode(), true);
}

void UserConfigBackendTests::scrollTextOnlyOnHoverDefaultsAndPersists()
{
    UserConfigBackend config;

    // Check default
    QCOMPARE(config.scrollTextOnlyOnHover(), false);

    QSignalSpy spy(&config, &UserConfigBackend::scrollTextOnlyOnHoverChanged);

    config.setScrollTextOnlyOnHover(true);
    QCOMPARE(spy.count(), 1);
    QCOMPARE(config.scrollTextOnlyOnHover(), true);

    // Verify persistence across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.scrollTextOnlyOnHover(), true);

    // Restore default
    config.setScrollTextOnlyOnHover(false);
    QCOMPARE(config.scrollTextOnlyOnHover(), false);
}

void UserConfigBackendTests::textScrollSpeedDefaultsAndPersists()
{
    UserConfigBackend config;

    // Check default
    QCOMPARE(config.textScrollSpeed(), 17);
    QCOMPARE(config.claudeCodeScrollSpeed(), 17);

    QSignalSpy textSpy(&config, &UserConfigBackend::textScrollSpeedChanged);
    QSignalSpy claudeSpy(&config, &UserConfigBackend::claudeCodeScrollSpeedChanged);

    // Test setting via textScrollSpeed
    config.setTextScrollSpeed(35);
    QCOMPARE(config.textScrollSpeed(), 35);
    QCOMPARE(config.claudeCodeScrollSpeed(), 35);
    QCOMPARE(textSpy.count(), 1);
    QCOMPARE(claudeSpy.count(), 1);

    // Clamping: minimum 1
    config.setTextScrollSpeed(0);
    QCOMPARE(config.textScrollSpeed(), 1);
    QCOMPARE(config.claudeCodeScrollSpeed(), 1);

    // Clamping: maximum 100
    config.setTextScrollSpeed(150);
    QCOMPARE(config.textScrollSpeed(), 100);
    QCOMPARE(config.claudeCodeScrollSpeed(), 100);

    // Setting via legacy claudeCodeScrollSpeed alias
    config.setClaudeCodeScrollSpeed(42);
    QCOMPARE(config.textScrollSpeed(), 42);
    QCOMPARE(config.claudeCodeScrollSpeed(), 42);

    // Verify persistence across reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.textScrollSpeed(), 42);
    QCOMPARE(reloaded.claudeCodeScrollSpeed(), 42);

    // Restore default
    config.setTextScrollSpeed(17);
    QCOMPARE(config.textScrollSpeed(), 17);
}

void UserConfigBackendTests::notchClickCommandsDefaultsAndPersists()
{
    UserConfigBackend config;

    // 1. Default values: Right click defaults to "library", middle click to ""
    QCOMPARE(config.notchRightClickCommand(), QStringLiteral("library"));
    QCOMPARE(config.dynamicIslandRightClickCommand(), QStringLiteral("library"));
    QCOMPARE(config.notchMiddleClickCommand(), QStringLiteral(""));
    QCOMPARE(config.dynamicIslandMiddleClickCommand(), QStringLiteral(""));

    QSignalSpy rightSpy(&config, &UserConfigBackend::notchRightClickCommandChanged);
    QSignalSpy midSpy(&config, &UserConfigBackend::notchMiddleClickCommandChanged);

    // 2. Set via modern setters
    config.setNotchRightClickCommand(QStringLiteral("alacritty -e btop"));
    QCOMPARE(config.notchRightClickCommand(), QStringLiteral("alacritty -e btop"));
    QCOMPARE(config.dynamicIslandRightClickCommand(), QStringLiteral("alacritty -e btop"));
    QCOMPARE(rightSpy.count(), 1);

    config.setNotchMiddleClickCommand(QStringLiteral("nautilus"));
    QCOMPARE(config.notchMiddleClickCommand(), QStringLiteral("nautilus"));
    QCOMPARE(config.dynamicIslandMiddleClickCommand(), QStringLiteral("nautilus"));
    QCOMPARE(midSpy.count(), 1);

    // 3. Set via legacy backward-compatibility aliases
    config.setDynamicIslandRightClickCommand(QStringLiteral("custom-script.sh"));
    QCOMPARE(config.notchRightClickCommand(), QStringLiteral("custom-script.sh"));
    QCOMPARE(config.dynamicIslandRightClickCommand(), QStringLiteral("custom-script.sh"));
    QCOMPARE(rightSpy.count(), 2);

    config.setDynamicIslandMiddleClickCommand(QStringLiteral("library"));
    QCOMPARE(config.notchMiddleClickCommand(), QStringLiteral("library"));
    QCOMPARE(config.dynamicIslandMiddleClickCommand(), QStringLiteral("library"));
    QCOMPARE(midSpy.count(), 2);

    // 4. Verify persistence across new instance / reload
    UserConfigBackend reloaded;
    QCOMPARE(reloaded.notchRightClickCommand(), QStringLiteral("custom-script.sh"));
    QCOMPARE(reloaded.dynamicIslandRightClickCommand(), QStringLiteral("custom-script.sh"));
    QCOMPARE(reloaded.notchMiddleClickCommand(), QStringLiteral("library"));
    QCOMPARE(reloaded.dynamicIslandMiddleClickCommand(), QStringLiteral("library"));

    // 5. Restore defaults
    config.setNotchRightClickCommand(QStringLiteral("library"));
    config.setNotchMiddleClickCommand(QStringLiteral(""));
    QCOMPARE(config.notchRightClickCommand(), QStringLiteral("library"));
    QCOMPARE(config.notchMiddleClickCommand(), QStringLiteral(""));
}

void UserConfigBackendTests::swipeSettingsDefaultsAndClamping()
{
    UserConfigBackend config;

    // 1. Defaults
    QCOMPARE(config.pageSwipeDistance(), 50);
    QVERIFY(qFuzzyCompare(config.pageSwipeVelocity(), 0.35));
    QCOMPARE(config.notchSideSwipeThreshold(), 28);
    QCOMPARE(config.touchpadSwipeThreshold(), 12);
    QCOMPARE(config.circleSwipeDistanceThreshold(), 95);

    QSignalSpy distSpy(&config, &UserConfigBackend::pageSwipeDistanceChanged);
    QSignalSpy velSpy(&config, &UserConfigBackend::pageSwipeVelocityChanged);
    QSignalSpy notchSpy(&config, &UserConfigBackend::notchSideSwipeThresholdChanged);
    QSignalSpy touchSpy(&config, &UserConfigBackend::touchpadSwipeThresholdChanged);
    QSignalSpy circleSpy(&config, &UserConfigBackend::circleSwipeDistanceThresholdChanged);

    // 2. Set custom valid values
    config.setPageSwipeDistance(75);
    config.setPageSwipeVelocity(0.55);
    config.setNotchSideSwipeThreshold(35);
    config.setTouchpadSwipeThreshold(18);
    config.setCircleSwipeDistanceThreshold(120);

    QCOMPARE(config.pageSwipeDistance(), 75);
    QVERIFY(qFuzzyCompare(config.pageSwipeVelocity(), 0.55));
    QCOMPARE(config.notchSideSwipeThreshold(), 35);
    QCOMPARE(config.touchpadSwipeThreshold(), 18);
    QCOMPARE(config.circleSwipeDistanceThreshold(), 120);

    QCOMPARE(distSpy.count(), 1);
    QCOMPARE(velSpy.count(), 1);
    QCOMPARE(notchSpy.count(), 1);
    QCOMPARE(touchSpy.count(), 1);
    QCOMPARE(circleSpy.count(), 1);

    // 3. Clamping - below minimum
    config.setPageSwipeDistance(5);
    QCOMPARE(config.pageSwipeDistance(), 15);

    config.setPageSwipeVelocity(0.02);
    QVERIFY(qFuzzyCompare(config.pageSwipeVelocity(), 0.10));

    config.setNotchSideSwipeThreshold(2);
    QCOMPARE(config.notchSideSwipeThreshold(), 10);

    config.setTouchpadSwipeThreshold(1);
    QCOMPARE(config.touchpadSwipeThreshold(), 4);

    config.setCircleSwipeDistanceThreshold(10);
    QCOMPARE(config.circleSwipeDistanceThreshold(), 30);

    // 3. Clamping - above maximum
    config.setPageSwipeDistance(500);
    QCOMPARE(config.pageSwipeDistance(), 250);

    config.setPageSwipeVelocity(2.50);
    QVERIFY(qFuzzyCompare(config.pageSwipeVelocity(), 1.00));

    config.setNotchSideSwipeThreshold(99);
    QCOMPARE(config.notchSideSwipeThreshold(), 60);

    config.setTouchpadSwipeThreshold(100);
    QCOMPARE(config.touchpadSwipeThreshold(), 40);

    config.setCircleSwipeDistanceThreshold(500);
    QCOMPARE(config.circleSwipeDistanceThreshold(), 250);

    // 4. Persistence across reload
    config.setPageSwipeDistance(80);
    config.setPageSwipeVelocity(0.45);
    config.setNotchSideSwipeThreshold(32);
    config.setTouchpadSwipeThreshold(16);
    config.setCircleSwipeDistanceThreshold(110);

    UserConfigBackend reloaded;
    QCOMPARE(reloaded.pageSwipeDistance(), 80);
    QVERIFY(qFuzzyCompare(reloaded.pageSwipeVelocity(), 0.45));
    QCOMPARE(reloaded.notchSideSwipeThreshold(), 32);
    QCOMPARE(reloaded.touchpadSwipeThreshold(), 16);
    QCOMPARE(reloaded.circleSwipeDistanceThreshold(), 110);

    // 5. Restore defaults
    config.setPageSwipeDistance(50);
    config.setPageSwipeVelocity(0.35);
    config.setNotchSideSwipeThreshold(28);
    config.setTouchpadSwipeThreshold(12);
    config.setCircleSwipeDistanceThreshold(95);
}

void UserConfigBackendTests::animationSettingsDefaultsAndClamping()
{
    UserConfigBackend config;

    // 1. Defaults
    QVERIFY(qFuzzyCompare(config.islandSpringStiffness(), 4.0));
    QVERIFY(qFuzzyCompare(config.islandSpringDamping(), 0.33));
    QVERIFY(qFuzzyCompare(config.pageSettleSpring(), 4.5));
    QVERIFY(qFuzzyCompare(config.pageSettleDamping(), 0.78));
    QVERIFY(config.pageSettleResponse() > 0.35 && config.pageSettleResponse() < 0.38);
    QCOMPARE(config.swipeAnimationDuration(), 220);

    QSignalSpy islandSpringSpy(&config, &UserConfigBackend::islandSpringStiffnessChanged);
    QSignalSpy islandDampingSpy(&config, &UserConfigBackend::islandSpringDampingChanged);
    QSignalSpy pageSpringSpy(&config, &UserConfigBackend::pageSettleSpringChanged);
    QSignalSpy pageDampingSpy(&config, &UserConfigBackend::pageSettleDampingChanged);
    QSignalSpy durationSpy(&config, &UserConfigBackend::swipeAnimationDurationChanged);

    // 2. Set valid custom values
    config.setIslandSpringStiffness(6.5);
    config.setIslandSpringDamping(0.45);
    config.setPageSettleSpring(5.2);
    config.setPageSettleDamping(0.85);
    config.setSwipeAnimationDuration(300);

    QVERIFY(qFuzzyCompare(config.islandSpringStiffness(), 6.5));
    QVERIFY(qFuzzyCompare(config.islandSpringDamping(), 0.45));
    QVERIFY(qFuzzyCompare(config.pageSettleSpring(), 5.2));
    QVERIFY(qFuzzyCompare(config.pageSettleDamping(), 0.85));
    QCOMPARE(config.swipeAnimationDuration(), 300);

    QCOMPARE(islandSpringSpy.count(), 1);
    QCOMPARE(islandDampingSpy.count(), 1);
    QCOMPARE(pageSpringSpy.count(), 1);
    QCOMPARE(pageDampingSpy.count(), 1);
    QCOMPARE(durationSpy.count(), 1);

    // 3. Clamping - below minimum
    config.setIslandSpringStiffness(0.2);
    QVERIFY(qFuzzyCompare(config.islandSpringStiffness(), 1.0));

    config.setIslandSpringDamping(0.01);
    QVERIFY(qFuzzyCompare(config.islandSpringDamping(), 0.10));

    config.setPageSettleSpring(0.5);
    QVERIFY(qFuzzyCompare(config.pageSettleSpring(), 1.0));
    QVERIFY(qFuzzyCompare(config.pageSettleResponse(), 0.50));

    config.setPageSettleDamping(0.05);
    QVERIFY(qFuzzyCompare(config.pageSettleDamping(), 0.20));

    config.setSwipeAnimationDuration(20);
    QCOMPARE(config.swipeAnimationDuration(), 100);

    // 4. Clamping - above maximum
    config.setIslandSpringStiffness(25.0);
    QVERIFY(qFuzzyCompare(config.islandSpringStiffness(), 10.0));

    config.setIslandSpringDamping(2.50);
    QVERIFY(qFuzzyCompare(config.islandSpringDamping(), 1.00));

    config.setPageSettleSpring(30.0);
    QVERIFY(qFuzzyCompare(config.pageSettleSpring(), 10.0));
    QVERIFY(qFuzzyCompare(config.pageSettleResponse(), 0.16));

    config.setPageSettleDamping(1.90);
    QVERIFY(qFuzzyCompare(config.pageSettleDamping(), 1.00));

    config.setSwipeAnimationDuration(1500);
    QCOMPARE(config.swipeAnimationDuration(), 600);

    // 5. Persistence across reload
    config.setIslandSpringStiffness(5.5);
    config.setIslandSpringDamping(0.40);
    config.setPageSettleSpring(4.8);
    config.setPageSettleDamping(0.80);
    config.setSwipeAnimationDuration(260);

    UserConfigBackend reloaded;
    QVERIFY(qFuzzyCompare(reloaded.islandSpringStiffness(), 5.5));
    QVERIFY(qFuzzyCompare(reloaded.islandSpringDamping(), 0.40));
    QVERIFY(qFuzzyCompare(reloaded.pageSettleSpring(), 4.8));
    QVERIFY(qFuzzyCompare(reloaded.pageSettleDamping(), 0.80));
    QCOMPARE(reloaded.swipeAnimationDuration(), 260);

    // 6. Restore defaults
    config.setIslandSpringStiffness(4.0);
    config.setIslandSpringDamping(0.33);
    config.setPageSettleSpring(4.5);
    config.setPageSettleDamping(0.78);
    config.setSwipeAnimationDuration(220);
}

QTEST_MAIN(UserConfigBackendTests)
#include "user_config_backend_tests.moc"
