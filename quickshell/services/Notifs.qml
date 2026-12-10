pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
Singleton {
    id: notifs
    property var toasts: []
    property var pending: []
    property bool suppressToasts: false
    property var center: []
    property bool centerVisible: false
    readonly property var groups: {
        notifs.center;
        return notifs.buildGroups();
    }
    readonly property int count: notifs.center.length
    readonly property int criticalCount: notifs.center.filter(e => notifs.isCritical(e?.n)).length
    property int toastSeq: 0
    property var openQueue: []
    property var activeOpen: null
    property int openSeq: 0
    property int openActiveSeq: -1
    property int openProcessSeq: -1
    property bool openTimedOut: false
    readonly property string openScript: `
app="$1"
entry="$2"
path="$3"
if [ -f "$path" ] && xdg-open "$path" >/dev/null 2>&1; then
    exit 0
fi
addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$app" --arg d "$entry" 'def norm: ascii_downcase; def exact($v;$p): ($p != "") and (($v // "" | norm) == ($p | norm)); def part($v;$p): ($p != "") and (($v // "" | norm) | contains($p | norm)); sort_by(if (.focusHistoryID // -1) < 0 then 999999 else .focusHistoryID end) as $clients | first($clients[] | select(exact(.class;$a) or exact(.initialClass;$a) or exact(.class;$d) or exact(.initialClass;$d))) // first($clients[] | select(part(.class;$a) or part(.initialClass;$a) or part(.class;$d) or part(.initialClass;$d))) | .address // empty' 2>/dev/null)
if [ -n "$addr" ]; then
    hyprctl dispatch "hl.dsp.focus({ window = 'address:$addr' })" >/dev/null 2>&1 || hyprctl dispatch "focuswindow address:$addr" >/dev/null 2>&1
    exit 0
fi
[ -n "$entry" ] || exit 1
gtk-launch "$entry" >/dev/null 2>&1 && exit 0
case "$entry" in
    *.desktop) exit 1 ;;
    *) gtk-launch "$entry.desktop" >/dev/null 2>&1 && exit 0 ;;
esac
exit 1
`
    function syncIdOf(n): var {
        return n?.hints ? n.hints["x-canonical-private-synchronous"] : undefined;
    }
    function isOwnFeedback(app: string): bool {
        if (app === "dnd" || app === "caffeine" || app === "bluelight" || app === "screenshot")
            return true;
        return app === "volume" || app === "brightness" || app === "media" || app === "power" || app === "emoji" || app === "clipboard" || app === "settings";
    }
    function isOsd(n): bool {
        if (!n || n.qsInternal !== true)
            return false;
        const k = n.qsSyncKey;
        return k === "volume" || k === "brightness" || k === "mic" || k === "media" || k === "charger" || k === "caffeine" || k === "dnd";
    }
    function bypassesDnd(n): bool {
        if (n?.qsInternal === true)
            return true;
        if (notifs.isOwnFeedback(n?.appName ?? ""))
            return true;
        return notifs.isCritical(n);
    }
    function showInFullscreen(n): bool {
        return notifs.isCritical(n);
    }
    function isCritical(n): bool {
        return n?.urgency === NotificationUrgency.Critical;
    }
    function toastKey(t): var {
        return t && t.qsToastId !== undefined ? t.qsToastId : t;
    }
    function sameToast(a, b): bool {
        if (a === b)
            return true;
        if (!a || !b)
            return false;
        return notifs.toastKey(a) === notifs.toastKey(b);
    }
    function unlistToast(n): void {
        if (!n)
            return;
        notifs.toasts = notifs.toasts.filter(t => !notifs.sameToast(t, n));
        notifs.pending = notifs.pending.filter(t => !notifs.sameToast(t, n));
    }
    function hideToast(n): void {
        if (!n) {
            console.warn("quickshell: hideToast called without notification");
            return;
        }
        notifs.unlistToast(n);
    }
    function dismissToast(n): void {
        if (!n)
            return;
        notifs.hideToast(n);
        if (n.transient === true)
            notifs.safeDismiss(n);
    }
    function expireToast(n): void {
        if (!n || n.resident === true)
            return;
        notifs.hideToast(n);
        if (n.transient === true)
            notifs.safeDismiss(n);
    }
    function finishActivation(n, ok, entry): void {
        const sender = {
            appName: n?.appName ?? "",
            desktopEntry: n?.desktopEntry ?? ""
        };
        const path = notifs.filepathOf(n);
        const internal = n?.qsInternal === true;
        notifs.hideToast(n);
        if (entry)
            notifs.closeEntry(entry);
        else
            notifs.closeEntryFor(n);
        if (!ok) {
            notifs.openEntry({
                appName: sender.appName,
                desktopEntry: sender.desktopEntry,
                filepath: path
            }, () => {});
        } else if (!internal && path === "") {
            notifs.openEntry(sender, () => {});
        }
    }
    function finishToastAfterAction(n, ok): void {
        if (!n)
            return;
        notifs.finishActivation(n, ok);
    }
    function groupKeyOf(n): string {
        const de = notifs.desktopEntryOf(n);
        if (de !== "")
            return "de:" + de.toLowerCase();
        const app = notifs.truncStr(n?.appName ?? "", 128).trim().toLowerCase();
        return app !== "" ? "app:" + app : "other";
    }
    function groupLabel(n): string {
        const app = notifs.truncStr(n?.appName ?? "", 128).trim();
        if (app !== "")
            return app;
        const de = notifs.desktopEntryOf(n);
        return de !== "" ? de : "Notifications";
    }
    function iconOf(n): string {
        const cands = [n?.image, n?.appIcon];
        const hit = cands.find(s => typeof s === "string" && s !== "");
        return notifs.truncStr(hit ?? "", 512);
    }
    function appIconOf(n): string {
        return notifs.truncStr(n?.appIcon ?? "", 512);
    }
    function buildGroups(): var {
        const out = [];
        const byKey = ({});
        for (const e of notifs.center) {
            let g = byKey[e.key];
            if (g === undefined) {
                g = {
                    key: e.key,
                    label: e.app,
                    icon: notifs.appIconOf(e.n),
                    items: []
                };
                byKey[e.key] = g;
                out.push(g);
            }
            g.items.push(e);
        }
        return out;
    }
    function entryFor(n): var {
        if (!n)
            return null;
        return notifs.center.find(e => e.n === n) ?? null;
    }
    function addToCenter(n): void {
        if (!n || n.qsInternal === true || n.transient === true)
            return;
        if (notifs.center.some(e => e.n === n || (typeof n.id === "number" && e.id === n.id)))
            return;
        const key = notifs.groupKeyOf(n);
        const entry = {
            n: n,
            id: typeof n.id === "number" ? n.id : -1,
            key: key,
            app: notifs.groupLabel(n),
            addedAt: typeof n.addedAt === "number" ? n.addedAt : Date.now()
        };
        let next = [entry, ...notifs.center];
        const dropped = [];
        let kept = 0;
        next = next.filter(e => {
            if (e.key !== key)
                return true;
            kept += 1;
            if (kept <= Theme.centerPerApp)
                return true;
            dropped.push(e);
            return false;
        });
        if (next.length > Theme.centerMax) {
            for (const e of next.slice(Theme.centerMax))
                dropped.push(e);
            next = next.slice(0, Theme.centerMax);
        }
        notifs.center = next;
        for (const e of dropped)
            notifs.disposeEntry(e);
    }
    function removeByNotification(n): void {
        if (!n)
            return;
        const next = notifs.center.filter(e => e.n !== n);
        if (next.length !== notifs.center.length)
            notifs.center = next;
    }
    function disposeEntry(e): void {
        const n = e?.n;
        if (!n)
            return;
        notifs.hideToast(n);
        if (n._qsOnClosed) {
            notifs.detachClosed(n);
            try {
                n.dismiss();
            } catch (_) {}
        }
    }
    function closeEntry(e): void {
        if (!e)
            return;
        if (notifs.center.indexOf(e) >= 0)
            notifs.center = notifs.center.filter(x => x !== e);
        notifs.disposeEntry(e);
    }
    function closeEntryFor(n): void {
        const e = notifs.entryFor(n);
        if (e)
            notifs.closeEntry(e);
    }
    function closeGroup(key): void {
        for (const e of [...notifs.center]) {
            if (e.key === key)
                notifs.closeEntry(e);
        }
    }
    function clearAll(): void {
        for (const e of [...notifs.center])
            notifs.closeEntry(e);
    }
    function openCenterEntry(entry, onDone): void {
        const n = entry?.n ?? null;
        if (!n) {
            if (onDone)
                onDone(false);
            return;
        }
        let ok = false;
        try {
            ok = notifs.activateDefault(n);
        } catch (_) {
            ok = false;
        }
        notifs.finishActivation(n, ok, entry);
        if (onDone)
            onDone(true);
    }
    function shelveToasts(): void {
        if (notifs.toasts.length === 0)
            return;
        notifs.pending = [...notifs.toasts, ...notifs.pending].slice(0, Theme.toastMax);
        notifs.toasts = [];
    }
    function setSuppressed(suppressed: bool): void {
        notifs.suppressToasts = suppressed;
        if (suppressed)
            notifs.shelveToasts();
        else
            notifs.flushPending();
    }
    function effectiveTimeout(t): int {
        if (!t)
            return Theme.toastTimeout;
        const exp = t.expireTimeout;
        if (exp > 0) {
            if (t.urgency === NotificationUrgency.Low)
                return Math.min(exp, Theme.lowToastTimeout);
            return exp;
        }
        if (t.resident === true || exp === 0)
            return -1;
        if (t.urgency === NotificationUrgency.Critical)
            return Theme.criticalToastTimeout;
        if (t.urgency === NotificationUrgency.Low)
            return Theme.lowToastTimeout;
        return Theme.toastTimeout;
    }
    function flushPending(): void {
        const room = Math.max(0, Theme.toastMax - notifs.toasts.length);
        const now = Date.now();
        const fresh = notifs.pending.slice(0, room).filter(t => {
                if (notifs.isExpired(t, now)) {
                    if (t.transient === true)
                        notifs.safeDismiss(t);
                    return false;
                }
                return true;
            });
        for (const t of fresh)
            notifs.stampToast(t);
        notifs.toasts = [...fresh, ...notifs.toasts];
        notifs.pending = notifs.pending.slice(room);
    }
    function stampToast(n): void {
        if (!n)
            return;
        try {
            n.addedAt = Date.now();
        } catch (_) {}
    }
    property int timeTick: 0
    function timeAgo(when): string {
        // Read the tick so this re-evaluates when the refresh timer fires.
        notifs.timeTick;
        const t = when instanceof Date ? when.getTime() : Number(when ?? 0);
        if (!(t > 0) || !isFinite(t))
            return "";
        const s = Math.max(0, Math.floor((Date.now() - t) / 1000));
        if (s < 60)
            return "now";
        const m = Math.floor(s / 60);
        if (m < 60)
            return m + "m";
        const h = Math.floor(m / 60);
        if (h < 24)
            return h + "h";
        const d = Math.floor(h / 24);
        if (d < 7)
            return d + "d";
        return Qt.formatDateTime(new Date(t), "d MMM");
    }
    function isExpired(t, now): bool {
        const timeout = notifs.effectiveTimeout(t);
        if (!(timeout > 0))
            return false;
        return (now - (t.addedAt ?? now)) > timeout + 2000;
    }
    function sweepExpired(): void {
        const now = Date.now();
        for (const t of [...notifs.toasts, ...notifs.pending]) {
            if (notifs.isExpired(t, now))
                notifs.expireToast(t);
        }
    }
    function safeDismiss(n): void {
        if (!n)
            return;
        try {
            n.dismiss();
        } catch (_) {}
        notifs.detachClosed(n);
    }
    function detachClosed(n): void {
        if (!n || !n._qsOnClosed)
            return;
        try {
            n.closed.disconnect(n._qsOnClosed);
        } catch (_) {}
        n._qsOnClosed = null;
    }
    function trackClosed(n): void {
        if (!n || n.qsInternal === true)
            return;
        notifs.detachClosed(n);
        try {
            n._qsOnClosed = function () {
                notifs.hideToast(n);
                notifs.removeByNotification(n);
                notifs.detachClosed(n);
            };
            n.closed.connect(n._qsOnClosed);
        } catch (_) {
            n._qsOnClosed = null;
        }
    }
    function filepathOf(notification): string {
        const hints = notification?.hints;
        const p = hints && typeof hints["filepath"] === "string" ? hints["filepath"] : "";
        return notifs.safeFilepath(p);
    }
    function safeFilepath(p: string): string {
        if (typeof p !== "string" || p === "" || p.length > 4096)
            return "";
        if (p.startsWith("file://")) {
            const stripped = p.slice(7);
            if (!stripped.startsWith("/") || stripped.includes("\n") || stripped.includes("\0"))
                return "";
            const lower = stripped.toLowerCase();
            if (lower.endsWith(".desktop") || lower.endsWith(".sh") || lower.endsWith(".exe"))
                return "";
            return stripped;
        }
        if (!p.startsWith("/") || p.includes("\n") || p.includes("\0") || p.includes(".."))
            return "";
        const lower = p.toLowerCase();
        if (lower.endsWith(".desktop") || lower.endsWith(".sh") || lower.endsWith(".exe"))
            return "";
        return p;
    }
    function desktopEntryOf(n): string {
        return notifs.truncStr(n?.desktopEntry ?? "", 256).trim();
    }
    function launchKeyOf(n): string {
        const de = notifs.desktopEntryOf(n);
        if (de !== "")
            return de;
        const app = notifs.truncStr(n?.appName ?? n?.app ?? "", 256).trim().toLowerCase();
        return app.replace(/\s+/g, "-");
    }
    function openEntry(entry, onDone): void {
        const app = notifs.truncStr(entry?.appName ?? entry?.app ?? "", 256).trim();
        const key = notifs.launchKeyOf(entry);
        const path = notifs.safeFilepath(entry?.filepath ?? "");
        if (app === "" && key === "" && path === "") {
            if (onDone)
                onDone(false);
            return;
        }
        if (notifs.openQueue.length >= 8)
            notifs.openQueue = notifs.openQueue.slice(1);
        notifs.openQueue = [...notifs.openQueue, {
                app: app,
                key: key,
                path: path,
                onDone: onDone
            }];
        notifs.pumpOpen();
    }
    function pumpOpen(): void {
        if (openProcess.running || openDelay.running || notifs.openQueue.length === 0)
            return;
        notifs.openTimedOut = false;
        notifs.activeOpen = notifs.openQueue[0];
        notifs.openQueue = notifs.openQueue.slice(1);
        notifs.openActiveSeq = ++notifs.openSeq;
        openDelay.restart();
    }
    function finishOpen(ok: bool, seq: int): void {
        if (!notifs.activeOpen || seq !== notifs.openActiveSeq)
            return;
        openTimeout.stop();
        const req = notifs.activeOpen;
        notifs.activeOpen = null;
        notifs.openActiveSeq = -1;
        notifs.openProcessSeq = -1;
        if (!ok)
            console.warn("quickshell: notification open failed for", req.app, req.key);
        if (req && req.onDone) {
            try {
                req.onDone(ok);
            } catch (_) {}
        }
        notifs.pumpOpen();
    }
    function activateAction(notification, action): bool {
        if (!notification || !action)
            return false;
        const path = notifs.filepathOf(notification);
        const id = action?.identifier ?? "";
        if (path !== "" && (id === "open" || id === "path" || id === "default")) {
            if (id === "path") {
                if (path.length > 4096)
                    return false;
                Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy', "qs", path]);
            } else {
                Quickshell.execDetached(["xdg-open", path]);
            }
            return true;
        }
        try {
            action.invoke();
        } catch (_) {
            return false;
        }
        return true;
    }
    function defaultActionOf(actions): var {
        const list = actions ?? [];
        return list.find(a => (a?.identifier ?? "") === "default") ?? null;
    }
    function secondaryActionsOf(actions): var {
        const list = actions ?? [];
        return list.filter(a => (a?.identifier ?? "") !== "default").slice(0, 3);
    }
    function activateDefault(live): bool {
        if (!live)
            return false;
        const act = notifs.defaultActionOf(live?.actions ?? []);
        if (!act)
            return false;
        return notifs.activateAction(live, act);
    }
    function truncStr(v, max: int): string {
        const s = typeof v === "string" ? v : String(v ?? "");
        return s.length > max ? s.slice(0, max) : s;
    }
    function richBody(body): string {
        let s = String(body ?? "");
        if (s === "")
            return "";
        const tags = [];
        const keep = function (m) {
            tags.push(m);
            return "\uE000" + (tags.length - 1) + "\uE001";
        };
        s = s.replace(/<\/?(?:b|i|u)>/gi, keep);
        s = s.replace(/<a\s+href="([^"]*)">/gi, function (m, href) {
                return keep(/^https?:\/\//i.test(href) ? m : '<a href="#">');
            });
        s = s.replace(/<\/a>/gi, keep);
        s = s.replace(/<img\s+src="([^"]*)"\s*\/?>/gi, function (m, src) {
                return /^https?:\/\//i.test(src) ? keep(m) : "";
            });
        s = s.replace(/&(?!amp;|lt;|gt;|quot;|#\d+;|#x[0-9a-fA-F]+;)/g, "&amp;");
        s = s.replace(/</g, "&lt;").replace(/>/g, "&gt;");
        s = s.replace(/\uE000(\d+)\uE001/g, function (m, k) {
                return tags[Number(k)] ?? "";
            });
        return s;
    }
    NotificationServer {
        id: server
        actionsSupported: true
        imageSupported: true
        bodyMarkupSupported: true
        persistenceSupported: false
        keepOnReload: true
        onNotification: notification => notifs.handleNotification(notification)
    }
    function handleNotification(notification): void {
        if (!notification)
            return;
        const internal = notification.qsInternal === true;
        const reemit = !internal && notification._qsCentered === true;
        if (!internal)
            notification._qsCentered = true;
        if (!reemit)
            notifs.stampToast(notification);
        const syncId = notifs.syncIdOf(notification);
        if (syncId !== undefined) {
            for (const old of [...notifs.toasts, ...notifs.pending]) {
                if (notifs.syncIdOf(old) === syncId) {
                    notifs.hideToast(old);
                    if (old.transient === true)
                        notifs.safeDismiss(old);
                }
            }
            for (const e of [...notifs.center]) {
                if (notifs.syncIdOf(e.n) === syncId)
                    notifs.closeEntry(e);
            }
        }
        notifs.addToCenter(notification);
        notification.tracked = true;
        notifs.trackClosed(notification);
        if (reemit)
            return;
        if (Modes.dndActive && !notifs.bypassesDnd(notification))
            return;
        if (notifs.suppressToasts) {
            if (syncId === undefined || (notification.actions ?? []).length > 0)
                notifs.pending = [notification, ...notifs.pending].slice(0, Theme.toastMax);
            return;
        }
        let next = [notification, ...notifs.toasts].slice(0, Theme.toastMax);
        if (notifs.isOsd(notification))
            next = [next[0], ...next.slice(1).filter(t => !notifs.isOsd(t))];
        notification.qsToastId = ++notifs.toastSeq;
        notifs.toasts = next;
    }
    function notify(opts): void {
        const o = opts ?? {};
        if (o.syncId !== undefined && !(Modes.dndActive && !notifs.isOwnFeedback(o.app ?? ""))) {
            const cur = [...notifs.toasts, ...notifs.pending].find(t => t && t.qsInternal === true && t.qsSyncKey === o.syncId);
            if (cur) {
                cur.appName = o.app ?? cur.appName;
                cur.summary = o.summary ?? "";
                cur.body = o.body ?? "";
                cur.urgency = o.urgency ?? NotificationUrgency.Normal;
                cur.appIcon = o.icon ?? "";
                cur.expireTimeout = o.timeout ?? Theme.toastTimeout;
                notifs.stampToast(cur);
                cur.hints = {};
                if (o.hints !== undefined && typeof o.hints === "object" && o.hints !== null)
                    for (const hk in o.hints)
                        cur.hints[hk] = o.hints[hk];
                if (o.value !== undefined)
                    cur.hints["value"] = o.value;
                cur.hints["x-canonical-private-synchronous"] = o.syncId;
                if (o.filepath !== undefined)
                    cur.hints["filepath"] = o.filepath;
                notifs.toastSeq += 1;
                notifs.toasts = notifs.toasts.slice();
                return;
            }
        }
        const hints = {};
        if (o.hints !== undefined && typeof o.hints === "object" && o.hints !== null)
            for (const hk in o.hints)
                hints[hk] = o.hints[hk];
        if (o.value !== undefined)
            hints["value"] = o.value;
        if (o.syncId !== undefined)
            hints["x-canonical-private-synchronous"] = o.syncId;
        if (o.filepath !== undefined)
            hints["filepath"] = o.filepath;
        notifs.handleNotification({
            appName: o.app ?? "",
            summary: o.summary ?? "",
            body: o.body ?? "",
            urgency: o.urgency ?? NotificationUrgency.Normal,
            transient: false,
            resident: false,
            hints: hints,
            actions: o.actions ?? [],
            image: "",
            appIcon: o.icon ?? "",
            expireTimeout: o.timeout ?? Theme.toastTimeout,
            qsInternal: true,
            qsSyncKey: o.syncId,
            tracked: false,
            dismiss: () => {},
            closed: {
                connect: () => {},
                disconnect: () => {}
            }
        });
    }
    Timer {
        id: expirySweep
        interval: 10000
        repeat: true
        running: notifs.toasts.length + notifs.pending.length > 0
        onTriggered: notifs.sweepExpired()
    }
    Timer {
        id: timeRefresh
        interval: 60000
        repeat: true
        running: notifs.toasts.length + notifs.pending.length > 0 || notifs.centerVisible
        onTriggered: notifs.timeTick += 1
    }
    onCenterVisibleChanged: {
        if (notifs.centerVisible)
            notifs.timeTick += 1;
    }
    Process {
        id: openProcess
        onExited: exitCode => {
            if (notifs.openTimedOut) {
                notifs.openTimedOut = false;
                notifs.finishOpen(false, notifs.openProcessSeq);
                return;
            }
            notifs.finishOpen(exitCode === 0, notifs.openProcessSeq);
        }
    }
    Timer {
        id: openDelay
        interval: Theme.focusDelay
        repeat: false
        onTriggered: {
            if (!notifs.activeOpen) {
                notifs.pumpOpen();
                return;
            }
            openProcess.command = ["timeout", "3", "sh", "-c", notifs.openScript, "qs", notifs.activeOpen.app, notifs.activeOpen.key, notifs.activeOpen.path];
            notifs.openProcessSeq = notifs.openActiveSeq;
            openTimeout.restart();
            openProcess.running = true;
        }
    }
    Timer {
        id: openTimeout
        interval: 4000
        repeat: false
        onTriggered: {
            if (!openProcess.running)
                return;
            notifs.openTimedOut = true;
            openProcess.running = false;
        }
    }

}
