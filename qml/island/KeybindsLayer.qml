import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import IslandBackend
import "../widgets/components"

FocusScope {
    id: root
    anchors.fill: parent

    signal closeRequested()

    property bool showCondition: false
    property string iconFontFamily: ""
    property string textFontFamily: ""
    property string activeTab: "todoist"

    property string toastMessage: ""
    property bool toastVisible: false

    readonly property string monoFontFamily: "monospace"

    readonly property var currentList: {
        if (root.activeTab === "todoist") return root.todoistActions;
        if (root.activeTab === "shelf") return root.shelfActions;
        if (root.activeTab === "pomodoro") return root.pomodoroActions;
        return root.notchActions;
    }

    readonly property string noteText: {
        if (root.activeTab === "notch")
            return "Active when the notch window has keyboard focus, across all pages.";
        return "Active strictly when notch is focused and this page is active. Alphanumeric hotkeys (like 'q') yield automatically when typing in a text field.";
    }

    function copyToClipboard(text, successMsg) {
        if (copyProcess.running) {
            copyProcess.running = false;
        }
        copyProcess.command = ["sh", "-c", "printf \"%s\" \"$1\" | wl-copy", "sh", text];
        copyProcess.running = true;

        root.toastMessage = successMsg || "Copied to clipboard!";
        root.toastVisible = true;
        toastTimer.restart();
    }

    Process {
        id: copyProcess
        command: []
    }

    Timer {
        id: toastTimer
        interval: 2200
        repeat: false
        onTriggered: root.toastVisible = false
    }

    readonly property string submapsSnippet: `-- =============================================================================
-- Tide Island Widget Submaps (Manual Hyprland Configuration)
-- Add to ~/.config/hypr/config.d/keybinds.lua
-- =============================================================================
local ipc_prefix = "/usr/bin/quickshell ipc --any-display -p /usr/share/tide-island call "

-- Master Notch Submap (SUPER + I)
hl.bind(mod .. " + I", hl.dsp.submap("NOTCH"), { description = "Submap: Tide Island Notch" })
hl.define_submap("NOTCH", "reset", function()
    hl.bind("t", hl.dsp.submap("TODOIST"), { description = "Todoist submap" })
    hl.bind("s", hl.dsp.submap("SHELF"), { description = "File Shelf submap" })
    hl.bind("p", hl.dsp.submap("POMOTROID"), { description = "Pomotroid submap" })
    hl.bind("k", hl.dsp.exec_cmd(ipc_prefix .. "tide toggleKeybinds"), { description = "Toggle Keybinds page" })
    hl.bind("l", hl.dsp.exec_cmd(ipc_prefix .. "tide toggleLibrary"), { description = "Toggle Widget Library" })
    hl.bind("c", hl.dsp.exec_cmd(ipc_prefix .. "tide toggleControlCenter"), { description = "Toggle Control Center" })
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("catchall", hl.dsp.submap("reset"))
end)

-- Todoist Submap (SUPER + ALT + T or 't' from NOTCH)
hl.bind(mod .. " + ALT + T", hl.dsp.submap("TODOIST"), { description = "Submap: Todoist" })
hl.define_submap("TODOIST", "reset", function()
    hl.bind("a", hl.dsp.exec_cmd(ipc_prefix .. "todoist quickAdd"), { description = "Add task" })
    hl.bind("o", hl.dsp.exec_cmd(ipc_prefix .. "todoist openPage"), { description = "Open Todoist page" })
    hl.bind("s", hl.dsp.exec_cmd(ipc_prefix .. "todoist search"), { description = "Search tasks" })
    hl.bind("r", hl.dsp.exec_cmd(ipc_prefix .. "todoist refresh"), { description = "Refresh tasks" })
    hl.bind("tab", hl.dsp.exec_cmd(ipc_prefix .. "todoist nextTab"), { description = "Cycle tabs" })
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("catchall", hl.dsp.submap("reset"))
end)

-- File Shelf Submap (SUPER + ALT + S or 's' from NOTCH)
hl.bind(mod .. " + ALT + S", hl.dsp.submap("SHELF"), { description = "Submap: File Shelf" })
hl.define_submap("SHELF", "reset", function()
    hl.bind("o", hl.dsp.exec_cmd(ipc_prefix .. "shelf toggle"), { description = "Toggle shelf" })
    hl.bind("p", hl.dsp.exec_cmd(ipc_prefix .. "shelf paste"), { description = "Paste clipboard into shelf" })
    hl.bind("c", hl.dsp.exec_cmd(ipc_prefix .. "shelf clear"), { description = "Clear shelf" })
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("catchall", hl.dsp.submap("reset"))
end)

-- Pomotroid Submap (SUPER + ALT + P or 'p' from NOTCH)
hl.bind(mod .. " + ALT + P", hl.dsp.submap("POMOTROID"), { description = "Submap: Pomotroid" })
hl.define_submap("POMOTROID", "reset", function()
    hl.bind("space", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro toggleTimer"), { description = "Play / Pause" })
    hl.bind("p", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro toggleTimer"), { description = "Play / Pause" })
    hl.bind("s", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro skipRound"), { description = "Skip round" })
    hl.bind("r", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro restartRound"), { description = "Restart round" })
    hl.bind("x", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro resetTimer"), { description = "Reset timer" })
    hl.bind("o", hl.dsp.exec_cmd(ipc_prefix .. "pomodoro openPage"), { description = "Open Pomotroid page" })
    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("catchall", hl.dsp.submap("reset"))
end)`

    readonly property var tabDefs: [
        { id: "todoist", label: "Todoist", icon: "󰄬" },
        { id: "shelf", label: "File Shelf", icon: "󰉋" },
        { id: "pomodoro", label: "Pomotroid", icon: "󰔟" },
        { id: "notch", label: "General Notch", icon: "󰌌" },
        { id: "submaps", label: "Hyprland Submaps", icon: "󰘳" }
    ]

    readonly property var todoistActions: [
        { key: "q  /  a", chord: "a", action: "Add Task", desc: "Toggle & focus inline quick add task input", ipc: "todoist quickAdd" },
        { key: "/", chord: "s", action: "Search Tasks", desc: "Focus task search / filter query bar", ipc: "todoist search" },
        { key: "r", chord: "r", action: "Refresh Tasks", desc: "Synchronize tasks with Todoist server", ipc: "todoist refresh" },
        { key: "Tab", chord: "tab", action: "Next View Tab", desc: "Cycle Today → Upcoming → Inbox → Projects → Stats → Done", ipc: "todoist nextTab" },
        { key: "Shift+Tab", chord: "—", action: "Previous View Tab", desc: "Cycle backwards through view tabs", ipc: "—" },
        { key: "d", chord: "—", action: "Task Detail", desc: "Open editorial inspector card for first task", ipc: "—" },
        { key: "o", chord: "o", action: "Open Page", desc: "Expand notch directly to Todoist page", ipc: "todoist openPage" }
    ]

    readonly property var shelfActions: [
        { key: "Ctrl+V", chord: "p", action: "Paste Clipboard", desc: "Paste clipboard files or images directly into shelf tray", ipc: "shelf paste" },
        { key: "c", chord: "c", action: "Clear Shelf", desc: "Clear all staged files from shelf", ipc: "shelf clear" },
        { key: "Space  /  Enter", chord: "—", action: "Open Selected", desc: "Open selected file with default system handler", ipc: "—" },
        { key: "Delete  /  Backspace", chord: "—", action: "Remove File", desc: "Remove selected item from shelf", ipc: "—" },
        { key: "Left  /  Right", chord: "—", action: "Navigate Selection", desc: "Move active highlight across staged shelf cards", ipc: "—" },
        { key: "o", chord: "o", action: "Toggle Shelf", desc: "Toggle File Shelf expanded view on Page 0", ipc: "shelf toggle" }
    ]

    readonly property var pomodoroActions: [
        { key: "Space  /  p", chord: "space / p", action: "Play / Pause", desc: "Toggle running state of focus session", ipc: "pomodoro toggleTimer" },
        { key: "s  /  n", chord: "s", action: "Skip Round", desc: "Advance to next break or work round", ipc: "pomodoro skipRound" },
        { key: "r", chord: "r", action: "Restart Round", desc: "Restart current round from beginning", ipc: "pomodoro restartRound" },
        { key: "x  /  Shift+R", chord: "x", action: "Reset Timer", desc: "Reset pomodoro cycle back to round 1", ipc: "pomodoro resetTimer" },
        { key: "q", chord: "—", action: "Custom / App", desc: "Start custom session or toggle Pomotroid window", ipc: "—" },
        { key: "c", chord: "—", action: "Calendar Session", desc: "Start session from upcoming calendar event", ipc: "—" },
        { key: "o", chord: "o", action: "Open Page", desc: "Expand notch directly to Pomotroid page", ipc: "pomodoro openPage" }
    ]

    readonly property var notchActions: [
        { key: "Escape", chord: "escape", action: "Close Notch", desc: "Collapse notch or close currently open modal/layer", ipc: "—" },
        { key: "[", chord: "—", action: "Previous Page", desc: "Navigate left to previous expanded page or shelf", ipc: "tide swipeLeft" },
        { key: "]", chord: "—", action: "Next Page", desc: "Navigate right to next expanded page", ipc: "tide swipeRight" },
        { key: "1 .. 9", chord: "—", action: "Direct Jump", desc: "Jump directly to page N - 1 (1 = Shelf, 2 = Page 1)", ipc: "—" },
        { key: "k", chord: "k", action: "Toggle Keybinds", desc: "Toggle this interactive keybinds and submap layer", ipc: "tide toggleKeybinds" },
        { key: "l", chord: "l", action: "Toggle Library", desc: "Toggle widget catalog and placement showcase", ipc: "tide toggleLibrary" },
        { key: "c", chord: "c", action: "Control Center", desc: "Toggle system quick settings and toggles", ipc: "tide toggleControlCenter" }
    ]

    // Main Content Anchored Container (Zero binding loops)
    Item {
        id: mainContent
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 16
        anchors.bottomMargin: 16

        // 1. Header Toolbar
        Item {
            id: headerBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 38

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: Qt.rgba(StyleTokens.accent.r, StyleTokens.accent.g, StyleTokens.accent.b, 0.16)
                    border.width: 1
                    border.color: StyleTokens.accent

                    Text {
                        anchors.centerIn: parent
                        text: "󰌌"
                        font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                        font.pixelSize: 18
                        color: StyleTokens.accent
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: "Keybinds & Hyprland Submaps"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: StyleTokens.textPrimaryBright
                    }

                    Text {
                        text: "Page-scoped focus hotkeys & copyable Lua config for Hyprland"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 12
                        color: StyleTokens.textSecondary
                    }
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                height: 32
                radius: 16
                color: closeMouse.containsMouse ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰅖"
                    font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                    font.pixelSize: 14
                    color: StyleTokens.textSecondary
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeRequested()
                }
            }
        }

        // 2. Tab Navigation Strip
        Rectangle {
            id: tabBar
            anchors.top: headerBar.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            height: 36
            radius: 18
            color: StyleTokens.input
            border.width: 1
            border.color: StyleTokens.inputBorder

            Row {
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: root.tabDefs

                    Rectangle {
                        readonly property bool isSelected: root.activeTab === modelData.id
                        height: 28
                        width: tabInnerRow.implicitWidth + 20
                        radius: 14
                        color: isSelected
                            ? StyleTokens.accent
                            : (tabMouse.containsMouse ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : "transparent")

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            id: tabInnerRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.icon
                                font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                                font.pixelSize: 13
                                color: isSelected ? StyleTokens.textOnAccent : StyleTokens.textSecondary
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                                font.pixelSize: 12
                                font.weight: isSelected ? Font.Bold : Font.Normal
                                color: isSelected ? StyleTokens.textOnAccent : StyleTokens.textPrimary
                            }
                        }

                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeTab = modelData.id
                        }
                    }
                }
            }
        }

        // 3. Tab Body Content Area (Takes all remaining vertical space)
        Item {
            id: bodyContent
            anchors.top: tabBar.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            clip: true

            // Submaps View
            Item {
                id: submapsView
                visible: root.activeTab === "submaps"
                anchors.fill: parent

                Item {
                    id: submapsHeaderRow
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 34

                    Column {
                        anchors.left: parent.left
                        anchors.right: copyAllBtn.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "Hyprland Lua Submaps (~/.config/hypr/config.d/keybinds.lua)"
                            font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: StyleTokens.textPrimaryBright
                        }

                        Text {
                            text: "SUPER+I = Master notch. Standalone: SUPER+ALT+T (Todoist), SUPER+ALT+S (Shelf), SUPER+ALT+P (Pomotroid)."
                            font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                            font.pixelSize: 11
                            color: StyleTokens.textTertiary
                        }
                    }

                    Rectangle {
                        id: copyAllBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 30
                        width: copyAllRow.implicitWidth + 20
                        radius: 15
                        color: copyAllMouse.pressed ? StyleTokens.accentPressed : (copyAllMouse.containsMouse ? StyleTokens.accentSoft : StyleTokens.accent)
                        border.width: 1
                        border.color: StyleTokens.accent

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            id: copyAllRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰅍"
                                font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                                font.pixelSize: 13
                                color: StyleTokens.textOnAccent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Copy Submap Code"
                                font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: StyleTokens.textOnAccent
                            }
                        }

                        MouseArea {
                            id: copyAllMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyToClipboard(root.submapsSnippet, "Submap config copied!")
                        }
                    }
                }

                Rectangle {
                    id: codeBox
                    anchors.top: submapsHeaderRow.bottom
                    anchors.topMargin: 8
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    radius: 12
                    color: StyleTokens.isDark ? "#121317" : "#f0f2f5"
                    border.width: 1
                    border.color: StyleTokens.inputBorder

                    Flickable {
                        id: codeFlickable
                        anchors.fill: parent
                        anchors.margins: 12
                        contentWidth: codeText.implicitWidth
                        contentHeight: codeText.implicitHeight
                        clip: true

                        ScrollBar.vertical: ScrollBar {
                            active: true
                            policy: ScrollBar.AsNeeded
                        }
                        ScrollBar.horizontal: ScrollBar {
                            active: true
                            policy: ScrollBar.AsNeeded
                        }

                        TextEdit {
                            id: codeText
                            text: root.submapsSnippet
                            readOnly: true
                            selectByMouse: true
                            font.family: root.monoFontFamily
                            font.pixelSize: 11
                            color: StyleTokens.textPrimaryBright
                            wrapMode: TextEdit.NoWrap
                        }
                    }
                }
            }

            // Widget / Notch Hotkeys Sheet View
            Item {
                id: hotkeysView
                visible: root.activeTab !== "submaps"
                anchors.fill: parent

                // Info Callout
                Rectangle {
                    id: infoCallout
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 28
                    radius: 8
                    color: Qt.rgba(StyleTokens.accent.r, StyleTokens.accent.g, StyleTokens.accent.b, 0.10)
                    border.width: 1
                    border.color: Qt.rgba(StyleTokens.accent.r, StyleTokens.accent.g, StyleTokens.accent.b, 0.25)

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰋼"
                            font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                            font.pixelSize: 13
                            color: StyleTokens.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 26
                            text: root.noteText
                            font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                            font.pixelSize: 11
                            color: StyleTokens.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Table Header
                Item {
                    id: tableHeader
                    anchors.top: infoCallout.bottom
                    anchors.topMargin: 6
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 20

                    Text {
                        x: 8
                        width: 130
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Focus Hotkey"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: StyleTokens.textTertiary
                    }

                    Text {
                        x: 142
                        width: 130
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Action"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: StyleTokens.textTertiary
                    }

                    Text {
                        x: 276
                        width: 220
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Description"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: StyleTokens.textTertiary
                    }

                    Text {
                        x: 500
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Submap Chord / IPC"
                        font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: StyleTokens.textTertiary
                    }
                }

                // Table Container (Fills to bottom of bodyContent)
                Rectangle {
                    id: tableContainer
                    anchors.top: tableHeader.bottom
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    radius: 12
                    color: StyleTokens.input
                    border.width: 1
                    border.color: StyleTokens.inputBorder

                    ListView {
                        id: actionsList
                        anchors.fill: parent
                        anchors.margins: 4
                        clip: true
                        model: root.currentList
                        spacing: 3

                        ScrollBar.vertical: ScrollBar {
                            active: true
                            policy: ScrollBar.AsNeeded
                        }

                        delegate: Rectangle {
                            id: rowDelegate
                            width: actionsList.width
                            height: 38
                            radius: 8
                            color: rowMouse.containsMouse ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)) : "transparent"

                            Behavior on color { ColorAnimation { duration: 100 } }

                            // Column 1: Key Pill
                            Item {
                                id: colKey
                                anchors.left: parent.left
                                anchors.leftMargin: 6
                                width: 130
                                height: parent.height

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 22
                                    width: Math.max(30, keyText.implicitWidth + 12)
                                    radius: 6
                                    color: StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
                                    border.width: 1
                                    border.color: StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.15)

                                    Text {
                                        id: keyText
                                        anchors.centerIn: parent
                                        text: modelData.key
                                        font.family: root.monoFontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: StyleTokens.accent
                                    }
                                }
                            }

                            // Column 2: Action Label
                            Item {
                                id: colAction
                                anchors.left: colKey.right
                                width: 130
                                height: parent.height

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.action
                                    font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: StyleTokens.textPrimaryBright
                                }
                            }

                            // Column 3: Description
                            Item {
                                id: colDesc
                                anchors.left: colAction.right
                                width: 220
                                height: parent.height

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 10
                                    text: modelData.desc
                                    font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                                    font.pixelSize: 11
                                    color: StyleTokens.textSecondary
                                    elide: Text.ElideRight
                                }
                            }

                            // Column 4: Submap Chord & IPC trigger
                            Item {
                                id: colIpc
                                anchors.left: colDesc.right
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                height: parent.height

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    spacing: 6

                                    Rectangle {
                                        visible: modelData.chord !== "—"
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 20
                                        width: chordText.implicitWidth + 10
                                        radius: 4
                                        color: Qt.rgba(StyleTokens.accent.r, StyleTokens.accent.g, StyleTokens.accent.b, 0.15)

                                        Text {
                                            id: chordText
                                            anchors.centerIn: parent
                                            text: "chord: " + modelData.chord
                                            font.family: root.monoFontFamily
                                            font.pixelSize: 10
                                            color: StyleTokens.accent
                                        }
                                    }

                                    Rectangle {
                                        visible: modelData.ipc !== "—"
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 22
                                        width: 58
                                        radius: 5
                                        color: copyIpcMouse.containsMouse ? (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)) : (StyleTokens.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05))
                                        border.width: 1
                                        border.color: StyleTokens.inputBorder

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 4

                                            Text {
                                                text: "󰅍"
                                                font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                                                font.pixelSize: 10
                                                color: StyleTokens.textTertiary
                                            }

                                            Text {
                                                text: "IPC"
                                                font.family: root.monoFontFamily
                                                font.pixelSize: 10
                                                color: StyleTokens.textSecondary
                                            }
                                        }

                                        MouseArea {
                                            id: copyIpcMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const cmd = "/usr/bin/quickshell ipc --any-display -p /usr/share/tide-island call " + modelData.ipc;
                                                root.copyToClipboard(cmd, "IPC command copied!");
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }
                        }
                    }
                }
            }
        }
    }

    // 4. Copied Toast Feedback Banner (Direct child of root, floating above)
    Rectangle {
        id: toastBanner
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        anchors.horizontalCenter: parent.horizontalCenter
        height: 28
        width: toastRow.implicitWidth + 24
        radius: 14
        color: StyleTokens.isDark ? "#282c37" : "#e5e9f0"
        border.width: 1
        border.color: StyleTokens.accent
        visible: opacity > 0.001
        opacity: root.toastVisible ? 1.0 : 0.0
        z: 100

        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰄬"
                font.family: root.iconFontFamily !== "" ? root.iconFontFamily : "monospace"
                font.pixelSize: 12
                color: StyleTokens.success
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.toastMessage
                font.family: root.textFontFamily !== "" ? root.textFontFamily : "sans-serif"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: StyleTokens.textPrimaryBright
            }
        }
    }
}
