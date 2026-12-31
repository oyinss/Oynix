import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import "../../../../services/agentsbar/planner.js" as Planner

/** Seven 24-hour slices of the provider's own cycle, with one fixed line of detail below. */
ColumnLayout {
    id: root
    required property var plan
    property int hoveredDay: 0
    readonly property var shown: plan.days[(hoveredDay > 0 ? hoveredDay : plan.day) - 1]
    readonly property real scaleMax: Math.max(...plan.days.map(d => Math.max(d.planned, d.actual ?? 0, d.budget ?? 0)), 1) * 1.05
    readonly property int plotHeight: 58
    spacing: 6

    function when(time) {
        return Qt.formatDateTime(new Date(time * 1000), "ddd hh:mm")
    }

    function detail(day) {
        if (day.state === "future")
            return `Budget ${Planner.pct(day.budget)} · standard ${Planner.pct(day.planned, 2)} · total by the end ${Planner.pct(day.limit)}`
        if (day.actual === null)
            return `${day.note} · allowance ${Planner.pct(day.planned, 2)}`
        return `Used ${Planner.pct(day.actual)} of ${Planner.pct(day.planned, 2)} · ${Planner.pct(day.unused)} unused · total ${Planner.pct(day.cumulative)}`
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: 7

            delegate: Rectangle {
                id: column
                required property int index
                readonly property var day: root.plan.days[index]
                readonly property bool today: day.state === "today"
                readonly property bool future: day.state === "future"
                readonly property bool overDay: (day.actual ?? 0) > day.planned + 0.05

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: root.plotHeight + 46
                radius: Appearance.rounding.verysmall
                color: hover.hovered || today ? Appearance.colors.colLayer3 : "transparent"
                border.width: today ? 1 : 0
                border.color: Appearance.colors.colOutlineVariant
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }

                HoverHandler {
                    id: hover
                    onHoveredChanged: {
                        if (hovered)
                            root.hoveredDay = column.day.index
                        else if (root.hoveredDay === column.day.index)
                            root.hoveredDay = 0
                    }
                }

                StyledText {
                    id: valueText
                    anchors.top: parent.top
                    anchors.topMargin: 4
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: column.future ? Planner.pct(column.day.budget) : Planner.pct(column.day.actual)
                    color: column.future || column.day.actual === null ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer2
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: column.today ? Font.DemiBold : Font.Normal
                }

                Item {
                    id: plot
                    anchors.bottom: dayText.top
                    anchors.bottomMargin: 4
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 26
                    height: root.plotHeight

                    Rectangle { // Planned allowance, or a future day's adjusted budget
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: Math.max(2, parent.height * (column.day.budget ?? column.day.planned) / root.scaleMax)
                        radius: 5
                        color: column.future ? "transparent" : Appearance.colors.colSurfaceContainerHighest
                        border.width: column.future ? 1 : 0
                        border.color: Appearance.colors.colOutline
                    }

                    Rectangle { // Actual use
                        visible: (column.day.actual ?? 0) > 0
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: Math.max(3, parent.height * (column.day.actual ?? 0) / root.scaleMax)
                        radius: Math.min(5, height / 2)
                        color: AgentsBar.statusColor(column.overDay ? "near" : "ok")
                        opacity: column.today ? 1 : 0.7
                        Behavior on height { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                    }

                    Rectangle { // Standard allowance line
                        y: Math.round(parent.height * (1 - column.day.planned / root.scaleMax))
                        x: -4
                        width: parent.width + 8
                        height: 1
                        color: Appearance.colors.colOnLayer2
                        opacity: 0.45
                    }
                }

                StyledText {
                    id: dayText
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: column.today ? "Today" : Qt.formatDateTime(new Date(column.day.from * 1000), "ddd")
                    color: column.today ? Appearance.colors.colOnLayer2 : Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        text: `<b>Day ${root.shown.index}</b> · ${root.when(root.shown.from)} – ${root.when(root.shown.to)}`
        textFormat: Text.StyledText
        color: Appearance.colors.colOnLayer2
        font.pixelSize: Appearance.font.pixelSize.smaller
    }

    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: -4
        text: root.detail(root.shown) + (root.shown.actual !== null && root.shown.note.length > 0 ? " *" : "")
        color: Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.smaller
        elide: Text.ElideRight
    }

    StyledText { // Reserved for every provider and day, so hovering never moves the layout
        Layout.fillWidth: true
        Layout.topMargin: -4
        visible: root.plan.days.some(d => d.actual !== null && d.note.length > 0)
        text: root.shown.actual !== null && root.shown.note.length > 0 ? `* ${root.shown.note}` : " "
        color: Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.smaller
        elide: Text.ElideRight
    }
}
