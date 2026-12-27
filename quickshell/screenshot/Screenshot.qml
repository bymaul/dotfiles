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
    property int stillAttempts: 0
    property int captureSeq: 0
    property int stillGeneration: 0
    property bool probeActive: false
    property bool probeWaiting: false
    property int probeSeq: 0
    property int probeToken: 0
    readonly property bool pickerActive: picker.visible || chooser.visible
    readonly property bool pickerCovered: (picker.visible && picker.stillReady) || chooser.visible
    function stamp(): string {
        return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss-zzz") + "-" + (root.captureSeq++) + "-" + Math.floor(Math.random() * 1000000);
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
        captureTimeout.stop();
        stillRetry.stop();
        winTimeout.stop();
        root.probeWaiting = false;
        root.probeToken = 0;
        root.winResolved = true;
        if (root.probeActive && winProbe.running)
            winProbe.running = false;
        root.stillGeneration += 1;
        captureView.captureSource = null;
        captureWin.visible = false;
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
        const active = captureWin.visible || pickerActive || root.probeActive || root.probeWaiting || probeStartTimer.running || restartTimer.running;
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
        winProbe.command = ["sh", "-c", "W=$(hyprctl activewindow -j 2>/dev/null); M=$(hyprctl monitors -j 2>/dev/null); [ -n \"$M\" ] && [ -n \"$W\" ] && O=$(printf \"%s\\\\n%s\" \"$M\" \"$W\" | jq -r -s '.[1] as $w | select($w.address != null and $w.address != \"\") | (.[0] | ([.[] | select(.id == ($w.monitor // -1))][0] // ([.[] | select(.focused == true)][0]))) as $m | select($m != null) | \"\\($m.x) \\($m.y) \\($w.at[0]) \\($w.at[1]) \\($w.size[0]) \\($w.size[1])\"' 2>/dev/null) && [ -n \"$O\" ] && printf \"%s\\\\n%s\\\\n\" \"$1\" \"$O\"", "qs", String(root.probeToken)];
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
        captureTimeout.stop();
        root.notify("Capture failed", body);
        root.pendingMode = "";
        root.snapScreen = null;
        captureView.captureSource = null;
        captureWin.visible = false;
        if (picker.visible)
            picker.close();
        else
            root.cleanupTmp();
    }
    function tryStill(): void {
        if (!captureWin.visible)
            return;
        const src = captureView.sourceSize;
        const w = root.snapScreen?.width ?? root.targetScreen?.width ?? 0;
        if (src.width > 0 && w > 0)
            root.lastScale = src.width / w;
        const gen = root.stillGeneration;
        captureView.grabToImage(result => {
            if (gen !== root.stillGeneration)
                return;
            if (!result) {
                if (root.stillAttempts < 6 && captureWin.visible) {
                    root.stillAttempts += 1;
                    stillRetry.restart();
                    return;
                }
                root.failCapture("Empty frame");
                return;
            }
            captureTimeout.stop();
            if (!result.saveToFile(root.tmpFile)) {
                root.pendingMode = "";
                captureView.captureSource = null;
                captureWin.visible = false;
                if (picker.visible)
                    picker.close();
                else
                    root.cleanupTmp();
                return;
            }
            const mode = root.pendingMode;
            root.pendingMode = "";
            captureView.captureSource = null;
            captureWin.visible = false;
            if (mode === "full") {
                const file = root.tmpFile;
                root.tmpFile = "";
                root.showChooser(file);
                return;
            }
            still.source = "file://" + root.tmpFile;
            picker.stillReady = true;
        });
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
        captureView.captureSource = root.snapScreen ?? root.targetScreen;
        if (!captureView.captureSource) {
            root.cleanupTmp();
            return;
        }
        captureWin.visible = true;
        captureTimeout.start();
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
                const m = text.trim().match(/^(\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(\d+)\s+(\d+)$/);
                if (!m || parseInt(m[1]) !== root.probeToken)
                    return;
                winTimeout.stop();
                root.probeToken = 0;
                root.winResolved = true;
                const mx = parseInt(m[2]), my = parseInt(m[3]);
                picker.winRect = Qt.rect(parseInt(m[4]) - mx, parseInt(m[5]) - my, parseInt(m[6]), parseInt(m[7]));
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
        id: captureWin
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
        ScreencopyView {
            id: captureView
            anchors.fill: parent
            live: false
            paintCursor: false
            onHasContentChanged: {
                if (hasContent) {
                    root.stillAttempts = 0;
                    root.tryStill();
                }
            }
        }
        Timer {
            id: stillRetry
            interval: 50
            repeat: false
            onTriggered: root.tryStill()
        }
        Timer {
            id: captureTimeout
            interval: 5000
            repeat: false
            onTriggered: root.failCapture("Timed out")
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
        property rect winRect: Qt.rect(0, 0, 0, 0)
        property real startX: 0
        property real startY: 0
        property rect selection: Qt.rect(0, 0, 0, 0)
        property bool selecting: false
        readonly property rect normalized: {
            const s = picker.selection;
            return Qt.rect(Math.min(s.x, s.x + s.width), Math.min(s.y, s.y + s.height), Math.abs(s.width), Math.abs(s.height));
        }
        onStillReadyChanged: {
            if (stillReady && pickMode === "window") {
                picker.selection = Qt.rect(picker.winRect.x, picker.winRect.y, picker.winRect.width, picker.winRect.height);
                picker.acceptSelection();
            }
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
        function acceptSelection(): void {
            const n = picker.normalized;
            const x1 = Services.Theme.clamp(n.x, 0, picker.width);
            const y1 = Services.Theme.clamp(n.y, 0, picker.height);
            const x2 = Services.Theme.clamp(n.x + n.width, 0, picker.width);
            const y2 = Services.Theme.clamp(n.y + n.height, 0, picker.height);
            const r = Qt.rect(x1, y1, Math.max(0, x2 - x1), Math.max(0, y2 - y1));
            if (r.width < 4 || r.height < 4) {
                picker.close();
                return;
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
            const k = root.lastScale;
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
            visible: picker.stillReady
        }
        readonly property real dimOpacity: 0.75
        Rectangle {
            x: 0
            y: 0
            width: picker.width
            height: Math.max(0, picker.normalized.y)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.stillReady
        }
        Rectangle {
            x: 0
            y: picker.normalized.y + picker.normalized.height
            width: picker.width
            height: Math.max(0, picker.height - (picker.normalized.y + picker.normalized.height))
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.stillReady
        }
        Rectangle {
            x: 0
            y: picker.normalized.y
            width: Math.max(0, picker.normalized.x)
            height: Math.max(0, picker.normalized.height)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.stillReady
        }
        Rectangle {
            x: picker.normalized.x + picker.normalized.width
            y: picker.normalized.y
            width: Math.max(0, picker.width - (picker.normalized.x + picker.normalized.width))
            height: Math.max(0, picker.normalized.height)
            color: Services.Theme.bg
            opacity: picker.dimOpacity
            visible: picker.stillReady
        }
        MouseArea {
            anchors.fill: parent
            enabled: picker.stillReady && picker.pickMode === "area"
            hoverEnabled: picker.pickMode === "area"
            cursorShape: picker.pickMode === "area" ? Qt.CrossCursor : Qt.ArrowCursor
            acceptedButtons: Qt.LeftButton
            onPressed: mouse => {
                picker.startX = mouse.x;
                picker.startY = mouse.y;
                picker.selection = Qt.rect(mouse.x, mouse.y, 0, 0);
                picker.selecting = true;
            }
            onPositionChanged: mouse => {
                if (picker.selecting)
                    picker.selection = Qt.rect(picker.startX, picker.startY, mouse.x - picker.startX, mouse.y - picker.startY);
            }
            onReleased: mouse => {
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
            visible: picker.selecting || (picker.stillReady && picker.normalized.width > 0)
            color: Services.Theme.transparent
            border.width: 1
            border.color: Services.Theme.accent
        }
        Rectangle {
            id: sizeBadge
            readonly property string label: Math.round(picker.normalized.width * root.lastScale) + "x" + Math.round(picker.normalized.height * root.lastScale)
            visible: picker.selecting && picker.normalized.width > 0 && picker.normalized.height > 0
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
            visible: picker.stillReady && !picker.selecting && picker.pickMode === "area"
            width: hintLabel.implicitWidth + 20
            height: 24
            color: Services.Theme.surface
            border.width: 1
            border.color: Services.Theme.border
            Text {
                id: hintLabel
                anchors.centerIn: parent
                text: "drag to select · Esc cancels"
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px10
            }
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
                root.saveFile = root.shotDir + "/" + root.stamp() + ".png";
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
