pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: dns

    property string provider: "DHCP"
    property var servers: []
    property bool loaded: false
    property bool busy: false
    property string error: ""
    readonly property string helperPath: decodeURIComponent(String(Qt.resolvedUrl("../scripts/network-dns")).replace(/^file:\/\//, ""))

    property var _actionCb: null
    function clearError(): void {
        dns.error = "";
    }
    function validProvider(name: string): bool {
        return name === "DHCP" || name === "Cloudflare" || name === "Google" || name === "Custom";
    }
    function firstLine(text: string): string {
        const lines = String(text ?? "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const s = lines[i].trim().replace(/^error:\s*/i, "");
            if (s !== "")
                return s.length > 140 ? s.slice(0, 140) + "…" : s;
        }
        return "";
    }
    function parseStatus(raw: string): bool {
        let obj = null;
        try {
            obj = JSON.parse(String(raw ?? "").trim());
        } catch (_) {
            return false;
        }
        if (!obj || typeof obj !== "object")
            return false;
        const nextProvider = String(obj.provider ?? "");
        if (!dns.validProvider(nextProvider))
            return false;
        const nextServers = [];
        if (Array.isArray(obj.servers)) {
            for (const s of obj.servers) {
                if (typeof s === "string" && s !== "")
                    nextServers.push(s);
            }
        }
        dns.provider = nextProvider;
        dns.servers = nextServers;
        dns.loaded = true;
        return true;
    }
    function refresh(): void {
        if (dns.busy || statusProc.running)
            return;
        statusProc.command = ["python3", dns.helperPath, "status"];
        statusProc.running = true;
    }
    function setProvider(provider: string, servers, onDone): void {
        const cb = typeof onDone === "function" ? onDone : null;
        const name = String(provider ?? "");
        if (!dns.validProvider(name)) {
            if (cb)
                cb(false, "Invalid DNS provider");
            return;
        }
        if (dns.busy) {
            if (cb)
                cb(false, "DNS update already in progress");
            return;
        }
        let list = [];
        if (Array.isArray(servers)) {
            for (const s of servers) {
                const value = String(s ?? "");
                if (/[\x00-\x1F\x7F]/.test(value)) {
                    if (cb)
                        cb(false, "Invalid DNS server");
                    return;
                }
                if (value !== "")
                    list.push(value);
            }
        }
        const command = ["python3", dns.helperPath, "set", name];
        if (name === "Custom")
            command.push("--servers", list.join(" "));
        if (statusProc.running)
            statusProc.running = false;
        dns._actionCb = cb;
        dns.busy = true;
        dns.error = "";
        setProc.command = command;
        setProc.running = true;
    }
    Component.onCompleted: dns.refresh()

    Process {
        id: statusProc
        stdout: StdioCollector {
            id: statusOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: statusErr
            waitForEnd: true
        }
        onExited: exitCode => {
            if (dns.busy)
                return;
            if (exitCode === 0) {
                dns.parseStatus(statusOut.text);
            } else if (!dns.loaded) {
                const line = dns.firstLine(statusErr.text);
                if (line !== "")
                    dns.error = line;
            }
        }
    }
    Process {
        id: setProc
        stdout: StdioCollector {
            id: setOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: setErr
            waitForEnd: true
        }
        onExited: exitCode => {
            if (!dns.busy)
                return;
            const cb = dns._actionCb;
            dns._actionCb = null;
            dns.busy = false;
            if (exitCode === 0 && dns.parseStatus(setOut.text)) {
                dns.error = "";
                if (typeof cb === "function")
                    cb(true, "");
                return;
            }
            const msg = dns.firstLine(setErr.text) || "Failed to update DNS";
            dns.error = msg;
            if (typeof cb === "function")
                cb(false, msg);
        }
    }
    Process {
        id: guardProc
        command: ["python3", dns.helperPath, "guard"]
        onExited: exitCode => {
            guardRestartTimer.restart();
        }
        Component.onCompleted: guardProc.running = true
    }
    Timer {
        id: guardRestartTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (!guardProc.running)
                guardProc.running = true;
        }
    }
}
