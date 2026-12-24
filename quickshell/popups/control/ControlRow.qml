import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property bool available: root.row === null || root.row.available !== false
    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: hoverArea.containsMouse && root.available
    readonly property bool active: root.row?.active === true
    readonly property string trailing: root.row?.trailing ?? ""
    readonly property string valueText: String(root.row?.value ?? "")
    readonly property bool checked: root.row?.checked === true
    readonly property bool switchOn: root.row?.switchOn === true
    readonly property color textColor: root.selected ? Services.Theme.accentFg : root.available ? Services.Theme.fg : Services.Theme.dim
    readonly property color mutedColor: root.selected ? Services.Theme.accentFg : Services.Theme.dim
    readonly property color glyphColor: root.selected ? Services.Theme.accentFg : !root.available ? Services.Theme.dim : root.active ? Services.Theme.accent : root.hovered ? Services.Theme.fg : Services.Theme.dim
    readonly property color valueColor: root.selected ? Services.Theme.accentFg : root.active ? Services.Theme.accent : Services.Theme.dim

    width: parent ? parent.width : 0
    height: Services.Theme.rowHeight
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
    Text {
        id: glyph
        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        width: 20
        horizontalAlignment: Text.AlignHCenter
        text: root.row?.glyph ?? ""
        color: root.glyphColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px14
    }
    Text {
        id: label
        anchors {
            left: glyph.right
            leftMargin: 6
            right: value.visible ? value.left : trailingBox.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        text: root.row?.label ?? ""
        color: root.textColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
        elide: Text.ElideRight
    }
    Text {
        id: value
        visible: root.valueText !== ""
        anchors {
            right: trailingBox.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        width: Math.min(implicitWidth, 140)
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        color: root.valueColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
        elide: Text.ElideRight
    }
    Item {
        id: trailingBox
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        height: parent.height
        width: root.trailing === "switch" ? 34 : root.trailing === "choice" ? 24 : root.trailing === "check" ? 12 : root.trailing === "chevron" ? 10 : 0
        Text {
            visible: root.trailing === "chevron"
            anchors.centerIn: parent
            text: "›"
            color: root.mutedColor
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px14
        }
        Text {
            visible: root.trailing === "check" && root.checked
            anchors.centerIn: parent
            text: "✓"
            color: root.selected ? Services.Theme.accentFg : Services.Theme.accent
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
        }
        Row {
            visible: root.trailing === "choice"
            anchors.centerIn: parent
            spacing: 2
            Text {
                text: "‹"
                color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px12
            }
            Text {
                text: "›"
                color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px12
            }
        }
        Rectangle {
            visible: root.trailing === "switch"
            anchors.centerIn: parent
            width: 34
            height: 18
            color: root.switchOn ? (root.selected ? Services.Theme.accentFg : Services.Theme.accent) : Services.Theme.transparent
            border.width: 1
            border.color: root.switchOn ? (root.selected ? Services.Theme.accentFg : Services.Theme.accent) : (root.selected ? Services.Theme.accentFg : Services.Theme.dim)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: root.switchOn ? 18 : 3
                width: 12
                height: 12
                color: root.switchOn ? (root.selected ? Services.Theme.accent : Services.Theme.accentFg) : (root.selected ? Services.Theme.accentFg : Services.Theme.dim)
            }
        }
    }
}
