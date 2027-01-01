import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Qt5Compat.GraphicalEffects
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "agentsBar"
import "../../../services/agentsbar/planner.js" as Planner

LazyLoader {
    id: root

    property bool opened: false
    property bool settingsOpen: false
    onOpenedChanged: if (!opened) settingsOpen = false
    property Item anchorItem
    property string selectedProvider: AgentsBar.selectedProvider
    readonly property var providers: [
        { id: "claude", label: "Claude", asset: "claude.svg" },
        { id: "codex", label: "Codex", asset: "codex.svg" },
        { id: "opencode-go", label: "OpenCode Go", tabLabel: "OpenCode", asset: "opencodego.svg" },
        { id: "google", label: "Gemini", asset: "gemini.svg" },
        { id: "deepseek", label: "DeepSeek", asset: "deepseek.svg" },
        { id: "hermes", label: "Hermes", asset: "hermes.png" }
    ]
    readonly property string selectedLabel: root.providers.find(provider => provider.id === root.selectedProvider)?.label ?? "Provider"
    readonly property var entry: AgentsBar.providerData[root.selectedProvider] ?? null
    readonly property var plan: AgentsBar.selectedPlan
    readonly property bool planned: root.plan?.available ?? false
    readonly property var limits: AgentsBar.windowsFor(root.selectedProvider)
        .filter(window => !(root.planned && window.kind === "weekly"))
    signal requestClose()

    readonly property var accountManagerProviders: ["claude", "codex", "opencode-go", "google", "deepseek", "hermes"]
    readonly property bool hasAccountManager: root.accountManagerProviders.indexOf(root.selectedProvider) !== -1
    readonly property string accountManagerLabel: ({
        "claude": "Manage Claude account",
        "codex": "Manage Codex account",
        "google": "Manage Google AI subscription",
        "deepseek": "Manage DeepSeek account",
        "opencode-go": "Manage OpenCode account",
        "hermes": "Open Nous Portal billing"
    })[root.selectedProvider] ?? "Manage account"

    function sentence(text) {
        return text.charAt(0).toUpperCase() + text.slice(1)
    }

    function openAccountManager() {
        if (!root.hasAccountManager)
            return
        if (root.selectedProvider === "hermes") {
            Quickshell.execDetached(["xdg-open", "https://portal.nousresearch.com/billing"])
            return
        }
        if (root.selectedProvider === "google") {
            Quickshell.execDetached(["xdg-open", "https://one.google.com/ai"])
            return
        }
        const home = Quickshell.env("HOME")
        const command = root.selectedProvider === "claude"
            ? `claude auth login`
            : (root.selectedProvider === "codex"
                ? `"${home}/.local/bin/codex-account"`
                : `"${home}/.opencode/bin/opencode" auth login ${root.selectedProvider}`)
        Quickshell.execDetached([
            "bash",
            "-lc",
            `${Config.options.apps.terminal} -e ${command}`
        ])
    }

    active: opened

    component: PanelWindow {
        id: popupWindow

        readonly property int contentWidth: 500
        readonly property int room: (popupWindow.screen?.height ?? 1080) - popupWindow.margins.top - Appearance.sizes.hyprlandGapsOut

        visible: true
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        implicitWidth: contentWidth + Appearance.sizes.elevationMargin * 2
        // A fixed height lets the card grow and shrink smoothly; the mask passes clicks outside it.
        implicitHeight: room

        anchors.top: true
        anchors.right: true
        margins.top: Appearance.sizes.barHeight + Appearance.sizes.hyprlandGapsOut
        margins.right: Appearance.sizes.hyprlandGapsOut + 4

        WlrLayershell.namespace: "quickshell:agentsBar"
        WlrLayershell.layer: WlrLayer.Overlay

        mask: Region { item: popupBackground }

        Component.onCompleted: GlobalFocusGrab.addDismissable(popupWindow)
        Component.onDestruction: GlobalFocusGrab.removeDismissable(popupWindow)

        Connections {
            target: GlobalFocusGrab
            function onDismissed() { root.requestClose() }
        }

        component Metric: ColumnLayout {
            id: metric
            property string label
            property string value
            property string caption
            property color valueColor: Appearance.colors.colOnLayer2
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: 0

            StyledText {
                text: metric.label
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smaller
            }
            StyledText {
                text: metric.value
                color: metric.valueColor
                font.pixelSize: 27
                font.weight: Font.DemiBold
            }
            StyledText {
                Layout.fillWidth: true
                text: metric.caption
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smaller
                elide: Text.ElideRight
            }
        }

        component IconButton: RippleButton {
            id: iconButton
            property string symbol
            property string hint
            property color symbolColor: toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
            implicitWidth: 32
            implicitHeight: 32
            buttonRadius: 16
            colBackgroundHover: Appearance.colors.colLayer3Hover
            contentItem: MaterialSymbol {
                text: iconButton.symbol
                horizontalAlignment: Text.AlignHCenter
                iconSize: Appearance.font.pixelSize.larger
                color: iconButton.symbolColor
            }
            StyledToolTip { text: iconButton.hint }
        }

        component Card: Rectangle {
            default property alias content: cardColumn.data
            property alias gap: cardColumn.spacing
            Layout.fillWidth: true
            implicitHeight: cardColumn.implicitHeight + 24
            radius: Appearance.rounding.small
            color: Appearance.colors.colSurfaceContainer
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            ColumnLayout {
                id: cardColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8
            }
        }

        StyledRectangularShadow { target: popupBackground }

        Rectangle {
            id: popupBackground
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: Appearance.sizes.elevationMargin
            width: popupWindow.contentWidth
            height: Math.min(popupContent.implicitHeight + 28, popupWindow.room - Appearance.sizes.elevationMargin * 2)
            color: Appearance.colors.colLayer1Base
            radius: Appearance.rounding.large
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            clip: true

            Behavior on height { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }

            Flickable { // Only ever scrolls on a screen too short for the open details
                anchors.fill: parent
                anchors.margins: 14
                contentHeight: popupContent.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: popupContent
                    width: parent.width
                    spacing: 10

                    // ---------------------------------------------------- title
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            Layout.leftMargin: 2
                            text: "AI USAGE MANAGER"
                            color: Appearance.colors.colOnLayer1
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.5
                        }
                        IconButton {
                            symbol: "settings"
                            hint: root.settingsOpen ? "Close settings" : "Settings"
                            toggled: root.settingsOpen
                            releaseAction: () => root.settingsOpen = !root.settingsOpen
                        }
                    }

                    // ------------------------------------------------ providers
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.providers

                            delegate: Rectangle {
                                id: tab
                                required property var modelData
                                readonly property bool current: root.selectedProvider === modelData.id
                                readonly property var tabPlan: AgentsBar.plans[modelData.id] ?? null
                                readonly property color foreground: current ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 54
                                radius: Appearance.rounding.small
                                color: current ? Appearance.colors.colPrimaryContainer
                                    : (tabMouse.containsMouse ? Appearance.colors.colLayer2 : "transparent")
                                border.width: current ? 1 : 0
                                border.color: Appearance.colors.colOutline
                                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }

                                MouseArea {
                                    id: tabMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.options.custom.agentsBarProvider = tab.modelData.id
                                }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    width: parent.width - 6
                                    spacing: 4

                                    Item {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: 20
                                        implicitHeight: 20

                                        IconImage {
                                            id: providerLogo
                                            anchors.fill: parent
                                            source: Qt.resolvedUrl(`${Quickshell.shellPath("assets/icons/agentsbar")}/${tab.modelData.asset}`)
                                            implicitSize: 20
                                            smooth: true
                                            visible: false
                                        }
                                        ColorOverlay {
                                            anchors.fill: providerLogo
                                            source: providerLogo
                                            color: tab.foreground
                                        }
                                        Rectangle { // Status at a glance for every provider
                                            visible: tab.tabPlan?.available ?? false
                                            anchors.left: parent.right
                                            anchors.top: parent.top
                                            width: 7
                                            height: 7
                                            radius: 3.5
                                            color: AgentsBar.statusColor(tab.tabPlan?.status ?? "")
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: tab.modelData.tabLabel ?? tab.modelData.label
                                        elide: Text.ElideRight
                                        color: tab.foreground
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                    }
                                }
                            }
                        }
                    }

                    // ------------------------------------------------- settings
                    Card {
                        visible: root.settingsOpen
                        Loader {
                            Layout.fillWidth: true
                            active: root.settingsOpen
                            sourceComponent: PlannerSettings {
                                planned: root.planned
                                providerId: root.selectedProvider
                                providerName: root.selectedLabel
                            }
                        }
                    }

                    // --------------------------------------------------- header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                text: root.selectedLabel
                                    + ((root.entry?.plan ?? "").length > 0 ? ` <font color="${Appearance.colors.colSubtext}">${root.entry.plan}</font>` : "")
                                textFormat: Text.StyledText
                                font.pixelSize: Appearance.font.pixelSize.larger
                                font.weight: Font.DemiBold
                            }
                            StyledText {
                                readonly property bool stale: AgentsBar.isStale(root.selectedProvider)
                                readonly property bool failed: (root.entry?.error ?? "").length > 0 && AgentsBar.fetchedAt(root.selectedProvider) > 0
                                Layout.fillWidth: true
                                text: AgentsBar.updatedText(root.selectedProvider)
                                    + (failed ? ` · last refresh failed: ${root.entry.error}` : (stale ? " · out of date" : ""))
                                color: failed || stale ? AgentsBar.statusColor("near") : Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                elide: Text.ElideRight
                            }
                        }

                        IconButton {
                            symbol: "refresh"
                            hint: AgentsBar.loading ? "Refreshing…" : "Refresh"
                            enabled: !AgentsBar.loading
                            releaseAction: () => AgentsBar.refresh(15)
                        }
                        IconButton {
                            symbol: "manage_accounts"
                            hint: root.accountManagerLabel
                            visible: root.hasAccountManager
                            releaseAction: () => root.openAccountManager()
                        }
                    }

                    // ------------------------------------------------- planner
                    Card {
                        visible: root.planned
                        gap: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Metric {
                                label: "Weekly remaining"
                                value: Planner.pct(root.plan?.remaining)
                                caption: `${Planner.pct(root.plan?.used)} used`
                            }
                            Metric {
                                label: "Available today"
                                value: Planner.pct(root.plan?.availableToday)
                                caption: root.plan?.blocker ? `${root.plan.blocker.label} limit hit` : "to today's limit"
                            }
                            Metric {
                                label: "Adjusted daily"
                                value: Planner.pct(root.plan?.adjustedDaily)
                                caption: root.plan?.lastDay ? "until the reset" : `standard ${Planner.pct(root.plan?.standardDaily)}`
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.alignment: Qt.AlignTop
                                spacing: 5

                                StyledText {
                                    text: "Usage status"
                                    color: Appearance.colors.colSubtext
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                                Rectangle {
                                    id: pill
                                    readonly property color tone: AgentsBar.statusColor(root.plan?.status ?? "")
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    radius: 14
                                    color: Qt.alpha(tone, 0.2)
                                    border.width: 1
                                    border.color: Qt.alpha(tone, 0.6)
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        MaterialSymbol {
                                            text: AgentsBar.statusIcon(root.plan?.status ?? "")
                                            iconSize: Appearance.font.pixelSize.normal
                                            fill: 1
                                            color: pill.tone
                                        }
                                        StyledText {
                                            text: root.plan?.statusLabel ?? ""
                                            color: pill.tone
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            StyledText {
                                Layout.fillWidth: true
                                text: root.plan?.message ?? ""
                                wrapMode: Text.Wrap
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.DemiBold
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.plan?.advice ?? ""
                                wrapMode: Text.Wrap
                                color: Appearance.colors.colOnLayer1
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                        }
                    }

                    Card {
                        visible: root.planned

                        RowLayout {
                            Layout.fillWidth: true
                            StyledText {
                                Layout.fillWidth: true
                                text: `Week · day ${root.plan?.day ?? 1} of 7`
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.DemiBold
                            }
                            StyledText {
                                text: `resets in ${Planner.duration(root.plan?.secondsLeft ?? 0)}`
                                color: Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: root.planned
                            sourceComponent: WeeklyQuotaBar { plan: root.plan }
                        }
                        Loader {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            active: root.planned
                            sourceComponent: WeekChart { plan: root.plan }
                        }
                    }

                    // -------------------------------------- no weekly planner
                    Card {
                        visible: !root.planned
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            MaterialSymbol {
                                text: root.plan?.waitingForReset ? "hourglass_top" : "event_busy"
                                iconSize: 26
                                color: Appearance.colors.colSubtext
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                StyledText {
                                    text: root.entry === null ? "Loading usage" : "Weekly planner unavailable"
                                    font.weight: Font.DemiBold
                                    font.pixelSize: Appearance.font.pixelSize.small
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: root.sentence(root.plan?.reason ?? (AgentsBar.lastError || "Waiting for the first reading."))
                                    wrapMode: Text.Wrap
                                    color: Appearance.colors.colSubtext
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                            }
                        }
                    }

                    // ------------------------------ limits the provider enforces
                    Card {
                        visible: root.limits.length > 0 || (root.entry?.extras ?? []).length > 0
                        gap: 10

                        Repeater {
                            model: root.limits
                            delegate: LimitRow {
                                required property var modelData
                                limit: modelData
                                Layout.fillWidth: true
                            }
                        }
                        Repeater {
                            model: root.entry?.extras ?? []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                StyledText {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: Appearance.colors.colSubtext
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                                StyledText {
                                    text: modelData.value
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }

                    // -------------------------------------------------- details
                    RippleButton {
                        id: detailsButton
                        visible: root.planned
                        Layout.fillWidth: true
                        implicitHeight: 30
                        buttonRadius: Appearance.rounding.verysmall
                        colBackgroundHover: Appearance.colors.colLayer2
                        releaseAction: () => AgentsBar.planner.showDetails = !AgentsBar.planner.showDetails
                        contentItem: RowLayout {
                            spacing: 4
                            StyledText {
                                Layout.fillWidth: true
                                text: "Details"
                                color: Appearance.colors.colOnLayer1
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                            MaterialSymbol {
                                text: "expand_more"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colOnLayer1
                                rotation: AgentsBar.planner.showDetails ? 180 : 0
                                Behavior on rotation { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                            }
                        }
                    }

                    Card {
                        visible: root.planned && AgentsBar.planner.showDetails
                        Loader {
                            Layout.fillWidth: true
                            active: root.planned && AgentsBar.planner.showDetails
                            sourceComponent: PlannerDetails {
                                plan: root.plan
                                providerName: root.selectedLabel
                            }
                        }
                    }
                }
            }
        }
    }
}
