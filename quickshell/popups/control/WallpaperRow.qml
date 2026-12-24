import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property bool available: root.row === null || root.row.available !== false
    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: hoverArea.containsMouse && root.available
    readonly property bool checked: root.row?.checked === true
    readonly property string valueText: String(root.row?.value ?? "")
    readonly property string imagePath: String(root.row?.path ?? "")
    readonly property color textColor: root.selected ? Services.Theme.accentFg : root.available ? Services.Theme.fg : Services.Theme.dim

    width: parent ? parent.width : 0
    height: 56
    color: root.selected ? Services.Theme.accent : root.hovered ? Services.Theme.hoverBg : Services.Theme.transparent
    opacity: root.available ? 1 : 0.55

    onSelectedChanged: root.reveal()
    Component.onCompleted: if (root.selected) root.reveal()

    function reveal(): void {
        if (!root.selected || !root.popup)
            return;
        Qt.callLater(function() {
            root.popup.revealControlItem(root);
        });
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.row && root.available)
                root.popup.activateControlKey(root.row.key);
        }
    }
    Rectangle {
        id: thumb
        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        width: 68
        height: 38
        color: Services.Theme.surface
        border.width: 1
        border.color: root.selected ? Services.Theme.accentFg : Services.Theme.border
        clip: true
        Image {
            id: art
            anchors {
                fill: parent
                margins: 1
            }
            visible: status === Image.Ready
            source: root.imagePath !== "" ? "file://" + root.imagePath : ""
            asynchronous: true
            cache: true
            smooth: true
            sourceSize.width: 136
            sourceSize.height: 76
            fillMode: Image.PreserveAspectCrop
        }
        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: "󰸉"
            color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px14
        }
    }
    Text {
        id: label
        anchors {
            left: thumb.right
            leftMargin: 10
            right: trailing.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        text: root.row?.label ?? ""
        color: root.textColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
    Row {
        id: trailing
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.valueText !== ""
            text: root.valueText
            color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.checked
            text: "✓"
            color: root.selected ? Services.Theme.accentFg : Services.Theme.accent
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
        }
    }
}
