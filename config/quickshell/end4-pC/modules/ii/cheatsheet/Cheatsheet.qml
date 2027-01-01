pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

/** Full-screen list of every described shortcut, grouped by category. */
Scope {
    id: root

    function toggle() {
        loader.active = !loader.active
    }

    Loader {
        id: loader
        active: false

        sourceComponent: PanelWindow {
            id: window
            readonly property real maxWidth: (screen?.width ?? 1920) * 0.92
            readonly property real maxHeight: (screen?.height ?? 1080) * 0.8

            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:cheatsheet"
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region { item: background }

            function hide() {
                loader.active = false
            }

            Component.onCompleted: GlobalFocusGrab.addDismissable(window)
            Component.onDestruction: GlobalFocusGrab.removeDismissable(window)
            Connections {
                target: GlobalFocusGrab
                function onDismissed() { window.hide() }
            }

            StyledRectangularShadow { target: background }

            Rectangle {
                id: background
                readonly property real padding: 24
                anchors.centerIn: parent
                implicitWidth: content.implicitWidth + padding * 2
                implicitHeight: content.implicitHeight + padding * 2
                color: Appearance.colors.colLayer0Base
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.windowRounding
                focus: true
                Keys.onEscapePressed: window.hide()

                ColumnLayout {
                    id: content
                    anchors.centerIn: parent
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        MaterialSymbol {
                            text: "keyboard"
                            iconSize: Appearance.font.pixelSize.title
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Keyboard shortcuts")
                            font.pixelSize: Appearance.font.pixelSize.title
                        }
                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: Appearance.rounding.full
                            releaseAction: () => window.hide()
                            contentItem: MaterialSymbol {
                                text: "close"
                                horizontalAlignment: Text.AlignHCenter
                                iconSize: Appearance.font.pixelSize.larger
                            }
                        }
                    }

                    StyledFlickable { // Scrolls sideways when the columns don't fit
                        id: flickable
                        implicitWidth: Math.min(flow.implicitWidth, window.maxWidth - background.padding * 2)
                        implicitHeight: window.maxHeight - 110
                        contentWidth: flow.implicitWidth
                        contentHeight: height
                        flickableDirection: Flickable.HorizontalFlick
                        clip: true

                        Flow {
                            id: flow
                            height: flickable.height
                            flow: Flow.TopToBottom
                            spacing: 22
                            Repeater {
                                model: HyprlandKeybinds.categories
                                delegate: CheatsheetCategory {}
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "cheatsheet"
        function toggle(): void { root.toggle() }
        function open(): void { loader.active = true }
        function close(): void { loader.active = false }
    }

    CompositorGlobalShortcut {
        name: "cheatsheetToggle"
        description: "Toggles the shortcut cheatsheet"
        onPressed: root.toggle()
    }
}
