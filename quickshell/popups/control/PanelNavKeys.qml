import QtQuick
Item {
    id: keys
    required property var host
    required property var panel
    property bool navActive: true
    property bool horizontal: true
    Shortcut { sequences: ["j", "Down"]; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepVertical(1) }
    Shortcut { sequences: ["k", "Up"]; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepVertical(-1) }
    Shortcut { sequences: ["h", "Left"]; enabled: keys.host.visible && keys.navActive && keys.horizontal; onActivated: keys.panel.adjustSelected(-1) }
    Shortcut { sequences: ["l", "Right"]; enabled: keys.host.visible && keys.navActive && keys.horizontal; onActivated: keys.panel.adjustSelected(1) }
    Shortcut { sequence: "Tab"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.focusNext() }
    Shortcut { sequence: "Shift+Tab"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.focusPrev() }
    Shortcut { sequences: ["Return", "Enter", "Space"]; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.activateSelected() }
    Shortcut { sequence: "m"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.toggleVolumeMute() }
    Shortcut { sequences: ["d", "Delete"]; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.dismissSelected() }
    Shortcut { sequence: "PageDown"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepPage(1) }
    Shortcut { sequence: "PageUp"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepPage(-1) }
    Shortcut { sequence: "Home"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.goListStart() }
    Shortcut { sequence: "End"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.goListEnd() }
    Shortcut { sequence: "w"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepSection(1) }
    Shortcut { sequence: "b"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.stepSection(-1) }
    Shortcut { sequence: "g"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.goFirstSection() }
    Shortcut { sequence: "Shift+G"; enabled: keys.host.visible && keys.navActive; onActivated: keys.panel.goLastSection() }
}
