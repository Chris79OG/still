-- Still: calm desktop layer for Omarchy 4.6+.
-- Loaded from ~/.config/hypr/hyprland.lua via require("hypr.still"), managed by apply.sh.
--
-- One thing at a time: each core app lives on its own named workspace; the Still sidebar
-- switches between them, and any empty workspace reveals the quiet home canvas underneath.
-- Nothing can cover the sidebar or go full-screen over it.

require("default.hypr.workspace-modes")
o.workspace_mode({ default = "dwindle" })
o.window(".*", { suppress_event = "fullscreen maximize fullscreenoutput" })
o.window("^(chatgpt|ChatGPT|codex|Codex|openai-codex-desktop|chrome-chatgpt\\.com__-Default)$", { workspace = "name:assistant" })
o.window("^(firefox)$", { workspace = "name:web" })
o.window("^(chrome-web\\.whatsapp\\.com__-Default|whatsapp.*)$", { workspace = "name:messages" })
o.window("^(libreoffice-.*|soffice)$", { workspace = "name:write" })
o.window("^(folio|org\\.gnome\\.Nautilus)$", { workspace = "name:files" })
o.window("^(org\\.gnome\\.SimpleScan|simple-scan)$", { workspace = "name:scan" })
o.window("^(org\\.gnome\\.Papers|papers|org\\.gnome\\.Evince|evince|imv)$", { workspace = "name:view" })

hl.on("hyprland.start", function()
  hl.dispatch(hl.dsp.focus({ workspace = "name:home" }))
  hl.exec_cmd([[bash -c '[ "$(cat ~/.local/state/omarchy/current/theme.name 2>/dev/null)" = still ] || omarchy-theme-set still']])
end)

-- The power key asks cleanly before shutting down.
o.rebind("XF86PowerOff", "Power", "omarchy-shell still.shutdown ask", { locked = true })
