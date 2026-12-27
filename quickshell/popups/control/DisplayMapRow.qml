import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup

    readonly property bool arranging: root.popup.displayArrange
    readonly property bool focused: root.popup.selectedKey === "display-layout"
    readonly property var names: {
        if (root.arranging && (root.popup.displayArrangeOrder ?? []).length > 0)
            return root.popup.displayArrangeOrder;
        return root.popup.displayOrder();
    }
    readonly property string axis: root.arranging ? root.popup.displayArrangeAxis : Services.Monitors.layoutAxis(Services.Monitors.layoutMonitors())
    readonly property var boxes: {
        const order = root.names ?? [];
        const W = Math.max(1, stage.width);
        const H = Math.max(1, stage.height);
        const sizes = [];
        for (let i = 0; i < order.length; i++) {
            const name = String(order[i] ?? "");
            if (name === "")
                continue;
            const eff = Services.Monitors.effSize(name) ?? {w: 1920, h: 1080};
            const w = Number(eff.w) > 0 ? Number(eff.w) : 1920;
            const h = Number(eff.h) > 0 ? Number(eff.h) : 1080;
            sizes.push({name: name, aspect: w / Math.max(1, h), res: Services.Monitors.monitorResKey(name)});
        }
        const n = sizes.length;
        if (n === 0)
            return [];
        const pad = 8;
        const gap = 6;
        const placed = {};
        if (root.axis === "column") {
            const baseW = Math.min(104, W - 2 * pad);
            const rawHs = sizes.map(s => baseW / Math.max(0.35, s.aspect));
            let total = gap * (n - 1);
            for (let i = 0; i < n; i++)
                total += rawHs[i];
            const scale = Math.min(1, Math.max(0.1, (H - 2 * pad) / Math.max(1, total)));
            const bw = baseW * scale;
            const g = gap * scale;
            let y = (H - total * scale) / 2;
            for (let i = 0; i < n; i++) {
                const bh = rawHs[i] * scale;
                placed[sizes[i].name] = {x: (W - bw) / 2, y: y, w: bw, h: bh};
                y += bh + g;
            }
        } else {
            const baseH = Math.min(58, H - 2 * pad);
            const rawWs = sizes.map(s => baseH * s.aspect);
            let total = gap * (n - 1);
            for (let i = 0; i < n; i++)
                total += rawWs[i];
            const scale = Math.min(1, Math.max(0.1, (W - 2 * pad) / Math.max(1, total)));
            const bh = baseH * scale;
            const g = gap * scale;
            let x = (W - total * scale) / 2;
            for (let i = 0; i < n; i++) {
                const bw = rawWs[i] * scale;
                placed[sizes[i].name] = {x: x, y: (H - bh) / 2, w: bw, h: bh};
                x += bw + g;
            }
        }
        const out = [];
        const stable = sizes.slice().sort((a, b) => a.name.localeCompare(b.name));
        for (const s of stable) {
            const p = placed[s.name];
            if (!p)
                continue;
            out.push({
                key: s.name,
                name: s.name,
                res: s.res,
                x: p.x,
                y: p.y,
                w: p.w,
                h: p.h,
                active: root.arranging && s.name === root.popup.displayArrangeName
            });
        }
        return out;
    }

    width: parent ? parent.width : 0
    height: parent ? parent.height : 102
    color: root.arranging ? Services.Theme.activeBg : Services.Theme.transparent
    border.width: 1
    border.color: root.arranging || root.focused ? Services.Theme.accent : Services.Theme.border
    clip: true

    Item {
        id: stage
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 8
            leftMargin: 8
            rightMargin: 8
            bottom: parent.bottom
            bottomMargin: root.arranging ? 24 : 8
        }
        Repeater {
            model: root.boxes
            delegate: Rectangle {
                id: box
                required property var modelData
                x: box.modelData.x
                y: box.modelData.y
                width: box.modelData.w
                height: box.modelData.h
                color: box.modelData.active ? Services.Theme.accent : Services.Theme.surface
                border.width: 1
                border.color: box.modelData.active ? Services.Theme.accentFg : Services.Theme.border
                opacity: root.arranging && !box.modelData.active ? 0.72 : 1
                Behavior on x {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on width {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Column {
                    anchors.centerIn: parent
                    width: Math.max(1, parent.width - 6)
                    spacing: 1
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: box.modelData.name
                        color: box.modelData.active ? Services.Theme.accentFg : Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        visible: box.height >= 40 && box.modelData.res !== ""
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: box.modelData.res
                        color: box.modelData.active ? Services.Theme.accentFg : Services.Theme.dim
                        opacity: Services.Theme.isLight ? 1 : 0.85
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px10
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.popup.clickDisplayMonitor(box.modelData.name)
                }
            }
        }
    }
    Text {
        visible: root.arranging
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 6
        }
        text: "Tab switch · arrows move · Enter apply · Esc cancel"
        color: Services.Theme.dim
        font.family: Services.Theme.font
        font.pixelSize: Services.Theme.px10
        textFormat: Text.PlainText
    }
}
