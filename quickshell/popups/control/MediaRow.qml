import QtQuick
import "../../services" as Services

Rectangle {
    id: root
    required property var popup
    property var row: null

    readonly property var player: root.popup.mprisPlayer
    readonly property bool available: root.row === null || root.row.available !== false
    readonly property bool selected: root.row !== null && root.popup.selectedKey === root.row.key
    readonly property bool hovered: hoverArea.containsMouse && root.available
    readonly property color textColor: root.selected ? Services.Theme.accentFg : Services.Theme.fg
    readonly property color mutedColor: root.selected ? Services.Theme.accentFg : Services.Theme.dim
    readonly property string titleText: {
        const identity = Services.Media.cleanLabel(root.player?.identity);
        return Services.Media.cleanLabel(root.player?.trackTitle) || identity || "Unknown";
    }
    readonly property string subtitleText: {
        const parts = [Services.Media.cleanLabel(root.player?.trackArtist), Services.Media.cleanLabel(root.player?.trackAlbum)].filter(s => s !== "");
        return parts.length > 0 ? parts.join(" · ") : Services.Media.cleanLabel(root.player?.identity);
    }
    readonly property real lengthSeconds: {
        const len = Number(root.player?.length ?? 0);
        return isFinite(len) && len > 0 ? len : 0;
    }
    readonly property real positionSeconds: {
        void root.progressTick;
        const pos = Number(root.player?.position ?? 0);
        if (!isFinite(pos) || pos < 0)
            return 0;
        return root.lengthSeconds > 0 ? Math.min(pos, root.lengthSeconds) : pos;
    }
    readonly property bool showProgress: root.player !== null && (root.player.positionSupported ?? false) && (root.player.lengthSupported ?? false) && root.lengthSeconds > 0
    readonly property bool longTrack: root.lengthSeconds >= 3600
    readonly property real progressFraction: root.lengthSeconds > 0 ? Services.Theme.clamp01(root.positionSeconds / root.lengthSeconds) : 0
    readonly property string elapsedText: root.formatTime(root.positionSeconds, root.longTrack)
    readonly property string totalText: root.formatTime(root.lengthSeconds, root.longTrack)
    property real progressTick: 0

    width: parent ? parent.width : 0
    height: 54
    color: root.selected ? Services.Theme.accent : root.hovered ? Services.Theme.hoverBg : Services.Theme.transparent
    opacity: root.available ? 1 : 0.55

    onSelectedChanged: root.reveal()
    Component.onCompleted: if (root.selected) root.reveal()

    function reveal(): void {
        if (!root.selected || !root.popup)
            return;
        Qt.callLater(function() {
            root.popup.revealControlItem(root);
        });
    }
    function formatTime(seconds: real, withHours: bool): string {
        const totalSeconds = Math.max(0, Math.floor(Number(seconds) || 0));
        const h = Math.floor(totalSeconds / 3600);
        const m = Math.floor((totalSeconds % 3600) / 60);
        const s = totalSeconds % 60;
        const mm = withHours && m < 10 ? "0" + m : String(m);
        const ss = s < 10 ? "0" + s : String(s);
        return withHours ? h + ":" + mm + ":" + ss : m + ":" + ss;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && root.showProgress && (root.player?.isPlaying ?? false)
        onTriggered: root.progressTick += 1
    }
    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.row && root.available)
                root.popup.selectControlKey(root.row.key);
        }
    }
    MediaArtwork {
        id: art
        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        selected: root.selected
        source: root.player?.trackArtUrl ?? ""
    }
    Column {
        id: textCol
        anchors {
            left: art.right
            right: transport.left
            leftMargin: 8
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        spacing: 2
        Text {
            width: parent.width
            maximumLineCount: 1
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.titleText
            color: root.textColor
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px12
            font.weight: Font.Medium
        }
        Text {
            width: parent.width
            maximumLineCount: 1
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.subtitleText
            color: root.mutedColor
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
        MediaProgress {
            visible: root.showProgress
            selected: root.selected
            fraction: root.progressFraction
            elapsedText: root.elapsedText
            totalText: root.totalText
        }
    }
    Row {
        id: transport
        anchors {
            right: parent.right
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        spacing: 2
        MediaButton {
            popup: root.popup
            rowSelected: root.selected
            col: 0
            glyph: "󰒮"
            canUse: root.available && (root.player?.canGoPrevious ?? true)
        }
        MediaButton {
            popup: root.popup
            rowSelected: root.selected
            col: 1
            primary: true
            glyph: (root.player?.isPlaying ?? false) ? "󰏤" : "󰐊"
            accented: root.player?.isPlaying ?? false
            canUse: root.available && (root.player?.canTogglePlaying ?? true)
        }
        MediaButton {
            popup: root.popup
            rowSelected: root.selected
            col: 2
            glyph: "󰒭"
            canUse: root.available && (root.player?.canGoNext ?? true)
        }
        MediaButton {
            visible: root.popup.playerCount > 1
            popup: root.popup
            rowSelected: root.selected
            col: 3
            chip: true
            canUse: root.available
            glyph: (Services.Media.activePlayerIndex + 1) + "/" + root.popup.playerCount
        }
    }
}
