import QtQuick
import Quickshell
import Quickshell.Io
import "../components"
import "../components/FilterUtils.js" as FilterUtils
import "../services" as Services
BasePopup {
    id: root
    anchorMode: "middle"
    focusTarget: search.input
    implicitWidth: Services.Theme.launcherWidth
    implicitHeight: Services.Theme.popupPadding * 2 + Services.Theme.rowHeight + Services.Theme.popupSpacing * 2 + Services.Theme.listHeight(Services.Theme.listVisible) + root.hintHeight
    readonly property real hintHeight: Math.max(12, Math.ceil(hint.implicitHeight))
    ListNavKeys {
        host: root
        navActive: !search.hasFocus
        step: dir => root.stepSelection(dir)
        confirm: () => root.launch()
    }
    Shortcut { sequence: "Tab"; enabled: root.visible; onActivated: root.stepSelection(1) }
    Shortcut { sequence: "Shift+Tab"; enabled: root.visible; onActivated: root.stepSelection(-1) }
    property var appsCache: null
    property var entries: []
    readonly property bool cmdMode: String(search.text ?? "").trim().startsWith(">")
    readonly property string cmdQuery: String(search.text ?? "").trim().slice(1).trim().toLowerCase().slice(0, 256)
    readonly property string trimmedQuery: String(search.text ?? "").trim()
    readonly property string emptyText: {
        if (root.cmdMode) {
            if (root.cmdQuery === "")
                return binScanner.running ? "Scanning commands…" : "No commands found";
            return 'No matches for "' + root.cmdQuery + '" · Enter runs it';
        }
        if (root.trimmedQuery === "")
            return "No apps found";
        return 'No matches for "' + root.trimmedQuery + '"';
    }
    FilterState {
        id: filter
        onRefilterRequested: {
            if (root.visible)
                root.refilter();
        }
    }
    onVisibleChanged: {
        if (visible && !wasVisible) {
            root.appsCache = DesktopEntries.applications?.values ?? [];
            root.refreshBins();
            history.load();
            search.text = "";
            filter.selMoved = false;
            root.refilter();
        } else if (!visible && !wasVisible) {
            root.appsCache = null;
            root.entries = [];
        }
    }

    property var binaries: []
    property string binariesPath: ""
    property double binariesScanned: 0
    readonly property int binariesTtl: 300000
    onBinariesChanged: {
        if (root.visible && root.cmdMode)
            root.refilter();
    }
    function refreshBins(): void {
        if (binScanner.running) {
            binScanTimeout.restart();
            return;
        }
        const cur = Quickshell.env("PATH") ?? "";
        if (root.binaries.length > 0 && cur === root.binariesPath && Date.now() - root.binariesScanned < root.binariesTtl)
            return;
        root.binariesPath = cur;
        root.binariesScanned = Date.now();
        binScanner.running = true;
        binScanTimeout.restart();
    }
    Process {
        id: binScanner
        command: ["sh", "-c", "printf '%s' \"$PATH\" | tr ':' '\\n' | while IFS= read -r d; do [ -n \"$d\" ] && [ -d \"$d\" ] && find \"$d\" -maxdepth 1 \\( -type f -o -type l \\) -executable -printf '%f\\n' 2>/dev/null; done | sort -u | head -n 10000"]
        stdout: StdioCollector {
            onStreamFinished: {
                binScanTimeout.stop();
                const names = text.trim().split("\n").filter(n => n !== "" && n.length < 256);
                root.binaries = names.map(n => ({name: n, ln: n.toLowerCase()}));
            }
        }
        onExited: exitCode => {
            binScanTimeout.stop();
            if (exitCode !== 0 && root.binaries.length === 0)
                root.binariesScanned = 0;
        }
    }
    Timer {
        id: binScanTimeout
        interval: 15000
        repeat: false
        onTriggered: {
            if (binScanner.running)
                binScanner.running = false;
        }
    }

    LaunchHistory {
        id: history
    }
    Connections {
        target: history
        function onLoadedChanged(): void {
            if (root.visible)
                root.refilter();
        }
    }
    function refreshApps(): void {
        if (root.visible && !root.cmdMode) {
            root.appsCache = DesktopEntries.applications?.values ?? [];
            root.refilter();
        }
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            refreshApps();
        }
        function onObjectInsertedPost() {
            refreshApps();
        }
    }
    function stepSelection(dir: int): void {
        filter.flush();
        stepListView(resultList, dir);
        filter.selMoved = true;
    }
    function refilter(): void {
        if (root.cmdMode)
            root.refilterRun(root.cmdQuery.slice(0, 256));
        else
            root.refilterApps(String(search.text ?? "").toLowerCase().trim().slice(0, 256));
    }
    function hlQuery(): string {
        return root.cmdMode ? root.cmdQuery : String(search.text ?? "").toLowerCase().trim();
    }
    function entryKey(e): string {
        if (!e)
            return "";
        if (typeof e.key === "string" && e.key !== "")
            return e.key;
        if (e.entry)
            return "app:" + (e.entry.id ?? e.name);
        return "bin:" + e.name;
    }
    readonly property var systemActions: [
        {name: "Wi-Fi", popup: "wifi", keywords: ["wifi", "wireless", "network", "wlan"]},
        {name: "Bluetooth", popup: "bluetooth", keywords: ["bluetooth", "bt", "wireless"]},
        {name: "Audio", popup: "audio", keywords: ["audio", "sound", "volume"]}
    ]
    function matchSystemActions(q: string, out: var): void {
        const empty = q === "";
        for (const def of root.systemActions) {
            const name = String(def.name ?? "").toLowerCase();
            let best = 4;
            if (empty) {
                best = 1;
            } else {
                best = FilterUtils.matchScoreLn(name, q);
                for (const h of def.keywords ?? []) {
                    best = Math.min(best, FilterUtils.matchScoreLn(String(h ?? "").toLowerCase(), q));
                    if (best === 0)
                        break;
                }
            }
            if (best < 4) {
                const key = "popup:" + def.popup;
                out.push({name: def.name, ln: name, key: key, popup: def.popup, icon: "", score: best, use: history.countFor(key), last: history.lastFor(key)});
            }
        }
    }
    function sortScored(out: var): void {
        out.sort((a, b) => (a.score - b.score) || ((b.use ?? 0) - (a.use ?? 0)) || ((b.last ?? 0) - (a.last ?? 0)) || ((a.ln ?? "") < (b.ln ?? "") ? -1 : (a.ln ?? "") > (b.ln ?? "") ? 1 : 0));
    }
    function refilterApps(q: string): void {
        const apps = root.appsCache ?? [];
        const out = [];
        const empty = q === "";
        for (const app of apps) {
            const name = app.name ?? app.genericName ?? "";
            if (name === "")
                continue;
            let best = 4;
            if (empty) {
                best = 1;
            } else {
                best = FilterUtils.matchScoreLn(String(app.name ?? "").toLowerCase(), q);
                if (best !== 0)
                    best = Math.min(best, FilterUtils.matchScoreLn(String(app.genericName ?? "").toLowerCase(), q));
                if (best !== 0)
                    best = Math.min(best, FilterUtils.matchScoreLn(String(app.comment ?? "").toLowerCase(), q));
                if (best !== 0) {
                    const kws = app.keywords ?? [];
                    for (const h of kws) {
                        best = Math.min(best, FilterUtils.matchScoreLn(String(h ?? "").toLowerCase(), q));
                        if (best === 0)
                            break;
                    }
                }
            }
            if (best < 4) {
                const appKey = "app:" + (app.id ?? name);
                out.push({name: name, ln: String(name ?? "").toLowerCase(), key: appKey, entry: app, icon: app.icon ?? "", score: best, use: history.countFor(appKey), last: history.lastFor(appKey)});
            }
        }
        root.matchSystemActions(q, out);
        root.sortScored(out);
        root.applyResults(out.slice(0, Services.Theme.resultMax));
    }
    function refilterRun(q: string): void {
        const out = [];
        const seen = new Set();
        for (const b of root.binaries ?? []) {
            const score = FilterUtils.matchScoreLn(b.ln ?? "", q);
            if (score < 4) {
                seen.add(b.name);
                out.push({name: b.name, ln: b.ln ?? "", key: "bin:" + b.name, icon: "", score: score, use: history.countFor("bin:" + b.name), last: history.lastFor("bin:" + b.name)});
            }
        }
        for (const c of history.recentCmds(root.cmdQuery, 5)) {
            if (!seen.has(c.name)) {
                seen.add(c.name);
                out.push({name: c.name, ln: c.name.toLowerCase(), key: c.key, icon: "", score: 1, use: c.use, last: c.last, isCmd: true});
            }
        }
        root.sortScored(out);
        root.applyResults(out.slice(0, Services.Theme.resultMax));
    }
    function applyResults(out: var): void {
        const idx = filter.keptIndex(root.entryKey(root.entries[resultList.currentIndex]), out);
        root.entries = out;
        if (out.length > 0) {
            resultList.currentIndex = Math.min(idx, out.length - 1);
            resultList.positionViewAtIndex(resultList.currentIndex, ListView.Contain);
        } else {
            resultList.currentIndex = -1;
        }
    }
    function launch(): void {
        filter.flush();
        if (root.cmdMode) {
            const rest = String(search.text ?? "").trim().slice(1).trim();
            const sel = root.entries[resultList.currentIndex] ?? null;
            if (filter.selMoved && sel) {
                if (sel.isCmd) {
                    history.record(sel.key);
                    root.run(["sh", "-c", sel.name]);
                } else {
                    history.record("bin:" + sel.name);
                    root.run([sel.name]);
                }
                return;
            }
            if (rest === "") {
                const picked = sel;
                if (!picked)
                    return;
                if (picked.isCmd) {
                    history.record(picked.key);
                    root.run(["sh", "-c", picked.name]);
                } else {
                    history.record("bin:" + picked.name);
                    root.run([picked.name]);
                }
                return;
            }
            const app = root.findApp(rest);
            if (app) {
                history.record("app:" + (app.id ?? ""));
                root.runApp(app);
            } else {
                history.record("cmd:" + rest);
                root.run(["sh", "-c", rest]);
            }
            return;
        }
        const entry = root.entries[resultList.currentIndex];
        if (!entry)
            return;
        if (entry.popup) {
            history.record(entry.key ?? ("popup:" + entry.popup));
            bar.popupManager.togglePopup(entry.popup);
            return;
        }
        if (!entry.entry)
            return;
        history.record(entry.key ?? ("app:" + (entry.entry.id ?? entry.name ?? "")));
        root.runApp(entry.entry);
    }
    function findApp(rest: string): var {
        if (/\s/.test(rest))
            return null;
        const q = String(rest ?? "").toLowerCase();
        const cache = root.appsCache ?? [];
        for (const app of cache) {
            if (!app)
                continue;
            const rawCmd = Array.isArray(app.command) ? app.command : (typeof app.command === "string" ? [app.command] : []);
            const cmd = rawCmd.length > 0 ? rawCmd[0] : "";
            const base = String(cmd).split("/").pop().toLowerCase();
            if (base !== "" && base === q)
                return app;
            if (String(app.name ?? "").toLowerCase() === q)
                return app;
        }
        for (const app of cache) {
            if (!app)
                continue;
            const rawCmd = Array.isArray(app.command) ? app.command : (typeof app.command === "string" ? [app.command] : []);
            const cmd = rawCmd.length > 0 ? rawCmd[0] : "";
            const base = String(cmd).split("/").pop().toLowerCase();
            if (base !== "" && base.startsWith(q))
                return app;
            if (String(app.name ?? "").toLowerCase().startsWith(q))
                return app;
        }
        return null;
    }
    function asList(v): var {
        if (v === null || v === undefined)
            return [];
        if (typeof v === "string")
            return [v];
        if (Array.isArray(v))
            return v.slice();
        if (typeof v.length === "number") {
            const out = [];
            for (let i = 0; i < v.length; ++i)
                out.push(v[i]);
            return out;
        }
        return [v];
    }
    function sanitizeExec(cmd: var): var {
        const out = [];
        for (const a of root.asList(cmd)) {
            if (typeof a !== "string")
                continue;
            if (/^%(f|F|u|U|d|D|n|N|i|c|k|v|m)$/.test(a))
                continue;
            let b = a.replace(/%%/g, "%");
            const attached = b.match(/^(.*)=%[a-zA-Z]$/);
            if (attached)
                b = attached[1] + "=";
            if (b === "")
                continue;
            out.push(b);
        }
        return out;
    }
    function runApp(entry: var): void {
        if (!entry || !entry.command)
            return;
        const cmd = root.sanitizeExec(entry.command);
        if (cmd.length === 0)
            return;
        if (!entry.runInTerminal) {
            root.run(cmd);
            return;
        }
        const term = Quickshell.env("TERMINAL") ?? "foot";
        root.run([term].concat(cmd));
    }
    function run(cmd: var): void {
        bar.popupManager.closePopups();
        Quickshell.execDetached(cmd);
    }
    PopupCard {
        SearchField {
            id: search
            accentBorder: root.cmdMode
            catchEscape: true
            placeholder: "Search apps or type > for command"
            onTextChanged: filter.schedule()
            onUpPressed: root.stepSelection(-1)
            onDownPressed: root.stepSelection(1)
            onAccepted: root.launch()
            onEscapePressed: search.releaseFocus()
        }
        Item {
            width: parent.width
            height: Services.Theme.listHeight(Services.Theme.listVisible)
            ListView {
                id: resultList
                anchors.fill: parent
                clip: true
                model: root.entries
                spacing: Services.Theme.listSpacing
                onCountChanged: clampListView(resultList)
                delegate: ResultRow {
                    required property var modelData
                    required property int index
                    selected: resultList.currentIndex === index
                    onClicked: {
                        resultList.currentIndex = index;
                        filter.selMoved = true;
                        root.launch();
                    }
                    NotificationIcon {
                        id: rowIcon
                        rawIcon: Services.Theme.launcherShowIcons ? (modelData.icon ?? modelData.entry?.icon ?? "") : ""
                        iconSize: 22
                        anchors {
                            left: parent.left
                            leftMargin: 10
                        }
                    }
                    Text {
                        anchors {
                            left: rowIcon.right
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: rowIcon.showIcon ? 10 : 0
                            rightMargin: 10
                        }
                        textFormat: Text.RichText
                        text: (modelData.isCmd ? "> " : "") + FilterUtils.hlName(modelData.name, root.hlQuery())
                        color: parent.selected ? Services.Theme.accentFg : parent.isHovered ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        elide: Text.ElideRight
                    }
                }
            }
            Text {
                anchors {
                    fill: parent
                    margins: 10
                }
                visible: root.entries.length === 0
                text: root.emptyText
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px11
            }
        }
        HintText {
            id: hint
            text: "Tab move · Enter launch · > command"
        }
    }
}
