import QtQuick
import Quickshell
import "../../components"
import "../../services" as Services

Rectangle {
    id: root
    property bool selected: false
    property string iconName: ""
    property string glyph: ""
    property string title: ""
    property string subtitle: ""
    property bool muted: false
    property real sliderValue: 0
    property real sliderMaximum: 1
    property real sliderStep: 0
    property string valueLabel: ""
    signal sliderMoved(real newValue)
    signal muteClicked()
    signal rowClicked()

    readonly property bool isHovered: rowHover.containsMouse
    readonly property string iconSource: root.iconName !== "" ? Quickshell.iconPath(root.iconName, true) : ""
    width: parent.width
    height: Services.Theme.listRowHeight
    color: root.selected ? Services.Theme.activeBg : root.isHovered ? Services.Theme.hoverBg : Services.Theme.surface
    border.width: root.selected ? 1 : 0
    border.color: root.isHovered ? Services.Theme.fg : Services.Theme.accent
    MouseArea {
        id: rowHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.rowClicked()
    }
    Row {
        anchors {
            fill: parent
            leftMargin: 8
            rightMargin: 8
        }
        spacing: Services.Theme.popupSpacing
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            Image {
                anchors.fill: parent
                visible: root.iconSource !== ""
                source: root.iconSource
                sourceSize.width: 22
                sourceSize.height: 22
                fillMode: Image.PreserveAspectFit
            }
            Text {
                anchors.centerIn: parent
                visible: root.iconSource === ""
                text: root.glyph
                color: Services.Theme.fg
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px13
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 22 - 78 - 32 - 16 - Services.Theme.popupSpacing * 4
            spacing: 1
            Text {
                width: parent.width
                text: root.title
                color: Services.Theme.fg
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px12
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: root.subtitle !== ""
                text: root.subtitle
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px10
                elide: Text.ElideRight
            }
        }
        SliderBar {
            anchors.verticalCenter: parent.verticalCenter
            width: 78
            maximum: root.sliderMaximum
            wheelStep: root.sliderStep
            value: root.sliderValue
            onSliderMoved: value => root.sliderMoved(value)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            horizontalAlignment: Text.AlignRight
            text: root.valueLabel
            color: Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            horizontalAlignment: Text.AlignHCenter
            text: root.muted ? "󰝟" : "󰕾"
            color: root.selected || muteArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
            MouseArea {
                id: muteArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.muteClicked()
            }
        }
    }
}
