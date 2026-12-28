import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../services" as Services
PopupWindow {
    id: base
    required property var bar
    property string anchorMode: "right"
    property bool useGrab: true
    property bool preventClose: false
    readonly property bool pickerActive: (bar?.screenshotTool?.pickerActive) === true
    property int busyMs: 1500
    function reanchor(newWindow): void {
        if (!newWindow || base.anchor.window === newWindow)
            return;
        if (base.pendingAnchor !== null) {
            base.pendingAnchor = newWindow;
            return;
        }
        if (!base.visible) {
            base.anchor.window = newWindow;
            return;
        }
        base.pendingAnchor = newWindow;
        base.wasVisible = true;
        base.reanchoring = true;
        base.visible = false;
        deferredReanchorTimer.restart();
    }
    property var pendingAnchor: null
    property bool wasVisible: false
    property bool reanchoring: false
    Timer {
        id: deferredReanchorTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (base.pendingAnchor)
                base.anchor.window = base.pendingAnchor;
            base.pendingAnchor = null;
            if (base.wasVisible) {
                base.preventClose = true;
                preventCloseTimer.restart();
                base.visible = true;
                base.wasVisible = false;
                base.kickGrab();
            }
            base.reanchoring = false;
        }
    }
    Timer {
        id: preventCloseTimer
        interval: 400
        repeat: false
        onTriggered: base.preventClose = false
    }
    function kickBusy(): void {
        base.preventClose = true;
        base.regrab();
        busySettle.restart();
    }
    property var returnTo: null
    property Item focusTarget: null
    property double openedAt: 0
    property bool grabSuspended: false
    function focusTargetNow(): void {
        if (base.focusTarget && base.visible)
            base.focusTarget.forceActiveFocus();
    }
    function suspendGrab(): void {
        base.grabSuspended = true;
        base.preventClose = false;
        busyKeep.stop();
        busySettle.stop();
        grabTimer.stop();
        grabRecovery.stop();
        focusRetry.stop();
        grab.active = false;
    }
    function resumeGrab(): void {
        if (!base.grabSuspended)
            return;
        base.grabSuspended = false;
        if (base.visible && !base.pickerActive)
            base.regrab();
    }
    function regrab(): void {
        if (base.pickerActive || base.grabSuspended)
            return;
        if (!grab.active && base.visible)
            grab.active = true;
    }
    function kickGrab(): void {
        if (base.pickerActive || base.grabSuspended)
            return;
        if (base.visible && base.useGrab)
            grabTimer.restart();
    }
    function recoverFocus(): void {
        if (!base.visible || base.pickerActive || !base.useGrab || base.grabSuspended)
            return;
        base.preventClose = true;
        busySettle.restart();
        grab.active = false;
        grabRecovery.restart();
    }
    function finishFocusRecovery(): void {
        if (!base.visible || base.pickerActive || !base.useGrab || base.grabSuspended)
            return;
        grab.active = true;
        base.focusTargetNow();
        if (base.focusTarget && !base.focusTarget.activeFocus) {
            base.focusAttempts = 0;
            focusRetry.restart();
        }
    }
    function close(): void {
        const hadGrab = grab.active;
        const back = base.pickerActive ? null : base.returnTo;
        base.returnTo = null;
        base.wasVisible = false;
        base.reanchoring = false;
        base.grabSuspended = false;
        base.pendingAnchor = null;
        deferredReanchorTimer.stop();
        preventCloseTimer.stop();
        busyKeep.stop();
        busySettle.stop();
        grabTimer.stop();
        grabRecovery.stop();
        focusRetry.stop();
        base.preventClose = false;
        base.visible = false;
        if (back) {
            back.visible = true;
            if (hadGrab && back.useGrab !== false && typeof back.regrab === "function")
                back.regrab();
        }
    }
    function escArmed(): bool {
        return true;
    }
    function cancelOrClose(): void {
        base.close();
    }
    function escapeAction(): void {
        base.cancelOrClose();
    }
    function stepListView(view, dir: int, stride: int): void {
        if (!view || view.count === 0)
            return;
        view.currentIndex = Services.Theme.clamp(view.currentIndex + dir * (stride ?? 1), 0, view.count - 1);
        view.positionViewAtIndex(view.currentIndex, ListView.Contain);
    }
    function clampListView(view): void {
        if (!view)
            return;
        if (view.currentIndex >= view.count)
            view.currentIndex = Math.max(0, view.count - 1);
    }
    Shortcut {
        sequence: "Escape"
        autoRepeat: false
        enabled: base.visible && base.escArmed()
        onActivated: base.escapeAction()
    }
    Shortcut {
        sequence: "q"
        enabled: base.visible && base.escArmed()
        onActivated: base.cancelOrClose()
    }
    anchor.window: bar
    readonly property var anchorWin: base.anchor.window ?? bar
    readonly property real anchorWidth: anchorWin && anchorWin.width ? anchorWin.width : (bar && bar.width ? bar.width : 0)
    readonly property real anchorScreenHeight: anchorWin && anchorWin.screen && anchorWin.screen.height ? anchorWin.screen.height : (bar && bar.screen && bar.screen.height ? bar.screen.height : 0)
    readonly property string anchorScreenName: anchorWin && anchorWin.screen && anchorWin.screen.name ? anchorWin.screen.name : (bar && bar.screen && bar.screen.name ? bar.screen.name : "")
    readonly property bool anchorFullscreen: Services.HyprBridge.isAnyFullscreen(base.anchorScreenName)
    readonly property real rightTop: Services.Theme.popupTopGap
    readonly property real bottomReserve: (base.anchorFullscreen ? 0 : Services.Theme.barHeight) + Services.Theme.popupMargin
    readonly property real clampedRightTop: base.anchorScreenHeight > 0 ? Services.Theme.clamp(base.anchorScreenHeight - base.height - base.bottomReserve, Services.Theme.popupTopGap, base.rightTop) : base.rightTop
    readonly property real middleTop: anchorScreenHeight > 0 ? Math.max(Services.Theme.popupTopGap, anchorScreenHeight / 2 - height / 2 - (base.anchorFullscreen ? 0 : Services.Theme.barHeight)) : Services.Theme.popupTopGap
    anchor.rect.x: base.anchorMode === "middle" ? anchorWidth / 2 - width / 2 : anchorWidth - width - Services.Theme.popupMargin
    anchor.rect.y: base.anchorMode === "middle" ? base.middleTop : base.clampedRightTop
    visible: false
    color: Services.Theme.transparent
    onPickerActiveChanged: {
        if (!base.pickerActive && base.visible && base.useGrab)
            base.kickGrab();
    }
    onVisibleChanged: {
        if (!base.visible) {
            grab.active = false;
            grabTimer.stop();
            focusRetry.stop();
        } else {
            base.openedAt = Date.now();
            base.kickGrab();
            base.focusTargetNow();
        }
    }
    HyprlandFocusGrab {
        id: grab
        windows: [base]
        onActiveChanged: {
            if (grab.active && base.visible) {
                base.focusAttempts = 0;
                base.focusTargetNow();
                if (base.focusTarget && !base.focusTarget.activeFocus)
                    focusRetry.restart();
            } else {
                focusRetry.stop();
            }
        }
        onCleared: {
            if (grab.active)
                return;
            if (!base.visible)
                return;
            if (base.pickerActive || base.grabSuspended)
                return;
            if (base.preventClose) {
                base.regrab();
                return;
            }
            if (Date.now() - base.openedAt < 250) {
                base.regrab();
                return;
            }
            base.close();
        }
    }
    property int focusAttempts: 0
    Timer {
        id: focusRetry
        interval: 50
        running: false
        repeat: false
        onTriggered: {
            if (!base.visible || !grab.active || !base.focusTarget) {
                base.focusAttempts = 0;
                return;
            }
            if (base.focusTarget.activeFocus) {
                base.focusAttempts = 0;
                return;
            }
            if (base.focusAttempts >= 5) {
                base.focusAttempts = 0;
                return;
            }
            base.focusAttempts += 1;
            base.focusTargetNow();
            focusRetry.restart();
        }
    }
    Timer {
        id: grabTimer
        interval: Services.Theme.grabDelay
        running: false
        repeat: false
        onTriggered: grab.active = true
    }
    Timer {
        id: grabRecovery
        interval: Math.max(80, Services.Theme.grabDelay)
        running: false
        repeat: false
        onTriggered: base.finishFocusRecovery()
    }
    Timer {
        id: busyKeep
        interval: 200
        repeat: true
        running: base.preventClose && base.visible && !base.pickerActive && !base.grabSuspended
        onTriggered: base.regrab()
    }
    Timer {
        id: busySettle
        interval: base.busyMs
        repeat: false
        onTriggered: {
            base.preventClose = false;
            if (base.visible && !base.pickerActive)
                base.regrab();
        }
    }
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged(): void {
            if (base.pickerActive || base.grabSuspended)
                return;
            if (base.visible && base.useGrab) {
                grab.active = false;
                base.kickGrab();
            }
        }
    }
    Connections {
        target: base
        function onWindowConnected(): void {
            if (base.pickerActive || base.grabSuspended)
                return;
            if (base.visible && base.useGrab)
                base.kickGrab();
        }
    }
}
