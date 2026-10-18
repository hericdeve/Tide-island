import QtQuick
import QtQuick.Controls
import IslandBackend

Rectangle {
    id: root

    property alias text: inputField.text
    property string placeholder: "Search..."
    property string icon: "󰍉"
    property bool showClearButton: true
    property real inputHeight: 32
    readonly property real defaultRadius: (widgetContext && widgetContext.cornerRadius !== undefined)
        ? widgetContext.cornerRadius
        : ((typeof UserConfig !== "undefined" && UserConfig && UserConfig.notchBottomCornerRadius !== undefined)
            ? UserConfig.notchBottomCornerRadius
            : StyleTokens.radiusPrompt)
    property real radiusOverride: defaultRadius
    property bool autoFocus: false
    property string submitLabel: ""
    property string submitIcon: ""
    property bool clearOnSubmit: false
    property var widgetContext: null

    readonly property bool hasActiveFocus: visible && inputField.activeFocus

    function forceFocus() {
        inputField.forceActiveFocus();
    }

    function releaseFocus() {
        inputField.focus = false;
    }

    onVisibleChanged: {
        if (!visible) {
            inputField.focus = false;
        }
    }
    readonly property bool hasSubmitButton: submitLabel !== "" || submitIcon !== ""

    signal accepted(string query)
    signal cleared()
    signal textEdited(string newText)
    readonly property string iconFont: widgetContext ? widgetContext.iconFontFamily : "monospace"
    readonly property string textFont: widgetContext ? widgetContext.textFontFamily : "sans-serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16

    height: inputHeight
    radius: radiusOverride
    color: StyleTokens.input
    border.width: inputField.activeFocus ? 1.0 : 0.0
    border.color: StyleTokens.accent

    Behavior on border.color {
        ColorAnimation { duration: StyleTokens.durationFast }
    }

    // Top Specular Glass Reflection
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        height: 1
        radius: Math.max(0, root.radius - 1)
        color: StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.65)
    }

    function submit() {
        if (inputField.text.trim().length > 0 || !clearOnSubmit) {
            root.accepted(inputField.text);
            if (clearOnSubmit) {
                inputField.text = "";
                root.cleared();
                root.textEdited("");
            }
        }
    }

    WidgetIconGlyph {
        id: leadIcon
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        glyph: root.icon
        size: Math.round(13 * root.bodyFontSize / 16.0)
        color: inputField.activeFocus ? StyleTokens.accent : StyleTokens.textTertiary
        widgetContext: root.widgetContext
    }

    Row {
        id: trailingControls
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        // Clear button
        Item {
            id: clearBtn
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            visible: root.showClearButton && inputField.text.length > 0

            Rectangle {
                id: clearCircle
                anchors.centerIn: parent
                width: 15
                height: 15
                radius: 7.5
                color: clearMouse.pressed
                    ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.24))
                    : (clearMouse.containsMouse
                        ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.15))
                        : (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)))
                scale: clearMouse.pressed ? 0.90 : (clearMouse.containsMouse ? 1.08 : 1.0)

                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 100 } }

                WidgetIconGlyph {
                    anchors.centerIn: parent
                    glyph: "󰅖"
                    size: 8
                    color: StyleTokens.isDark ? "#d1d1d6" : "#48484a"
                    widgetContext: root.widgetContext
                }
            }

            MouseArea {
                id: clearMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    inputField.text = "";
                    root.cleared();
                    root.textEdited("");
                }
            }
        }

        // Optional submit action button
        WidgetActionButton {
            id: submitBtn
            visible: root.hasSubmitButton
            anchors.verticalCenter: parent.verticalCenter
            variant: root.submitLabel !== "" ? "capsule" : "icon"
            icon: root.submitIcon !== "" ? root.submitIcon : "󰄬"
            label: root.submitLabel
            buttonStyle: "primary"
            height: Math.max(22, root.inputHeight - 8)
            widgetContext: root.widgetContext
            onClicked: root.submit()
        }
    }

    TextInput {
        id: inputField
        anchors.left: leadIcon.right
        anchors.leftMargin: 8
        anchors.right: trailingControls.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        font.family: root.textFont
        font.pixelSize: Math.round(13 * root.bodyFontSize / 16.0)
        color: StyleTokens.textPrimary
        selectionColor: StyleTokens.accentSoft
        selectedTextColor: StyleTokens.textPrimary
        clip: true
        verticalAlignment: TextInput.AlignVCenter

        WidgetTextView {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: root.placeholder
            role: "caption"
            colorOverride: StyleTokens.textTertiary
            visible: inputField.text.length === 0
            widgetContext: root.widgetContext
        }

        onTextEdited: {
            root.textEdited(inputField.text);
        }

        onAccepted: {
            root.submit();
        }

        Component.onCompleted: {
            if (root.autoFocus)
                inputField.forceActiveFocus();
        }
    }
}
