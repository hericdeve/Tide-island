import QtQuick
import QtQuick.Controls
import TideIsland 1.0

PagePanel {
    id: root

    Flickable {
        id: scroller
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.height
        boundsBehavior: Flickable.StopAtBounds
        boundsMovement: Flickable.StopAtBounds
        interactive: true

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 8
            contentItem: Rectangle {
                implicitWidth: 6
                radius: 3
                color: Theme.splitLineColor
                opacity: parent.active ? 0.8 : 0.4
                Behavior on opacity { NumberAnimation { duration: Theme.animationDuration } }
            }
        }

        WheelHandler {
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

            onWheel: function(event) {
                const rawDelta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 120 * 64
                const maxY = Math.max(0, scroller.contentHeight - scroller.height)
                scroller.contentY = Math.max(0, Math.min(maxY, scroller.contentY - rawDelta))
                event.accepted = true
            }
        }

        Item {
            id: content
            width: scroller.width
            height: timingPanel.y + timingPanel.height + 40

            Text {
                id: title
                text: "Animations & Physics"
                x: 32
                y: 50
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 30
            }

            // 1. Island Capsule Spring Physics
            Text {
                id: islandPhysicsTitle
                text: "Island Capsule Physics"
                anchors.top: title.bottom
                anchors.topMargin: 40
                anchors.left: parent.left
                anchors.leftMargin: 32
                anchors.right: parent.right
                anchors.rightMargin: 40
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 23
            }

            Rectangle {
                id: islandPhysicsPanel
                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: islandPhysicsTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: islandPhysicsColumn.implicitHeight + 36

                Column {
                    id: islandPhysicsColumn
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 16

                    SettingsSliderRow {
                        title: "Capsule Spring Stiffness"
                        description: "Responsiveness and frequency of the island capsule expansion and morphing spring"
                        keyName: "islandSpringStiffness"
                        fallbackValue: 4.0
                        minimumValue: 1.0
                        maximumValue: 10.0
                        stepSize: 0.1
                        decimals: 1
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    SettingsSliderRow {
                        title: "Capsule Spring Damping"
                        description: "Damping ratio of capsule morphing (lower creates bouncy overshoot, higher settles smoothly)"
                        keyName: "islandSpringDamping"
                        fallbackValue: 0.33
                        minimumValue: 0.10
                        maximumValue: 1.00
                        stepSize: 0.02
                        decimals: 2
                        width: parent.width
                    }
                }
            }

            // 2. Widget Page Settle Physics
            Text {
                id: pagePhysicsTitle
                text: "Widget Page Settle Physics"
                anchors.top: islandPhysicsPanel.bottom
                anchors.topMargin: 34
                anchors.left: parent.left
                anchors.leftMargin: 32
                anchors.right: parent.right
                anchors.rightMargin: 40
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 23
            }

            Rectangle {
                id: pagePhysicsPanel
                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: pagePhysicsTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: pagePhysicsColumn.implicitHeight + 36

                Column {
                    id: pagePhysicsColumn
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 16

                    SettingsSliderRow {
                        title: "Page Settle Stiffness"
                        description: "Stiffness and speed of the spring when settling widget pages into place"
                        keyName: "pageSettleSpring"
                        fallbackValue: 4.5
                        minimumValue: 1.0
                        maximumValue: 10.0
                        stepSize: 0.1
                        decimals: 1
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    SettingsSliderRow {
                        title: "Page Settle Damping"
                        description: "Damping ratio for page settling (0.34 matches the bouncy feel of the island capsule, higher settles with less bounce)"
                        keyName: "pageSettleDamping"
                        fallbackValue: 0.34
                        minimumValue: 0.10
                        maximumValue: 1.00
                        stepSize: 0.02
                        decimals: 2
                        width: parent.width
                    }
                }
            }

            // 3. Transition Timings
            Text {
                id: timingTitle
                text: "Transition Timings"
                anchors.top: pagePhysicsPanel.bottom
                anchors.topMargin: 34
                anchors.left: parent.left
                anchors.leftMargin: 32
                anchors.right: parent.right
                anchors.rightMargin: 40
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 23
            }

            Rectangle {
                id: timingPanel
                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: timingTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: timingColumn.implicitHeight + 36

                Column {
                    id: timingColumn
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 16

                    SettingsSpinBoxRow {
                        title: "Transition Duration"
                        description: "Base duration for programmatic page switches and discrete wheel transitions"
                        keyName: "swipeAnimationDuration"
                        fallbackValue: 220
                        minimumValue: 100
                        maximumValue: 600
                        stepSize: 10
                        suffix: " ms"
                        width: parent.width
                    }
                }
            }
        }
    }

    component SplitLine: Rectangle {
        height: 1
        color: Theme.splitLineColor
    }
}
