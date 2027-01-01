import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "../../../../services/agentsbar/planner.js" as Planner

/** Every planner figure by name. */
ColumnLayout {
    id: root
    required property var plan
    required property string providerName
    spacing: 12

    readonly property var stats: [
        ["Weekly used", Planner.pct(plan.used)],
        ["Expected by now", Planner.pct(plan.expected)],
        ["Standard daily", Planner.pct(plan.standardDaily, 2)],
        [plan.lastDay ? "Adjusted, until reset" : "Adjusted, per 24h left", Planner.pct(plan.adjustedDaily, 2)],
        ["Left before today's limit", Planner.pct(plan.availableToday, 2)],
        [plan.variance >= 0 ? "Under budget" : "Over budget", `${Planner.pct(Math.abs(plan.variance)).slice(0, -1)} pts`],
        ["Projected by reset", plan.projected === null ? "Too early to tell" : Planner.pct(plan.projected, 0)],
        ["Runs out", plan.used >= 100 ? "Already used up" : (plan.runsOutAt ? root.when(plan.runsOutAt)
            : (plan.projected === null ? "Too early to tell" : "Not before reset"))],
        ["Cycle started", root.when(plan.start)],
        ["Resets", root.when(plan.resetsAt)]
    ]

    function when(time) {
        return Qt.formatDateTime(new Date(time * 1000), "ddd d MMM, hh:mm")
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 24
        rowSpacing: 5

        Repeater {
            model: root.stats
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                StyledText {
                    Layout.fillWidth: true
                    text: modelData[0]
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                StyledText {
                    text: modelData[1]
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: `Daily limits, budgets and the reserve are your plan. ${root.providerName} only enforces its own quotas.`
            + (root.plan.corrected ? ` ${root.providerName} lowered its usage figure during this week, so daily totals may not add up to it.` : "")
        color: Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.smaller
    }
}
