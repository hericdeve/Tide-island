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
            height: islandGesturePanel.y + islandGesturePanel.height + 40

            Text {
                id: title
                text: "Gestures & Navigation"
                x: 32
                y: 50
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 30
            }

            // 1. Page Switching Gestures
            Text {
                id: pageSwipeTitle
                text: "Page Switching Gestures"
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
                id: pageSwipePanel
                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: pageSwipeTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: pageSwipeColumn.implicitHeight + 36

                Column {
                    id: pageSwipeColumn
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 16

                    SettingsSpinBoxRow {
                        title: "Page Drag Distance"
                        description: "Minimum drag distance required to switch widget pages on release"
                        keyName: "pageSwipeDistance"
                        fallbackValue: 50
                        minimumValue: 15
                        maximumValue: 250
                        stepSize: 5
                        suffix: " px"
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    SettingsSliderRow {
                        title: "Page Flick Velocity"
                        description: "Minimum flick velocity required to switch pages during a fast swipe"
                        keyName: "pageSwipeVelocity"
                        fallbackValue: 0.35
                        minimumValue: 0.10
                        maximumValue: 1.00
                        stepSize: 0.05
                        decimals: 2
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    SettingsSpinBoxRow {
                        title: "Touchpad & Wheel Delta"
                        description: "Accumulated horizontal scroll delta required to switch pages (lower is more sensitive)"
                        keyName: "touchpadSwipeThreshold"
                        fallbackValue: 12
                        minimumValue: 4
                        maximumValue: 40
                        stepSize: 1
                        suffix: ""
                        width: parent.width
                    }
                }
            }

            // 2. Notch & Dynamic Island Gestures
            Text {
                id: islandGestureTitle
                text: "Notch & Dynamic Island Gestures"
                anchors.top: pageSwipePanel.bottom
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
                id: islandGesturePanel
                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: islandGestureTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: islandGestureColumn.implicitHeight + 36

                Column {
                    id: islandGestureColumn
                    anchors.top: parent.top
                    anchors.topMargin: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 16

                    SettingsSliderRow {
                        title: "Side-Swipe Activation (%)"
                        description: "Drag distance percentage to activate Custom Left Actions or Live Lyrics on the island"
                        keyName: "notchSideSwipeThreshold"
                        fallbackValue: 28
                        minimumValue: 10
                        maximumValue: 60
                        stepSize: 1
                        suffix: "%"
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    SettingsSpinBoxRow {
                        title: "Circle Mode Swipe Distance"
                        description: "Swipe distance threshold required to cycle pages in Circle notch mode"
                        keyName: "circleSwipeDistanceThreshold"
                        fallbackValue: 95
                        minimumValue: 30
                        maximumValue: 250
                        stepSize: 5
                        suffix: " px"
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
