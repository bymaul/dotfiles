import QtQuick
import Quickshell
import "../popups"
import "../services" as Services

Item {
    id: root
    required property var bar
    required property var clock

    property string pendingOpen: ""
    property string pendingPickerTab: ""
    property var pendingReturnTo: null
    property string pendingOpenFocus: ""
    property var coveredPopups: []
    readonly property var screenshotTool: root.bar?.screenshotTool ?? null
    readonly property bool pickerActive: (root.screenshotTool?.pickerActive) === true
    readonly property bool pickerCovered: (root.screenshotTool?.pickerCovered) === true
    onPickerCoveredChanged: {
        if (root.pickerCovered)
            root.parkForCover();
    }
    onPickerActiveChanged: {
        if (!root.pickerActive)
            root.restoreAfterCover();
    }
    function closePopup(p): void {
        if (typeof p.close === "function")
            p.close();
        else
            p.visible = false;
    }
    function parkForCover(): void {
        const vis = [];
        for (const p of root.exclusivePopups) {
            if (p && p.visible) {
                vis.push(p);
                if (p.returnTo !== undefined)
                    p.returnTo = null;
                root.closePopup(p);
            }
        }
        root.coveredPopups = vis;
    }
    function restoreAfterCover(): void {
        const vis = root.coveredPopups ?? [];
        root.coveredPopups = [];
        if (vis.length > 0) {
            const anchor = root.bar.currentPopupAnchor();
            for (const p of vis) {
                if (!p || p.visible)
                    continue;
                if (p.anchor && anchor)
                    p.anchor.window = anchor;
                p.visible = true;
            }
        }
        root.flushPending();
    }

    readonly property var popupDefs: [
        {name: "control", item: controlPanelPopup, right: true},
        {name: "launcher", loader: launcherLoader, right: false},
        {name: "picker", loader: pickerLoader, right: false}
    ]

    function defFor(name: string): var {
        for (const d of root.popupDefs) {
            if (d.name === name)
                return d;
        }
        return null;
    }
    function itemFor(def: var): var {
        if (!def)
            return null;
        if (def.item)
            return def.item;
        return def.loader ? def.loader.item : null;
    }

    readonly property var exclusivePopups: {
        const out = [];
        for (const d of root.popupDefs)
            out.push(root.itemFor(d));
        return out;
    }
    readonly property var rightPopups: {
        const out = [];
        for (const d of root.popupDefs) {
            if (d.right)
                out.push(root.itemFor(d));
        }
        return out;
    }

    property int rightPopupBottom: {
        const top = Services.Theme.popupTopGap;
        let bottom = 0;
        for (const p of root.rightPopups) {
            if (p && p.visible && p.height > 0)
                bottom = Math.max(bottom, top + p.height);
        }
        return bottom;
    }
    property int rightPopupWidth: {
        let w = 0;
        for (const p of root.rightPopups) {
            if (p && p.visible)
                w = Math.max(w, p.width);
        }
        return w > 0 ? w : Services.Theme.popupWidth;
    }

    function popupByName(name: string): var {
        return root.itemFor(root.defFor(name));
    }
    function ensurePopup(name: string): var {
        const def = root.defFor(name);
        if (!def)
            return null;
        if (def.loader)
            def.loader.active = true;
        return root.itemFor(def);
    }
    function applyPendingPickerTab(target): void {
        const pickerTab = root.pendingPickerTab;
        if (pickerTab === "")
            return;
        root.pendingPickerTab = "";
        if (typeof target.setOpenTab === "function")
            target.setOpenTab(pickerTab);
    }
    function flushPending(): void {
        if (root.pendingOpen === "")
            return;
        if (root.pickerActive)
            return;
        const target = root.popupByName(root.pendingOpen);
        if (!target) {
            root.pendingOpen = "";
            root.pendingPickerTab = "";
            root.pendingReturnTo = null;
            root.pendingOpenFocus = "";
            return;
        }
        const back = root.pendingReturnTo;
        const focus = root.pendingOpenFocus;
        root.pendingOpen = "";
        root.pendingReturnTo = null;
        root.pendingOpenFocus = "";
        root.applyPendingPickerTab(target);
        root.showExclusive(target, back, focus);
    }
    function closePopups(): void {
        for (const p of root.exclusivePopups) {
            if (!p)
                continue;
            if (p.returnTo !== undefined)
                p.returnTo = null;
            root.closePopup(p);
        }
        if (root.pickerCovered)
            root.coveredPopups = (root.coveredPopups ?? []).filter(p => p && p.visible);
    }
    function closeForPicker(name: string, returnTo = null): void {
        const current = root.popupByName(name);
        if (current && current.visible)
            root.showExclusive(current, returnTo);
    }
    function isControlPage(name: string): bool {
        return name === "wifi" || name === "bluetooth" || name === "audio" || name === "settings" || name === "power";
    }
    function isPickerTab(name: string): bool {
        return name === "clipboard" || name === "emoji";
    }
    function showPopup(name: string, returnTo = null, focus = ""): void {
        if (root.isControlPage(name)) {
            if (controlPanelPopup.visible && !root.pickerActive) {
                if (controlPanelPopup.page === name)
                    controlPanelPopup.close();
                else
                    controlPanelPopup.openPage(name, "", name, true);
                return;
            }
            controlPanelPopup.setOpenPage(name);
            root.showPopup("control", returnTo, focus);
            return;
        }
        if (root.isPickerTab(name)) {
            const current = root.popupByName("picker");
            if (root.pickerActive) {
                root.closeForPicker("picker", returnTo);
                return;
            }
            if (current && current.visible) {
                if (current.activeTabName === name)
                    current.close();
                else
                    current.openTab(name);
                return;
            }
            root.pendingPickerTab = name;
            root.showPopup("picker", returnTo, focus);
            return;
        }
        if (root.pickerActive) {
            root.closeForPicker(name, returnTo);
            return;
        }
        const target = root.ensurePopup(name);
        if (target) {
            root.pendingOpen = "";
            root.pendingReturnTo = null;
            root.pendingOpenFocus = "";
            root.applyPendingPickerTab(target);
            root.showExclusive(target, returnTo, focus);
        } else {
            root.pendingOpen = name;
            root.pendingReturnTo = returnTo;
            root.pendingOpenFocus = focus;
        }
    }
    function togglePopup(name: string, focus = ""): void {
        root.showPopup(name, null, focus);
    }
    function openNotificationsFocus(): void {
        if (!controlPanelPopup.visible || root.pickerActive) {
            root.togglePopup("control", "notifications");
            return;
        }
        controlPanelPopup.openNotificationsFocus();
    }
    function showExclusive(target, returnTo = null, focus = ""): void {
        if (!target)
            return;
        const open = !target.visible;
        if (open && root.pickerActive)
            return;
        root.closePopups();
        if (open) {
            if (returnTo && returnTo.anchor && returnTo.anchor.window)
                target.anchor.window = returnTo.anchor.window;
            else
                target.anchor.window = root.bar.currentPopupAnchor();
        }
        target.returnTo = open ? returnTo : null;
        if (open && focus !== "" && typeof target.setOpenFocus === "function")
            target.setOpenFocus(focus);
        target.visible = open;
        if (open && target.useGrab !== false && typeof target.regrab === "function")
            target.regrab();
    }
    function recoverFocus(): void {
        for (const p of root.exclusivePopups) {
            if (!p || !p.visible || typeof p.recoverFocus !== "function")
                continue;
            p.recoverFocus();
        }
    }
    function followPopupAnchor(anchor): void {
        if (!anchor)
            return;
        for (const p of root.exclusivePopups) {
            if (!p || !p.anchor || p.anchor.window === anchor)
                continue;
            if (!p.visible)
                continue;
            if (typeof p.reanchor === "function") {
                p.reanchor(anchor);
            } else {
                p.anchor.window = anchor;
            }
        }
    }

    ControlPanelPopup {
        id: controlPanelPopup
        bar: root.bar
        clock: root.clock
    }
    LazyLoader {
        id: launcherLoader
        component: Component {
            LauncherPopup {
                bar: root.bar
            }
        }
        onItemChanged: root.flushPending()
    }
    LazyLoader {
        id: pickerLoader
        component: Component {
            PickerPopup {
                bar: root.bar
            }
        }
        onItemChanged: root.flushPending()
    }
}
