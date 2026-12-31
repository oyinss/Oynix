import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "../../../../services/agentsbar/planner.js" as Planner

/** Every planner figure by name, plus the planning preferences. */
ColumnLayout {
    id: root
    required property var plan
    required property string providerId
    required property string providerName
    readonly property real reserve: AgentsBar.reserveFor(providerId)
    readonly property var presets: [0, 5, 10, 15, 20]
    property bool customOpen: false
    readonly property bool customReserve: customOpen || presets.indexOf(reserve) === -1
    onProviderIdChanged: customOpen = false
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

    component Chip: RippleButton {
        id: chip
        property string label
        implicitHeight: 28
        implicitWidth: chipText.implicitWidth + 20
        buttonRadius: 14
        colBackground: Appearance.colors.colLayer3
        colBackgroundHover: Appearance.colors.colLayer3Hover
        contentItem: StyledText {
            id: chipText
            text: chip.label
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
    }

    component Stepper: RowLayout {
        id: stepper
        property real value
        property real from: 0
        property real to: 100
        property string suffix: "%"
        signal moved(real value)
        spacing: 4

        function step(by) {
            const next = Math.max(from, Math.min(to, value + by))
            if (next !== value)
                moved(next)
        }

        Chip { label: "−"; implicitWidth: 28; enabled: stepper.value > stepper.from; releaseAction: () => stepper.step(-1) }
        StyledText {
            Layout.preferredWidth: 46
            horizontalAlignment: Text.AlignHCenter
            text: `${stepper.value}${stepper.suffix}`
            font.pixelSize: Appearance.font.pixelSize.smaller
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => stepper.step(event.angleDelta.y > 0 ? 1 : -1)
            }
        }
        Chip { label: "+"; implicitWidth: 28; enabled: stepper.value < stepper.to; releaseAction: () => stepper.step(1) }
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

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        StyledText {
            text: `Emergency reserve for ${root.providerName}`
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.DemiBold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.presets
                delegate: Chip {
                    required property int modelData
                    label: modelData === 0 ? "None" : `${modelData}%`
                    toggled: !root.customReserve && root.reserve === modelData
                    releaseAction: () => {
                        AgentsBar.setReserve(root.providerId, modelData)
                        root.customOpen = false
                    }
                }
            }
            Chip {
                label: "Custom"
                toggled: root.customReserve
                releaseAction: () => root.customOpen = true
            }
            Item { Layout.fillWidth: true }
            Stepper {
                visible: root.customReserve
                value: root.reserve
                to: 90
                onMoved: value => AgentsBar.setReserve(root.providerId, value)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        StyledText {
            text: "Amber at"
            color: AgentsBar.statusColor("near")
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
        Stepper {
            value: AgentsBar.planner.nearThreshold
            to: AgentsBar.planner.overThreshold
            suffix: " pts"
            onMoved: value => AgentsBar.planner.nearThreshold = value
        }
        Item { Layout.fillWidth: true }
        StyledText {
            text: "Red at"
            color: AgentsBar.statusColor("over")
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
        Stepper {
            value: AgentsBar.planner.overThreshold
            from: AgentsBar.planner.nearThreshold
            to: 50
            suffix: " pts"
            onMoved: value => AgentsBar.planner.overThreshold = value
        }
        StyledText {
            text: "over pace"
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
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
