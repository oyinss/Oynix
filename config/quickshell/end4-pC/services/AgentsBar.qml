pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "agentsbar/planner.js" as Planner

/**
 * AgentsBar's provider usage service.
 *
 * The data source is the repository-owned ~/.local/bin/ai-usage helper. It calls
 * provider APIs directly and never depends on the codexbar package. The helper also
 * keeps the local usage history; agentsbar/planner.js turns both into a weekly plan.
 */
Singleton {
    id: root

    property bool available: false
    property bool loading: false
    property int weeklyUsedPercent: -1
    property int fiveHourUsedPercent: -1
    property string weeklyResetDescription: ""
    property string lastError: ""
    property string selectedProvider: Config.options.custom.agentsBarProvider
    property var providerPrimaries: ({})
    property var providerPrimaryTexts: ({})
    property var providerSources: ({})
    property list<var> providerRows: []
    property double lastUpdated: 0
    property var providerData: ({}) // Provider id -> the helper's latest entry
    property double now: Date.now() / 1000
    property double lastAttempt: 0

    readonly property var planner: Config.options.custom.quotaPlanner
    readonly property int refreshSeconds: Math.max(2, root.planner.refreshMinutes) * 60
    readonly property var plans: {
        const result = {}
        for (const id in root.providerData)
            result[id] = root.buildPlan(id)
        return result
    }
    readonly property var selectedPlan: root.plans[root.selectedProvider] ?? null

    readonly property int displayPercent: Number(root.providerPrimaries[root.selectedProvider] ?? -1)
    readonly property string status: root.selectedPlan?.available ? root.selectedPlan.status
        : (displayPercent >= 100 ? "exhausted" : (displayPercent >= 80 ? "near" : "ok"))
    readonly property string displayText: displayPercent >= 0
        ? `${displayPercent}%`
        : (root.providerPrimaryTexts[root.selectedProvider] ?? "--")
    readonly property var providerAssets: ({
        "claude": "claude.svg",
        "codex": "codex.svg",
        "opencode-go": "opencodego.svg",
        "google": "gemini.svg",
        "deepseek": "deepseek.svg",
        "hermes": "hermes.png"
    })
    readonly property string selectedAsset: root.providerAssets[root.selectedProvider] ?? "opencodego.svg"

    function statusColor(status) {
        switch (status) {
        case "ok": return Appearance.colors.colPrimary
        // The wallpaper palette has no warning colour, so this one stays amber.
        case "near": return Appearance.m3colors.darkmode ? "#E9BC6B" : "#8F6100"
        case "over":
        case "exhausted": return Appearance.colors.colError
        default: return Appearance.colors.colSubtext
        }
    }

    function statusIcon(status) {
        switch (status) {
        case "ok": return "check_circle"
        case "near": return "warning"
        case "over": return "speed"
        case "exhausted": return "block"
        default: return "help"
        }
    }

    function reserveFor(id) {
        return Number((root.planner.reserves ?? {})[id] ?? 0)
    }

    function setReserve(id, percent) {
        const next = Object.assign({}, root.planner.reserves ?? {})
        next[id] = Math.max(0, Math.min(90, Math.round(percent)))
        root.planner.reserves = next
    }

    // Windows of one kind, never one whose reset time has already passed.
    function windowsFor(id) {
        return (root.providerData[id]?.windows ?? []).filter(w => !(w.resets_at > 0 && w.resets_at <= root.now))
    }

    function windowOf(id, kind) {
        return root.windowsFor(id).find(w => w.kind === kind) ?? null
    }

    function fetchedAt(id) {
        return Number(root.providerData[id]?.fetched_at ?? 0)
    }

    function isStale(id) {
        const at = root.fetchedAt(id)
        return at > 0 && root.now - at > root.refreshSeconds * 2 + 60
    }

    function updatedText(id) {
        const at = root.fetchedAt(id)
        if (at <= 0)
            return root.loading ? "Checking…" : "Never updated"
        const age = root.now - at
        return age < 60 ? "Updated just now" : `Updated ${Planner.duration(age)} ago`
    }

    function buildPlan(id) {
        const entry = root.providerData[id]
        const label = root.providerLabel(id)
        const weekly = (entry.windows ?? []).find(w => w.kind === "weekly")
        if (!weekly) {
            const monthly = (entry.windows ?? []).some(w => w.kind === "monthly")
            return {
                available: false,
                reason: entry.fetched_at > 0
                    ? (monthly ? `${label} only reports a monthly limit on this plan, so there is no week to plan.`
                               : `${label} does not report a weekly quota, so there is nothing to plan.`)
                    : (entry.error || "No usage data yet.")
            }
        }
        return Planner.build({
            now: root.now,
            observedAt: weekly.observed_at,
            used: weekly.used_percent,
            resetsAt: weekly.resets_at,
            windowSeconds: weekly.window_seconds,
            reserve: root.reserveFor(id),
            nearThreshold: root.planner.nearThreshold,
            overThreshold: root.planner.overThreshold,
            history: entry.history,
            name: label,
            otherLimits: entry.windows.filter(w => w.kind === "monthly")
                .map(w => ({ label: w.label, used: w.used_percent, resetsAt: w.resets_at }))
        })
    }

    // Keep the previous reading, marked by its own age, when a provider fails.
    function storeProviders(providers) {
        const next = Object.assign({}, root.providerData)
        providers.forEach(entry => {
            const failed = String(entry.error ?? "").length > 0
            next[entry.id] = failed && entry.last_good
                ? Object.assign({}, entry, entry.last_good)
                : entry
        })
        root.now = Date.now() / 1000
        root.providerData = next
    }

    function providerLabel(id) {
        switch (id) {
        case "claude": return "Claude"
        case "codex": return "Codex"
        case "opencode-go": return "OpenCode Go"
        case "google": return "Gemini"
        case "deepseek": return "DeepSeek"
        case "hermes": return "Hermes"
        default: return id
        }
    }

    function resetLabel(window) {
        // Prefer the relative form ("resets in 5d") for every provider, the way
        // the OpenCode Go rows already read. Codex windows always carry an
        // absolute resets_at, so checking that first made them date-formatted
        // while the other tabs showed relative times. ai-usage supplies
        // resets_in for Codex too, derived from the same timestamp.
        const seconds = Number(window.resets_in)
        if (seconds > 0) {
            if (seconds >= 86400) {
                const hours = Math.floor(seconds / 3600)
                return `resets in ${Math.floor(hours / 24)}d ${hours % 24}h`
            }
            if (seconds >= 3600)
                return `resets in ${Math.ceil(seconds / 3600)}h`
            return `resets in ${Math.max(1, Math.ceil(seconds / 60))}m`
        }
        if (window.resets_at) {
            return new Date(Number(window.resets_at) * 1000).toLocaleString([], {
                month: "short",
                day: "numeric",
                hour: "numeric",
                minute: "2-digit"
            })
        }
        return "Reset time unavailable"
    }

    function applyProvider(provider, rows) {
        root.providerRows = root.providerRows
            .filter(row => row.providerId !== provider.id)
            .concat(rows)
    }

    function parseSnapshot(raw) {
        if (!raw || raw.trim().length === 0)
            throw new Error("agents-usage returned no data")

        const snapshot = JSON.parse(raw)
        const providers = Array.isArray(snapshot.providers) ? snapshot.providers : []
        if (providers.length === 0)
            throw new Error("agents-usage returned no providers")
        root.lastUpdated = Number(snapshot.updated) || (Date.now() / 1000)
        root.storeProviders(providers)

        providers.forEach(provider => {
            const label = root.providerLabel(provider.id)
            const nextPrimaries = Object.assign({}, root.providerPrimaries)
            nextPrimaries[provider.id] = provider.primary === null || provider.primary === undefined
                ? -1
                : Number(provider.primary)
            root.providerPrimaries = nextPrimaries
            if (provider.primary_text) {
                const nextTexts = Object.assign({}, root.providerPrimaryTexts)
                nextTexts[provider.id] = String(provider.primary_text)
                root.providerPrimaryTexts = nextTexts
            }
            const nextSources = Object.assign({}, root.providerSources)
            if (provider.source)
                nextSources[provider.id] = provider.source
            root.providerSources = nextSources
            const rows = (provider.windows ?? []).map(window => ({
                providerId: provider.id,
                providerLabel: label,
                label: window.label ?? "Usage window",
                percent: Number(window.used_percent),
                value: "",
                reset: root.resetLabel(window)
            })).concat((provider.extras ?? []).map(extra => ({
                providerId: provider.id,
                providerLabel: label,
                label: extra.label ?? "Account balance",
                percent: -1,
                value: extra.value ?? "",
                reset: ""
            })))

            root.applyProvider(provider, rows.length > 0 ? rows : [{
                providerId: provider.id,
                providerLabel: label,
                label: "Unavailable",
                percent: -1,
                reset: provider.error || "No usage data returned"
            }])

            if (provider.id === "codex") {
                const weekly = provider.windows.find(window => window.label === "Weekly")
                    ?? provider.windows.find(window => window.id === "secondary-primary")
                const session = provider.windows.find(window => window.label.includes("Session"))
                root.weeklyUsedPercent = weekly?.used_percent ?? -1
                root.fiveHourUsedPercent = session?.used_percent ?? -1
                root.weeklyResetDescription = weekly ? root.resetLabel(weekly) : ""
            }
        })

        // DeepSeek has no supported usage endpoint in the local Linux provider
        // sources. Keep the tab visible, but never invent a quota value.
        if (!providers.some(provider => provider.id === "deepseek")) {
            root.applyProvider({ id: "deepseek" }, [{
                providerId: "deepseek",
                providerLabel: "DeepSeek",
                label: "Unavailable",
                percent: -1,
                reset: "No supported Linux usage source"
            }])
        }

        root.available = root.providerRows.some(row => row.percent >= 0 || String(row.value ?? "").length > 0)
        root.lastError = ""
    }

    // Opening the popup reuses a recent reading, and the button cannot be hammered.
    function refresh(minimumAge) {
        const time = Date.now() / 1000
        root.now = time
        if (usageProcess.running || time - root.lastAttempt < (minimumAge ?? 0))
            return
        root.lastAttempt = time
        root.loading = true
        usageProcess.running = true
    }

    Timer {
        interval: root.refreshSeconds * 1000
        repeat: true
        running: Config.ready
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // Moves the countdowns and the expected pace; costs no provider calls.
    Timer {
        interval: 30 * 1000
        repeat: true
        running: true
        onTriggered: root.now = Date.now() / 1000
    }

    // Show the stored readings at once after a restart, while the first refresh runs.
    Process {
        running: true
        command: [Quickshell.env("HOME") + "/.local/bin/ai-usage", "--cached"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const providers = JSON.parse(text).providers
                    if (root.lastUpdated === 0 && providers.length > 0)
                        root.parseSnapshot(text)
                } catch (error) {
                    console.warn(`[AgentsBar] stored readings: ${error.message}`)
                }
            }
        }
    }

    Process {
        id: usageProcess
        command: [Quickshell.env("HOME") + "/.local/bin/ai-usage"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.parseSnapshot(text)
                } catch (error) {
                    root.lastError = error.message
                    console.warn(`[AgentsBar] ${error.message}`)
                }
            }
        }

        onExited: root.loading = false
    }
}
