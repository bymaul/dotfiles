import QtQuick

Item {
    id: keys
    required property var host
    property bool navActive: true
    property var step: null
    property var confirm: null
    property var remove: null

    Shortcut { sequences: ["j", "Down"]; enabled: keys.host.visible && keys.navActive; onActivated: { if (keys.step) keys.step(1); } }
    Shortcut { sequences: ["k", "Up"]; enabled: keys.host.visible && keys.navActive; onActivated: { if (keys.step) keys.step(-1); } }
    Shortcut { sequences: ["Return", "Enter", "Space"]; enabled: keys.host.visible && keys.navActive; onActivated: { if (keys.confirm) keys.confirm(); } }
    Shortcut { sequences: ["d", "Delete"]; enabled: keys.host.visible && keys.navActive && keys.remove !== null; onActivated: { if (keys.remove) keys.remove(); } }
}
