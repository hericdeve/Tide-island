import QtQuick
import IslandBackend
import "../components"

Item {
    id: root

    property var widgetContext: null
    property int slotSpan: 1
    property bool isEditMode: false

    readonly property bool connected: PomotroidBackend.connected
    readonly property bool isRunning: PomotroidBackend.running
    readonly property bool isPaused: PomotroidBackend.paused
    readonly property bool hasEvent: !isRunning && !isPaused && PomotroidBackend.hasCalendarEvent
    readonly property string roundType: PomotroidBackend.roundType
    readonly property int remainingSeconds: PomotroidBackend.remainingSeconds
    readonly property int roundNumber: PomotroidBackend.roundNumber
    readonly property int roundsTotal: PomotroidBackend.roundsTotal
    readonly property string subject: PomotroidBackend.subject

    readonly property bool isWork: roundType === "work"
    readonly property bool isLongBreak: roundType === "long-break"
    readonly property color themeColor: !connected ? StyleTokens.textDisabled : (isWork ? StyleTokens.danger : (isLongBreak ? StyleTokens.accent : StyleTokens.success))
    readonly property color themeColorBg: Qt.rgba(themeColor.r, themeColor.g, themeColor.b, 0.18)

    readonly property color eventColor: PomotroidBackend.calendarEventColor ? PomotroidBackend.calendarEventColor : StyleTokens.accent
    readonly property color eventBadgeBg: Qt.rgba(eventColor.r, eventColor.g, eventColor.b, 0.18)

    readonly property string timeDisplay: PomotroidBackend.formatTime(root.remainingSeconds)

    readonly property real requestedContentWidth: Math.min(240, Math.max(120, mainMetricText.measuredWidth + (badgeRect.visible ? badgeRect.width + textRow.spacing : 0) + 24))
    readonly property real requestedContentHeight: 0

    readonly property string badgeContent: {
        if (root.hasEvent) {
            var remSecs = PomotroidBackend.calendarEventRemainingSeconds;
            var remMins = Math.ceil(remSecs / 60);
            var timeStr = remMins > 0 ? (remMins + "m") : PomotroidBackend.calendarEventEndTime;
            if (PomotroidBackend.calendarEventCount > 1) {
                return timeStr + " · " + (PomotroidBackend.selectedCalendarEventIndex + 1) + "/" + PomotroidBackend.calendarEventCount;
            }
            return timeStr + " left";
        }
        if (root.subject !== "") {
            if (PomotroidBackend.subjectTopic !== "") {
                return root.subject + " · " + PomotroidBackend.subjectTopic;
            }
            return root.subject;
        }
        return root.roundNumber + "/" + root.roundsTotal;
    }

    anchors.fill: parent

    Row {
        id: textRow
        anchors.centerIn: parent
        spacing: 6

        WidgetTextView {
            id: mainMetricText
            text: {
                if (root.hasEvent) {
                    return PomotroidBackend.calendarEventName;
                }
                return root.connected ? root.timeDisplay : "Pomotroid";
            }
            role: "metric"
            colorOverride: {
                if (!root.connected)
                    return StyleTokens.textSecondary;
                if (root.hasEvent)
                    return StyleTokens.textPrimaryBright;
                if (root.isPaused)
                    return StyleTokens.textMuted;
                if (root.isRunning)
                    return root.themeColor;
                return StyleTokens.textPrimaryBright;
            }
            opacity: root.isPaused ? 0.75 : 1.0
            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }
            overflowMode: root.hasEvent ? "marquee" : "clip"
            width: root.hasEvent ? Math.min(measuredWidth, Math.max(0, root.width - (badgeRect.visible ? badgeRect.width + 12 : 12))) : measuredWidth
            widgetContext: root.widgetContext
            anchors.verticalCenter: parent.verticalCenter
        }

        // Secondary badge (subject or round fraction or event info)
        Rectangle {
            id: badgeRect
            visible: root.connected || root.hasEvent
            height: 18
            readonly property real maxBadgeWidth: Math.max(24, root.width - mainMetricText.width - 20)
            width: Math.min(badgeText.measuredWidth + 12, maxBadgeWidth)
            radius: 9
            color: {
                if (root.hasEvent)
                    return root.eventBadgeBg;
                if (root.isRunning)
                    return root.themeColorBg;
                return StyleTokens.track;
            }
            opacity: root.isPaused ? 0.75 : 1.0
            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }
            anchors.verticalCenter: parent.verticalCenter

            WidgetTextView {
                id: badgeText
                anchors.centerIn: parent
                text: root.badgeContent
                role: "caption"
                overflowMode: "elide"
                width: Math.max(0, badgeRect.width - 12)
                horizontalAlignment: Text.AlignHCenter
                colorOverride: {
                    if (root.hasEvent)
                        return root.eventColor;
                    if (root.isRunning)
                        return root.themeColor;
                    if (root.isPaused)
                        return StyleTokens.textMuted;
                    return StyleTokens.textPrimary;
                }
                widgetContext: root.widgetContext
            }
        }
    }
}
