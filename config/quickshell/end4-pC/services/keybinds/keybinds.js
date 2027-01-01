.pragma library

// Turns `hyprctl binds -j` into the list shown by the cheatsheet and launcher.

const MODS = [[4, "Ctrl"], [64, "Super"], [1, "Shift"], [8, "Alt"]]
const KEYS = {
    "slash": "/", "period": ".", "comma": ",", "minus": "-", "equal": "=", "return": "Enter", "escape": "Esc",
    "left": "←", "right": "→", "up": "↑", "down": "↓", "page_up": "PgUp", "page_down": "PgDn",
    "mouse_up": "Scroll down", "mouse_down": "Scroll up",
    "mouse:272": "Left click", "mouse:273": "Right click", "mouse:274": "Middle click", "mouse:275": "Mouse back"
}

function keyNames(bind) {
    const mods = MODS.filter(([bit]) => bind.modmask & bit).map(([, name]) => name)
    if (/^super_[lr]$/i.test(bind.key)) return ["Super"]
    const key = bind.key || (bind.keycode ? `Code ${bind.keycode}` : "")
    return [...mods, KEYS[key.toLowerCase()] ?? key]
}

// "Focus 3" and "Focus left" belong to one row per family
function family(text) {
    const match = text.match(/^(.*\S)\s+(\d+|left|right|up|down)$/i)
    return match ? { base: match[1], step: match[2].toLowerCase(), numbered: /\d/.test(match[2]) } : null
}

function list(binds) {
    const rows = []
    const open = {}
    for (const bind of binds) {
        const description = (bind.description ?? "").trim()
        if (!description) continue
        const colon = description.indexOf(":")
        const category = colon > 0 ? description.slice(0, colon).trim() : "Other"
        const text = description.slice(colon > 0 ? colon + 1 : 0).trim()
        const keys = keyNames(bind)
        const group = family(text)
        const id = group ? `${bind.submap ?? ""}|${bind.modmask}|${category}|${group.base}|${group.numbered}` : ""
        const row = group ? open[id] : null
        if (row) {
            row.members.push({ key: keys[keys.length - 1], step: group.step })
            continue
        }
        const added = { category, text, keys, group, members: group ? [{ key: keys[keys.length - 1], step: group.step }] : [] }
        if (group) open[id] = added
        rows.push(added)
    }
    return rows.map(({ category, text, keys, group, members }) => {
        if (members.length > 1) {
            const join = values => group.numbered && members.length > 2
                ? `${values[0]}–${values[values.length - 1]}` : [...new Set(values)].join("/")
            keys = [...keys.slice(0, -1), join(members.map(m => m.key))]
            text = `${group.base} ${join(members.map(m => m.step))}`
        }
        return { category, text, keys, combo: keys.join(" + ") }
    })
}

function categories(rows) {
    const names = [...new Set(rows.map(row => row.category))]
    return names.filter(name => name !== "Other").concat(names.includes("Other") ? ["Other"] : [])
}
