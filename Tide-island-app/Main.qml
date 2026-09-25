import QtQuick
import QtQuick.Controls
import TideIsland 1.0

ApplicationWindow {
    id: window
    visible: true
    width: 1000
    height: 600
    minimumWidth: 800
    minimumHeight: 540
    title: "Tide Island Settings"
    color: Theme.totalBgColor
    palette.window: Theme.totalBgColor
    palette.windowText: Theme.textColor
    palette.base: Theme.inputBgColor
    palette.alternateBase: Theme.componentBgColor
    palette.text: Theme.textColor
    palette.button: Theme.mutedButtonColor
    palette.buttonText: Theme.mutedButtonTextColor
    palette.highlight: Theme.selectedColor
    palette.highlightedText: Theme.buttonTextColor
    palette.placeholderText: Theme.subtleTextColor

    property int currentPage: 1

    Behavior on color {
        ColorAnimation { duration: Theme.animationDuration }
    }

    function pageForIndex(index) {
        switch (index) {
        case 1:
            return generalPage
        case 2:
            return islandPage
        case 3:
            return interactionPage
        case 4:
            return gesturesPage
        case 5:
            return animationsPage
        case 6:
            return widgetsPage
        case 7:
            return launcherPage
        case 8:
            return wallpaperPage
        case 9:
            return fontPage
        case 10:
            return shortcutPage
        case 11:
            return documentPage
        default:
            return null
        }
    }

    function selectPage(index) {
        if (index === currentPage) {
            return
        }

        const nextPage = pageForIndex(index)
        if (!nextPage) {
            return
        }

        const previousPage = pageForIndex(currentPage)
        currentPage = index

        if (previousPage) {
            previousPage.hidePage()
        }

        if (nextPage) {
            if (nextPage === launcherPage && typeof launcherPage.refreshFavorites === "function") {
                launcherPage.refreshFavorites()
            }
            nextPage.showPage()
        }
    }

    Rectangle {
        id: mainSplitLine
        height: parent.height - 60
        width: 2
        color: Theme.splitLineColor
        x: 180
        y: 30

        DragHandler {
            target: mainSplitLine
            xAxis.enabled: true
            yAxis.enabled: false
            xAxis.minimum: 50
            xAxis.maximum: 250
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            cursorShape: Qt.SizeHorCursor
        }
    }

    Item {
        id: outline
        width: mainSplitLine.x
        height: window.height

        Text {
            id: title
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40
            color: Theme.textColor
            text: mainSplitLine.x < 130 ? "T" : "Tide Island"
            font.pixelSize: 23
            font.family: Theme.titleFontFamily

            Behavior on color { ColorAnimation { duration: Theme.animationDuration } }

            MouseArea {
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                anchors.fill: parent
                onEntered: title.color = Theme.selectedColor
                onExited: title.color = Theme.textColor
                onClicked: Qt.openUrlExternally("https://github.com/enhaoswen/Tide-island")
            }
        }

        Column {
            id: navColumn
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: title.bottom
            anchors.topMargin: 20
            spacing: 8

            Repeater {
                model: [
                    { id: 1, label: "General", shortLabel: "⚙", tip: "General Settings" },
                    { id: 2, label: "Island & Notch", shortLabel: "⬭", tip: "Island & Notch Layout" },
                    { id: 3, label: "Interaction", shortLabel: "⇄", tip: "Interaction & Mouse Actions" },
                    { id: 4, label: "Gestures", shortLabel: "✋", tip: "Swipe & Gesture Navigation" },
                    { id: 5, label: "Animations", shortLabel: "⚡", tip: "Spring Physics & Animation Timing" },
                    { id: 6, label: "Widgets", shortLabel: "▦", tip: "Widgets" },
                    { id: 7, label: "Launcher", shortLabel: "⊞", tip: "Application Launcher" },
                    { id: 8, label: "Wallpaper", shortLabel: "🖼", tip: "Wallpaper & System Animations" },
                    { id: 9, label: "Typography", shortLabel: "Aa", tip: "Font & Typography" },
                    { id: 10, label: "Shortcuts", shortLabel: "⌨", tip: "Compositor Shortcuts" },
                    { id: 11, label: "Documentation", shortLabel: "ℹ", tip: "Documentation & System" }
                ]

                delegate: Item {
                    id: tabDelegate
                    readonly property bool selected: window.currentPage === modelData.id
                    readonly property bool compact: mainSplitLine.x < 130

                    width: compact ? 36 : Math.max(80, outline.width - 24)
                    height: 30
                    anchors.horizontalCenter: parent.horizontalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: tabDelegate.selected
                            ? Theme.accentSoftColor
                            : (tabMouse.containsMouse ? Theme.controlHoverColor : "transparent")

                        Behavior on color { ColorAnimation { duration: Theme.animationDuration } }
                    }

                    Text {
                        id: tabItem
                        anchors.centerIn: parent
                        color: tabDelegate.selected ? Theme.selectedColor : Theme.textColor
                        text: tabDelegate.compact ? modelData.shortLabel : modelData.label
                        font.family: tabDelegate.compact ? Theme.fontFamily : Theme.titleFontFamily
                        font.pixelSize: tabDelegate.compact ? 16 : 17
                        font.weight: tabDelegate.selected ? Font.Bold : Font.Normal

                        Behavior on color { ColorAnimation { duration: Theme.animationDuration } }
                    }

                    ToolTip.visible: tabDelegate.compact && tabMouse.containsMouse
                    ToolTip.text: modelData.tip
                    ToolTip.delay: 300

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onClicked: window.selectPage(modelData.id)
                    }
                }
            }
        }

        Text {
            id: appearanceButton
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            text: Theme.darkMode ? "Dark" : "Light"
            color: Theme.textColor
            font.family: Theme.titleFontFamily
            font.pixelSize: 20

            Behavior on color {
                ColorAnimation { duration: Theme.animationDuration }
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: appearanceButton.color = Theme.selectedColor
                onExited: appearanceButton.color = Theme.textColor
                onClicked: {
                    const nextDark = !Theme.darkMode
                    ConfigStore.setValue("themeStyle", nextDark ? "black" : "white")
                    ConfigStore.save()
                    backend.setColorScheme(nextDark ? "dark" : "light")
                }
            }
        }
    }

    Item {
        id: page
        anchors.left: mainSplitLine.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        General {
            id: generalPage
            anchors.fill: parent
            visible: true
            enabled: true
            opacity: 1
        }

        NotchSettings {
            id: islandPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        Interaction {
            id: interactionPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        GesturesSettings {
            id: gesturesPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        AnimationsSettings {
            id: animationsPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        WidgetsSettings {
            id: widgetsPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        ApplicationLauncherSettings {
            id: launcherPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        WallpaperSettings {
            id: wallpaperPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        FontSettings {
            id: fontPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        Shortcut {
            id: shortcutPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }

        Document {
            id: documentPage
            anchors.fill: parent
            visible: false
            enabled: false
            opacity: 0
        }
    }

    Rectangle {
        id: configErrorBanner

        readonly property bool hasError: ConfigStore.errorString.length > 0

        z: 20
        visible: hasError
        opacity: hasError ? 1 : 0
        anchors.left: mainSplitLine.right
        anchors.leftMargin: 24
        anchors.right: parent.right
        anchors.rightMargin: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        height: Math.max(48, errorText.implicitHeight + 20)
        radius: 8
        color: Theme.errorBgColor
        border.width: 1
        border.color: Theme.errorBorderColor

        Behavior on opacity { NumberAnimation { duration: Theme.animationDuration } }

        Text {
            id: errorText
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: rewriteButton.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: "Config file error: " + ConfigStore.errorString
            color: Theme.errorTextColor
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.family: Theme.textFontFamily
            font.pixelSize: 13
        }

        Rectangle {
            id: rewriteButton
            width: 112
            height: 32
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            radius: 6
            color: rewriteMouse.pressed ? Theme.buttonPressedColor
                                        : rewriteMouse.containsMouse ? Theme.buttonHoverColor
                                                                    : Theme.buttonColor

            Behavior on color { ColorAnimation { duration: Theme.animationDuration } }

            Text {
                anchors.centerIn: parent
                text: "Rewrite"
                color: Theme.buttonTextColor
                font.family: Theme.textFontFamily
                font.pixelSize: 13
            }

            MouseArea {
                id: rewriteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ConfigStore.save()
            }
        }
    }

    Rectangle {
        id: saveFeedbackToast
        z: 30
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: toastRow.implicitWidth + 24
        height: 32
        radius: 16
        color: Theme.cardBgColor
        border.width: 1
        border.color: Theme.accentColor
        opacity: 0
        visible: opacity > 0.01

        Behavior on opacity { NumberAnimation { duration: 200 } }

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                text: "✓"
                color: Theme.accentColor
                font.pixelSize: 13
                font.weight: Font.Bold
            }

            Text {
                text: "Settings saved"
                color: Theme.textColor
                font.family: Theme.textFontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        Timer {
            id: toastTimer
            interval: 1600
            onTriggered: saveFeedbackToast.opacity = 0
        }
    }

    Connections {
        target: ConfigStore
        function onSaved(success) {
            if (success) {
                saveFeedbackToast.opacity = 1
                toastTimer.restart()
            }
        }
    }
}
