import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../components"
import "../components/PasteUtils.js" as PasteUtils
import "../services" as Services
BasePopup {
    id: root
    anchorMode: "middle"
    implicitWidth: Services.Theme.settingsWidth
    implicitHeight: 16 + title.implicitHeight + Services.Theme.rowHeight + Services.Theme.popupSpacing * 3 + Services.Theme.listHeight(Services.Theme.listVisible) + hint.implicitHeight
    function cancelOrClose(): void {
        if (root.wipeConfirm) {
            root.wipeConfirm = false;
            return;
        }
        root.cancelPendingCopy();
        pasteTimer.stop();
        root.close();
    }
    ListNavKeys {
        host: root
        step: dir => root.stepSelection(dir)
        confirm: () => root.confirm()
        remove: () => root.deleteSelected()
    }
    Shortcut { sequence: "Shift+D"; enabled: root.visible; onActivated: root.requestWipe() }
    Shortcut { sequence: "p"; autoRepeat: false; enabled: root.visible && !root.wipeConfirm; onActivated: root.togglePin() }
    Shortcut { sequence: "h"; enabled: root.visible && root.wipeConfirm; onActivated: root.wipeChoice = 0 }
    Shortcut { sequence: "l"; enabled: root.visible && root.wipeConfirm; onActivated: root.wipeChoice = 1 }
    Shortcut { sequence: "Left"; enabled: root.visible && root.wipeConfirm; onActivated: root.wipeChoice = 0 }
    Shortcut { sequence: "Right"; enabled: root.visible && root.wipeConfirm; onActivated: root.wipeChoice = 1 }
    property var entries: []
    property int pendingIndex: 0
    property var deleteQueue: []
    property bool deleteTimedOut: false
    property bool wipeTimedOut: false
    property string activeAddress: ""
    property string activeClass: ""
    property bool wipeConfirm: false
    property int wipeChoice: 1
    readonly property string pinDir: Services.Paths.dataPath("clipboard-pins")
    property var pins: []
    property var rawHistory: []
    property var historyEntries: []
    property bool pinsReady: false
    property bool historyStarted: false
    property bool pinBusy: false
    property int pinCounter: 0
    property bool pinsTimedOut: false
    property bool pinTimedOut: false
    property bool unpinTimedOut: false
    property bool dedupeTimedOut: false
    readonly property string runtimeDir: {
        const r = Quickshell.env("XDG_RUNTIME_DIR") ?? "";
        const home = Quickshell.env("HOME") ?? "";
        if (r !== "")
            return r + "/quickshell";
        if (home !== "")
            return home + "/.cache/quickshell";
        return "";
    }
    property string thumbDir: root.runtimeDir === "" ? "" : root.runtimeDir + "/qs-cliphist-thumbs"
    property var thumbs: ({})
    property bool thumbPending: false
    function validId(id: string): bool {
        return /^[0-9]+$/.test(String(id ?? ""));
    }
    function validAddress(addr: string): bool {
        return PasteUtils.validAddress(addr);
    }
    function validPinKey(key: string): bool {
        return /^[0-9]+-[0-9]+$/.test(String(key ?? ""));
    }
    function validPinFile(file: string): bool {
        if (typeof file !== "string" || root.pinDir === "")
            return false;
        return file.startsWith(root.pinDir + "/") && file.endsWith(".bin") && !file.includes("\n") && !file.includes("\0");
    }
    function parsePreview(rawPreview: string): var {
        const isImage = rawPreview.startsWith("[[ binary data");
        const preview = !isImage && rawPreview.length > 500 ? rawPreview.slice(0, 500) : rawPreview;
        const sizeMatch = isImage ? preview.match(/(\d+(?:\.\d+)?\s*[KMGT]?i?B)/) : null;
        const fmtMatch = isImage ? preview.match(/(?:binary data\s+(?:\d+(?:\.\d+)?\s*[KMGT]?i?B)\s+)([A-Za-z0-9.+-]+(?:\/[A-Za-z0-9.+-]+)?)/) : null;
        const dimsMatch = isImage ? preview.match(/(\d+x\d+)/) : null;
        const size = sizeMatch ? sizeMatch[1] : "";
        const dims = dimsMatch ? dimsMatch[1] : "";
        let mime = "image/png";
        if (fmtMatch) {
            const fmt = fmtMatch[1].toLowerCase();
            mime = fmt.indexOf("/") >= 0 ? fmt : "image/" + (fmt === "jpg" ? "jpeg" : fmt);
        }
        const bits = [];
        if (dims !== "")
            bits.push(dims);
        if (size !== "")
            bits.push(size);
        const label = isImage ? (bits.length > 0 ? bits.join(" · ") : "Image") : "";
        return {preview: preview, isImage: isImage, mime: mime, label: label, rawPreview: rawPreview};
    }
    function historyEntry(line: string): var {
        const tab = line.indexOf("\t");
        if (tab <= 0)
            return null;
        const id = line.slice(0, tab);
        if (!root.validId(id))
            return null;
        const p = root.parsePreview(line.slice(tab + 1));
        return {kind: "history", line: line, id: id, preview: p.preview, isImage: p.isImage, mime: p.mime, label: p.label, rawPreview: p.rawPreview, pinned: false};
    }
    function pinStateBusy(): bool {
        return root.pinBusy || pinsProbe.running || listProbe.running || dedupeProbe.running || pinProbe.running || unpinProbe.running;
    }
    function pinActionBusy(): bool {
        return root.pinStateBusy() || deleteProbe.running || root.deleteQueue.length > 0 || wipeProc.running;
    }
    onVisibleChanged: {
        if (visible && !wasVisible) {
            root.reset();
        } else if (!visible && !wasVisible) {
            root.cancelPendingCopy();
            root.entries = [];
            root.thumbs = {};
            root.pins = [];
            root.rawHistory = [];
            root.historyEntries = [];
            root.pinsReady = false;
            root.historyStarted = false;
        }
    }
    function cancelPendingCopy(): void {
        copyTimeout.stop();
        if (copyProbe.running)
            copyProbe.running = false;
        root.pendingCopy = null;
        root.queuedCopy = null;
        root.copyTimedOut = false;
    }
    function reset(): void {
        activeAddress = "";
        activeClass = "";
        pendingIndex = 0;
        deleteQueue = [];
        wipeConfirm = false;
        wipeChoice = 1;
        pins = [];
        pinsTimedOut = false;
        focusProbe.running = true;
        focusTimeout.restart();
        root.reloadPins();
    }
    function startHistoryLoad(): void {
        if (!root.visible || root.historyStarted)
            return;
        root.historyStarted = true;
        listProbe.running = true;
    }
    function parsePins(text: string): void {
        if (!root.visible || root.pinsTimedOut)
            return;
        const out = [];
        for (const line of text.split("\n")) {
            if (line.trim() === "")
                continue;
            const parts = line.split("\t");
            if (parts.length < 4)
                continue;
            const key = parts[0];
            const file = parts[1];
            const hash = parts[2];
            if (!root.validPinKey(key) || !root.validPinFile(file) || !/^[0-9a-f]{64}$/.test(hash))
                continue;
            let meta = null;
            try {
                meta = JSON.parse(parts.slice(3).join("\t"));
            } catch (e) {
                continue;
            }
            if (!meta || typeof meta !== "object" || Array.isArray(meta) || typeof meta.preview !== "string")
                continue;
            const p = root.parsePreview(meta.preview);
            const pinnedAt = typeof meta.pinnedAt === "number" && isFinite(meta.pinnedAt) ? meta.pinnedAt : 0;
            out.push({kind: "pin", key: key, pinFile: file, hash: hash, pinnedAt: pinnedAt, preview: p.preview, isImage: p.isImage, mime: p.mime, label: p.label, rawPreview: p.rawPreview, pinned: true});
        }
        out.sort((a, b) => b.pinnedAt - a.pinnedAt || (a.key < b.key ? 1 : a.key > b.key ? -1 : 0));
        root.pins = out;
        root.pinsReady = true;
        root.startHistoryLoad();
    }
    function parseHistory(text: string): void {
        if (!root.visible)
            return;
        const out = [];
        for (const line of text.split("\n")) {
            if (out.length >= 100)
                break;
            if (line.trim() === "")
                continue;
            if (line.length > 65536)
                continue;
            const entry = root.historyEntry(line);
            if (entry)
                out.push(entry);
        }
        root.rawHistory = out;
        root.filterHistory();
    }
    function filterHistory(): void {
        if (!root.visible || !root.pinsReady)
            return;
        const previews = {};
        for (const p of root.pins)
            previews[p.rawPreview] = true;
        const candidates = root.rawHistory.filter(e => previews[e.rawPreview] === true);
        if (candidates.length === 0) {
            root.finishHistory(root.rawHistory);
            return;
        }
        root.dedupeTimedOut = false;
        dedupeProbe.command = ["timeout", "8", "sh", "-c", 'for line in "$@"; do id=$(printf "%s" "$line" | cut -f1); case "$id" in ""|*[!0-9]*) continue;; esac; h=$(printf "%s\\n" "$line" | cliphist decode 2>/dev/null | sha256sum | cut -d" " -f1); [ -n "$h" ] && printf "%s\\t%s\\n" "$id" "$h"; done', "qs"].concat(candidates.map(e => e.line));
        dedupeProbe.running = true;
        dedupeTimeout.restart();
    }
    function applyDedupe(text: string): void {
        if (!root.visible || root.dedupeTimedOut)
            return;
        dedupeTimeout.stop();
        const dup = {};
        for (const line of text.split("\n")) {
            if (line.trim() === "")
                continue;
            const parts = line.split("\t");
            if (parts.length < 2)
                continue;
            const id = parts[0];
            const hash = parts[1];
            if (!root.validId(id) || !/^[0-9a-f]{64}$/.test(hash))
                continue;
            const entry = root.rawHistory.find(e => e.id === id);
            if (entry && root.pins.some(p => p.rawPreview === entry.rawPreview && p.hash === hash))
                dup[id] = true;
        }
        root.finishHistory(root.rawHistory.filter(e => dup[e.id] !== true));
    }
    function finishHistory(list: var): void {
        if (!root.visible)
            return;
        root.historyEntries = list;
        root.mergeEntries();
    }
    function mergeEntries(): void {
        if (!root.visible)
            return;
        const out = root.pins.concat(root.historyEntries);
        root.entries = out;
        if (out.length > 0) {
            clipList.currentIndex = Math.min(root.pendingIndex, out.length - 1);
            clipList.positionViewAtIndex(clipList.currentIndex, ListView.Contain);
        } else {
            clipList.currentIndex = -1;
        }
        root.pendingIndex = 0;
        root.requestThumbs();
    }
    function reloadPins(): void {
        root.pinsReady = false;
        root.historyStarted = false;
        root.rawHistory = [];
        root.historyEntries = [];
        root.dedupeTimedOut = false;
        pinsProbe.running = true;
        pinsTimeout.restart();
    }
    function refreshAll(): void {
        if (!root.visible)
            return;
        root.reloadPins();
    }
    function nextPinKey(): string {
        root.pinCounter = (root.pinCounter + 1) % 1000;
        return String(Date.now()) + "-" + String(root.pinCounter);
    }
    function togglePin(): void {
        if (root.wipeConfirm || root.pinActionBusy())
            return;
        const entry = root.entries[clipList.currentIndex];
        if (!entry)
            return;
        if (entry.kind === "pin")
            root.unpinEntry(entry);
        else if (entry.kind === "history")
            root.pinEntry(entry);
    }
    function pinEntry(entry: var): void {
        if (!entry || entry.kind !== "history" || !root.validId(entry.id) || root.pinDir === "")
            return;
        const key = root.nextPinKey();
        const meta = JSON.stringify({preview: entry.rawPreview, pinnedAt: Date.now()});
        root.pinBusy = true;
        root.pendingIndex = 0;
        pinProbe.command = ["timeout", "8", "sh", "-c", 'umask 077; dir=$1; key=$2; line=$3; meta=$4; mkdir -p "$dir" || exit 1; chmod 700 "$dir" || exit 1; f="$dir/$key.bin"; m="$dir/$key.json"; if ! printf "%s\\n" "$line" | cliphist decode > "$f.tmp"; then rm -f "$f.tmp"; exit 1; fi; mv -f "$f.tmp" "$f" || { rm -f "$f.tmp"; exit 1; }; if ! printf "%s" "$meta" > "$m.tmp"; then rm -f "$f" "$m.tmp"; exit 1; fi; mv -f "$m.tmp" "$m" || { rm -f "$f" "$m.tmp" "$m"; exit 1; }; printf "%s\\n" "$line" | cliphist delete >/dev/null 2>&1 || true', "qs", root.pinDir, key, entry.line, meta];
        pinProbe.running = true;
        pinTimeout.restart();
    }
    function unpinEntry(entry: var): void {
        if (!entry || entry.kind !== "pin" || !root.validPinKey(entry.key) || root.pinDir === "")
            return;
        root.pinBusy = true;
        root.pendingIndex = Math.max(0, root.pins.length - 1);
        unpinProbe.command = ["timeout", "8", "sh", "-c", 'dir=$1; key=$2; f="$dir/$key.bin"; m="$dir/$key.json"; [ -f "$f" ] || exit 1; cliphist store < "$f" || exit 1; rm -f "$f" "$m"; exit 0', "qs", root.pinDir, entry.key];
        unpinProbe.running = true;
        unpinTimeout.restart();
    }
    function requestThumbs(): void {
        if (root.thumbDir === "")
            return;
        if (thumbProbe.running) {
            root.thumbPending = true;
            return;
        }
        const lines = [];
        for (let i = 0; i < root.entries.length && lines.length < 10; i++) {
            const e = root.entries[i];
            if (e && e.kind === "history" && e.isImage && root.validId(e.id) && !root.thumbs[e.id])
                lines.push(e.line);
        }
        if (lines.length === 0)
            return;
        thumbProbe.command = ["sh", "-c", 'dir="$1"; shift; mkdir -p "$dir"; chmod 700 "$dir"; for line in "$@"; do id=$(printf "%s" "$line" | cut -f1); f="$dir/$id.png"; if [ ! -s "$f" ]; then printf "%s\\n" "$line" | cliphist decode > "$f" 2>/dev/null; fi; if [ -s "$f" ]; then printf "%s\\t%s\\n" "$id" "$f"; fi; done', "qs", root.thumbDir].concat(lines);
        thumbProbe.running = true;
        thumbTimeout.restart();
    }
    function applyThumbs(text: string): void {
        const next = Object.assign({}, root.thumbs);
        let changed = false;
        for (const line of text.split("\n")) {
            if (line.trim() === "")
                continue;
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const id = line.slice(0, tab);
            if (!root.validId(id))
                continue;
            next[id] = line.slice(tab + 1);
            changed = true;
        }
        if (changed)
            root.thumbs = next;
    }
    function stepSelection(dir: int): void {
        root.wipeConfirm = false;
        stepListView(clipList, dir);
    }
    function confirm(): void {
        if (root.wipeConfirm)
            root.confirmWipe();
        else
            root.pasteSelected();
    }
    function pasteSelected(): void {
        const entry = root.entries[clipList.currentIndex];
        if (entry)
            root.copySelection(entry);
    }
    function deleteSelected(): void {
        const entry = root.entries[clipList.currentIndex];
        if (entry)
            root.deleteEntry(entry);
    }
    function deleteEntry(entry: var): void {
        if (!entry || entry.kind === "pin" || root.pinStateBusy())
            return;
        root.pendingIndex = Math.max(0, clipList.currentIndex);
        root.wipeConfirm = false;
        root.deleteQueue.push(entry.line);
        if (entry.id !== undefined && entry.id !== "" && root.validId(entry.id)) {
            if (root.thumbDir !== "")
                Quickshell.execDetached(["rm", "-f", root.thumbDir + "/" + entry.id + ".png"]);
            if (root.thumbs[entry.id]) {
                const next = Object.assign({}, root.thumbs);
                delete next[entry.id];
                root.thumbs = next;
            }
        }
        root.runNextDelete();
    }
    function runNextDelete(): void {
        if (deleteProbe.running || root.deleteQueue.length === 0)
            return;
        deleteProbe.command = ["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "qs", root.deleteQueue[0]];
        deleteProbe.running = true;
        deleteTimeout.restart();
    }
    function requestWipe(): void {
        if (root.pinActionBusy())
            return;
        root.wipeConfirm = true;
        root.wipeChoice = 1;
    }
    function confirmWipe(): void {
        const wipe = root.wipeChoice === 1;
        root.wipeConfirm = false;
        if (!wipe || wipeProc.running)
            return;
        bar.closePopups();
        if (root.thumbDir === "" || !root.thumbDir.endsWith("/qs-cliphist-thumbs"))
            return;
        root.wipeTimedOut = false;
        wipeProc.command = ["timeout", "10", "sh", "-c", 'cliphist wipe; rc=$?; if [ "$rc" -eq 0 ]; then rm -f "$1"/*.png; fi; exit "$rc"', "qs", root.thumbDir];
        wipeProc.running = true;
        wipeTimeout.restart();
    }
    function copySelection(entry: var): void {
        if (!entry || root.pinStateBusy())
            return;
        if (copyProbe.running) {
            root.queuedCopy = entry;
            return;
        }
        root.pendingCopy = entry;
        root.queuedCopy = null;
        const mime = entry.mime || "image/png";
        if (entry.kind === "pin") {
            if (entry.isImage)
                copyProbe.command = ["sh", "-c", 'wl-copy -t "$2" < "$1"', "qs", entry.pinFile, mime];
            else
                copyProbe.command = ["sh", "-c", 'wl-copy < "$1"', "qs", entry.pinFile];
        } else if (entry.isImage) {
            copyProbe.command = ["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy -t "$2"', "qs", entry.line, mime];
        } else {
            copyProbe.command = ["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy', "qs", entry.line];
        }
        copyProbe.running = true;
        copyTimeout.restart();
    }
    property var pendingCopy: null
    property var queuedCopy: null
    property bool copyTimedOut: false
    Timer {
        id: copyTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (copyProbe.running) {
                root.copyTimedOut = true;
                copyProbe.running = false;
            }
        }
    }
    Process {
        id: pinsProbe
        command: ["timeout", "8", "sh", "-c", 'dir="$1"; [ -d "$dir" ] || exit 0; for m in "$dir"/*.json; do [ -f "$m" ] || continue; k=${m##*/}; k=${k%.json}; b="$dir/$k.bin"; [ -f "$b" ] || continue; h=$(sha256sum "$b" | cut -d" " -f1); [ -n "$h" ] || continue; meta=$(cat "$m" 2>/dev/null) || continue; printf "%s\\t%s\\t%s\\t%s\\n" "$k" "$b" "$h" "$meta"; done', "qs", root.pinDir]
        stdout: StdioCollector {
            onStreamFinished: root.parsePins(text)
        }
        onExited: exitCode => {
            pinsTimeout.stop();
            if (root.pinsTimedOut) {
                root.pinsTimedOut = false;
                return;
            }
            if (!root.visible)
                return;
            if (!root.pinsReady) {
                root.pins = [];
                root.pinsReady = true;
            }
            root.startHistoryLoad();
        }
    }
    Timer {
        id: pinsTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (!pinsProbe.running)
                return;
            root.pinsTimedOut = true;
            pinsProbe.running = false;
            if (root.visible) {
                root.pins = [];
                root.pinsReady = true;
                root.startHistoryLoad();
            }
        }
    }
    Process {
        id: pinProbe
        onExited: exitCode => {
            pinTimeout.stop();
            if (root.pinTimedOut) {
                root.pinTimedOut = false;
                return;
            }
            root.pinBusy = false;
            if (exitCode !== 0)
                Services.Notifs.notify({app: "clipboard", summary: "Pin failed", body: "cliphist decode failed", timeout: 5000});
            if (root.visible)
                root.refreshAll();
        }
    }
    Timer {
        id: pinTimeout
        interval: 10000
        repeat: false
        onTriggered: {
            if (!pinProbe.running)
                return;
            root.pinTimedOut = true;
            pinProbe.running = false;
            root.pinBusy = false;
            Services.Notifs.notify({app: "clipboard", summary: "Pin timed out", body: "cliphist decode hung", timeout: 5000});
            if (root.visible)
                root.refreshAll();
        }
    }
    Process {
        id: unpinProbe
        onExited: exitCode => {
            unpinTimeout.stop();
            if (root.unpinTimedOut) {
                root.unpinTimedOut = false;
                return;
            }
            root.pinBusy = false;
            if (exitCode !== 0) {
                root.pendingIndex = 0;
                Services.Notifs.notify({app: "clipboard", summary: "Unpin failed", body: "cliphist store failed", timeout: 5000});
            }
            if (root.visible)
                root.refreshAll();
        }
    }
    Timer {
        id: unpinTimeout
        interval: 10000
        repeat: false
        onTriggered: {
            if (!unpinProbe.running)
                return;
            root.unpinTimedOut = true;
            unpinProbe.running = false;
            root.pinBusy = false;
            root.pendingIndex = 0;
            Services.Notifs.notify({app: "clipboard", summary: "Unpin timed out", body: "cliphist store hung", timeout: 5000});
            if (root.visible)
                root.refreshAll();
        }
    }
    Process {
        id: dedupeProbe
        stdout: StdioCollector {
            onStreamFinished: root.applyDedupe(text)
        }
        onExited: {
            dedupeTimeout.stop();
            if (root.dedupeTimedOut) {
                root.dedupeTimedOut = false;
                return;
            }
        }
    }
    Timer {
        id: dedupeTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (!dedupeProbe.running)
                return;
            root.dedupeTimedOut = true;
            dedupeProbe.running = false;
            if (root.visible)
                root.finishHistory(root.rawHistory);
        }
    }
    Process {
        id: wipeProc
        onExited: exitCode => {
            wipeTimeout.stop();
            if (root.wipeTimedOut) {
                root.wipeTimedOut = false;
                return;
            }
            if (exitCode === 0) {
                root.thumbs = {};
                return;
            }
            Services.Notifs.notify({app: "clipboard", summary: "Wipe failed", body: exitCode === 124 ? "cliphist wipe timed out" : "cliphist wipe failed", timeout: 5000});
        }
    }
    Timer {
        id: wipeTimeout
        interval: 12000
        repeat: false
        onTriggered: {
            if (!wipeProc.running)
                return;
            root.wipeTimedOut = true;
            wipeProc.running = false;
            Services.Notifs.notify({app: "clipboard", summary: "Wipe timed out", body: "cliphist wipe hung", timeout: 5000});
        }
    }
    Process {
        id: deleteProbe
        onExited: exitCode => {
            deleteTimeout.stop();
            if (root.deleteTimedOut) {
                root.deleteTimedOut = false;
                return;
            }
            root.deleteQueue.shift();
            if (exitCode !== 0) {
                root.deleteQueue = [];
                Services.Notifs.notify({app: "clipboard", summary: "Delete failed", body: "cliphist delete failed", timeout: 5000});
                listProbe.running = true;
                return;
            }
            if (root.deleteQueue.length > 0)
                root.runNextDelete();
            else
                listProbe.running = true;
        }
    }
    Timer {
        id: deleteTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (!deleteProbe.running)
                return;
            root.deleteTimedOut = true;
            deleteProbe.running = false;
            root.deleteQueue = [];
            Services.Notifs.notify({app: "clipboard", summary: "Delete timed out", body: "cliphist delete hung", timeout: 5000});
            listProbe.running = true;
        }
    }
    Process {
        id: copyProbe
        onExited: exitCode => {
            copyTimeout.stop();
            if (root.copyTimedOut) {
                root.copyTimedOut = false;
                root.pendingCopy = null;
                root.queuedCopy = null;
                Services.Notifs.notify({app: "clipboard", summary: "Copy timed out", body: "cliphist decode or wl-copy hung", timeout: 5000});
                return;
            }
            const entry = root.pendingCopy;
            root.pendingCopy = null;
            if (root.queuedCopy !== null) {
                const next = root.queuedCopy;
                root.queuedCopy = null;
                root.copySelection(next);
                return;
            }
            if (!entry)
                return;
            if (exitCode !== 0) {
                Services.Notifs.notify({app: "clipboard", summary: "Copy failed", body: "cliphist decode or wl-copy failed", timeout: 5000});
                return;
            }
            bar.closePopups();
            pasteTimer.start();
        }
    }
    Timer {
        id: pasteTimer
        interval: Services.Theme.grabDelay
        repeat: false
        onTriggered: root.pasteIntoActive()
    }
    function pasteIntoActive(): void {
        if (!root.validAddress(root.activeAddress)) {
            Services.Notifs.notify({app: "clipboard", summary: "Copied to clipboard", body: "No target window to paste into", timeout: 5000});
            return;
        }
        const mods = PasteUtils.pasteMods(root.activeClass);
        Hyprland.dispatch("hl.dsp.send_shortcut({ mods = \"" + mods + "\", key = \"V\", window = \"address:" + root.activeAddress + "\" })");
    }
    Process {
        id: focusProbe
        command: ["sh", "-c", "hyprctl activewindow -j 2>/dev/null | jq -r '[.address,.class] | @tsv' 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const r = PasteUtils.parseFocusProbe(text);
                root.activeAddress = r.address;
                root.activeClass = r.winClass;
            }
        }
        onExited: focusTimeout.stop()
    }
    Timer {
        id: focusTimeout
        interval: 5000
        repeat: false
        onTriggered: {
            if (!focusProbe.running)
                return;
            focusProbe.running = false;
            root.activeAddress = "";
            root.activeClass = "";
        }
    }
    Process {
        id: listProbe
        command: ["timeout", "8", "sh", "-c", "cliphist list 2>/dev/null | head -n 200 | head -c 1048576"]
        onRunningChanged: {
            if (listProbe.running)
                listTimeout.restart();
            else
                listTimeout.stop();
        }
        stdout: StdioCollector {
            onStreamFinished: root.parseHistory(text)
        }
    }
    Timer {
        id: listTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (listProbe.running)
                listProbe.running = false;
        }
    }
    Process {
        id: thumbProbe
        stdout: StdioCollector {
            onStreamFinished: root.applyThumbs(text)
        }
        onExited: {
            thumbTimeout.stop();
            if (root.thumbPending) {
                root.thumbPending = false;
                root.requestThumbs();
            }
        }
    }
    Timer {
        id: thumbTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (!thumbProbe.running)
                return;
            thumbProbe.running = false;
            root.thumbPending = false;
            Services.Notifs.notify({app: "clipboard", summary: "Thumbnails timed out", body: "cliphist decode hung", timeout: 5000});
        }
    }
    PopupCard {
        Text {
            id: title
            x: 10
            width: parent.width - 10
            text: "Clipboard"
            color: Services.Theme.fg
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
            elide: Text.ElideRight
        }
        ListView {
            id: clipList
            width: parent.width
            height: Services.Theme.listHeight(Services.Theme.listVisible)
            clip: true
            model: root.entries
            spacing: Services.Theme.listSpacing
            onCountChanged: clampListView(clipList)
            delegate: ResultRow {
                id: row
                required property var modelData
                required property int index
                rowHeight: modelData.isImage ? 80 : Services.Theme.rowHeight
                selected: clipList.currentIndex === index
                onClicked: {
                    clipList.currentIndex = index;
                    root.pasteSelected();
                }
                Image {
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                        leftMargin: 10
                        topMargin: 6
                        bottomMargin: 6
                    }
                    width: 144
                    readonly property string thumbSource: !modelData.isImage ? "" : modelData.kind === "pin" ? "file://" + modelData.pinFile : root.thumbs[modelData.id] ? "file://" + root.thumbs[modelData.id] : ""
                    source: thumbSource
                    visible: modelData.isImage && thumbSource !== ""
                    asynchronous: true
                    cache: true
                    smooth: true
                    sourceSize.width: 288
                    fillMode: Image.PreserveAspectFit
                    horizontalAlignment: Image.AlignLeft
                    verticalAlignment: Image.AlignVCenter
                }
                Text {
                    visible: modelData.isImage
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: 164
                    }
                    width: parent.width - 204
                    text: modelData.label
                    color: row.selected ? Services.Theme.accentFg : row.isHovered ? Services.Theme.fg : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px12
                    elide: Text.ElideRight
                }
                Text {
                    visible: !modelData.isImage
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: 10
                    }
                    width: parent.width - 56
                    text: modelData.preview !== "" ? modelData.preview : "󰆏 Image"
                    color: row.selected ? Services.Theme.accentFg : row.isHovered ? Services.Theme.fg : Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px12
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: deleteArea
                    visible: !modelData.pinned
                    anchors {
                        top: parent.top
                        bottom: parent.bottom
                        right: parent.right
                    }
                    width: 36
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.deleteEntry(modelData)
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: row.selected ? Services.Theme.accentFg : deleteArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                    }
                }
                Text {
                    visible: modelData.pinned
                    anchors {
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: "󰐃"
                    color: row.selected ? Services.Theme.accentFg : Services.Theme.accent
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px12
                }
            }
        }
        Rectangle {
            width: parent.width
            height: Services.Theme.rowHeight
            color: Services.Theme.surface
            Text {
                anchors.centerIn: parent
                visible: !root.wipeConfirm
                text: "Wipe history"
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px12
            }
            MouseArea {
                anchors.fill: parent
                visible: !root.wipeConfirm
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestWipe()
            }
            ConfirmRow {
                anchors.fill: parent
                visible: root.wipeConfirm
                choice: root.wipeChoice
                noLabel: "No"
                yesLabel: "Yes"
                onPicked: index => {
                    root.wipeChoice = index;
                    root.confirmWipe();
                }
            }
        }
        HintText {
            id: hint
            text: "d delete · p pin · D wipe"
        }
    }
}
