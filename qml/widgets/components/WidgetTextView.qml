import QtQuick
import IslandBackend

Item {
    id: root

    property string text: ""
    property string role: "body" // "hero" | "title" | "body" | "caption" | "metric" | "code"
    property string overflowMode: "elide" // "elide" | "marquee" | "wrap" | "clip"
    property int maximumLineCount: overflowMode === "wrap" ? 0 : 1
    property real marqueeSpeed: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.textScrollSpeed > 0)
        ? UserConfig.textScrollSpeed
        : ((widgetContext && widgetContext.textScrollSpeed > 0)
            ? widgetContext.textScrollSpeed
            : ((widgetContext && widgetContext.claudeCodeScrollSpeed > 0)
                ? widgetContext.claudeCodeScrollSpeed
                : 17))
    property color colorOverride: StyleTokens.transparent
    property bool measureOnly: false
    property var widgetContext: null
    property int horizontalAlignment: Text.AlignLeft
    property int verticalAlignment: overflowMode === "wrap" ? Text.AlignTop : Text.AlignVCenter
    property bool tabularFigures: role === "metric" || role === "hero"

    property string fontFamilyOverride: ""
    property int fontSizeOverride: 0
    property int fontWeightOverride: 0
    property bool hoveredOverride: false

    readonly property string iconFont: widgetContext ? widgetContext.iconFontFamily : "monospace"
    readonly property string textFont: widgetContext ? widgetContext.textFontFamily : "sans-serif"
    readonly property string heroFont: widgetContext ? widgetContext.heroFontFamily : "sans-serif"
    readonly property int bodyFontSize: widgetContext ? widgetContext.bodyFontSize : 16
    readonly property int titleFontSize: widgetContext ? widgetContext.titleFontSize : 20

    // Font family by role
    readonly property string computedFontFamily: {
        if (fontFamilyOverride !== "")
            return fontFamilyOverride;
        switch (role) {
        case "hero": return heroFont;
        case "code": return iconFont;
        default: return textFont;
        }
    }

    // Font size by role
    readonly property int computedFontSize: {
        if (fontSizeOverride > 0)
            return fontSizeOverride;
        switch (role) {
        case "hero": return Math.round(26 * bodyFontSize / 16.0);
        case "title": return Math.round(titleFontSize);
        case "body": return Math.round(13 * bodyFontSize / 16.0);
        case "caption": return Math.round(11 * bodyFontSize / 16.0);
        case "metric": return Math.round(15 * bodyFontSize / 16.0);
        case "code": return Math.round(11 * bodyFontSize / 16.0);
        default: return Math.round(bodyFontSize);
        }
    }

    // Font weight by role
    readonly property int computedFontWeight: {
        if (fontWeightOverride > 0)
            return fontWeightOverride;
        switch (role) {
        case "hero": return Font.Bold;
        case "title": return Font.DemiBold;
        case "metric": return Font.Bold;
        case "caption": return Font.Normal;
        default: return Font.Medium;
        }
    }

    // Color by role
    readonly property color computedColor: {
        if (colorOverride !== StyleTokens.transparent && colorOverride.a > 0)
            return colorOverride;
        switch (role) {
        case "hero":
        case "metric":
            return StyleTokens.textPrimaryBright;
        case "title":
            return StyleTokens.textPrimary;
        case "body":
            return StyleTokens.textSecondary;
        case "caption":
            return StyleTokens.textTertiary;
        case "code":
            return StyleTokens.textSoft;
        case "onAccent":
        case "onPrimary":
            return StyleTokens.textOnAccent;
        case "onSecondary":
            return StyleTokens.textOnSecondary;
        case "onTertiary":
            return StyleTokens.textOnTertiary;
        case "onHover":
            return StyleTokens.textOnHover;
        case "onError":
        case "onDanger":
            return StyleTokens.textOnError;
        case "highlighted":
            return StyleTokens.textHighlighted;
        default:
            return StyleTokens.textPrimary;
        }
    }

    // Exposed dimensions for slot sizing (calculated purely from staticText)
    readonly property real measuredWidth: staticText.implicitWidth
    readonly property real measuredHeight: staticText.implicitHeight

    implicitWidth: measuredWidth
    implicitHeight: measuredHeight
    width: implicitWidth
    height: implicitHeight
    clip: overflowMode === "marquee" || overflowMode === "clip"

    // Standard static text display (elide, wrap, clip, and intrinsic measurement probe)
    Text {
        id: staticText
        visible: !root.measureOnly && root.overflowMode !== "marquee"
        x: 0
        y: 0
        width: (root.overflowMode === "wrap" && root.width > 0) ? root.width : parent.width
        height: parent.height
        text: root.text
        font.family: root.computedFontFamily
        font.pixelSize: root.computedFontSize
        font.weight: root.computedFontWeight
        color: root.computedColor
        font.features: root.tabularFigures ? { "tnum": 1 } : {}
        wrapMode: root.overflowMode === "wrap" ? Text.Wrap : Text.NoWrap
        maximumLineCount: root.maximumLineCount > 0 ? root.maximumLineCount : (root.overflowMode === "wrap" ? 0 : 1)
        elide: root.overflowMode === "elide" ? Text.ElideRight : Text.ElideNone
        horizontalAlignment: root.horizontalAlignment
        verticalAlignment: root.verticalAlignment
    }

    // Marquee scrolling display - instantiated lazily via Loader ONLY when overflowMode is "marquee"
    Loader {
        id: marqueeLoader
        anchors.fill: parent
        active: !root.measureOnly && root.overflowMode === "marquee"

        sourceComponent: Component {
            Item {
                id: marqueeContainer
                anchors.fill: parent
                clip: true

                HoverHandler {
                    id: hoverHandler
                }

                readonly property bool effectiveHovered: hoverHandler.hovered || root.hoveredOverride
                readonly property bool needsScroll: root.measuredWidth > root.width && root.width > 0
                readonly property real textGap: 28
                readonly property bool scrollOnlyOnHover: !!(typeof UserConfig !== "undefined" && UserConfig && UserConfig.scrollTextOnlyOnHover)
                readonly property bool canScroll: needsScroll && (!scrollOnlyOnHover || effectiveHovered)

                function resetMarquee() {
                    marqueeAnim.stop();
                    scrollCanvas.x = 0;
                    if (canScroll && root.visible) {
                        marqueeAnim.restart();
                    }
                }

                Connections {
                    target: root
                    function onTextChanged() { marqueeContainer.resetMarquee(); }
                    function onWidthChanged() { marqueeContainer.resetMarquee(); }
                    function onMarqueeSpeedChanged() { marqueeContainer.resetMarquee(); }
                    function onHoveredOverrideChanged() {
                        if (marqueeContainer.scrollOnlyOnHover) {
                            if (marqueeContainer.effectiveHovered) {
                                marqueeContainer.resetMarquee();
                            } else {
                                marqueeAnim.stop();
                                scrollCanvas.x = 0;
                            }
                        }
                    }
                }

                Item {
                    id: scrollCanvas
                    width: root.measuredWidth * 2 + marqueeContainer.textGap
                    height: parent.height
                    x: 0

                    Behavior on x {
                        enabled: !marqueeAnim.running
                        NumberAnimation {
                            duration: 250
                            easing.type: Easing.OutQuad
                        }
                    }

                    Text {
                        id: mainMarqueeText
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.text
                        font.family: root.computedFontFamily
                        font.pixelSize: root.computedFontSize
                        font.weight: root.computedFontWeight
                        color: root.computedColor
                        font.features: root.tabularFigures ? { "tnum": 1 } : {}
                    }

                    Text {
                        id: duplicateMarqueeText
                        anchors.left: mainMarqueeText.right
                        anchors.leftMargin: marqueeContainer.textGap
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.text
                        font.family: root.computedFontFamily
                        font.pixelSize: root.computedFontSize
                        font.weight: root.computedFontWeight
                        color: root.computedColor
                        font.features: root.tabularFigures ? { "tnum": 1 } : {}
                        visible: marqueeContainer.needsScroll
                    }

                    SequentialAnimation {
                        id: marqueeAnim
                        running: marqueeContainer.canScroll && root.visible
                        loops: Animation.Infinite

                        PauseAnimation { duration: 1200 }
                        NumberAnimation {
                            target: scrollCanvas
                            property: "x"
                            from: 0
                            to: -(root.measuredWidth + marqueeContainer.textGap)
                            duration: Math.max(1000, (root.measuredWidth + marqueeContainer.textGap) / root.marqueeSpeed * 1000)
                            easing.type: Easing.Linear
                        }
                        PauseAnimation { duration: 800 }
                        PropertyAction { target: scrollCanvas; property: "x"; value: 0 }
                    }
                }
            }
        }
    }
}
