import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property bool available: root.row !== null && root.row.available !== false
    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: rowArea.containsMouse && root.available
    readonly property bool isMenu: root.row !== null && root.row.entry != null
    readonly property string iconSource: String(root.row?.item?.icon ?? root.row?.entry?.icon ?? "")
    readonly property bool hasIcon: root.iconSource !== ""
    readonly property string indicatorGlyph: String(root.row?.indicator ?? "")
    readonly property bool hasIndicator: root.indicatorGlyph !== ""
    readonly property bool showIconSlot: root.hasIcon || !root.isMenu || root.popup.trayMenuHasIcons
    readonly property string labelText: String(root.row?.label ?? "")
    readonly property string fallbackGlyph: String(root.row?.glyph ?? "")
    readonly property bool showChevron: root.row?.showChevron === true

    width: parent ? parent.width : 0
    height: Services.Theme.rowHeight
    color: root.selected ? Services.Theme.accent : root.hovered ? Services.Theme.hoverBg : Services.Theme.transparent
    opacity: root.available ? 1 : 0.5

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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            if (!root.popup || !root.popup.visible)
                return;
            if (mouse.button === Qt.RightButton) {
                if (!root.popup.trayBack())
                    root.popup.exitPage("tray");
                return;
            }
            if (root.available && root.row)
                root.popup.activateControlKey(root.row.key);
        }
    }
    Row {
        id: leading
        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        spacing: 6
        Item {
            id: indicatorSlot
            visible: root.hasIndicator || (root.isMenu && root.popup.trayMenuHasIndicators)
            width: 12
            height: 22
            Text {
                anchors.centerIn: parent
                text: root.indicatorGlyph
                color: root.selected ? Services.Theme.accentFg : Services.Theme.accent
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px11
            }
        }
        Item {
            id: iconSlot
            visible: root.showIconSlot
            width: 16
            height: 22
            Image {
                visible: root.hasIcon
                anchors.centerIn: parent
                width: 16
                height: 16
                source: root.iconSource
                sourceSize.width: 16
                sourceSize.height: 16
                fillMode: Image.PreserveAspectFit
                cache: true
                asynchronous: true
            }
            Text {
                visible: !root.hasIcon && !root.isMenu
                anchors.centerIn: parent
                text: root.fallbackGlyph
                color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px10
                font.weight: Font.Medium
            }
        }
    }
    Text {
        id: chevron
        visible: root.showChevron
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        width: 10
        horizontalAlignment: Text.AlignHCenter
        text: "›"
        color: root.selected ? Services.Theme.accentFg : Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px14
    }
    Text {
        anchors {
            left: leading.right
            leftMargin: leading.width > 0 ? 8 : 0
            right: chevron.visible ? chevron.left : parent.right
            rightMargin: chevron.visible ? 6 : 10
            verticalCenter: parent.verticalCenter
        }
        text: root.labelText
        color: root.selected ? Services.Theme.accentFg : root.available ? Services.Theme.fg : Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
}
