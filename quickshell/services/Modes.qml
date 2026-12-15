pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
    id: modes
    property bool caffeineActive: false
    property bool dndActive: false
    property bool loaded: false
    readonly property string modesFile: Paths.dataPath("modes.json")
    function snapshot(): string {
        return JSON.stringify({caffeine: modes.caffeineActive, dnd: modes.dndActive, bluelight: modes.bluelightActive});
    }
    function persist(): void {
        if (!modes.loaded || modes.modesFile === "")
            return;
        writer.write(modes.modesFile, modes.snapshot(), true);
    }
    onCaffeineActiveChanged: modes.persist()
    onDndActiveChanged: modes.persist()
    onBluelightActiveChanged: modes.persist()
    function setCaffeine(on: bool): void {
        modes.caffeineActive = on;
        Notifs.notify({app: "caffeine", summary: on ? "Caffeine on" : "Caffeine off", syncId: "caffeine", timeout: Theme.osdTimeout});
    }
    function toggleCaffeine(): void {
        if (!modes.caffeineActive) {
            caffeineCheck.running = true;
            return;
        }
        modes.setCaffeine(false);
    }
    function toggleDnd(): void {
        modes.dndActive = !modes.dndActive;
        Notifs.notify({app: "dnd", summary: modes.dndActive ? "DND on" : "DND off", syncId: "dnd", timeout: Theme.osdTimeout});
    }
    property bool bluelightActive: false
    property int pendingBluelight: -1
    property bool pendingBluelightQuiet: false
    function setBluelight(on: bool): void {
        modes.applyBluelight(on, false);
    }
    function applyBluelight(on: bool, quiet: bool): void {
        modes.bluelightActive = on;
        if (bluelightProc.running) {
            modes.pendingBluelight = on ? 1 : 0;
            modes.pendingBluelightQuiet = quiet;
            return;
        }
        modes.startBluelight(on, quiet);
    }
    function startBluelight(on: bool, quiet: bool): void {
        bluelightProc.quiet = quiet;
        bluelightProc.target = on;
        bluelightProc.command = ["timeout", "3", "hyprctl", "hyprsunset", "temperature", on ? "4000" : "6000"];
        bluelightProc.running = true;
    }
    function toggleBluelight(): void {
        modes.setBluelight(!modes.bluelightActive);
    }
    Process {
        id: sleepInhibitProc
        command: ["systemd-inhibit", "--what=sleep", "--who=Quickshell", "--why=Caffeine mode", "sleep", "infinity"]
        running: modes.caffeineActive
        onExited: exitCode => {
            if (modes.caffeineActive && exitCode !== 0) {
                modes.caffeineActive = false;
                Notifs.notify({app: "caffeine", summary: "Caffeine failed", body: "inhibitor exited, turned off", timeout: Theme.osdTimeout});
            }
        }
    }
    Process {
        id: idleInhibitProc
        command: ["systemd-inhibit", "--what=idle", "--who=Quickshell", "--why=Caffeine mode", "sleep", "infinity"]
        running: modes.caffeineActive && !LockIntent.locked
        onExited: exitCode => {
            if (modes.caffeineActive && !LockIntent.locked && exitCode !== 0) {
                modes.caffeineActive = false;
                Notifs.notify({app: "caffeine", summary: "Caffeine failed", body: "inhibitor exited, turned off", timeout: Theme.osdTimeout});
            }
        }
    }
    Process {
        id: caffeineCheck
        command: ["timeout", "5", "sh", "-c", "command -v systemd-inhibit >/dev/null"]
        onExited: exitCode => {
            if (exitCode !== 0)
                Notifs.notify({app: "caffeine", summary: "Caffeine unavailable", body: "systemd-inhibit not found", timeout: Theme.osdTimeout});
            else if (!modes.caffeineActive)
                modes.setCaffeine(true);
        }
    }
    Process {
        id: bluelightProc
        property bool quiet: false
        property bool target: false
        onExited: exitCode => {
            if (modes.pendingBluelight >= 0) {
                const next = modes.pendingBluelight === 1;
                const quiet = modes.pendingBluelightQuiet;
                modes.pendingBluelight = -1;
                modes.pendingBluelightQuiet = false;
                modes.startBluelight(next, quiet);
                return;
            }
            if (exitCode !== 0) {
                modes.bluelightActive = false;
                if (!bluelightProc.quiet)
                    Notifs.notify({app: "bluelight", summary: "Bluelight failed", body: "hyprsunset did not accept the change", syncId: "bluelight", timeout: Theme.osdTimeout});
            } else if (!bluelightProc.quiet) {
                Notifs.notify({app: "bluelight", summary: bluelightProc.target ? "Bluelight on" : "Bluelight off", syncId: "bluelight", timeout: Theme.osdTimeout});
            }
        }
    }
    Process {
        id: staleLockCleanup
        command: ["timeout", "5", "sh", "-c", "ps -eo pid=,ppid=,args= | awk '$2 == 1 && /systemd-inhibit/ && /--who=Quickshell/ && /sleep infinity/ {print $1}' | xargs -r kill"]
        Component.onCompleted: staleLockCleanup.running = true
    }
    AtomicWriter {
        id: writer
    }
    Process {
        id: loader
        property bool loadDone: false
        command: Paths.boundedReadCommand(modes.modesFile, 16384)
        stdout: StdioCollector {
            onStreamFinished: {
                if (loader.loadDone)
                    return;
                loader.loadDone = true;
                try {
                    if (text.length > 16384)
                        throw "modes file too large";
                    const obj = JSON.parse(text);
                    if (obj && typeof obj === "object") {
                        if (typeof obj.caffeine === "boolean")
                            modes.caffeineActive = obj.caffeine;
                        if (typeof obj.dnd === "boolean")
                            modes.dndActive = obj.dnd;
                        if (typeof obj.bluelight === "boolean")
                            modes.bluelightActive = obj.bluelight;
                    }
                } catch (_) {
                    console.warn("quickshell: modes.json corrupt, keeping defaults");
                }
                modes.loaded = true;
                modes.applyBluelight(modes.bluelightActive, true);
            }
        }
        onExited: exitCode => {
            if (loader.loadDone)
                return;
            loader.loadDone = true;
            modes.loaded = true;
            modes.applyBluelight(false, true);
        }
        Component.onCompleted: {
            if (modes.modesFile !== "")
                loader.running = true;
            else
                modes.loaded = true;
        }
    }
}
