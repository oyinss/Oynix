// Run with: node --test tests/keybind-list.test.mjs
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"

const source = readFileSync(new URL("../config/quickshell/end4-pC/services/keybinds/keybinds.js", import.meta.url), "utf8")
    .replace(".pragma library", "")
const { list, categories } = new Function(`${source}; return { list, categories }`)()
const bind = (modmask, key, description, extra = {}) => ({ modmask, key, description, submap: "", keycode: 0, ...extra })
const show = binds => list(binds).map(row => `${row.category}|${row.text}|${row.combo}`)

test("names modifiers and keys", () => {
    assert.deepEqual(show([bind(77, "mouse:273", "App: Ask"), bind(64, "SUPER_L", "Shell: Search"), bind(0, "Print", "Snip: Area")]),
        ["App|Ask|Ctrl + Super + Shift + Alt + Right click", "Shell|Search|Super", "Snip|Area|Print"])
})

test("keeps shortcuts without a category, last", () => {
    const rows = list([bind(64, "Slash", "Edit keybinds"), bind(64, "Q", "Window: Close")])
    assert.equal(rows.length, 2)
    assert.deepEqual(categories(rows), ["Window", "Other"])
})

test("skips shortcuts without a description", () => {
    assert.deepEqual(show([bind(64, "Z", ""), { modmask: 0, key: "Z" }]), [])
})

test("joins numbered and directional families", () => {
    const numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map(n => bind(64, String(n % 10), `Workspace: Focus ${n}`))
    assert.deepEqual(show(numbers), ["Workspace|Focus 1–10|Super + 1–0"])
    assert.deepEqual(show([bind(68, "Left", "Workspace: Focus left"), bind(68, "Right", "Workspace: Focus right")]),
        ["Workspace|Focus left/right|Ctrl + Super + ←/→"])
})

test("does not join different modifiers, or numbers with directions", () => {
    assert.equal(list([bind(64, "Left", "Window: Go left"), bind(65, "Right", "Window: Go right")]).length, 2)
    assert.equal(list([bind(64, "1", "Workspace: Focus 1"), bind(64, "Left", "Workspace: Focus left")]).length, 2)
})

test("leaves a lone family member as it is", () => {
    assert.deepEqual(show([bind(64, "0", "Screen: Zoom 1")]), ["Screen|Zoom 1|Super + 0"])
})
