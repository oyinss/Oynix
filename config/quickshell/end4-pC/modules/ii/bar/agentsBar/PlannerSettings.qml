import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/** Planning preferences. The reserve is kept per provider, the rest is shared. */
ColumnLayout {
    id: root
    required property bool planned
    required property string providerId
    required property string providerName
    readonly property real reserve: AgentsBar.reserveFor(providerId)
    readonly property var presets: [0, 5, 10, 15, 20]
    property bool customOpen: false
    readonly property bool customReserve: customOpen || presets.indexOf(reserve) === -1
    onProviderIdChanged: customOpen = false
    spacing: 12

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

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.planned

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

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        StyledText {
            text: "Warning levels"
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.DemiBold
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
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5

        StyledText {
            Layout.fillWidth: true
            text: "Refresh every"
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.DemiBold
        }
        Repeater {
            model: [5, 10, 15, 30]
            delegate: Chip {
                required property int modelData
                label: `${modelData} min`
                toggled: AgentsBar.planner.refreshMinutes === modelData
                releaseAction: () => AgentsBar.planner.refreshMinutes = modelData
            }
        }
    }
}
