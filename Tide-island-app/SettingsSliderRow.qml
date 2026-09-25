import QtQuick
import QtQuick.Controls
import TideIsland 1.0

Item {
    id: root

    property string title: ""
    property string description: ""
    property string keyName: ""
    property real minimumValue: 0
    property real maximumValue: 100
    property real stepSize: 1
    property real fallbackValue: 0
    property string suffix: ""
    property int decimals: 0
    property real value: {
        ConfigStore.revision;
        const val = Number(ConfigStore.value(keyName, fallbackValue));
        return isNaN(val) ? fallbackValue : Math.max(minimumValue, Math.min(maximumValue, val));
    }

    height: 52
    width: parent ? parent.width : 300

    function commitValue(val) {
        const rounded = Number((Math.round(val / stepSize) * stepSize).toFixed(decimals > 0 ? decimals : 0));
        const clamped = Math.max(minimumValue, Math.min(maximumValue, rounded));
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
        spacing: 12

        Slider {
            id: slider
            anchors.verticalCenter: parent.verticalCenter
            width: 140
            from: root.minimumValue
            to: root.maximumValue
            stepSize: root.stepSize
            value: root.value

            background: Rectangle {
                x: slider.leftPadding
                y: slider.topPadding + slider.availableHeight / 2 - height / 2
                implicitWidth: 140
                implicitHeight: 6
                width: slider.availableWidth
                height: implicitHeight
                radius: 3
                color: Theme.inputBorderColor

                Rectangle {
                    width: slider.visualPosition * parent.width
                    height: parent.height
                    color: Theme.accentColor
                    radius: 3
                }
            }

            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: slider.topPadding + slider.availableHeight / 2 - height / 2
                implicitWidth: 18
                implicitHeight: 18
                radius: 9
                color: slider.pressed ? Theme.buttonPressedColor : (slider.hovered ? Theme.buttonHoverColor : Theme.buttonColor)
                border.width: 1
                border.color: Theme.cardBgColor

                Behavior on color { ColorAnimation { duration: Theme.animationDuration } }
            }

            onMoved: root.commitValue(slider.value)
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 54
            height: 28
            radius: 6
            color: Theme.inputBgColor
            border.width: 1
            border.color: Theme.inputBorderColor

            Text {
                anchors.centerIn: parent
                text: (root.decimals > 0 ? slider.value.toFixed(root.decimals) : Math.round(slider.value)) + root.suffix
                color: Theme.textColor
                font.family: Theme.textFontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
    }
}