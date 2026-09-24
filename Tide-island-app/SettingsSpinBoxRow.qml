import QtQuick
import QtQuick.Controls
import TideIsland 1.0

Item {
    id: root

    property string title: ""
    property string description: ""
    property string keyName: ""
    property int minimumValue: 0
    property int maximumValue: 100
    property int stepSize: 1
    property int fallbackValue: 0
    property string suffix: ""
    property int value: {
        ConfigStore.revision;
        const val = parseInt(ConfigStore.value(keyName, fallbackValue), 10);
        return isNaN(val) ? fallbackValue : Math.max(minimumValue, Math.min(maximumValue, val));
    }

    height: 52
    width: parent ? parent.width : 300

    function commitValue(val) {
        const clamped = Math.max(minimumValue, Math.min(maximumValue, val));
        ConfigStore.setValue(keyName, clamped);
        ConfigStore.save();
    }

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: controlRow.left
        anchors.rightMargin: 16
        spacing: 3

        Text {
            text: root.title
            font.family: Theme.textFontFamily
            font.pixelSize: 16
            color: Theme.textColor
        }

        Text {
            text: root.description
            font.family: Theme.textFontFamily
            font.pixelSize: 13
            color: Theme.subtleTextColor
            width: parent.width
            elide: Text.ElideRight
            visible: text.length > 0
        }
    }

    Row {
        id: controlRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Rectangle {
            width: 30
            height: 30
            radius: 6
            color: decMouse.pressed ? Theme.controlPressedColor : (decMouse.containsMouse ? Theme.controlHoverColor : Theme.inputBgColor)
            border.width: 1
            border.color: Theme.inputBorderColor
            enabled: root.value > root.minimumValue
            opacity: enabled ? 1.0 : 0.4

            Text {
                anchors.centerIn: parent
                text: "−"
                color: Theme.textColor
                font.pixelSize: 15
                font.weight: Font.Bold
            }

            MouseArea {
                id: decMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.commitValue(root.value - root.stepSize)
            }
        }

        Rectangle {
            width: 56
            height: 30
            radius: 6
            color: Theme.inputBgColor
            border.width: 1
            border.color: Theme.inputBorderColor

            Text {
                anchors.centerIn: parent
                text: root.value + root.suffix
                color: Theme.textColor
                font.family: Theme.textFontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }

        Rectangle {
            width: 30
            height: 30
            radius: 6
            color: incMouse.pressed ? Theme.controlPressedColor : (incMouse.containsMouse ? Theme.controlHoverColor : Theme.inputBgColor)
            border.width: 1
            border.color: Theme.inputBorderColor
            enabled: root.value < root.maximumValue
            opacity: enabled ? 1.0 : 0.4

            Text {
                anchors.centerIn: parent
                text: "+"
                color: Theme.textColor
                font.pixelSize: 15
                font.weight: Font.Bold
            }

            MouseArea {
                id: incMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.commitValue(root.value + root.stepSize)
            }
        }
    }
}