import QtQuick
import "../services" as Services

Rectangle {
    id: root
    default property alias content: column.data
    property int spacing: 3
    color: Services.Theme.surface
    border.width: 1
    border.color: Services.Theme.border
    implicitWidth: column.implicitWidth + 20
    implicitHeight: column.implicitHeight + 16
    Column {
        id: column
        anchors.centerIn: parent
        spacing: root.spacing
    }
}
