import QtQuick
import QtQuick.Controls
import IslandBackend
import "../components"

Item {
    id: root

    property var widgetContext: null
    property int slotSpan: 1
    property real staticWidth: 600
    property bool isEditMode: false
    property bool agentSubmenuOpen: false

    onVisibleChanged: {
        if (!visible) {
            agentSubmenuOpen = false;
        }
    }

    onIsWaitingConsentChanged: {
        if (isWaitingConsent) {
            agentSubmenuOpen = false;
        }
    }

    readonly property string iconFontFamily: widgetContext ? widgetContext.iconFontFamily : "Sans Serif"
    readonly property string textFontFamily: widgetContext ? widgetContext.textFontFamily : "Sans Serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int iconFontSize: widgetContext ? widgetContext.iconFontSize : 18

    readonly property string state: AIAgentsBackend.sessionState
    readonly property bool isWaitingConsent: state === "waiting_consent" || (AIAgentsBackend.pendingConsentId !== "")

    readonly property string activeOutputMessage: {
        if (AIAgentsBackend.lastMessage) return AIAgentsBackend.lastMessage;
        if (AIAgentsBackend.toolDetail) return AIAgentsBackend.toolDetail;
        if (root.state === "running_tool" && AIAgentsBackend.toolAction) return AIAgentsBackend.toolAction;
        return "";
    }

    // Off-screen measuring items to determine wrapped content height
    WidgetTextView {
        id: bannerTextMeasure
        measureOnly: true
        width: Math.max(120, (root.staticWidth > 0 ? root.staticWidth : 600) - (root.state === "error" ? 56 : 36))
        role: (root.state === "running_tool" && !AIAgentsBackend.lastMessage) ? "code" : "body"
        overflowMode: "wrap"
        text: root.activeOutputMessage
        widgetContext: root.widgetContext
    }

    WidgetTextView {
        id: thinkingTextMeasure
        measureOnly: true
        width: bannerTextMeasure.width
        role: "caption"
        overflowMode: "wrap"
        text: (root.state === "thinking" && AIAgentsBackend.thinkingProcess !== "") ? AIAgentsBackend.thinkingProcess : ""
        widgetContext: root.widgetContext
    }

    WidgetTextView {
        id: consentTextMeasure
        measureOnly: true
        width: Math.max(120, (root.staticWidth > 0 ? root.staticWidth : 600) - 40)
        role: "code"
        overflowMode: "wrap"
        text: AIAgentsBackend.pendingConsentDetail || AIAgentsBackend.toolDetail || ""
        widgetContext: root.widgetContext
    }

    readonly property real baseSlotHeight: {
        const vertPadding = (UserConfig && UserConfig.notchExpandedPaddingVertical !== undefined)
            ? UserConfig.notchExpandedPaddingVertical * 2 : 12;
        return Math.max(120, (UserConfig ? UserConfig.notchOpenHeight : 190) - (24 + vertPadding + 5));
    }

    readonly property real maxAllowedExpansion: {
        const maxPct = (UserConfig && UserConfig.dynamicResizeEnabledFull !== false && UserConfig.dynamicResizeMaxPctFull !== undefined)
            ? UserConfig.dynamicResizeMaxPctFull : 40;
        return Math.round((UserConfig ? UserConfig.notchOpenHeight : 190) * (maxPct / 100.0));
    }

    readonly property real requestedContentWidth: {
        if (root.slotSpan <= 1) {
            return 360;
        }
        return 0;
    }

    readonly property real requestedContentHeight: {
        if (root.isWaitingConsent) {
            const h = consentTextMeasure.implicitHeight;
            const restingConsentH = Math.max(30, baseSlotHeight - 86);
            if (h > restingConsentH) {
                const neededH = h - restingConsentH;
                const extraH = Math.min(maxAllowedExpansion, neededH);
                return baseSlotHeight + extraH;
            }
            return 0;
        }

        const restingOutputH = Math.max(30, baseSlotHeight - ((modelFooter && modelFooter.visible) ? 112 : 94));
        const thinkingH = (root.state === "thinking" && AIAgentsBackend.thinkingProcess !== "")
            ? (thinkingTextMeasure.implicitHeight + 4) : 0;
        const totalTextH = thinkingH + bannerTextMeasure.implicitHeight;
        if (totalTextH > restingOutputH) {
            const neededH = totalTextH - restingOutputH;
            const extraH = Math.min(maxAllowedExpansion, neededH);
            return baseSlotHeight + extraH;
        }
        return 0;
    }

    function toolIcon() {
        const t = (AIAgentsBackend.currentTool || "").toLowerCase();
        if (t.includes("view") || t.includes("read")) return "󰈙";
        if (t.includes("edit") || t.includes("write") || t.includes("replace")) return "󰏫";
        if (t.includes("bash") || t.includes("cmd") || t.includes("command") || t.includes("run")) return "󰞷";
        if (t.includes("grep") || t.includes("find") || t.includes("search") || t.includes("glob")) return "󰘑";
        return "󰞷";
    }

    function stateColor() {
        if (!AIAgentsBackend.connected && !AIAgentsBackend.demoMode) return StyleTokens.textDisabled;
        switch (root.state) {
        case "waiting_consent": return StyleTokens.warning;
        case "thinking": return StyleTokens.accentSoft;
        case "running_tool": return AIAgentsBackend.providerAccentColor;
        case "error": return StyleTokens.danger;
        case "done": return StyleTokens.success;
        case "idle": default: return StyleTokens.success;
        }
    }

    function stateText() {
        if (!AIAgentsBackend.connected && !AIAgentsBackend.demoMode) return "Offline";
        switch (root.state) {
        case "waiting_consent": return "Approval Required";
        case "thinking": return "Thinking...";
        case "running_tool": return AIAgentsBackend.toolAction || (AIAgentsBackend.currentTool ? ("Running " + AIAgentsBackend.currentTool) : "Running Tool");
        case "error": return "Error";
        case "done": return "Finished";
        case "idle": default: return "Ready";
        }
    }

    anchors.fill: parent

    Item {
        anchors.fill: parent
        anchors.margins: 2

        // -------------------------------------------------------------
        // CONSENT OVERLAY (Takes precedence when approval is needed)
        // -------------------------------------------------------------
        Item {
            id: consentView
            anchors.fill: parent
            visible: root.isWaitingConsent

            Row {
                id: consentHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 22
                spacing: 6

                Rectangle {
                    width: 22
                    height: 22
                    radius: 11
                    color: "#33f59e0b"
                    WidgetIconGlyph {
                        anchors.centerIn: parent
                        glyph: "󰀦"
                        size: 13
                        color: "#f59e0b"
                        widgetContext: root.widgetContext
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 28
                    WidgetTextView {
                        text: "Action Permission (" + AIAgentsBackend.providerDisplayName + ")"
                        role: "caption"
                        colorOverride: StyleTokens.textPrimary
                        widgetContext: root.widgetContext
                    }
                    WidgetTextView {
                        text: "Tool: " + (AIAgentsBackend.pendingConsentTool || AIAgentsBackend.currentTool || "Action")
                        role: "caption"
                        colorOverride: "#d1d5db"
                        overflowMode: "elide"
                        width: parent.width
                        widgetContext: root.widgetContext
                    }
                }
            }

            // Button row: Allow / Always / Deny
            Row {
                id: consentButtons
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 24
                spacing: 6

                WidgetActionButton {
                    width: (parent.width - 12) / 3
                    height: parent.height
                    variant: "pill"
                    buttonStyle: "secondary"
                    label: "Allow"
                    widgetContext: root.widgetContext
                    onClicked: AIAgentsBackend.allowConsent(false)
                }

                WidgetActionButton {
                    width: (parent.width - 12) / 3
                    height: parent.height
                    variant: "pill"
                    buttonStyle: "primary"
                    label: "Always"
                    widgetContext: root.widgetContext
                    onClicked: AIAgentsBackend.allowConsent(true)
                }

                WidgetActionButton {
                    width: (parent.width - 12) / 3
                    height: parent.height
                    variant: "pill"
                    buttonStyle: "danger"
                    label: "Deny"
                    widgetContext: root.widgetContext
                    onClicked: AIAgentsBackend.denyConsent()
                }
            }

            // Monospace detail box
            Rectangle {
                id: consentDetailBox
                anchors.top: consentHeader.bottom
                anchors.topMargin: 6
                anchors.bottom: consentButtons.top
                anchors.bottomMargin: 6
                anchors.left: parent.left
                anchors.right: parent.right
                radius: 6
                color: StyleTokens.module
                border.width: 1
                border.color: "#26ffffff"
                clip: true

                Flickable {
                    id: consentFlickable
                    anchors.fill: parent
                    anchors.margins: 6
                    contentWidth: detailText.width
                    contentHeight: detailText.height
                    boundsBehavior: Flickable.StopAtBounds

                    WidgetTextView {
                        id: detailText
                        text: AIAgentsBackend.pendingConsentDetail || AIAgentsBackend.toolDetail || "Execute command"
                        role: "code"
                        overflowMode: "wrap"
                        colorOverride: "#93c5fd"
                        width: Math.max(10, consentFlickable.width - 12)
                        widgetContext: root.widgetContext
                    }
                }
            }
        }

        // -------------------------------------------------------------
        // STANDARD MONITORING VIEW (Single-slot or Multi-slot)
        // -------------------------------------------------------------
        Item {
            id: standardView
            anchors.fill: parent
            visible: !root.isWaitingConsent

            // Top Row: Agent Selector + Project/Branch (Left) and Context/Model + Actions (Right)
            Item {
                id: topRow
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 24

                // Left Section: Agent Selector + Project & Git Branch
                Row {
                    id: leftSection
                    anchors.left: parent.left
                    anchors.right: rightSection.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    clip: true

                    // Agent Selector Dropdown Trigger Button
                    Rectangle {
                        id: agentSelectorBtn
                        anchors.verticalCenter: parent.verticalCenter
                        height: 22
                        width: Math.min(145, selectorContentRow.implicitWidth + 14)
                        radius: StyleTokens.radiusButton
                        color: root.agentSubmenuOpen ? StyleTokens.accent : (selectorMouse.containsMouse ? StyleTokens.moduleHover : StyleTokens.module)
                        border.width: 1
                        border.color: root.agentSubmenuOpen
                            ? StyleTokens.accent
                            : (AIAgentsBackend.isProviderRunning(AIAgentsBackend.activeProvider) ? AIAgentsBackend.providerAccentColor : StyleTokens.track)

                        Row {
                            id: selectorContentRow
                            anchors.centerIn: parent
                            spacing: 4

                            WidgetIconGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: AIAgentsBackend.providerIcon
                                size: 11
                                color: root.agentSubmenuOpen ? "#ffffff" : root.stateColor()
                                widgetContext: root.widgetContext
                            }

                            WidgetTextView {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (AIAgentsBackend.selectedProvider === "auto" ? "Auto" : (AIAgentsBackend.selectedProvider === "claude" ? "Claude" : (AIAgentsBackend.selectedProvider === "opencode" ? "OpenCode" : "AGY")))
                                    + (AIAgentsBackend.totalActiveSessions > 1 ? (" (" + AIAgentsBackend.totalActiveSessions + ")") : "")
                                role: "caption"
                                colorOverride: root.agentSubmenuOpen ? "#ffffff" : StyleTokens.textPrimary
                                widgetContext: root.widgetContext
                            }

                            WidgetIconGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: root.agentSubmenuOpen ? "󰅃" : "󰅀"
                                size: 8
                                color: root.agentSubmenuOpen ? "#ffffff" : StyleTokens.textSecondary
                                widgetContext: root.widgetContext
                            }
                        }

                        MouseArea {
                            id: selectorMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.agentSubmenuOpen = !root.agentSubmenuOpen
                        }
                    }

                    // Project & Branch Row
                    Row {
                        id: projectRow
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(0, leftSection.width - agentSelectorBtn.width - leftSection.spacing))
                        spacing: 4
                        clip: true
                        visible: width > 20

                        WidgetTextView {
                            id: projectNameText
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(10, projectRow.width - (branchTag.visible ? branchTag.width + projectRow.spacing : 0))
                            text: AIAgentsBackend.projectName || AIAgentsBackend.providerDisplayName
                            role: "caption"
                            colorOverride: StyleTokens.textPrimary
                            overflowMode: "elide"
                            widgetContext: root.widgetContext
                        }

                        Rectangle {
                            id: branchTag
                            visible: AIAgentsBackend.gitBranch !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            height: 16
                            width: branchLabel.implicitWidth + 8
                            radius: 4
                            color: StyleTokens.module

                            Row {
                                id: branchLabel
                                anchors.centerIn: parent
                                spacing: 3
                                WidgetIconGlyph {
                                    glyph: "󰘬"
                                    size: 8
                                    color: "#9ca3af"
                                    widgetContext: root.widgetContext
                                }
                                WidgetTextView {
                                    text: AIAgentsBackend.gitBranch
                                    role: "caption"
                                    colorOverride: "#d1d5db"
                                    widgetContext: root.widgetContext
                                }
                            }
                        }
                    }
                }

                // Right Section: Context & Model Capsule + Separator + Actions
                Row {
                    id: rightSection
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    // Context Radial Indicator + Model Name Capsule
                    Rectangle {
                        id: contextModelCapsule
                        anchors.verticalCenter: parent.verticalCenter
                        height: 22
                        width: contextModelRow.implicitWidth + 12
                        radius: StyleTokens.radiusButton
                        color: StyleTokens.module
                        border.width: 1
                        border.color: StyleTokens.track

                        Row {
                            id: contextModelRow
                            anchors.centerIn: parent
                            spacing: 4

                            WidgetProgressRing {
                                id: contextRadialRing
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11
                                height: 11
                                strokeWidth: 2.0
                                value: AIAgentsBackend.contextUsagePercent
                                fillColor: {
                                    const p = AIAgentsBackend.contextUsagePercent;
                                    if (p > 0.85) return StyleTokens.danger;
                                    if (p > 0.65) return StyleTokens.warning;
                                    return AIAgentsBackend.providerAccentColor;
                                }
                                trackColor: "#22ffffff"
                            }

                            WidgetTextView {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(AIAgentsBackend.contextUsagePercent * 100) + "%"
                                role: "caption"
                                tabularFigures: true
                                colorOverride: StyleTokens.textSecondary
                                widgetContext: root.widgetContext
                            }

                            Rectangle {
                                visible: modelNameLabel.visible
                                anchors.verticalCenter: parent.verticalCenter
                                width: 1
                                height: 9
                                color: StyleTokens.track
                            }

                            WidgetTextView {
                                id: modelNameLabel
                                anchors.verticalCenter: parent.verticalCenter
                                visible: text !== "" && width > 0
                                width: {
                                    if (root.staticWidth > 0 && root.staticWidth < 340) return 0;
                                    if (root.staticWidth > 0 && root.staticWidth < 440) return Math.min(75, implicitWidth);
                                    return Math.min(130, implicitWidth);
                                }
                                text: AIAgentsBackend.modelName || AIAgentsBackend.providerDisplayName
                                role: "caption"
                                overflowMode: "elide"
                                colorOverride: StyleTokens.textSecondary
                                widgetContext: root.widgetContext
                            }
                        }
                    }

                    // Divider between metadata and actions
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 12
                        color: StyleTokens.track
                    }

                    // Minimum View Mode Toggle
                    Rectangle {
                        id: minModeBtn
                        readonly property bool showsLastMsg: UserConfig.aiAgentsMinimumShowsLastMessage || AIAgentsBackend.minimumShowsLastMessage
                        readonly property bool compact: root.staticWidth < 440

                        width: compact ? 22 : (minModeRow.implicitWidth + 12)
                        height: 22
                        radius: StyleTokens.radiusButton
                        color: minModeMouse.containsMouse
                            ? (showsLastMsg ? "#9333ea" : "#3f3f46")
                            : (showsLastMsg ? "#7e22ce" : StyleTokens.module)
                        border.width: 1
                        border.color: showsLastMsg ? "#c084fc" : StyleTokens.track

                        Behavior on color { ColorAnimation { duration: 150 } }

                        Row {
                            id: minModeRow
                            anchors.centerIn: parent
                            spacing: 4

                            WidgetIconGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: minModeBtn.showsLastMsg ? "󰍡" : "󰚩"
                                size: 10
                                color: minModeBtn.showsLastMsg ? "#ffffff" : "#9ca3af"
                                widgetContext: root.widgetContext
                            }

                            WidgetTextView {
                                visible: !minModeBtn.compact
                                anchors.verticalCenter: parent.verticalCenter
                                text: minModeBtn.showsLastMsg ? "Last Msg" : "Status"
                                role: "caption"
                                colorOverride: minModeBtn.showsLastMsg ? "#ffffff" : "#d1d5db"
                                widgetContext: root.widgetContext
                            }
                        }

                        MouseArea {
                            id: minModeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const next = !minModeBtn.showsLastMsg;
                                UserConfig.setAiAgentsMinimumShowsLastMessage(next);
                                AIAgentsBackend.setMinimumShowsLastMessage(next);
                            }
                        }
                    }

                    // Demo Mode Toggle
                    Rectangle {
                        width: 22
                        height: 22
                        radius: StyleTokens.radiusButton
                        color: demoBtnMouse.containsMouse ? StyleTokens.moduleHover : StyleTokens.module
                        border.width: 1
                        border.color: StyleTokens.track

                        WidgetIconGlyph {
                            anchors.centerIn: parent
                            glyph: "󰍉"
                            size: 10
                            color: AIAgentsBackend.demoMode ? AIAgentsBackend.providerAccentColor : "#9ca3af"
                            widgetContext: root.widgetContext
                        }
                        MouseArea {
                            id: demoBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!AIAgentsBackend.demoMode) {
                                    AIAgentsBackend.setDemoState("waiting_consent");
                                } else if (AIAgentsBackend.sessionState === "waiting_consent") {
                                    AIAgentsBackend.setDemoState("thinking");
                                } else if (AIAgentsBackend.sessionState === "thinking") {
                                    AIAgentsBackend.setDemoState("running_tool");
                                } else if (AIAgentsBackend.sessionState === "running_tool") {
                                    AIAgentsBackend.setDemoState("done");
                                } else {
                                    AIAgentsBackend.setDemoMode(false);
                                }
                            }
                        }
                    }

                    // Terminal button
                    Rectangle {
                        width: 22
                        height: 22
                        radius: StyleTokens.radiusButton
                        color: termBtnMouse.containsMouse ? StyleTokens.moduleHover : StyleTokens.module
                        border.width: 1
                        border.color: StyleTokens.track

                        WidgetIconGlyph {
                            anchors.centerIn: parent
                            glyph: "󰆍"
                            size: 10
                            color: "#e4e4e7"
                            widgetContext: root.widgetContext
                        }
                        MouseArea {
                            id: termBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AIAgentsBackend.openTerminal()
                        }
                    }
                }
            }

            // Middle: Last message or active activity banner
            Rectangle {
                id: activityBanner
                anchors.top: topRow.bottom
                anchors.topMargin: 4
                anchors.bottom: (modelFooter && modelFooter.visible) ? modelFooter.top : promptBar.top
                anchors.bottomMargin: 4
                anchors.left: parent.left
                anchors.right: parent.right
                radius: 6
                color: root.state === "error" ? "#221113" : StyleTokens.module
                border.width: 1
                border.color: root.state === "error" ? "#33ef4444" : StyleTokens.track
                clip: true

                Item {
                    id: activityHeader
                    anchors.top: parent.top
                    anchors.topMargin: 5
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    height: 18

                    Row {
                        anchors.left: parent.left
                        anchors.right: dismissErrorBtn.visible ? dismissErrorBtn.left : parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        clip: true

                        WidgetIconGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: (root.state === "thinking") ? "󰑣" : ((root.state === "running_tool") ? root.toolIcon() : ((root.state === "error") ? "󰅚" : ((root.state === "done") ? "󰄬" : "󰋼")))
                            size: 11
                            color: root.stateColor()
                            widgetContext: root.widgetContext

                            RotationAnimation on rotation {
                                running: root.state === "thinking"
                                loops: Animation.Infinite
                                from: 0; to: 360; duration: 1200
                            }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 5
                            height: 5
                            radius: 2.5
                            color: root.stateColor()
                        }

                        WidgetTextView {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.state === "running_tool" && AIAgentsBackend.currentTool) ? AIAgentsBackend.currentTool : root.stateText()
                            role: "caption"
                            colorOverride: root.stateColor()
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            visible: AIAgentsBackend.toolAction !== "" && root.state === "running_tool"
                            anchors.verticalCenter: parent.verticalCenter
                            text: "›"
                            role: "caption"
                            colorOverride: StyleTokens.textTertiary
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            visible: AIAgentsBackend.toolAction !== "" && root.state === "running_tool"
                            anchors.verticalCenter: parent.verticalCenter
                            text: AIAgentsBackend.toolAction
                            role: "caption"
                            colorOverride: AIAgentsBackend.providerAccentColor
                            widgetContext: root.widgetContext
                        }

                        Rectangle {
                            visible: AIAgentsBackend.toolDetail !== "" && AIAgentsBackend.toolDetail !== AIAgentsBackend.toolAction && AIAgentsBackend.toolDetail !== AIAgentsBackend.lastMessage && root.state === "running_tool"
                            anchors.verticalCenter: parent.verticalCenter
                            height: 15
                            radius: 3
                            color: "#18ffffff"
                            width: Math.min(160, toolDetailTag.implicitWidth + 8)
                            clip: true

                            WidgetTextView {
                                id: toolDetailTag
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 6, implicitWidth)
                                text: AIAgentsBackend.toolDetail
                                role: "code"
                                overflowMode: "marquee"
                                colorOverride: StyleTokens.textSecondary
                                widgetContext: root.widgetContext
                            }
                        }
                    }

                    Item {
                        id: dismissErrorBtn
                        visible: root.state === "error"
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        width: 16
                        height: 16

                        WidgetIconGlyph {
                            anchors.centerIn: parent
                            glyph: "󰅖"
                            size: 10
                            color: dismissMouse.containsMouse ? "#ffffff" : StyleTokens.danger
                            widgetContext: root.widgetContext
                        }

                        MouseArea {
                            id: dismissMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AIAgentsBackend.clearError()
                        }
                    }
                }

                Rectangle {
                    id: headerDivider
                    anchors.top: activityHeader.bottom
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    height: 1
                    color: root.state === "error" ? "#33ef4444" : "#14ffffff"
                }

                Flickable {
                    id: outputFlickable
                    anchors.top: headerDivider.bottom
                    anchors.topMargin: 4
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.right: parent.right
                    anchors.rightMargin: vScrollTrack.visible ? 12 : 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    contentWidth: width
                    contentHeight: outputTextCol.implicitHeight

                    WheelHandler {
                        target: outputFlickable
                        onWheel: (event) => {
                            const maxScroll = Math.max(0, outputFlickable.contentHeight - outputFlickable.height);
                            outputFlickable.contentY = Math.max(0, Math.min(maxScroll, outputFlickable.contentY - event.angleDelta.y));
                        }
                    }

                    Column {
                        id: outputTextCol
                        width: outputFlickable.width
                        spacing: 4

                        WidgetTextView {
                            visible: root.state === "thinking" && AIAgentsBackend.thinkingProcess !== ""
                            width: parent.width
                            text: AIAgentsBackend.thinkingProcess
                            role: "caption"
                            overflowMode: "wrap"
                            colorOverride: StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }

                        WidgetTextView {
                            id: outputMessageText
                            width: parent.width
                            text: root.activeOutputMessage !== "" ? root.activeOutputMessage : "Ready to assist"
                            role: (root.state === "running_tool" && !AIAgentsBackend.lastMessage) ? "code" : "body"
                            overflowMode: "wrap"
                            colorOverride: root.state === "error" ? "#fca5a5" : StyleTokens.textPrimary
                            widgetContext: root.widgetContext
                        }
                    }
                }

                Item {
                    id: vScrollTrack
                    visible: outputFlickable.contentHeight > outputFlickable.height
                    anchors.top: outputFlickable.top
                    anchors.bottom: outputFlickable.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    width: 3

                    Rectangle {
                        id: vScrollThumb
                        width: 3
                        radius: 1.5
                        color: "#40ffffff"
                        height: Math.max(10, outputFlickable.height * (outputFlickable.height / Math.max(1, outputFlickable.contentHeight)))
                        y: (outputFlickable.contentY / Math.max(1, (outputFlickable.contentHeight - outputFlickable.height))) * (outputFlickable.height - height)
                    }
                }
            }

            // Cost Footer (visible only when cost tracking is active)
            Row {
                id: modelFooter
                visible: AIAgentsBackend.estimatedCost > 0
                anchors.bottom: promptBar.top
                anchors.bottomMargin: visible ? 4 : 0
                anchors.left: parent.left
                anchors.right: parent.right
                height: visible ? 14 : 0

                WidgetTextView {
                    id: costLabel
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Est. Cost: $" + AIAgentsBackend.estimatedCost.toFixed(2)
                    role: "caption"
                    tabularFigures: true
                    colorOverride: StyleTokens.textSecondary
                    widgetContext: root.widgetContext
                }
            }

            // Bottom: Quick Prompt Bar
            WidgetSearchInput {
                id: promptBar
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                inputHeight: 26
                placeholder: "Ask " + AIAgentsBackend.providerDisplayName + "..."
                icon: "󰍉"
                showClearButton: false
                widgetContext: root.widgetContext
                onAccepted: query => {
                    if (query.trim() !== "") {
                        AIAgentsBackend.sendQuickPrompt(query.trim());
                        text = "";
                    }
                }
            }

            // Click-outside dismissal overlay
            MouseArea {
                id: submenuDismissOverlay
                anchors.fill: parent
                z: 90
                visible: root.agentSubmenuOpen
                onClicked: root.agentSubmenuOpen = false
            }

            // Agent Submenu Popover (macOS floating dropdown menu style)
            Rectangle {
                id: agentSubmenu
                z: 100
                visible: opacity > 0.01
                opacity: root.agentSubmenuOpen ? 1.0 : 0.0
                scale: root.agentSubmenuOpen ? 1.0 : 0.94
                transformOrigin: Item.TopLeft

                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                anchors.top: topRow.bottom
                anchors.topMargin: 4
                anchors.left: parent.left
                width: Math.min(parent.width, 240)
                readonly property real maxAvailableHeight: parent && parent.height > (topRow.y + topRow.height + 8)
                    ? (parent.height - (topRow.y + topRow.height + 4) - 4)
                    : 0
                readonly property real desiredHeight: submenuLayout.implicitHeight + 28
                height: Math.min(320, Math.min(maxAvailableHeight, desiredHeight))
                radius: StyleTokens.radiusModule
                color: StyleTokens.panel
                border.width: 1
                border.color: StyleTokens.inputBorder
                clip: true

                readonly property bool isOpen: root.agentSubmenuOpen
                onIsOpenChanged: {
                    if (isOpen) {
                        submenuFlickable.contentY = 0;
                    }
                }

                function getProviderGlyph(prov) {
                    if (prov === "claude") return "󰚩";
                    if (prov === "opencode") return "󰘐";
                    if (prov === "agy") return "󰧑";
                    return "󰌨";
                }

                function getProviderColor(prov) {
                    if (prov === "claude") return "#d97706";
                    if (prov === "opencode") return "#06b6d4";
                    if (prov === "agy") return "#8b5cf6";
                    return StyleTokens.accent;
                }

                function getSessionStateColor(state) {
                    switch (state) {
                    case "waiting_consent": return "#f59e0b";
                    case "thinking": return "#818cf8";
                    case "running_tool": return "#60a5fa";
                    case "error": return "#ef4444";
                    case "done": return "#34d399";
                    case "idle": default: return StyleTokens.textDisabled;
                    }
                }

                function getSessionStateLabel(state, tool, detail) {
                    switch (state) {
                    case "waiting_consent": return "Approval needed";
                    case "thinking": return "Thinking...";
                    case "running_tool": return tool ? ("Running " + tool) : "Running tool";
                    case "error": return "Error";
                    case "done": return "Finished";
                    case "idle": default: return "Ready";
                    }
                }

                // Intercept clicks within menu
                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                // Header (Pinned at top of popover)
                Item {
                    id: submenuHeader
                    anchors.top: parent.top
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    height: 18

                    WidgetTextView {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: "AGENTS & SESSIONS"
                        role: "caption"
                        colorOverride: StyleTokens.textTertiary
                        widgetContext: root.widgetContext
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        radius: 7
                        color: closeSubmenuMouse.containsMouse ? StyleTokens.moduleHover : "transparent"

                        WidgetIconGlyph {
                            anchors.centerIn: parent
                            glyph: "󰅖"
                            size: 8
                            color: StyleTokens.textSecondary
                            widgetContext: root.widgetContext
                        }

                        MouseArea {
                            id: closeSubmenuMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.agentSubmenuOpen = false
                        }
                    }
                }

                Flickable {
                    id: submenuFlickable
                    anchors.top: submenuHeader.bottom
                    anchors.topMargin: 2
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: parent.right
                    anchors.rightMargin: submenuScrollTrack.visible ? 8 : 4
                    contentWidth: width
                    contentHeight: submenuLayout.implicitHeight
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: submenuLayout
                        width: submenuFlickable.width
                        spacing: 3

                        // Active Sessions List
                        Column {
                            id: activeSessionsSection
                            width: parent.width
                            spacing: 2
                            visible: AIAgentsBackend.runningSessions.length > 0

                            Item {
                                width: parent.width
                                height: 16

                                WidgetTextView {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "ACTIVE SESSIONS (" + AIAgentsBackend.runningSessions.length + ")"
                                    role: "caption"
                                    colorOverride: StyleTokens.accent
                                    widgetContext: root.widgetContext
                                }
                            }

                            Repeater {
                                model: AIAgentsBackend.runningSessions

                                delegate: Rectangle {
                                    id: sessionItem
                                    readonly property bool isSelected: modelData.isSelected
                                    width: activeSessionsSection.width
                                    height: 38
                                    radius: StyleTokens.radiusButton
                                    color: sessionMouse.containsMouse
                                        ? StyleTokens.moduleHover
                                        : (sessionItem.isSelected ? StyleTokens.module : "transparent")

                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 20
                                            height: 20
                                            radius: 10
                                            color: sessionItem.isSelected ? agentSubmenu.getProviderColor(modelData.provider) : StyleTokens.module

                                            WidgetIconGlyph {
                                                anchors.centerIn: parent
                                                glyph: agentSubmenu.getProviderGlyph(modelData.provider)
                                                size: 10
                                                color: sessionItem.isSelected ? "#ffffff" : agentSubmenu.getProviderColor(modelData.provider)
                                                widgetContext: root.widgetContext
                                            }
                                        }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 20 - 6 - (sessionItem.isSelected ? 18 : 0)
                                            spacing: 2

                                            Row {
                                                width: parent.width
                                                spacing: 4

                                                WidgetTextView {
                                                    text: modelData.projectName || modelData.title || "Agent"
                                                    role: "caption"
                                                    colorOverride: sessionItem.isSelected ? StyleTokens.accent : StyleTokens.textPrimary
                                                    overflowMode: "elide"
                                                    widgetContext: root.widgetContext
                                                }

                                                Rectangle {
                                                    visible: modelData.gitBranch !== ""
                                                    height: 12
                                                    width: sessBranchRow.implicitWidth + 6
                                                    radius: 3
                                                    color: StyleTokens.module
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    Row {
                                                        id: sessBranchRow
                                                        anchors.centerIn: parent
                                                        spacing: 2

                                                        WidgetIconGlyph {
                                                            glyph: "󰘬"
                                                            size: 7
                                                            color: "#9ca3af"
                                                            widgetContext: root.widgetContext
                                                        }

                                                        WidgetTextView {
                                                            text: modelData.gitBranch
                                                            role: "caption"
                                                            colorOverride: "#d1d5db"
                                                            widgetContext: root.widgetContext
                                                        }
                                                    }
                                                }
                                            }

                                            Row {
                                                width: parent.width
                                                spacing: 3

                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 5
                                                    height: 5
                                                    radius: 2.5
                                                    color: agentSubmenu.getSessionStateColor(modelData.sessionState)
                                                }

                                                WidgetTextView {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: agentSubmenu.getSessionStateLabel(modelData.sessionState, modelData.currentTool, modelData.toolDetail)
                                                    role: "caption"
                                                    colorOverride: agentSubmenu.getSessionStateColor(modelData.sessionState)
                                                    overflowMode: "elide"
                                                    widgetContext: root.widgetContext
                                                }
                                            }
                                        }

                                        WidgetIconGlyph {
                                            anchors.verticalCenter: parent.verticalCenter
                                            glyph: "󰄲"
                                            size: 11
                                            color: StyleTokens.accent
                                            visible: sessionItem.isSelected
                                            widgetContext: root.widgetContext
                                        }
                                    }

                                    MouseArea {
                                        id: sessionMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            AIAgentsBackend.selectSession(modelData.provider, modelData.sessionId);
                                            root.agentSubmenuOpen = false;
                                        }
                                    }
                                }
                            }
                        }

                        // Divider between sessions and providers
                        Rectangle {
                            width: parent.width
                            height: 1
                            color: StyleTokens.inputBorder
                            visible: AIAgentsBackend.runningSessions.length > 0
                        }

                        Item {
                            width: parent.width
                            height: 16

                            WidgetTextView {
                                anchors.left: parent.left
                                anchors.leftMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: "PROVIDER PREFERENCE"
                                role: "caption"
                                colorOverride: StyleTokens.textTertiary
                                widgetContext: root.widgetContext
                            }
                        }

                        Repeater {
                            model: [
                                { id: "auto", name: "Auto-detect", desc: "Follows active agent", icon: "󰌨" },
                                { id: "claude", name: "Claude Code", desc: "Anthropic Claude", icon: "󰚩" },
                                { id: "opencode", name: "OpenCode v2", desc: "OpenCode agent", icon: "󰘐" },
                                { id: "agy", name: "Antigravity CLI", desc: "Google AGY CLI", icon: "󰧑" }
                            ]

                            delegate: Rectangle {
                                id: submenuItem
                                readonly property bool isSelected: AIAgentsBackend.selectedProvider === modelData.id
                                readonly property int sessionCount: modelData.id === "auto" ? AIAgentsBackend.totalActiveSessions : AIAgentsBackend.sessionsForProvider(modelData.id).length
                                readonly property bool isRunning: modelData.id === "auto" ? (sessionCount > 0) : AIAgentsBackend.isProviderRunning(modelData.id)
                                readonly property color brandColor: agentSubmenu.getProviderColor(modelData.id)

                                width: submenuLayout.width
                                height: 28
                                radius: StyleTokens.radiusButton
                                color: itemMouse.containsMouse
                                    ? StyleTokens.moduleHover
                                    : (submenuItem.isSelected ? StyleTokens.module : "transparent")

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 18
                                        height: 18
                                        radius: 9
                                        color: submenuItem.isSelected ? submenuItem.brandColor : StyleTokens.module

                                        WidgetIconGlyph {
                                            anchors.centerIn: parent
                                            glyph: modelData.icon
                                            size: 10
                                            color: submenuItem.isSelected ? "#ffffff" : submenuItem.brandColor
                                            widgetContext: root.widgetContext
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 18 - 6 - 20
                                        spacing: 0

                                        WidgetTextView {
                                            text: modelData.name
                                            role: "caption"
                                            colorOverride: submenuItem.isSelected ? StyleTokens.textPrimary : StyleTokens.textSecondary
                                            widgetContext: root.widgetContext
                                        }

                                        Row {
                                            spacing: 3

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 5
                                                height: 5
                                                radius: 2.5
                                                color: submenuItem.isRunning ? StyleTokens.success : StyleTokens.textDisabled
                                            }

                                            WidgetTextView {
                                                text: submenuItem.sessionCount > 0
                                                    ? (submenuItem.sessionCount + (submenuItem.sessionCount === 1 ? " session" : " sessions"))
                                                    : (submenuItem.isRunning ? "Running" : "Idle")
                                                role: "caption"
                                                colorOverride: submenuItem.isRunning ? StyleTokens.success : StyleTokens.textDisabled
                                                widgetContext: root.widgetContext
                                            }
                                        }
                                    }

                                    WidgetIconGlyph {
                                        anchors.verticalCenter: parent.verticalCenter
                                        glyph: "󰄲"
                                        size: 11
                                        color: StyleTokens.accent
                                        visible: submenuItem.isSelected
                                        widgetContext: root.widgetContext
                                    }
                                }

                                MouseArea {
                                    id: itemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        AIAgentsBackend.setSelectedProvider(modelData.id);
                                        root.agentSubmenuOpen = false;
                                    }
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: 2
                        }
                    }
                }

                // Scrollbar track & thumb
                Item {
                    id: submenuScrollTrack
                    visible: submenuFlickable.contentHeight > submenuFlickable.height
                    anchors.top: submenuFlickable.top
                    anchors.bottom: submenuFlickable.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    width: 6

                    Rectangle {
                        id: submenuScrollThumb
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 3
                        radius: 1.5
                        color: thumbMouse.containsMouse || thumbMouse.pressed ? "#80ffffff" : "#40ffffff"
                        height: Math.max(10, submenuFlickable.height * (submenuFlickable.height / Math.max(1, submenuFlickable.contentHeight)))
                        y: (submenuFlickable.contentY / Math.max(1, (submenuFlickable.contentHeight - submenuFlickable.height))) * (submenuFlickable.height - height)
                    }

                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.ArrowCursor
                        preventStealing: true
                        onPositionChanged: (mouse) => {
                            if (pressed) {
                                const trackH = submenuScrollTrack.height - submenuScrollThumb.height;
                                if (trackH > 0) {
                                    const ratio = Math.max(0, Math.min(1.0, (mouse.y - submenuScrollThumb.height / 2) / trackH));
                                    submenuFlickable.contentY = ratio * (submenuFlickable.contentHeight - submenuFlickable.height);
                                }
                            }
                        }
                        onPressed: (mouse) => {
                            const trackH = submenuScrollTrack.height - submenuScrollThumb.height;
                            if (trackH > 0) {
                                const ratio = Math.max(0, Math.min(1.0, (mouse.y - submenuScrollThumb.height / 2) / trackH));
                                submenuFlickable.contentY = ratio * (submenuFlickable.contentHeight - submenuFlickable.height);
                            }
                        }
                    }
                }

                WheelHandler {
                    target: submenuFlickable
                    onWheel: (event) => {
                        const delta = Math.abs(event.angleDelta.y) >= 120 ? (event.angleDelta.y > 0 ? 36 : -36) : (event.angleDelta.y * 0.5);
                        const maxScroll = Math.max(0, submenuFlickable.contentHeight - submenuFlickable.height);
                        submenuFlickable.contentY = Math.max(0, Math.min(maxScroll, submenuFlickable.contentY - delta));
                    }
                }
            }
        }
    }
}
