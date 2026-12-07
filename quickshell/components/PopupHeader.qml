import QtQuick
import "../services" as Services

Item {
    id: root
    property var popup: null
    property string title: ""
    property string status: ""
    property color statusColor: Services.Theme.dim
    property int buttonMargin: 0
    width: parent ? parent.width : implicitWidth
    height: 24
    Column {
        anchors {
            left: parent.left
            leftMargin: 10
            right: parent.right
            rightMargin: 32 + root.buttonMargin
            verticalCenter: parent.verticalCenter
        }
        spacing: 1
        Text {
            id: titleText
            width: parent.width
            text: root.title
            visible: text !== ""
            color: Services.Theme.fg
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
            elide: Text.ElideRight
        }
        Text {
            id: statusText
            width: parent.width
            text: root.status
            visible: text !== ""
            color: root.statusColor
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px11
            elide: Text.ElideRight
        }
    }
    PopupDismissButton {
        anchors {
            right: parent.right
            rightMargin: root.buttonMargin
            verticalCenter: parent.verticalCenter
        }
        visible: root.popup !== null
        popup: root.popup
    }
}
