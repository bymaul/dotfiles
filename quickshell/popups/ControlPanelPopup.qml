import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Networking
import "../components"
import "../services" as Services
import "control"
BasePopup {
    id: root
    required property var clock
    implicitWidth: Services.Theme.popupWidth
    readonly property bool hasNotifications: Services.Notifs.groups.length > 0
    readonly property int calendarFixedHeight: calendarCard.fixedHeight
    readonly property int maxStackedHeight: Math.max(0, root.anchorScreenHeight - Services.Theme.popupTopGap - Services.Theme.popupMargin - (root.anchorFullscreen ? 0 : Services.Theme.barHeight))
    readonly property int panelMaxHeight: Math.max(0, root.maxStackedHeight - Services.Theme.popupSpacing - root.calendarFixedHeight)
    readonly property int chromeHeight: fixedRows.implicitHeight + (root.hasNotifications ? 2 * Services.Theme.popupSpacing + Services.Theme.rowHeight : 0)
    readonly property int baseHeight: 2 * Services.Theme.popupPadding + root.chromeHeight
    readonly property int listCap: Math.max(64, root.panelMaxHeight - root.baseHeight)
    readonly property int listHeight: root.hasNotifications ? Math.min(root.listCap, notifList.contentHeight) : 0
    implicitHeight: root.baseHeight + root.listHeight + Services.Theme.popupSpacing + root.calendarFixedHeight
    PanelNavKeys {
        host: root
        panel: root
    }
    Shortcut { sequence: "t"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.resetToToday() }
    Shortcut { sequence: "Shift+H"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(-1) }
    Shortcut { sequence: "Shift+L"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(1) }
    Shortcut { sequence: "Shift+K"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(-12) }
    Shortcut { sequence: "Shift+J"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(12) }
    Shortcut { sequence: "Shift+Left"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(-1) }
    Shortcut { sequence: "Shift+Right"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(1) }
    Shortcut { sequence: "Shift+Up"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(-12) }
    Shortcut { sequence: "Shift+Down"; enabled: root.visible && root.selectedKind() === "calendar"; onActivated: calendarCard.stepMonth(12) }
    onVisibleChanged: {
        if (visible && !wasVisible) {
            selectedIndex = 0;
            actionIndex = -1;
            mprisCol = 1;
            root.clampSelection();
            root.captureAnchor();
            trayRow.reset();
            calendarCard.resetToToday();
        }
        Services.Notifs.setSuppressed(visible);
        Services.Notifs.centerVisible = visible;
        if (visible)
            notifPolish.restart();
    }
    readonly property var mprisPlayer: Services.Media.activePlayer
    readonly property int playerCount: Services.Media.usableCount
    property int selectedIndex: 0
    property int actionIndex: -1
    property double lastEscapeAt: 0
    property double lastCalendarExitAt: 0
    property string anchorKind: ""
    property int anchorId: -1
    property string anchorGroup: ""
    property int anchorTile: 0
    property int anchorTray: 0
    property int anchorMpris: -1
    onSelectedIndexChanged: root.captureAnchor()
    property int mprisCol: 1
    property var micSource: Services.Media.source
    readonly property var audioSink: Services.Media.sink
    property var expandedKeys: []
    function isGroupExpanded(key): bool {
        return root.expandedKeys.indexOf(key) >= 0;
    }
    function toggleGroup(key): void {
        root.expandedKeys = root.isGroupExpanded(key) ? root.expandedKeys.filter(k => k !== key) : [...root.expandedKeys, key];
    }
    readonly property var notifRows: {
        const rows = [];
        for (const g of Services.Notifs.groups) {
            rows.push({
                kind: "nheader",
                key: g.key,
                group: g
            });
            const expanded = root.isGroupExpanded(g.key);
            const items = expanded ? g.items : g.items.slice(0, 1);
            for (const e of items) {
                rows.push({
                    kind: "nitem",
                    key: g.key,
                    entry: e
                });
            }
            if (g.items.length > 1) {
                rows.push({
                    kind: "nexpand",
                    key: g.key,
                    group: g,
                    expanded: expanded
                });
            }
        }
        return rows;
    }
    readonly property var sections: {
        const s = [];
        if (Services.Media.brightnessAvailable)
            s.push({ kind: "brightness", count: 1 });
        s.push({ kind: "volume", count: 1 });
        s.push({ kind: "audio", count: 1 });
        if (root.mprisPlayer !== null)
            s.push({ kind: "mpris", count: 1 });
        s.push({ kind: "tile", count: 9 });
        if (trayRow.visible)
            s.push({ kind: "tray", count: 1 });
        if (root.hasNotifications) {
            s.push({ kind: "clear", count: 1 });
            s.push({ kind: "notif", count: root.notifRows.length });
        }
        s.push({ kind: "calendar", count: 1 });
        let start = 0;
        for (const e of s) {
            e.start = start;
            start += e.count;
        }
        return s;
    }
    onSectionsChanged: {
        if (root.visible)
            Qt.callLater(root.syncSectionSelection);
    }
    function sectionStart(kind: string): int {
        const s = root.sections.find(e => e.kind === kind);
        return s ? s.start : -1;
    }
    function volumeIdx(): int {
        return root.sectionStart("volume");
    }
    function mprisIdx(): int {
        return root.sectionStart("mpris");
    }
    function trayIdx(): int {
        return root.sectionStart("tray");
    }
    function mprisMaxCol(): int {
        return root.playerCount > 1 ? 3 : 2;
    }
    function firstTileIdx(): int {
        return root.sectionStart("tile");
    }
    function clearIdx(): int {
        return root.sectionStart("clear");
    }
    function firstNotifIdx(): int {
        return root.sectionStart("notif");
    }
    function firstCalIdx(): int {
        return root.sectionStart("calendar");
    }
    function selectedNotifRow(): var {
        const i = root.selectedIndex - root.firstNotifIdx();
        if (i < 0 || i >= root.notifRows.length)
            return null;
        return root.notifRows[i];
    }
    function selectedEntry(): var {
        const row = root.selectedNotifRow();
        return row && row.kind === "nitem" ? row.entry : null;
    }
    function calCard(): var {
        return calendarCard;
    }
    function exitCalendarFocus(): void {
        if (root.selectedKind() !== "calendar")
            return;
        actionIndex = -1;
        root.stepSelection(-1);
    }
    function handleEscape(): void {
        const now = Date.now();
        if (now - root.lastEscapeAt < 200)
            return;
        root.lastEscapeAt = now;
        if (trayRow.visible && trayRow.expanded) {
            trayRow.back();
            return;
        }
        if (root.selectedKind() === "calendar") {
            root.exitCalendarFocus();
            return;
        }
        root.close();
    }
    function cancelOrClose(): void {
        root.handleEscape();
    }
    function quitAction(): void {
        root.handleEscape();
    }
    function escArmed(): bool {
        return true;
    }
    function quitArmed(): bool {
        return true;
    }
    function itemCount(): int {
        const last = root.sections[root.sections.length - 1];
        return last.start + last.count;
    }
    function clampSelection(): void {
        selectedIndex = Services.Theme.clamp(selectedIndex, 0, root.itemCount() - 1);
        root.clampAction();
    }
    function selectedActions(): var {
        if (root.selectedKind() !== "notif")
            return [];
        const item = root.selectedEntry();
        return Services.Notifs.secondaryActionsOf(item?.n?.actions ?? []);
    }
    function actionCount(): int {
        return root.selectedActions().length;
    }
    function clampAction(): void {
        if (root.selectedKind() !== "notif" || root.actionCount() === 0)
            actionIndex = -1;
        else
            actionIndex = Services.Theme.clamp(actionIndex, -1, root.actionCount() - 1);
    }
    function selectIndex(i: int): void {
        if (selectedIndex === i && actionIndex === -1)
            return;
        selectedIndex = i;
        actionIndex = -1;
        root.clampSelection();
        root.revealSelection();
    }
    function selectTray(): void {
        if (trayRow.visible)
            root.selectIndex(trayIdx());
    }
    function focusLastTile(): void {
        selectedIndex = root.firstTileIdx() + 8;
        actionIndex = -1;
        root.clampSelection();
    }
    function captureAnchor(): void {
        const kind = root.selectedKind();
        root.anchorKind = kind;
        if (kind === "notif") {
            const row = root.selectedNotifRow();
            if (row && row.kind === "nitem") {
                root.anchorId = row.entry?.id ?? -1;
                root.anchorGroup = row.key;
            } else if (row) {
                root.anchorId = -1;
                root.anchorGroup = row.key;
            } else {
                root.anchorId = -1;
                root.anchorGroup = "";
            }
        } else {
            root.anchorId = -1;
            root.anchorGroup = "";
        }
        root.anchorTile = kind === "tile" ? Math.max(0, Math.min(8, root.selectedTile())) : 0;
        root.anchorTray = kind === "tray" ? Math.max(0, trayRow.selection) : 0;
        root.anchorMpris = kind === "mpris" ? root.mprisCol : -1;
    }
    function syncSectionSelection(): void {
        if (!root.visible)
            return;
        const kind = root.anchorKind;
        if (kind !== "notif")
            actionIndex = -1;
        if (kind === "notif") {
            const rows = root.notifRows;
            let idx = -1;
            if (root.anchorId >= 0)
                idx = rows.findIndex(r => r.kind === "nitem" && r.entry && r.entry.id === root.anchorId);
            if (idx < 0 && root.anchorGroup !== "")
                idx = rows.findIndex(r => r.kind === "nheader" && r.key === root.anchorGroup);
            actionIndex = -1;
            if (idx >= 0) {
                selectedIndex = root.firstNotifIdx() + idx;
                root.revealAt(idx);
            } else if (root.hasNotifications) {
                selectedIndex = root.firstNotifIdx();
            } else {
                root.focusLastTile();
            }
            root.clampSelection();
        } else if (kind === "calendar") {
            const start = root.firstCalIdx();
            if (start >= 0)
                selectedIndex = start;
            root.clampSelection();
        } else if (kind === "clear") {
            if (root.hasNotifications) {
                const start = root.clearIdx();
                if (start >= 0)
                    selectedIndex = start;
                root.clampSelection();
            } else {
                root.focusLastTile();
            }
        } else {
            let start = root.sectionStart(kind);
            if (start < 0) {
                start = root.sectionStart("tile");
                selectedIndex = start >= 0 ? start : 0;
            } else if (kind === "tile") {
                selectedIndex = start + Math.max(0, Math.min(8, root.anchorTile));
            } else if (kind === "tray") {
                selectedIndex = start;
                trayRow.selection = Math.max(0, Math.min(root.anchorTray, Math.max(0, trayRow.entryCount - 1)));
            } else {
                selectedIndex = start;
            }
            if (kind === "mpris" && root.anchorMpris >= 0)
                root.mprisCol = root.anchorMpris;
            root.clampSelection();
            root.revealSelection();
        }
        root.captureAnchor();
    }
    Connections {
        target: Services.Notifs
        function onCenterChanged() {
            if (root.visible)
                Qt.callLater(root.syncSectionSelection);
        }
    }
    function revealSelection(): void {
        const kind = root.selectedKind();
        if (kind === "calendar")
            return;
        if (kind === "notif")
            root.revealAt(root.selectedIndex - root.firstNotifIdx());
        else if (kind === "clear")
            root.revealAt(0);
    }
    function revealAt(i: int): void {
        if (i < 0)
            return;
        const item = notifList.itemAtIndex(i);
        if (item === null) {
            notifList.positionViewAtIndex(i, ListView.Contain);
            return;
        }
        const top = notifList.contentY;
        if (item.y < top || item.y + item.height > top + notifList.height)
            notifList.positionViewAtIndex(i, ListView.Contain);
    }
    function stepSelection(dir: int): void {
        actionIndex = -1;
        if (trayRow.visible && root.selectedKind() === "tray" && trayRow.expanded) {
            trayRow.moveInList(dir);
            return;
        }
        selectedIndex += dir;
        root.clampSelection();
        root.revealSelection();
    }
    function sectionStops(): var {
        const stops = [];
        let inMedia = false;
        for (const s of root.sections) {
            const media = s.kind === "brightness" || s.kind === "volume" || s.kind === "audio";
            if (!media || !inMedia)
                stops.push(s.start);
            inMedia = media;
        }
        return stops;
    }
    function stepSection(dir: int): void {
        actionIndex = -1;
        const bounds = root.sectionStops();
        let target = selectedIndex;
        if (dir > 0) {
            for (const b of bounds) {
                if (b > selectedIndex) {
                    target = b;
                    break;
                }
            }
        } else {
            for (let i = bounds.length - 1; i >= 0; i--) {
                if (bounds[i] < selectedIndex) {
                    target = bounds[i];
                    break;
                }
            }
        }
        selectedIndex = target;
        root.clampSelection();
        root.revealSelection();
    }
    function goFirstSection(): void {
        const stops = root.sectionStops();
        if (stops.length === 0)
            return;
        root.selectIndex(stops[0]);
    }
    function goLastSection(): void {
        const stops = root.sectionStops();
        if (stops.length === 0)
            return;
        root.selectIndex(stops[stops.length - 1]);
    }
    function stepVertical(dir: int): void {
        actionIndex = -1;
        if (root.selectedKind() === "calendar") {
            root.calCard()?.moveSelection(dir * 7);
            return;
        }
        if (root.selectedKind() !== "tile") {
            root.stepSelection(dir);
            return;
        }
        const tileStart = root.firstTileIdx();
        const tileEnd = tileStart + 8;
        const target = selectedIndex + dir * 3;
        const tileSection = root.sections.findIndex(s => s.kind === "tile");
        if (target > tileEnd)
            selectedIndex = root.sections[tileSection + 1] ? root.sections[tileSection + 1].start : tileEnd;
        else if (target < tileStart)
            selectedIndex = tileSection > 0 ? root.sections[tileSection - 1].start : tileStart;
        else
            selectedIndex = target;
        root.clampSelection();
        root.revealSelection();
    }
    function selectedKind(): string {
        for (const s of root.sections) {
            if (selectedIndex >= s.start && selectedIndex < s.start + s.count)
                return s.kind;
        }
        return "tile";
    }
    function selectedTile(): int {
        return selectedIndex - root.firstTileIdx();
    }
    function adjustVolume(delta: real): void {
        Services.Media.adjustVolume(delta);
    }
    function toggleVolumeMute(): void {
        const audio = root.audioSink?.audio;
        if (audio)
            audio.muted = !audio.muted;
    }
    function toggleMicMute(): void {
        const audio = root.micSource?.audio;
        if (audio)
            audio.muted = !audio.muted;
    }
    function openAudio(input: bool): void {
        root.bar.openAudio(input === true);
    }
    function cycleProfileTile(): void {
        if (Services.Power.asusAvailable)
            Services.Power.cycleAsusProfile(1);
        else
            Services.Power.cycleProfile();
    }
    function adjustSelected(dir: int): void {
        const kind = root.selectedKind();
        if (kind === "brightness")
            Services.Media.setBrightness(Services.Media.brightness + dir * Services.Theme.brightnessStep, true);
        else if (kind === "volume")
            root.adjustVolume(dir * Services.Theme.volumeStep);
        else if (kind === "audio")
            return;
        else if (kind === "mpris")
            mprisCol = Services.Theme.clamp(mprisCol + dir, 0, root.mprisMaxCol());
        else if (kind === "tray") {
            if (dir > 0)
                trayRow.forward();
            else
                trayRow.back();
        }
        else if (kind === "calendar")
            root.calCard()?.moveSelection(dir);
        else if (kind === "notif")
            root.moveAction(dir);
        else
            root.stepSelection(dir);
    }
    function moveAction(dir: int): void {
        const count = root.actionCount();
        if (count === 0) {
            root.stepSelection(dir);
            return;
        }
        if (actionIndex === -1) {
            if (dir > 0)
                actionIndex = 0;
            else
                root.stepSelection(dir);
            return;
        }
        const next = actionIndex + dir;
        if (next < 0)
            actionIndex = -1;
        else if (next >= count)
            actionIndex = count - 1;
        else
            actionIndex = next;
    }
    function focusNext(): void {
        const kind = root.selectedKind();
        if (kind === "notif" && root.actionCount() > 0) {
            if (actionIndex === -1) {
                actionIndex = 0;
                return;
            }
            if (actionIndex < root.actionCount() - 1) {
                actionIndex += 1;
                return;
            }
            actionIndex = -1;
        }
        root.stepSelection(1);
    }
    function focusPrev(): void {
        const kind = root.selectedKind();
        if (kind === "notif" && actionIndex >= 0) {
            actionIndex -= 1;
            return;
        }
        root.stepSelection(-1);
    }
    function activateMpris(col: int): void {
        const player = root.mprisPlayer;
        if (col === 0)
            Services.Media.mediaPrev(player);
        else if (col === 2)
            Services.Media.mediaNext(player);
        else if (col === 3) {
            Services.Media.cyclePlayer();
            root.mprisCol = Services.Theme.clamp(root.mprisCol, 0, root.mprisMaxCol());
        } else
            Services.Media.mediaToggle(player);
    }
    function activateEntryAction(entry, action): void {
        const n = entry?.n ?? null;
        let ok = false;
        if (n) {
            try {
                ok = Services.Notifs.activateAction(n, action);
            } catch (_) {
                ok = false;
            }
        }
        if (ok)
            Services.Notifs.closeEntry(entry);
        else
            Services.Notifs.openCenterEntry(entry, () => {});
    }
    function activateActionAt(actIdx: int): void {
        const entry = root.selectedEntry();
        const actions = Services.Notifs.secondaryActionsOf(entry?.n?.actions ?? []);
        if (!entry || actIdx < 0 || actIdx >= actions.length) {
            actionIndex = -1;
            return;
        }
        root.activateEntryAction(entry, actions[actIdx]);
        actionIndex = -1;
        root.clampSelection();
        bar.closePopups();
    }
    function dismissSelected(): void {
        if (root.selectedKind() !== "notif")
            return;
        const row = root.selectedNotifRow();
        if (!row)
            return;
        actionIndex = -1;
        if (row.kind === "nitem")
            Services.Notifs.closeEntry(row.entry);
        else if (row.kind === "nheader")
            Services.Notifs.closeGroup(row.key);
        root.clampSelection();
    }
    function activateDefaultAction(): void {
        const entry = root.selectedEntry();
        if (!entry)
            return;
        Services.Notifs.openCenterEntry(entry, () => {
                root.clampSelection();
            });
        actionIndex = -1;
        root.clampSelection();
        bar.closePopups();
    }
    function activateSelected(): void {
        const kind = root.selectedKind();
        if (kind === "volume") {
            root.toggleVolumeMute();
            return;
        }
        if (kind === "audio") {
            root.openAudio(false);
            return;
        }
        if (kind === "brightness")
            return;
        if (kind === "mpris") {
            root.activateMpris(mprisCol);
            return;
        }
        if (kind === "tray") {
            trayRow.activate();
            return;
        }
        if (kind === "clear") {
            actionIndex = -1;
            Services.Notifs.clearAll();
            root.clampSelection();
            return;
        }
        if (kind === "calendar") {
            root.calCard()?.openSelected();
            return;
        }
        if (kind === "notif") {
            if (actionIndex >= 0) {
                root.activateActionAt(actionIndex);
                return;
            }
            const row = root.selectedNotifRow();
            if (row && (row.kind === "nheader" || row.kind === "nexpand")) {
                root.toggleGroup(row.key);
                return;
            }
            root.activateDefaultAction();
            return;
        }
        tileGrid.activateTile(root.selectedTile());
    }
    PwObjectTracker {
        objects: [root.micSource]
    }
    Timer {
        id: notifPolish
        interval: Services.Theme.focusDelay
        repeat: false
        onTriggered: {
            if (root.visible && root.selectedIndex === 0)
                notifList.positionViewAtIndex(0, ListView.Beginning);
        }
    }
    Column {
        id: stack
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        spacing: Services.Theme.popupSpacing

        Item {
            id: panelCard
            width: parent.width
            height: root.baseHeight + root.listHeight

            PopupCard {
                id: card
                anchors.fill: parent
                Column {
                    id: fixedRows
                    width: parent.width
                    spacing: Services.Theme.popupSpacing
                    StatusRow {
                        id: statusRow
                    }
                    BrightnessRow {
                        id: brightnessRow
                        popup: root
                    }
                    Row {
                        width: parent.width
                        spacing: Services.Theme.popupSpacing
                        VolumeRow {
                            id: volumeRow
                            width: parent.width - audioTile.width - Services.Theme.popupSpacing
                            popup: root
                        }
                        AudioTile {
                            id: audioTile
                            selected: root.selectedKind() === "audio"
                            onClicked: root.openAudio(false)
                        }
                    }
                    MprisRow {
                        id: mprisRow
                        popup: root
                    }
                    TileGrid {
                        id: tileGrid
                        popup: root
                    }
                    TrayRow {
                        id: trayRow
                        popup: root
                    }
                }
                Rectangle {
                    width: parent.width
                    height: Services.Theme.rowHeight
                    visible: root.hasNotifications
                    color: Services.Theme.bg
                    Row {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 70
                            text: "Notifications (" + Services.Notifs.count + ")"
                            color: Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                            elide: Text.ElideRight
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 70
                            horizontalAlignment: Text.AlignRight
                            text: "Clear all"
                            readonly property bool selected: root.selectedKind() === "clear"
                            color: selected ? Services.Theme.accent : clearArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                            font.underline: selected
                            MouseArea {
                                id: clearArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.actionIndex = -1;
                                    Services.Notifs.clearAll();
                                    root.clampSelection();
                                }
                            }
                        }
                    }
                }
                Item {
                    width: parent.width
                    height: root.listHeight
                    visible: root.hasNotifications
                    ListView {
                        id: notifList
                        anchors.fill: parent
                        clip: true
                        cacheBuffer: 400
                        model: root.notifRows
                        spacing: Services.Theme.popupSpacing
                        delegate: Loader {
                            id: notifRow
                            required property var modelData
                            required property int index
                            width: notifList.width
                            sourceComponent: notifRow.modelData.kind === "nheader" ? notifHeaderComp : notifRow.modelData.kind === "nexpand" ? notifExpandComp : notifCardComp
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
                                readonly property bool selected: root.selectedIndex === root.firstNotifIdx() + notifHeader.rowIndex
                                readonly property bool hovered: headerArea.containsMouse
                                width: notifList.width
                                implicitHeight: 26
                                MouseArea {
                                    id: headerArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (notifHeader.group)
                                            root.toggleGroup(notifHeader.group.key);
                                    }
                                }
                                NotificationIcon {
                                    id: headerIcon
                                    anchors {
                                        left: parent.left
                                        leftMargin: 2
                                        verticalCenter: parent.verticalCenter
                                    }
                                    iconSize: 16
                                    rawIcon: notifHeader.group?.icon ?? ""
                                    tint: "transparent"
                                }
                                Text {
                                    anchors {
                                        left: parent.left
                                        leftMargin: headerIcon.showIcon ? headerIcon.width + 8 : 2
                                        right: headerClose.left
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
                                Text {
                                    id: headerClose
                                    anchors {
                                        right: parent.right
                                        rightMargin: 4
                                        verticalCenter: parent.verticalCenter
                                    }
                                    width: 20
                                    horizontalAlignment: Text.AlignRight
                                    text: "󰅖"
                                    visible: notifHeader.hovered || notifHeader.selected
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
                                            root.clampSelection();
                                        }
                                    }
                                }
                            }
                        }
                        Component {
                            id: notifExpandComp
                            Item {
                                id: notifExpand
                                property var modelData: null
                                property int rowIndex: -1
                                readonly property var group: notifExpand.modelData?.group ?? null
                                readonly property bool expanded: notifExpand.modelData?.expanded === true
                                readonly property bool selected: root.selectedIndex === root.firstNotifIdx() + notifExpand.rowIndex
                                readonly property bool hovered: expandArea.containsMouse
                                width: notifList.width
                                implicitHeight: 24
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 4
                                    color: notifExpand.selected ? Services.Theme.activeBg : notifExpand.hovered ? Services.Theme.hoverBg : "transparent"
                                }
                                Text {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 4
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: {
                                        if (notifExpand.expanded)
                                            return "Show fewer";
                                        const n = Math.max(1, (notifExpand.group?.items.length ?? 1) - 1);
                                        return "+" + n + " notification" + (n === 1 ? "" : "s");
                                    }
                                    color: notifExpand.selected ? Services.Theme.accent : Services.Theme.dim
                                    font.family: Services.Theme.font
                                    font.pixelSize: Services.Theme.px10
                                }
                                MouseArea {
                                    id: expandArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (notifExpand.group)
                                            root.toggleGroup(notifExpand.group.key);
                                    }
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
                                readonly property bool selected: root.selectedIndex === root.firstNotifIdx() + notifCard.rowIndex
                                readonly property bool isHovered: cardArea.containsMouse || cardCloseArea.containsMouse
                                width: notifList.width
                                implicitHeight: content.height + 16
                                color: selected ? Services.Theme.activeBg : notifCard.isHovered ? Services.Theme.hoverBg : Services.Theme.surface
                                border.width: selected ? 1 : 0
                                border.color: notifCard.isHovered ? Services.Theme.fg : notifCard.critical ? Services.Theme.danger : Services.Theme.accent

                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        top: parent.top
                                        bottom: parent.bottom
                                    }
                                    width: 1
                                    visible: notifCard.critical
                                    color: Services.Theme.danger
                                }
                                MouseArea {
                                    id: cardArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        mouse.accepted = true;
                                        root.actionIndex = -1;
                                        Services.Notifs.openCenterEntry(notifCard.entry);
                                        root.bar.closePopups();
                                    }
                                }
                                Column {
                                    id: content
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        top: parent.top
                                        margins: 8
                                    }
                                    spacing: 6
                                    Row {
                                        width: parent.width
                                        spacing: 8
                                        NotificationIcon {
                                            id: cardIcon
                                            rawIcon: Services.Notifs.iconOf(notifCard.notif)
                                            tint: notifCard.critical ? Services.Theme.danger : "transparent"
                                        }
                                        Column {
                                            width: parent.width - (cardIcon.showIcon ? cardIcon.width + 8 : 0)
                                            spacing: 2
                                            Row {
                                                width: parent.width
                                                spacing: 8
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - timeText.width - closeSlot.width - parent.spacing * 2
                                                    text: notifCard.notif?.summary || notifCard.entry?.app || ""
                                                    color: Services.Theme.fg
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
                                                            root.actionIndex = -1;
                                                            Services.Notifs.closeEntry(notifCard.entry);
                                                            root.clampSelection();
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
                                                focusedIndex: notifCard.selected ? root.actionIndex : -1
                                                onPicked: action => {
                                                    root.actionIndex = -1;
                                                    root.activateEntryAction(notifCard.entry, action);
                                                    root.bar.closePopups();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        CalendarCard {
            id: calendarCard
            clock: root.clock
            popup: root
            focused: root.selectedKind() === "calendar"
        }
    }
}
