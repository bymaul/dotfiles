pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../services" as Services

Item {
    id: root
    required property var context
    property var ownScreen: null
    property bool locked: true

    readonly property bool claimsFocus: root.locked
    readonly property real uiScale: {
        const fitWidth = root.width > 0 ? root.width / 1920 : 1;
        const fitHeight = root.height > 0 ? root.height / 1080 : 1;
        return Math.max(1, Math.min(2, Math.min(fitWidth, fitHeight)));
    }
    readonly property var lockPlayer: Services.Media.activePlayer
    readonly property string bgHex: String(Services.Theme.bg ?? "")
    readonly property string surfaceHex: String(Services.Theme.surface ?? "")
    readonly property bool lightTheme: Services.Theme.isLight

    function alphaColor(hex: string, alpha: real): color {
        const match = /^#([0-9a-fA-F]{6})$/.exec(String(hex ?? ""));
        if (!match)
            return Qt.rgba(0, 0, 0, alpha);
        const n = parseInt(match[1], 16);
        return Qt.rgba(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, alpha);
    }
    function tint(alpha: real): color {
        return root.alphaColor(root.bgHex, alpha);
    }
    function focusFieldIfPossible(): void {
        if (root.locked && root.claimsFocus && root.context.inputReady && field.enabled)
            field.forceActiveFocus();
    }
    function revealInput(): void {
        if (!root.locked || !root.claimsFocus)
            return;
        root.context.revealInput();
        Qt.callLater(() => root.focusFieldIfPossible());
    }

    onLockedChanged: {
        root.context.surfaceShown(root.locked);
        if (root.locked && root.claimsFocus)
            initialFocus.restart();
    }
    onClaimsFocusChanged: {
        if (root.claimsFocus && root.locked)
            initialFocus.restart();
    }
    onVisibleChanged: {
        if (root.visible && root.locked && root.claimsFocus)
            initialFocus.restart();
    }
    Component.onCompleted: {
        if (root.locked) {
            root.context.surfaceShown(true);
            if (root.claimsFocus)
                initialFocus.restart();
        }
    }
    Component.onDestruction: {
        if (root.locked)
            root.context.surfaceShown(false);
    }

    focus: root.locked && root.claimsFocus && !root.context.inputReady
    Keys.onPressed: event => {
        if (root.context.inputReady)
            return;
        root.revealInput();
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: Services.Theme.bg
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: root.locked ? Services.Settings.wallpaperSource : ""
        visible: source !== ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
        sourceSize.width: root.ownScreen?.width ?? 0
        sourceSize.height: root.ownScreen?.height ?? 0
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuad
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Services.Theme.bg
        opacity: root.lightTheme ? 0.08 : 0.12
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: root.tint(root.lightTheme ? 0.56 : 0.44)
            }
            GradientStop {
                position: 0.18
                color: root.tint(root.lightTheme ? 0.42 : 0.12)
            }
            GradientStop {
                position: 0.36
                color: root.tint(root.lightTheme ? 0.68 : 0.26)
            }
            GradientStop {
                position: 0.55
                color: root.tint(root.lightTheme ? 0.68 : 0.30)
            }
            GradientStop {
                position: 0.72
                color: root.tint(root.lightTheme ? 0.52 : 0.22)
            }
            GradientStop {
                position: 1.0
                color: root.tint(root.lightTheme ? 0.92 : 0.86)
            }
        }
    }

    MouseArea {
        id: revealArea
        anchors.fill: parent
        enabled: root.locked && root.claimsFocus && !root.context.inputReady
        onClicked: root.revealInput()
    }

    Column {
        id: centerColumn
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -8 * root.uiScale
        width: Math.min(420 * root.uiScale, Math.max(220, root.width - 48 * root.uiScale))
        spacing: 0

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDateTime(Services.Clock.date, "HH:mm")
            color: Services.Theme.white
            font.family: Services.Theme.font
            font.pixelSize: Math.round(84 * root.uiScale)
            font.weight: Font.DemiBold
        }
        Item {
            width: 1
            height: 4 * root.uiScale
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDateTime(Services.Clock.date, "dddd, d MMMM")
            color: Services.Theme.fg
            opacity: 0.82
            font.family: Services.Theme.font
            font.pixelSize: Math.round(13 * root.uiScale)
            font.letterSpacing: 0.2 * root.uiScale
        }
        Item {
            width: parent.width
            height: 26 * root.uiScale
        }
        Item {
            id: authArea
            width: parent.width
            height: 168 * root.uiScale

            Row {
                id: idleHint
                anchors.top: parent.top
                anchors.topMargin: 36 * root.uiScale
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10 * root.uiScale
                visible: !root.context.inputReady
                opacity: visible ? 1 : 0

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰌾"
                    color: Services.Theme.accent
                    opacity: 0.9
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(14 * root.uiScale)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Press any key or click to unlock"
                    color: Services.Theme.fg
                    opacity: 0.8
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
            }

            Rectangle {
                id: authPanel
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: authContent.implicitHeight + 32 * root.uiScale
                visible: root.context.inputReady
                enabled: root.context.inputReady
                opacity: root.context.inputReady ? 1 : 0
                color: root.alphaColor(root.surfaceHex, 0.94)
                border.width: 1
                border.color: root.context.faillockLocked || root.context.showFailure ? Services.Theme.danger : root.context.statusKind === "warn" ? Services.Theme.warn : Services.Theme.border
                Behavior on opacity {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }
                transform: Translate {
                    y: root.context.inputReady ? 0 : 8 * root.uiScale
                    Behavior on y {
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Column {
                    id: authContent
                    anchors {
                        top: parent.top
                        topMargin: 16 * root.uiScale
                        horizontalCenter: parent.horizontalCenter
                    }
                    width: parent.width - 32 * root.uiScale
                    spacing: 10 * root.uiScale

                    Item {
                        id: authHeader
                        width: parent.width
                        height: 20 * root.uiScale

                        Text {
                            id: headerGlyph
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰌾"
                            color: Services.Theme.accent
                            font.family: Services.Theme.font
                            font.pixelSize: Math.round(14 * root.uiScale)
                        }
                        Text {
                            anchors {
                                left: headerGlyph.right
                                leftMargin: 8 * root.uiScale
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            text: root.context.unlockInProgress ? "Unlocking..." : root.context.loginUser !== "" ? "Unlock as " + root.context.loginUser : "Enter password"
                            color: Services.Theme.fg
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font.family: Services.Theme.font
                            font.pixelSize: Math.round(12 * root.uiScale)
                        }
                    }

                    Rectangle {
                        id: inputRow
                        width: parent.width
                        height: 42 * root.uiScale
                        color: Services.Theme.bg
                        border.width: 1
                        border.color: root.context.faillockLocked || root.context.showFailure ? Services.Theme.danger : root.context.statusKind === "warn" ? Services.Theme.warn : field.activeFocus ? Services.Theme.accent : Services.Theme.border

                        Text {
                            anchors {
                                left: parent.left
                                leftMargin: 12 * root.uiScale
                                verticalCenter: parent.verticalCenter
                            }
                            visible: field.text.length === 0
                            text: "Password"
                            color: Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Math.round(13 * root.uiScale)
                        }

                        TextInput {
                            id: field
                            anchors {
                                fill: parent
                                leftMargin: 12 * root.uiScale
                                rightMargin: 96 * root.uiScale
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Services.Theme.fg
                            echoMode: TextInput.Password
                            selectByMouse: false
                            clip: true
                            font.family: Services.Theme.font
                            font.pixelSize: Math.round(13 * root.uiScale)
                            enabled: root.context.inputReady && !root.context.unlockInProgress
                            onTextChanged: root.context.currentText = text
                            onActiveFocusChanged: {
                                if (!activeFocus && root.locked && root.claimsFocus && root.context.inputReady && field.enabled)
                                    refocusDelay.restart();
                            }
                            Keys.onReturnPressed: root.context.tryUnlock()
                            Keys.onEnterPressed: root.context.tryUnlock()
                            Keys.onEscapePressed: root.context.currentText = ""
                            Component.onCompleted: {
                                if (root.locked && root.claimsFocus)
                                    initialFocus.restart();
                            }
                            Connections {
                                target: root.context
                                function onCurrentTextChanged() {
                                    if (field.text !== root.context.currentText)
                                        field.text = root.context.currentText;
                                }
                                function onInputReadyChanged() {
                                    if (!root.locked || !root.claimsFocus)
                                        return;
                                    if (root.context.inputReady)
                                        Qt.callLater(() => root.focusFieldIfPossible());
                                    else
                                        initialFocus.restart();
                                }
                                function onShowFailureChanged() {
                                    if (root.context.showFailure && root.locked && root.claimsFocus && root.context.inputReady && field.enabled)
                                        field.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            id: submitButton
                            readonly property bool canSubmit: root.context.inputReady && root.context.currentText !== "" && !root.context.unlockInProgress
                            anchors {
                                right: parent.right
                                rightMargin: 4 * root.uiScale
                                verticalCenter: parent.verticalCenter
                            }
                            width: 80 * root.uiScale
                            height: 32 * root.uiScale
                            color: submitButton.canSubmit ? Services.Theme.accent : Services.Theme.hoverBg
                            border.width: 1
                            border.color: submitButton.canSubmit ? Services.Theme.accent : Services.Theme.border
                            opacity: submitButton.canSubmit && submitArea.containsMouse ? 0.88 : 1

                            Text {
                                anchors.centerIn: parent
                                text: "Unlock"
                                color: submitButton.canSubmit ? Services.Theme.accentFg : Services.Theme.dim
                                font.family: Services.Theme.font
                                font.pixelSize: Math.round(12 * root.uiScale)
                            }
                            MouseArea {
                                id: submitArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: submitButton.canSubmit
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.context.tryUnlock()
                            }
                        }
                    }

                    Text {
                        id: statusText
                        width: parent.width
                        visible: root.context.statusText !== ""
                        text: root.context.statusText
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: root.context.statusKind === "danger" ? Services.Theme.danger : root.context.statusKind === "warn" ? Services.Theme.warn : Services.Theme.fg
                        font.family: Services.Theme.font
                        font.pixelSize: Math.round(12 * root.uiScale)
                    }
                }

                Item {
                    id: progressTrack
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        leftMargin: 1
                        rightMargin: 1
                        bottomMargin: 1
                    }
                    height: 2
                    visible: root.context.unlockInProgress
                    clip: true

                    Rectangle {
                        id: progressPulse
                        width: progressTrack.width * 0.32
                        height: parent.height
                        color: Services.Theme.accent
                        x: -width
                        SequentialAnimation on x {
                            running: root.context.unlockInProgress
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: -progressPulse.width
                                to: progressTrack.width
                                duration: 950
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: bottomRail
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 28 * root.uiScale
            rightMargin: 28 * root.uiScale
            bottomMargin: 20 * root.uiScale
        }
        height: 40 * root.uiScale

        Item {
            id: mediaPanel
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            visible: root.lockPlayer != null
            width: Math.min(360 * root.uiScale, Math.max(220 * root.uiScale, root.width * 0.30))
            height: parent.height

            Row {
                id: mediaControls
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                spacing: 2 * root.uiScale

                Repeater {
                    model: [
                        {
                            glyph: "󰒮",
                            action: "prev",
                            interactive: root.lockPlayer != null && root.lockPlayer.canGoPrevious !== false
                        },
                        {
                            glyph: (root.lockPlayer?.isPlaying ?? false) ? "󰏤" : "󰐊",
                            action: "toggle",
                            interactive: root.lockPlayer != null && root.lockPlayer.canTogglePlaying !== false
                        },
                        {
                            glyph: "󰒭",
                            action: "next",
                            interactive: root.lockPlayer != null && root.lockPlayer.canGoNext !== false
                        }
                    ]
                    delegate: Item {
                        id: mediaButton
                        required property var modelData

                        width: 28 * root.uiScale
                        height: 28 * root.uiScale
                        opacity: modelData.interactive ? 1 : 0.32

                        Text {
                            anchors.centerIn: parent
                            text: mediaButton.modelData.glyph
                            color: mediaButtonArea.containsMouse && mediaButton.modelData.interactive ? Services.Theme.accent : Services.Theme.fg
                            font.family: Services.Theme.font
                            font.pixelSize: Math.round(14 * root.uiScale)
                        }
                        MouseArea {
                            id: mediaButtonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: mediaButton.modelData.interactive
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (mediaButton.modelData.action === "prev")
                                    Services.Media.mediaPrev(root.lockPlayer);
                                else if (mediaButton.modelData.action === "toggle")
                                    Services.Media.mediaToggle(root.lockPlayer);
                                else if (mediaButton.modelData.action === "next")
                                    Services.Media.mediaNext(root.lockPlayer);
                            }
                        }
                    }
                }
            }

            Column {
                anchors {
                    left: mediaControls.right
                    leftMargin: 14 * root.uiScale
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: 1 * root.uiScale

                Text {
                    width: parent.width
                    text: Services.Media.cleanLabel(root.lockPlayer?.trackTitle) || Services.Media.cleanLabel(root.lockPlayer?.identity) || "Unknown"
                    color: Services.Theme.fg
                    opacity: 0.92
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: Services.Media.cleanLabel(root.lockPlayer?.trackArtist)
                    color: Services.Theme.dim
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(11 * root.uiScale)
                }
            }
        }

        Row {
            id: systemRow
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            spacing: 18 * root.uiScale

            Row {
                id: notifBadge
                anchors.verticalCenter: parent.verticalCenter
                visible: Services.Notifs.count > 0
                spacing: 6 * root.uiScale
                readonly property int normalCount: Math.max(0, Services.Notifs.count - Services.Notifs.criticalCount)
                readonly property int critCount: Services.Notifs.criticalCount

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ""
                    color: notifBadge.critCount > 0 ? Services.Theme.danger : Services.Theme.fg
                    opacity: notifBadge.critCount > 0 ? 1 : 0.72
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: notifBadge.normalCount > 0
                    text: notifBadge.normalCount + (notifBadge.normalCount === 1 ? " notification" : " notifications")
                    color: Services.Theme.fg
                    opacity: 0.86
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: notifBadge.normalCount > 0 && notifBadge.critCount > 0
                    text: "·"
                    color: Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: notifBadge.critCount > 0
                    text: notifBadge.critCount + " critical"
                    color: Services.Theme.danger
                    font.family: Services.Theme.font
                    font.pixelSize: Math.round(12 * root.uiScale)
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: Services.Power.hasBattery
                text: {
                    const p = Services.Power.pct;
                    let icon = "󰂎";
                    if (Services.Power.charging)
                        icon = "󰂄";
                    else if (p >= 90)
                        icon = "󰁹";
                    else if (p >= 70)
                        icon = "󰂂";
                    else if (p >= 50)
                        icon = "󰁾";
                    else if (p >= 30)
                        icon = "󰁼";
                    else if (p >= 10)
                        icon = "󰁺";
                    return icon + "  " + p + "%";
                }
                color: Services.Power.levelColor(Services.Power.pct)
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 220 * root.uiScale)
                text: {
                    if (Services.Nmcli.wiredConnected)
                        return "󰈀  " + (Services.Nmcli.wiredDevice?.name ?? "Wired");
                    if (!Services.Nmcli.wifiEnabled)
                        return "󰤭  Wi-Fi off";
                    if (Services.Nmcli.connected == null)
                        return "󰤯  Not connected";
                    const level = Number(Services.Nmcli.connected?.signal ?? 0) || 0;
                    return Services.Nmcli.signalGlyph(level / 100) + "  " + (Services.Nmcli.connected.ssid ?? "Wi-Fi");
                }
                color: (Services.Nmcli.wiredConnected || (Services.Nmcli.wifiEnabled && Services.Nmcli.connected != null)) ? Services.Theme.fg : Services.Theme.dim
                elide: Text.ElideRight
                maximumLineCount: 1
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
        }
    }

    Timer {
        id: initialFocus
        interval: 150
        repeat: false
        onTriggered: {
            if (!root.locked || !root.claimsFocus)
                return;
            if (root.context.inputReady) {
                if (field.enabled)
                    field.forceActiveFocus();
            } else {
                root.forceActiveFocus();
            }
        }
    }
    Timer {
        id: refocusDelay
        interval: 100
        repeat: false
        onTriggered: {
            if (!root.locked || !root.claimsFocus)
                return;
            if (root.context.inputReady && field.enabled && !field.activeFocus)
                field.forceActiveFocus();
        }
    }
    Timer {
        id: focusGuard
        interval: 500
        repeat: true
        running: root.locked && root.claimsFocus
        onTriggered: {
            if (!root.locked || !root.claimsFocus)
                return;
            if (root.context.inputReady) {
                if (field.enabled && !field.activeFocus)
                    field.forceActiveFocus();
            } else if (!root.activeFocus) {
                root.forceActiveFocus();
            }
        }
    }
}
