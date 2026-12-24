import QtQuick
import "../../components"
import "../../services" as Services

Item {
    id: root
    required property var popup
    readonly property alias contentHeight: notifList.contentHeight
    readonly property alias contentY: notifList.contentY
    width: parent.width
    height: root.popup.listHeight
    visible: root.popup.showNotifs

    function scrollToTop(): void {
        notifList.positionViewAtIndex(0, ListView.Beginning);
    }
    function itemAtIndex(i: int): var {
        return notifList.itemAtIndex(i);
    }
    function positionViewAtIndex(i: int, mode: int): void {
        notifList.positionViewAtIndex(i, mode);
    }

    ListView {
        id: notifList
        anchors.fill: parent
        clip: true
        cacheBuffer: 400
        model: root.popup.notifRows
        spacing: Services.Theme.popupSpacing
        delegate: Loader {
            id: notifRow
            required property var modelData
            required property int index
            width: notifList.width
            sourceComponent: notifRow.modelData.kind === "nheader" ? notifHeaderComp : notifCardComp
            Binding {
                target: notifRow.item
                property: "modelData"
                value: notifRow.modelData
                when: notifRow.item !== null
            }
            Binding {
                target: notifRow.item
                property: "rowIndex"
                value: notifRow.index
                when: notifRow.item !== null
            }
        }
        Component {
            id: notifHeaderComp
            Item {
                id: notifHeader
                property var modelData: null
                property int rowIndex: -1
                readonly property var group: notifHeader.modelData?.group ?? null
                readonly property int count: notifHeader.group?.items.length ?? 0
                readonly property bool collapsible: count > 1
                readonly property bool expanded: collapsible && root.popup.isGroupExpanded(notifHeader.group?.key ?? "")
                readonly property bool selected: root.popup.selectedIndex === root.popup.sectionStart("notif") + notifHeader.rowIndex
                readonly property bool hovered: headerArea.containsMouse || headerCloseArea.containsMouse
                width: notifList.width
                implicitHeight: 28
                Rectangle {
                    anchors.fill: parent
                    color: notifHeader.selected ? Services.Theme.activeBg : notifHeader.hovered ? Services.Theme.hoverBg : "transparent"
                }
                MouseArea {
                    id: headerArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: notifHeader.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (notifHeader.group && notifHeader.collapsible)
                            root.popup.toggleGroup(notifHeader.group.key);
                    }
                }
                Item {
                    id: headerIconSlot
                    anchors {
                        left: parent.left
                        leftMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    width: 16
                    height: 16
                    NotificationIcon {
                        id: headerIcon
                        iconSize: 16
                        rawIcon: notifHeader.group?.icon ?? ""
                        tint: "transparent"
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !headerIcon.showIcon
                        text: (notifHeader.group?.label ?? "?").slice(0, 1).toUpperCase()
                        color: notifHeader.selected ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                        font.bold: true
                    }
                }
                Item {
                    id: headerCloseSlot
                    anchors {
                        right: parent.right
                        rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    width: 20
                    height: 20
                    Text {
                        id: headerClose
                        anchors.fill: parent
                        visible: notifHeader.hovered || notifHeader.selected
                        horizontalAlignment: Text.AlignRight
                        verticalAlignment: Text.AlignVCenter
                        text: "󰅖"
                        color: headerCloseArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                        MouseArea {
                            id: headerCloseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                mouse.accepted = true;
                                if (notifHeader.group)
                                    Services.Notifs.closeGroup(notifHeader.group.key);
                                root.popup.clampSelection();
                            }
                        }
                    }
                }
                Text {
                    id: headerChevron
                    anchors {
                        right: headerCloseSlot.left
                        rightMargin: 4
                        verticalCenter: parent.verticalCenter
                    }
                    width: 12
                    horizontalAlignment: Text.AlignHCenter
                    visible: notifHeader.collapsible
                    text: notifHeader.expanded ? "󰅀" : "󰅂"
                    color: notifHeader.selected ? Services.Theme.accent : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px10
                }
                Text {
                    id: headerCount
                    anchors {
                        right: headerChevron.left
                        rightMargin: 6
                        verticalCenter: parent.verticalCenter
                    }
                    visible: notifHeader.collapsible
                    text: String(notifHeader.count)
                    color: notifHeader.selected ? Services.Theme.accent : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px10
                }
                Text {
                    anchors {
                        left: headerIconSlot.right
                        leftMargin: 8
                        right: headerChevron.left
                        rightMargin: 6
                        verticalCenter: parent.verticalCenter
                    }
                    text: notifHeader.group?.label ?? ""
                    color: notifHeader.selected ? Services.Theme.fg : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px12
                    font.bold: true
                    elide: Text.ElideRight
                }
            }
        }
        Component {
            id: notifCardComp
            Rectangle {
                id: notifCard
                property var modelData: null
                property int rowIndex: -1
                readonly property var entry: notifCard.modelData?.entry ?? null
                readonly property var notif: notifCard.entry?.n ?? null
                readonly property bool critical: Services.Notifs.isCritical(notifCard.notif)
                readonly property bool selected: root.popup.selectedIndex === root.popup.sectionStart("notif") + notifCard.rowIndex
                readonly property bool isHovered: cardArea.containsMouse || cardCloseArea.containsMouse
                width: notifList.width
                implicitHeight: content.height + 20
                color: selected ? Services.Theme.activeBg : notifCard.isHovered ? Services.Theme.hoverBg : Services.Theme.surface
                border.width: selected ? 1 : 0
                border.color: notifCard.critical ? Services.Theme.danger : Services.Theme.accent

                MouseArea {
                    id: cardArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        root.popup.actionIndex = -1;
                        Services.Notifs.openCenterEntry(notifCard.entry);
                        root.popup.bar.popupManager.closePopups();
                    }
                }
                Column {
                    id: content
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 10
                    }
                    spacing: 6
                    Row {
                        width: parent.width
                        spacing: 8
                        Item {
                            id: cardIconSlot
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24
                            NotificationIcon {
                                id: cardIcon
                                rawIcon: Services.Notifs.iconOf(notifCard.notif)
                                tint: notifCard.critical ? Services.Theme.danger : "transparent"
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: !cardIcon.showIcon
                                text: (Services.Notifs.groupLabel(notifCard.notif) || "?").slice(0, 1).toUpperCase()
                                color: notifCard.critical ? Services.Theme.danger : Services.Theme.dim
                                font.family: Services.Theme.font
                                font.pixelSize: Services.Theme.px11
                                font.weight: Font.Medium
                            }
                        }
                        Column {
                            width: parent.width - cardIconSlot.width - parent.spacing
                            spacing: 2
                            Row {
                                width: parent.width
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - timeText.width - closeSlot.width - parent.spacing * 2
                                    text: notifCard.notif?.summary || notifCard.entry?.app || ""
                                    color: notifCard.critical ? Services.Theme.danger : Services.Theme.fg
                                    font.family: Services.Theme.font
                                    font.pixelSize: Services.Theme.px12
                                    elide: Text.ElideRight
                                }
                                Text {
                                    id: timeText
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    horizontalAlignment: Text.AlignRight
                                    text: {
                                        Services.Notifs.timeTick;
                                        return Services.Notifs.timeAgo(notifCard.entry?.addedAt ?? 0);
                                    }
                                    color: Services.Theme.dim
                                    font.family: Services.Theme.font
                                    font.pixelSize: Services.Theme.px10
                                }
                                Item {
                                    id: closeSlot
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    height: 20
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        color: cardCloseArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                                        font.family: Services.Theme.font
                                        font.pixelSize: Services.Theme.px10
                                    }
                                    MouseArea {
                                        id: cardCloseArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            mouse.accepted = true;
                                            root.popup.actionIndex = -1;
                                            Services.Notifs.closeEntry(notifCard.entry);
                                            root.popup.clampSelection();
                                        }
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: Services.Notifs.richBody(notifCard.notif?.body ?? "")
                                color: Services.Theme.dim
                                font.family: Services.Theme.font
                                font.pixelSize: Services.Theme.px12
                                textFormat: Text.StyledText
                                wrapMode: Text.WordWrap
                                maximumLineCount: Services.Theme.centerBodyMaxLines
                                elide: Text.ElideRight
                            }
                            ActionPills {
                                width: parent.width
                                actions: Services.Notifs.secondaryActionsOf(notifCard.notif?.actions ?? [])
                                focusedIndex: notifCard.selected ? root.popup.actionIndex : -1
                                onPicked: action => {
                                    root.popup.actionIndex = -1;
                                    root.popup.activateEntryAction(notifCard.entry, action);
                                    root.popup.bar.popupManager.closePopups();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
