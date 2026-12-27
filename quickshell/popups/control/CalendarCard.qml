import QtQuick
import "../../services" as Services

Item {
    id: root
    required property var clock

    readonly property int headerHeight: 34
    readonly property int summaryHeight: 18
    readonly property int weekdayHeight: 18
    readonly property int cellHeight: 32
    readonly property int gridRows: 6
    readonly property int gridHeight: root.gridRows * root.cellHeight
    readonly property int gap: 6
    readonly property int fixedHeight: root.headerHeight + root.summaryHeight + root.weekdayHeight + root.gridHeight + 3 * root.gap
    readonly property int viewYear: root.viewDate.getFullYear()
    readonly property int viewMonth: root.viewDate.getMonth()
    readonly property int todayDay: root.clock.date.getDate()
    readonly property int todayMonth: root.clock.date.getMonth()
    readonly property int todayYear: root.clock.date.getFullYear()
    readonly property int weekStart: Qt.locale().firstDayOfWeek % 7
    readonly property string selectedDateText: {
        const d = new Date(root.viewYear, root.viewMonth, root.selectedDay);
        return Qt.formatDateTime(d, "dddd, dd MMMM yyyy");
    }
    readonly property var weekdayHeaders: {
        const names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        return names.slice(root.weekStart).concat(names.slice(0, root.weekStart));
    }
    readonly property var dayCells: {
        const first = new Date(root.viewYear, root.viewMonth, 1).getDay();
        const offset = (first - root.weekStart + 7) % 7;
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(root.viewYear, root.viewMonth, 1 - offset + i);
            cells.push({
                key: d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate(),
                day: d.getDate(),
                month: d.getMonth(),
                year: d.getFullYear(),
                inMonth: d.getFullYear() === root.viewYear && d.getMonth() === root.viewMonth
            });
        }
        return cells;
    }

    width: parent ? parent.width : 0
    height: root.fixedHeight
    implicitHeight: root.fixedHeight

    property date viewDate: new Date()
    property int selectedDay: 1

    Component.onCompleted: root.resetToToday()

    function setViewMonth(year: int, month: int): void {
        const next = new Date(year, month, 1);
        if (root.viewDate.getTime() !== next.getTime())
            root.viewDate = next;
    }
    function resetToToday(): void {
        root.setViewMonth(root.todayYear, root.todayMonth);
        root.selectedDay = root.todayDay;
    }
    function stepMonth(offset: int): void {
        root.setViewMonth(root.viewYear, root.viewMonth + offset);
        root.clampSelection();
    }
    function clampSelection(): void {
        root.selectedDay = Math.max(1, Math.min(root.selectedDay, root.daysInMonth(root.viewYear, root.viewMonth)));
    }
    function moveSelection(delta: int): void {
        const d = new Date(root.viewYear, root.viewMonth, root.selectedDay + delta);
        root.setViewMonth(d.getFullYear(), d.getMonth());
        root.selectedDay = d.getDate();
    }
    function selectDate(year: int, month: int, day: int): void {
        root.setViewMonth(year, month);
        root.selectedDay = day;
        root.clampSelection();
    }
    function daysInMonth(year: int, month: int): int {
        return new Date(year, month + 1, 0).getDate();
    }
    function isToday(cell: var): bool {
        return cell.year === root.todayYear && cell.month === root.todayMonth && cell.day === root.todayDay;
    }
    function isSelected(cell: var): bool {
        return cell.inMonth && cell.day === root.selectedDay;
    }
    function openSelected(): void {
        root.openCalendarDate(root.viewYear, root.viewMonth, root.selectedDay);
    }
    function openCalendarDate(year: int, month: int, day: int): void {
        if (day <= 0)
            return;
        const m = month + 1;
        Qt.openUrlExternally(`https://calendar.google.com/calendar/u/0/r/day/${year}/${m}/${day}`);
    }

    Column {
        id: column
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        spacing: root.gap

        Item {
            width: parent.width
            height: root.headerHeight
            Row {
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8
                Text {
                    id: monthTitle
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(root.viewDate, "MMMM")
                    color: Services.Theme.fg
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px14
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
                Text {
                    anchors {
                        baseline: monthTitle.baseline
                    }
                    text: String(root.viewYear)
                    color: Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px11
                    textFormat: Text.PlainText
                }
            }
            Row {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: 4
                Repeater {
                    model: [
                        {glyph: "󰅁", offset: -1},
                        {glyph: "󰅂", offset: 1}
                    ]
                    delegate: Item {
                        id: navButton
                        required property var modelData
                        width: 26
                        height: 26
                        Rectangle {
                            anchors.fill: parent
                            color: navArea.containsMouse ? Services.Theme.hoverBg : Services.Theme.transparent
                        }
                        Text {
                            anchors.centerIn: parent
                            text: navButton.modelData.glyph
                            color: navArea.containsMouse ? Services.Theme.fg : Services.Theme.dim
                            font.family: Services.Theme.font
                            font.pixelSize: Services.Theme.px12
                        }
                        MouseArea {
                            id: navArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stepMonth(navButton.modelData.offset)
                        }
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: root.summaryHeight
            Text {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                text: root.selectedDateText
                color: Services.Theme.dim
                font.family: Services.Theme.font
                font.pixelSize: Services.Theme.px11
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }

        Row {
            width: parent.width
            height: root.weekdayHeight
            Repeater {
                model: root.weekdayHeaders
                Text {
                    required property string modelData
                    width: parent.width / 7
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    color: Services.Theme.dim
                    font.family: Services.Theme.font
                    font.pixelSize: Services.Theme.px10
                    textFormat: Text.PlainText
                }
            }
        }

        Grid {
            width: parent.width
            height: root.gridHeight
            columns: 7
            Repeater {
                model: root.dayCells
                Item {
                    id: cell
                    required property var modelData
                    readonly property bool today: root.isToday(cell.modelData)
                    readonly property bool selected: root.isSelected(cell.modelData)
                    readonly property bool hovered: dayArea.containsMouse
                    width: parent.width / 7
                    height: root.cellHeight
                    opacity: cell.modelData.inMonth ? 1 : (Services.Theme.isLight ? 0.6 : 0.38)
                    Rectangle {
                        anchors {
                            fill: parent
                            leftMargin: 3
                            rightMargin: 3
                            topMargin: 2
                            bottomMargin: 2
                        }
                        color: cell.selected ? Services.Theme.accent : cell.hovered ? Services.Theme.hoverBg : Services.Theme.transparent
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: cell.today ? -1 : 0
                        text: cell.modelData.day
                        color: cell.selected ? Services.Theme.accentFg : cell.today ? Services.Theme.accent : cell.hovered ? Services.Theme.fg : cell.modelData.inMonth ? Services.Theme.fg : Services.Theme.dim
                        font.family: Services.Theme.font
                        font.pixelSize: Services.Theme.px12
                        font.weight: cell.selected || cell.today ? Font.Medium : Font.Normal
                        textFormat: Text.PlainText
                    }
                    Rectangle {
                        visible: cell.today
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                            bottomMargin: 4
                        }
                        width: 4
                        height: 2
                        color: cell.selected ? Services.Theme.accentFg : Services.Theme.accent
                    }
                    MouseArea {
                        id: dayArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectDate(cell.modelData.year, cell.modelData.month, cell.modelData.day)
                    }
                }
            }
        }
    }
}
