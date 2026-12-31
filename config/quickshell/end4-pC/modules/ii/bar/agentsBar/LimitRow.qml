import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "../../../../services/agentsbar/planner.js" as Planner

/** One provider-enforced limit (session, monthly, ...), separate from the weekly plan. */
ColumnLayout {
    id: root
    required property var limit
    readonly property real used: limit.used_percent
    spacing: 5

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        StyledText {
            text: root.limit.kind === "session" ? "5-hour session" : root.limit.label
            font.weight: Font.DemiBold
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        StyledText {
            Layout.fillWidth: true
            text: `${Planner.pct(root.used)} used · ${Planner.pct(Math.max(0, 100 - root.used))} left`
            color: Appearance.colors.colOnLayer2
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
        StyledText {
            visible: root.limit.resets_at > 0
            text: `resets in ${Planner.duration(root.limit.resets_at - AgentsBar.now)}`
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 6
        radius: 3
        color: Appearance.colors.colSurfaceContainerHighest

        Rectangle {
            height: parent.height
            radius: 3
            width: root.used > 0 ? Math.max(4, parent.width * Math.min(100, root.used) / 100) : 0
            color: root.used >= 100 ? AgentsBar.statusColor("exhausted")
                : (root.used >= 80 ? AgentsBar.statusColor("near") : Appearance.colors.colPrimary)
            Behavior on width { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
    }
}
