import QtQuick
import Quickshell
import Quickshell.Wayland
import IslandBackend

PanelWindow {
    id: root

    readonly property var userConfig: UserConfig
    readonly property string notchPosition: userConfig.notchPosition || "top-center"
    readonly property bool isBottom: notchPosition === "bottom-center" || notchPosition === "bottom-left" || notchPosition === "bottom-right"

    // Wayland layer: WlrLayer.Bottom ensures the overlay renders strictly under existing bars, widgets, and windows
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "tide-island-bar-overlay"

    // Never displace windows, and never displaced by other bars
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: -1

    // Empty region ensures all pointer and touch events are 100% click-through to underlying bars and windows
    mask: Region {}

    anchors {
        top: !root.isBottom
        bottom: root.isBottom
        left: true
        right: true
    }

    // 4px extra for macOS ambient drop shadow
    implicitHeight: Math.max(1, userConfig.barOverlayHeight) + 4
    color: StyleTokens.transparent

    // Monitor window states (maximized & fullscreen) on this screen
    Loader {
        id: hyprlandIntegrationLoader
        active: CompositorBackend.compositor !== "niri"
        asynchronous: false
        source: active ? "qml/island/HyprlandWindowIntegration.qml" : ""
    }

    Binding {
        target: hyprlandIntegrationLoader.item
        property: "screenObject"
        value: root.screen
        when: hyprlandIntegrationLoader.item !== null
    }

    readonly property bool isFullscreenActive: hyprlandIntegrationLoader.item ? !!hyprlandIntegrationLoader.item.isFullscreen : false
    readonly property bool isMaximizedActive: hyprlandIntegrationLoader.item ? !!hyprlandIntegrationLoader.item.isMaximized : false

    readonly property bool shouldShow: {
        if (!userConfig.barBackgroundOverlayEnabled)
            return false;
        if (userConfig.hideNotchInFullscreen && isFullscreenActive)
            return false;
        if (userConfig.barOverlayOnlyWhenMaximized)
            return isMaximizedActive;
        return true;
    }

    // Container with fade in/out animation
    Item {
        id: barContainer
        anchors.fill: parent
        opacity: root.shouldShow ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
        }

        // Bar background body matching tide-island background
        Rectangle {
            id: backdropRect
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: !root.isBottom ? parent.top : undefined
            anchors.bottom: root.isBottom ? parent.bottom : undefined
            height: Math.max(1, userConfig.barOverlayHeight)
            color: Qt.rgba(StyleTokens.panel.r, StyleTokens.panel.g, StyleTokens.panel.b, userConfig.islandBackgroundOpacity / 100.0)

            Behavior on color {
                ColorAnimation { duration: 280; easing.type: Easing.InOutQuad }
            }

            // Bottom hairline border matching island border outline if enabled
            Rectangle {
                id: hairlineBorder
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: !root.isBottom ? parent.bottom : undefined
                anchors.top: root.isBottom ? parent.top : undefined
                height: userConfig.notchBorderEnabled ? Math.max(1, userConfig.notchBorderWidth) : 0
                color: userConfig.notchBorderEnabled
                    ? (StyleTokens.isDark ? "#33ffffff" : "#26000000")
                    : StyleTokens.clearBlack
                visible: userConfig.notchBorderEnabled && height > 0

                Behavior on color {
                    ColorAnimation { duration: 260; easing.type: Easing.InOutQuad }
                }
            }
        }

        // Soft macOS-style ambient drop shadow cast onto windows/desktop below
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: !root.isBottom ? backdropRect.bottom : undefined
            anchors.bottom: root.isBottom ? backdropRect.top : undefined
            height: 4
            gradient: Gradient {
                GradientStop {
                    position: !root.isBottom ? 0.0 : 1.0
                    color: Qt.rgba(0, 0, 0, StyleTokens.isDark ? 0.22 : 0.08)
                }
                GradientStop {
                    position: !root.isBottom ? 1.0 : 0.0
                    color: "transparent"
                }
            }
        }
    }
}
