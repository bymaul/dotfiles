import QtQuick
import "../../services" as Services

Item {
    id: root
    required property var popup
    required property int col
    property bool rowSelected: false
    property bool canUse: true
    property string glyph: ""
    property bool primary: false
    property bool chip: false
    property bool accented: false

    readonly property bool highlighted: root.rowSelected && root.popup.mprisCol === root.col
    readonly property bool hovered: root.canUse && btnArea.containsMouse
    readonly property color idleColor: root.rowSelected ? Services.Theme.accentFg : root.accented ? Services.Theme.accent : root.primary ? Services.Theme.fg : Services.Theme.dim
    readonly property color glyphColor: root.highlighted ? Services.Theme.accent : root.hovered ? (root.rowSelected ? Services.Theme.accentFg : Services.Theme.fg) : root.idleColor

    width: root.chip ? Math.max(28, Math.ceil(btnText.implicitWidth) + 12) : root.primary ? 28 : 24
    height: 28

    Rectangle {
        x: 0
        y: root.chip ? (parent.height - height) / 2 : 0
        width: parent.width
        height: root.chip ? 20 : parent.height
        color: {
            if (root.highlighted)
                return Services.Theme.accentFg;
            if (root.hovered)
                return root.rowSelected ? Services.Theme.bg : Services.Theme.border;
            return Services.Theme.transparent;
        }
        opacity: root.hovered && !root.highlighted && root.rowSelected ? 0.22 : 1
    }
    Rectangle {
        visible: root.chip
        x: 0
        y: (parent.height - height) / 2
        width: parent.width
        height: 20
        color: Services.Theme.transparent
        border.width: 1
        border.color: root.highlighted ? Services.Theme.accentFg : root.rowSelected ? Services.Theme.accentFg : root.hovered ? Services.Theme.fg : Services.Theme.border
    }
    Text {
        id: btnText
        anchors.centerIn: parent
        text: root.glyph
        color: root.glyphColor
        opacity: root.canUse ? 1 : 0.4
        font.family: Services.Theme.font
        font.pixelSize: root.chip ? Services.Theme.px10 : Services.Theme.px14
        textFormat: Text.PlainText
    }
    MouseArea {
        id: btnArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.canUse ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.canUse)
                root.popup.activateMpris(root.col);
        }
    }
}
