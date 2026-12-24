import QtQuick
import Quickshell.Io

Item {
    id: root
    property int timeoutMs: 8000
    property bool timedOut: false
    property alias command: proc.command
    property alias stdout: proc.stdout
    readonly property alias running: proc.running
    signal timeout()
    signal completed(int exitCode)

    function start(): void {
        root.timedOut = false;
        proc.running = true;
        timeoutTimer.restart();
    }
    function stopTimer(): void {
        timeoutTimer.stop();
    }
    function cancel(): void {
        root.timedOut = false;
        timeoutTimer.stop();
        if (proc.running)
            proc.running = false;
    }

    Process {
        id: proc
        onRunningChanged: {
            if (proc.running)
                timeoutTimer.restart();
            else
                timeoutTimer.stop();
        }
        onExited: exitCode => {
            timeoutTimer.stop();
            if (root.timedOut) {
                root.timedOut = false;
                return;
            }
            root.completed(exitCode);
        }
    }
    Timer {
        id: timeoutTimer
        interval: root.timeoutMs
        repeat: false
        onTriggered: {
            if (!proc.running)
                return;
            root.timedOut = true;
            proc.running = false;
            root.timeout();
        }
    }
}
