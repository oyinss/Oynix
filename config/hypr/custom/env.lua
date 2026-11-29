-- Session environment overrides (loaded after hyprland/env.lua).

-- ACP agents (mistral-vibe and friends) ship their own libstdc++ under _internal
-- and leak it through LD_LIBRARY_PATH. Firefox-based browsers then fail with
-- "GLIBCXX_3.4.30 not found" before drawing a window, so provider sign-in looks
-- like it does nothing. Python's webbrowser honours BROWSER, so point it at a
-- wrapper that drops the leaked library path and then uses the system default.
-- os.getenv keeps this free of a hardcoded home directory.
local home = os.getenv("HOME")
if home then
    hl.env("BROWSER", home .. "/.local/bin/browser-open")
end
