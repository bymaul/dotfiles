import QtQuick
import "../services" as Services

Item {
    id: root
    required property var popup
    readonly property bool canGoBack: !!root.popup?.returnTo
    width: 24
    height: 24
    Text {
        anchors.centerIn: parent
        text: root.canGoBack ? "󰁍" : "󰅖"
        color: dismissArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px13
    }
    MouseArea {
        id: dismissArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.popup.cancelOrClose()
    }
}
