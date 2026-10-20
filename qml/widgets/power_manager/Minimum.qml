import QtQuick
import IslandBackend
import "."
import "../components"

Item {
    id: root

    property var widgetContext: null
    property int slotSpan: 1
    property bool isEditMode: false

    readonly property int profileId: PowerManagerService.currentProfileId
    readonly property string profileName: PowerManagerService.currentProfileName || "Power"
    readonly property string thermalLabel: PowerManagerService.thermalProfileLabel
    readonly property string powerSource: PowerManagerService.powerSource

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

    readonly property real requestedContentWidth: Math.min(220, Math.max(80, contentRow.implicitWidth + 24))
    readonly property real requestedContentHeight: 0

    anchors.fill: parent

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        WidgetIconGlyph {
            glyph: root.profileGlyph
            size: 13
            color: root.profileColor
            widgetContext: root.widgetContext
            anchors.verticalCenter: parent.verticalCenter
        }

        WidgetTextView {
            id: profileNameText
            text: root.profileName
            role: "body"
            colorOverride: StyleTokens.textPrimary
            tabularFigures: true
            overflowMode: "elide"
            widgetContext: root.widgetContext
            anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
            id: thermalBadge
            visible: root.thermalLabel.length > 0
            height: 16
            width: thermalText.measuredWidth + 8
            radius: 8
            color: StyleTokens.track
            anchors.verticalCenter: parent.verticalCenter

            WidgetTextView {
                id: thermalText
                anchors.centerIn: parent
                text: root.thermalLabel
                role: "caption"
                overflowMode: "elide"
                colorOverride: StyleTokens.textSecondary
                widgetContext: root.widgetContext
            }
        }
    }
}
