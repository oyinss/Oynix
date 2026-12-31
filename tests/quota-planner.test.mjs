// Run with: node --test tests/quota-planner.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const file = process.env.PLANNER_JS
    ?? new URL("../config/quickshell/end4-pC/services/agentsbar/planner.js", import.meta.url)
const source = readFileSync(file, "utf8").replace(".pragma library", "")
const { build, duration, early, pct } = new Function(`${source}; return { build, duration, early, pct }`)()

const DAY = 86400, HOUR = 3600
const START = 1_800_000_000, RESET = START + 7 * DAY
const at = days => START + days * DAY
const near = (a, b, e = 0.01) => assert.ok(Math.abs(a - b) <= e, `${a} is not close to ${b}`)
const plan = (day, used, extra = {}) =>
    build({ now: at(day), observedAt: at(day), used, resetsAt: RESET, windowSeconds: 7 * DAY, name: "Claude", ...extra })
// [first_seen, last_seen, used, resets_at]
const row = (from, to, used, resets = RESET) => [at(from), at(to), used, resets]

test("even split matches the requested table", () => {
    const limits = [14.29, 28.57, 42.86, 57.14, 71.43, 85.71, 100]
    limits.forEach((limit, i) => {
        const p = plan(i + 0.5, 0)
        assert.equal(p.day, i + 1)
        near(p.dayLimit, limit)
        near(p.days[i].limit, limit)
        near(p.standardDaily, 14.29)
    })
})

test("the three daily figures are different things", () => {
    const p = plan(2.5, 20)                       // day 3, expected 35.71, limit 42.86
    near(p.expected, 35.71); near(p.variance, 15.71)
    near(p.standardDaily, 14.29)                  // even split
    near(p.adjustedDaily, 80 / 4.5)               // what is left over the time left
    near(p.availableToday, 22.86)                 // up to today's planned limit
})

test("low usage early in the week", () => {
    const p = plan(1.5, 5)
    assert.equal(p.status, "ok")
    assert.ok(p.adjustedDaily > p.standardDaily)
    assert.equal(p.runsOutAt, null)
    near(p.projected, 5 / 1.5 * 7)
    assert.match(p.message, /16\.4 percentage points under budget/)
    assert.match(p.advice, /safely use another 23\.6% today/)
})

test("excessive usage early in the week", () => {
    const p = plan(2, 40)
    assert.equal(p.status, "over")
    near(p.adjustedDaily, 12)
    near(p.projected, 140)
    near((p.runsOutAt - START) / DAY, 5)
    assert.match(p.message, /run out 2 days early/)
    assert.match(p.advice, /Reduce your daily usage to 12%/)
    near(p.availableToday, 2.86)
})

test("no projection from the first few hours", () => {
    const p = plan(0.1, 12)
    assert.equal(p.projected, null)
    assert.equal(p.status, "over")
    assert.match(p.message, /10\.6 percentage points over/)
})

test("several days without usage are redistributed", () => {
    const p = plan(4, 0)
    near(p.adjustedDaily, 100 / 3)
    near(p.availableToday, 71.43)
    p.days.slice(5).forEach(day => near(day.budget, 100 / 3))
    assert.equal(p.status, "ok")
})

test("today's share plus future budgets always spend exactly what is left", () => {
    for (const [day, used, reserve] of [[0, 0, 0], [0.3, 9, 10], [2.7, 55, 5], [5.99, 20, 20], [6, 40, 0]]) {
        const p = plan(day, used, { reserve })
        const future = p.days.filter(d => d.state === "future").reduce((sum, d) => sum + d.budget, 0)
        const today = p.adjustedDaily * (p.day - day)
        near(future + today, p.budgetLeft)
    }
})

test("last day: the budget is what is left, never multiplied up", () => {
    const p = plan(6.75, 80)
    assert.equal(p.lastDay, true)
    near(p.adjustedDaily, 20)
    near(p.availableToday, 20)
})

