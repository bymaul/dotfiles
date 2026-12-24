import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property bool available: root.row === null || root.row.available !== false
    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: hoverArea.containsMouse && root.available
    readonly property real fraction: Services.Theme.clamp01(Number(root.row?.fraction ?? 0))
    readonly property real minimum: Number(root.row?.minValue ?? 0)
    readonly property real maximum: Number(root.row?.maxValue ?? 1)
    readonly property real stepValue: Number(root.row?.stepValue ?? 0)
    readonly property string valueText: String(root.row?.value ?? "")
    readonly property color textColor: root.selected ? Services.Theme.accentFg : root.available ? Services.Theme.fg : Services.Theme.dim
    readonly property color mutedColor: root.selected ? Services.Theme.accentFg : Services.Theme.dim
    readonly property color trackColor: root.selected ? Services.Theme.bg : Services.Theme.border
    readonly property color fillColor: root.selected ? Services.Theme.accentFg : Services.Theme.accent
    readonly property color knobColor: root.selected ? Services.Theme.accentFg : Services.Theme.fg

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
    function valueFromX(x: real): real {
        return root.minimum + Services.Theme.clamp01(x / Math.max(1, bar.width)) * (root.maximum - root.minimum);
    }
    function setFromMouse(mouse: var): void {
        if (!root.available || !root.row)
            return;
        root.popup.setLevelValueByKey(root.row.key, root.valueFromX(mouse.x));
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (root.row && root.available)
                root.popup.selectControlKey(root.row.key);
        }
    }
    Item {
        id: glyphSlot
        anchors {
            left: parent.left
            leftMargin: 4
            verticalCenter: parent.verticalCenter
        }
        width: 30
        height: Services.Theme.rowHeight
        Text {
            anchors.centerIn: parent
            text: root.row?.glyph ?? ""
            color: root.selected ? Services.Theme.accentFg : root.hovered ? Services.Theme.fg : Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px14
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.row) {
                    root.popup.selectControlKey(root.row.key);
                    root.popup.toggleLevelMuteByKey(root.row.key);
                }
            }
        }
    }
    Text {
        id: label
        anchors {
            left: parent.left
            leftMargin: 36
            verticalCenter: parent.verticalCenter
        }
        width: 116
        text: root.row?.label ?? ""
        color: root.textColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
        elide: Text.ElideRight
    }
    Item {
        id: bar
        anchors {
            left: label.right
            leftMargin: 4
            right: value.left
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        height: 24
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 3
            color: root.trackColor
            opacity: root.selected ? 0.3 : 1
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(parent.width * root.fraction)
            height: 3
            color: root.fillColor
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width * root.fraction - 2
            width: 4
            height: 14
            color: root.knobColor
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (root.row)
                    root.popup.selectControlKey(root.row.key);
                root.setFromMouse(mouse);
            }
            onPositionChanged: mouse => {
                if (pressed)
                    root.setFromMouse(mouse);
            }
            onWheel: event => {
                if (!root.available || !root.row)
                    return;
                const step = root.stepValue > 0 ? root.stepValue : 0.05 * (root.maximum - root.minimum);
                const dir = event.angleDelta.y > 0 ? 1 : -1;
                const current = Number(root.row.rawValue ?? root.minimum);
                root.popup.selectControlKey(root.row.key);
                root.popup.setLevelValueByKey(root.row.key, Services.Theme.clamp(current + dir * step, root.minimum, root.maximum));
                event.accepted = true;
            }
        }
    }
    Text {
        id: value
        anchors {
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        width: 42
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        color: root.mutedColor
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px12
    }
}
