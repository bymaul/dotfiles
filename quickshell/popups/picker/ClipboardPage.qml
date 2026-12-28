import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"
import "../../services" as Services
Item {
    id: root
    required property var popup
    required property var bar
    property string query: ""
    width: parent ? parent.width : 0
    implicitHeight: layout.implicitHeight
    height: implicitHeight
    function notify(summary: string, body: string): void {
        Services.Notifs.notify({app: "clipboard", summary: summary, body: body, timeout: 5000});
    }
    function clipboardStatus(): string {
        const count = root.entries.length;
        const items = count + (count === 1 ? " item" : " items");
        if (root.pins.length === 0)
            return items;
        return items + " · " + root.pins.length + " pinned";
    }
    function cancelIfNeeded(): bool {
        if (root.wipeConfirm) {
            root.wipeConfirm = false;
            return true;
        }
        root.cancelPendingCopy();
        pasteTimer.stop();
        return false;
    }
    onQueryChanged: {
        if (root.visible)
            root.applyFilter();
    }
    ListNavKeys {
        host: root
        navActive: !root.popup.searching
        step: dir => root.stepSelection(dir)
        confirm: () => root.confirm()
        remove: () => root.deleteSelected()
    }
    Shortcut { sequence: "Shift+D"; enabled: root.visible && !root.popup.searching; onActivated: root.requestWipe() }
    Shortcut { sequence: "p"; autoRepeat: false; enabled: root.visible && !root.popup.searching && !root.wipeConfirm; onActivated: root.togglePin() }
    Shortcut { sequences: ["h", "Left"]; enabled: root.visible && !root.popup.searching && root.wipeConfirm; onActivated: root.wipeChoice = 0 }
    Shortcut { sequences: ["l", "Right"]; enabled: root.visible && !root.popup.searching && root.wipeConfirm; onActivated: root.wipeChoice = 1 }
    property var allEntries: []
    property var entries: []
    property int pendingIndex: 0
    property var deleteQueue: []
    property bool wipeConfirm: false
    property int wipeChoice: 1
    PasteTarget {
        id: target
    }
    readonly property string pinDir: Services.Paths.dataPath("clipboard-pins")
    property var pins: []
    property var rawHistory: []
    property var historyEntries: []
    property bool pinsReady: false
    property bool historyStarted: false
    property bool pinBusy: false
    property int pinCounter: 0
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
        if (visible) {
            root.reset();
        } else {
            root.cancelPendingCopy();
            root.allEntries = [];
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
        copyProbe.cancel();
        root.pendingCopy = null;
        root.queuedCopy = null;
    }
    function reset(): void {
        target.cancelProbe();
        target.probe();
        pendingIndex = 0;
        deleteQueue = [];
        wipeConfirm = false;
        wipeChoice = 1;
        pins = [];
        root.reloadPins();
    }
    function startHistoryLoad(): void {
        if (!root.visible || root.historyStarted)
            return;
        root.historyStarted = true;
        listProbe.start();
    }
    function parsePins(text: string): void {
        if (!root.visible || pinsProbe.timedOut)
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
        dedupeProbe.command = ["timeout", "8", "sh", "-c", 'for line in "$@"; do id=$(printf "%s" "$line" | cut -f1); case "$id" in ""|*[!0-9]*) continue;; esac; h=$(printf "%s\\n" "$line" | cliphist decode 2>/dev/null | sha256sum | cut -d" " -f1); [ -n "$h" ] && printf "%s\\t%s\\n" "$id" "$h"; done', "qs"].concat(candidates.map(e => e.line));
        dedupeProbe.start();
    }
    function applyDedupe(text: string): void {
        if (!root.visible || dedupeProbe.timedOut)
            return;
        dedupeProbe.stopTimer();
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
        root.allEntries = root.pins.concat(root.historyEntries);
        root.applyFilter();
        root.requestThumbs();
    }
    function applyFilter(): void {
        const tokens = String(root.query ?? "").trim().toLowerCase().split(/\s+/).filter(t => t !== "");
        const current = root.entries[clipList.currentIndex] ?? null;
        const currentKey = current ? (current.kind === "pin" ? "pin:" + current.key : "hist:" + current.id) : "";
        const out = tokens.length === 0 ? root.allEntries.slice() : root.allEntries.filter(e => {
            const hay = [String(e.preview ?? ""), String(e.label ?? ""), String(e.mime ?? ""), String(e.kind ?? "")].join(" ").toLowerCase();
            for (const t of tokens) {
                if (hay.indexOf(t) < 0)
                    return false;
            }
            return true;
        });
        root.entries = out;
        if (out.length > 0) {
            let idx = currentKey !== "" ? out.findIndex(e => (e.kind === "pin" ? "pin:" + e.key : "hist:" + e.id) === currentKey) : -1;
            if (idx < 0)
                idx = Math.min(root.pendingIndex, out.length - 1);
            clipList.currentIndex = Math.max(0, idx);
            clipList.positionViewAtIndex(clipList.currentIndex, ListView.Contain);
        } else {
            clipList.currentIndex = -1;
        }
        root.pendingIndex = 0;
    }
    function reloadPins(): void {
        root.pinsReady = false;
        root.historyStarted = false;
        root.rawHistory = [];
        root.historyEntries = [];
        pinsProbe.start();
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
        pinProbe.start();
    }
    function unpinEntry(entry: var): void {
        if (!entry || entry.kind !== "pin" || !root.validPinKey(entry.key) || root.pinDir === "")
            return;
        root.pinBusy = true;
        root.pendingIndex = Math.max(0, root.pins.length - 1);
        unpinProbe.command = ["timeout", "8", "sh", "-c", 'dir=$1; key=$2; f="$dir/$key.bin"; m="$dir/$key.json"; [ -f "$f" ] || exit 1; cliphist store < "$f" || exit 1; rm -f "$f" "$m"; exit 0', "qs", root.pinDir, entry.key];
        unpinProbe.start();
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
        thumbProbe.start();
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
        root.popup.stepListView(clipList, dir);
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
        deleteProbe.start();
    }
    function requestWipe(): void {
        if (root.pinActionBusy())
            return;
        root.popup.clearSearch();
        root.wipeConfirm = true;
        root.wipeChoice = 1;
    }
    function confirmWipe(): void {
        const wipe = root.wipeChoice === 1;
        root.wipeConfirm = false;
        if (!wipe || wipeProc.running)
            return;
        root.bar.popupManager.closePopups();
        if (root.thumbDir === "" || !root.thumbDir.endsWith("/qs-cliphist-thumbs"))
            return;
        wipeProc.command = ["timeout", "10", "sh", "-c", 'cliphist wipe; rc=$?; if [ "$rc" -eq 0 ]; then rm -f "$1"/*.png; fi; exit "$rc"', "qs", root.thumbDir];
        wipeProc.start();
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
        copyProbe.start();
    }
    property var pendingCopy: null
    property var queuedCopy: null
    TimedProcess {
        id: copyProbe
        timeoutMs: 8000
        onTimeout: {
            root.pendingCopy = null;
            root.queuedCopy = null;
            root.notify("Copy timed out", "cliphist decode or wl-copy hung");
        }
        onCompleted: exitCode => {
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
                root.notify("Copy failed", "cliphist decode or wl-copy failed");
                return;
            }
            root.bar.popupManager.closePopups();
            pasteTimer.start();
        }
    }
    TimedProcess {
        id: pinsProbe
        timeoutMs: 8000
        command: ["timeout", "8", "sh", "-c", 'dir="$1"; [ -d "$dir" ] || exit 0; for m in "$dir"/*.json; do [ -f "$m" ] || continue; k=${m##*/}; k=${k%.json}; b="$dir/$k.bin"; [ -f "$b" ] || continue; h=$(sha256sum "$b" | cut -d" " -f1); [ -n "$h" ] || continue; meta=$(cat "$m" 2>/dev/null) || continue; printf "%s\\t%s\\t%s\\t%s\\n" "$k" "$b" "$h" "$meta"; done', "qs", root.pinDir]
        stdout: StdioCollector {
            onStreamFinished: root.parsePins(text)
        }
        onTimeout: {
            if (root.visible) {
                root.pins = [];
                root.pinsReady = true;
                root.startHistoryLoad();
            }
        }
        onCompleted: exitCode => {
            if (!root.visible)
                return;
            if (!root.pinsReady) {
                root.pins = [];
                root.pinsReady = true;
            }
            root.startHistoryLoad();
        }
    }
    TimedProcess {
        id: pinProbe
        timeoutMs: 10000
        onTimeout: {
            root.pinBusy = false;
            root.notify("Pin timed out", "cliphist decode hung");
            if (root.visible)
                root.refreshAll();
        }
        onCompleted: exitCode => {
            root.pinBusy = false;
            if (exitCode !== 0)
                root.notify("Pin failed", "cliphist decode failed");
            if (root.visible)
                root.refreshAll();
        }
    }
    TimedProcess {
        id: unpinProbe
        timeoutMs: 10000
        onTimeout: {
            root.pinBusy = false;
            root.pendingIndex = 0;
            root.notify("Unpin timed out", "cliphist store hung");
            if (root.visible)
                root.refreshAll();
        }
        onCompleted: exitCode => {
            root.pinBusy = false;
            if (exitCode !== 0) {
                root.pendingIndex = 0;
                root.notify("Unpin failed", "cliphist store failed");
            }
            if (root.visible)
                root.refreshAll();
        }
    }
    TimedProcess {
        id: dedupeProbe
        timeoutMs: 8000
        stdout: StdioCollector {
            onStreamFinished: root.applyDedupe(text)
        }
        onTimeout: {
            if (root.visible)
                root.finishHistory(root.rawHistory);
        }
    }
    TimedProcess {
        id: wipeProc
        timeoutMs: 12000
        onTimeout: root.notify("Wipe timed out", "cliphist wipe hung")
        onCompleted: exitCode => {
            if (exitCode === 0) {
                root.thumbs = {};
                return;
            }
            root.notify("Wipe failed", exitCode === 124 ? "cliphist wipe timed out" : "cliphist wipe failed");
        }
    }
    TimedProcess {
        id: deleteProbe
        timeoutMs: 8000
        onTimeout: {
            root.deleteQueue = [];
            root.notify("Delete timed out", "cliphist delete hung");
            listProbe.start();
        }
        onCompleted: exitCode => {
            root.deleteQueue.shift();
            if (exitCode !== 0) {
                root.deleteQueue = [];
                root.notify("Delete failed", "cliphist delete failed");
                listProbe.start();
                return;
            }
            if (root.deleteQueue.length > 0)
                root.runNextDelete();
            else
                listProbe.start();
        }
    }
    Timer {
        id: pasteTimer
        interval: Services.Theme.grabDelay
        repeat: false
        onTriggered: root.pasteIntoActive()
    }
    function pasteIntoActive(): void {
        if (!target.paste())
            root.notify("Copied to clipboard", "No target window to paste into");
    }
    TimedProcess {
        id: listProbe
        timeoutMs: 8000
        command: ["timeout", "8", "sh", "-c", "cliphist list 2>/dev/null | head -n 200 | head -c 1048576"]
        stdout: StdioCollector {
            onStreamFinished: root.parseHistory(text)
        }
    }
    TimedProcess {
        id: thumbProbe
        timeoutMs: 8000
        stdout: StdioCollector {
            onStreamFinished: root.applyThumbs(text)
        }
        onTimeout: {
            root.thumbPending = false;
            root.notify("Thumbnails timed out", "cliphist decode hung");
        }
        onCompleted: {
            if (root.thumbPending) {
                root.thumbPending = false;
                root.requestThumbs();
            }
        }
    }
    Column {
        id: layout
        width: parent.width
        spacing: Services.Theme.popupSpacing
        Text {
            width: parent.width
            text: root.clipboardStatus()
            color: Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px11
            elide: Text.ElideRight
        }
        ListView {
            id: clipList
            width: parent.width
            height: Services.Theme.listHeight(Services.Theme.listVisible)
            clip: true
            model: root.entries
            spacing: Services.Theme.listSpacing
            onCountChanged: root.popup.clampListView(clipList)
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
    }
}
