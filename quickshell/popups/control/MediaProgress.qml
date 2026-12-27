import QtQuick
import "../../services" as Services

Item {
    id: root
    property bool selected: false
    property real fraction: 0
    property string elapsedText: ""
    property string totalText: ""

    readonly property color trackColor: root.selected ? Services.Theme.bg : Services.Theme.border
    readonly property color fillColor: root.selected ? Services.Theme.accentFg : Services.Theme.accent
    readonly property color timeColor: root.selected ? Services.Theme.accentFg : Services.Theme.dim

    width: parent ? parent.width : 0
    height: 12

    TextMetrics {
        id: totalMetrics
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px10
        text: root.totalText
    }
    readonly property real timeWidth: Math.ceil(totalMetrics.advanceWidth) + 2

    Text {
        id: elapsed
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
        }
        width: root.timeWidth
        text: root.elapsedText
        color: root.timeColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px10
        horizontalAlignment: Text.AlignLeft
        textFormat: Text.PlainText
    }
    Text {
        id: total
        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        width: root.timeWidth
        text: root.totalText
        color: root.timeColor
        opacity: root.selected ? (Services.Theme.isLight ? 1 : 0.78) : 1
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px10
        horizontalAlignment: Text.AlignRight
        textFormat: Text.PlainText
    }
    Item {
        x: root.timeWidth + 5
        width: Math.max(0, root.width - 2 * root.timeWidth - 10)
        anchors.verticalCenter: parent.verticalCenter
        height: 3
        Rectangle {
            anchors.fill: parent
            color: root.trackColor
            opacity: root.selected ? 0.3 : 1
        }
        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            width: Math.round(parent.width * Services.Theme.clamp01(root.fraction))
            color: root.fillColor
            Behavior on width {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
