import QtQuick
import IslandBackend
import "../components"

Item {
    id: root

    // ── Standard Widget Contract ─────────────────────────────────────────────
    property var widgetContext: null
    property int slotSpan: 1
    property bool isEditMode: false

    // ── Dynamic Width Morphing Protocol ──────────────────────────────────────
    readonly property real requestedContentWidth: Math.min(260, Math.max(90, statusTextView.measuredWidth + 44))
    readonly property real requestedContentHeight: 0

    // ── Convenience Typography & Metrics ─────────────────────────────────────
    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property int overdueCount: TodoistBackend.overdueTaskCount
    readonly property int todayCount: TodoistBackend.todayTaskCount
    readonly property bool hasOverdue: overdueCount > 0
    readonly property bool hasToday: todayCount > 0

    readonly property string statusText: {
        if (hasOverdue)
            return overdueCount + " overdue";
        if (hasToday)
            return todayCount + " due today";
        return "All clear";
    }

    readonly property color statusColor: {
        if (hasOverdue)
            return StyleTokens.danger;
        if (hasToday)
            return StyleTokens.textPrimary;
        return StyleTokens.success;
    }

    anchors.fill: parent
    clip: true

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        WidgetIconGlyph {
            anchors.verticalCenter: parent.verticalCenter
            glyph: "󰄲"
            size: 14
            color: root.hasOverdue ? StyleTokens.danger : (root.hasToday ? "#de4c4a" : StyleTokens.success)
            widgetContext: root.widgetContext
        }

        WidgetTextView {
            id: statusTextView
            anchors.verticalCenter: parent.verticalCenter
            role: "body"
            text: root.statusText
            colorOverride: root.statusColor
            overflowMode: "elide"
            maximumLineCount: 1
            widgetContext: root.widgetContext
        }
    }
}
