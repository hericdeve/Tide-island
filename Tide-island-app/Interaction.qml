import QtQuick
import QtQuick.Controls
import TideIsland 1.0

PagePanel {
    id: root

    readonly property string playerAction: "toggleExpandedPlayer"
    readonly property string controlAction: "toggleControlCenter"
    readonly property string clipboardAction: "toggleClipboard"
    readonly property var mouseButtonOptions: [
        { "label": "Left", "value": 1 },
        { "label": "Middle", "value": 2 },
        { "label": "Right", "value": 3 }
    ]
    readonly property var hoverActionOptions: [
        { "label": "Disabled", "value": 0 },
        { "label": "Expanded Notch", "value": 1 },
        { "label": "Control Center", "value": 2 },
        { "label": "Widget Library", "value": 3 }
    ]
    readonly property var playerPaneRestoreOptions: [
        { "label": "Home", "value": 0 },
        { "label": "Remember Last", "value": 1 }
    ]

    property int revision: 0

    function intValue(key, fallback) {
        return String(ConfigStore.value(key, fallback))
    }

    function saveInt(key, value, fallback, minimumValue, maximumValue) {
        if (String(value).trim().length === 0)
            return fallback

        const parsedValue = Number(value)
        if (isNaN(parsedValue))
            return fallback

        const roundedValue = Math.min(maximumValue, Math.max(minimumValue, Math.round(parsedValue)))
        ConfigStore.setValue(key, roundedValue)
        ConfigStore.save()
        return roundedValue
    }

    function textValue(key, fallback) {
        revision
        let val = ConfigStore.value(key, "")
        if ((val === "" || val === undefined) && key === "notchRightClickCommand") {
            val = ConfigStore.value("dynamicIslandRightClickCommand", "")
        } else if ((val === "" || val === undefined) && key === "notchMiddleClickCommand") {
            val = ConfigStore.value("dynamicIslandMiddleClickCommand", "")
        }
        return (val !== "" && val !== undefined) ? String(val) : fallback
    }

    function saveClickCommand(key, value, fallback) {
        const trimmed = String(value === undefined || value === null ? "" : value).trim()
        const finalVal = trimmed.length > 0 ? trimmed : fallback
        ConfigStore.setValue(key, finalVal)
        if (key === "notchRightClickCommand") {
            ConfigStore.setValue("dynamicIslandRightClickCommand", finalVal)
        } else if (key === "notchMiddleClickCommand") {
            ConfigStore.setValue("dynamicIslandMiddleClickCommand", finalVal)
        }
        ConfigStore.save()
        revision += 1
        return finalVal
    }

    function normalizedButton(value, fallback) {
        const parsedValue = Number(value)
        if (parsedValue === 1 || parsedValue === 2 || parsedValue === 3)
            return parsedValue
        return fallback
    }

    function normalizedHoverAction(value) {
        const parsedValue = Number(value)
        if (parsedValue === 0 || parsedValue === 1 || parsedValue === 2 || parsedValue === 3)
            return parsedValue
        return 0
    }

    function normalizedAutoHideDelay(value) {
        const parsedValue = Number(value)
        if (isNaN(parsedValue))
            return 1000
        return Math.min(10000, Math.max(100, Math.round(parsedValue)))
    }

    function boolValue(key, fallback) {
        const value = ConfigStore.value(key, fallback)
        return value === true || value === "true"
    }

    function buttonForAction(actionName, fallback) {
        revision

        const primaryAction = String(ConfigStore.value("dynamicIslandPrimaryAction", root.playerAction))
        const secondaryAction = String(ConfigStore.value("dynamicIslandSecondaryAction", root.controlAction))
        const middleAction = String(ConfigStore.value("dynamicIslandMiddleAction", root.clipboardAction))

        if (primaryAction === actionName)
            return normalizedButton(ConfigStore.value("dynamicIslandPrimaryButton", fallback), fallback)
        if (secondaryAction === actionName)
            return normalizedButton(ConfigStore.value("dynamicIslandSecondaryButton", fallback), fallback)
        if (middleAction === actionName)
            return normalizedButton(ConfigStore.value("dynamicIslandMiddleButton", fallback), fallback)

        return fallback
    }

    function saveClickMappings(playerButton, controlButton, clipboardButton) {
        ConfigStore.setValue("dynamicIslandPrimaryAction", root.playerAction)
        ConfigStore.setValue("dynamicIslandPrimaryButton", playerButton)
        ConfigStore.setValue("dynamicIslandSecondaryAction", root.controlAction)
        ConfigStore.setValue("dynamicIslandSecondaryButton", controlButton)
        ConfigStore.setValue("dynamicIslandMiddleAction", root.clipboardAction)
        ConfigStore.setValue("dynamicIslandMiddleButton", clipboardButton)
        ConfigStore.save()
        revision += 1
    }

    function setButtonForAction(actionName, button) {
        let playerButton = buttonForAction(root.playerAction, 1)
        let controlButton = buttonForAction(root.controlAction, 3)
        let clipboardButton = buttonForAction(root.clipboardAction, 2)

        const oldButton = (actionName === root.playerAction) ? playerButton
                        : (actionName === root.controlAction) ? controlButton
                        : clipboardButton

        if (actionName === root.playerAction) {
            playerButton = button
            if (controlButton === button)
                controlButton = oldButton
            else if (clipboardButton === button)
                clipboardButton = oldButton
        } else if (actionName === root.controlAction) {
            controlButton = button
            if (playerButton === button)
                playerButton = oldButton
            else if (clipboardButton === button)
                clipboardButton = oldButton
        } else if (actionName === root.clipboardAction) {
            clipboardButton = button
            if (playerButton === button)
                playerButton = oldButton
            else if (controlButton === button)
                controlButton = oldButton
        }

        saveClickMappings(playerButton, controlButton, clipboardButton)
    }

    function hoverActionValue() {
        revision
        if (islandAutoHideEnabled())
            return 0
        return normalizedHoverAction(ConfigStore.value("hoverExpandAction", 0))
    }

    function setHoverAction(value) {
        ConfigStore.setValue("hoverExpandAction", value)
        if (value !== 0) {
            ConfigStore.setValue("islandAutoHideEnabled", false)
        }
        ConfigStore.save()
        revision += 1
    }

    function islandAutoHideEnabled() {
        revision
        return boolValue("islandAutoHideEnabled", true)
    }

    function setIslandAutoHideEnabled(enabled) {
        ConfigStore.setValue("islandAutoHideEnabled", enabled)
        if (enabled) {
            ConfigStore.setValue("hoverExpandAction", 0)
        }
        ConfigStore.save()
        revision += 1
    }

    function islandShowWorkspaceOnAutoHide() {
        return boolValue("islandShowWorkspaceOnAutoHide", true)
    }

    function setIslandShowWorkspaceOnAutoHide(enabled) {
        ConfigStore.setValue("islandShowWorkspaceOnAutoHide", enabled)
        ConfigStore.save()
    }

    function islandAutoHideDelayMs() {
        revision
        return normalizedAutoHideDelay(ConfigStore.value("islandAutoHideDelayMs", 1000))
    }

    function hideDelaySecondsText() {
        const seconds = islandAutoHideDelayMs() / 1000
        if (Math.abs(seconds - Math.round(seconds)) < 0.001)
            return String(Math.round(seconds))
        return String(Math.round(seconds * 10) / 10)
    }

    function saveCustomHideDelay(value) {
        const parsedValue = Number(String(value).trim())
        const seconds = isNaN(parsedValue) ? islandAutoHideDelayMs() / 1000 : parsedValue
        const boundedSeconds = Math.min(10, Math.max(0.1, seconds))
        const delayMs = normalizedAutoHideDelay(boundedSeconds * 1000)
        ConfigStore.setValue("islandAutoHideDelayMs", delayMs)
        ConfigStore.save()
        revision += 1
        return delayMs / 1000
    }

    function playerRememberLastPane() {
        revision
        return boolValue("playerRememberLastPane", false)
    }

    function setPlayerRememberLastPane(remember) {
        ConfigStore.setValue("playerRememberLastPane", remember)
        ConfigStore.save()
        revision += 1
    }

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
            height: navigationPanel.y + navigationPanel.height + 40

            Text {
                id: title

                text: "Interaction"
                x: 32
                y: 50
                color: Theme.textColor
                font.family: Theme.titleFontFamily
                font.pixelSize: 30
            }

            // 1. Mouse Click Actions
            Text {
                id: clickTitle

                text: "Mouse Click Actions"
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
                id: clickPanel

                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: clickTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: clickColumn.implicitHeight + 30

                Column {
                    id: clickColumn

                    anchors.top: parent.top
                    anchors.topMargin: 15
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 15

                    ActionButtonRow {
                        title: "Expanded Notch"
                        description: "Mouse button that toggles the expanded notch (default: Left)"
                        actionName: root.playerAction
                        fallbackButton: 1
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ConfigRow {
                        title: "Right Click Command"
                        description: "Internal command ('clipboard', 'weather', 'calendar', 'library', etc.) or shell command"
                        keyName: "notchRightClickCommand"
                        fallbackText: "library"
                        numeric: false
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ConfigRow {
                        title: "Middle Click Command"
                        description: "Internal command ('clipboard', 'weather', 'calendar', 'library', etc.) or shell command"
                        keyName: "notchMiddleClickCommand"
                        fallbackText: ""
                        numeric: false
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ActionButtonRow {
                        title: "Clipboard History"
                        description: "Mouse button that toggles clipboard history"
                        actionName: root.clipboardAction
                        fallbackButton: 2
                        width: parent.width
                    }
                }
            }

            // 2. Hover Triggers & Timing
            Text {
                id: hoverTitle

                text: "Hover Triggers & Timing"
                anchors.top: clickPanel.bottom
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
                id: hoverPanel

                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: hoverTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: hoverColumn.implicitHeight + 30

                Column {
                    id: hoverColumn

                    anchors.top: parent.top
                    anchors.topMargin: 15
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 15

                    HoverActionRow {
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ConfigRow {
                        title: "Hover Open Delay (ms)"
                        description: "Delay in milliseconds before the notch opens on hover (default 300)"
                        keyName: "notchHoverOpenDelayMs"
                        fallbackText: "300"
                        numeric: true
                        minimumValue: 0
                        maximumValue: 3000
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ConfigRow {
                        title: "Hover Close Delay (ms)"
                        description: "Delay in milliseconds before the notch closes after pointer leaves (default 100)"
                        keyName: "notchHoverCloseDelayMs"
                        fallbackText: "100"
                        numeric: true
                        minimumValue: 0
                        maximumValue: 3000
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ToggleRow {
                        title: "Scroll Text Only on Hover"
                        description: "Scroll overflowing marquee text (calendar events, song titles) only when hovering over them"
                        keyName: "scrollTextOnlyOnHover"
                        fallbackState: false
                        width: parent.width
                    }
                }
            }

            // 3. Auto-Hide
            Text {
                id: autoHideTitle

                text: "Auto-Hide"
                anchors.top: hoverPanel.bottom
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
                id: autoHidePanel

                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: autoHideTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: autoHideColumn.implicitHeight + 30

                Column {
                    id: autoHideColumn

                    anchors.top: parent.top
                    anchors.topMargin: 15
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 15

                    AutoHideRow {
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    ShowWorkspaceAutoHideRow {
                        width: parent.width
                    }

                    SplitLine { width: parent.width }

                    HideDelayRow {
                        width: parent.width
                    }
                }
            }

            // 4. Expansion & Navigation
            Text {
                id: navigationTitle

                text: "Expansion & Page Navigation"
                anchors.top: autoHidePanel.bottom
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
                id: navigationPanel

                color: Theme.cardBgColor
                radius: 16
                border.width: 1
                border.color: Theme.splitLineColor
                anchors.top: navigationTitle.bottom
                anchors.topMargin: 15
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 40
                height: navigationColumn.implicitHeight + 30

                Column {
                    id: navigationColumn

                    anchors.top: parent.top
                    anchors.topMargin: 15
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    spacing: 15

                    PlayerPaneRestoreRow {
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

    component ConfigRow: Item {
        id: configRow

        property string title: ""
        property string description: ""
        property string keyName: ""
        property string fallbackText: ""
        property bool numeric: false
        property int minimumValue: 1
        property int maximumValue: 1000

        height: 49

        Text {
            id: configRowTitle
            text: configRow.title
            font.family: Theme.textFontFamily
            font.pixelSize: 18
            color: Theme.textColor
            anchors.top: parent.top
            anchors.left: parent.left
        }

        Text {
            text: configRow.description
            font.family: Theme.textFontFamily
            font.pixelSize: 14
            anchors.top: configRowTitle.bottom
            anchors.topMargin: 5
            anchors.left: configRowTitle.left
            width: Math.max(80, parent.width - configField.width - 28)
            elide: Text.ElideRight
            color: Theme.subtleTextColor
        }

        ConfigTextField {
            id: configField
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: configRow.numeric ? 100 : 250
            height: 36
            placeholderText: configRow.fallbackText
            inputMethodHints: configRow.numeric ? Qt.ImhDigitsOnly : Qt.ImhNone
            validator: configRow.numeric ? intValidator : null

            Component.onCompleted: {
                if (configRow.numeric) {
                    text = root.intValue(configRow.keyName, Number(configRow.fallbackText))
                } else {
                    text = root.textValue(configRow.keyName, configRow.fallbackText)
                }
            }

            onAccepted: configRow.commit()
            onEditingFinished: configRow.commit()
        }

        IntValidator {
            id: intValidator
            bottom: configRow.minimumValue
            top: configRow.maximumValue
        }

        function commit() {
            if (numeric) {
                configField.text = String(root.saveInt(configRow.keyName, configField.text, Number(configRow.fallbackText), configRow.minimumValue, configRow.maximumValue))
            } else {
                configField.text = root.saveClickCommand(configRow.keyName, configField.text, configRow.fallbackText)
            }
        }
    }

    component ActionButtonRow: Item {
        id: row

        property string title: ""
        property string description: ""
        property string actionName: ""
        property int fallbackButton: 1

        height: 49

        Text {
            id: rowTitle

            text: row.title
            anchors.left: parent.left
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 18
        }

        Text {
            text: row.description
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - buttonGroup.width - 28)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 14
        }

        ButtonGroup {
            id: buttonGroup

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: root.mouseButtonOptions
            selectedValue: root.buttonForAction(row.actionName, row.fallbackButton)

            onSelected: function(value) {
                root.setButtonForAction(row.actionName, value)
            }
        }
    }

    component HoverActionRow: Item {
        id: row

        height: 49

        Text {
            id: rowTitle

            text: "Hover Expand Action"
            anchors.left: parent.left
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 18
        }

        Text {
            text: "Action triggered when hovering over the island (disables Auto-Hide)"
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - hoverGroup.width - 28)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 14
        }

        ButtonGroup {
            id: hoverGroup

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: root.hoverActionOptions
            selectedValue: root.hoverActionValue()

            onSelected: function(value) {
                root.setHoverAction(value)
            }
        }
    }

    component PlayerPaneRestoreRow: Item {
        id: row

        height: 49

        Text {
            id: rowTitle

            text: "Remember Last Visited Page"
            anchors.left: parent.left
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 18
        }

        Text {
            text: "Restore previous widget page on expand, or return to Home"
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - paneGroup.width - 28)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 14
        }

        ButtonGroup {
            id: paneGroup

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: root.playerPaneRestoreOptions
            selectedValue: root.playerRememberLastPane() ? 1 : 0

            onSelected: function(value) {
                root.setPlayerRememberLastPane(value === 1)
            }
        }
    }

    component AutoHideRow: Item {
        id: row

        height: 49

        Text {
            id: rowTitle

            text: "Auto-Hide Island"
            anchors.left: parent.left
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 18
        }

        Text {
            text: "Retract the island when idle (disables Hover Expand)"
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - autoHideSwitch.width - 28)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 14
        }

        StyledSwitch {
            id: autoHideSwitch

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.islandAutoHideEnabled()

            onToggled: function(checked) {
                root.setIslandAutoHideEnabled(checked)
            }
        }
    }

    component ShowWorkspaceAutoHideRow: Item {
        id: row
        height: 49

        enabled: root.islandAutoHideEnabled()
        opacity: enabled ? 1.0 : 0.4

        Text {
            id: rowTitle
            text: "Show Workspace Change"
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 16
        }

        Text {
            text: "Show pop-up when island is auto-hidden"
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - workspaceSwitch.width - 52)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 13
        }

        StyledSwitch {
            id: workspaceSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Component.onCompleted: checked = root.islandShowWorkspaceOnAutoHide()

            onToggled: function(checkedValue) {
                root.setIslandShowWorkspaceOnAutoHide(checkedValue)
                checked = checkedValue
            }
        }
    }

    component HideDelayRow: Item {
        id: row

        height: 49

        Text {
            id: rowTitle

            text: "Hide Delay"
            anchors.left: parent.left
            anchors.top: parent.top
            color: Theme.textColor
            font.family: Theme.textFontFamily
            font.pixelSize: 18
        }

        Text {
            text: "Inactivity time before island auto-hides"
            anchors.left: rowTitle.left
            anchors.top: rowTitle.bottom
            anchors.topMargin: 5
            width: Math.max(80, parent.width - delayControls.width - 28)
            color: Theme.subtleTextColor
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 14
        }

        Row {
            id: delayControls

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            ConfigTextField {
                id: delayField

                width: 72
                height: 36
                textPixelSize: 14
                placeholderText: "1"
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                validator: DoubleValidator {
                    bottom: 0.1
                    top: 10
                    decimals: 1
                    notation: DoubleValidator.StandardNotation
                }

                Component.onCompleted: text = root.hideDelaySecondsText()
                onAccepted: row.commitCustomDelay()
                onEditingFinished: row.commitCustomDelay()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "s"
                color: Theme.subtleTextColor
                font.family: Theme.textFontFamily
                font.pixelSize: 14
            }
        }

        function commitCustomDelay() {
            delayField.text = String(root.saveCustomHideDelay(delayField.text))
        }
    }

    component StyledSwitch: Item {
        id: control

        signal toggled(bool checked)

        property bool checked: false

        width: 48
        height: 26

        Rectangle {
            id: track

            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            width: 40
            height: 24
            radius: 12
            color: control.checked ? Theme.accentColor : Theme.componentBgColor
            border.width: 1
            border.color: control.checked ? Theme.accentColor : Theme.inputBorderColor

            Behavior on color {
                ColorAnimation { duration: 180; easing.type: Easing.InOutQuad }
            }
        }

        Rectangle {
            id: knob

            width: 18
            height: 18
            radius: 9
            x: control.checked ? 22 : 6
            y: 3
            color: Theme.cardBgColor
            border.width: 0

            Behavior on x {
                NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
            }
        }

        MouseArea {
            id: switchMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: control.toggled(!control.checked)
        }
    }

    component ButtonGroup: Row {
        id: group

        signal selected(int value)

        property var options: []
        property int selectedValue: -1

        width: implicitWidth
        height: implicitHeight
        spacing: 6

        Repeater {
            model: group.options

            Rectangle {
                id: option

                property bool selectedState: group.selectedValue === modelData.value

                width: Math.max(74, optionText.implicitWidth + 24)
                height: 36
                radius: 7
                color: selectedState ? Theme.cardBgColor
                                     : optionMouse.pressed ? Theme.controlPressedColor
                                                           : Theme.componentBgColor
                border.width: 1
                border.color: Theme.inputBorderColor

                Behavior on color {
                    ColorAnimation { duration: Theme.animationDuration }
                }

                Behavior on border.color {
                    ColorAnimation { duration: Theme.animationDuration }
                }

                Text {
                    id: optionText

                    anchors.centerIn: parent
                    text: modelData.label
                    color: option.selectedState ? Theme.textColor : Theme.secondaryTextColor
                    font.family: Theme.textFontFamily
                    font.pixelSize: 14
                    font.weight: option.selectedState ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: optionMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: group.selected(modelData.value)
                }
            }
        }
    }

    component ToggleRow: Item {
        id: toggleRow

        property string title: ""
        property string description: ""
        property string keyName: ""
        property bool fallbackState: false
        property bool invert: false
        property bool checkedState: {
            const val = root.boolValue(keyName, fallbackState)
            return invert ? !val : val
        }

        height: 49

        Text {
            id: toggleRowTitle
            text: toggleRow.title
            font.family: Theme.textFontFamily
            font.pixelSize: 18
            color: Theme.textColor
            anchors.top: parent.top
            anchors.left: parent.left
        }

        Text {
            text: toggleRow.description
            font.family: Theme.textFontFamily
            font.pixelSize: 14
            anchors.top: toggleRowTitle.bottom
            anchors.topMargin: 5
            anchors.left: toggleRowTitle.left
            width: Math.max(80, parent.width - toggleSwitch.width - 28)
            elide: Text.ElideRight
            color: Theme.subtleTextColor
        }

        Item {
            id: toggleSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            height: 26

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                width: 40
                height: 24
                radius: 12
                color: toggleRow.checkedState ? Theme.accentColor : Theme.componentBgColor
                border.width: 1
                border.color: toggleRow.checkedState ? Theme.accentColor : Theme.inputBorderColor

                Behavior on color {
                    ColorAnimation { duration: 180; easing.type: Easing.InOutQuad }
                }
            }

            Rectangle {
                width: 18
                height: 18
                radius: 9
                x: toggleRow.checkedState ? 22 : 6
                y: 4
                color: Theme.cardBgColor

                Behavior on x {
                    NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const next = !toggleRow.checkedState
                    ConfigStore.setValue(toggleRow.keyName, toggleRow.invert ? !next : next)
                    ConfigStore.save()
                }
            }
        }
    }
}
