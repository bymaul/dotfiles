import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    property bool busy: false
    property string currentFile: ""
    property string currentText: ""
    property bool currentNewline: true
    property string pendingFile: ""
    property string pendingText: ""
    property bool pendingNewline: true
    property bool hasPending: false
    property bool timedOut: false
    property int retryAttempts: 0
    signal wrote(string file, bool ok)
    function validFile(file: string): bool {
        if (typeof file !== "string" || file === "" || file.length > 512)
            return false;
        if (file.includes("\n") || file.includes("\0"))
            return false;
        return true;
    }
    function write(file: string, text: string, newline: bool): void {
        if (!root.validFile(file)) {
            console.warn("quickshell: AtomicWriter rejecting invalid file path");
            root.wrote(typeof file === "string" ? file : "", false);
            return;
        }
        if (typeof text !== "string") {
            root.wrote(file, false);
            return;
        }
        if (root.busy) {
            root.pendingFile = file;
            root.pendingText = text;
            root.pendingNewline = newline ?? true;
            root.hasPending = true;
            return;
        }
        root.retryAttempts = 0;
        root.hasPending = false;
        retryTimer.stop();
        root.start(file, text, newline ?? true);
    }
    function start(file: string, text: string, newline: bool): void {
        retryTimer.stop();
        if (!root.validFile(file)) {
            console.warn("quickshell: AtomicWriter rejecting invalid file path");
            root.busy = false;
            root.hasPending = false;
            root.wrote(typeof file === "string" ? file : "", false);
            return;
        }
        root.busy = true;
        root.currentFile = file;
        root.currentText = text;
        root.currentNewline = newline;
        writer.command = ["sh", "-c", 'umask 077; d=$(dirname "$2"); mkdir -p "$d"; chmod 700 "$d"; printf "%s' + (newline ? '\\n' : '') + '" "$1" > "$2.tmp"; mv -f "$2.tmp" "$2"; chmod 600 "$2"', "qs", text, file];
        writer.running = true;
        writeTimeout.restart();
    }
    Process {
        id: writer
        onExited: exitCode => {
            writeTimeout.stop();
            if (root.timedOut) {
                root.timedOut = false;
                return;
            }
            root.retryAttempts = 0;
            if (root.hasPending) {
                const f = root.pendingFile;
                const t = root.pendingText;
                const n = root.pendingNewline;
                root.hasPending = false;
                root.start(f, t, n);
                return;
            }
            const f = root.currentFile;
            root.busy = false;
            root.wrote(f, exitCode === 0);
        }
    }
    Timer {
        id: retryTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (root.busy || !root.hasPending)
                return;
            const f = root.pendingFile;
            const t = root.pendingText;
            const n = root.pendingNewline;
            root.hasPending = false;
            root.start(f, t, n);
        }
    }
    Timer {
        id: writeTimeout
        interval: 5000
        repeat: false
        onTriggered: {
            if (!writer.running)
                return;
            root.timedOut = true;
            writer.running = false;
            const f = root.currentFile;
            root.busy = false;
            root.wrote(f, false);
            Quickshell.execDetached(["rm", "-f", f + ".tmp"]);
            if (root.hasPending && root.retryAttempts < 2) {
                root.retryAttempts += 1;
                retryTimer.restart();
            } else if (root.hasPending) {
                const pending = root.pendingFile;
                root.hasPending = false;
                root.wrote(pending, false);
            }
        }
    }
}
