import QtQuick
import IslandBackend
import "../components"

Rectangle {
    id: root

    property var statsData: null
    property var widgetContext: null

    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int titleFontSize: widgetContext ? widgetContext.titleFontSize : 20
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property int karma: statsData ? Number(statsData.karma || 0) : 0
    readonly property string karmaTrend: statsData ? String(statsData.karmaTrend || "neutral") : "neutral"
    readonly property int completedTotal: statsData ? Number(statsData.completedCount || 0) : 0
    readonly property int dailyGoal: statsData ? Number(statsData.dailyGoal || 5) : 5
    readonly property int weeklyGoal: statsData ? Number(statsData.weeklyGoal || 30) : 30
    readonly property int streakDays: statsData ? Number(statsData.dailyStreakCount || 0) : 0
    readonly property real cornerRadius: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
        ? UserConfig.notchBottomCornerRadius
        : (widgetContext && widgetContext.cornerRadius !== undefined ? widgetContext.cornerRadius : StyleTokens.radiusModule)

    color: StyleTokens.module
    radius: Math.max(0, root.cornerRadius)
    border.width: 0
    clip: true

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // ── Top Header ────────────────────────────────────────────────────────
        Row {
            width: parent.width
            height: 24
            spacing: 8

            WidgetIconGlyph {
                anchors.verticalCenter: parent.verticalCenter
                glyph: "󰓹"
                size: 16
                color: StyleTokens.accent
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                anchors.verticalCenter: parent.verticalCenter
                role: "title"
                text: "Productivity & Karma"
                widgetContext: root.widgetContext
            }
        }

        // ── Hero Metrics Row ──────────────────────────────────────────────────
        Row {
            width: parent.width
            spacing: 16

            // Radial Ring for Goal
            Item {
                width: 60
                height: 60

                WidgetProgressRing {
                    anchors.fill: parent
                    value: Math.min(1.0, root.dailyGoal > 0 ? (root.streakDays / root.dailyGoal) : 0.0)
                    fillColor: StyleTokens.accent
                    trackColor: StyleTokens.track
                    strokeWidth: 4.0
                }

                WidgetIconGlyph {
                    anchors.centerIn: parent
                    glyph: "󰄲"
                    size: 18
                    color: StyleTokens.accent
                    widgetContext: root.widgetContext
                }
            }

            // Karma Metric & Trend
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Row {
                    spacing: 6

                    WidgetTextView {
                        role: "hero"
                        text: root.karma.toLocaleString()
                        colorOverride: StyleTokens.textPrimary
                        widgetContext: root.widgetContext
                    }

                    // Trend Indicator
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: root.karmaTrend === "up" ? "󰁞" : (root.karmaTrend === "down" ? "󰁆" : "󰁔")
                            size: 14
                            color: root.karmaTrend === "up" ? StyleTokens.success : (root.karmaTrend === "down" ? StyleTokens.danger : StyleTokens.textTertiary)
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "caption"
                            text: root.karmaTrend.toUpperCase()
                            colorOverride: root.karmaTrend === "up" ? StyleTokens.success : (root.karmaTrend === "down" ? StyleTokens.danger : StyleTokens.textTertiary)
                            widgetContext: root.widgetContext
                        }
                    }
                }

                WidgetTextView {
                    role: "caption"
                    text: "Total Karma Points"
                    colorOverride: StyleTokens.textSecondary
                    widgetContext: root.widgetContext
                }
            }
        }

        // ── Secondary Metric Chips Row ────────────────────────────────────────
        Row {
            width: parent.width
            spacing: 12

            // Total Completed Badge
            Rectangle {
                height: 32
                width: parent.width / 2 - 6
                radius: Math.min(height / 2, Math.max(0, Math.round(root.cornerRadius * 0.85)))
                color: StyleTokens.input
                border.width: 0
                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰄬"
                        size: 12
                        color: StyleTokens.success
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "body"
                        text: root.completedTotal.toLocaleString() + " Completed"
                        colorOverride: StyleTokens.textPrimary
                        widgetContext: root.widgetContext
                    }
                }
            }

            // Streak Badge
            Rectangle {
                height: 32
                width: parent.width / 2 - 6
                radius: Math.min(height / 2, Math.max(0, Math.round(root.cornerRadius * 0.85)))
                color: StyleTokens.input
                border.width: 0
                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    WidgetIconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "󰈸"
                        size: 12
                        color: StyleTokens.accent
                        widgetContext: root.widgetContext
                    }

                    WidgetTextView {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "body"
                        text: root.streakDays + " Day Streak"
                        colorOverride: StyleTokens.textPrimary
                        widgetContext: root.widgetContext
                    }
                }
            }
        }

        // ── Weekly Goal Progress Bar ──────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 4

            Row {
                width: parent.width

                WidgetTextView {
                    role: "caption"
                    text: "Weekly Goal Target (" + root.weeklyGoal + " tasks)"
                    colorOverride: StyleTokens.textSecondary
                    widgetContext: root.widgetContext
                }
            }

            WidgetProgressBar {
                width: parent.width
                value: 0.35
                fillColor: StyleTokens.accent
                trackColor: StyleTokens.track
            }
        }
    }
}
