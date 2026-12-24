import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    property string source: ""
    property bool selected: false
    property int size: 36

    width: root.size
    height: root.size
    color: root.selected ? Services.Theme.accentFg : Services.Theme.surface
    border.width: 1
    border.color: root.selected ? Services.Theme.accentFg : Services.Theme.border

    Text {
        anchors.centerIn: parent
        visible: art.status !== Image.Ready
        text: "󰝚"
        color: root.selected ? Services.Theme.accent : Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px14
    }
    Image {
        id: art
        anchors {
            fill: parent
            margins: 1
        }
        visible: status === Image.Ready
        source: root.source
        asynchronous: true
        cache: false
        smooth: true
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectCrop
        clip: true
    }
}
