import QtQuick
import Quickshell.Io
import "../services" as Services

Item {
    id: root

    property var counts: ({})
    property var pending: []
    property var retryQueue: []
    property var activeBatch: []
    property bool loaded: false
    property bool loading: false
    property bool rewriting: false
    property bool rewriteQueued: false
    property bool backoff: false
    property int failures: 0
    property bool errorNotified: false
    readonly property int queueMax: 500
    readonly property string file: Services.Paths.dataPath("launch-history.jsonl")

    function lookup(key: string): var {
        return root.counts[key] ?? {c: 0, t: 0};
    }
    function countFor(key: string): int {
        return root.lookup(key).c;
    }
    function lastFor(key: string): real {
        return root.lookup(key).t;
    }
    function recentCmds(prefix: string, limit: int): var {
        const q = String(prefix ?? "").toLowerCase();
        const out = [];
        for (const k of Object.keys(root.counts)) {
            if (!k.startsWith("cmd:"))
                continue;
            const cmd = k.slice(4);
            if (cmd === "")
                continue;
            const lc = cmd.toLowerCase();
            if (q !== "" && !lc.startsWith(q) && !lc.includes(q))
                continue;
            const e = root.counts[k];
            out.push({name: cmd, key: k, use: e.c, last: e.t});
        }
        out.sort((a, b) => (b.last - a.last) || (b.use - a.use));
        return out.slice(0, Math.max(0, limit));
    }
    function record(key: string): void {
        if (typeof key !== "string" || key === "" || key.length > 512)
            return;
        const e = root.lookup(key);
        e.c += 1;
        e.t = Date.now();
        root.counts[key] = e;
        root.capKeys();
        const line = JSON.stringify({k: key, t: e.t});
        if (root.loaded)
            root.appendLines([line]);
        else
            root.pending.push(line);
    }
    function load(): void {
        if (root.loaded || root.loading)
            return;
        if (root.file === "")
            return;
        root.loading = true;
        historyReader.running = true;
    }
    function capKeys(): void {
        const keys = Object.keys(root.counts);
        if (keys.length <= 200)
            return;
        keys.sort((a, b) => {
            const ea = root.counts[a];
            const eb = root.counts[b];
            return (eb.c - ea.c) || (eb.t - ea.t);
        });
        for (const k of keys.slice(200))
            delete root.counts[k];
    }
    function writeCommand(lines: var, append: bool): var {
        return ["timeout", "10", "sh", "-c", 'umask 077; d=$(dirname "$2"); mkdir -p "$d"; chmod 700 "$d"; printf "%s\\n" "$1" ' + (append ? ">>" : ">") + ' "$2"; chmod 600 "$2"', "qs", lines.join("\n"), root.file];
    }
    function delayMs(): int {
        if (root.failures <= 0)
            return 5000;
        const delays = [5000, 30000, 300000];
        return delays[Math.min(root.failures - 1, delays.length - 1)];
    }
    function retry(): void {
        root.backoff = false;
        root.pumpWrites();
    }
    function appendLines(lines: var): void {
        for (const l of lines)
            root.retryQueue.push(l);
        if (root.retryQueue.length > root.queueMax)
            root.retryQueue = root.retryQueue.slice(-root.queueMax);
        root.pumpWrites();
    }
    function pumpWrites(): void {
        if (root.file === "" || root.backoff)
            return;
        if (historyWriter.running || root.rewriting)
            return;
        if (root.rewriteQueued) {
            root.rewriteQueued = false;
            root.writeFull();
            return;
        }
        if (root.retryQueue.length === 0)
            return;
        root.activeBatch = root.retryQueue.slice(0, 50);
        root.retryQueue = root.retryQueue.slice(50);
        historyWriter.command = root.writeCommand(root.activeBatch, true);
        historyWriter.running = true;
    }
    function writeFull(): void {
        if (root.file === "")
            return;
        if (historyWriter.running || root.rewriting) {
            root.rewriteQueued = true;
            return;
        }
        const lines = [];
        for (const k of Object.keys(root.counts)) {
            const e = root.counts[k];
            lines.push(JSON.stringify({k: k, c: e.c, t: e.t}));
        }
        root.retryQueue = [];
        root.activeBatch = [];
        root.rewriting = true;
        historyWriter.command = root.writeCommand(lines, false);
        historyWriter.running = true;
    }

    Process {
        id: historyReader
        command: ["timeout", "5", "sh", "-c", 'tail -n 2000 "$1" 2>/dev/null || cat "$1" 2>/dev/null', "qs", root.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const counts = root.counts;
                let lines = 0;
                for (const line of text.split("\n")) {
                    if (line.trim() === "")
                        continue;
                    lines += 1;
                    try {
                        if (line.length > 2048)
                            continue;
                        const r = JSON.parse(line);
                        if (typeof r.k !== "string" || r.k === "" || r.k.length > 512)
                            continue;
                        const e = counts[r.k] ?? {c: 0, t: 0};
                        const dc = (typeof r.c === "number" && isFinite(r.c)) ? Math.max(0, Math.min(100000, r.c)) : 1;
                        e.c += dc;
                        if (typeof r.t === "number" && isFinite(r.t) && r.t > e.t)
                            e.t = Math.min(r.t, Date.now());
                        counts[r.k] = e;
                    } catch (_) {}
                }
                root.capKeys();
                if (lines > 1000) {
                    root.pending = [];
                    root.writeFull();
                } else if (root.pending.length > 0) {
                    root.appendLines(root.pending);
                    root.pending = [];
                }
                root.loading = false;
                root.loaded = true;
            }
        }
        onExited: exitCode => {
            if (root.loading && !root.loaded) {
                root.loading = false;
                root.loaded = true;
            }
        }
    }
    Process {
        id: historyWriter
        onExited: exitCode => {
            const wasRewrite = root.rewriting;
            root.rewriting = false;
            if (exitCode !== 0) {
                if (wasRewrite) {
                    root.rewriteQueued = true;
                } else {
                    const combined = root.activeBatch.concat(root.retryQueue);
                    root.retryQueue = combined.length > root.queueMax ? combined.slice(-root.queueMax) : combined;
                }
                root.activeBatch = [];
                root.failures += 1;
                if (root.failures >= 5 && !root.errorNotified) {
                    root.errorNotified = true;
                    Services.Notifs.notify({app: "launcher", summary: "Launch history not saved", body: "Check disk space or permissions.", syncId: "launch-history", timeout: 10000});
                }
                root.backoff = true;
                historyRetryTimer.interval = root.delayMs();
                historyRetryTimer.restart();
                return;
            }
            root.failures = 0;
            root.errorNotified = false;
            root.backoff = false;
            historyRetryTimer.stop();
            root.activeBatch = [];
            if (root.rewriteQueued) {
                root.rewriteQueued = false;
                root.writeFull();
                return;
            }
            root.pumpWrites();
        }
    }
    Timer {
        id: historyRetryTimer
        interval: 5000
        repeat: false
        onTriggered: root.retry()
    }
}
