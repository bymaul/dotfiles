import QtQuick
import "../../services" as Services

Item {
    id: root
    property string text: ""
    width: parent ? parent.width : 0
    height: 40
    Text {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 20)
        horizontalAlignment: Text.AlignHCenter
        text: root.text
        color: Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px11
        wrapMode: Text.WordWrap
    }
}
