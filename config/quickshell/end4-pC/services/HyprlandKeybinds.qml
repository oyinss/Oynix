pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "keybinds/keybinds.js" as Keybinds

/**
 * Every described Hyprland shortcut, read from the running compositor so that
 * the default and custom files are both covered.
 */
Singleton {
    id: root
    property var keybinds: [] // { category, text, keys, combo }
    readonly property var categories: Keybinds.categories(root.keybinds)

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded") getKeybinds.running = true
        }
    }

    Process {
        id: getKeybinds
        running: true
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.keybinds = Keybinds.list(JSON.parse(text))
                } catch (e) {
                    console.error("[HyprlandKeybinds] Error parsing keybinds:", e)
                }
            }
        }
    }
}
