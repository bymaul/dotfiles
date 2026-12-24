pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root
    readonly property alias date: systemClock.date

    function refresh(): void {
        systemClock.enabled = false;
        systemClock.enabled = true;
    }

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }
}
