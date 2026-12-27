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
                root.notifySaved(file);
            return;
        }
        root.notify("Recording failed", err !== "" ? err : "gpu-screen-recorder exited with code " + code);
    }
    function notify(summary: string, body: string): void {
        Services.Notifs.notify({app: "recording", summary: summary, body: body, timeout: 8000});
    }
    function notifySaved(file: string): void {
        Services.Notifs.notify({
            app: "recording",
            summary: "Recording saved",
            body: file.split("/").pop(),
            icon: "video-x-generic-symbolic",
            filepath: file,
            timeout: 10000,
            actions: [{identifier: "default", text: "Open"}, {identifier: "path", text: "Copy path"}]
        });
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
}
