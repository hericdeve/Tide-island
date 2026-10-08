import QtQuick

// On-screen readout for PerfProbe (Phase 0). Display-only: it is not part of
// the window's input mask, so it never intercepts clicks.
Rectangle {
    id: root

    readonly property string graphicsApi: {
        switch (GraphicsInfo.api) {
        case GraphicsInfo.Software: return "software";
        case GraphicsInfo.OpenGL: return "opengl";
        case GraphicsInfo.Vulkan: return "vulkan";
        case GraphicsInfo.Direct3D11: return "d3d11";
        case GraphicsInfo.Direct3D12: return "d3d12";
        case GraphicsInfo.Metal: return "metal";
        case GraphicsInfo.Null: return "null";
        default: return "unknown";
        }
    }

    readonly property color okColor: "#7ee787"
    readonly property color warnColor: "#f2cc60"
    readonly property color badColor: "#ff7b72"

    function frameColor(ms) {
        if (ms <= PerfProbe.vsyncMs * 1.2)
            return okColor;
        if (ms <= PerfProbe.vsyncMs * PerfProbe.jankFactor * 1.5)
            return warnColor;
        return badColor;
    }

    visible: PerfProbe.enabled
    width: column.implicitWidth + 16
    height: column.implicitHeight + 12
    radius: 8
    color: "#d9000000"
    border.width: 1
    border.color: "#33ffffff"

    Column {
        id: column
        x: 8
        y: 6
        spacing: 2

        Text {
            font.family: "monospace"
            font.pixelSize: 11
            font.bold: true
            color: root.frameColor(PerfProbe.avgMs)
            text: PerfProbe.fps.toFixed(1) + " fps  avg " + PerfProbe.avgMs.toFixed(2)
                + "ms  worst " + PerfProbe.worstMs.toFixed(1) + "ms"
        }

        Text {
            font.family: "monospace"
            font.pixelSize: 10
            color: "#c9d1d9"
            text: "vsync≈" + PerfProbe.vsyncMs.toFixed(2) + "ms (" + (1000 / PerfProbe.vsyncMs).toFixed(0)
                + "Hz)  janks " + PerfProbe.jankTotal + "  dropped " + PerfProbe.droppedTotal
                + "  " + root.graphicsApi
        }

        Repeater {
            model: PerfProbe.recentReports

            Text {
                required property var modelData
                font.family: "monospace"
                font.pixelSize: 10
                color: root.frameColor(modelData.maxMs)
                text: PerfProbe.formatReport(modelData)
            }
        }
    }
}
