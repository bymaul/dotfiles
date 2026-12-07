import QtQuick
import Quickshell
import "../components"
import "../services" as Services
import "control"

BasePopup {
    id: root
    implicitWidth: Services.Theme.popupWidth
    implicitHeight: Services.Theme.popupPadding * 2 + card.contentHeight
    property bool focusInput: false
    property int cursor: 0
    property string selectedSection: "outVolume"
    property string selectedSinkId: ""
    property string selectedSourceId: ""
    property var selectedStreamId: null

    readonly property var sinks: Services.Media.sinks
    readonly property var sources: Services.Media.sources
    readonly property var streams: Services.Media.playbackStreams ?? []
    readonly property int sinkCount: root.sinks.length
    readonly property int sourceCount: root.sources.length
    readonly property int streamCount: root.streams.length
    readonly property int streamStart: 1 + root.sinkCount
    readonly property int inVolumeStop: root.streamStart + root.streamCount
    readonly property int stopCount: 2 + root.sinkCount + root.streamCount + root.sourceCount
    readonly property bool onOutVolume: root.cursor === 0
    readonly property bool onInVolume: root.cursor === root.inVolumeStop
    readonly property int outDeviceCursor: root.cursor >= 1 && root.cursor <= root.sinkCount ? root.cursor - 1 : -1
    readonly property int streamCursor: root.cursor >= root.streamStart && root.cursor < root.inVolumeStop ? root.cursor - root.streamStart : -1
    readonly property int inDeviceCursor: root.cursor > root.inVolumeStop ? root.cursor - root.inVolumeStop - 1 : -1
    readonly property bool outMuted: Services.Media.sink?.audio?.muted ?? false
    readonly property bool inMuted: Services.Media.source?.audio?.muted ?? false

    function listHeight(count: int): int {
        if (count <= 0)
            return Services.Theme.rowHeight;
        const n = Math.min(count, 4);
        return n * Services.Theme.listRowHeight + (n - 1) * Services.Theme.listSpacing;
    }
    function deviceIsDefault(node): bool {
        if (!node)
            return false;
        const current = node.isSink ? Services.Media.sink : Services.Media.source;
        return !!current && current.id === node.id;
    }
    function moveCursor(dir: int): void {
        if (root.stopCount <= 0)
            return;
        root.cursor = Services.Theme.clamp(root.cursor + dir, 0, root.stopCount - 1);
        root.rememberSelection();
        root.revealCursor();
    }
    function rememberSelection(): void {
        if (root.outDeviceCursor >= 0) {
            root.selectedSinkId = root.sinks[root.outDeviceCursor]?.id ?? "";
            root.selectedSection = "sink";
        } else if (root.streamCursor >= 0) {
            root.selectedStreamId = root.streams[root.streamCursor]?.id ?? null;
            root.selectedSection = "stream";
        } else if (root.inDeviceCursor >= 0) {
            root.selectedSourceId = root.sources[root.inDeviceCursor]?.id ?? "";
            root.selectedSection = "source";
        } else if (root.onInVolume) {
            root.selectedSection = "inVolume";
        } else {
            root.selectedSection = "outVolume";
        }
    }
    function restoreSelection(): void {
        if (root.selectedSection === "sink") {
            const i = root.sinks.findIndex(n => n && n.id === root.selectedSinkId);
            root.cursor = i >= 0 ? i + 1 : 0;
        } else if (root.selectedSection === "stream") {
            const i = root.streams.findIndex(n => n && n.id === root.selectedStreamId);
            root.cursor = i >= 0 ? root.streamStart + i : root.inVolumeStop;
        } else if (root.selectedSection === "source") {
            const i = root.sources.findIndex(n => n && n.id === root.selectedSourceId);
            root.cursor = i >= 0 ? root.inVolumeStop + 1 + i : root.inVolumeStop;
        } else if (root.selectedSection === "inVolume") {
            root.cursor = root.inVolumeStop;
        } else {
            root.cursor = 0;
        }
        root.cursor = Services.Theme.clamp(root.cursor, 0, Math.max(0, root.stopCount - 1));
        root.revealCursor();
    }
    function revealCursor(): void {
        if (root.outDeviceCursor >= 0)
            outList.positionViewAtIndex(root.outDeviceCursor, ListView.Contain);
        if (root.streamCursor >= 0)
            appList.positionViewAtIndex(root.streamCursor, ListView.Contain);
        if (root.inDeviceCursor >= 0)
            inList.positionViewAtIndex(root.inDeviceCursor, ListView.Contain);
    }
    function adjust(dir: int): void {
        if (root.onOutVolume)
            Services.Media.adjustVolume(dir * Services.Theme.volumeStep, true);
        else if (root.onInVolume)
            Services.Media.adjustMicVolume(dir * Services.Theme.volumeStep, true);
        else if (root.streamCursor >= 0) {
            const node = root.streams[root.streamCursor];
            if (node)
                Services.Media.adjustStreamVolume(node, dir * Services.Theme.volumeStep);
        }
    }
    function activate(): void {
        if (root.onOutVolume) {
            root.toggleOutMute();
            return;
        }
        if (root.onInVolume) {
            root.toggleInMute();
            return;
        }
        if (root.outDeviceCursor >= 0) {
            const node = root.sinks[root.outDeviceCursor];
            if (node)
                Services.Media.setSink(node);
            return;
        }
        if (root.streamCursor >= 0) {
            root.toggleMute();
            return;
        }
        if (root.inDeviceCursor >= 0) {
            const node = root.sources[root.inDeviceCursor];
            if (node)
                Services.Media.setSource(node);
        }
    }
    function selectOutDevice(index: int): void {
        root.cursor = index + 1;
        root.rememberSelection();
        root.activate();
    }
    function selectStream(index: int): void {
        root.cursor = root.streamStart + index;
        root.rememberSelection();
    }
    function selectInDevice(index: int): void {
        root.cursor = root.inVolumeStop + 1 + index;
        root.rememberSelection();
        root.activate();
    }
    function toggleOutMute(): void {
        Services.Media.toggleVolumeMute(true);
    }
    function toggleInMute(): void {
        Services.Media.toggleMicMute(true);
    }
    function toggleMute(): void {
        if (root.streamCursor >= 0) {
            const node = root.streams[root.streamCursor];
            if (node)
                Services.Media.toggleStreamMute(node);
            return;
        }
        root.toggleOutMute();
    }
    onVisibleChanged: {
        if (visible && !wasVisible) {
            root.cursor = root.focusInput ? root.inVolumeStop : 0;
            root.rememberSelection();
            Qt.callLater(root.revealCursor);
        }
    }
    onStopCountChanged: root.restoreSelection()
    Shortcut { sequence: "j"; enabled: root.visible; onActivated: root.moveCursor(1) }
    Shortcut { sequence: "k"; enabled: root.visible; onActivated: root.moveCursor(-1) }
    Shortcut { sequence: "Down"; enabled: root.visible; onActivated: root.moveCursor(1) }
    Shortcut { sequence: "Up"; enabled: root.visible; onActivated: root.moveCursor(-1) }
    Shortcut { sequence: "h"; enabled: root.visible; onActivated: root.adjust(-1) }
    Shortcut { sequence: "l"; enabled: root.visible; onActivated: root.adjust(1) }
    Shortcut { sequence: "Left"; enabled: root.visible; onActivated: root.adjust(-1) }
    Shortcut { sequence: "Right"; enabled: root.visible; onActivated: root.adjust(1) }
    Shortcut { sequence: "Return"; enabled: root.visible; onActivated: root.activate() }
    Shortcut { sequence: "Enter"; enabled: root.visible; onActivated: root.activate() }
    Shortcut { sequence: "Space"; enabled: root.visible; onActivated: root.activate() }
    Shortcut { sequence: "m"; enabled: root.visible; onActivated: root.toggleMute() }
    Shortcut { sequence: "Shift+M"; enabled: root.visible; onActivated: root.toggleInMute() }

    PopupCard {
        id: card
        Item {
            width: parent.width
            height: 24
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "  Output"
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px10
            }
            PopupDismissButton {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                popup: root
            }
        }
        SliderRow {
            popup: null
            selected: root.onOutVolume
            glyph: root.outMuted ? "󰝟" : "󰕾"
            sliderMaximum: Services.Theme.volumeMax
            sliderStep: Services.Theme.volumeStep
            sliderValue: Services.Media.sink?.audio?.volume ?? 0
            valueLabel: Math.round((Services.Media.sink?.audio?.volume ?? 0) * 100) + "%"
            onSliderMoved: value => {
                const audio = Services.Media.sink?.audio;
                if (audio)
                    audio.volume = value;
            }
            onGlyphClicked: root.toggleOutMute()
        }
        Item {
            width: parent.width
            height: root.listHeight(root.sinkCount)
            ListView {
                id: outList
                anchors.fill: parent
                clip: true
                spacing: Services.Theme.listSpacing
                model: root.sinks
                delegate: ResultRow {
                    id: outRow
                    required property var modelData
                    required property int index
                    selected: root.outDeviceCursor === index
                    highlighted: root.deviceIsDefault(modelData)
                    rowHeight: Services.Theme.listRowHeight
                    onClicked: root.selectOutDevice(index)
                    DeviceRow {
                        selected: outRow.selected
                        hovered: outRow.isHovered
                        accented: root.deviceIsDefault(modelData)
                        glyph: "󰓃"
                        title: Services.Media.deviceLabel(modelData)
                        subtitle: root.deviceIsDefault(modelData) ? "Default" : "Available"
                        reserveRight: 56
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            text: "✓"
                            visible: root.deviceIsDefault(modelData)
                            color: outRow.selected ? Services.Theme.accentFg : Services.Theme.accent
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                        }
                    }
                }
            }
            EmptyStateText {
                visible: root.sinkCount === 0
                text: "No output devices"
            }
        }
        Text {
            width: parent.width
            text: "  Applications"
            color: Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
        Item {
            width: parent.width
            height: root.listHeight(root.streamCount)
            ListView {
                id: appList
                anchors.fill: parent
                clip: true
                spacing: Services.Theme.listSpacing
                model: root.streams
                delegate: ResultRow {
                    id: appRow
                    required property var modelData
                    required property int index
                    selected: root.streamCursor === index
                    rowHeight: Services.Theme.listRowHeight
                    StreamRow {
                        selected: appRow.selected
                        iconName: Services.Media.streamIcon(modelData)
                        glyph: "󰓃"
                        title: Services.Media.streamLabel(modelData)
                        subtitle: Services.Media.streamSubtitle(modelData)
                        muted: modelData?.audio?.muted ?? false
                        sliderMaximum: Services.Theme.volumeMax
                        sliderStep: Services.Theme.volumeStep
                        sliderValue: modelData?.audio?.volume ?? 0
                        valueLabel: Math.round((modelData?.audio?.volume ?? 0) * 100) + "%"
                        onSliderMoved: value => Services.Media.setStreamVolume(modelData, value)
                        onMuteClicked: Services.Media.toggleStreamMute(modelData)
                        onRowClicked: root.selectStream(index)
                    }
                }
            }
            EmptyStateText {
                visible: root.streamCount === 0
                text: "No apps playing audio"
            }
        }
        Text {
            width: parent.width
            text: "  Input"
            color: Services.Theme.dim
            font.family: Services.Theme.font
            font.pixelSize: Services.Theme.px10
        }
        SliderRow {
            popup: null
            selected: root.onInVolume
            glyph: root.inMuted ? "󰍭" : "󰍬"
            sliderMaximum: Services.Theme.volumeMax
            sliderStep: Services.Theme.volumeStep
            sliderValue: Services.Media.source?.audio?.volume ?? 0
            valueLabel: Math.round((Services.Media.source?.audio?.volume ?? 0) * 100) + "%"
            onSliderMoved: value => {
                const audio = Services.Media.source?.audio;
                if (audio)
                    audio.volume = value;
            }
            onGlyphClicked: root.toggleInMute()
        }
        Item {
            width: parent.width
            height: root.listHeight(root.sourceCount)
            ListView {
                id: inList
                anchors.fill: parent
                clip: true
                spacing: Services.Theme.listSpacing
                model: root.sources
                delegate: ResultRow {
                    id: inRow
                    required property var modelData
                    required property int index
                    selected: root.inDeviceCursor === index
                    highlighted: root.deviceIsDefault(modelData)
                    rowHeight: Services.Theme.listRowHeight
                    onClicked: root.selectInDevice(index)
                    DeviceRow {
                        selected: inRow.selected
                        hovered: inRow.isHovered
                        accented: root.deviceIsDefault(modelData)
                        glyph: "󰍬"
                        title: Services.Media.deviceLabel(modelData)
                        subtitle: root.deviceIsDefault(modelData) ? "Default" : "Available"
                        reserveRight: 56
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            text: "✓"
                            visible: root.deviceIsDefault(modelData)
                            color: inRow.selected ? Services.Theme.accentFg : Services.Theme.accent
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                        }
                    }
                }
            }
            EmptyStateText {
                visible: root.sourceCount === 0
                text: "No input devices"
            }
        }
        HintText {
            text: "m mute · M mic"
        }
    }
}
