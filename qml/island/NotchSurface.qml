import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property color color: "#000000"
    property color borderColor: "transparent"
    property real borderWidth: 0
    property real radius: 14
    property real topCornerRadius: 6
    property real bottomCornerRadius: radius

    readonly property real springStiffness: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.islandSpringStiffness > 0)
        ? UserConfig.islandSpringStiffness : 4.0
    readonly property real springDamping: (typeof UserConfig !== "undefined" && UserConfig && UserConfig.islandSpringDamping > 0)
        ? UserConfig.islandSpringDamping : 0.34

    Behavior on topCornerRadius {
        SpringAnimation {
            spring: root.springStiffness
            damping: root.springDamping
            epsilon: 0.25
            mass: 1.0
        }
    }

    Behavior on bottomCornerRadius {
        SpringAnimation {
            spring: root.springStiffness
            damping: root.springDamping
            epsilon: 0.25
            mass: 1.0
        }
    }

    readonly property real clampedTopCornerRadius: Math.max(0, Math.min(topCornerRadius, width / 2, height / 2))
    readonly property real clampedBottomCornerRadius: Math.max(0, Math.min(bottomCornerRadius, width / 2, height / 2))

    Shape {
        id: surface
        anchors.fill: parent
        z: -1
        asynchronous: false
        layer.enabled: true
        layer.samples: 4

        readonly property real topRadius: root.clampedTopCornerRadius
        readonly property real bottomRadius: root.clampedBottomCornerRadius
        readonly property real strokeW: Math.max(0, root.borderWidth)
        readonly property real halfStroke: strokeW / 2
        readonly property real leftPos: halfStroke
        readonly property real topPos: halfStroke
        readonly property real rightPos: Math.max(leftPos, width - halfStroke)
        readonly property real bottomPos: Math.max(topPos, height - halfStroke)
        readonly property real kKappa: 0.5522847498

        ShapePath {
            strokeWidth: surface.strokeW
            strokeColor: surface.strokeW > 0 ? root.borderColor : "transparent"
            fillColor: root.color
            joinStyle: ShapePath.MiterJoin
            capStyle: ShapePath.FlatCap

            startX: surface.leftPos
            startY: surface.topPos

            // 1. Top-left concave flare into screen edge
            PathCubic {
                control1X: surface.leftPos + surface.topRadius * (1.0 - surface.kKappa)
                control1Y: surface.topPos
                control2X: surface.leftPos + surface.topRadius
                control2Y: surface.topPos + surface.topRadius * (1.0 - surface.kKappa)
                x: surface.leftPos + surface.topRadius
                y: surface.topPos + surface.topRadius
            }

            // Left vertical edge
            PathLine {
                x: surface.leftPos + surface.topRadius
                y: surface.bottomPos - surface.bottomRadius
            }

            // 2. Bottom-left convex rounded corner
            PathCubic {
                control1X: surface.leftPos + surface.topRadius
                control1Y: surface.bottomPos - surface.bottomRadius * (1.0 - surface.kKappa)
                control2X: surface.leftPos + surface.topRadius + surface.bottomRadius * (1.0 - surface.kKappa)
                control2Y: surface.bottomPos
                x: surface.leftPos + surface.topRadius + surface.bottomRadius
                y: surface.bottomPos
            }

            // Bottom horizontal edge
            PathLine {
                x: surface.rightPos - surface.topRadius - surface.bottomRadius
                y: surface.bottomPos
            }

            // 3. Bottom-right convex rounded corner
            PathCubic {
                control1X: surface.rightPos - surface.topRadius - surface.bottomRadius * (1.0 - surface.kKappa)
                control1Y: surface.bottomPos
                control2X: surface.rightPos - surface.topRadius
                control2Y: surface.bottomPos - surface.bottomRadius * (1.0 - surface.kKappa)
                x: surface.rightPos - surface.topRadius
                y: surface.bottomPos - surface.bottomRadius
            }

            // Right vertical edge
            PathLine {
                x: surface.rightPos - surface.topRadius
                y: surface.topPos + surface.topRadius
            }

            // 4. Top-right concave flare into screen edge
            PathCubic {
                control1X: surface.rightPos - surface.topRadius
                control1Y: surface.topPos + surface.topRadius * (1.0 - surface.kKappa)
                control2X: surface.rightPos - surface.topRadius * (1.0 - surface.kKappa)
                control2Y: surface.topPos
                x: surface.rightPos
                y: surface.topPos
            }

            // Top horizontal edge closing path
            PathLine {
                x: surface.leftPos
                y: surface.topPos
            }
        }
    }
}
