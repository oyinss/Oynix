pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

Column {
    id: root
    required property string modelData
    readonly property var binds: HyprlandKeybinds.keybinds.filter(bind => bind.category === root.modelData)
    spacing: 8

    StyledText {
        text: root.modelData
        color: Appearance.colors.colPrimary
        font.pixelSize: Appearance.font.pixelSize.larger
        font.weight: Font.DemiBold
    }

    GridLayout {
        columns: 2
        columnSpacing: 14
        rowSpacing: 5

        Repeater {
            model: root.binds
            delegate: Row {
                id: keys
                required property var modelData
                required property int index
                Layout.row: index
                Layout.column: 0
                spacing: 4
                Repeater {
                    model: keys.modelData.keys
                    delegate: KeyboardKey {
                        required property string modelData
                        key: modelData
                        borderColor: Appearance.colors.colOutlineVariant
                    }
                }
            }
        }
        Repeater {
            model: root.binds
            delegate: StyledText {
                required property var modelData
                required property int index
                Layout.row: index
                Layout.column: 1
                text: modelData.text
                color: Appearance.colors.colOnLayer1
                font.pixelSize: Appearance.font.pixelSize.small
            }
        }
    }
}
