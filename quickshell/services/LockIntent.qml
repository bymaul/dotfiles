pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: intent

    readonly property string file: Paths.statePath("locked")
    property bool known: false
    property bool locked: false

    function markLocked(): void {
        intent.locked = true;
        intent.persist("1");
    }
    function markUnlocked(): void {
        intent.locked = false;
        intent.persist("0");
    }
    function persist(value: string): void {
        if (intent.file === "")
            return;
        writer.write(intent.file, value, false);
    }

    Process {
        id: reader
        command: Paths.boundedReadCommand(intent.file, 1)
        stdout: StdioCollector {
            onStreamFinished: {
                intent.locked = text.trim() === "1";
                intent.known = true;
            }
        }
        onExited: {
            if (!intent.known) {
                intent.locked = false;
                intent.known = true;
            }
        }
        Component.onCompleted: {
            if (intent.file !== "")
                reader.running = true;
            else
                intent.known = true;
        }
    }
    Timer {
        interval: 1000
        running: !intent.known
        repeat: false
        onTriggered: intent.known = true
    }
    AtomicWriter {
        id: writer
    }
}
