import QtQuick
import "../components"
import "../services" as Services
import "control"
import "picker"

BasePopup {
    id: root
    anchorMode: "middle"
    implicitWidth: Services.Theme.settingsWidth

    readonly property int tabHeight: 30
    property int activeTab: 0
    property bool searching: false
    property string query: ""
    readonly property bool popupOpen: root.visible || root.reanchoring
    readonly property bool hasQuery: root.query !== ""
    readonly property bool searchVisible: root.searching || root.hasQuery
    readonly property bool canSwitchTab: root.visible && !root.searching && !(root.activeTab === 0 && clipboardPage.wipeConfirm)
    readonly property string activeTabName: root.activeTab === 1 ? "emoji" : "clipboard"
    readonly property int visibleChildCount: 2 + (root.hintText !== "" ? 1 : 0)
    readonly property real layoutGaps: Math.max(0, root.visibleChildCount - 1) * Services.Theme.popupSpacing
    readonly property real topHeight: root.searchVisible ? Services.Theme.rowHeight : root.tabHeight
    readonly property real pageHeight: root.activeTab === 0 ? clipboardPage.implicitHeight : emojiPage.implicitHeight
    readonly property string hintText: {
        if (root.activeTab === 0 && clipboardPage.wipeConfirm)
            return "h/l choose · Enter confirm · Esc cancel";
        if (root.searching)
            return root.activeTab === 0 ? "Enter paste · Esc navigate" : "Enter copy · Esc navigate";
        if (root.hasQuery)
            return root.activeTab === 0 ? "j/k move · Enter paste · / edit · Esc clear" : "hjkl move · Enter copy · / edit · Esc clear";
        if (root.activeTab === 0)
            return "d delete · p pin · D wipe · / search";
        return "/ search · hjkl move · Enter copy";
    }
    readonly property real hintHeight: root.hintText !== "" ? Math.max(12, Math.ceil(hint.implicitHeight)) : 0
    implicitHeight: Services.Theme.popupPadding * 2 + root.topHeight + root.pageHeight + root.hintHeight + root.layoutGaps
    focusTarget: root.searching ? search.input : null

    function tabForName(name: string): int {
        return name === "emoji" ? 1 : 0;
    }
    function beginSearch(): void {
        if (root.searching) {
            search.forceFocus();
            return;
        }
        root.searching = true;
        Qt.callLater(function() {
            if (root.visible && root.searching)
                search.forceFocus();
        });
    }
    function leaveSearch(): void {
        if (!root.searching)
            return;
        root.searching = false;
        search.releaseFocus();
    }
    function clearSearch(): void {
        root.leaveSearch();
        root.query = "";
    }
    function selectTab(index: int): void {
        if (index < 0 || index > 1 || root.activeTab === index)
            return;
        root.clearSearch();
        root.activeTab = index;
    }
    function setOpenTab(name: string): void {
        const index = root.tabForName(name);
        if (root.activeTab !== index) {
            root.query = "";
            root.activeTab = index;
        }
        root.searching = false;
    }
    function openTab(name: string): void {
        if (!root.visible)
            return;
        root.selectTab(root.tabForName(name));
    }
    function stepSelection(dir: int): void {
        if (root.activeTab === 0)
            clipboardPage.stepSelection(dir);
        else
            emojiPage.stepSelection(dir, emojiPage.gridCols);
    }
    function acceptSelection(): void {
        if (root.activeTab === 0)
            clipboardPage.confirm();
        else
            emojiPage.pick();
    }
    function cancelOrClose(): void {
        if (root.searching) {
            root.leaveSearch();
            return;
        }
        if (root.activeTab === 0 && clipboardPage.cancelIfNeeded())
            return;
        root.close();
    }
    function escapeAction(): void {
        if (root.searching) {
            root.leaveSearch();
            return;
        }
        if (root.hasQuery) {
            root.clearSearch();
            return;
        }
        root.cancelOrClose();
    }
    function escArmed(): bool {
        return !search.hasFocus;
    }
    onVisibleChanged: {
        if (root.reanchoring)
            return;
        root.searching = false;
        root.query = "";
        search.releaseFocus();
    }
    Connections {
        target: search
        function onHasFocusChanged() {
            if (!search.hasFocus) {
                if (root.searching)
                    root.leaveSearch();
            } else if (!root.searching) {
                root.searching = true;
            }
        }
    }

    Shortcut {
        sequence: "/"
        enabled: root.visible && !root.searching
        onActivated: root.beginSearch()
    }
    Shortcut {
        sequence: "1"
        enabled: root.canSwitchTab
        onActivated: root.selectTab(0)
    }
    Shortcut {
        sequence: "2"
        enabled: root.canSwitchTab
        onActivated: root.selectTab(1)
    }

    PopupCard {
        PanelTabs {
            id: tabs
            visible: !root.searchVisible
            labels: ["Clipboard", "Emoji"]
            currentIndex: root.activeTab
            onPicked: index => root.selectTab(index)
        }
        SearchField {
            id: search
            visible: root.searchVisible
            text: root.query
            accentBorder: root.searching
            catchEscape: true
            focusOnClick: true
            placeholder: root.activeTab === 0 ? "Search clipboard" : "Search emoji"
            onTextChanged: {
                const next = String(search.text ?? "").slice(0, 256);
                if (root.query !== next)
                    root.query = next;
            }
            onUpPressed: root.stepSelection(-1)
            onDownPressed: root.stepSelection(1)
            onAccepted: root.acceptSelection()
            onEscapePressed: root.leaveSearch()
        }
        ClipboardPage {
            id: clipboardPage
            visible: root.popupOpen && root.activeTab === 0
            popup: root
            bar: root.bar
            query: root.query
        }
        EmojiPage {
            id: emojiPage
            visible: root.popupOpen && root.activeTab === 1
            popup: root
            bar: root.bar
            query: root.query
        }
        HintText {
            id: hint
            visible: root.hintText !== ""
            text: root.hintText
        }
    }
}
