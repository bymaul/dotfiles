import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import "../components"
import "../services" as Services
Scope {
    id: root
    readonly property string runtimeDir: {
        const r = Quickshell.env("XDG_RUNTIME_DIR") ?? "";
        const home = Quickshell.env("HOME") ?? "";
        if (r !== "")
            return r + "/quickshell/screenshot";
        if (home !== "")
            return home + "/.cache/quickshell/screenshot";
        return "";
    }
    readonly property string shotDir: {
        const home = Quickshell.env("HOME") ?? "";
        if (home === "")
            return "";
        return home + "/Pictures/Screenshots";
    }
    readonly property var targetScreen: {
        const want = Hyprland.focusedMonitor?.name ?? "";
        return Quickshell.screens.find(s => s.name === want) ?? Quickshell.screens[0] ?? null;
    }
    property string pendingMode: ""
    property var snapScreen: null
    property var shotScreen: null
    property bool winResolved: false
    property string tmpFile: ""
    property string shotTmp: ""
    property string saveFile: ""
    property string copySource: ""
    property string copyKind: ""
    property bool saveAlsoCopy: false
    property bool busyAction: false
    property real lastScale: 1
    property bool dirsReady: false
    property int captureSeq: 0
    property int stillGeneration: 0
    property bool probeActive: false
    property bool probeWaiting: false
    property int probeSeq: 0
    property int probeToken: 0
    property rect lastRegion: Qt.rect(0, 0, 0, 0)
    property string lastRegionMonitor: ""
    property string lastSaveBase: ""
    property int lastSaveSeq: 0
    readonly property bool pickerActive: picker.visible || chooser.visible
    readonly property bool pickerCovered: (picker.visible && picker.stillReady) || chooser.visible
    function stamp(): string {
        return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss-zzz") + "-" + (root.captureSeq++) + "-" + Math.floor(Math.random() * 1000000);
    }
    function saveName(): string {
        const base = "screenshot-" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss");
        if (base === root.lastSaveBase) {
            root.lastSaveSeq += 1;
        } else {
            root.lastSaveBase = base;
            root.lastSaveSeq = 0;
        }
        return base + (root.lastSaveSeq > 0 ? "-" + (root.lastSaveSeq + 1) : "") + ".png";
    }
    function removePath(path: string): void {
        if (path !== "")
            Quickshell.execDetached(["rm", "-f", path]);
    }
    function cleanupTmp(): void {
        const f = root.tmpFile;
        root.tmpFile = "";
        root.removePath(f);
    }
    function cleanupShot(): void {
        const f = root.shotTmp;
        root.shotTmp = "";
        root.removePath(f);
    }
    function finishAction(): void {
        root.cleanupShot();
        root.busyAction = false;
    }
    Component.onCompleted: mkdir.running = true
    function cancelFlow(): void {
        restartTimer.stop();
        probeStartTimer.stop();
        winTimeout.stop();
        root.probeWaiting = false;
        root.probeToken = 0;
        root.winResolved = true;
        if (root.probeActive && winProbe.running)
            winProbe.running = false;
        root.stillGeneration += 1;
        if (picker.visible)
            picker.close();
        if (chooser.visible)
            chooser.close();
        root.pendingMode = "";
        root.snapScreen = null;
        root.cleanupTmp();
    }
    function capture(mode: string): void {
        const m = typeof mode === "string" ? mode : "";
        if (m !== "area" && m !== "window" && m !== "full" && m !== "") {
            console.warn("quickshell: rejecting invalid screenshot mode");
            return;
        }
        if (root.shotDir === "" || root.runtimeDir === "") {
            root.notify("Screenshot unavailable", "No private runtime directory");
            return;
        }
        const active = grabProc.running || pickerActive || root.probeActive || root.probeWaiting || probeStartTimer.running || restartTimer.running;
        if (active)
            root.cancelFlow();
        root.pendingMode = m === "" ? "full" : m;
        root.snapScreen = root.targetScreen;
        if (!root.dirsReady && !mkdir.running)
            mkdir.running = true;
        if (active)
            restartTimer.restart();
        else if (root.dirsReady)
            root.startPending();
    }
    function startPending(): void {
        if (root.pendingMode === "")
            return;
        if (grabProc.running) {
            restartTimer.restart();
            return;
        }
        if (root.pendingMode === "window") {
            if (root.probeActive || root.probeWaiting) {
                root.probeWaiting = true;
                return;
            }
            root.startWindowProbe();
            return;
        }
        if (root.pendingMode === "full") {
            root.freezeStill();
            return;
        }
        if (root.pendingMode === "area") {
            picker.pickMode = "area";
            picker.visible = true;
        }
    }
    function startWindowProbe(): void {
        root.probeActive = true;
        root.probeWaiting = false;
        root.winResolved = false;
        root.probeSeq += 1;
        root.probeToken = root.probeSeq;
        winProbe.command = ["sh", "-c", `
W=$(hyprctl activewindow -j 2>/dev/null || true)
M=$(hyprctl monitors -j 2>/dev/null || true)
C=$(hyprctl clients -j 2>/dev/null || true)
[ -n "$W" ] && [ -n "$M" ] && [ -n "$C" ] || exit 1
printf '%s\\n%s\\n%s\\n' "$M" "$W" "$C" | jq -r -s --arg tok "$1" '
  .[0] as $mons | .[1] as $active | .[2] as $clients
  | ($mons | ([.[] | select(.focused == true)][0] // .[0])) as $mon
  | select($mon != null)
  | ($clients
      | map(select(.mapped != false and .hidden != true and .monitor == $mon.id and .workspace.id == $mon.activeWorkspace.id and .size[0] > 0 and .size[1] > 0))
      | sort_by(.focusHistoryID // 999999)
      | map({address: (.address // ""), x: (.at[0] - $mon.x), y: (.at[1] - $mon.y), w: .size[0], h: .size[1]})
    ) as $wins
  | select(($wins | length) > 0)
  | {token: ($tok | tonumber), active: ($active.address // ""), windows: $wins}
'`, "qs", String(root.probeToken)];
        winProbe.running = true;
        winTimeout.restart();
    }
    Timer {
        id: restartTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (root.pendingMode === "")
                return;
            if (!root.dirsReady) {
                if (!mkdir.running)
                    mkdir.running = true;
                return;
            }
            root.startPending();
        }
    }
    function showChooser(file: string): void {
        if (!file || file === "") {
            root.notify("Capture failed", "Empty frame");
            return;
        }
        if (root.shotTmp !== "" && root.shotTmp !== file)
            root.cleanupShot();
        root.shotTmp = file;
        root.shotScreen = root.snapScreen ?? root.targetScreen;
        root.snapScreen = null;
        root.busyAction = false;
        chooser.visible = true;
    }
    function notify(summary: string, body: string): void {
        Services.Notifs.notify({app: "screenshot", summary: summary, body: body, timeout: 5000});
    }
    function failCapture(body: string): void {
        root.notify("Capture failed", body);
        root.pendingMode = "";
        root.snapScreen = null;
        if (picker.visible)
            picker.close();
        else
            root.cleanupTmp();
    }
    Process {
        id: mkdir
        command: ["timeout", "10", "sh", "-c", 'mkdir -p "$1"; chmod 700 "$1"; find "$1" -maxdepth 1 -type f -name "qs-screenshot-*" -mmin +1 -delete 2>/dev/null; mkdir -p "$2"', "qs", root.runtimeDir, root.shotDir]
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.notify("Screenshot folder unavailable", root.shotDir);
                return;
            }
            root.dirsReady = true;
            if (root.pendingMode !== "" && !restartTimer.running)
                root.startPending();
        }
    }
    function notifySaved(file: string, copied: bool): void {
        Services.Notifs.notify({
            app: "screenshot",
            summary: copied ? "Screenshot saved and copied" : "Screenshot saved",
            body: file.split("/").pop(),
            icon: file,
            filepath: file,
            timeout: 10000,
            actions: [{identifier: "default", text: "Open"}, {identifier: "path", text: "Copy path"}]
        });
    }
    Process {
        id: saveProc
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.notify("Screenshot save failed", root.shotDir);
                root.finishAction();
                return;
            }
            if (root.saveAlsoCopy) {
                root.copyKind = "both";
                root.copySource = root.saveFile;
                root.startCopy();
            } else {
                root.notifySaved(root.saveFile, false);
                root.finishAction();
            }
        }
    }
    function startCopy(): void {
        if (root.copySource === "") {
            root.finishAction();
            return;
        }
        copyProc.command = ["timeout", "10", "sh", "-c", 'wl-copy -t image/png < "$1"', "qs", root.copySource];
        copyProc.running = true;
    }
    Process {
        id: copyProc
        onExited: exitCode => {
            const kind = root.copyKind;
            root.copyKind = "";
            root.copySource = "";
            if (kind === "both") {
                if (exitCode !== 0) {
                    root.notify("Clipboard copy failed", "wl-copy failed, file kept");
                    root.notifySaved(root.saveFile, false);
                } else {
                    root.notifySaved(root.saveFile, true);
                }
            } else if (exitCode !== 0) {
                root.notify("Clipboard copy failed", "wl-copy failed");
            } else {
                Services.Notifs.notify({app: "screenshot", summary: "Copied to clipboard", body: "Screenshot", timeout: 2000});
            }
            root.finishAction();
        }
    }
    function freezeStill(): void {
        root.stillGeneration += 1;
        root.tmpFile = root.runtimeDir + "/qs-screenshot-" + root.stamp() + ".png";
        const screen = root.snapScreen ?? root.targetScreen;
        const name = screen && screen.name ? String(screen.name) : "";
        if (name === "" || root.tmpFile === "") {
            root.failCapture("No focused monitor");
            return;
        }
        grabProc.generation = root.stillGeneration;
        grabProc.outputFile = root.tmpFile;
        grabProc.command = ["timeout", "10", "sh", "-c", `
OUT=$2
NHW=$(hyprctl getoption cursor:no_hardware_cursors -j 2>/dev/null | jq -r '.int // 0')
[ -n "$NHW" ] || NHW=0
restore() { hyprctl eval "hl.config({ cursor = { no_hardware_cursors = $NHW } })" >/dev/null 2>&1 || true; }
trap restore EXIT
trap 'restore; exit 124' INT TERM HUP
hyprctl eval 'hl.config({ cursor = { no_hardware_cursors = 0 } })' >/dev/null 2>&1 || true
sleep 0.15
grim -o "$1" "$OUT"
`, "qs", name, root.tmpFile];
        grabProc.running = true;
    }
    Process {
        id: grabProc
        property int generation: 0
        property string outputFile: ""
        onExited: exitCode => {
            if (root.stillGeneration !== grabProc.generation) {
                root.removePath(grabProc.outputFile);
                return;
            }
            if (exitCode !== 0) {
                root.failCapture("Capture failed");
                return;
            }
            const mode = root.pendingMode;
            root.pendingMode = "";
            if (mode === "full") {
                const file = root.tmpFile;
                root.tmpFile = "";
                root.showChooser(file);
                return;
            }
            if (root.tmpFile === "") {
                root.failCapture("Empty frame");
                return;
            }
            still.source = "file://" + root.tmpFile;
            picker.stillReady = true;
        }
    }
    function failWindowProbe(): void {
        winTimeout.stop();
        root.probeWaiting = false;
        root.probeToken = 0;
        root.winResolved = true;
        if (root.probeActive && winProbe.running)
            winProbe.running = false;
        root.pendingMode = "";
        root.snapScreen = null;
        Services.Notifs.notify({app: "screenshot", summary: "Window capture failed", body: "Window info unavailable, aborted", timeout: 3000});
    }
    Process {
        id: winProbe
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.probeToken === 0)
                    return;
                let data = null;
                try {
                    const raw = text.trim();
                    if (raw === "")
                        return;
                    data = JSON.parse(raw);
                } catch (_) {
                    return;
                }
                if (!data || Number(data.token) !== root.probeToken || !Array.isArray(data.windows) || data.windows.length === 0)
                    return;
                const wins = [];
                for (const w of data.windows) {
                    if (!w || typeof w !== "object")
                        continue;
                    const x = Number(w.x), y = Number(w.y), width = Number(w.w), height = Number(w.h);
                    if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height) || width <= 0 || height <= 0)
                        continue;
                    wins.push({address: String(w.address ?? ""), x: x, y: y, w: width, h: height});
                }
                if (wins.length === 0)
                    return;
                winTimeout.stop();
                root.probeToken = 0;
                root.winResolved = true;
                picker.singleCapture = wins.length === 1;
                picker.windowActive = String(data.active ?? "");
                picker.windowRects = wins;
                picker.pickMode = "window";
                picker.visible = true;
            }
        }
        onExited: exitCode => {
            root.probeActive = false;
            if (root.probeWaiting) {
                root.probeWaiting = false;
                winTimeout.stop();
                if (root.pendingMode === "window")
                    probeStartTimer.restart();
                return;
            }
            winTimeout.stop();
            if (!root.winResolved)
                root.failWindowProbe();
        }
    }
    Timer {
        id: probeStartTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.pendingMode === "window" && !root.probeActive && !root.probeWaiting)
                root.startWindowProbe();
        }
    }
    Timer {
        id: winTimeout
        interval: 5000
        repeat: false
        onTriggered: {
            if (root.probeActive)
                root.failWindowProbe();
        }
    }
    PanelWindow {
        id: picker
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        screen: root.snapScreen ?? root.targetScreen
        exclusiveZone: -1
        visible: false
        color: Services.Theme.transparent
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-screenshot-picker"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        property bool stillReady: false
        property bool cropArmed: false
        property int cropGeneration: 0
        property string cropFile: ""
        property string pickMode: "area"
        property bool singleCapture: false
        property var windowRects: []
        property string windowActive: ""
        property int hoverIndex: -1
        property real startX: 0
        property real startY: 0
        property rect selection: Qt.rect(0, 0, 0, 0)
        property bool selecting: false
        readonly property bool overlayVisible: picker.stillReady && !picker.singleCapture
        readonly property bool windowNavReady: picker.visible && picker.stillReady && picker.pickMode === "window"
        readonly property rect normalized: {
            const s = picker.selection;
            return Qt.rect(Math.min(s.x, s.x + s.width), Math.min(s.y, s.y + s.height), Math.abs(s.width), Math.abs(s.height));
        }
        onStillReadyChanged: {
            if (!stillReady || pickMode !== "window")
                return;
            if (picker.singleCapture && picker.windowRects.length === 1) {
                picker.selectWindow(0);
                picker.acceptSelection();
                return;
            }
            picker.hoverInitial();
        }
        onVisibleChanged: {
            if (visible) {
                root.freezeStill();
            } else {
                focusGrab.active = false;
                stillReady = false;
                cropArmed = false;
                cropGrab.stop();
                cropGeneration += 1;
                if (cropFile !== "")
                    root.removePath(cropFile);
                cropFile = "";
                selecting = false;
                selection = Qt.rect(0, 0, 0, 0);
                singleCapture = false;
                windowRects = [];
                windowActive = "";
                hoverIndex = -1;
                still.source = "";
                root.pendingMode = "";
                root.snapScreen = null;
                root.cleanupTmp();
            }
        }
        HyprlandFocusGrab {
            id: focusGrab
            windows: [picker]
            onCleared: picker.close()
        }
        Timer {
            id: grabTimer
            interval: Services.Theme.grabDelay
            running: picker.visible
            repeat: false
            onTriggered: focusGrab.active = true
        }
        function close(): void {
            picker.visible = false;
        }
        function selectWindow(index): void {
            picker.hoverIndex = index;
            if (index >= 0 && index < picker.windowRects.length) {
                const w = picker.windowRects[index];
                picker.selection = Qt.rect(w.x, w.y, w.w, w.h);
            } else {
                picker.selection = Qt.rect(0, 0, 0, 0);
            }
        }
        function hoverInitial(): void {
            let idx = picker.windowRects.findIndex(w => w.address !== "" && w.address === picker.windowActive);
            if (idx < 0 && picker.windowRects.length > 0)
                idx = 0;
            picker.selectWindow(idx);
        }
        function hoverAt(px: real, py: real): void {
            const idx = picker.windowRects.findIndex(w => px >= w.x && py >= w.y && px < w.x + w.w && py < w.y + w.h);
            if (idx !== picker.hoverIndex)
                picker.selectWindow(idx);
        }
        function moveWindow(dir: string): void {
            if (picker.pickMode !== "window" || picker.windowRects.length === 0)
                return;
            const cur = picker.hoverIndex;
            if (cur < 0 || cur >= picker.windowRects.length) {
                picker.hoverInitial();
                return;
            }
            const steps = {
                left: {x: -1, y: 0},
                right: {x: 1, y: 0},
                up: {x: 0, y: -1},
                down: {x: 0, y: 1}
            };
            const step = steps[dir];
            if (!step)
                return;
            const from = picker.windowRects[cur];
            const fx = from.x + from.w / 2;
            const fy = from.y + from.h / 2;
            let best = -1;
            let bestScore = Infinity;
            for (let i = 0; i < picker.windowRects.length; i++) {
                if (i === cur)
                    continue;
                const w = picker.windowRects[i];
                const dx = (w.x + w.w / 2) - fx;
                const dy = (w.y + w.h / 2) - fy;
                const along = dx * step.x + dy * step.y;
                if (along <= 1)
                    continue;
                const ortho = Math.abs(dx * step.y - dy * step.x);
                const score = along + ortho * 2;
                if (score < bestScore) {
                    bestScore = score;
                    best = i;
                }
            }
            if (best >= 0)
                picker.selectWindow(best);
        }
        function cycleWindow(dir: int): void {
            if (picker.pickMode !== "window" || picker.windowRects.length === 0)
                return;
            const n = picker.windowRects.length;
            const cur = picker.hoverIndex;
            const next = cur < 0 ? 0 : (cur + dir + n) % n;
            picker.selectWindow(next);
        }
        function acceptFull(): void {
            if (picker.width < 4 || picker.height < 4)
                return;
            picker.selection = Qt.rect(0, 0, picker.width, picker.height);
            picker.acceptSelection();
        }
        function restoreLastRegion(): void {
            const mon = String(root.snapScreen?.name ?? "");
            if (picker.pickMode !== "area" || root.lastRegion.width < 4 || root.lastRegion.height < 4 || root.lastRegionMonitor !== mon)
                return;
            picker.selection = Qt.rect(root.lastRegion.x, root.lastRegion.y, root.lastRegion.width, root.lastRegion.height);
            picker.acceptSelection();
        }
        function acceptSelection(): void {
            const n = picker.normalized;
            const x1 = Services.Theme.clamp(n.x, 0, picker.width);
            const y1 = Services.Theme.clamp(n.y, 0, picker.height);
            const x2 = Services.Theme.clamp(n.x + n.width, 0, picker.width);
            const y2 = Services.Theme.clamp(n.y + n.height, 0, picker.height);
            const r = Qt.rect(x1, y1, Math.max(0, x2 - x1), Math.max(0, y2 - y1));
            if (r.width < 4 || r.height < 4) {
                if (picker.pickMode === "area")
                    picker.acceptFull();
                else
                    picker.close();
                return;
            }
            if (picker.pickMode === "area") {
                root.lastRegion = Qt.rect(r.x, r.y, r.width, r.height);
                root.lastRegionMonitor = String(root.snapScreen?.name ?? "");
            }
            picker.cropGeneration += 1;
            picker.cropFile = root.runtimeDir + "/qs-screenshot-crop-" + root.stamp() + ".png";
            cropBox.x = r.x;
            cropBox.y = r.y;
            cropBox.width = r.width;
            cropBox.height = r.height;
            cropBox.visible = true;
            picker.cropArmed = true;
            if (cropImg.status === Image.Ready)
                picker.doCrop();
            else if (cropImg.status === Image.Error) {
                picker.close();
                root.notify("Capture failed", "Crop image unavailable");
            } else {
                cropGrab.restart();
            }
        }
        function doCrop(): void {
            if (!picker.cropArmed)
                return;
            picker.cropArmed = false;
            cropGrab.stop();
            const r = picker.normalized;
            const k = still.implicitWidth > 0 && picker.width > 0 ? still.implicitWidth / picker.width : root.lastScale;
            const file = picker.cropFile;
            const gen = picker.cropGeneration;
            cropBox.grabToImage(result => {
                cropBox.visible = false;
                picker.cropFile = "";
                if (gen !== picker.cropGeneration) {
                    if (file !== "")
                        root.removePath(file);
                    return;
                }
                if (!result || file === "" || !result.saveToFile(file)) {
                    if (file !== "")
                        root.removePath(file);
                    picker.close();
                    root.notify("Capture failed", "Empty frame");
                    return;
                }
                root.showChooser(file);
                picker.close();
            }, Qt.size(Math.max(1, Math.round(r.width * k)), Math.max(1, Math.round(r.height * k))));
        }
        Image {
            id: still
            anchors.fill: parent
            fillMode: Image.Stretch
            cache: false
            asynchronous: true
            visible: picker.overlayVisible
            onStatusChanged: {
                if (status === Image.Ready && picker.width > 0 && implicitWidth > 0)
                    root.lastScale = implicitWidth / picker.width;
            }
        }
        readonly property real dimOpacity: 0.75
        Rectangle {
            x: 0
            y: 0
            width: picker.width
            height: Math.max(0, picker.normalized.y)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.overlayVisible
        }
        Rectangle {
            x: 0
            y: picker.normalized.y + picker.normalized.height
            width: picker.width
            height: Math.max(0, picker.height - (picker.normalized.y + picker.normalized.height))
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.overlayVisible
        }
        Rectangle {
            x: 0
            y: picker.normalized.y
            width: Math.max(0, picker.normalized.x)
            height: Math.max(0, picker.normalized.height)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.overlayVisible
        }
        Rectangle {
            x: picker.normalized.x + picker.normalized.width
            y: picker.normalized.y
            width: Math.max(0, picker.width - (picker.normalized.x + picker.normalized.width))
            height: Math.max(0, picker.normalized.height)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.overlayVisible
        }
        MouseArea {
            anchors.fill: parent
            enabled: picker.overlayVisible
            hoverEnabled: picker.pickMode === "area" || picker.pickMode === "window"
            cursorShape: picker.pickMode === "area" ? Qt.CrossCursor : Qt.ArrowCursor
            acceptedButtons: Qt.LeftButton
            onPressed: mouse => {
                if (picker.pickMode !== "area")
                    return;
                picker.startX = mouse.x;
                picker.startY = mouse.y;
                picker.selection = Qt.rect(mouse.x, mouse.y, 0, 0);
                picker.selecting = true;
            }
            onPositionChanged: mouse => {
                if (picker.pickMode === "window") {
                    picker.hoverAt(mouse.x, mouse.y);
                    return;
                }
                if (picker.selecting)
                    picker.selection = Qt.rect(picker.startX, picker.startY, mouse.x - picker.startX, mouse.y - picker.startY);
            }
            onReleased: mouse => {
                if (picker.pickMode === "window") {
                    picker.hoverAt(mouse.x, mouse.y);
                    if (picker.hoverIndex >= 0)
                        picker.acceptSelection();
                    else
                        picker.close();
                    return;
                }
                if (!picker.selecting)
                    return;
                picker.selecting = false;
                picker.selection = Qt.rect(picker.startX, picker.startY, mouse.x - picker.startX, mouse.y - picker.startY);
                picker.acceptSelection();
            }
        }
        Rectangle {
            x: picker.normalized.x
            y: picker.normalized.y
            width: picker.normalized.width
            height: picker.normalized.height
            visible: picker.overlayVisible && (picker.selecting || picker.normalized.width > 0)
            color: Services.Theme.transparent
            border.width: 1
            border.color: Services.Theme.accent
        }
        Rectangle {
            id: sizeBadge
            readonly property string label: Math.round(picker.normalized.width * root.lastScale) + "x" + Math.round(picker.normalized.height * root.lastScale)
            visible: picker.overlayVisible && (picker.selecting || picker.pickMode === "window") && picker.normalized.width > 0 && picker.normalized.height > 0
            width: sizeLabel.implicitWidth + 16
            height: sizeLabel.implicitHeight + 8
            x: Services.Theme.clamp(picker.normalized.x, 8, Math.max(8, picker.width - width - 8))
            y: picker.normalized.y - height - 6 >= 8 ? picker.normalized.y - height - 6 : Math.min(picker.normalized.y + picker.normalized.height + 6, Math.max(8, picker.height - height - 8))
            color: Services.Theme.surface
            border.width: 1
            border.color: Services.Theme.border
            Text {
                id: sizeLabel
                anchors.centerIn: parent
                text: sizeBadge.label
                color: Services.Theme.fg
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px11
                font.weight: Font.Medium
            }
        }
        Item {
            id: cropBox
            visible: false
            Image {
                id: cropImg
                x: -cropBox.x
                y: -cropBox.y
                width: picker.width
                height: picker.height
                fillMode: Image.Stretch
                cache: false
                asynchronous: true
                source: picker.stillReady ? "file://" + root.tmpFile : ""
                onStatusChanged: {
                    if (status === Image.Ready && picker.cropArmed) {
                        picker.doCrop();
                    } else if (status === Image.Error && picker.cropArmed) {
                        picker.cropArmed = false;
                        cropGrab.stop();
                        picker.close();
                        root.notify("Capture failed", "Crop image unavailable");
                    }
                }
            }
        }
        Timer {
            id: cropGrab
            interval: 3000
            repeat: false
            onTriggered: {
                if (!picker.cropArmed)
                    return;
                picker.cropArmed = false;
                picker.close();
                root.notify("Capture timed out", "Crop image did not load");
            }
        }
        Rectangle {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 24
            }
            visible: picker.overlayVisible && !picker.selecting && (picker.pickMode === "area" || picker.pickMode === "window")
            width: hintLabel.implicitWidth + 20
            height: 24
            color: Services.Theme.surface
            border.width: 1
            border.color: Services.Theme.border
            Text {
                id: hintLabel
                anchors.centerIn: parent
                text: picker.pickMode === "window" ? "hjkl select · Enter capture · Esc cancels" : "drag to select · click/Enter full · r last · Esc cancels"
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px10
            }
        }
        Shortcut {
            sequences: ["h", "Left"]
            enabled: picker.windowNavReady
            onActivated: picker.moveWindow("left")
        }
        Shortcut {
            sequences: ["l", "Right"]
            enabled: picker.windowNavReady
            onActivated: picker.moveWindow("right")
        }
        Shortcut {
            sequences: ["k", "Up"]
            enabled: picker.windowNavReady
            onActivated: picker.moveWindow("up")
        }
        Shortcut {
            sequences: ["j", "Down"]
            enabled: picker.windowNavReady
            onActivated: picker.moveWindow("down")
        }
        Shortcut {
            sequence: "Tab"
            enabled: picker.windowNavReady
            onActivated: picker.cycleWindow(1)
        }
        Shortcut {
            sequence: "Shift+Tab"
            enabled: picker.windowNavReady
            onActivated: picker.cycleWindow(-1)
        }
        Shortcut {
            sequence: "Return"
            autoRepeat: false
            enabled: picker.visible && picker.stillReady
            onActivated: {
                if (picker.pickMode === "window")
                    picker.acceptSelection();
                else
                    picker.acceptFull();
            }
        }
        Shortcut {
            sequence: "r"
            autoRepeat: false
            enabled: picker.visible && picker.stillReady && picker.pickMode === "area"
            onActivated: picker.restoreLastRegion()
        }
        Shortcut {
            sequence: "Escape"
            enabled: picker.visible
            onActivated: picker.close()
        }
    }
    PanelWindow {
        id: chooser
        screen: root.shotScreen ?? root.targetScreen
        anchors {
            bottom: true
            right: true
        }
        margins.bottom: 20
        margins.right: Services.Theme.popupMargin
        implicitWidth: Services.Theme.popupWidth
        implicitHeight: card.height
        visible: false
        color: Services.Theme.transparent
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-screenshot-chooser"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        property int autoLeft: 10
        onVisibleChanged: {
            if (visible) {
                autoLeft = 10;
            } else {
                chooserGrab.active = false;
                root.shotScreen = null;
                if (!root.busyAction)
                    root.cleanupShot();
            }
        }
        HyprlandFocusGrab {
            id: chooserGrab
            windows: [chooser]
            onCleared: chooser.close()
        }
        Timer {
            id: chooserGrabTimer
            interval: Services.Theme.grabDelay
            running: chooser.visible
            repeat: false
            onTriggered: chooserGrab.active = true
        }
        Timer {
            id: countdown
            interval: 1000
            repeat: true
            running: chooser.visible
            onTriggered: {
                chooser.autoLeft -= 1;
                if (chooser.autoLeft <= 0)
                    chooser.choose("copy");
            }
        }
        function close(): void {
            chooser.visible = false;
        }
        function choose(action: string): void {
            if (!chooser.visible)
                return;
            if (action === "discard") {
                chooser.close();
                return;
            }
            if (action !== "copy" && action !== "save" && action !== "both") {
                chooser.close();
                return;
            }
            if (root.shotTmp === "") {
                chooser.close();
                return;
            }
            root.busyAction = true;
            if (action === "copy") {
                root.copyKind = "only";
                root.copySource = root.shotTmp;
                root.startCopy();
            } else {
                root.saveFile = root.shotDir + "/" + root.saveName();
                root.saveAlsoCopy = action === "both";
                saveProc.command = ["timeout", "10", "cp", "--", root.shotTmp, root.saveFile];
                saveProc.running = true;
            }
            chooser.close();
        }
        Rectangle {
            id: card
            width: chooser.width
            height: content.height + 20
            color: Services.Theme.bg
            border.width: 1
            border.color: Services.Theme.border
            Column {
                id: content
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 10
                }
                spacing: 8
                Row {
                    width: parent.width
                    height: 22
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - kindText.width - parent.spacing
                        text: "Screenshot"
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        id: kindText
                        anchors.verticalCenter: parent.verticalCenter
                        text: "auto-copy in " + chooser.autoLeft + "s · PNG"
                        color: chooser.autoLeft <= 3 ? Services.Theme.accent : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 160
                    color: Services.Theme.surface
                    border.width: 1
                    border.color: Services.Theme.border
                    clip: true
                    Image {
                        id: preview
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: false
                        source: root.shotTmp !== "" ? "file://" + root.shotTmp : ""
                    }
                }
                ActionPills {
                    width: parent.width
                    actions: [
                        {text: "Copy", action: "copy"},
                        {text: "Save", action: "save"},
                        {text: "Save + Copy", action: "both"},
                        {text: "Discard", action: "discard"}
                    ]
                    onPicked: action => chooser.choose(action.action)
                }
                HintText {
                    text: "c copy · s save · b save+copy · Esc discard"
                }
            }
        }
        Shortcut {
            sequences: ["C", "Return"]
            enabled: chooser.visible
            onActivated: chooser.choose("copy")
        }
        Shortcut {
            sequence: "S"
            enabled: chooser.visible
            onActivated: chooser.choose("save")
        }
        Shortcut {
            sequence: "B"
            enabled: chooser.visible
            onActivated: chooser.choose("both")
        }
        Shortcut {
            sequence: "Escape"
            enabled: chooser.visible
            onActivated: chooser.choose("discard")
        }
    }
}
