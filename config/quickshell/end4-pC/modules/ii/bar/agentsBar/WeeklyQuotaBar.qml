import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import "../../../../services/agentsbar/planner.js" as Planner

/** The week as one bar: used, today's planned room, where the pace should be, and the reserve. */
ColumnLayout {
    id: root
    required property var plan
    readonly property color accent: AgentsBar.statusColor(plan.status)
    spacing: 6

    component Marker: Rectangle {
        property real at: 0
        x: Math.round(Math.max(0, Math.min(track.width - width, track.width * at / 100 - width / 2)))
        Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    }

    component Key: RowLayout {
        id: key
        property string label
        property string value
        default property alias swatch: holder.data
        spacing: 5
        Item { id: holder; implicitWidth: 8; implicitHeight: 10 }
        StyledText {
            text: `${key.label} <font color="${Appearance.colors.colOnLayer2}">${key.value}</font>`
            textFormat: Text.StyledText
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: 24

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 12
            radius: 6
            color: Appearance.colors.colSurfaceContainerHighest

            // Emergency reserve
            Rectangle {
                visible: root.plan.reserve > 0
                anchors.right: parent.right
                height: parent.height
                width: parent.width * root.plan.reserve / 100
                topRightRadius: 6
                bottomRightRadius: 6
                color: ColorUtils.transparentize(Appearance.colors.colTertiary, 0.6)
            }

            // Room left before today's planned limit
            Rectangle {
                height: parent.height
                radius: 6
                width: parent.width * Math.min(100, Math.max(root.plan.used, root.plan.dayLimit)) / 100
                color: ColorUtils.transparentize(root.accent, 0.75)
                visible: root.plan.availableToday > 0
            }

            Rectangle {
                height: parent.height
                radius: 6
                width: root.plan.used > 0 ? Math.max(6, parent.width * Math.min(100, root.plan.used) / 100) : 0
                color: root.accent
                Behavior on width { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            }
        }

        Marker { // Expected by now
            at: root.plan.expected
            width: 3
            height: parent.height
            radius: 1.5
            color: Appearance.colors.colOnLayer2
            border.width: 0
        }

        Marker { // Today's planned limit
            at: root.plan.dayLimit
            width: 9
            height: 9
            radius: 2
            rotation: 45
            anchors.verticalCenter: parent.verticalCenter
            color: Appearance.colors.colLayer1Base
            border.width: 2
            border.color: Appearance.colors.colOnLayer2
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 0

        Key {
            label: "Used"
            value: Planner.pct(root.plan.used)
            Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: root.accent }
        }
        Item { Layout.fillWidth: true }
        Key {
            label: "Expected now"
            value: Planner.pct(root.plan.expected)
            Rectangle { anchors.centerIn: parent; width: 3; height: 10; radius: 1.5; color: Appearance.colors.colOnLayer2 }
        }
        Item { Layout.fillWidth: true }
        Key {
            label: "Today's limit"
            value: Planner.pct(root.plan.dayLimit)
            Rectangle {
                anchors.centerIn: parent; width: 7; height: 7; radius: 1.5; rotation: 45
                color: "transparent"; border.width: 1.5; border.color: Appearance.colors.colOnLayer2
            }
        }
        Item { Layout.fillWidth: true; visible: root.plan.reserve > 0 }
        Key {
            visible: root.plan.reserve > 0
            label: "Reserve"
            value: Planner.pct(root.plan.reserve)
            Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 2; color: ColorUtils.transparentize(Appearance.colors.colTertiary, 0.4) }
        }
    }
}
