import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import "../components"
import "../services" as Services
Scope {
    id: root
    property bool recording: false
    property bool stopping: false
    property int elapsed: 0
    property string audio: "desktop"
    property string pendingAudio: ""
    property string currentFile: ""
    property string lastFile: ""
    property int exitCodePending: -1
    property string errText: ""
    property string reviewFile: ""
    property string reviewMeta: ""
    property string previewFile: ""
    property string previewError: ""
    property int previewGeneration: 0
    property var reviewScreen: null
    readonly property var audioOptions: [
        {id: "off", label: "Off"},
        {id: "desktop", label: "Desktop"},
        {id: "mic", label: "Mic"},
        {id: "both", label: "Desktop + Mic"}
    ]
    readonly property int audioIndex: {
        const i = root.audioOptions.findIndex(o => o.id === root.audio);
        return i >= 0 ? i : 1;
    }
    readonly property var targetScreen: {
        const want = Hyprland.focusedMonitor?.name ?? "";
        return Quickshell.screens.find(s => s.name === want) ?? Quickshell.screens[0] ?? null;
    }
    readonly property string recordDir: {
        const home = Quickshell.env("HOME") ?? "";
        return home !== "" ? home + "/Videos/Recordings" : "";
    }
    readonly property string runtimeDir: {
        const r = Quickshell.env("XDG_RUNTIME_DIR") ?? "";
        const home = Quickshell.env("HOME") ?? "";
        if (r !== "")
            return r + "/quickshell/recorder";
        if (home !== "")
            return home + "/.cache/quickshell/recorder";
        return "";
    }
    function validAudio(id): string {
        return root.audioOptions.some(o => o.id === id) ? id : "desktop";
    }
    function audioFlag(id): string {
        if (id === "desktop")
            return "default_output";
        if (id === "mic")
            return "default_input";
        if (id === "both")
            return "default_output|default_input";
        return "";
    }
    function formatDuration(seconds): string {
        const total = Math.max(0, Math.round(Number(seconds) || 0));
        const minutes = Math.floor(total / 60);
        const secs = total % 60;
        return minutes + ":" + (secs < 10 ? "0" : "") + secs;
    }
    function formatSize(bytes): string {
        const n = Number(bytes) || 0;
        if (n <= 0)
            return "";
        if (n >= 1073741824)
            return (n / 1073741824).toFixed(1) + " GB";
        if (n >= 1048576)
            return (n / 1048576).toFixed(1) + " MB";
        if (n >= 1024)
            return Math.round(n / 1024) + " KB";
        return Math.round(n) + " B";
    }
    function removePath(path: string): void {
        if (path !== "")
            Quickshell.execDetached(["rm", "-f", "--", path]);
    }
    function monitorName(): string {
        const s = root.targetScreen;
        return s && s.name ? String(s.name) : "";
    }
    function monitorLabel(): string {
        const name = root.monitorName();
        return name !== "" ? name : "No focused monitor";
    }
    function openMenu(): void {
        if (root.recording || root.stopping)
            return;
        if (review.visible)
            root.closeReview();
        startDelay.stop();
        root.pendingAudio = "";
        root.audio = root.validAudio(Services.Settings.recordAudio);
        menu.visible = true;
    }
    function closeMenu(): void {
        menu.visible = false;
    }
    function setAudio(id: string): void {
        root.audio = root.validAudio(id);
    }
    function cycleAudio(dir: int): void {
        const n = root.audioOptions.length;
        const i = root.audioIndex;
        root.audio = root.audioOptions[(i + dir + n) % n].id;
    }
    function startDeferred(audioId): void {
        if (root.recording || root.stopping)
            return;
        if (review.visible)
            root.closeReview();
        startDelay.stop();
        root.pendingAudio = root.validAudio(audioId);
        startDelay.restart();
    }
    function startFromMenu(): void {
        if (!menu.visible)
            return;
        root.pendingAudio = root.audio;
        menu.visible = false;
        startDelay.restart();
    }
    function toggle(): void {
        if (menu.visible) {
            root.closeMenu();
            return;
        }
        if (root.recording) {
            root.stop();
            return;
        }
        if (!root.stopping)
            root.openMenu();
    }
    function start(audioId): void {
        if (root.recording || root.stopping)
            return;
        const id = root.validAudio(audioId);
        const monitor = root.monitorName();
        if (monitor === "") {
            root.notify("Recording failed", "No focused monitor");
            return;
        }
        if (root.recordDir === "") {
            root.notify("Recording failed", "Home directory unavailable");
            return;
        }
        if (review.visible)
            root.closeReview();
        startDelay.stop();
        root.pendingAudio = "";
        if (menu.visible)
            menu.visible = false;
        const stamp = Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss");
        let file = root.recordDir + "/screenrecording-" + stamp + ".mp4";
        if (file === root.lastFile)
            file = root.recordDir + "/screenrecording-" + stamp + "-2.mp4";
        root.lastFile = file;
        root.audio = id;
        Services.Settings.setRecordAudio(id);
        root.currentFile = file;
        root.elapsed = 0;
        root.exitCodePending = -1;
        root.errText = "";
        root.stopping = false;
        root.recording = true;
        const args = ["gpu-screen-recorder", "-w", monitor, "-f", "60", "-c", "mp4", "-k", "h264", "-ac", "aac"];
        const flag = root.audioFlag(id);
        if (flag !== "")
            args.push("-a", flag);
        args.push("-o", file);
        recorderProc.command = ["sh", "-c", 'mkdir -p -- "$1" || exit 1; shift; exec "$@"', "qs", root.recordDir].concat(args);
        recorderProc.running = true;
    }
    function stop(): void {
        if (!root.recording || root.stopping)
            return;
        if (!recorderProc.running) {
            root.recording = false;
            root.elapsed = 0;
            return;
        }
        root.stopping = true;
        recorderProc.signal(2);
        stopTimeout.restart();
    }
    function tryFinish(): void {
        if (root.exitCodePending < 0)
            return;
        const code = root.exitCodePending;
        root.exitCodePending = -1;
        finishDelay.stop();
        root.finishExit(code);
    }
    function finishExit(code: int): void {
        const file = root.currentFile;
        const secs = root.elapsed;
        const err = root.errText.trim().replace(/\s+/g, " ").slice(0, 240);
        stopTimeout.stop();
        finishDelay.stop();
        root.recording = false;
        root.stopping = false;
        root.elapsed = 0;
        root.currentFile = "";
        root.errText = "";
        if (code === 0) {
            if (file !== "")
                root.showReview(file, secs);
            return;
        }
        root.notify("Recording failed", err !== "" ? err : "gpu-screen-recorder exited with code " + code);
    }
    function notify(summary: string, body: string): void {
        Services.Notifs.notify({app: "recording", summary: summary, body: body, timeout: 8000});
    }
    function showReview(file: string, secs: int): void {
        if (review.visible)
            root.closeReview();
        root.reviewFile = file;
        root.reviewScreen = root.targetScreen;
        root.reviewMeta = root.formatDuration(secs) + " · MP4";
        root.previewFile = "";
        root.previewError = "";
        root.previewGeneration += 1;
        const gen = root.previewGeneration;
        review.visible = true;
        infoProc.generation = gen;
        infoProc.command = [
            "timeout", "5", "ffprobe", "-v", "error", "-select_streams", "v:0",
            "-show_entries", "format=duration,size:stream=width,height",
            "-of", "json", "--", file
        ];
        infoProc.running = true;
        if (root.runtimeDir === "") {
            root.previewError = "Preview unavailable";
            return;
        }
        const out = root.runtimeDir + "/qs-recording-preview-" + gen + "-" + Date.now() + ".gif";
        previewProc.generation = gen;
        previewProc.outFile = out;
        previewProc.errText = "";
        previewProc.command = ["timeout", "20", "sh", "-c", `
mkdir -p "$3"; chmod 700 "$3" || exit 1
find "$3" -maxdepth 1 -type f -name "qs-recording-preview-*.gif" -mmin +60 -delete 2>/dev/null || true
ffmpeg -hide_banner -loglevel error -y -ss 0 -t 8 -i "$1" -an -vf "fps=10,scale='min(320,iw)':-2:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=64:stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3" -loop 0 "$2"
`, "qs", file, out, root.runtimeDir];
        previewProc.running = true;
    }
    function openReview(): void {
        const file = root.reviewFile;
        if (file === "")
            return;
        root.closeReview();
        Quickshell.execDetached(["xdg-open", file]);
    }
    function closeReview(): void {
        if (!review.visible && root.reviewFile === "" && root.previewFile === "" && !previewProc.running)
            return;
        const preview = root.previewFile;
        const pending = previewProc.outFile;
        root.previewGeneration += 1;
        infoProc.generation = -1;
        if (infoProc.running)
            infoProc.running = false;
        previewProc.generation = -1;
        if (previewProc.running)
            previewProc.running = false;
        previewProc.outFile = "";
        review.visible = false;
        root.reviewFile = "";
        root.reviewScreen = null;
        root.reviewMeta = "";
        root.previewFile = "";
        root.previewError = "";
        if (preview !== "")
            root.removePath(preview);
        if (pending !== "" && pending !== preview)
            root.removePath(pending);
    }
    function deleteReview(): void {
        const file = root.reviewFile;
        if (file === "")
            return;
        root.closeReview();
        root.removePath(file);
        if (root.lastFile === file)
            root.lastFile = "";
    }
    Timer {
        id: startDelay
        interval: 180
        repeat: false
        onTriggered: {
            const audioId = root.pendingAudio !== "" ? root.pendingAudio : root.audio;
            root.pendingAudio = "";
            root.start(audioId);
        }
    }
    Timer {
        id: stopTimeout
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.stopping && recorderProc.running)
                recorderProc.signal(15);
        }
    }
    Timer {
        id: finishDelay
        interval: 40
        repeat: false
        onTriggered: root.tryFinish()
    }
    Timer {
        id: elapsedTimer
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.elapsed += 1
    }
    Process {
        id: recorderProc
        stderr: StdioCollector {
            onStreamFinished: {
                root.errText = text;
                root.tryFinish();
            }
        }
        onExited: exitCode => {
            root.exitCodePending = exitCode;
            finishDelay.restart();
        }
    }
    Process {
        id: infoProc
        property int generation: -1
        stdout: StdioCollector {
            onStreamFinished: {
                if (infoProc.generation !== root.previewGeneration)
                    return;
                try {
                    const data = JSON.parse(text);
                    const stream = data.streams && data.streams.length > 0 ? data.streams[0] : {};
                    const format = data.format || {};
                    const parts = [];
                    const duration = Number(format.duration);
                    if (isFinite(duration) && duration > 0)
                        parts.push(root.formatDuration(duration));
                    const width = Number(stream.width);
                    const height = Number(stream.height);
                    if (isFinite(width) && isFinite(height) && width > 0 && height > 0)
                        parts.push(Math.round(width) + "×" + Math.round(height));
                    const size = root.formatSize(format.size);
                    if (size !== "")
                        parts.push(size);
                    if (parts.length > 0)
                        root.reviewMeta = parts.join(" · ");
                } catch (_) {}
            }
        }
    }
    Process {
        id: previewProc
        property int generation: -1
        property string outFile: ""
        property string errText: ""
        stderr: StdioCollector {
            onStreamFinished: previewProc.errText = text;
        }
        onExited: exitCode => {
            if (previewProc.generation !== root.previewGeneration) {
                if (previewProc.outFile !== "")
                    root.removePath(previewProc.outFile);
                return;
            }
            if (exitCode === 0 && previewProc.outFile !== "") {
                root.previewFile = previewProc.outFile;
                return;
            }
            root.previewError = "Preview unavailable";
            if (previewProc.outFile !== "")
                root.removePath(previewProc.outFile);
            const msg = previewProc.errText.trim();
            if (msg !== "")
                console.warn("quickshell: recording preview failed: " + msg.slice(0, 300));
        }
    }
    Process {
        id: inhibitProc
        command: ["systemd-inhibit", "--what=idle:sleep", "--who=Quickshell", "--why=Screen recording", "sleep", "infinity"]
        running: root.recording && !root.stopping
        onExited: exitCode => {
            if (root.recording && !root.stopping && exitCode !== 0)
                console.warn("quickshell: recording idle inhibitor exited with code " + exitCode);
        }
    }
    PanelWindow {
        id: menu
        screen: root.targetScreen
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
        WlrLayershell.namespace: "qs-recorder-menu"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        onVisibleChanged: {
            if (visible) {
                root.audio = root.validAudio(Services.Settings.recordAudio);
                menuGrabTimer.restart();
            } else {
                menuGrab.active = false;
                menuGrabTimer.stop();
            }
        }
        HyprlandFocusGrab {
            id: menuGrab
            windows: [menu]
            onCleared: root.closeMenu()
        }
        Timer {
            id: menuGrabTimer
            interval: Services.Theme.grabDelay
            repeat: false
            onTriggered: menuGrab.active = true
        }
        Rectangle {
            id: card
            width: menu.width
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
                        width: parent.width - meta.width - parent.spacing
                        text: "Record screen"
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        id: meta
                        anchors.verticalCenter: parent.verticalCenter
                        text: "60 fps · MP4"
                        color: Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                    }
                }
                Text {
                    width: parent.width
                    text: root.monitorLabel()
                    color: Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px11
                    elide: Text.ElideRight
                }
                Text {
                    text: "Audio"
                    color: Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px10
                    font.weight: Font.Medium
                }
                ActionPills {
                    width: parent.width
                    actions: root.audioOptions.map(o => ({text: o.label, action: o.id}))
                    focusedIndex: root.audioIndex
                    onPicked: action => root.setAudio(action.action)
                }
                ConfirmRow {
                    choice: -1
                    noLabel: "Cancel"
                    yesLabel: "Start"
                    accentYes: true
                    onPicked: index => {
                        if (index === 1)
                            root.startFromMenu();
                        else
                            root.closeMenu();
                    }
                }
                HintText {
                    text: "Tab audio · Enter start · Esc cancel"
                }
            }
        }
        Shortcut {
            sequences: ["Left", "Up", "Shift+Tab"]
            enabled: menu.visible
            onActivated: root.cycleAudio(-1)
        }
        Shortcut {
            sequences: ["Right", "Down", "Tab"]
            enabled: menu.visible
            onActivated: root.cycleAudio(1)
        }
        Shortcut {
            sequence: "Return"
            autoRepeat: false
            enabled: menu.visible
            onActivated: root.startFromMenu()
        }
        Shortcut {
            sequence: "Escape"
            autoRepeat: false
            enabled: menu.visible
            onActivated: root.closeMenu()
        }
    }
    PanelWindow {
        id: review
        screen: root.reviewScreen ?? root.targetScreen
        anchors {
            bottom: true
            right: true
        }
        margins.bottom: 20
        margins.right: Services.Theme.popupMargin
        implicitWidth: Services.Theme.popupWidth
        implicitHeight: reviewCard.height
        visible: false
        color: Services.Theme.transparent
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-recorder-review"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        onVisibleChanged: {
            if (visible) {
                reviewGrabTimer.restart();
            } else {
                reviewGrab.active = false;
                reviewGrabTimer.stop();
            }
        }
        HyprlandFocusGrab {
            id: reviewGrab
            windows: [review]
            onCleared: root.closeReview()
        }
        Timer {
            id: reviewGrabTimer
            interval: Services.Theme.grabDelay
            repeat: false
            onTriggered: reviewGrab.active = true
        }
        Rectangle {
            id: reviewCard
            width: review.width
            height: reviewContent.height + 20
            color: Services.Theme.bg
            border.width: 1
            border.color: Services.Theme.border
            Column {
                id: reviewContent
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
                        width: parent.width - reviewMetaText.width - parent.spacing
                        text: "Recording"
                        color: Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        id: reviewMetaText
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.reviewMeta
                        color: Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                    }
                }
                Text {
                    width: parent.width
                    text: root.reviewFile !== "" ? root.reviewFile.split("/").pop() : ""
                    color: Services.Theme.fg
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px11
                    elide: Text.ElideRight
                }
                Rectangle {
                    width: parent.width
                    height: 180
                    color: Services.Theme.surface
                    border.width: 1
                    border.color: Services.Theme.border
                    clip: true
                    AnimatedImage {
                        id: preview
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: false
                        playing: review.visible
                        source: root.previewFile !== "" ? "file://" + root.previewFile : ""
                        visible: root.previewFile !== "" && status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.previewError === "" && (root.previewFile === "" || preview.status !== Image.Ready)
                        text: "Loading preview…"
                        color: Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.previewError !== ""
                        text: root.previewError
                        color: Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px11
                    }
                }
                ActionPills {
                    width: parent.width
                    actions: [
                        {text: "Open", action: "open"},
                        {text: "Delete", action: "delete", danger: true}
                    ]
                    onPicked: action => {
                        if (action.action === "open")
                            root.openReview();
                        else
                            root.deleteReview();
                    }
                }
                HintText {
                    text: "o open · d delete · Esc close"
                }
            }
        }
        Shortcut {
            sequences: ["O", "Return"]
            autoRepeat: false
            enabled: review.visible
            onActivated: root.openReview()
        }
        Shortcut {
            sequences: ["D", "Delete"]
            autoRepeat: false
            enabled: review.visible
            onActivated: root.deleteReview()
        }
        Shortcut {
            sequence: "Escape"
            autoRepeat: false
            enabled: review.visible
            onActivated: root.closeReview()
        }
    }
}
