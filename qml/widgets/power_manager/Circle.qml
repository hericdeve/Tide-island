import QtQuick
import IslandBackend
import "."
import "../components"

Item {
    id: root

    property var widgetContext: null
    property int slotSpan: 1
    property bool isEditMode: false

    readonly property real diameter: (widgetContext && widgetContext.circleDiameter !== undefined && widgetContext.circleDiameter > 0)
        ? widgetContext.circleDiameter
        : Math.min(width, height)

    readonly property int profileId: PowerManagerService.currentProfileId
    readonly property int totalProfiles: Math.max(1, PowerManagerService.profiles.length)

    readonly property real progressValue: {
        if (!PowerManagerService.isLoaded || profileId < 0) return 0.2;
        return Math.min(1.0, Math.max(0.05, (profileId + 1) / Number(totalProfiles)));
    }

    readonly property string profileGlyph: {
        if (profileId <= 0) return "󰚥";
        if (profileId >= 3) return "󰓅";
        return "󰌪";
    }

    readonly property color profileColor: {
        if (profileId <= 0) return StyleTokens.success;
        if (profileId >= 3) return StyleTokens.danger;
        return StyleTokens.accent;
    }

    readonly property string shortCode: {
        if (profileId <= 0) return "SAVE";
        if (profileId === 1) return "QUIET";
        if (profileId === 2) return "BAL";
        if (profileId >= 3) return "PERF";
        return "PWR";
    }

    anchors.fill: parent

    WidgetProgressRing {
        anchors.fill: parent
        value: root.progressValue
        fillColor: root.profileColor
        trackColor: StyleTokens.track
        strokeWidth: Math.max(2.5, Math.min(4.0, root.diameter * 0.065))
    }

    Column {
        anchors.centerIn: parent
        spacing: 1

        WidgetIconGlyph {
            anchors.horizontalCenter: parent.horizontalCenter
            glyph: root.profileGlyph
            size: Math.max(10, Math.min(14, Math.round(root.diameter * 0.28)))
            color: root.profileColor
            widgetContext: root.widgetContext
        }

        WidgetTextView {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.shortCode
            role: "caption"
            fontSizeOverride: Math.max(8, Math.min(10, Math.round(root.diameter * 0.2)))
            fontWeightOverride: Font.Bold
            colorOverride: StyleTokens.textPrimary
            widgetContext: root.widgetContext
        }
    }
}
