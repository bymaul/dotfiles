import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"
import "../../components/FilterUtils.js" as FilterUtils
import "../../services" as Services
import "../../emoji/emoji.js" as EmojiData
Item {
    id: root
    required property var popup
    required property var bar
    property string query: ""
    width: parent ? parent.width : 0
    implicitHeight: resultGrid.height
    height: implicitHeight
    readonly property int gridCols: 10
    readonly property int gridRows: 9
    function notify(summary: string, body: string, timeout: int): void {
        Services.Notifs.notify({app: "emoji", summary: summary, body: body, timeout: timeout});
    }
    onQueryChanged: filter.schedule()
    Shortcut { sequences: ["Down", "j"]; enabled: root.visible && !root.popup.searching; onActivated: root.stepSelection(1, root.gridCols) }
    Shortcut { sequences: ["Up", "k"]; enabled: root.visible && !root.popup.searching; onActivated: root.stepSelection(-1, root.gridCols) }
    Shortcut { sequences: ["Left", "h"]; enabled: root.visible && !root.popup.searching; onActivated: root.stepSelection(-1, 1) }
    Shortcut { sequences: ["Right", "l"]; enabled: root.visible && !root.popup.searching; onActivated: root.stepSelection(1, 1) }
    Shortcut { sequences: ["Return", "Enter"]; enabled: root.visible && !root.popup.searching; onActivated: root.pick() }
    property var entries: []
    PasteTarget {
        id: target
    }
    readonly property string runtimeDir: {
        const r = Quickshell.env("XDG_RUNTIME_DIR") ?? "";
        if (r !== "")
            return r;
        const home = Quickshell.env("HOME") ?? "";
        if (home !== "")
            return home + "/.cache";
        return "";
    }
    property string clipTmp: root.runtimeDir === "" ? "" : root.runtimeDir + "/qs-emoji-clip-restore"
    FilterState {
        id: filter
        onRefilterRequested: {
            if (root.visible)
                root.refilter();
        }
    }
    function groupRank(g: int): int {
        if (g < 0)
            return 99;
        if (g <= 1)
            return g;
        if (g === 2)
            return 0;
        if (g <= 9)
            return g - 1;
        return 99;
    }
    onVisibleChanged: {
        if (visible) {
            root.loadRecents();
            filter.selMoved = false;
            root.pendingEmoji = "";
            target.cancelProbe();
            target.probe();
            root.refilter();
        } else {
            root.entries = [];
            target.stopProbe();
        }
    }

    property var recents: []
    property bool recentsLoaded: false
    property bool recentsLoading: false
    property bool recentsLoadDone: false
    readonly property string recentsFile: Services.Paths.dataPath("emoji-recents.json")
    onRecentsChanged: {
        if (root.visible)
            root.refilter();
    }
    function loadRecents(): void {
        if (root.recentsLoaded || root.recentsLoading)
            return;
        if (root.recentsFile === "")
            return;
        root.recentsLoading = true;
        recentsReader.running = true;
    }
    function recordEmoji(ch: string): void {
        if (typeof ch !== "string" || ch === "" || ch.length > 32)
            return;
        if (root.recentsFile === "")
            return;
        root.recents = [ch].concat(root.recents.filter(c => c !== ch)).slice(0, 30);
        recentsWriter.write(root.recentsFile, JSON.stringify(root.recents), false);
    }
    Services.AtomicWriter {
        id: recentsWriter
    }
    Process {
        id: recentsReader
        command: Services.Paths.boundedReadCommand(root.recentsFile, 65536)
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.recentsLoadDone)
                    return;
                root.recentsLoadDone = true;
                const duringLoad = root.recents.slice();
                try {
                    if (text.length > 65536)
                        throw "history file too large";
                    const arr = JSON.parse(text);
                    if (Array.isArray(arr)) {
                        const fromFile = arr.filter(c => typeof c === "string" && c !== "" && c.length <= 32).slice(0, 30);
                        const seen = new Set();
                        const merged = [];
                        for (const c of duringLoad.concat(fromFile)) {
                            if (seen.has(c))
                                continue;
                            seen.add(c);
                            merged.push(c);
                            if (merged.length >= 30)
                                break;
                        }
                        root.recents = merged;
                    }
                } catch (_) {
                    if (duringLoad.length > 0)
                        root.recents = duringLoad.slice(0, 30);
                }
                root.recentsLoading = false;
                root.recentsLoaded = true;
            }
        }
        onExited: exitCode => {
            if (root.recentsLoadDone)
                return;
            root.recentsLoadDone = true;
            if (root.recentsLoading) {
                root.recentsLoading = false;
                root.recentsLoaded = true;
            }
        }
    }
    function stepSelection(dir: int, stride: int): void {
        filter.flush();
        root.popup.stepListView(resultGrid, dir, stride);
        filter.selMoved = true;
    }
    function refilter(): void {
        const q = String(root.query ?? "").toLowerCase().trim().slice(0, 256);
        const main = [];
        for (const e of EmojiData.EMOJI) {
            const score = FilterUtils.matchScoreLn(e[2], q);
            if (score < 3)
                main.push({ch: e[0], name: e[1], g: e[3], key: e[0], score: q === "" ? 1 : score});
        }
        main.sort((a, b) => (a.score - b.score) || (root.groupRank(a.g) - root.groupRank(b.g)) || ((a.name < b.name) ? -1 : (a.name > b.name) ? 1 : 0));
        let out = main.slice(0, Services.Theme.resultMax * 5);
        if (q === "") {
            const seen = new Set();
            const head = [];
            for (const ch of root.recents) {
                if (seen.has(ch))
                    continue;
                seen.add(ch);
                const e = root.entryFor(ch);
                if (e)
                    head.push({ch: ch, name: e[1], g: e[3], key: ch, score: 0});
            }
            out = head.concat(main.filter(m => !seen.has(m.ch))).slice(0, Services.Theme.resultMax * 5);
        }
        root.applyResults(out);
    }
    property var emojiByChar: null
    function entryFor(ch: string): var {
        if (!root.emojiByChar) {
            const m = Object.create(null);
            for (const e of EmojiData.EMOJI)
                m[e[0]] = e;
            root.emojiByChar = m;
        }
        return root.emojiByChar[ch] ?? null;
    }
    function applyResults(out: var): void {
        const idx = filter.keptIndex((root.entries[resultGrid.currentIndex] ?? {}).key ?? "", out);
        root.entries = out;
        if (out.length > 0) {
            resultGrid.currentIndex = Math.min(idx, out.length - 1);
            resultGrid.positionViewAtIndex(resultGrid.currentIndex, GridView.Contain);
        } else {
            resultGrid.currentIndex = -1;
        }
    }
    function pick(): void {
        filter.flush();
        const entry = root.entries[resultGrid.currentIndex];
        if (!entry || saveProbe.running || restoreProbe.running || pasteTimer.running || restoreTimer.running)
            return;
        if (!target.valid) {
            root.notify("No target window", "", Services.Theme.osdTimeout);
            return;
        }
        if (typeof entry.ch !== "string" || entry.ch === "" || entry.ch.length > 32)
            return;
        if (root.clipTmp === "" || !root.clipTmp.endsWith("/qs-emoji-clip-restore")) {
            root.notify("Emoji unavailable", "No private runtime directory", Services.Theme.osdTimeout);
            return;
        }
        root.recordEmoji(entry.ch);
        root.pendingEmoji = entry.ch;
        saveProbe.command = ["sh", "-c", 'umask 077; f="$1"; e="$2"; rm -f "$f" "$f.type" "$f.maxid"; cliphist list 2>/dev/null | head -n 1 | cut -f1 > "$f.maxid"; if t=$(wl-paste --list-types 2>/dev/null | head -n 1) && [ -n "$t" ]; then printf "%s" "$t" > "$f.type"; wl-paste -t "$t" > "$f" 2>/dev/null || rm -f "$f" "$f.type"; fi; printf "%s" "$e" | wl-copy', "qs", root.clipTmp, entry.ch];
        saveProbe.start();
    }
    TimedProcess {
        id: saveProbe
        timeoutMs: 8000
        onTimeout: root.notify("Copy timed out", "wl-copy hung", 5000)
        onCompleted: exitCode => {
            if (exitCode !== 0) {
                root.notify("Copy failed", "wl-copy failed", 5000);
                return;
            }
            root.bar.popupManager.closePopups();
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
        if (!target.paste())
            return;
        restoreTimer.start();
    }
    Timer {
        id: restoreTimer
        interval: 500
        repeat: false
        onTriggered: {
            restoreProbe.command = ["sh", "-c", 'umask 077; f="$1"; e="$2"; if [ "$(wl-paste 2>/dev/null)" != "$e" ]; then rm -f "$f" "$f.type" "$f.maxid" "$f.all"; exit 0; fi; if [ -f "$f.type" ] && [ -f "$f" ]; then t=$(cat "$f.type"); case "$t" in text/*|TEXT|STRING|UTF8_STRING) wl-copy < "$f";; *) wl-copy -t "$t" < "$f";; esac 2>/dev/null || wl-copy < "$f"; else wl-copy --clear; fi; sleep 0.3; cliphist list 2>/dev/null > "$f.all"; line=$(grep -F -- "$e" "$f.all" 2>/dev/null | tail -n 1); [ -n "$line" ] && printf "%s\\n" "$line" | cliphist delete; rm -f "$f" "$f.type" "$f.maxid" "$f.all"', "qs", root.clipTmp, root.pendingEmoji];
            restoreProbe.start();
        }
    }
    property string pendingEmoji: ""
    TimedProcess {
        id: restoreProbe
        timeoutMs: 8000
        onTimeout: root.notify("Clipboard restore timed out", "", 5000)
        onCompleted: exitCode => {
            if (exitCode !== 0)
                root.notify("Clipboard restore failed", "", 5000);
        }
    }
    GridView {
        id: resultGrid
        width: parent.width
        height: cellHeight * root.gridRows
        clip: true
        model: root.entries
        cellWidth: width / root.gridCols
        cellHeight: 42
        onCountChanged: root.popup.clampListView(resultGrid)
        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool selected: resultGrid.currentIndex === index
            readonly property bool hovered: cellArea.containsMouse
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight
            color: selected ? Services.Theme.accent : hovered ? Services.Theme.hoverBg : Services.Theme.transparent
            border.width: selected && hovered ? 1 : 0
            border.color: Services.Theme.accentFg
            MouseArea {
                id: cellArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    resultGrid.currentIndex = index;
                    filter.selMoved = true;
                    root.pick();
                }
            }
            Text {
                anchors.centerIn: parent
                text: modelData.ch
                font.family: "Noto Color Emoji"
                font.pixelSize: 24
            }
        }
    }
}
