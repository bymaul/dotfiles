import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Services.SystemTray
import "../components"
import "../services" as Services
import "../services/SettingsUtil.js" as SettingsUtil
import "control"

BasePopup {
    id: root
    required property var clock
    implicitWidth: Services.Theme.popupWidth

    readonly property var mprisPlayer: Services.Media.activePlayer
    readonly property int playerCount: Services.Media.usableCount
    readonly property var micSource: Services.Media.source
    readonly property var audioSink: Services.Media.sink
    property int mprisCol: 1

    // Page, tab and search state
    property string page: ""
    property int tab: 0
    property int settingsTab: 0
    property string settingsPicker: ""
    property string settingsPickerReturnKey: ""
    property bool displayArrange: false
    property var displayArrangeOrder: []
    property string displayArrangeName: ""
    property string displayArrangeAxis: "row"
    property var trayMenu: null
    property var trayMenuOwner: null
    property var trayMenuStack: []
    property string trayAppSelectionKey: ""
    readonly property bool trayInMenu: root.trayMenu !== null
    readonly property var trayItems: SystemTray.items?.values ?? []
    readonly property var trayMenuEntries: root.trayInMenu ? (trayMenuOpener.children?.values ?? []) : []
    readonly property bool trayMenuHasIcons: (root.trayMenuEntries ?? []).some(e => e && e.isSeparator !== true && String(e.icon ?? "") !== "")
    readonly property bool trayMenuHasIndicators: (root.trayMenuEntries ?? []).some(e => e && (e.buttonType === QsMenuButtonType.CheckBox || e.buttonType === QsMenuButtonType.RadioButton))
    property bool searching: false
    property string searchQuery: ""
    property string savedSearchKey: ""
    property string pageReturnKey: ""
    property string pendingPage: ""
    property string controlRememberKey: ""
    property bool pageDismissOnEscape: false
    readonly property bool compactMode: root.page !== "" || root.searching
    readonly property bool mainTabsVisible: root.page === "" && !root.searching
    property bool dnsCustomVisible: false
    property string dnsCustomError: ""
    readonly property bool showControlTabs: root.mainTabsVisible
    readonly property bool showSettingsTabs: root.page === "settings" && !root.searching && root.settingsPicker === ""
    readonly property bool showNotifTab: !root.compactMode && root.tab === 1
    readonly property bool showCalendarTab: !root.compactMode && root.tab === 2
    readonly property bool mainVisible: !root.compactMode && root.tab === 0
    readonly property bool inAuth: root.page === "wifi" && root.wifiAuthSsid !== ""
    readonly property bool authVisible: root.inAuth
    readonly property bool textEntryActive: root.searching || root.inAuth || root.dnsCustomVisible
    readonly property bool headerVisible: root.page !== ""
    readonly property bool searchVisible: root.searching && !root.inAuth && !root.dnsCustomVisible
    readonly property bool hasNotifications: Services.Notifs.groups.length > 0
    readonly property bool showNotifs: root.showNotifTab && root.hasNotifications
    readonly property bool listVisible: !root.authVisible && !root.showNotifTab && !root.showCalendarTab && !root.dnsCustomVisible
    readonly property string pageTitle: {
        if (root.page === "wifi")
            return "Wi-Fi";
        if (root.page === "bluetooth")
            return "Bluetooth";
        if (root.page === "audio")
            return "Audio";
        if (root.page === "settings")
            return "Settings";
        if (root.page === "power")
            return "Power";
        if (root.page === "tray") {
            const path = root.trayPathLabel();
            return path === "" ? "System tray" : "System tray › " + path;
        }
        return "";
    }
    readonly property string searchPlaceholder: {
        if (root.page === "wifi")
            return "Search networks";
        if (root.page === "bluetooth")
            return "Search devices";
        if (root.page === "audio")
            return "Search audio";
        if (root.page === "settings") {
            if (root.settingsPicker === "palette")
                return "Search palettes";
            if (root.settingsPicker === "wallpaper")
                return "Search wallpapers";
            if (root.settingsPicker === "dns")
                return "Search DNS providers";
            return "Search settings";
        }
        if (root.page === "power")
            return "Search power actions";
        if (root.page === "tray")
            return "Search tray";
        return "Search controls";
    }

    // Wi-Fi password flow
    property string wifiAuthSsid: ""
    property string wifiAuthError: ""
    property string wifiListError: ""
    property bool wifiShowPassword: false
    property int wifiSelectedButton: 1
    property int connectSeq: 0

    // Bluetooth pairing flow
    property string btPairingAddr: ""
    property string btErrorText: ""
    property bool btPairTimedOut: false

    // Layout
    readonly property int tabHeight: 30
    readonly property int notifEmptyHeight: 40
    readonly property int notifToolbarHeight: 28
    readonly property int maxStackedHeight: Math.max(0, root.anchorScreenHeight - Services.Theme.popupTopGap - Services.Theme.popupMargin - (root.anchorFullscreen ? 0 : Services.Theme.barHeight))
    readonly property int panelMaxHeight: root.maxStackedHeight
    readonly property int authPanelHeight: root.authVisible ? Math.ceil(authPanel.implicitHeight) : 0
    readonly property int dnsCustomPanelHeight: root.dnsCustomVisible ? Math.ceil(dnsCustomPanel.implicitHeight) : 0
    readonly property bool pageErrorVisible: root.pageError !== "" && !root.searching && !root.inAuth && !root.dnsCustomVisible
    readonly property int pageErrorHeight: root.pageErrorVisible ? Math.ceil(pageErrorText.implicitHeight) : 0
    readonly property string hintText: {
        if (root.searching)
            return "Tab results · Esc clear";
        if (root.inAuth || root.dnsCustomVisible)
            return "";
        if (root.page === "wifi" || root.page === "bluetooth")
            return "s scan · d forget · e on/off";
        if (root.page === "audio")
            return "m mute · M mic";
        if (root.page === "tray")
            return root.trayInMenu ? "l open · h back · Enter select" : "l menu · Enter activate";
        if (root.page === "settings" || root.page === "power")
            return "";
        if (root.tab === 1)
            return root.hasNotifications ? "Tab actions · d dismiss · c clear all" : "";
        if (root.tab === 2)
            return "";
        return "";
    }
    readonly property bool hintVisible: root.hintText !== ""
    readonly property int hintHeight: root.hintVisible ? Math.max(12, Math.ceil(hintTextItem.implicitHeight)) : 0
    readonly property int visibleChildCount: (root.headerVisible ? 1 : 0) + (root.showControlTabs ? 1 : 0) + (root.showSettingsTabs ? 1 : 0) + (root.searchVisible ? 1 : 0) + (root.authVisible ? 1 : 0) + (root.dnsCustomVisible ? 1 : 0) + (root.listVisible ? 1 : 0) + (root.pageErrorVisible ? 1 : 0) + (root.showNotifTab ? 1 : 0) + (root.showNotifTab && root.hasNotifications ? 1 : 0) + (root.showCalendarTab ? 1 : 0) + (root.hintVisible ? 1 : 0)
    readonly property real layoutGaps: Math.max(0, root.visibleChildCount - 1) * Services.Theme.popupSpacing
    readonly property real layoutFixed: (root.headerVisible ? Services.Theme.rowHeight : 0) + (root.showControlTabs || root.showSettingsTabs ? root.tabHeight : 0) + (root.searchVisible ? Services.Theme.rowHeight : 0) + root.authPanelHeight + root.dnsCustomPanelHeight + root.pageErrorHeight + (root.showNotifTab && root.hasNotifications ? root.notifToolbarHeight : 0) + (root.showNotifTab && !root.hasNotifications ? root.notifEmptyHeight : 0) + (root.showCalendarTab ? calendarCard.fixedHeight : 0) + root.hintHeight
    readonly property real availableListHeight: Math.max(0, root.panelMaxHeight - 2 * Services.Theme.popupPadding - root.layoutGaps - root.layoutFixed)
    readonly property real controlNaturalHeight: listColumn.implicitHeight
    readonly property real notifNaturalHeight: root.showNotifs ? notifList.contentHeight : 0
    readonly property real controlListHeight: root.listVisible ? Math.min(root.controlNaturalHeight, Math.max(Services.Theme.rowHeight, root.availableListHeight)) : 0
    readonly property real notifListHeight: root.showNotifs ? Math.min(root.notifNaturalHeight, Math.max(Services.Theme.rowHeight, Math.min(root.availableListHeight, Services.Theme.centerListMaxHeight))) : 0
    readonly property int listHeight: Math.max(0, Math.round(root.notifListHeight))
    readonly property int panelHeight: Math.ceil(2 * Services.Theme.popupPadding + root.layoutGaps + root.layoutFixed + root.controlListHeight + root.notifListHeight)
    implicitHeight: root.panelHeight

    // Selection and anchors
    property int selectedIndex: 0
    property int actionIndex: -1
    property double lastEscapeAt: 0
    property string pendingFocus: ""
    property string anchorKind: "control"
    property string anchorKey: ""
    property string anchorRowKind: ""
    property int anchorId: -1
    property string anchorGroup: ""
    property var expandedKeys: []
    onSelectedIndexChanged: root.captureAnchor()

    // Live service summaries
    readonly property var btConnectedDevices: (Bluetooth.devices?.values ?? []).filter(d => d && (d.connected || d.state === BluetoothDeviceState.Connected))
    readonly property int trayCount: SystemTray.items?.values?.length ?? 0
    readonly property var btSortedDevices: {
        const devs = (Bluetooth.devices?.values ?? []).slice();
        function rank(d) {
            if (!d)
                return 3;
            if (d.connected || d.state === BluetoothDeviceState.Connected)
                return 0;
            if (d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting)
                return 1;
            if (d.address !== "" && d.address === root.btPairingAddr)
                return 1;
            if (d.paired || d.bonded)
                return 2;
            return 3;
        }
        function keyOf(d) {
            return (d.name || d.deviceName || d.address || "").toLowerCase() + "\0" + (d.address || "");
        }
        devs.sort((a, b) => rank(a) - rank(b) || (keyOf(a) < keyOf(b) ? -1 : keyOf(a) > keyOf(b) ? 1 : 0));
        return devs;
    }

    function wifiSummary(): string {
        if (Services.Nmcli.wiredConnected) {
            if (Services.Nmcli.connectivityState === "portal")
                return "Portal";
            if (Services.Nmcli.connectivityState === "none" || Services.Nmcli.connectivityState === "limited")
                return "No internet";
            return Services.Nmcli.wiredDevice?.name || "Wired";
        }
        if (!Services.Nmcli.wifiEnabled)
            return "Off";
        const net = Services.Nmcli.connected;
        if (net)
            return net.ssid || "Connected";
        if (Services.Nmcli.pendingSsid !== "")
            return Services.Nmcli.pendingSsid + "…";
        if (Services.Nmcli.refreshing)
            return "Refreshing…";
        if (Services.Nmcli.iface === "" && Services.Nmcli.networks.length === 0)
            return "No device";
        return "Disconnected";
    }
    function wifiGlyph(): string {
        if (Services.Nmcli.wiredConnected)
            return "󰈀";
        if (!Services.Nmcli.wifiEnabled)
            return "󰤭";
        const net = Services.Nmcli.connected;
        if (net)
            return Services.Nmcli.signalGlyph((Number(net.signal ?? 0) || 0) / 100);
        return "󰤯";
    }
    function wifiActive(): bool {
        return Services.Nmcli.wiredConnected || Services.Nmcli.connected != null;
    }
    function btSummary(): string {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter)
            return "Unavailable";
        const devs = root.btConnectedDevices.slice().sort((a, b) => String(a.name || a.deviceName || a.address).localeCompare(String(b.name || b.deviceName || b.address)));
        if (devs.length > 0) {
            const first = devs[0].name || devs[0].deviceName || devs[0].address || "Bluetooth";
            return devs.length > 1 ? first + " +" + (devs.length - 1) : first;
        }
        if (!adapter.enabled)
            return "Off";
        if (adapter.discovering)
            return "Scanning…";
        return "No devices";
    }
    function btGlyph(): string {
        if (root.btConnectedDevices.length > 0)
            return "󰂱";
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter)
            return "󰂲";
        return adapter.enabled ? "󰂯" : "󰂲";
    }
    function micSummary(): string {
        const source = root.micSource;
        if (!source || source.audio == null)
            return "Unavailable";
        if (source.audio.muted)
            return "Muted";
        return Services.Media.deviceLabel(source);
    }
    function profileAvailable(): bool {
        return Services.Power.asusAvailable || Services.Power.profilesAvailable;
    }
    function profileDisplay(): string {
        if (Services.Power.asusAvailable)
            return Services.Power.asusProfile !== "" ? Services.Power.asusProfile : "Unknown";
        if (Services.Power.profilesAvailable) {
            const p = Services.Power.profileName;
            if (p === "powersaver")
                return "Power saver";
            if (p === "performance")
                return "Performance";
            if (p === "balanced")
                return "Balanced";
            return "Unknown";
        }
        return "Unavailable";
    }
    function wallpaperLabel(): string {
        const ws = Services.Settings.wallpapers ?? [];
        if (ws.length === 0)
            return "None";
        const cur = Services.Settings.wallpaperOverride ?? "";
        const idx = cur !== "" ? ws.indexOf(cur) : -1;
        const path = idx >= 0 ? cur : ws[0];
        const base = String(path).split("/").pop() || path;
        return idx >= 0 ? base : base + " (default)";
    }
    function effectiveWallpaperPath(): string {
        const ws = Services.Settings.wallpapers ?? [];
        if (ws.length === 0)
            return "";
        const override = Services.Settings.wallpaperOverride ?? "";
        return override !== "" ? override : ws[0];
    }
    function optionLabel(kind: string, value: string): string {
        if (kind === "lid")
            return value === "suspend" ? "Suspend" : value === "lock" ? "Lock" : value === "ignore" ? "Ignore" : value;
        if (kind === "battery-profile") {
            if (value === "keep")
                return "Keep current";
            if (value === "powersaver")
                return "Power saver";
            if (value === "performance")
                return "Performance";
            if (value === "balanced")
                return "Balanced";
        }
        return value;
    }
    function cycleChoiceOption(options: var, current: string, dir: int): string {
        if (!options || options.length === 0)
            return current;
        return SettingsUtil.cycleOpt(options, current, dir);
    }
    function displayOrder(): var {
        const live = Services.Monitors.layoutMonitors();
        if (!live || live.length === 0)
            return [];
        const axis = SettingsUtil.layoutAxis(live);
        return SettingsUtil.orderNamesByAxis(live, axis).filter(n => n !== "");
    }
    function displayOrderLabel(): string {
        const order = root.displayOrder();
        return order.length > 0 ? order.join(" · ") : "None";
    }
    function displayLayoutLabel(): string {
        if (root.displayArrange && (root.displayArrangeOrder ?? []).length > 0)
            return root.displayArrangeOrder.join(" · ");
        return root.displayOrderLabel();
    }
    function beginDisplayArrange(name: string): void {
        if (root.page !== "settings" || root.settingsTab !== 2 || root.settingsPicker !== "")
            return;
        const live = Services.Monitors.layoutMonitors();
        if (!live || live.length < 2 || Services.Monitors.displayMode === "duplicate")
            return;
        const order = root.displayOrder();
        if (order.length < 2)
            return;
        let active = typeof name === "string" ? name : "";
        if (active === "" || order.indexOf(active) < 0) {
            const focused = (Services.Monitors.enabledMonitors() ?? []).find(m => m && m.focused === true);
            const focusedName = focused ? String(focused.name ?? "") : "";
            active = focusedName !== "" && order.indexOf(focusedName) >= 0 ? focusedName : order[0];
        }
        if (root.displayArrange) {
            if (name !== "" && name !== undefined)
                root.displayArrangeName = active;
            return;
        }
        root.displayArrangeOrder = order.slice();
        root.displayArrangeAxis = SettingsUtil.layoutAxis(live);
        root.displayArrangeName = active;
        root.displayArrange = true;
    }
    function cancelDisplayArrange(): void {
        if (!root.displayArrange && root.displayArrangeOrder.length === 0)
            return;
        root.displayArrange = false;
        root.displayArrangeOrder = [];
        root.displayArrangeName = "";
        root.displayArrangeAxis = "row";
    }
    function commitDisplayArrange(): void {
        if (!root.displayArrange)
            return;
        const order = (root.displayArrangeOrder ?? []).slice();
        const axis = root.displayArrangeAxis || "row";
        root.cancelDisplayArrange();
        if (order.length >= 2) {
            root.beginMonitorChange();
            Services.Monitors.setMonitorLayout(Services.Monitors.layoutCoords(order, axis));
        }
    }
    function shiftDisplayArrange(dir: int, axis: string): void {
        if (!root.displayArrange)
            return;
        const order = (root.displayArrangeOrder ?? []).slice();
        const i = order.indexOf(root.displayArrangeName);
        const j = i + dir;
        if (i < 0 || j < 0 || j >= order.length)
            return;
        order.splice(i, 1);
        order.splice(j, 0, root.displayArrangeName);
        root.displayArrangeOrder = order;
        root.displayArrangeAxis = axis;
    }
    function cycleDisplayArrangeName(dir: int): void {
        const order = root.displayArrangeOrder ?? [];
        if (order.length === 0)
            return;
        let i = order.indexOf(root.displayArrangeName);
        if (i < 0)
            i = 0;
        root.displayArrangeName = order[(i + dir + order.length) % order.length];
    }
    function clickDisplayMonitor(name: string): void {
        if (root.page !== "settings" || root.settingsTab !== 2 || root.settingsPicker !== "")
            return;
        if (!root.displayArrange) {
            root.selectControlKey("display-layout");
            root.beginDisplayArrange(name);
        } else if (name !== "") {
            root.displayArrangeName = name;
        }
    }
    function cycleMainDisplay(dir: int): void {
        if (Services.Monitors.enabledMonitors().length < 2)
            return;
        const opts = Services.Monitors.mainMonitorOptions();
        if (!opts || opts.length <= 1)
            return;
        const next = SettingsUtil.cycleOpt(opts, Services.Monitors.mainMonitor, dir);
        root.beginMonitorChange();
        Services.Monitors.setMainMonitor(next);
    }
    function cycleDisplayMode(dir: int): void {
        const cur = Services.Monitors.displayMode === "duplicate" ? "duplicate" : "extend";
        const next = cur === "extend" ? "duplicate" : "extend";
        if (next === "duplicate" && Services.Monitors.enabledMonitors().length < 2)
            return;
        root.beginMonitorChange();
        Services.Monitors.setDisplayMode(next);
    }
    function toggleMonitorEnabled(name: string): void {
        if (name === "")
            return;
        const on = Services.Monitors.monitorEnabled(name);
        if (on && !Services.Monitors.canDisableMonitor(name)) {
            Services.Monitors.setMonitorEnabled(name, false);
            return;
        }
        root.beginMonitorChange();
        Services.Monitors.setMonitorEnabled(name, !on);
    }
    function beginMonitorChange(): void {
        root.kickBusy();
    }
    function fmtScale(v: real): string {
        return "x" + Number(v).toFixed(2).replace(/\.?0+$/, "");
    }
    function cleanTrayText(text: string): string {
        const s = String(text ?? "").replace(/&([^&])/g, "$1").replace(/[\x00-\x1F\x7F]/g, " ").replace(/\s+/g, " ").trim();
        return s.length > 256 ? s.slice(0, 256) : s;
    }
    function trayLabel(item: var): string {
        if (!item)
            return "";
        for (const s of [cleanTrayText(item.tooltipTitle), cleanTrayText(item.title), cleanTrayText(item.id)]) {
            if (s !== "")
                return s;
        }
        return "";
    }
    function trayPathLabel(): string {
        return [root.trayLabel(root.trayMenuOwner), ...(root.trayMenuStack ?? []).map(s => s.label)].filter(s => s !== "").join(" › ");
    }
    function trayIndicator(entry: var): string {
        if (!entry || entry.checkState !== Qt.Checked)
            return "";
        if (entry.buttonType === QsMenuButtonType.CheckBox)
            return "✓";
        if (entry.buttonType === QsMenuButtonType.RadioButton)
            return "●";
        return "";
    }
    function resetTrayState(): void {
        if (root.trayMenu === null && root.trayMenuOwner === null && (root.trayMenuStack ?? []).length === 0 && root.trayAppSelectionKey === "")
            return;
        root.trayMenu = null;
        root.trayMenuOwner = null;
        root.trayMenuStack = [];
        root.trayAppSelectionKey = "";
    }
    function trayPageRows(): var {
        const rows = [];
        if (root.trayInMenu) {
            const entries = root.trayMenuEntries ?? [];
            let visibleCount = 0;
            for (let i = 0; i < entries.length; i++) {
                const e = entries[i];
                if (!e)
                    continue;
                if (e.isSeparator === true) {
                    rows.push({key: "tray-sep:" + i, kind: "tray-sep", style: "tray-separator", group: "", available: false, keywords: ""});
                    continue;
                }
                visibleCount += 1;
                const label = root.cleanTrayText(e.text) || "Menu item";
                const disabled = e.enabled === false;
                const hasChildren = e.hasChildren === true;
                rows.push({
                    key: "tray-menu:" + i + ":" + label,
                    kind: "tray-menu-entry",
                    style: "tray-item",
                    group: "",
                    glyph: label.slice(0, 1).toUpperCase(),
                    label: label,
                    value: "",
                    available: !disabled,
                    disabled: disabled,
                    indicator: root.trayIndicator(e),
                    entry: e,
                    hasChildren: hasChildren,
                    showChevron: hasChildren,
                    keywords: "tray menu " + label
                });
            }
            if (visibleCount === 0)
                rows.push({key: "tray-empty", kind: "empty", group: "", label: "No menu items", available: false});
            return rows;
        }
        const items = root.trayItems ?? [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            if (!item)
                continue;
            const label = root.trayLabel(item) || "Tray item";
            rows.push({
                key: "tray-app:" + i + ":" + label,
                kind: "tray-app",
                style: "tray-item",
                group: "",
                glyph: label.slice(0, 1).toUpperCase(),
                label: label,
                value: "",
                available: true,
                disabled: false,
                indicator: "",
                item: item,
                showChevron: item.hasMenu === true,
                keywords: "tray app " + label
            });
        }
        if (items.length === 0)
            rows.push({key: "tray-empty", kind: "empty", group: "", label: "No tray items", available: false});
        return rows;
    }
    function traySelectAnchor(key: string): void {
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = key;
        root.selectedIndex = 0;
        Qt.callLater(function() {
            if (!root.visible || root.page !== "tray")
                return;
            root.syncSectionSelection();
            root.revealSelection();
        });
    }
    function traySelectFirstEntry(): void {
        if (!root.visible || root.page !== "tray" || !root.trayInMenu)
            return;
        const rows = root.focusRows;
        let idx = -1;
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].kind === "tray-menu-entry") {
                idx = i;
                break;
            }
        }
        root.actionIndex = -1;
        root.anchorKind = "control";
        if (idx >= 0) {
            root.anchorKey = rows[idx].key;
            root.selectedIndex = idx;
        } else {
            root.anchorKey = "";
            root.selectedIndex = 0;
        }
        root.captureAnchor();
        root.revealSelection();
    }
    function trayOpenMenuFor(item: var): void {
        if (!item || !item.hasMenu || !item.menu)
            return;
        const appKey = root.selectedKey;
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            root.savedSearchKey = "";
            searchField.releaseFocus();
        }
        root.trayAppSelectionKey = appKey;
        root.trayMenuOwner = item;
        root.trayMenuStack = [];
        root.trayMenu = item.menu;
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = "";
        root.selectedIndex = 0;
        Qt.callLater(root.traySelectFirstEntry);
    }
    function trayDiveSubmenu(entry: var): void {
        if (!entry || !entry.hasChildren || (root.trayMenuStack ?? []).length >= 8)
            return;
        const key = root.selectedKey;
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            root.savedSearchKey = "";
            searchField.releaseFocus();
        }
        const label = root.cleanTrayText(entry.text);
        root.trayMenuStack = [...root.trayMenuStack, {menu: root.trayMenu, label: label, selectionKey: key}];
        root.trayMenu = entry;
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = "";
        root.selectedIndex = 0;
        Qt.callLater(root.traySelectFirstEntry);
    }
    function trayBack(): bool {
        const stack = (root.trayMenuStack ?? []).slice();
        if (stack.length > 0) {
            const level = stack.pop();
            root.trayMenuStack = stack;
            root.trayMenu = level.menu;
            root.traySelectAnchor(level.selectionKey ?? "");
            return true;
        }
        if (root.trayInMenu) {
            const key = root.trayAppSelectionKey;
            root.trayMenu = null;
            root.trayMenuOwner = null;
            root.trayMenuStack = [];
            root.trayAppSelectionKey = "";
            root.traySelectAnchor(key);
            return true;
        }
        return false;
    }
    function trayForward(): void {
        const row = root.selectedRow();
        if (!row)
            return;
        if (row.kind === "tray-app" && row.item && row.item.hasMenu)
            root.trayOpenMenuFor(row.item);
        else if (row.kind === "tray-menu-entry" && row.entry && row.entry.hasChildren)
            root.trayDiveSubmenu(row.entry);
    }
    function trayActivateRow(row: var): void {
        if (!row)
            return;
        if (row.kind === "tray-app") {
            const item = row.item;
            if (!item)
                return;
            if (item.hasMenu) {
                root.trayOpenMenuFor(item);
                return;
            }
            try {
                if (item.onlyMenu && typeof item.secondaryActivate === "function")
                    item.secondaryActivate();
                else
                    item.activate();
            } catch (_) {}
            root.exitPage("tray");
            return;
        }
        if (row.kind === "tray-menu-entry") {
            const e = row.entry;
            if (!e || e.enabled === false)
                return;
            if (e.hasChildren) {
                root.trayDiveSubmenu(e);
                return;
            }
            const keepOpen = e.buttonType === QsMenuButtonType.CheckBox || e.buttonType === QsMenuButtonType.RadioButton;
            try {
                e.triggered();
            } catch (_) {}
            if (keepOpen) {
                root.syncSectionSelection();
                Qt.callLater(root.syncSectionSelection);
            } else {
                root.exitPage("tray");
            }
        }
    }

    // Main rows. Group "" rows render first without a heading.
    readonly property var mainRows: {
        const rows = [];
        if (Services.Media.brightnessAvailable) {
            const b = Number(Services.Media.brightness ?? 0);
            rows.push({
                key: "brightness",
                kind: "brightness",
                style: "level",
                group: "",
                glyph: "󰃟",
                label: "Brightness",
                value: Math.round(b) + "%",
                fraction: Services.Theme.clamp01(b / 100),
                rawValue: b,
                maxValue: 100,
                stepValue: Services.Theme.brightnessStep,
                available: true,
                keywords: "brightness screen display light backlight"
            });
        }
        const sinkAudio = root.audioSink?.audio ?? null;
        const vol = Number(sinkAudio?.volume ?? 0);
        const volMuted = sinkAudio?.muted ?? false;
        rows.push({
            key: "volume",
            kind: "volume",
            style: "level",
            group: "",
            glyph: volMuted ? "󰝟" : "󰕾",
            label: "Volume",
            value: Math.round(vol * 100) + "%",
            fraction: Services.Theme.clamp01(vol / Services.Theme.volumeMax),
            rawValue: vol,
            maxValue: Services.Theme.volumeMax,
            stepValue: Services.Theme.volumeStep,
            active: volMuted,
            available: sinkAudio != null,
            keywords: "volume sound audio speaker mute output"
        });
        rows.push({
            key: "wifi",
            kind: "wifi",
            style: "nav",
            group: "Connections",
            glyph: root.wifiGlyph(),
            label: "Wi-Fi",
            value: root.wifiSummary(),
            trailing: "chevron",
            active: root.wifiActive(),
            available: true,
            keywords: "wifi wi-fi network internet wireless"
        });
        const btAdapter = Bluetooth.defaultAdapter;
        rows.push({
            key: "bluetooth",
            kind: "bluetooth",
            style: "nav",
            group: "Connections",
            glyph: root.btGlyph(),
            label: "Bluetooth",
            value: root.btSummary(),
            trailing: "chevron",
            active: btAdapter != null && btAdapter.enabled,
            available: btAdapter != null,
            keywords: "bluetooth bt device wireless"
        });
        const source = root.micSource;
        const sourceAvailable = source != null && source.audio != null;
        const sourceMuted = source?.audio?.muted ?? false;
        rows.push({
            key: "microphone",
            kind: "microphone",
            style: "nav",
            group: "Connections",
            glyph: sourceMuted ? "󰍭" : "󰍬",
            label: "Microphone",
            value: root.micSummary(),
            trailing: "chevron",
            active: sourceAvailable && !sourceMuted,
            available: sourceAvailable,
            keywords: "microphone mic input audio mute"
        });
        rows.push({
            key: "caffeine",
            kind: "caffeine",
            style: "toggle",
            group: "Modes",
            glyph: "󰅶",
            label: "Caffeine",
            value: Services.Modes.caffeineActive ? "On" : "Off",
            switchOn: Services.Modes.caffeineActive,
            active: Services.Modes.caffeineActive,
            trailing: "switch",
            available: true,
            keywords: "caffeine awake idle inhibit stay awake"
        });
        rows.push({
            key: "dnd",
            kind: "dnd",
            style: "toggle",
            group: "Modes",
            glyph: "",
            label: "Do Not Disturb",
            value: Services.Modes.dndActive ? "On" : "Off",
            switchOn: Services.Modes.dndActive,
            active: Services.Modes.dndActive,
            trailing: "switch",
            available: true,
            keywords: "dnd do not disturb focus notifications silence"
        });
        rows.push({
            key: "bluelight",
            kind: "bluelight",
            style: "toggle",
            group: "Modes",
            glyph: "󰖔",
            label: "Night light",
            value: Services.Modes.bluelightActive ? "On" : "Off",
            switchOn: Services.Modes.bluelightActive,
            active: Services.Modes.bluelightActive,
            trailing: "switch",
            available: true,
            keywords: "night light bluelight blue light warm color"
        });
        const recorder = root.bar?.recorderTool ?? null;
        const recording = recorder?.recording === true;
        rows.push({
            key: "recording",
            kind: "recording",
            style: "toggle",
            group: "Modes",
            glyph: "",
            label: "Screen recording",
            value: recording ? "Recording" : "Off",
            switchOn: recording,
            active: recording,
            trailing: "switch",
            available: recorder != null,
            keywords: "screen record recording capture video"
        });
        const profile = root.profileDisplay();
        rows.push({
            key: "profile",
            kind: "profile",
            style: "choice",
            group: "Modes",
            glyph: "󰓅",
            label: "Power profile",
            value: profile,
            trailing: "choice",
            active: profile.toLowerCase() === "performance",
            available: root.profileAvailable(),
            keywords: "power profile performance balanced quiet power saver"
        });
        if (root.trayCount > 0 && !Services.Theme.trayOnBar) {
            rows.push({
                key: "tray",
                kind: "tray",
                style: "tray-main",
                group: "System",
                glyph: "󱊖",
                label: "System tray",
                value: "",
                trailing: "chevron",
                available: true,
                keywords: "system tray icons apps menus status"
            });
        }
        rows.push({
            key: "settings",
            kind: "settings",
            style: "nav",
            group: "System",
            glyph: "",
            label: "Settings",
            value: "",
            trailing: "chevron",
            available: true,
            keywords: "settings preferences config theme display system"
        });
        rows.push({
            key: "power",
            kind: "power",
            style: "nav",
            group: "System",
            glyph: "󰐥",
            label: "Power",
            value: "",
            trailing: "chevron",
            available: true,
            keywords: "power shutdown restart logout suspend session"
        });
        if (root.mprisPlayer !== null) {
            rows.push({
                key: "mpris",
                kind: "mpris",
                style: "media",
                group: "System",
                glyph: "󰝚",
                label: "Now playing",
                value: "",
                available: true,
                keywords: "media music player song track now playing"
            });
        }
        return rows;
    }
    readonly property var mprisRowData: {
        if (root.mprisPlayer === null)
            return null;
        for (const r of root.mainRows) {
            if (r.kind === "mpris")
                return r;
        }
        return null;
    }

    function wifiRowSubText(net: var): string {
        if (!net)
            return "";
        if (net.active)
            return "Connected";
        if (net.ssid !== "" && net.ssid === Services.Nmcli.pendingSsid)
            return "Connecting…";
        if (net.known)
            return "Saved";
        return net.secure ? "Secured" : "Open";
    }
    function wifiPageRows(): var {
        const rows = [];
        const enabled = Services.Nmcli.wifiEnabled;
        rows.push({
            key: "wifi-toggle",
            kind: "wifi-toggle",
            style: "toggle",
            group: "",
            glyph: enabled ? "󰤨" : "󰤭",
            label: "Wi-Fi",
            value: enabled ? "On" : "Off",
            switchOn: enabled,
            active: enabled,
            trailing: "switch",
            available: true,
            keywords: "wifi wi-fi wireless radio enable disable power"
        });
        const nets = Services.Nmcli.networks ?? [];
        const scanning = Services.Nmcli.scanning;
        if (Services.Nmcli.iface === "" && nets.length === 0) {
            rows.push({key: "wifi-empty", kind: "empty", group: "", label: "No Wi-Fi device", available: false});
        } else if (!enabled) {
            rows.push({key: "wifi-empty", kind: "empty", group: "", label: "Wi-Fi is off - press e to enable", available: false});
        } else {
            rows.push({
                key: "wifi-scan",
                kind: "wifi-scan",
                style: "nav",
                group: "",
                glyph: scanning ? "󰑓" : "󰑐",
                label: scanning ? "Scanning…" : "Scan for networks",
                value: "",
                active: scanning,
                available: true,
                keywords: "wifi wi-fi scan refresh rescan networks"
            });
            if (nets.length === 0) {
                rows.push({key: "wifi-empty", kind: "empty", group: "Networks", label: scanning ? "Scanning for networks…" : "No networks found", available: false});
            } else {
                for (let i = 0; i < nets.length; i++) {
                    const net = nets[i];
                    if (!net)
                        continue;
                    const ssid = net.ssid || "";
                    const busy = ssid !== "" && ssid === Services.Nmcli.pendingSsid;
                    rows.push({
                        key: "wifi:" + (ssid !== "" ? ssid : "hidden#" + i),
                        kind: "wifi-network",
                        style: "nav",
                        group: "Networks",
                        glyph: Services.Nmcli.signalGlyph((Number(net.signal ?? 0) || 0) / 100),
                        label: ssid || "Hidden network",
                        value: root.wifiRowSubText(net),
                        trailing: net.active ? "check" : "",
                        checked: !!net.active,
                        active: !!(net.active || busy),
                        available: true,
                        network: net,
                        keywords: "wifi network " + ssid + (net.known ? " saved" : "") + (net.secure ? " secured" : " open")
                    });
                }
            }
        }
        return rows;
    }
    function btShortStatus(dev: var): string {
        if (!dev)
            return "";
        let s = "Available";
        if (dev.blocked)
            s = "Blocked";
        else if (dev.connected || dev.state === BluetoothDeviceState.Connected)
            s = "Connected";
        else if (dev.state === BluetoothDeviceState.Connecting)
            s = "Connecting…";
        else if (dev.state === BluetoothDeviceState.Disconnecting)
            s = "Disconnecting…";
        else if (dev.pairing || (dev.address !== "" && dev.address === root.btPairingAddr))
            s = "Pairing…";
        else if (dev.paired || dev.bonded)
            s = "Paired";
        if (dev.batteryAvailable)
            s += " · " + Math.round(dev.battery * 100) + "%";
        return s;
    }
    function btDeviceGlyph(dev: var): string {
        const icon = String(dev?.icon || "").toLowerCase();
        const kinds = [["headset", "󰋋"], ["headphone", "󰋋"], ["audio", "󰓃"], ["phone", "󰄜"], ["mouse", "󰍽"], ["keyboard", "󰌌"], ["watch", "󰖉"], ["gaming", "󰊗"], ["joypad", "󰊗"], ["joystick", "󰊗"]];
        for (let i = 0; i < kinds.length; i++) {
            if (icon.includes(kinds[i][0]))
                return kinds[i][1];
        }
        if (dev && (dev.connected || dev.state === BluetoothDeviceState.Connected))
            return "󰂯";
        return "󰂲";
    }
    function btPageRows(): var {
        const rows = [];
        const adapter = Bluetooth.defaultAdapter;
        const blocked = adapter?.state === BluetoothAdapterState.Blocked;
        const enabled = adapter?.enabled ?? false;
        rows.push({
            key: "bt-toggle",
            kind: "bt-toggle",
            style: "toggle",
            group: "",
            glyph: enabled ? "󰂯" : "󰂲",
            label: "Bluetooth",
            value: !adapter ? "Unavailable" : blocked ? "Blocked" : enabled ? "On" : "Off",
            switchOn: enabled,
            active: enabled,
            trailing: "switch",
            available: adapter != null,
            keywords: "bluetooth bt wireless radio enable disable unblock"
        });
        if (!adapter) {
            rows.push({key: "bt-empty", kind: "empty", group: "", label: "No Bluetooth adapter", available: false});
        } else if (!enabled) {
            rows.push({key: "bt-empty", kind: "empty", group: "", label: blocked ? "Bluetooth is blocked by rfkill - press e to unblock" : "Bluetooth is off - press e to enable", available: false});
        } else {
            const discovering = adapter.discovering;
            rows.push({
                key: "bt-scan",
                kind: "bt-scan",
                style: "nav",
                group: "",
                glyph: discovering ? "󰑓" : "󰑐",
                label: discovering ? "Scanning…" : "Scan for devices",
                value: "",
                active: discovering,
                available: true,
                keywords: "bluetooth scan discover search devices"
            });
            const devs = root.btSortedDevices;
            if (devs.length === 0) {
                rows.push({key: "bt-empty", kind: "empty", group: "Devices", label: discovering ? "Scanning for devices…" : "No devices found", available: false});
            } else {
                for (let i = 0; i < devs.length; i++) {
                    const dev = devs[i];
                    if (!dev)
                        continue;
                    const connected = dev.connected || dev.state === BluetoothDeviceState.Connected;
                    const name = dev.name || dev.deviceName || dev.address || "Unknown device";
                    rows.push({
                        key: "bt:" + (dev.address || name),
                        kind: "bt-device",
                        style: "nav",
                        group: "Devices",
                        glyph: root.btDeviceGlyph(dev),
                        label: name,
                        value: root.btShortStatus(dev),
                        trailing: connected ? "check" : "",
                        checked: connected,
                        active: connected,
                        available: true,
                        device: dev,
                        keywords: "bluetooth device " + name + " " + root.btShortStatus(dev)
                    });
                }
            }
        }
        return rows;
    }
    function audioPageRows(): var {
        const rows = [];
        const sink = root.audioSink;
        const sinkAudio = sink?.audio ?? null;
        const outVol = Number(sinkAudio?.volume ?? 0);
        const outMuted = sinkAudio?.muted ?? false;
        rows.push({
            key: "audio-out-volume",
            kind: "audio-out-volume",
            style: "level",
            group: "Output",
            glyph: outMuted ? "󰝟" : "󰕾",
            label: "Output volume",
            value: Math.round(outVol * 100) + "%",
            fraction: Services.Theme.clamp01(outVol / Services.Theme.volumeMax),
            rawValue: outVol,
            maxValue: Services.Theme.volumeMax,
            stepValue: Services.Theme.volumeStep,
            active: outMuted,
            available: sinkAudio != null,
            keywords: "volume output sound speaker mute audio"
        });
        const sinks = Services.Media.sinks ?? [];
        for (let i = 0; i < sinks.length; i++) {
            const node = sinks[i];
            if (!node)
                continue;
            const isDefault = sink != null && node.id === sink.id;
            const label = Services.Media.deviceLabel(node);
            rows.push({
                key: "sink:" + node.id,
                kind: "audio-sink",
                style: "nav",
                group: "Output devices",
                glyph: "󰓃",
                label: label,
                value: isDefault ? "Default" : "",
                trailing: isDefault ? "check" : "",
                checked: isDefault,
                active: isDefault,
                available: true,
                node: node,
                keywords: "output device speaker headphones " + label
            });
        }
        if (sinks.length === 0)
            rows.push({key: "audio-empty-sinks", kind: "empty", group: "Output devices", label: "No output devices", available: false});
        const streams = Services.Media.playbackStreams ?? [];
        for (let i = 0; i < streams.length; i++) {
            const node = streams[i];
            if (!node)
                continue;
            const audio = node.audio ?? null;
            const vol = Number(audio?.volume ?? 0);
            const muted = audio?.muted ?? false;
            const name = Services.Media.streamLabel(node);
            rows.push({
                key: "stream:" + node.id,
                kind: "audio-stream",
                style: "level",
                group: "Applications",
                glyph: muted ? "󰝟" : "󰕾",
                label: name,
                value: Math.round(vol * 100) + "%",
                fraction: Services.Theme.clamp01(vol / Services.Theme.volumeMax),
                rawValue: vol,
                maxValue: Services.Theme.volumeMax,
                stepValue: Services.Theme.volumeStep,
                active: muted,
                available: audio != null,
                node: node,
                keywords: "application app audio stream volume " + name
            });
        }
        if (streams.length === 0)
            rows.push({key: "audio-empty-streams", kind: "empty", group: "Applications", label: "No apps playing audio", available: false});
        const source = root.micSource;
        const sourceAudio = source?.audio ?? null;
        const inVol = Number(sourceAudio?.volume ?? 0);
        const inMuted = sourceAudio?.muted ?? false;
        rows.push({
            key: "audio-in-volume",
            kind: "audio-in-volume",
            style: "level",
            group: "Input",
            glyph: inMuted ? "󰍭" : "󰍬",
            label: "Input volume",
            value: Math.round(inVol * 100) + "%",
            fraction: Services.Theme.clamp01(inVol / Services.Theme.volumeMax),
            rawValue: inVol,
            maxValue: Services.Theme.volumeMax,
            stepValue: Services.Theme.volumeStep,
            active: inMuted,
            available: sourceAudio != null,
            keywords: "input volume microphone mic mute audio"
        });
        const sources = Services.Media.sources ?? [];
        for (let i = 0; i < sources.length; i++) {
            const node = sources[i];
            if (!node)
                continue;
            const isDefault = source != null && node.id === source.id;
            const label = Services.Media.deviceLabel(node);
            rows.push({
                key: "source:" + node.id,
                kind: "audio-source",
                style: "nav",
                group: "Input devices",
                glyph: "󰍬",
                label: label,
                value: isDefault ? "Default" : "",
                trailing: isDefault ? "check" : "",
                checked: isDefault,
                active: isDefault,
                available: true,
                node: node,
                keywords: "input device microphone mic " + label
            });
        }
        if (sources.length === 0)
            rows.push({key: "audio-empty-sources", kind: "empty", group: "Input devices", label: "No input devices", available: false});
        return rows;
    }
    function settingsPageRows(): var {
        const rows = [];
        rows.push({
            key: "set-palette",
            kind: "set-palette",
            style: "nav",
            group: "Appearance",
            glyph: "󰏘",
            label: "Palette",
            value: Services.Theme.activeLabel,
            trailing: "chevron",
            active: true,
            available: true,
            keywords: "palette theme color scheme colorscheme appearance"
        });
        const wpCount = (Services.Settings.wallpapers ?? []).length;
        rows.push({
            key: "set-wallpaper",
            kind: "set-wallpaper",
            style: "nav",
            group: "Appearance",
            glyph: "󰸉",
            label: "Wallpaper",
            value: root.wallpaperLabel(),
            trailing: "chevron",
            active: true,
            available: wpCount > 0,
            keywords: "wallpaper background image desktop picture appearance"
        });
        const sens = Number(Services.Settings.sensitivity ?? 0);
        rows.push({
            key: "set-sensitivity",
            kind: "set-sensitivity",
            style: "level",
            group: "Mouse & touchpad",
            glyph: "󰍽",
            label: "Sensitivity",
            value: sens.toFixed(1),
            fraction: Services.Theme.clamp01((sens + 1) / 2),
            rawValue: sens,
            minValue: -1,
            maxValue: 1,
            stepValue: 0.1,
            available: true,
            keywords: "mouse sensitivity pointer speed input"
        });
        const touch = Number(Services.Settings.touchScroll ?? 0.8);
        rows.push({
            key: "set-touch-scroll",
            kind: "set-touch-scroll",
            style: "level",
            group: "Mouse & touchpad",
            glyph: "󰍽",
            label: "Touchpad scroll",
            value: touch.toFixed(1),
            fraction: Services.Theme.clamp01((touch - 0.1) / 1.9),
            rawValue: touch,
            minValue: 0.1,
            maxValue: 2,
            stepValue: 0.1,
            available: true,
            keywords: "touchpad scroll speed input"
        });
        rows.push({
            key: "set-natural-scroll",
            kind: "set-natural-scroll",
            style: "toggle",
            group: "Mouse & touchpad",
            glyph: "󰍽",
            label: "Natural scroll",
            value: Services.Settings.naturalScroll ? "On" : "Off",
            switchOn: Services.Settings.naturalScroll,
            active: Services.Settings.naturalScroll,
            trailing: "switch",
            available: true,
            keywords: "touchpad natural scroll direction input"
        });
        rows.push({
            key: "set-dns",
            kind: "set-dns",
            style: "nav",
            group: "Network",
            glyph: "󰇖",
            label: "DNS provider",
            value: Services.Dns.provider || "DHCP",
            trailing: "chevron",
            active: Services.Dns.provider !== "DHCP",
            available: true,
            keywords: "dns network nameserver resolver dhcp cloudflare google custom"
        });
        const dim = Number(Services.Settings.dimTimeout ?? 0);
        rows.push({
            key: "set-dim",
            kind: "set-dim",
            style: "level",
            group: "Idle",
            glyph: "󰃟",
            label: "Dim display",
            value: SettingsUtil.fmtTimeout(dim),
            fraction: Services.Theme.clamp01((dim / 60) / 10),
            rawValue: dim / 60,
            minValue: 0,
            maxValue: 10,
            stepValue: 0.5,
            available: true,
            keywords: "dim display idle screen timeout"
        });
        const lock = Number(Services.Settings.lockTimeout ?? 0);
        rows.push({
            key: "set-lock",
            kind: "set-lock",
            style: "level",
            group: "Idle",
            glyph: "󰌾",
            label: "Lock",
            value: SettingsUtil.fmtTimeout(lock),
            fraction: Services.Theme.clamp01((lock / 60) / 60),
            rawValue: lock / 60,
            minValue: 0,
            maxValue: 60,
            stepValue: 1,
            available: true,
            keywords: "lock idle timeout screen saver"
        });
        const off = Number(Services.Settings.screenOffTimeout ?? 0);
        rows.push({
            key: "set-screen-off",
            kind: "set-screen-off",
            style: "level",
            group: "Idle",
            glyph: "󰍹",
            label: "Screen off",
            value: SettingsUtil.fmtTimeout(off),
            fraction: Services.Theme.clamp01((off / 60) / 60),
            rawValue: off / 60,
            minValue: 0,
            maxValue: 60,
            stepValue: 1,
            available: true,
            keywords: "screen off display idle timeout"
        });
        const susp = Number(Services.Settings.suspendTimeout ?? 0);
        rows.push({
            key: "set-suspend",
            kind: "set-suspend",
            style: "level",
            group: "Idle",
            glyph: "󰤄",
            label: "Suspend",
            value: SettingsUtil.fmtTimeout(susp),
            fraction: Services.Theme.clamp01((susp / 60) / 120),
            rawValue: susp / 60,
            minValue: 0,
            maxValue: 120,
            stepValue: 5,
            available: true,
            keywords: "suspend idle sleep timeout"
        });
        if (Services.Power.asusAvailable) {
            const limit = Number(Services.Power.asusChargeLimit ?? 100);
            rows.push({
                key: "set-charge-limit",
                kind: "set-charge-limit",
                style: "level",
                group: "Battery",
                glyph: "󰂄",
                label: "Charge limit",
                value: Math.round(limit) + "%",
                fraction: Services.Theme.clamp01((limit - 20) / 80),
                rawValue: limit,
                minValue: 20,
                maxValue: 100,
                stepValue: 5,
                available: true,
                keywords: "charge limit battery asus conservation"
            });
        }
        const low = Number(Services.Settings.lowBatteryPct ?? 20);
        rows.push({
            key: "set-low-battery",
            kind: "set-low-battery",
            style: "level",
            group: "Battery",
            glyph: "󰁼",
            label: "Low battery",
            value: Math.round(low) + "%",
            fraction: Services.Theme.clamp01((low - 5) / 45),
            rawValue: low,
            minValue: 5,
            maxValue: 50,
            stepValue: 5,
            available: true,
            keywords: "low battery warning percent"
        });
        const crit = Number(Services.Settings.criticalBatteryPct ?? 10);
        rows.push({
            key: "set-critical-battery",
            kind: "set-critical-battery",
            style: "level",
            group: "Battery",
            glyph: "󰁺",
            label: "Critical battery",
            value: Math.round(crit) + "%",
            fraction: Services.Theme.clamp01((crit - 3) / 27),
            rawValue: crit,
            minValue: 3,
            maxValue: 30,
            stepValue: 2,
            available: true,
            keywords: "critical battery percent"
        });
        rows.push({
            key: "set-lid",
            kind: "set-lid",
            style: "choice",
            group: "Battery",
            glyph: "󰌢",
            label: "Lid close",
            value: root.optionLabel("lid", Services.Settings.lidCloseAction),
            trailing: "choice",
            available: true,
            keywords: "lid close laptop suspend lock ignore"
        });
        rows.push({
            key: "set-active-profile",
            kind: "profile",
            style: "choice",
            group: "Profiles",
            glyph: "󰓅",
            label: "Active profile",
            value: root.profileDisplay(),
            trailing: "choice",
            active: root.profileDisplay().toLowerCase() === "performance",
            available: root.profileAvailable(),
            keywords: "active profile power performance balanced quiet power saver"
        });
        rows.push({
            key: "set-battery-profile",
            kind: "set-battery-profile",
            style: "choice",
            group: "Profiles",
            glyph: "󰁹",
            label: "On battery",
            value: Services.Power.profilesAvailable ? root.optionLabel("battery-profile", Services.Settings.powerProfileOnBattery) : "Unavailable",
            trailing: "choice",
            available: Services.Power.profilesAvailable,
            keywords: "on battery profile power saver balanced performance keep"
        });
        rows.push({
            key: "set-main-display",
            kind: "set-main-display",
            style: "choice",
            group: "Displays",
            glyph: "󰷜",
            label: "Main display",
            value: Services.Monitors.mainMonitor === "auto" ? "Auto" : Services.Monitors.mainMonitor,
            trailing: "choice",
            available: Services.Monitors.enabledMonitors().length > 1,
            keywords: "main display monitor primary"
        });
        const enabledCount = Services.Monitors.enabledMonitors().length;
        const modeShown = enabledCount > 1 || Services.Monitors.displayMode === "duplicate";
        if (modeShown) {
            rows.push({
                key: "set-display-mode",
                kind: "set-display-mode",
                style: "choice",
                group: "Displays",
                glyph: "󰍺",
                label: "Display mode",
                value: Services.Monitors.displayModeLabel,
                trailing: "choice",
                available: true,
                keywords: "display mode extend duplicate mirror"
            });
        }
        const layoutMons = Services.Monitors.layoutMonitors();
        if (layoutMons.length > 1 && Services.Monitors.displayMode !== "duplicate") {
            rows.push({
                key: "display-map",
                kind: "display-map",
                style: "display-map",
                group: "Displays",
                label: "Layout",
                available: false,
                keywords: ""
            });
            rows.push({
                key: "display-layout",
                kind: "display-layout",
                style: "nav",
                group: "Displays",
                glyph: "󰓡",
                label: "Arrange displays",
                value: root.displayLayoutLabel(),
                trailing: "",
                available: true,
                keywords: "arrange layout display order position monitors"
            });
        }
        const mons = Services.Monitors.monitors ?? [];
        if (mons.length === 0) {
            rows.push({key: "set-no-monitors", kind: "empty", group: "Displays", label: "No monitors found. Is hyprctl reachable?", available: false});
        } else {
            for (let i = 0; i < mons.length; i++) {
                const live = mons[i];
                if (!live || !live.name)
                    continue;
                const name = String(live.name);
                const summary = Services.Monitors.monitorSummary(name);
                const on = Services.Monitors.monitorEnabled(name);
                const scale = Number(Services.Monitors.monitorScale(name));
                const resKey = Services.Monitors.monitorResKey(name);
                rows.push({
                    key: "mon:" + name + ":enabled",
                    kind: "mon-enabled",
                    style: "toggle",
                    group: summary,
                    glyph: "󰈈",
                    label: "Enabled",
                    value: on ? "On" : "Off",
                    switchOn: on,
                    active: on,
                    trailing: "switch",
                    available: true,
                    monitor: name,
                    keywords: "monitor display enabled on off " + name + " " + summary
                });
                rows.push({
                    key: "mon:" + name + ":scale",
                    kind: "mon-scale",
                    style: "level",
                    group: summary,
                    glyph: "󰍋",
                    label: "Scale",
                    value: root.fmtScale(scale),
                    fraction: Services.Theme.clamp01((scale - 0.5) / 2.5),
                    rawValue: scale,
                    minValue: 0.5,
                    maxValue: 3,
                    stepValue: 0.05,
                    available: true,
                    monitor: name,
                    keywords: "monitor display scale zoom " + name
                });
                rows.push({
                    key: "mon:" + name + ":resolution",
                    kind: "mon-resolution",
                    style: "choice",
                    group: summary,
                    glyph: "󰨤",
                    label: "Resolution",
                    value: resKey,
                    trailing: "choice",
                    available: true,
                    monitor: name,
                    keywords: "monitor display resolution mode refresh rate " + name
                });
            }
        }
        for (const r of rows) {
            const g = String(r.group ?? "");
            r.tab = (g === "Appearance" || g === "Mouse & touchpad") ? 0 : (g === "Network" || g === "Idle" || g === "Battery" || g === "Profiles") ? 1 : 2;
        }
        return rows;
    }
    function settingsPickerRows(): var {
        const rows = [];
        if (root.settingsPicker === "palette") {
            const schemes = Services.Theme.schemes ?? [];
            for (const s of schemes) {
                if (!s || typeof s.id !== "string" || s.id === "" || typeof s.label !== "string")
                    continue;
                const current = s.id === Services.Theme.activeScheme;
                rows.push({
                    key: "palette:" + s.id,
                    kind: "pick-palette",
                    style: "nav",
                    group: "Palette",
                    glyph: "󰏘",
                    label: s.label,
                    value: current ? "Active" : "",
                    trailing: current ? "check" : "",
                    checked: current,
                    active: current,
                    available: true,
                    paletteId: s.id,
                    keywords: "palette theme color scheme colorscheme " + s.label
                });
            }
        } else if (root.settingsPicker === "wallpaper") {
            const ws = Services.Settings.wallpapers ?? [];
            const override = Services.Settings.wallpaperOverride ?? "";
            const activePath = root.effectiveWallpaperPath();
            for (const path of ws) {
                if (typeof path !== "string" || path === "")
                    continue;
                const name = String(path).split("/").pop() || path;
                const current = path === activePath;
                rows.push({
                    key: "wallpaper:" + path,
                    kind: "pick-wallpaper",
                    style: "wallpaper",
                    group: "Wallpaper",
                    glyph: "󰸉",
                    label: name,
                    value: current ? (override !== "" ? "Active" : "Default") : "",
                    trailing: current ? "check" : "",
                    checked: current,
                    active: current,
                    available: true,
                    path: path,
                    keywords: "wallpaper background image " + name
                });
            }
        } else if (root.settingsPicker === "dns") {
            const current = Services.Dns.provider || "DHCP";
            const presets = [
                {id: "DHCP", glyph: "󰒍", label: "Automatic", value: "From DHCP", keywords: "dhcp automatic network default"},
                {id: "Cloudflare", glyph: "󰖟", label: "Cloudflare", value: "1.1.1.1", keywords: "cloudflare 1.1.1.1 privacy"},
                {id: "Google", glyph: "󰇧", label: "Google", value: "8.8.8.8", keywords: "google 8.8.8.8"}
            ];
            for (const p of presets) {
                const isCurrent = current === p.id;
                rows.push({
                    key: "dns:" + p.id,
                    kind: "pick-dns",
                    style: "nav",
                    group: "DNS provider",
                    glyph: p.glyph,
                    label: p.label,
                    value: p.value,
                    trailing: isCurrent ? "check" : "",
                    checked: isCurrent,
                    active: isCurrent,
                    available: true,
                    provider: p.id,
                    keywords: "dns " + p.id.toLowerCase() + " " + p.keywords
                });
            }
            const customCurrent = current === "Custom";
            const customServers = Services.Dns.servers ?? [];
            let customValue = "Manual servers";
            if (customCurrent)
                customValue = customServers.length > 0 ? customServers.join(", ") : "Active";
            rows.push({
                key: "dns:Custom",
                kind: "pick-dns-custom",
                style: "nav",
                group: "DNS provider",
                glyph: "󰇖",
                label: "Custom",
                value: customValue,
                trailing: "chevron",
                active: customCurrent,
                available: true,
                provider: "Custom",
                keywords: "dns custom manual nameserver servers"
            });
        }
        return rows;
    }
    function powerPageRows(): var {
        return [
            {key: "power-off", kind: "power-off", style: "nav", group: "", glyph: "󰐥", label: "Power off", value: "s", trailing: "", available: true, keywords: "power off shutdown shut down"},
            {key: "power-reboot", kind: "power-reboot", style: "nav", group: "", glyph: "󰜉", label: "Reboot", value: "r", trailing: "", available: true, keywords: "reboot restart"},
            {key: "power-suspend", kind: "power-suspend", style: "nav", group: "", glyph: "󰤄", label: "Suspend", value: "u", trailing: "", available: true, keywords: "suspend sleep"},
            {key: "power-hibernate", kind: "power-hibernate", style: "nav", group: "", glyph: "󰋊", label: "Hibernate", value: "h", trailing: "", available: true, keywords: "hibernate"},
            {key: "power-lock", kind: "power-lock", style: "nav", group: "", glyph: "󰌾", label: "Lock", value: "l", trailing: "", available: true, keywords: "lock screen"},
            {key: "power-logout", kind: "power-logout", style: "nav", group: "", glyph: "󰍃", label: "Logout", value: "e", trailing: "", available: true, keywords: "logout log out sign out exit session"}
        ];
    }

    readonly property var pageRows: {
        if (root.page === "wifi")
            return root.wifiPageRows();
        if (root.page === "bluetooth")
            return root.btPageRows();
        if (root.page === "audio")
            return root.audioPageRows();
        if (root.page === "settings") {
            if (root.settingsPicker !== "")
                return root.settingsPickerRows();
            const rows = root.settingsPageRows();
            return root.searching ? rows : rows.filter(r => r.tab === root.settingsTab);
        }
        if (root.page === "power")
            return root.powerPageRows();
        if (root.page === "tray")
            return root.trayPageRows();
        return [];
    }
    readonly property var baseRows: root.page === "" ? root.mainRows : root.pageRows
    readonly property var focusRows: {
        if (!root.compactMode && root.tab !== 0)
            return [];
        const rows = root.baseRows.filter(r => r.available !== false);
        if (!root.searching)
            return rows;
        const q = root.searchQuery.trim().toLowerCase();
        if (q === "")
            return rows;
        return rows.filter(r => root.rowMatches(r, q));
    }
    readonly property var displayRows: {
        const out = [];
        const src = root.searching ? root.focusRows : root.baseRows;
        let lastGroup = "";
        for (const r of src) {
            if (!root.searching && r.kind === "mpris")
                continue;
            const g = String(r.group ?? "");
            if (g !== "" && g !== lastGroup)
                out.push({kind: "header", key: "hdr:" + g, label: g, group: g});
            lastGroup = g;
            out.push(r);
        }
        if (root.searching && root.focusRows.length === 0) {
            const q = root.searchQuery.trim();
            out.push({kind: "empty", key: "empty:search", label: q === "" ? "No controls" : 'No matches for "' + q + '"', available: false});
        }
        return out;
    }
    readonly property string selectedKey: {
        root.selectedIndex;
        const rows = root.focusRows;
        if (root.selectedIndex < 0 || root.selectedIndex >= rows.length)
            return "";
        return rows[root.selectedIndex]?.key ?? "";
    }
    readonly property var sections: {
        let s;
        if (!root.compactMode && root.tab === 1)
            s = [{kind: "notif", count: root.notifRows.length}];
        else if (!root.compactMode && root.tab === 2)
            s = [{kind: "calendar", count: 1}];
        else
            s = [{kind: "control", count: root.focusRows.length}];
        let start = 0;
        for (const e of s) {
            e.start = start;
            start += e.count;
        }
        return s;
    }
    onFocusRowsChanged: {
        if (root.visible)
            Qt.callLater(root.syncSectionSelection);
    }
    onSectionsChanged: {
        if (root.visible)
            Qt.callLater(root.syncSectionSelection);
    }

    function rowMatches(row: var, q: string): bool {
        const hay = (String(row.label ?? "") + " " + String(row.keywords ?? "") + " " + String(row.group ?? "")).toLowerCase();
        const tokens = q.split(/\s+/).filter(t => t !== "");
        for (const t of tokens) {
            if (hay.indexOf(t) < 0)
                return false;
        }
        return true;
    }
    function selectedRow(): var {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.focusRows.length)
            return null;
        return root.focusRows[root.selectedIndex] ?? null;
    }
    function selectedKind(): string {
        const row = root.selectedRow();
        if (row)
            return row.kind;
        for (const s of root.sections) {
            if (root.selectedIndex >= s.start && root.selectedIndex < s.start + s.count)
                return s.kind;
        }
        return "";
    }
    function sectionStart(kind: string): int {
        const s = root.sections.find(e => e.kind === kind);
        return s ? s.start : -1;
    }
    function itemCount(): int {
        const last = root.sections[root.sections.length - 1];
        return last.start + last.count;
    }
    function clampSelection(): void {
        selectedIndex = Services.Theme.clamp(selectedIndex, 0, Math.max(0, root.itemCount() - 1));
        root.clampAction();
    }
    function focusLastControl(): void {
        root.selectedIndex = Math.max(0, root.focusRows.length - 1);
        root.actionIndex = -1;
        root.clampSelection();
    }

    // Notification state
    function isGroupExpanded(key): bool {
        return root.expandedKeys.indexOf(key) >= 0;
    }
    function toggleGroup(key): void {
        root.expandedKeys = root.isGroupExpanded(key) ? root.expandedKeys.filter(k => k !== key) : [...root.expandedKeys, key];
    }
    function setGroupExpanded(key: string, expanded: bool): void {
        if (root.isGroupExpanded(key) === expanded)
            return;
        root.toggleGroup(key);
        root.syncSectionSelection();
    }
    readonly property var notifRows: {
        const rows = [];
        for (const g of Services.Notifs.groups) {
            rows.push({kind: "nheader", key: g.key, group: g});
            const expanded = root.isGroupExpanded(g.key);
            const items = expanded ? g.items : g.items.slice(0, 1);
            for (const e of items)
                rows.push({kind: "nitem", key: g.key, entry: e});
        }
        return rows;
    }
    function selectedNotifRow(): var {
        const i = root.selectedIndex - root.sectionStart("notif");
        if (i < 0 || i >= root.notifRows.length)
            return null;
        return root.notifRows[i];
    }
    function selectedEntry(): var {
        const row = root.selectedNotifRow();
        return row && row.kind === "nitem" ? row.entry : null;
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
    function captureAnchor(): void {
        if (root.displayArrange && root.selectedKind() !== "display-layout")
            root.cancelDisplayArrange();
        const row = root.selectedRow();
        if (row) {
            root.anchorKind = "control";
            root.anchorKey = row.key;
            root.anchorRowKind = "";
            root.anchorId = -1;
            root.anchorGroup = "";
            return;
        }
        if (root.compactMode) {
            root.anchorKind = "control";
            root.anchorKey = "";
            root.anchorRowKind = "";
            root.anchorId = -1;
            root.anchorGroup = "";
            return;
        }
        const kind = root.selectedKind();
        root.anchorKind = kind;
        root.anchorKey = "";
        if (kind === "notif") {
            const nrow = root.selectedNotifRow();
            root.anchorRowKind = nrow ? nrow.kind : "";
            if (nrow && nrow.kind === "nitem") {
                root.anchorId = nrow.entry?.id ?? -1;
                root.anchorGroup = nrow.key;
            } else if (nrow) {
                root.anchorId = -1;
                root.anchorGroup = nrow.key;
            } else {
                root.anchorId = -1;
                root.anchorGroup = "";
            }
        } else {
            root.anchorRowKind = "";
            root.anchorId = -1;
            root.anchorGroup = "";
        }
    }
    function syncSectionSelection(): void {
        if (!root.visible)
            return;
        if (root.mprisCol > root.mprisMaxCol())
            root.mprisCol = root.mprisMaxCol();
        if (root.searching) {
            let idx = -1;
            if (root.anchorKey !== "")
                idx = root.focusRows.findIndex(r => r.key === root.anchorKey);
            if (idx < 0 && root.focusRows.length > 0)
                idx = 0;
            root.selectedIndex = Math.max(0, idx);
            root.revealSelection();
            root.captureAnchor();
            return;
        }
        const kind = root.anchorKind;
        if (kind === "control") {
            let idx = -1;
            if (root.anchorKey !== "")
                idx = root.focusRows.findIndex(r => r.key === root.anchorKey);
            if (idx >= 0) {
                root.selectedIndex = idx;
            } else if (root.anchorKey === "" && root.focusRows.length > 0) {
                root.selectedIndex = 0;
            } else if (root.focusRows.length > 0) {
                root.selectedIndex = Services.Theme.clamp(root.selectedIndex, 0, root.focusRows.length - 1);
            } else {
                root.selectedIndex = 0;
            }
            root.revealSelection();
            root.captureAnchor();
            return;
        }
        if (kind === "notif") {
            if (root.compactMode) {
                root.anchorKind = "control";
                root.anchorKey = "";
                root.syncSectionSelection();
                return;
            }
            const rows = root.notifRows;
            let idx = -1;
            if (root.anchorId >= 0)
                idx = rows.findIndex(r => r.kind === "nitem" && r.entry && r.entry.id === root.anchorId);
            if (idx < 0 && root.anchorGroup !== "")
                idx = rows.findIndex(r => r.kind === "nheader" && r.key === root.anchorGroup);
            actionIndex = -1;
            if (idx >= 0) {
                root.selectedIndex = root.sectionStart("notif") + idx;
                root.revealAt(idx);
            } else if (root.hasNotifications) {
                root.selectedIndex = root.sectionStart("notif");
            } else {
                root.focusLastControl();
            }
            root.clampSelection();
        } else if (kind === "calendar") {
            const start = root.sectionStart("calendar");
            if (start >= 0)
                root.selectedIndex = start;
            else
                root.focusLastControl();
            root.clampSelection();
        } else {
            root.selectedIndex = 0;
            root.clampSelection();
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
        if (kind === "notif") {
            root.revealAt(root.selectedIndex - root.sectionStart("notif"));
            return;
        }
        root.revealSelectedControl();
    }
    function revealSelectedControl(): void {
        const key = root.selectedKey;
        if (key === "")
            return;
        if (key === "mpris" && pinnedMprisRow.visible) {
            root.revealControlItem(pinnedMprisRow);
            return;
        }
        for (let i = 0; i < listRepeater.count; i++) {
            const item = listRepeater.itemAt(i);
            if (item && item.row && item.row.key === key) {
                root.revealControlItem(item);
                return;
            }
        }
    }
    function revealControlItem(item): void {
        if (!item || !root.visible || !listFlick)
            return;
        const viewH = listFlick.height;
        if (viewH <= 0)
            return;
        let top = 0;
        let node = item;
        while (node && node !== listColumn) {
            top += node.y;
            node = node.parent;
        }
        const h = item.height;
        let y = listFlick.contentY;
        if (h > viewH)
            y = top;
        else if (top < y)
            y = top;
        else if (top + h > y + viewH)
            y = top + h - viewH;
        const maxY = Math.max(0, listColumn.implicitHeight - viewH);
        listFlick.contentY = Services.Theme.clamp(y, 0, maxY);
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
    function moveNotifRow(index: int): void {
        const rows = root.notifRows;
        const start = root.sectionStart("notif");
        if (start < 0 || rows.length === 0)
            return;
        const target = Services.Theme.clamp(index, 0, rows.length - 1);
        root.actionIndex = -1;
        root.selectedIndex = start + target;
        root.revealAt(target);
        root.captureAnchor();
    }
    function focusNewestNotification(): void {
        root.moveNotifRow(1);
    }
    function visibleNotifRows(): int {
        const rows = root.notifRows;
        const top = notifList.contentY;
        const bottom = top + notifList.height;
        let count = 0;
        for (let i = 0; i < rows.length; i++) {
            const item = notifList.itemAtIndex(i);
            if (item === null)
                continue;
            if (item.y + item.height > top && item.y < bottom)
                count += 1;
        }
        return Math.max(1, count);
    }
    function stepPage(dir: int): void {
        if (root.selectedKind() === "notif") {
            const current = root.selectedIndex - root.sectionStart("notif");
            root.moveNotifRow(current + dir * root.visibleNotifRows());
            return;
        }
        if (!root.selectedRow())
            return;
        const perPage = Math.max(1, Math.floor(root.controlListHeight / Services.Theme.rowHeight));
        const target = Services.Theme.clamp(root.selectedIndex + dir * perPage, 0, root.focusRows.length - 1);
        root.selectIndex(target);
    }
    function goListStart(): void {
        if (root.selectedKind() === "notif") {
            root.moveNotifRow(0);
            return;
        }
        if (root.focusRows.length > 0)
            root.selectIndex(0);
    }
    function goListEnd(): void {
        if (root.selectedKind() === "notif") {
            root.moveNotifRow(root.notifRows.length - 1);
            return;
        }
        if (root.focusRows.length > 0)
            root.selectIndex(root.focusRows.length - 1);
    }

    // Search
    function beginSearch(): void {
        if (root.searching || root.inAuth)
            return;
        root.cancelDisplayArrange();
        let cur = null;
        if (root.page === "" && root.tab !== 0) {
            root.tab = 0;
            root.selectedIndex = 0;
            root.anchorKind = "control";
            root.anchorKey = "";
            cur = null;
        } else {
            cur = root.selectedRow();
        }
        root.savedSearchKey = cur ? cur.key : "";
        root.searching = true;
        root.searchQuery = "";
        root.anchorKind = "control";
        root.anchorKey = cur ? cur.key : "";
        root.actionIndex = -1;
        Qt.callLater(function() {
            if (!root.visible || !root.searching)
                return;
            root.syncSectionSelection();
            searchField.forceFocus();
        });
    }
    function setSearchQuery(text: string): void {
        const s = String(text ?? "").slice(0, 256);
        if (root.searchQuery === s)
            return;
        root.searchQuery = s;
    }
    function endSearch(restoreKey): void {
        if (!root.searching)
            return;
        const key = typeof restoreKey === "string" ? restoreKey : root.savedSearchKey;
        root.searching = false;
        root.searchQuery = "";
        root.savedSearchKey = "";
        searchField.releaseFocus();
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = key;
        root.syncSectionSelection();
        Qt.callLater(function() {
            if (root.visible && !root.searching)
                root.syncSectionSelection();
        });
    }

    // Pages
    function openPage(name: string, targetKey: string, returnKey: string, dismissOnEscape): void {
        if (root.page === name) {
            if (dismissOnEscape === true)
                root.pageDismissOnEscape = true;
            return;
        }
        root.cancelDisplayArrange();
        root.resetTrayState();
        if (root.inAuth)
            root.cancelAuth();
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            searchField.releaseFocus();
        }
        root.savedSearchKey = "";
        const from = root.selectedRow();
        root.pageReturnKey = returnKey !== "" ? returnKey : (from ? from.key : "");
        root.actionIndex = -1;
        if (root.page === "wifi")
            root.closeWifiPage();
        else if (root.page === "bluetooth")
            root.closeBtPage();
        root.tab = 0;
        root.resetDnsCustom();
        if (name === "settings") {
            root.settingsTab = 0;
            root.settingsPicker = "";
            root.settingsPickerReturnKey = "";
        }
        root.page = name;
        root.pageDismissOnEscape = dismissOnEscape === true;
        root.anchorKind = "control";
        root.anchorKey = targetKey;
        if (name === "wifi")
            root.openWifiPage();
        else if (name === "bluetooth")
            root.openBtPage();
        else if (name === "settings")
            root.openSettingsPage();
        else if (name === "power")
            root.openPowerPage();
        root.syncSectionSelection();
        Qt.callLater(function() {
            if (root.visible && root.page === name)
                root.syncSectionSelection();
        });
    }
    function exitPage(returnKey): void {
        if (root.page === "")
            return;
        root.cancelDisplayArrange();
        root.resetTrayState();
        if (root.inAuth)
            root.cancelAuth();
        const leaving = root.page;
        if (leaving === "wifi")
            root.closeWifiPage();
        else if (leaving === "bluetooth")
            root.closeBtPage();
        const key = typeof returnKey === "string" && returnKey !== "" ? returnKey : root.pageReturnKey;
        root.page = "";
        root.pageDismissOnEscape = false;
        root.tab = 0;
        root.settingsPicker = "";
        root.settingsPickerReturnKey = "";
        root.resetDnsCustom();
        root.pageReturnKey = "";
        root.searching = false;
        root.searchQuery = "";
        searchField.releaseFocus();
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = key;
        root.syncSectionSelection();
        Qt.callLater(function() {
            if (root.visible && root.page === "")
                root.syncSectionSelection();
        });
    }
    function backFromPage(): void {
        if (root.inAuth)
            root.cancelAuth();
        else if (root.dnsCustomVisible)
            root.closeDnsCustom();
        else if (root.displayArrange)
            root.cancelDisplayArrange();
        else if (root.page === "settings" && root.settingsPicker !== "")
            root.closeSettingsPicker();
        else if (root.page === "tray" && root.trayBack())
            return;
        else if (root.pageDismissOnEscape)
            root.close();
        else
            root.exitPage();
    }
    function resetDnsCustom(): void {
        root.dnsCustomVisible = false;
        root.dnsCustomError = "";
    }
    function openDnsCustom(): void {
        if (root.page !== "settings" || root.settingsPicker !== "dns")
            return;
        root.dnsCustomVisible = true;
        root.dnsCustomError = "";
        Services.Dns.clearError();
        const current = Services.Dns.provider === "Custom" ? (Services.Dns.servers ?? []) : [];
        dnsField.text = current.join(" ");
        root.actionIndex = -1;
        Qt.callLater(function() {
            if (root.dnsCustomVisible) {
                dnsField.forceActiveFocus();
                dnsField.selectAll();
            }
        });
    }
    function closeDnsCustom(): void {
        if (!root.dnsCustomVisible)
            return;
        root.resetDnsCustom();
        dnsField.text = "";
        dnsField.focus = false;
        root.actionIndex = -1;
        Qt.callLater(function() {
            if (root.visible && root.page === "settings" && root.settingsPicker === "dns")
                root.syncSectionSelection();
        });
    }
    function submitDnsCustom(): void {
        if (!root.dnsCustomVisible || Services.Dns.busy)
            return;
        const raw = String(dnsField.text ?? "").trim();
        if (raw === "") {
            root.dnsCustomError = "Enter at least one DNS server";
            dnsField.forceActiveFocus();
            return;
        }
        const servers = raw.split(/[\s,]+/).filter(s => s !== "");
        Services.Dns.setProvider("Custom", servers, function(ok, msg) {
            if (!ok) {
                root.dnsCustomError = msg;
                if (root.dnsCustomVisible)
                    dnsField.forceActiveFocus();
                return;
            }
            root.closeDnsCustom();
            root.closeSettingsPicker("set-dns");
        });
    }
    function togglePageEnabled(): void {
        if (root.page === "wifi")
            root.toggleWifiEnabled();
        else if (root.page === "bluetooth")
            root.toggleBtEnabled();
    }
    function scanPage(): void {
        if (root.page === "wifi")
            root.scanWifi();
        else if (root.page === "bluetooth")
            root.toggleBtScan();
    }
    function pickTab(index: int): void {
        if (root.textEntryActive)
            return;
        if (root.page === "settings" && !root.searching && root.settingsPicker === "") {
            root.setSettingsTab(index);
            return;
        }
        if (root.page === "" && !root.searching)
            root.setControlTab(index);
    }
    function setControlTab(index: int): void {
        if (root.page !== "" || root.searching)
            return;
        if (root.tab === index)
            return;
        if (root.tab === 0) {
            const row = root.selectedRow();
            if (row)
                root.controlRememberKey = row.key;
        }
        root.resetTrayState();
        root.actionIndex = -1;
        root.tab = index;
        root.selectedIndex = 0;
        if (index === 0) {
            root.anchorKind = "control";
            root.anchorKey = root.controlRememberKey;
            root.syncSectionSelection();
        } else if (index === 1) {
            root.anchorKind = "notif";
            root.anchorRowKind = "";
            root.anchorId = -1;
            root.anchorGroup = "";
            root.syncSectionSelection();
            if (root.hasNotifications)
                root.revealAt(0);
            else
                root.selectedIndex = 0;
        } else {
            root.anchorKind = "calendar";
            root.anchorKey = "";
            root.syncSectionSelection();
        }
        root.captureAnchor();
    }
    function setSettingsTab(index: int): void {
        if (root.page !== "settings" || root.searching || root.settingsPicker !== "")
            return;
        if (root.settingsTab === index)
            return;
        root.cancelDisplayArrange();
        root.settingsTab = index;
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = "";
        root.selectedIndex = 0;
        if (index === 0)
            Services.Settings.refreshWallpapers(false);
        else if (index === 1) {
            Services.Power.refreshAsus();
            Services.Dns.refresh();
        } else if (index === 2)
            Services.Monitors.refreshMonitors(false);
        root.syncSectionSelection();
    }
    function openSettingsPicker(kind: string): void {
        if (root.page !== "settings")
            return;
        if (kind === "wallpaper" && (Services.Settings.wallpapers ?? []).length === 0)
            return;
        root.cancelDisplayArrange();
        let target = "";
        let returnKey = "";
        if (kind === "palette") {
            target = "palette:" + Services.Theme.activeScheme;
            returnKey = "set-palette";
        } else if (kind === "wallpaper") {
            target = "wallpaper:" + root.effectiveWallpaperPath();
            returnKey = "set-wallpaper";
        } else if (kind === "dns") {
            Services.Dns.clearError();
            Services.Dns.refresh();
            target = "dns:" + (Services.Dns.provider || "DHCP");
            returnKey = "set-dns";
        } else {
            return;
        }
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            root.savedSearchKey = "";
            searchField.releaseFocus();
        }
        root.resetDnsCustom();
        root.settingsTab = kind === "dns" ? 1 : 0;
        root.settingsPickerReturnKey = returnKey;
        root.settingsPicker = kind;
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = target;
        root.selectedIndex = 0;
        root.syncSectionSelection();
        Qt.callLater(function() {
            if (root.visible && root.page === "settings" && root.settingsPicker === kind)
                root.syncSectionSelection();
        });
    }
    function closeSettingsPicker(returnKey): void {
        if (root.settingsPicker === "")
            return;
        if (root.dnsCustomVisible)
            root.closeDnsCustom();
        const key = typeof returnKey === "string" ? returnKey : root.settingsPickerReturnKey;
        root.settingsPicker = "";
        root.settingsPickerReturnKey = "";
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            root.savedSearchKey = "";
            searchField.releaseFocus();
        }
        root.actionIndex = -1;
        root.anchorKind = "control";
        root.anchorKey = key;
        root.selectedIndex = 0;
        root.syncSectionSelection();
        Qt.callLater(function() {
            if (root.visible && root.page === "settings" && root.settingsPicker === "")
                root.syncSectionSelection();
        });
    }
    function clearNotifications(): void {
        root.actionIndex = -1;
        Services.Notifs.clearAll();
        root.selectedIndex = 0;
        root.clampSelection();
        root.captureAnchor();
    }
    function setOpenPage(kind: string): void {
        root.pendingPage = kind;
    }
    function openSettingsPage(): void {
        Services.Settings.refreshWallpapers(false);
        Services.Power.refreshAsus();
        Services.Monitors.refreshMonitors(false);
        Services.Dns.refresh();
    }
    function openPowerPage(): void {
        Services.Power.refreshInhibitors();
    }
    function execPower(cmd: var): void {
        if (Array.isArray(cmd) && cmd[0] === "systemctl" && !Services.Power.hasLogind) {
            root.bar.popupManager.closePopups();
            Services.Notifs.notify({app: "power", summary: "Power action unavailable", body: "systemctl not found", timeout: Services.Theme.osdTimeout});
            return;
        }
        root.bar.popupManager.closePopups();
        Quickshell.execDetached(cmd);
    }
    function powerOff(): void {
        root.execPower(["systemctl", "poweroff", "-i"]);
    }
    function reboot(): void {
        root.execPower(["systemctl", "reboot", "-i"]);
    }
    function suspend(): void {
        root.bar.requestPowerAction("suspend");
    }
    function hibernate(): void {
        root.bar.requestPowerAction("hibernate");
    }
    function powerLock(): void {
        root.bar.lockScreen();
    }
    function logout(): void {
        root.execPower(["hyprctl", "dispatch", "hl.dsp.exit()"]);
    }
    function selectIndex(i: int): void {
        if (selectedIndex === i && actionIndex === -1)
            return;
        selectedIndex = i;
        actionIndex = -1;
        root.clampSelection();
        root.revealSelection();
    }
    function selectControlKey(key: string): void {
        const idx = root.focusRows.findIndex(r => r.key === key);
        if (idx < 0)
            return;
        root.selectedIndex = idx;
        root.actionIndex = -1;
        root.captureAnchor();
        root.clampSelection();
        root.revealSelection();
    }


    // Paging, adjusting and activation
    function cycleProfile(dir: int): void {
        if (Services.Power.asusAvailable) {
            Services.Power.cycleAsusProfile(dir >= 0 ? 1 : -1);
            return;
        }
        if (!Services.Power.profilesAvailable)
            return;
        const order = Services.Power.cycleProfiles;
        if (!order || order.length === 0)
            return;
        let i = order.indexOf(Services.Power.profileName);
        if (i < 0)
            i = 0;
        const step = dir >= 0 ? 1 : order.length - 1;
        Services.Power.setProfileByName(order[(i + step) % order.length], false);
    }
    function setToggleValue(kind: string, on: bool): void {
        if (kind === "caffeine") {
            if (Services.Modes.caffeineActive !== on)
                Services.Modes.toggleCaffeine();
        } else if (kind === "dnd") {
            if (Services.Modes.dndActive !== on)
                Services.Modes.toggleDnd();
        } else if (kind === "bluelight") {
            if (Services.Modes.bluelightActive !== on)
                Services.Modes.setBluelight(on);
        } else if (kind === "recording") {
            const recorder = root.bar?.recorderTool;
            if (recorder && on !== recorder.recording)
                root.toggleRecording(recorder);
        } else if (kind === "set-natural-scroll") {
            if (Services.Settings.naturalScroll !== on)
                Services.Settings.setNaturalScroll(on);
        }
    }
    function toggleRecording(recorder): void {
        if (!recorder || recorder.stopping)
            return;
        if (recorder.recording) {
            recorder.stop();
            return;
        }
        if (root.visible)
            root.close();
        recorder.startDeferred(Services.Settings.recordAudio);
    }
    function adjustRow(row: var, dir: int): void {
        if (!row)
            return;
        switch (row.kind) {
        case "brightness": {
            const next = Services.Theme.clamp(Services.Media.brightness + dir * Services.Theme.brightnessStep, 0, 100);
            Services.Media.setBrightness(next, true);
            break;
        }
        case "volume":
            Services.Media.adjustVolume(dir * Services.Theme.volumeStep);
            break;
        case "caffeine":
        case "dnd":
        case "bluelight":
        case "recording":
            root.setToggleValue(row.kind, dir > 0);
            break;
        case "profile":
            root.cycleProfile(dir);
            break;
        case "wifi-toggle":
            root.setWifiEnabled(dir > 0);
            break;
        case "bt-toggle":
            root.setBtEnabled(dir > 0);
            break;
        case "set-natural-scroll":
            root.setToggleValue("set-natural-scroll", dir > 0);
            break;
        case "set-lid":
            Services.Settings.setLidCloseAction(root.cycleChoiceOption(Services.Power.lidOptions, Services.Settings.lidCloseAction, dir));
            break;
        case "set-battery-profile":
            Services.Settings.setPowerProfileOnBattery(root.cycleChoiceOption(Services.Power.profileOptions, Services.Settings.powerProfileOnBattery, dir));
            break;
        case "set-main-display":
            root.cycleMainDisplay(dir);
            break;
        case "set-display-mode":
            root.cycleDisplayMode(dir);
            break;
        case "mon-enabled":
            root.toggleMonitorEnabled(row.monitor);
            break;
        case "mon-scale":
            root.beginMonitorChange();
            Services.Monitors.cycleValidScale(row.monitor, dir);
            break;
        case "mon-resolution":
            root.beginMonitorChange();
            Services.Monitors.cycleMonitorResolution(row.monitor, dir);
            break;
        case "set-sensitivity":
        case "set-touch-scroll":
        case "set-dim":
        case "set-lock":
        case "set-screen-off":
        case "set-suspend":
        case "set-charge-limit":
        case "set-low-battery":
        case "set-critical-battery": {
            const min = Number(row.minValue ?? 0);
            const max = Number(row.maxValue ?? 1);
            const step = Number(row.stepValue ?? 0.05 * (max - min));
            const current = Number(row.rawValue ?? min);
            root.setLevelValueByKey(row.key, Services.Theme.clamp(current + dir * step, min, max));
            break;
        }
        case "audio-out-volume":
        case "audio-in-volume":
        case "audio-stream": {
            const next = Services.Theme.clamp(Number(row.rawValue ?? 0) + dir * Services.Theme.volumeStep, 0, Services.Theme.volumeMax);
            root.setLevelValueByKey(row.key, next);
            break;
        }
        }
    }
    function setLevelValueByKey(key: string, value: real): void {
        const row = root.focusRows.find(r => r.key === key);
        if (!row || !isFinite(value))
            return;
        if (row.kind === "brightness") {
            Services.Media.setBrightness(Services.Theme.clamp(value, 0, 100), true);
        } else if (row.kind === "volume" || row.kind === "audio-out-volume") {
            const audio = root.audioSink?.audio;
            if (audio)
                audio.volume = Services.Theme.clamp(value, 0, Services.Theme.volumeMax);
        } else if (row.kind === "audio-in-volume") {
            const audio = root.micSource?.audio;
            if (audio)
                audio.volume = Services.Theme.clamp(value, 0, Services.Theme.volumeMax);
        } else if (row.kind === "audio-stream" && row.node) {
            Services.Media.setStreamVolume(row.node, value);
        } else if (row.kind === "set-sensitivity") {
            Services.Settings.setSensitivity(value);
        } else if (row.kind === "set-touch-scroll") {
            Services.Settings.setTouchScroll(value);
        } else if (row.kind === "set-dim") {
            Services.Settings.setDimTimeout(Math.round(value * 2) * 30);
        } else if (row.kind === "set-lock") {
            Services.Settings.setLockTimeout(Math.round(value) * 60);
        } else if (row.kind === "set-screen-off") {
            Services.Settings.setScreenOffTimeout(Math.round(value) * 60);
        } else if (row.kind === "set-suspend") {
            Services.Settings.setSuspendTimeout(Math.round(value / 5) * 300);
        } else if (row.kind === "set-charge-limit") {
            Services.Power.setAsusChargeLimit(Math.round(value / 5) * 5);
        } else if (row.kind === "set-low-battery") {
            Services.Settings.setLowBatteryPct(Math.round(value / 5) * 5);
        } else if (row.kind === "set-critical-battery") {
            Services.Settings.setCriticalBatteryPct(Math.round(value / 2) * 2);
        } else if (row.kind === "mon-scale") {
            root.beginMonitorChange();
            Services.Monitors.setMonitorScale(row.monitor, Math.round(value * 20) / 20);
        }
    }
    function toggleLevelMuteByKey(key: string): void {
        const row = root.focusRows.find(r => r.key === key);
        if (!row)
            return;
        if (row.kind === "volume" || row.kind === "audio-out-volume") {
            root.toggleVolumeMute();
        } else if (row.kind === "audio-in-volume") {
            root.toggleMicMute();
        } else if (row.kind === "audio-stream" && row.node) {
            Services.Media.toggleStreamMute(row.node);
        }
    }
    function toggleVolumeMute(): void {
        if (root.page === "audio") {
            const row = root.selectedRow();
            if (row && row.kind === "audio-stream" && row.node) {
                Services.Media.toggleStreamMute(row.node);
                return;
            }
            if (row && row.kind === "audio-in-volume") {
                root.toggleMicMute();
                return;
            }
        }
        const audio = root.audioSink?.audio;
        if (audio)
            audio.muted = !audio.muted;
    }
    function toggleMicMute(): void {
        const audio = root.micSource?.audio;
        if (audio)
            audio.muted = !audio.muted;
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
        } else {
            Services.Media.mediaToggle(player);
        }
    }
    function activateControlKey(key: string): void {
        const idx = root.focusRows.findIndex(r => r.key === key);
        if (idx < 0)
            return;
        root.selectControlKey(key);
        const row = root.focusRows[idx];
        if (row)
            root.activateRow(row);
    }
    function activateRow(row: var): void {
        if (!row || row.available === false)
            return;
        switch (row.kind) {
        case "brightness":
            return;
        case "volume":
            root.openPage("audio", "audio-out-volume", "volume");
            return;
        case "mpris":
            root.activateMpris(root.mprisCol);
            return;
        case "wifi":
            root.openPage("wifi", "", "wifi");
            return;
        case "bluetooth":
            root.openPage("bluetooth", "", "bluetooth");
            return;
        case "microphone":
            root.openPage("audio", "audio-in-volume", "microphone");
            return;
        case "caffeine":
            Services.Modes.toggleCaffeine();
            return;
        case "dnd":
            Services.Modes.toggleDnd();
            return;
        case "bluelight":
            Services.Modes.toggleBluelight();
            return;
        case "recording":
            root.toggleRecording(root.bar?.recorderTool);
            return;
        case "profile":
            root.cycleProfile(1);
            return;
        case "settings":
            root.openPage("settings", "", "settings");
            return;
        case "power":
            root.openPage("power", "", "power");
            return;
        case "tray":
            root.openPage("tray", "", "tray");
            return;
        case "tray-app":
        case "tray-menu-entry":
            if (root.page === "tray")
                root.trayActivateRow(row);
            return;
        case "wifi-toggle":
            root.toggleWifiEnabled();
            return;
        case "wifi-scan":
            root.scanWifi();
            return;
        case "wifi-network":
            root.activateNetwork(row.network);
            return;
        case "bt-toggle":
            root.toggleBtEnabled();
            return;
        case "bt-scan":
            root.toggleBtScan();
            return;
        case "bt-device":
            root.activateBtDevice(row.device);
            return;
        case "audio-out-volume":
            root.toggleVolumeMute();
            return;
        case "audio-in-volume":
            root.toggleMicMute();
            return;
        case "audio-sink":
            Services.Media.setSink(row.node);
            return;
        case "audio-source":
            Services.Media.setSource(row.node);
            return;
        case "audio-stream":
            Services.Media.toggleStreamMute(row.node);
            return;
        case "set-palette":
            root.openSettingsPicker("palette");
            return;
        case "set-wallpaper":
            root.openSettingsPicker("wallpaper");
            return;
        case "set-dns":
            root.openSettingsPicker("dns");
            return;
        case "pick-dns":
            if (row.provider === Services.Dns.provider) {
                root.closeSettingsPicker("set-dns");
                return;
            }
            if (Services.Dns.busy)
                return;
            Services.Dns.setProvider(row.provider, [], function(ok, msg) {
                if (ok)
                    root.closeSettingsPicker("set-dns");
            });
            return;
        case "pick-dns-custom":
            root.openDnsCustom();
            return;
        case "pick-palette":
            if (row.paletteId && row.paletteId !== Services.Theme.activeScheme)
                Services.Theme.applyScheme(row.paletteId);
            root.closeSettingsPicker("set-palette");
            return;
        case "pick-wallpaper":
            if (row.path && row.path !== root.effectiveWallpaperPath())
                Services.Settings.setWallpaper(row.path);
            root.closeSettingsPicker("set-wallpaper");
            return;
        case "set-natural-scroll":
            Services.Settings.setNaturalScroll(!Services.Settings.naturalScroll);
            return;
        case "set-lid":
            Services.Settings.setLidCloseAction(root.cycleChoiceOption(Services.Power.lidOptions, Services.Settings.lidCloseAction, 1));
            return;
        case "set-battery-profile":
            Services.Settings.setPowerProfileOnBattery(root.cycleChoiceOption(Services.Power.profileOptions, Services.Settings.powerProfileOnBattery, 1));
            return;
        case "set-main-display":
            root.cycleMainDisplay(1);
            return;
        case "set-display-mode":
            root.cycleDisplayMode(1);
            return;
        case "display-layout":
            if (root.displayArrange)
                root.commitDisplayArrange();
            else
                root.beginDisplayArrange("");
            return;
        case "mon-enabled":
            root.toggleMonitorEnabled(row.monitor);
            return;
        case "mon-resolution":
            root.beginMonitorChange();
            Services.Monitors.cycleMonitorResolution(row.monitor, 1);
            return;
        case "power-off":
            root.powerOff();
            return;
        case "power-reboot":
            root.reboot();
            return;
        case "power-suspend":
            root.suspend();
            return;
        case "power-hibernate":
            root.hibernate();
            return;
        case "power-lock":
            root.powerLock();
            return;
        case "power-logout":
            root.logout();
            return;
        }
    }
    function adjustSelected(dir: int): void {
        const kind = root.selectedKind();
        if (root.displayArrange && kind === "display-layout") {
            root.shiftDisplayArrange(dir, "row");
            return;
        }
        if (kind === "calendar") {
            calendarCard?.moveSelection(dir);
            return;
        }
        if (kind === "notif") {
            root.adjustNotif(dir);
            return;
        }
        if (root.page === "tray") {
            if (dir < 0) {
                if (root.trayBack())
                    return;
                root.exitPage("tray");
                return;
            }
            root.trayForward();
            return;
        }
        if (kind === "mpris") {
            root.mprisCol = Services.Theme.clamp(root.mprisCol + dir, 0, root.mprisMaxCol());
            return;
        }
        const row = root.selectedRow();
        if (!row)
            return;
        if (dir > 0 && row.trailing === "chevron") {
            root.activateRow(row);
            return;
        }
        root.adjustRow(row, dir);
    }
    function mprisMaxCol(): int {
        return root.playerCount > 1 ? 3 : 2;
    }
    function stepSelection(dir: int): void {
        actionIndex = -1;
        selectedIndex += dir;
        root.clampSelection();
        root.revealSelection();
    }
    function sectionStops(): var {
        const stops = [];
        if (!root.compactMode && root.tab === 1) {
            const s = root.sectionStart("notif");
            if (s >= 0) {
                for (let i = 0; i < root.notifRows.length; i++) {
                    if (root.notifRows[i].kind === "nheader")
                        stops.push(s + i);
                }
            }
            return stops;
        }
        if (!root.compactMode && root.tab === 2) {
            const cal = root.sectionStart("calendar");
            if (cal >= 0)
                stops.push(cal);
            return stops;
        }
        let lastGroup = null;
        for (let i = 0; i < root.focusRows.length; i++) {
            const g = String(root.focusRows[i].group ?? "");
            if (i === 0 || g !== lastGroup)
                stops.push(i);
            lastGroup = g;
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
        if (root.selectedKind() === "notif") {
            if (root.notifRows.length > 0)
                root.moveNotifRow(0);
            return;
        }
        if (root.focusRows.length > 0)
            root.selectIndex(0);
    }
    function goLastSection(): void {
        if (root.selectedKind() === "notif") {
            if (root.notifRows.length > 0)
                root.moveNotifRow(root.notifRows.length - 1);
            return;
        }
        if (root.focusRows.length > 0)
            root.selectIndex(root.focusRows.length - 1);
    }
    function stepVertical(dir: int): void {
        actionIndex = -1;
        if (root.displayArrange && root.selectedKind() === "display-layout") {
            root.shiftDisplayArrange(dir, "column");
            return;
        }
        if (root.selectedKind() === "calendar") {
            calendarCard?.moveSelection(dir * 7);
            return;
        }
        root.stepSelection(dir);
    }

    // Notifications navigation helpers
    function adjustNotif(dir: int): void {
        const row = root.selectedNotifRow();
        if (!row)
            return;
        if (row.kind === "nitem") {
            root.moveAction(dir);
            return;
        }
        const expanded = root.isGroupExpanded(row.key);
        if ((row.group?.items.length ?? 0) <= 1)
            return;
        if (dir > 0 && !expanded)
            root.setGroupExpanded(row.key, true);
        else if (dir < 0 && expanded)
            root.setGroupExpanded(row.key, false);
    }
    function moveAction(dir: int): void {
        const count = root.actionCount();
        if (count === 0)
            return;
        if (dir > 0)
            actionIndex = Services.Theme.clamp(actionIndex + 1, 0, count - 1);
        else
            actionIndex = Services.Theme.clamp(actionIndex - 1, -1, count - 1);
    }
    function focusNext(): void {
        if (root.displayArrange && root.selectedKind() === "display-layout") {
            root.cycleDisplayArrangeName(1);
            return;
        }
        const kind = root.selectedKind();
        if (kind === "notif") {
            const count = root.actionCount();
            if (count > 0) {
                if (actionIndex === -1) {
                    actionIndex = 0;
                    return;
                }
                if (actionIndex < count - 1) {
                    actionIndex += 1;
                    return;
                }
                actionIndex = -1;
            }
        }
        root.stepSelection(1);
    }
    function focusPrev(): void {
        if (root.displayArrange && root.selectedKind() === "display-layout") {
            root.cycleDisplayArrangeName(-1);
            return;
        }
        if (root.selectedKind() === "notif" && actionIndex >= 0) {
            actionIndex -= 1;
            return;
        }
        root.stepSelection(-1);
        if (root.selectedKind() === "notif") {
            const count = root.actionCount();
            if (count > 0)
                root.actionIndex = count - 1;
        }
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
        bar.popupManager.closePopups();
    }
    function dismissSelected(): void {
        if (root.page === "wifi") {
            const wifiRow = root.selectedRow();
            if (wifiRow && wifiRow.kind === "wifi-network")
                root.forgetWifi(wifiRow.network);
            return;
        }
        if (root.page === "bluetooth") {
            const btRow = root.selectedRow();
            if (btRow && btRow.kind === "bt-device")
                root.forgetBt(btRow.device);
            return;
        }
        if (root.selectedKind() !== "notif")
            return;
        const row = root.selectedNotifRow();
        if (!row || (row.kind !== "nitem" && row.kind !== "nheader"))
            return;
        const rowIndex = root.selectedIndex - root.sectionStart("notif");
        root.actionIndex = -1;
        if (row.kind === "nitem")
            Services.Notifs.closeEntry(row.entry);
        else
            Services.Notifs.closeGroup(row.key);
        const rows = root.notifRows;
        if (rows.length === 0) {
            root.clampSelection();
            return;
        }
        let target = Math.min(rowIndex, rows.length - 1);
        if (row.kind === "nheader" && rowIndex >= rows.length) {
            for (let i = rows.length - 1; i >= 0; i--) {
                if (rows[i].kind === "nheader") {
                    target = i;
                    break;
                }
            }
        }
        root.moveNotifRow(target);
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
        bar.popupManager.closePopups();
    }
    function activateSelected(): void {
        const kind = root.selectedKind();
        if (kind === "calendar") {
            calendarCard?.openSelected();
            return;
        }
        if (kind === "notif") {
            if (actionIndex >= 0) {
                root.activateActionAt(actionIndex);
                return;
            }
            const row = root.selectedNotifRow();
            if (row && row.kind === "nheader") {
                root.setGroupExpanded(row.key, !root.isGroupExpanded(row.key));
                return;
            }
            root.activateDefaultAction();
            return;
        }
        const row = root.selectedRow();
        if (row)
            root.activateRow(row);
    }
    function handleEscape(): void {
        const now = Date.now();
        if (now - root.lastEscapeAt < 200)
            return;
        root.lastEscapeAt = now;
        if (root.searching) {
            root.endSearch();
            return;
        }
        if (root.inAuth) {
            root.cancelAuth();
            return;
        }
        if (root.displayArrange) {
            root.cancelDisplayArrange();
            return;
        }
        if (root.dnsCustomVisible) {
            root.closeDnsCustom();
            return;
        }
        if (root.page === "settings" && root.settingsPicker !== "") {
            root.closeSettingsPicker();
            return;
        }
        if (root.page === "tray" && root.trayBack())
            return;
        if (root.page !== "") {
            if (root.pageDismissOnEscape)
                root.close();
            else
                root.exitPage();
            return;
        }
        if (root.selectedKind() === "notif" && root.actionIndex >= 0) {
            root.actionIndex = -1;
            return;
        }
        root.close();
    }
    function cancelOrClose(): void {
        root.handleEscape();
    }
    function escArmed(): bool {
        return !root.textEntryActive;
    }
    function setOpenFocus(kind: string): void {
        root.pendingFocus = kind;
    }
    function openNotificationsFocus(): void {
        if (!root.visible)
            return;
        if (root.dnsCustomVisible)
            root.closeDnsCustom();
        root.exitPage("");
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            root.savedSearchKey = "";
            searchField.releaseFocus();
        }
        root.resetTrayState();
        if (root.hasNotifications) {
            root.setControlTab(1);
            root.focusNewestNotification();
        } else {
            root.setControlTab(0);
        }
    }

    // Wi-Fi page
    function openWifiPage(): void {
        Services.Nmcli.popupOpen = true;
        root.wifiListError = "";
        root.wifiAuthError = "";
        Services.Nmcli.refresh();
    }
    function closeWifiPage(): void {
        Services.Nmcli.popupOpen = false;
        root.connectSeq += 1;
        root.cancelAuth();
        root.wifiListError = "";
    }
    function toggleWifiEnabled(): void {
        root.setWifiEnabled(!Services.Nmcli.wifiEnabled);
    }
    function setWifiEnabled(on: bool): void {
        if (Services.Nmcli.wifiEnabled === on)
            return;
        Services.Nmcli.setEnabled(on, function(ok, msg) {
            if (!ok)
                root.wifiListError = msg;
        });
    }
    function scanWifi(): void {
        if (!Services.Nmcli.wifiEnabled)
            return;
        Services.Nmcli.rescan();
    }
    function enterWifiAuth(ssid: string): void {
        if (!ssid)
            return;
        if (root.searching) {
            root.searching = false;
            root.searchQuery = "";
            searchField.releaseFocus();
        }
        root.wifiAuthSsid = ssid;
        root.wifiAuthError = "";
        root.wifiShowPassword = false;
        root.wifiSelectedButton = 1;
        Qt.callLater(function() {
            if (root.inAuth) {
                wifiField.forceActiveFocus();
                root.syncSectionSelection();
            }
        });
    }
    function cancelAuth(): void {
        root.wifiAuthSsid = "";
        root.wifiAuthError = "";
        wifiField.text = "";
        wifiField.focus = false;
    }
    function submitWifiConnect(ssid: string, psk: string): void {
        if (!ssid || ssid === Services.Nmcli.pendingSsid)
            return;
        if (root.inAuth)
            root.wifiAuthError = "Connecting…";
        const seq = ++root.connectSeq;
        Services.Nmcli.connect(ssid, psk, function(ok, msg) {
            if (seq !== root.connectSeq)
                return;
            if (ok) {
                const wasAuth = root.wifiAuthSsid !== "";
                root.wifiAuthSsid = "";
                root.wifiAuthError = "";
                root.wifiListError = "";
                wifiField.text = "";
                if (wasAuth && root.visible && root.page === "wifi")
                    root.exitPage("wifi");
            } else if (root.wifiAuthSsid !== "") {
                root.wifiAuthError = msg;
                wifiField.selectAll();
                wifiField.forceActiveFocus();
            } else {
                const net = (Services.Nmcli.networks ?? []).find(n => n && n.ssid === ssid);
                if (root.page === "wifi" && net && net.known && net.secure && /^(Wrong password|Enter the Wi-Fi password)/.test(String(msg ?? ""))) {
                    root.enterWifiAuth(ssid);
                    root.wifiAuthError = msg;
                    Qt.callLater(function() {
                        if (root.inAuth) {
                            wifiField.selectAll();
                            wifiField.forceActiveFocus();
                        }
                    });
                } else {
                    root.wifiListError = msg;
                }
            }
        });
    }
    function doWifiConnect(): void {
        if (!root.inAuth || Services.Nmcli.pendingSsid !== "")
            return;
        const psk = String(wifiField.text ?? "");
        if (psk === "") {
            root.wifiAuthError = "Enter the Wi-Fi password";
            wifiField.forceActiveFocus();
            return;
        }
        if (psk.length > 256)
            return;
        root.submitWifiConnect(root.wifiAuthSsid, psk);
        wifiField.forceActiveFocus();
    }
    function activateNetwork(network: var): void {
        if (!network || !network.ssid)
            return;
        root.wifiListError = "";
        if (network.ssid === Services.Nmcli.pendingSsid)
            return;
        if (network.active) {
            Services.Nmcli.disconnect(function(ok, msg) {
                if (!ok)
                    root.wifiListError = msg;
            });
            return;
        }
        if (network.known || !network.secure) {
            root.submitWifiConnect(network.ssid, "");
            return;
        }
        root.enterWifiAuth(network.ssid);
    }
    function forgetWifi(network: var): void {
        if (!network || !network.ssid || !network.known)
            return;
        Services.Nmcli.forget(network.ssid, function(ok, msg) {
            if (!ok)
                root.wifiListError = msg;
        });
    }

    // Bluetooth page
    function openBtPage(): void {
        root.btErrorText = "";
        root.autoScanBt();
    }
    function closeBtPage(): void {
        scanTimeout.stop();
        const adapter = Bluetooth.defaultAdapter;
        if (adapter && adapter.discovering)
            adapter.discovering = false;
    }
    function autoScanBt(): void {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter || !adapter.enabled || adapter.discovering)
            return;
        if (root.btConnectedDevices.length > 0)
            return;
        adapter.discovering = true;
        scanTimeout.restart();
    }
    readonly property bool btAdapterBlocked: Bluetooth.defaultAdapter?.state === BluetoothAdapterState.Blocked
    function toggleBtEnabled(): void {
        root.setBtEnabled(!(Bluetooth.defaultAdapter?.enabled ?? false));
    }
    function setBtEnabled(on: bool): void {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter)
            return;
        if (adapter.enabled === on)
            return;
        if (on && root.btAdapterBlocked) {
            if (!btUnblockProc.running)
                btUnblockProc.running = true;
            return;
        }
        adapter.enabled = on;
    }
    function toggleBtScan(): void {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter || !adapter.enabled)
            return;
        adapter.discovering = !adapter.discovering;
        if (adapter.discovering)
            scanTimeout.restart();
        else
            scanTimeout.stop();
    }
    function activateBtDevice(device: var): void {
        if (!device)
            return;
        if (device.pairing) {
            device.cancelPair();
            return;
        }
        if (device.connected || device.state === BluetoothDeviceState.Connected) {
            device.disconnect();
            return;
        }
        const adapter = Bluetooth.defaultAdapter;
        if (adapter) {
            if (!adapter.enabled)
                adapter.enabled = true;
            adapter.pairable = true;
            if (adapter.discovering)
                adapter.discovering = false;
        }
        if (device.paired || device.bonded) {
            device.connected = !device.connected;
            return;
        }
        if (root.btPairingAddr !== "")
            return;
        if (typeof device.address !== "string" || !/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(device.address))
            return;
        btErrorClear.stop();
        root.btErrorText = "";
        root.btPairTimedOut = false;
        root.btPairingAddr = device.address;
        btPairProc.command = ["sh", "-c", 'timeout 30 bluetoothctl pair "$1" && timeout 10 bluetoothctl trust "$1" && timeout 30 bluetoothctl connect "$1"', "sh", device.address];
        btPairProc.running = true;
        btPairTimeout.restart();
    }
    function forgetBt(dev: var): void {
        if (root.btPairingAddr !== "")
            return;
        if (dev && (dev.paired || dev.bonded) && !(dev.connected || dev.state === BluetoothDeviceState.Connected)) {
            dev.forget();
            const adapter = Bluetooth.defaultAdapter;
            if (adapter && adapter.enabled && !adapter.discovering) {
                adapter.discovering = true;
                scanTimeout.restart();
            }
        }
    }

    Timer {
        id: btErrorClear
        interval: 5000
        repeat: false
        onTriggered: root.btErrorText = ""
    }
    Process {
        id: btPairProc
        stdout: StdioCollector {
        }
        stderr: StdioCollector {
        }
        onExited: exitCode => {
            btPairTimeout.stop();
            if (root.btPairTimedOut) {
                root.btPairTimedOut = false;
                root.btPairingAddr = "";
                return;
            }
            root.btPairingAddr = "";
            if (exitCode !== 0) {
                root.btErrorText = "Pairing failed - try again";
                btErrorClear.restart();
            }
        }
    }
    Timer {
        id: btPairTimeout
        interval: 75000
        repeat: false
        onTriggered: {
            if (!btPairProc.running)
                return;
            root.btPairTimedOut = true;
            btPairProc.running = false;
            btPairProc.signal(9);
            root.btErrorText = "Pairing timed out - try again";
            btErrorClear.restart();
        }
    }
    Process {
        id: btUnblockProc
        command: ["timeout", "15", "sh", "-c", "rfkill unblock bluetooth && bluetoothctl power on"]
        onExited: exitCode => {
            if (exitCode === 0)
                return;
            root.btErrorText = "Could not unblock Bluetooth";
            btErrorClear.restart();
        }
    }
    Timer {
        id: scanTimeout
        interval: Services.Theme.scanTimeout
        repeat: false
        onTriggered: {
            const adapter = Bluetooth.defaultAdapter;
            if (adapter)
                adapter.discovering = false;
        }
    }

    // Panel lifecycle
    readonly property string pageError: {
        if (root.page === "wifi")
            return root.wifiListError;
        if (root.page === "bluetooth")
            return root.btErrorText;
        if (root.page === "settings" && root.settingsPicker === "dns" && !root.dnsCustomVisible)
            return Services.Dns.error;
        return "";
    }

    Connections {
        target: Services.Dns
        function onBusyChanged(): void {
            if (Services.Dns.busy)
                root.suspendGrab();
            else
                root.resumeGrab();
        }
    }

    onVisibleChanged: {
        if (root.reanchoring)
            return;
        if (visible) {
            root.page = "";
            root.pageDismissOnEscape = false;
            root.tab = 0;
            root.settingsTab = 0;
            root.settingsPicker = "";
            root.settingsPickerReturnKey = "";
            root.resetDnsCustom();
            root.displayArrange = false;
            root.displayArrangeOrder = [];
            root.displayArrangeName = "";
            root.displayArrangeAxis = "row";
            root.resetTrayState();
            root.controlRememberKey = "";
            root.searching = false;
            root.searchQuery = "";
            root.pageReturnKey = "";
            root.savedSearchKey = "";
            root.wifiAuthSsid = "";
            root.wifiAuthError = "";
            root.wifiListError = "";
            root.btErrorText = "";
            root.connectSeq += 1;
            root.selectedIndex = 0;
            root.actionIndex = -1;
            root.mprisCol = 1;
            root.anchorKind = "control";
            root.anchorKey = "";
            root.clampSelection();
            root.captureAnchor();
            calendarCard.resetToToday();
            searchField.releaseFocus();
            const nextPage = root.pendingPage;
            root.pendingPage = "";
            if (nextPage !== "") {
                root.openPage(nextPage, "", nextPage, true);
            } else if (root.pendingFocus === "notifications" && root.hasNotifications) {
                root.setControlTab(1);
                root.focusNewestNotification();
            } else if (root.pendingFocus === "calendar") {
                root.setControlTab(2);
            }
            root.pendingFocus = "";
        } else {
            if (root.page === "wifi")
                root.closeWifiPage();
            else if (root.page === "bluetooth")
                root.closeBtPage();
            Services.Nmcli.popupOpen = false;
            root.cancelAuth();
            root.page = "";
            root.pageDismissOnEscape = false;
            root.tab = 0;
            root.settingsPicker = "";
            root.settingsPickerReturnKey = "";
            root.resetDnsCustom();
            root.displayArrange = false;
            root.displayArrangeOrder = [];
            root.displayArrangeName = "";
            root.displayArrangeAxis = "row";
            root.resetTrayState();
            root.searching = false;
            root.searchQuery = "";
            root.pageReturnKey = "";
            root.savedSearchKey = "";
            root.pendingPage = "";
            root.connectSeq += 1;
            root.actionIndex = -1;
            searchField.releaseFocus();
        }
        Services.Notifs.centerVisible = visible;
        Services.Notifs.historyVisible = root.visible && root.showNotifTab;
        if (visible)
            notifPolish.restart();
    }
    onShowNotifTabChanged: {
        Services.Notifs.historyVisible = root.visible && root.showNotifTab;
    }

    PanelNavKeys {
        host: root
        panel: root
        navActive: !root.textEntryActive
        horizontal: root.page !== "power"
    }
    Shortcut {
        sequence: "/"
        enabled: root.visible && !root.textEntryActive
        onActivated: root.beginSearch()
    }
    Shortcut {
        sequence: "Escape"
        autoRepeat: false
        enabled: root.visible && root.textEntryActive
        onActivated: root.handleEscape()
    }
    Shortcut {
        sequence: "Tab"
        enabled: root.visible && root.searching
        onActivated: root.stepSelection(1)
    }
    Shortcut {
        sequence: "Shift+Tab"
        enabled: root.visible && root.searching
        onActivated: root.stepSelection(-1)
    }
    Shortcut {
        sequence: "Shift+M"
        enabled: root.visible && !root.textEntryActive
        onActivated: root.toggleMicMute()
    }
    Shortcut {
        sequence: "1"
        enabled: root.visible && !root.textEntryActive
        onActivated: root.pickTab(0)
    }
    Shortcut {
        sequence: "2"
        enabled: root.visible && !root.textEntryActive
        onActivated: root.pickTab(1)
    }
    Shortcut {
        sequence: "3"
        enabled: root.visible && !root.textEntryActive
        onActivated: root.pickTab(2)
    }
    Shortcut {
        sequence: "c"
        enabled: root.visible && !root.textEntryActive && root.showNotifTab && root.hasNotifications
        onActivated: root.clearNotifications()
    }
    Shortcut {
        sequence: "e"
        enabled: root.visible && (root.page === "wifi" || root.page === "bluetooth") && !root.textEntryActive
        onActivated: root.togglePageEnabled()
    }
    Shortcut {
        sequence: "s"
        enabled: root.visible && (root.page === "wifi" || root.page === "bluetooth") && !root.textEntryActive
        onActivated: root.scanPage()
    }
    Shortcut {
        sequence: "s"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.powerOff()
    }
    Shortcut {
        sequence: "r"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.reboot()
    }
    Shortcut {
        sequence: "u"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.suspend()
    }
    Shortcut {
        sequence: "h"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.hibernate()
    }
    Shortcut {
        sequence: "l"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.powerLock()
    }
    Shortcut {
        sequence: "e"
        autoRepeat: false
        enabled: root.visible && root.page === "power" && !root.textEntryActive
        onActivated: root.logout()
    }
    Shortcut {
        sequence: "t"
        enabled: root.visible && root.selectedKind() === "calendar"
        onActivated: calendarCard.resetToToday()
    }
    Shortcut {
        sequences: ["Shift+H", "Shift+Left"]
        enabled: root.visible && root.selectedKind() === "calendar"
        onActivated: calendarCard.stepMonth(-1)
    }
    Shortcut {
        sequences: ["Shift+L", "Shift+Right"]
        enabled: root.visible && root.selectedKind() === "calendar"
        onActivated: calendarCard.stepMonth(1)
    }
    Shortcut {
        sequences: ["Shift+K", "Shift+Up"]
        enabled: root.visible && root.selectedKind() === "calendar"
        onActivated: calendarCard.stepMonth(-12)
    }
    Shortcut {
        sequences: ["Shift+J", "Shift+Down"]
        enabled: root.visible && root.selectedKind() === "calendar"
        onActivated: calendarCard.stepMonth(12)
    }

    QsMenuOpener {
        id: trayMenuOpener
        menu: root.trayMenu
    }

    PwObjectTracker {
        objects: [root.micSource, root.audioSink].filter(n => n != null)
    }
    Timer {
        id: notifPolish
        interval: Services.Theme.focusDelay
        repeat: false
        onTriggered: {
            if (root.visible && root.selectedKind() === "notif" && root.selectedIndex === root.sectionStart("notif"))
                notifList.scrollToTop();
        }
    }

    Item {
        id: panelCard
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: root.panelHeight

        PopupCard {
            id: card

            Item {
                id: pageHeader
                    visible: root.headerVisible
                    width: parent.width
                    height: Services.Theme.rowHeight
                    MouseArea {
                        id: pageBackArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.backFromPage()
                    }
                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 6
                            verticalCenter: parent.verticalCenter
                        }
                        text: "‹"
                        color: pageBackArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px14
                    }
                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 24
                            right: parent.right
                            rightMargin: 6
                            verticalCenter: parent.verticalCenter
                        }
                        text: root.pageTitle
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        elide: Text.ElideRight
                    }
                }

                PanelTabs {
                    id: controlTabs
                    visible: root.showControlTabs
                    labels: ["Controls", "Notifications", "Calendar"]
                    counts: ["", Services.Notifs.count > 0 ? String(Services.Notifs.count) : "", ""]
                    currentIndex: root.tab
                    onPicked: index => root.setControlTab(index)
                }

                PanelTabs {
                    id: settingsTabs
                    visible: root.showSettingsTabs
                    labels: ["General", "System", "Displays"]
                    currentIndex: root.settingsTab
                    onPicked: index => root.setSettingsTab(index)
                }

                SearchField {
                    id: searchField
                    visible: root.searchVisible
                    accentBorder: true
                    catchEscape: true
                    placeholder: root.searchPlaceholder
                    text: root.searchQuery
                    onTextChanged: root.setSearchQuery(searchField.text)
                    onUpPressed: root.stepSelection(-1)
                    onDownPressed: root.stepSelection(1)
                    onAccepted: root.activateSelected()
                    onEscapePressed: root.handleEscape()
                }

                Column {
                    id: authPanel
                    visible: root.authVisible
                    width: parent.width
                    spacing: Services.Theme.popupSpacing
                    Text {
                        width: parent.width
                        text: root.wifiAuthSsid !== "" ? root.wifiAuthSsid : "Wi-Fi password"
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: root.wifiAuthError !== ""
                        text: root.wifiAuthError
                        color: Services.Nmcli.pendingSsid !== "" ? Services.Theme.dim : Services.Theme.danger
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                        wrapMode: Text.WordWrap
                    }
                    Rectangle {
                        width: parent.width
                        height: Services.Theme.rowHeight
                        color: Services.Theme.surface
                        border.width: 1
                        border.color: Services.Theme.border
                        TextInput {
                            id: wifiField
                            anchors {
                                fill: parent
                                leftMargin: 10
                                rightMargin: 34
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Services.Theme.fg
                            echoMode: root.wifiShowPassword ? TextInput.Normal : TextInput.Password
                            readOnly: Services.Nmcli.pendingSsid !== ""
                            maximumLength: 256
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                            Keys.onReturnPressed: root.doWifiConnect()
                            Keys.onEnterPressed: root.doWifiConnect()
                            Keys.onEscapePressed: event => {
                                root.handleEscape();
                                event.accepted = true;
                            }
                        }
                        Text {
                            anchors {
                                right: parent.right
                                rightMargin: 8
                                verticalCenter: parent.verticalCenter
                            }
                            width: 18
                            horizontalAlignment: Text.AlignHCenter
                            text: root.wifiShowPassword ? "󰈉" : "󰈈"
                            color: Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px13
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.wifiShowPassword = !root.wifiShowPassword
                            }
                        }
                    }
                    ConfirmRow {
                        choice: root.wifiSelectedButton
                        enabled: Services.Nmcli.pendingSsid === ""
                        noLabel: "Cancel"
                        yesLabel: "Connect"
                        accentYes: true
                        onPicked: index => {
                            root.wifiSelectedButton = index;
                            if (index === 0)
                                root.cancelAuth();
                            else
                                root.doWifiConnect();
                        }
                    }
                }

                Column {
                    id: dnsCustomPanel
                    visible: root.dnsCustomVisible
                    width: parent.width
                    spacing: Services.Theme.popupSpacing
                    Text {
                        width: parent.width
                        text: "Custom DNS"
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: root.dnsCustomError !== ""
                        text: root.dnsCustomError
                        color: Services.Theme.danger
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        width: parent.width
                        visible: root.dnsCustomError === ""
                        text: "IPv4 or IPv6 addresses, separated by spaces"
                        color: Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                        wrapMode: Text.WordWrap
                    }
                    Rectangle {
                        width: parent.width
                        height: Services.Theme.rowHeight
                        color: Services.Theme.surface
                        border.width: 1
                        border.color: Services.Theme.border
                        TextInput {
                            id: dnsField
                            anchors {
                                fill: parent
                                leftMargin: 10
                                rightMargin: 10
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Services.Theme.fg
                            readOnly: Services.Dns.busy
                            maximumLength: 256
                            selectByMouse: true
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                            Keys.onReturnPressed: root.submitDnsCustom()
                            Keys.onEnterPressed: root.submitDnsCustom()
                            Keys.onEscapePressed: event => {
                                root.handleEscape();
                                event.accepted = true;
                            }
                        }
                    }
                    ConfirmRow {
                        choice: 1
                        noLabel: "Cancel"
                        yesLabel: Services.Dns.busy ? "Saving…" : "Save"
                        accentYes: true
                        onPicked: index => {
                            if (index === 0)
                                root.closeDnsCustom();
                            else
                                root.submitDnsCustom();
                        }
                    }
                }

                Flickable {
                    id: listFlick
                    visible: root.listVisible
                    width: parent.width
                    height: root.controlListHeight
                    contentWidth: width
                    contentHeight: listColumn.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    interactive: contentHeight > height
                    flickableDirection: Flickable.VerticalFlick
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            const maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                            if (maxY <= 0) {
                                event.accepted = false;
                                return;
                            }
                            listFlick.contentY = Services.Theme.clamp(listFlick.contentY - event.angleDelta.y, 0, maxY);
                            event.accepted = true;
                        }
                    }
                    Column {
                        id: listColumn
                        width: listFlick.width
                        Repeater {
                            id: listRepeater
                            model: root.displayRows
                            delegate: ControlRowDelegate {
                                required property var modelData
                                popup: root
                                row: modelData
                            }
                        }
                        ControlRowDelegate {
                            id: pinnedMprisRow
                            visible: root.mainVisible && root.mprisPlayer !== null
                            popup: root
                            row: root.mprisRowData
                            width: parent.width
                        }
                    }
                }

                Item {
                    id: notifToolbar
                    visible: root.showNotifTab && root.hasNotifications
                    width: parent.width
                    height: root.notifToolbarHeight

                    Rectangle {
                        id: clearAllButton
                        readonly property bool hovered: clearAllArea.containsMouse && clearAllButton.enabled
                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        enabled: root.hasNotifications
                        opacity: clearAllButton.enabled ? 1 : 0.55
                        width: clearAllLabel.implicitWidth + 16
                        height: parent.height
                        color: clearAllButton.hovered ? Services.Theme.hoverBg : Services.Theme.surface
                        border.width: 1
                        border.color: clearAllButton.hovered ? Services.Theme.accent : Services.Theme.border
                        Text {
                            id: clearAllLabel
                            anchors.centerIn: parent
                            text: "Clear all"
                            color: clearAllButton.enabled ? Services.Theme.fg : Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px11
                            textFormat: Text.PlainText
                        }
                        MouseArea {
                            id: clearAllArea
                            anchors.fill: parent
                            enabled: clearAllButton.enabled
                            hoverEnabled: true
                            cursorShape: clearAllButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: mouse => {
                                mouse.accepted = true;
                                root.clearNotifications();
                            }
                        }
                    }
                }

                NotificationList {
                    id: notifList
                    popup: root
                    visible: root.showNotifs
                }

                ControlEmptyRow {
                    id: notifEmpty
                    visible: root.showNotifTab && !root.hasNotifications
                    width: parent.width
                    text: "No notifications"
                }

                Text {
                    id: pageErrorText
                    visible: root.pageErrorVisible
                    width: parent.width
                    text: root.pageError
                    color: Services.Theme.danger
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px11
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }

                CalendarCard {
                    id: calendarCard
                    visible: root.showCalendarTab
                    clock: root.clock
                }

                HintText {
                    id: hintTextItem
                    visible: root.hintVisible
                    text: root.hintText
                }
            }
        }
    }
