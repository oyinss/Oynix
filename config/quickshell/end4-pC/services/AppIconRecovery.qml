pragma Singleton
pragma ComponentBehavior: Bound

import qs
import QtQuick
import Quickshell

/**
 * Brings back app icons that KDE's icon loader wrongly remembers as missing.
 *
 * Once KIconLoader has failed to find an icon (for example while a package is
 * being updated) it retries only one missing icon every 5 seconds, shared by all
 * of them, so an app can keep the "missing" icon until the shell restarts.
 * Its iconChanged signal makes it forget and look again.
 */
Singleton {
    id: root

    // Still missing straight after a refresh, so they really don't exist
    property var absent: []

    // Goes up after a refresh so that icons already on screen look again
    property int revision: 0

    function load() {} // Instantiates the singleton

    // Uses a separate URL for the fallback. Sharing one would make Qt keep
    // drawing the "missing" picture after the icon is found.
    function source(icon) {
        root.revision
        const path = icon ? Quickshell.iconPath(icon, true) : ""
        return path.length > 0 ? path : Quickshell.iconPath("image-missing")
    }

    function missingIcons() {
        const missing = new Set()
        for (const entry of DesktopEntries.applications.values) {
            const icon = entry.icon
            if (icon && !icon.startsWith("/") && Quickshell.iconPath(icon, true).length === 0)
                missing.add(icon)
        }
        return [...missing]
    }

    function check() {
        if (settle.running || !root.missingIcons().some(icon => !root.absent.includes(icon))) return
        Quickshell.execDetached(["dbus-send", "--session", "--type=signal", "/KIconLoader", "org.kde.KIconLoader.iconChanged", "int32:0"])
        settle.restart()
    }

    Timer {
        id: settle
        interval: 1000
        onTriggered: {
            root.absent = root.missingIcons()
            root.revision++
        }
    }

    // Let a package update finish writing its icons first
    Timer {
        id: afterChange
        interval: 5000
        running: true
        onTriggered: {
            root.absent = []
            root.check()
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { afterChange.restart() }
    }

    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            if (GlobalStates.overviewOpen) root.check()
        }
    }
}
