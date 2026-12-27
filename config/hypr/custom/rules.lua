
hl.workspace_rule({ workspace = "special:special", gaps_out = 5 })

-- Boot lands on workspace 2 otherwise: at startup eDP-1 is modeset first and
-- workspace 1 is created on it, then modules/monitors.lua disables the panel
-- (HDMI connected) and workspace 1 goes away with it. Pinning workspace 1's
-- default monitor to HDMI makes the first workspace live on the screen that
-- stays, so boot lands on 1. With HDMI unplugged the rule simply does not
-- apply and workspace 1 is created on the internal panel as before.
hl.workspace_rule({ workspace = "1", monitor = "HDMI-A-1", default = true })

-- OpenBot opens on workspace 2 and stays there (no manual moves needed).
hl.window_rule({ match = { class = "^(openbot)$" }, workspace = "2" })

-- Links opened from other apps jump to the workspace Zen is on. The global
-- misc.focus_on_activate is off (shellOverrides), so allow it for Zen only.
hl.window_rule({ match = { class = "^(zen)$" }, focus_on_activate = true })