test("almost exhausted, and exhausted", () => {
    const early = plan(4, 97)
    assert.equal(early.status, "over")
    near(early.adjustedDaily, 1)
    assert.equal(plan(6.9, 97).status, "ok")      // nearly gone, but so is the week
    const gone = plan(5, 100)
    assert.equal(gone.status, "exhausted")
    assert.equal(gone.remaining, 0)
    assert.equal(gone.availableToday, 0)
    assert.match(gone.advice, /resets it in 2d/)
})

test("emergency reserve only shrinks the plan, not the provider's quota", () => {
    const p = plan(1, 5, { reserve: 10 })
    near(p.standardDaily, 12.86)
    near(p.days[6].limit, 90)
    assert.equal(p.remaining, 95)
    const into = plan(6.9, 92, { reserve: 10 })
    assert.equal(into.status, "near")
    assert.equal(into.adjustedDaily, 0)
    assert.match(into.advice, /Only your 8% emergency reserve is left/)
    near(plan(1, 5, { reserve: 500 }).budget, 10) // out-of-range settings are clamped
})

test("status thresholds are configurable", () => {
    const used = 100 / 7 + 5                      // 5 points over the pace at the end of day 1
    assert.equal(plan(1, used).status, "near")
    assert.equal(plan(1, used, { overThreshold: 4 }).status, "over")
    assert.equal(plan(1, used, { nearThreshold: 6 }).status, "ok")
    // Within the pace margin but past today's limit is still a warning.
    assert.equal(plan(0.99, 100 / 7 + 0.5).status, "near")
})

test("another used-up limit blocks the provider even with weekly quota left", () => {
    const monthly = { label: "Monthly", used: 100, resetsAt: at(20) }
    const p = plan(3, 8, { otherLimits: [monthly] })
    assert.equal(p.status, "exhausted")
    assert.equal(p.availableToday, 0)
    assert.equal(p.adjustedDaily, 0)              // blocked past the weekly reset
    assert.equal(p.remaining, 92)
    const sooner = plan(3, 8, { otherLimits: [{ ...monthly, resetsAt: at(4) }] })
    assert.equal(sooner.availableToday, 0)
    near(sooner.adjustedDaily, 23)
    assert.match(p.message, /monthly limit is used up/)
    assert.equal(plan(3, 8, { otherLimits: [{ ...monthly, resetsAt: at(2) }] }).status, "ok")
})

test("weekly reset: old readings never leak into the new cycle", () => {
    const old = [row(-6, -5, 30, START), row(-4, -0.01, 88, START)]
    const p = plan(0.5, 4, { history: [...old, row(0.1, 0.5, 4)] })
    assert.equal(p.day, 1)
    near(p.days[0].actual, 4)
    const waiting = plan(0, 88, { resetsAt: START })
    assert.equal(waiting.available, false)
    assert.equal(waiting.waitingForReset, true)
})

test("reset time jitter stays in one cycle", () => {
    const p = plan(1.5, 12, { history: [row(0.1, 0.9, 5, RESET + 40), row(0.95, 1.2, 9, RESET - 30)] })
    near(p.days[0].actual, 9)
    near(p.days[1].actual, 3)
})

test("daily consumption and totals", () => {
    const history = [row(0, 0.3, 0), row(0.31, 1.2, 10), row(1.21, 2.4, 25), row(2.41, 2.6, 31)]
    const p = plan(2.6, 31, { history })
    assert.deepEqual(p.days.slice(0, 3).map(d => d.actual), [10, 15, 6])
    assert.deepEqual(p.days.slice(0, 3).map(d => d.cumulative), [10, 25, 31])
    near(p.days[0].unused, 4.29)
    assert.equal(p.days[1].unused, 0)
    assert.equal(p.days[2].state, "today")
    assert.equal(p.days[3].actual, null)
})

