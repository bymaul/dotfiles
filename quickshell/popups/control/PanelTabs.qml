import QtQuick
import "../../services" as Services

Item {
    id: root
    property var labels: []
    property var counts: []
    property int currentIndex: 0
    readonly property real tabSpacing: 2
    signal picked(int index)

    width: parent ? parent.width : 0
    height: 30

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: 1
        color: Services.Theme.border
    }
    Row {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        spacing: root.tabSpacing
        Repeater {
            model: root.labels
            delegate: Item {
                id: tab
                required property var modelData
                required property int index
                readonly property bool current: tab.index === root.currentIndex
                readonly property bool hovered: tabArea.containsMouse
                readonly property string countText: (root.counts && tab.index < root.counts.length) ? String(root.counts[tab.index] ?? "") : ""
                readonly property int tabCount: root.labels.length
                width: tab.tabCount > 0 ? (root.width - (tab.tabCount - 1) * root.tabSpacing) / tab.tabCount : 0
                height: root.height
                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 2
                    color: tab.current ? Services.Theme.accent : Services.Theme.transparent
                }
                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(tab.index)
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData
                        color: tab.current ? Services.Theme.accent : tab.hovered ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                        textFormat: Text.PlainText
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.countText !== ""
                        text: tab.countText
                        color: Services.Theme.accent
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
