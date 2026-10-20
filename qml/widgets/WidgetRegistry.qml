import QtQuick
import Quickshell

pragma Singleton

QtObject {
    id: root

    readonly property var catalog: [
        {
            id: "media_player",
            name: "Media Player",
            description: "Now playing track with album art, scrubber, lyrics, and controls",
            icon: "󰎆",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 2,
            fullComponent: Qt.resolvedUrl("media_player/Full.qml"),
            minimumComponent: Qt.resolvedUrl("media_player/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("media_player/Circle.qml")
        },
        {
            id: "calendar",
            name: "Calendar",
            description: "Month date strip with synced Google Calendar events",
            icon: "󰸗",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("calendar/Full.qml"),
            minimumComponent: Qt.resolvedUrl("calendar/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("calendar/Circle.qml")
        },
        {
            id: "control_center",
            name: "Control Center",
            description: "Quick system controls for volume, brightness, network, and power",
            icon: "󰒓",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("control_center/Full.qml"),
            minimumComponent: Qt.resolvedUrl("control_center/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("control_center/Circle.qml")
        },
        {
            id: "pomodoro",
            name: "Pomotroid",
            description: "Pomotroid desktop integration with timer controls, sequence progress, and session tags",
            icon: "󰄉",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 2,
            fullComponent: Qt.resolvedUrl("pomodoro/Full.qml"),
            minimumComponent: Qt.resolvedUrl("pomodoro/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("pomodoro/Circle.qml")
        },
        {
            id: "clock",
            name: "Clock & Date",
            description: "Digital time display with current date and timezone",
            icon: "󰥔",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("clock/Full.qml"),
            minimumComponent: Qt.resolvedUrl("clock/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("clock/Circle.qml")
        },
        {
            id: "timer",
            name: "Timer & Stopwatch",
            description: "A focused countdown timer and stopwatch with ambient progress views",
            icon: "󰔛",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("timer/Full.qml"),
            minimumComponent: Qt.resolvedUrl("timer/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("timer/Circle.qml")
        },
        {
            id: "boring_face",
            name: "Boring Face",
            description: "Animated expressive smartwatch face with blinking eyes and smile",
            icon: "󰄛",
            supportedSizes: ["circle"],
            defaultSlotSpan: 1,
            fullComponent: "",
            minimumComponent: "",
            circleComponent: Qt.resolvedUrl("boring_face/Circle.qml")
        },
        {
            id: "system_stats",
            name: "System Stats",
            description: "Live CPU, RAM, storage, and battery resource monitors",
            icon: "󰍛",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("system_stats/Full.qml"),
            minimumComponent: Qt.resolvedUrl("system_stats/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("system_stats/Circle.qml")
        },
        {
            id: "ai_agents",
            name: "AI Agents",
            description: "AI assistant companion monitoring Claude Code, OpenCode v2, and Antigravity CLI (agy)",
            icon: "󰚩",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("ai_agents/Full.qml"),
            minimumComponent: Qt.resolvedUrl("ai_agents/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("ai_agents/Circle.qml")
        },
        {
            id: "pixel_pet",
            name: "Pixel Pet",
            description: "A sophisticated retro pixel companion that reacts to your music, system load, and daily care",
            icon: "󰄛",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 1,
            fullComponent: Qt.resolvedUrl("pixel_pet/Full.qml"),
            minimumComponent: Qt.resolvedUrl("pixel_pet/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("pixel_pet/Circle.qml")
        },
        {
            id: "todoist",
            name: "Todoist",
            description: "Full-featured Todoist client with natural language quick add, priority filters, project views, comments, and karma stats",
            icon: "󰄲",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 2,
            fullComponent: Qt.resolvedUrl("todoist/Full.qml"),
            minimumComponent: Qt.resolvedUrl("todoist/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("todoist/Circle.qml")
        }
        ,
        {
            id: "power_manager",
            name: "Power Manager",
            description: "System power profiles, thermal limits, sched-ext scheduler, and process management",
            icon: "󰚥",
            supportedSizes: ["full", "minimum", "circle"],
            defaultSlotSpan: 2,
            fullComponent: Qt.resolvedUrl("power_manager/Full.qml"),
            minimumComponent: Qt.resolvedUrl("power_manager/Minimum.qml"),
            circleComponent: Qt.resolvedUrl("power_manager/Circle.qml")
        }
    ]

    function getWidget(widgetId) {
        for (let i = 0; i < catalog.length; ++i) {
            if (catalog[i].id === widgetId)
                return catalog[i];
        }
        return null;
    }

    function hasSize(widgetId, size) {
        const widget = getWidget(widgetId);
        if (!widget || !widget.supportedSizes)
            return false;
        return widget.supportedSizes.indexOf(size) !== -1;
    }

    function getComponentUrl(widgetId, size) {
        const widget = getWidget(widgetId);
        if (!widget)
            return "";

        switch (size) {
        case "full":
        case "expanded":
            return widget.fullComponent || "";
        case "minimum":
        case "compact":
            return widget.minimumComponent || "";
        case "circle":
            return widget.circleComponent || "";
        default:
            return "";
        }
    }
}
