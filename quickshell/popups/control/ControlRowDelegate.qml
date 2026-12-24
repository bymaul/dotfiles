import QtQuick
import "../../services" as Services

Item {
    id: root
    required property var popup
    property var row: null
    readonly property string style: root.row?.style ?? ""
    readonly property string kind: root.row?.kind ?? ""
    readonly property bool isSelected: root.row !== null && root.kind !== "header" && root.kind !== "empty" && root.popup.selectedKey === root.row.key

    function rowHeight(): real {
        if (root.kind === "header")
            return 26;
        if (root.kind === "empty")
            return 40;
        switch (root.style) {
        case "media": return 54;
        case "wallpaper": return 56;
        case "display-map": return root.popup.displayArrange ? 120 : 102;
        case "tray-separator": return 8;
        default: return Services.Theme.rowHeight;
        }
    }
    function rowComponent(): var {
        if (root.kind === "header")
            return headerComp;
        if (root.kind === "empty")
            return emptyComp;
        switch (root.style) {
        case "level": return levelComp;
        case "media": return mediaComp;
        case "wallpaper": return wallpaperComp;
        case "display-map": return displayMapComp;
        case "tray-main": return trayMainComp;
        case "tray-item": return trayItemComp;
        case "tray-separator": return traySeparatorComp;
        default: return genericComp;
        }
    }

    width: parent ? parent.width : 0
    implicitHeight: root.rowHeight()
    height: implicitHeight

    Loader {
        anchors.fill: parent
        sourceComponent: root.rowComponent()
    }
    Component {
        id: headerComp
        Item {
            Text {
                anchors {
                    left: parent.left
                    leftMargin: 10
                    right: parent.right
                    rightMargin: 10
                    bottom: parent.bottom
                    bottomMargin: 4
                }
                text: root.row?.label ?? ""
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px11
                elide: Text.ElideRight
            }
        }
    }
    Component {
        id: emptyComp
        ControlEmptyRow {
            text: root.row?.label ?? ""
        }
    }
    Component {
        id: genericComp
        ControlRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: levelComp
        LevelRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: mediaComp
        MediaRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: wallpaperComp
        WallpaperRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: displayMapComp
        DisplayMapRow {
            popup: root.popup
        }
    }
    Component {
        id: trayMainComp
        TrayMainRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: trayItemComp
        TrayEntryRow {
            popup: root.popup
            row: root.row
        }
    }
    Component {
        id: traySeparatorComp
        Item {
            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 10
                }
                height: 1
                color: Services.Theme.border
            }
        }
    }
}