test("nothing is invented for days before tracking began", () => {
    const p = plan(3.5, 44, { history: [row(2.5, 2.6, 30), row(2.61, 3.2, 38)] })
    assert.equal(p.days[0].actual, null)
    assert.equal(p.days[1].actual, null)
    assert.equal(p.days[0].note, "Before tracking started")
    assert.equal(p.days[2].actual, 8)
    assert.match(p.days[2].note, /Tracking started during this day, at 30% used/)
    assert.equal(p.days[3].actual, 6)
})

test("tracking that starts at 0% proves the earlier days were 0%", () => {
    const p = plan(3.5, 2, { history: [row(3.2, 3.3, 0), row(3.4, 3.5, 2)] })
    assert.deepEqual(p.days.slice(0, 4).map(d => d.actual), [0, 0, 0, 2])
})

test("missing readings are flagged, not guessed", () => {
    const p = plan(4.5, 50, { history: [row(0, 0.8, 10), row(4.2, 4.5, 50)] })
    assert.equal(p.days[0].actual, 10)
    assert.match(p.days[0].note, /May be higher/)
    assert.equal(p.days[1].actual, null)
    assert.equal(p.days[2].actual, null)
    assert.equal(p.days[4].actual, 40)
    assert.match(p.days[4].note, /before this day/)
    // The same figure on both sides of a gap means the days between really were zero.
    const idle = plan(4.5, 10, { history: [row(0, 0.8, 10), row(4.2, 4.5, 10)] })
    assert.equal(idle.days[2].actual, 0)
    assert.equal(idle.days[2].note, "")
})

test("a late provider update that dips and recovers is ignored", () => {
    const m = 1 / 1440
    const p = plan(0.6, 12, { history: [row(0, 0.5, 12), row(0.5 + 5 * m, 0.5 + 5 * m, 8), row(0.5 + 10 * m, 0.6, 12)] })
    assert.equal(p.days[0].actual, 12)
    assert.equal(p.corrected, false)
})

test("a quota limit change never produces negative use", () => {
    const p = plan(1.5, 23, { history: [row(0, 1.1, 40), row(1.11, 1.3, 20), row(1.31, 1.5, 23)] })
    assert.equal(p.corrected, true)
    assert.equal(p.days[1].actual, 3)
    assert.equal(p.days[1].cumulative, 23)
    assert.equal(p.remaining, 77)
})

test("stale data: pace is measured to the last reading, not to now", () => {
    const p = plan(4, 30, { observedAt: at(3), history: [row(0, 1.9, 20), row(2.05, 3, 30)] })
    near(p.projected, 70)
    near(p.expected, 400 / 7)
    assert.equal(p.days[2].actual, 10)
    assert.equal(p.days[4].actual, null)          // unknown today, not 0%
    assert.equal(p.days[4].note, "No readings yet today")
})

test("a reading newer than the bar's clock still counts", () => {
    const seen = at(1.2) + 25
    const p = plan(1.2, 5, { observedAt: seen, history: [[seen - 5, seen, 5, RESET]] })
    assert.equal(p.now, seen)
    assert.equal(p.days[1].actual, 0)
    // A clock set back by days must not break the chart either.
    assert.equal(plan(1, 5, { observedAt: at(1), history: [row(3, 4, 5)] }).available, true)
})

test("missing data makes the planner unavailable instead of showing zero", () => {
    assert.equal(plan(1, null).available, false)
    assert.equal(plan(1, undefined).available, false)
    assert.equal(plan(1, 5, { resetsAt: 0 }).available, false)
})

test("text helpers", () => {
    assert.equal(pct(12.857, 2), "12.86%"); assert.equal(pct(20), "20%"); assert.equal(pct(null), "–")
    assert.equal(duration(6 * DAY + 4 * HOUR), "6d 4h"); assert.equal(duration(90 * 60), "1h 30m"); assert.equal(duration(5), "1m")
    assert.equal(early(2.2 * DAY), "2 days early"); assert.equal(early(20 * HOUR), "20 hours early")
})
