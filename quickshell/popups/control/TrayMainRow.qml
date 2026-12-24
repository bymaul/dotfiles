import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: rowArea.containsMouse
    readonly property var allItems: root.popup.trayItems ?? []
    readonly property int maxIcons: 4
    readonly property var visibleItems: root.allItems.slice(0, root.maxIcons)
    readonly property int overflowCount: Math.max(0, root.allItems.length - root.visibleItems.length)
    readonly property color textColor: root.selected ? Services.Theme.accentFg : Services.Theme.fg
    readonly property color mutedColor: root.selected ? Services.Theme.accentFg : Services.Theme.dim
    readonly property color accentColor: root.selected ? Services.Theme.accentFg : Services.Theme.accent

    width: parent ? parent.width : 0
    height: Services.Theme.rowHeight
    color: root.selected ? Services.Theme.accent : root.hovered ? Services.Theme.hoverBg : Services.Theme.transparent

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
        id: rowArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.row)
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
        color: root.selected ? Services.Theme.accentFg : root.hovered ? Services.Theme.fg : Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px14
    }
    Text {
        id: label
        anchors {
            left: glyph.right
            leftMargin: 6
            right: trailingRow.left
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
        id: chevron
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        width: 10
        horizontalAlignment: Text.AlignHCenter
        text: "›"
        color: root.mutedColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px14
    }
    Row {
        id: trailingRow
        anchors {
            right: chevron.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        spacing: 2
        Repeater {
            model: root.visibleItems
            delegate: Item {
                id: iconSlot
                required property var modelData
                readonly property bool hasIcon: (String(iconSlot.modelData?.icon ?? "")) !== ""
                readonly property string appLabel: root.popup.trayLabel(iconSlot.modelData)
                width: 20
                height: 24
                Image {
                    visible: iconSlot.hasIcon
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    source: String(iconSlot.modelData?.icon ?? "")
                    sourceSize.width: 16
                    sourceSize.height: 16
                    fillMode: Image.PreserveAspectFit
                    cache: true
                    asynchronous: true
                }
                Text {
                    visible: !iconSlot.hasIcon
                    anchors.centerIn: parent
                    text: (iconSlot.appLabel !== "" ? iconSlot.appLabel : "?").slice(0, 1).toUpperCase()
                    color: root.selected ? Services.Theme.accentFg : root.hovered ? Services.Theme.fg : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px10
                }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.overflowCount > 0
            text: "+" + root.overflowCount
            color: root.accentColor
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
    }
}
