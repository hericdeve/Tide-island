import QtQuick
import IslandBackend

Item {
    id: root

    property alias model: listView.model
    property alias delegate: listView.delegate
    property alias spacing: listView.spacing
    property alias count: listView.count
    property alias currentIndex: listView.currentIndex
    property alias currentItem: listView.currentItem
    property alias header: listView.header
    property alias footer: listView.footer
    property alias contentY: listView.contentY
    property alias contentHeight: listView.contentHeight
    property alias boundsBehavior: listView.boundsBehavior
    property alias orientation: listView.orientation
    property alias clipChildren: listView.clip

    property bool loading: false
    property string emptyIcon: ""
    property string emptyTitle: "No items"
    property string emptySubtitle: ""
    property color emptyIconColor: StyleTokens.textTertiary
    property var widgetContext: null

    function positionViewAtIndex(index, mode) {
        listView.positionViewAtIndex(index, mode !== undefined ? mode : ListView.Beginning);
    }

    function positionViewAtBeginning() {
        listView.positionViewAtBeginning();
    }

    function positionViewAtEnd() {
        listView.positionViewAtEnd();
    }

    clip: true

    ListView {
        id: listView
        anchors.fill: parent
        spacing: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true

        WheelHandler {
            target: null
            orientation: Qt.Vertical
            acceptedDevices: PointerDevice.AllDevices
            onWheel: (event) => {
                const px = (event.pixelDelta && event.pixelDelta.x !== undefined) ? event.pixelDelta.x : 0;
                const py = (event.pixelDelta && event.pixelDelta.y !== undefined) ? event.pixelDelta.y : 0;
                const ax = (event.angleDelta && event.angleDelta.x !== undefined) ? event.angleDelta.x : 0;
                const ay = (event.angleDelta && event.angleDelta.y !== undefined) ? event.angleDelta.y : 0;
                const dx = Math.abs(px) > 0.001 ? px : (ax / 120.0 * 80);
                const dy = Math.abs(py) > 0.001 ? py : (ay / 120.0 * 80);

                // If primarily horizontal, do not consume so page-switching gesture strip can handle it
                if (Math.abs(dx) > Math.abs(dy) && Math.abs(dx) > 1.0) {
                    return;
                }

                if (Math.abs(dy) > 0.001) {
                    const minY = listView.originY;
                    const maxY = Math.max(minY, listView.originY + listView.contentHeight - listView.height);
                    listView.contentY = Math.max(minY, Math.min(maxY, listView.contentY - dy));
                    scrollIndicatorTimer.restart();
                    event.accepted = true;
                }
            }
        }
    }

    // ── Subtle Scroll Indicator ───────────────────────────────────────────────
    Rectangle {
        id: scrollThumb
        anchors.right: parent.right
        anchors.rightMargin: 2
        width: 3
        radius: 1.5
        color: StyleTokens.textTertiary
        visible: listView.contentHeight > listView.height
        opacity: (listView.moving || listView.flicking || scrollIndicatorTimer.running) ? 0.6 : 0.0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        height: Math.max(16, listView.height * (listView.height / Math.max(1, listView.contentHeight)))
        y: {
            const maxScroll = Math.max(1, listView.contentHeight - listView.height);
            const scrollRatio = Math.max(0, Math.min(1.0, (listView.contentY - listView.originY) / maxScroll));
            return scrollRatio * (listView.height - height);
        }
    }

    Timer {
        id: scrollIndicatorTimer
        interval: 800
        repeat: false
    }

    // ── Built-in Loading State Overlay ───────────────────────────────────────
    Item {
        id: loadingOverlay
        anchors.centerIn: parent
        visible: root.loading
        width: 160
        height: 60

        Column {
            anchors.centerIn: parent
            spacing: 6

            WidgetIconGlyph {
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: "󰑐"
                size: 22
                animation: "spin"
                color: StyleTokens.accent
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                text: "Loading..."
                colorOverride: StyleTokens.textSecondary
                widgetContext: root.widgetContext
            }
        }
    }

    // ── Built-in Empty State Overlay ─────────────────────────────────────────
    Item {
        id: emptyOverlay
        anchors.centerIn: parent
        visible: !root.loading && listView.count === 0 && (root.emptyTitle !== "" || root.emptyIcon !== "")
        width: Math.min(parent.width - 20, 260)
        height: 80

        Column {
            anchors.centerIn: parent
            width: parent.width
            spacing: 4

            WidgetIconGlyph {
                visible: root.emptyIcon !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: root.emptyIcon
                size: 26
                color: root.emptyIconColor
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                visible: root.emptyTitle !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                role: "title"
                text: root.emptyTitle
                colorOverride: StyleTokens.textPrimary
                widgetContext: root.widgetContext
            }

            WidgetTextView {
                visible: root.emptySubtitle !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                role: "caption"
                text: root.emptySubtitle
                colorOverride: StyleTokens.textSecondary
                overflowMode: "wrap"
                maximumLineCount: 2
                widgetContext: root.widgetContext
            }
        }
    }
}
