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
        opacity: 0.2
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: root.tint(root.lightTheme ? 0.66 : 0.52)
            }
            GradientStop {
                position: 0.18
                color: root.tint(root.lightTheme ? 0.62 : 0.16)
            }
            GradientStop {
                position: 0.36
                color: root.tint(root.lightTheme ? 0.88 : 0.38)
            }
            GradientStop {
                position: 0.55
                color: root.tint(root.lightTheme ? 0.88 : 0.52)
            }
            GradientStop {
                position: 0.72
                color: root.tint(root.lightTheme ? 0.70 : 0.34)
            }
            GradientStop {
                position: 1.0
                color: root.tint(root.lightTheme ? 0.96 : 0.94)
            }
        }
    }

    MouseArea {
        id: revealArea
        anchors.fill: parent
        enabled: root.locked && root.claimsFocus && !root.context.inputReady
        onClicked: root.revealInput()
    }

    Rectangle {
        id: notifBadge
        anchors {
            top: parent.top
            right: parent.right
            topMargin: 24 * root.uiScale
            rightMargin: 28 * root.uiScale
        }
        visible: Services.Notifs.count > 0
        width: badgeRow.implicitWidth + 24 * root.uiScale
        height: 32 * root.uiScale
        color: root.alphaColor(root.surfaceHex, 0.94)
        border.width: 1
        border.color: Services.Theme.border

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 6 * root.uiScale
            readonly property int normalCount: Math.max(0, Services.Notifs.count - Services.Notifs.criticalCount)
            readonly property int critCount: Services.Notifs.criticalCount

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ""
                color: Services.Theme.fg
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: badgeRow.normalCount > 0
                text: badgeRow.normalCount + (badgeRow.normalCount === 1 ? " Notification" : " Notifications")
                color: Services.Theme.fg
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: badgeRow.normalCount > 0 && badgeRow.critCount > 0
                text: "·"
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: badgeRow.critCount > 0
                text: badgeRow.critCount + " Critical"
                color: Services.Theme.danger
                font.family: Services.Theme.font
                font.pixelSize: Math.round(12 * root.uiScale)
            }
        }
    }

    Column {
        id: centerColumn
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -12 * root.uiScale
        width: Math.min(400 * root.uiScale, Math.max(180, root.width - 48 * root.uiScale))
        spacing: 0

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDateTime(Services.Clock.date, "HH:mm")
            color: Services.Theme.white
            font.family: Services.Theme.font
            font.pixelSize: Math.round(104 * root.uiScale)
            font.weight: Font.DemiBold
        }
        Item {
            width: 1
            height: 2 * root.uiScale
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDateTime(Services.Clock.date, "dddd, d MMMM")
            color: Services.Theme.fg
            opacity: 0.9
            font.family: Services.Theme.font
            font.pixelSize: Math.round(14 * root.uiScale)
            font.letterSpacing: 0.4 * root.uiScale
        }
        Item {
            width: parent.width
            height: 26 * root.uiScale
            Rectangle {
                anchors.centerIn: parent
                width: 32 * root.uiScale
                height: 1
                color: Services.Theme.accent
                opacity: 0.75
            }
        }
        Item {
            id: authSlot
            width: parent.width
            height: 162 * root.uiScale

            Row {
                id: idleHint
                anchors.top: parent.top
                anchors.topMargin: 42 * root.uiScale
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 9 * root.uiScale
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
                    opacity: 0.84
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
                height: 106 * root.uiScale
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

                Item {
                    id: authHeader
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        topMargin: 16 * root.uiScale
                        leftMargin: 16 * root.uiScale
                        rightMargin: 16 * root.uiScale
                    }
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
                    anchors {
                        top: authHeader.bottom
                        topMargin: 12 * root.uiScale
                        left: parent.left
                        right: parent.right
                        leftMargin: 16 * root.uiScale
                        rightMargin: 16 * root.uiScale
                    }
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
                        width: 84 * root.uiScale
                        height: 34 * root.uiScale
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

            Rectangle {
                id: statusBand
                anchors {
                    top: authPanel.bottom
                    topMargin: 10 * root.uiScale
                    left: parent.left
                    right: parent.right
                }
                visible: root.context.statusText !== ""
                height: statusText.implicitHeight + 12 * root.uiScale
                color: root.tint(0.86)
            }
            Text {
                id: statusText
                anchors {
                    top: statusBand.top
                    topMargin: 6 * root.uiScale
                    left: statusBand.left
                    right: statusBand.right
                    leftMargin: 14 * root.uiScale
                    rightMargin: 14 * root.uiScale
                }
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
    }

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            bottom: bottomRail.top
            bottomMargin: 10 * root.uiScale
            leftMargin: 28 * root.uiScale
            rightMargin: 28 * root.uiScale
        }
        height: 1
        color: Services.Theme.border
        opacity: 0.5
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

        Rectangle {
            id: mediaPanel
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            visible: root.lockPlayer != null
            width: Math.min(400 * root.uiScale, Math.max(220 * root.uiScale, root.width * 0.34))
            height: parent.height
            color: root.alphaColor(root.surfaceHex, 0.92)
            border.width: 1
            border.color: Services.Theme.border

            Item {
                anchors.fill: parent
                anchors.leftMargin: 10 * root.uiScale
                anchors.rightMargin: 12 * root.uiScale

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

                            width: 26 * root.uiScale
                            height: 28 * root.uiScale
                            opacity: modelData.interactive ? 1 : 0.35

                            Rectangle {
                                anchors.fill: parent
                                color: mediaButtonArea.containsMouse && mediaButton.modelData.interactive ? Services.Theme.hoverBg : "transparent"
                            }
                            Text {
                                anchors.centerIn: parent
                                text: mediaButton.modelData.glyph
                                color: Services.Theme.fg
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
                Rectangle {
                    id: mediaDivider
                    anchors {
                        left: mediaControls.right
                        leftMargin: 8 * root.uiScale
                        verticalCenter: parent.verticalCenter
                    }
                    width: 1
                    height: 18 * root.uiScale
                    color: Services.Theme.border
                    opacity: 0.8
                }
                Column {
                    anchors {
                        left: mediaDivider.right
                        leftMargin: 10 * root.uiScale
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 1 * root.uiScale

                    Text {
                        width: parent.width
                        text: Services.Media.cleanLabel(root.lockPlayer?.trackTitle) || Services.Media.cleanLabel(root.lockPlayer?.identity) || "Unknown"
                        color: Services.Theme.fg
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
        }

        Row {
            id: systemRow
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            spacing: 18 * root.uiScale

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
