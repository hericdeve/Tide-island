import QtQuick
import IslandBackend
import "../components"

Item {
    id: root

    // ── Standard Widget Contract ─────────────────────────────────────────────
    property var widgetContext: null
    property int slotSpan: 1
    property bool isEditMode: false

    readonly property real diameter: widgetContext ? widgetContext.circleDiameter : Math.min(width, height)
    readonly property real requestedContentHeight: 0
    readonly property real requestedContentWidth: 0

    // ── Convenience Typography & Metrics ─────────────────────────────────────
    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property int overdueCount: TodoistBackend.overdueTaskCount
    readonly property int todayCount: TodoistBackend.todayTaskCount
    readonly property var stats: TodoistBackend.stats
    readonly property int dailyGoal: (stats && stats.dailyGoal) ? Number(stats.dailyGoal) : 5
    readonly property int dailyStreak: (stats && stats.dailyStreakCount) ? Number(stats.dailyStreakCount) : 0
    readonly property real progressValue: Math.min(1.0, dailyGoal > 0 ? (dailyStreak / dailyGoal) : 0.0)

    anchors.fill: parent
    clip: true

    // Radial Progress Border
    WidgetProgressRing {
        anchors.fill: parent
        value: root.progressValue
        fillColor: root.overdueCount > 0 ? StyleTokens.danger : StyleTokens.accent
        trackColor: StyleTokens.track
        strokeWidth: 3.0
    }

    // Centered Complication Glyph & Label
    Column {
        anchors.centerIn: parent
        spacing: 1

        WidgetIconGlyph {
            anchors.horizontalCenter: parent.horizontalCenter
            glyph: "󰄲"
            size: 13
            color: root.overdueCount > 0 ? StyleTokens.danger : "#de4c4a"
            widgetContext: root.widgetContext
        }

        WidgetTextView {
            anchors.horizontalCenter: parent.horizontalCenter
            role: "metric"
            text: root.overdueCount > 0 ? String(root.overdueCount) : (root.todayCount > 0 ? String(root.todayCount) : "󰄬")
            colorOverride: root.overdueCount > 0 ? StyleTokens.danger : StyleTokens.textPrimary
            widgetContext: root.widgetContext
        }
    }
}
