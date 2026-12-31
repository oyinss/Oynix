.pragma library

// Quota planning maths for AgentsBar. Pure functions: no clock, no I/O, no QML types,
// so tests/quota-planner.test.mjs can run this same file under node.
//
// Every percentage is a share of the provider's whole weekly quota (0-100).
// Times are unix seconds. A "day" is a 24-hour slice of the provider's own cycle.

const DAY = 86400
const WEEK = 7 * DAY
const SAME_CYCLE = 3600     // reset times jitter by a few seconds between calls
const GAP = 1800            // a longer silence than this makes a day's figure approximate
const MIN_PROJECTION = 6 * 3600

function clamp(value, low, high) {
    return Math.max(low, Math.min(high, value))
}

// ------------------------------------------------------------------ formatting

function pct(value, digits) {
    if (value === null || value === undefined || !isFinite(value))
        return "–"
    return `${Number(value.toFixed(digits ?? 1))}%`
}

function duration(seconds) {
    const total = Math.max(0, Math.round(seconds / 60))
    const days = Math.floor(total / 1440)
    const hours = Math.floor((total % 1440) / 60)
    const minutes = total % 60
    if (days > 0)
        return hours > 0 ? `${days}d ${hours}h` : `${days}d`
    if (hours > 0)
        return minutes > 0 ? `${hours}h ${minutes}m` : `${hours}h`
    return `${Math.max(1, minutes)}m`
}

function early(seconds) {
    if (seconds >= 1.5 * DAY)
        return `${Math.round(seconds / DAY)} days early`
    const hours = Math.max(1, Math.round(seconds / 3600))
    return hours === 1 ? "about an hour early" : `${hours} hours early`
}

// --------------------------------------------------------------------- history

// Readings are [first_seen, last_seen, used, resets_at]. Keep the ones from the current
// cycle and drop a brief dip the provider corrected straight away (a late update).
function cycleReadings(history, resetsAt, start, live) {
    const rows = (history ?? [])
        .filter(row => Math.abs(row[3] - resetsAt) < SAME_CYCLE && row[1] >= start && row[0] <= live.at)
        .map(row => ({ from: Math.max(start, row[0]), to: row[1], used: row[2] }))
    const last = rows[rows.length - 1]
    if (!last || live.at > last.to) {
        if (last && last.used === live.used)
            last.to = live.at
        else
            rows.push({ from: live.at, to: live.at, used: live.used })
    }
    // Still at 0% when tracking began: nothing was used earlier in this cycle either.
    if (rows.length > 0 && rows[0].used === 0)
        rows[0].from = start
    return rows.filter((row, i) => {
        const before = rows[i - 1], after = rows[i + 1]
        return !(before && after && row.used < before.used && after.used >= before.used
            && after.from - row.from <= GAP)
    })
}

// `spent` only ever grows, so a provider lowering its figure (a bigger limit, or a
// correction) never shows up as negative use.
function withSpent(rows) {
    let spent = 0
    return rows.map((row, i) => {
        spent += i === 0 ? row.used : Math.max(0, row.used - rows[i - 1].used)
        return Object.assign({ spent: spent }, row)
    })
}

function readingAt(rows, time) {
    let i = -1
    while (i + 1 < rows.length && rows[i + 1].from <= time)
        i++
    if (i < 0)
        return null
    const row = rows[i], next = rows[i + 1]
    const unsure = time > row.to && next !== undefined
        && next.used !== row.used && next.from - row.to > GAP
    return { index: i, used: row.used, spent: row.spent, unsure: unsure }
}

function buildDays(plan, rows) {
    const days = []
    const first = rows[0]
    const lastSeen = rows.length > 0 ? rows[rows.length - 1].to : 0
    for (let i = 0; i < 7; i++) {
        const from = plan.start + i * plan.daySeconds
        const to = from + plan.daySeconds
        const day = {
            index: i + 1, from: from, to: to,
            state: i + 1 < plan.day ? "past" : (i + 1 === plan.day ? "today" : "future"),
            planned: plan.standardDaily,
            limit: plan.budget * (i + 1) / 7,
            budget: i + 1 > plan.day ? plan.adjustedDaily : null,
            actual: null, unused: null, cumulative: null, note: ""
        }
        days.push(day)
        if (day.state === "future")
            continue
        if (!first || to <= first.from) {
            day.note = "Before tracking started"
            continue
        }
        if (from > lastSeen) {
            day.note = day.state === "today" ? "No readings yet today" : "No readings this day"
            continue
        }
        const end = readingAt(rows, Math.min(to, plan.now))
        // Each cycle starts at 0%, so day 1 is known even if tracking began during it.
        const begin = i === 0 ? { index: -1, used: 0, spent: 0, unsure: false } : readingAt(rows, from)
        day.cumulative = end.used
        if (!begin) {
            day.actual = end.spent - first.spent
            day.note = `Tracking started during this day, at ${pct(first.used)} used`
        } else if (begin.unsure && end.unsure && begin.index === end.index) {
            day.cumulative = null
            day.note = "No readings this day"
            continue
        } else {
            day.actual = end.spent - begin.spent
            if (begin.unsure)
                day.note = "May include use from before this day (readings were missing)"
            else if (end.unsure || (day.state === "past" && to - lastSeen > GAP))
                day.note = "May be higher (readings were missing)"
        }
        day.unused = Math.max(0, day.planned - day.actual)
    }
    return days
}

// ------------------------------------------------------------------------ plan

