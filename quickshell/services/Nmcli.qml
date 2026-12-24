pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

Singleton {
    id: nmcli

    // NetworkManager state comes from Quickshell.Networking's event-driven
    // backend. Rows published to the UI are primitive snapshots so delegates
    // never hold live NetworkManager QObjects.
    readonly property var networkDevices: Networking.devices?.values ?? []
    readonly property var wifiDevice: {
        const devices = nmcli.networkDevices;
        let fallback = null;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (!device || device.type !== DeviceType.Wifi)
                continue;
            if (device.connected)
                return device;
            if (!fallback)
                fallback = device;
        }
        return fallback;
    }
    readonly property var wiredDevice: {
        const devices = nmcli.networkDevices;
        let fallback = null;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (!device || device.type !== DeviceType.Wired)
                continue;
            const snap = {
                name: String(device.name ?? ""),
                state: device.connected ? "connected" : "disconnected",
                connected: device.connected === true
            };
            if (snap.connected)
                return snap;
            if (!fallback)
                fallback = snap;
        }
        return fallback;
    }
    readonly property bool wiredConnected: nmcli.wiredDevice?.connected === true
    readonly property string iface: nmcli.wifiDevice?.name ?? ""
    readonly property bool wifiEnabled: Networking.wifiEnabled === true
    readonly property string connectivityState: {
        const c = Networking.connectivity;
        if (c === NetworkConnectivity.Full)
            return "full";
        if (c === NetworkConnectivity.Portal)
            return "portal";
        if (c === NetworkConnectivity.Limited)
            return "limited";
        if (c === NetworkConnectivity.None)
            return "none";
        return "unknown";
    }

    property bool popupOpen: false
    property bool scanning: false
    property bool refreshing: false
    property string pendingSsid: ""
    property var scannerDevice: null
    readonly property string helperPath: decodeURIComponent(String(Qt.resolvedUrl("../scripts/network-wifi")).replace(/^file:\/\//, ""))

    readonly property string wifiStateKey: {
        const list = nmcli.wifiDevice?.networks?.values ?? [];
        const keys = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;
            keys.push([
                String(n.name ?? ""),
                !!n.connected,
                !!n.known,
                !!n.stateChanging,
                nmcli.signalPercent(n),
                Number(n.security ?? 0)
            ].join("\u001f"));
        }
        keys.sort();
        return keys.join("\u001e");
    }

    function signalPercent(network: var): int {
        return Math.max(0, Math.min(100, Math.round(Number(network.signalStrength ?? 0) * 100)));
    }
    function validSsid(value: string): bool {
        return typeof value === "string" && value.length > 0 && value.length <= 128 && !/[\x00-\x1F\x7F]/.test(value);
    }
    function signalGlyph(s: real): string {
        const level = Math.max(0, Math.min(1, s));
        if (level >= 0.8) return "󰤨";
        if (level >= 0.5) return "󰤥";
        if (level >= 0.2) return "󰤢";
        return "󰤟";
    }
    function securityIsSecure(security: int): bool {
        return security !== WifiSecurityType.Open && security !== WifiSecurityType.Owe;
    }
    function securityLabel(security: int): string {
        if (security === WifiSecurityType.Wpa2Psk) return "WPA2";
        if (security === WifiSecurityType.WpaPsk) return "WPA";
        if (security === WifiSecurityType.Sae || security === WifiSecurityType.Wpa3SuiteB192) return "WPA3";
        if (security === WifiSecurityType.Wpa2Eap || security === WifiSecurityType.WpaEap) return "WPA-EAP";
        if (security === WifiSecurityType.Owe) return "OWE";
        if (security === WifiSecurityType.Open) return "Open";
        return "Unknown";
    }
    function buildNetworks(stateKey: string, pending: string): var {
        const list = nmcli.wifiDevice?.networks?.values ?? [];
        const rows = [];
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;
            const ssid = String(n.name ?? "");
            const active = n.connected === true;
            const known = n.known === true;
            const signal = nmcli.signalPercent(n);
            // Quickshell keeps saved networks in its model even when they are
            // out of range. Only show networks actually seen nearby (or the
            // active/pending one), keeping the panel's scanned-list UX.
            if (!active && signal <= 0 && ssid !== pending)
                continue;
            const security = Number(n.security ?? 0);
            rows.push({
                ssid: ssid,
                bssid: "",
                signal: signal,
                security: nmcli.securityLabel(security),
                secure: nmcli.securityIsSecure(security),
                active: active,
                known: known
            });
        }
        function rank(row) {
            if (!row) return 4;
            if (row.active) return 0;
            if (row.ssid !== "" && row.ssid === pending) return 1;
            if (row.known) return 2;
            return 3;
        }
        rows.sort((a, b) => {
            const ra = rank(a) - rank(b);
            if (ra !== 0) return ra;
            if (b.signal !== a.signal) return b.signal - a.signal;
            const na = String(a.ssid ?? "").toLowerCase();
            const nb = String(b.ssid ?? "").toLowerCase();
            return na < nb ? -1 : na > nb ? 1 : 0;
        });
        return rows;
    }
    readonly property var networks: nmcli.buildNetworks(nmcli.wifiStateKey, nmcli.pendingSsid)
    readonly property var connected: {
        const rows = nmcli.networks ?? [];
        for (let i = 0; i < rows.length; i++) {
            if (rows[i] && rows[i].active)
                return rows[i];
        }
        return null;
    }

    // Scanner ownership: only keep the NetworkManager scan active while the
    // Wi-Fi panel is open. Release is deferred briefly so close/reopen doesn't
    // bounce the radio scanner or stall the panel open.
    function setScannerEnabled(enabled: bool): void {
        const nextDevice = nmcli.popupOpen ? nmcli.wifiDevice : null;
        if (nmcli.scannerDevice && nmcli.scannerDevice !== nextDevice) {
            try {
                nmcli.scannerDevice.scannerEnabled = false;
            } catch (_) {}
            nmcli.scannerDevice = null;
        }
        if (nextDevice)
            nmcli.scannerDevice = nextDevice;
        if (nmcli.scannerDevice && nmcli.scannerDevice.scannerEnabled !== enabled) {
            try {
                nmcli.scannerDevice.scannerEnabled = enabled;
            } catch (_) {}
        }
    }
    function startScanUi(): void {
        nmcli.scanning = true;
        scanUiTimer.restart();
    }
    function refresh(): void {
        if (nmcli.popupOpen)
            nmcli.setScannerEnabled(true);
        nmcli.refreshing = true;
        refreshTimer.restart();
    }
    function rescan(): void {
        if (!nmcli.wifiEnabled || nmcli.iface === "")
            return;
        nmcli.refreshing = true;
        refreshTimer.restart();
        nmcli.startScanUi();
        if (!nmcli.popupOpen)
            return;
        nmcli.setScannerEnabled(false);
        scanRestart.restart();
    }
    onPopupOpenChanged: {
        if (popupOpen) {
            scannerReleaseTimer.stop();
            nmcli.refreshing = true;
            refreshTimer.restart();
            if (nmcli.wifiEnabled) {
                nmcli.startScanUi();
                nmcli.setScannerEnabled(true);
            } else {
                nmcli.scanning = false;
                nmcli.setScannerEnabled(false);
            }
        } else {
            scanRestart.stop();
            scanUiTimer.stop();
            nmcli.scanning = false;
            scannerReleaseTimer.restart();
        }
    }
    onWifiDeviceChanged: {
        if (!nmcli.popupOpen)
            return;
        if (nmcli.wifiEnabled && nmcli.wifiDevice) {
            nmcli.setScannerEnabled(true);
        } else {
            nmcli.scanning = false;
            nmcli.setScannerEnabled(false);
        }
    }
    onWifiEnabledChanged: {
        if (!nmcli.popupOpen)
            return;
        if (nmcli.wifiEnabled && nmcli.wifiDevice) {
            nmcli.startScanUi();
            nmcli.setScannerEnabled(true);
        } else {
            scanUiTimer.stop();
            nmcli.scanning = false;
            nmcli.setScannerEnabled(false);
        }
    }
    Component.onCompleted: {
        if (Networking.backend === NetworkBackendType.NetworkManager)
            Networking.connectivityCheckEnabled = true;
    }
    Component.onDestruction: {
        if (nmcli.scannerDevice) {
            try {
                nmcli.scannerDevice.scannerEnabled = false;
            } catch (_) {}
            nmcli.scannerDevice = null;
        }
    }

    Timer {
        id: scannerReleaseTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (!nmcli.popupOpen)
                nmcli.setScannerEnabled(false);
        }
    }
    Timer {
        id: scanRestart
        interval: 120
        repeat: false
        onTriggered: {
            if (nmcli.popupOpen && nmcli.wifiEnabled) {
                nmcli.setScannerEnabled(true);
                nmcli.startScanUi();
            }
        }
    }
    Timer {
        id: scanUiTimer
        interval: 2500
        repeat: false
        onTriggered: nmcli.scanning = false
    }
    Timer {
        id: refreshTimer
        interval: 700
        repeat: false
        onTriggered: nmcli.refreshing = false
    }

    // Mutations: one serialized helper process. Secrets are written to stdin,
    // never placed in argv.
    property string _actionKind: ""
    property var _actionCb: null
    property string _actionSecret: ""
    property bool _actionSendSecret: false
    property bool _actionTimedOut: false
    readonly property bool actionBusy: actionProc.running || nmcli._actionKind !== ""
    function firstLine(text: string): string {
        const lines = String(text ?? "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const s = lines[i].trim().replace(/^error:\s*/i, "");
            if (s !== "")
                return s.length > 140 ? s.slice(0, 140) + "…" : s;
        }
        return "";
    }
    function mapActionError(kind: string, raw: string, exitCode: int): string {
        if (nmcli._actionTimedOut || exitCode === 124)
            return "Timed out - try again";
        const text = String(raw ?? "");
        if (/wrong password|secrets were required|no secrets|psk mismatch/i.test(text))
            return "Wrong password, try again";
        if (/passphrase required|requires credentials|enter the wifi password/i.test(text))
            return "Enter the Wi-Fi password";
        if (/no network with ssid|could not be found|unknown connection|network not found/i.test(text))
            return "Network not found - rescan and try again";
        const line = nmcli.firstLine(text);
        if (line !== "")
            return line;
        if (kind === "disconnect")
            return "Disconnect failed - try again";
        if (kind === "forget")
            return "Forget failed - try again";
        if (kind === "radio")
            return "Failed to toggle Wi-Fi";
        return "Connection failed - try again";
    }
    function startAction(kind: string, command: var, secret: string, onDone): bool {
        if (nmcli.actionBusy) {
            if (typeof onDone === "function")
                onDone(false, "Another Wi-Fi action is in progress");
            return false;
        }
        nmcli._actionKind = kind;
        nmcli._actionCb = typeof onDone === "function" ? onDone : null;
        nmcli._actionSecret = secret !== undefined && secret !== null ? String(secret) : "";
        nmcli._actionSendSecret = nmcli._actionSecret !== "";
        nmcli._actionTimedOut = false;
        actionProc.command = command;
        actionProc.running = true;
        actionTimeout.restart();
        return true;
    }
    function finishAction(ok: bool, msg: string): void {
        actionTimeout.stop();
        actionCancelFallback.stop();
        const cb = nmcli._actionCb;
        const kind = nmcli._actionKind;
        nmcli._actionCb = null;
        nmcli._actionKind = "";
        nmcli._actionSecret = "";
        nmcli._actionSendSecret = false;
        nmcli._actionTimedOut = false;
        if (kind === "connect")
            nmcli.pendingSsid = "";
        if (typeof cb === "function")
            cb(ok, msg);
        if (kind !== "radio")
            nmcli.refresh();
    }
    function connect(ssid: string, password: string, onDone): void {
        const cb = typeof onDone === "function" ? onDone : null;
        if (!nmcli.validSsid(ssid)) {
            if (cb)
                cb(false, "Invalid network name");
            return;
        }
        if (nmcli.iface === "") {
            if (cb)
                cb(false, "No Wi-Fi device");
            return;
        }
        const psk = String(password ?? "");
        if (/[\r\n\x00]/.test(psk)) {
            if (cb)
                cb(false, "Invalid Wi-Fi password");
            return;
        }
        if (nmcli.actionBusy) {
            if (cb)
                cb(false, "Another Wi-Fi action is in progress");
            return;
        }
        const command = ["python3", nmcli.helperPath, "connect", "--ssid", ssid, "--iface", nmcli.iface];
        if (psk !== "")
            command.push("--password-stdin");
        nmcli.pendingSsid = ssid;
        nmcli.startAction("connect", command, psk, cb);
    }
    function disconnect(onDone): void {
        const cb = typeof onDone === "function" ? onDone : null;
        if (nmcli.iface === "") {
            if (cb)
                cb(false, "No Wi-Fi device");
            return;
        }
        if (!/^[A-Za-z0-9._-]+$/.test(nmcli.iface)) {
            if (cb)
                cb(false, "Invalid Wi-Fi device");
            return;
        }
        if (nmcli.actionBusy) {
            if (cb)
                cb(false, "Another Wi-Fi action is in progress");
            return;
        }
        nmcli.startAction("disconnect", ["python3", nmcli.helperPath, "disconnect", "--iface", nmcli.iface], "", cb);
    }
    function forget(ssid: string, onDone): void {
        const cb = typeof onDone === "function" ? onDone : null;
        if (!nmcli.validSsid(ssid)) {
            if (cb)
                cb(false, "Invalid network name");
            return;
        }
        if (nmcli.actionBusy) {
            if (cb)
                cb(false, "Another Wi-Fi action is in progress");
            return;
        }
        nmcli.startAction("forget", ["python3", nmcli.helperPath, "forget", "--ssid", ssid], "", cb);
    }
    function setEnabled(on: bool, onDone): void {
        const cb = typeof onDone === "function" ? onDone : null;
        if (nmcli.wifiEnabled === !!on) {
            if (cb)
                cb(true, "");
            return;
        }
        if (nmcli.actionBusy) {
            if (cb)
                cb(false, "Another Wi-Fi action is in progress");
            return;
        }
        nmcli.startAction("radio", ["python3", nmcli.helperPath, "radio", on ? "on" : "off"], "", cb);
    }

    Timer {
        id: actionTimeout
        interval: 35000
        repeat: false
        onTriggered: {
            if (nmcli._actionKind === "")
                return;
            if (actionProc.running) {
                nmcli._actionTimedOut = true;
                actionProc.signal(15);
                actionCancelFallback.restart();
                return;
            }
            nmcli.finishAction(false, "Timed out - try again");
        }
    }
    Timer {
        id: actionCancelFallback
        interval: 8000
        repeat: false
        onTriggered: {
            if (nmcli._actionKind === "")
                return;
            if (actionProc.running)
                actionProc.running = false;
            nmcli.finishAction(false, "Timed out - try again");
        }
    }
    Process {
        id: actionProc
        stdinEnabled: true
        stdout: StdioCollector {
            id: actionStdout
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: actionStderr
            waitForEnd: true
        }
        onStarted: {
            if (nmcli._actionSendSecret) {
                write(nmcli._actionSecret + "\n");
                nmcli._actionSecret = "";
                nmcli._actionSendSecret = false;
            }
        }
        onExited: exitCode => {
            if (nmcli._actionKind === "")
                return;
            const kind = nmcli._actionKind;
            const wasTimedOut = nmcli._actionTimedOut;
            const err = String(actionStderr.text ?? "");
            if (wasTimedOut) {
                nmcli.finishAction(false, "Timed out - try again");
                return;
            }
            if (exitCode === 0) {
                nmcli.finishAction(true, "");
                return;
            }
            nmcli.finishAction(false, nmcli.mapActionError(kind, err, exitCode));
        }
    }
}
