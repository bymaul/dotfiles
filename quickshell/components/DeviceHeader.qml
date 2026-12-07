import QtQuick
import "../services" as Services
Column {
    id: root
    property string title: ""
    property string statusText: ""
    property color statusColor: Services.Theme.dim
    property string enableLabel: ""
    property string scanLabel: ""
    property var popup: null
    signal enableClicked()
    signal scanClicked()
    width: parent.width
    spacing: Services.Theme.popupSpacing
    PopupHeader {
        height: Services.Theme.rowHeight
        title: root.title
        status: root.statusText
        statusColor: root.statusColor
        buttonMargin: 8
        popup: root.popup
    }
    Row {
        width: parent.width
        height: Services.Theme.rowHeight
        spacing: Services.Theme.popupSpacing
        PopupButton {
            label: root.enableLabel
            onClicked: root.enableClicked()
        }
        PopupButton {
            label: root.scanLabel
            onClicked: root.scanClicked()
        }
    }
}
