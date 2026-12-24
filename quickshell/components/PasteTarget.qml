import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import "PasteUtils.js" as PasteUtils

Item {
    id: root
    property string address: ""
    property string winClass: ""
    readonly property bool valid: PasteUtils.validAddress(address)
    readonly property alias probing: focusProbe.running

    function probe(): void {
        focusProbe.start();
    }
    function stopProbe(): void {
        focusProbe.cancel();
    }
    function cancelProbe(): void {
        root.stopProbe();
        root.address = "";
        root.winClass = "";
    }
    function paste(): bool {
        if (!root.valid)
            return false;
        Hyprland.dispatch(PasteUtils.pasteCommand(root.address, root.winClass));
        return true;
    }

    TimedProcess {
        id: focusProbe
        timeoutMs: 5000
        command: ["sh", "-c", "hyprctl activewindow -j 2>/dev/null | jq -r '[.address,.class] | @tsv' 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const r = PasteUtils.parseFocusProbe(text);
                root.address = r.address;
                root.winClass = r.winClass;
            }
        }
        onTimeout: {
            root.address = "";
            root.winClass = "";
        }
    }
}