// input: { now, observedAt, used, resetsAt, windowSeconds, reserve, nearThreshold,
//          overThreshold, history, name, otherLimits: [{label, used, resetsAt}] }
function build(input) {
    // The bar's clock ticks every 30 seconds, so a fresh reading can be slightly ahead of it.
    const now = Math.max(input.now, input.observedAt || 0)
    const used = Number(input.used)
    const windowSeconds = input.windowSeconds > 0 ? input.windowSeconds : WEEK
    if (input.used === null || input.used === undefined || !isFinite(used) || !(input.resetsAt > 0))
        return { available: false, reason: "The provider did not give a usage figure with a reset time." }
    if (input.resetsAt <= now)
        return { available: false, waitingForReset: true,
                 reason: "The weekly quota has reset. Waiting for the first new reading." }

    const observedAt = input.observedAt > 0 ? input.observedAt : now
    const reserve = clamp(Number(input.reserve) || 0, 0, 90)
    const near = Math.max(0, Number(input.nearThreshold ?? 3))
    const over = Math.max(near, Number(input.overThreshold ?? 10))

    const start = input.resetsAt - windowSeconds
    const elapsed = clamp(now - start, 0, windowSeconds)
    const daySeconds = windowSeconds / 7
    const left = input.resetsAt - now
    const daysLeft = left / daySeconds
    const budget = 100 - reserve

    const plan = {
        available: true, now: now, start: start, resetsAt: input.resetsAt, daySeconds: daySeconds,
        used: used, remaining: Math.max(0, 100 - used), reserve: reserve, budget: budget,
        secondsLeft: left, day: clamp(Math.floor(elapsed / daySeconds) + 1, 1, 7),
        expected: budget * elapsed / windowSeconds,
        standardDaily: budget / 7
    }
    plan.dayLimit = budget * plan.day / 7
    plan.budgetLeft = Math.max(0, budget - used)
    // With under a day to go, everything left in the plan is available until the reset.
    plan.adjustedDaily = plan.budgetLeft / Math.max(1, daysLeft)
    plan.lastDay = daysLeft < 1
    plan.availableToday = Math.max(0, plan.dayLimit - used)
    plan.variance = plan.expected - used   // positive: under budget

    // Projection: the average rate since this cycle began, up to the last real reading.
    const measured = observedAt - start
    plan.projected = null
    plan.runsOutAt = null
    if (used >= 100) {
        plan.projected = used
    } else if (measured >= MIN_PROJECTION) {
        plan.projected = used / measured * windowSeconds
        if (plan.projected > 100)
            plan.runsOutAt = Math.max(now, start + measured * 100 / used)
    }

    plan.blocker = (input.otherLimits ?? []).find(limit => limit.used >= 100 && !(limit.resetsAt > 0 && limit.resetsAt <= now)) ?? null
    if (plan.blocker && used < 100) {
        plan.availableToday = 0
        if (plan.blocker.resetsAt >= input.resetsAt)
            plan.adjustedDaily = 0   // blocked for the rest of this week
    }

    const rows = withSpent(cycleReadings(input.history, input.resetsAt, start, { at: observedAt, used: used }))
    plan.days = buildDays(plan, rows)
    plan.trackedFrom = rows.length ? rows[0].from : 0
    plan.corrected = rows.some((row, i) => i > 0 && rows[i - 1].used - row.used >= 0.5)

    judge(plan, near, over, input.name ?? "the provider")
    return plan
}

function judge(plan, near, over, name) {
    const resets = duration(plan.secondsLeft)
    const behind = -plan.variance
    const reduce = plan.lastDay
        ? `Keep to ${pct(plan.adjustedDaily)} until the reset.`
        : `Reduce your daily usage to ${pct(plan.adjustedDaily)} to last until reset.`

    if (plan.used >= 100) {
        plan.status = "exhausted"
        plan.message = "Your weekly quota is used up."
        plan.advice = `${name} resets it in ${resets}.`
    } else if (plan.blocker) {
        const wait = plan.blocker.resetsAt > 0 ? ` It resets in ${duration(plan.blocker.resetsAt - plan.now)}.` : ""
        plan.status = "exhausted"
        plan.message = `Your ${plan.blocker.label.toLowerCase()} limit is used up.${wait}`
        plan.advice = "Your weekly quota has room, but this limit applies too."
    } else if (behind > over) {
        plan.status = "over"
        plan.message = plan.runsOutAt
            ? `At your current pace, your weekly quota may run out ${early(plan.resetsAt - plan.runsOutAt)}.`
            : `You are ${pct(behind).slice(0, -1)} percentage points over budget.`
        plan.advice = plan.budgetLeft > 0 ? reduce : reserveAdvice(plan)
    } else if (plan.budgetLeft <= 0) {
        plan.status = "near"
        plan.message = "Your planned budget for the week is used up."
        plan.advice = reserveAdvice(plan)
    } else if (behind > near || plan.availableToday <= 0) {
        plan.status = "near"
        plan.message = `You are ${pct(behind).slice(0, -1)} percentage points over budget.`
        plan.advice = plan.availableToday > 0
            ? `You have ${pct(plan.availableToday)} left before today's limit.` : reduce
    } else {
        plan.status = "ok"
        plan.message = Math.abs(plan.variance) < 0.5
            ? "You are right on budget."
            : `You are ${pct(Math.abs(plan.variance)).slice(0, -1)} percentage points ${plan.variance > 0 ? "under" : "over"} budget.`
        plan.advice = `You can safely use another ${pct(plan.availableToday)} today.`
    }
    plan.statusLabel = { ok: "On track", near: "Near limit", over: "Over pace", exhausted: "Exhausted" }[plan.status]
}

function reserveAdvice(plan) {
    return plan.reserve > 0
        ? `Only your ${pct(plan.remaining)} emergency reserve is left.`
        : `${pct(plan.remaining)} is left until the reset.`
}
