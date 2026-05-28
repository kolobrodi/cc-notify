-- Claude Code HUD — dark toast pill with the Claude Code mascot logo,
-- mono / sentence-case typography, motion-as-meaning animations.
-- Called from ~/.claude/scripts/notify.sh via `hs -c "claudeNotify(...)"`.
--
-- Loaded as a module from ~/.hammerspoon/init.lua:
--   dofile(os.getenv("HOME") .. "/.hammerspoon/claude-hud.lua")
-- (the installer adds that line for you). It defines the GLOBAL function
-- `claudeNotify(...)` and binds a `hammerspoon://vault` URL handler.

require("hs.ipc")  -- enables the `hs` CLI so notify.sh can reach us

-- ===== Palette =====
local SALMON = {hex = "#D97757"}
local GOOD   = {hex = "#5AC274"}
local ERR    = {hex = "#F26B4A"}
local BG     = {red = 0.11, green = 0.09, blue = 0.078, alpha = 0.93}
local DIM    = {hex = "#968D7F"}
local DIM2   = {hex = "#5C5750"}

-- ===== Layout =====
local W, H        = 300, 68
local MARGIN, GAP = 20, 8
local ICON_SIZE   = 40
local ICON_X      = 14
local ICON_Y      = (H - ICON_SIZE) / 2
local ICON_CX     = ICON_X + ICON_SIZE / 2
local ICON_CY     = ICON_Y + ICON_SIZE / 2
local TEXT_X      = ICON_X + ICON_SIZE + 12

-- ===== Assets (pre-tinted SVGs, one per state) =====
local ASSETS = os.getenv("HOME") .. "/.hammerspoon/assets/"
local icons = {
  notification = hs.image.imageFromPath(ASSETS .. "claudecode-salmon.svg"),
  stop         = hs.image.imageFromPath(ASSETS .. "claudecode-good.svg"),
  error        = hs.image.imageFromPath(ASSETS .. "claudecode-error.svg"),
}

-- ===== Per-state config =====
-- label   — line-1 default text (RU). Edit these to taste.
-- ttl      — seconds before auto-dismiss.
local config = {
  notification = {label = "нужно действие", color = SALMON, ttl = 30},
  stop         = {label = "готово",          color = GOOD,   ttl = 6},
  error        = {label = "упал",            color = ERR,    ttl = 20},
}

-- ===== Util =====
local function hex_to_rgba(c, alpha)
  if c.red then
    return {red = c.red, green = c.green, blue = c.blue, alpha = alpha or c.alpha or 1}
  end
  local h = c.hex:gsub("#", "")
  return {
    red   = tonumber(h:sub(1,2), 16) / 255,
    green = tonumber(h:sub(3,4), 16) / 255,
    blue  = tonumber(h:sub(5,6), 16) / 255,
    alpha = alpha or 1,
  }
end

-- ===== Active notifications + stacking =====
local active = {}

local function layout()
  local screen = hs.screen.mainScreen():frame()
  for i, e in ipairs(active) do
    local x = screen.x + screen.w - W - MARGIN
    local y = screen.y + MARGIN + (i - 1) * (H + GAP)
    e.canvas:topLeft({x = x, y = y})
  end
end

local function dismiss(entry)
  if entry.dismissed then return end
  entry.dismissed = true
  if entry.ttl_timer then entry.ttl_timer:stop() end
  entry.canvas:hide(0.25)
  hs.timer.doAfter(0.3, function()
    entry.canvas:delete()
    for i, e in ipairs(active) do
      if e == entry then table.remove(active, i); break end
    end
    layout()
  end)
end

-- ===== Public API =====
-- claudeNotify(eventType, primary, subtitle, iconOverride, ttlOverride)
--   primary       — optional override for line 1; falls back to cfg.label if empty
--   subtitle      — line 2 content; expected to be the current session title
--   iconOverride  — optional hs.image (replaces the mascot icon)
--   ttlOverride   — optional number; pass 0 to disable auto-dismiss (sticky)
function claudeNotify(eventType, primary, subtitle, iconOverride, ttlOverride)
  local cfg = config[eventType] or config.notification
  primary = primary or ""
  subtitle = subtitle or ""

  local line1 = (primary ~= "") and primary or cfg.label
  local line2 = subtitle

  -- Position
  local screen = hs.screen.mainScreen():frame()
  local idx = #active
  local x = screen.x + screen.w - W - MARGIN
  local y = screen.y + MARGIN + idx * (H + GAP)

  local canvas = hs.canvas.new({x = x, y = y, w = W, h = H})
  canvas:level("overlay")
  canvas:behaviorAsLabels({"canJoinAllSpaces", "stationary"})
  canvas:clickActivating(false)

  -- 1. Dark pill background
  canvas[1] = {
    type = "rectangle", action = "fill",
    fillColor = BG,
    roundedRectRadii = {xRadius = 12, yRadius = 12},
  }
  -- 2. Accent-tinted border
  canvas[2] = {
    type = "rectangle", action = "stroke",
    strokeColor = hex_to_rgba(cfg.color, 0.4),
    strokeWidth = 1,
    roundedRectRadii = {xRadius = 12, yRadius = 12},
  }
  -- 3. Icon (mascot by default, can be overridden per-call)
  canvas[3] = {
    type = "image",
    image = iconOverride or icons[eventType] or icons.notification,
    frame = {x = ICON_X, y = ICON_Y, w = ICON_SIZE, h = ICON_SIZE},
  }
  -- 4. Line 1 — mono bold, accent color
  canvas[4] = {
    type = "text",
    text = hs.styledtext.new(line1, {
      font = {name = "Menlo-Bold", size = 13.5},
      color = cfg.color,
    }),
    frame = {x = TEXT_X, y = 15, w = W - TEXT_X - 14, h = 20},
  }
  -- 5. Line 2 — session title in muted mono
  if line2 ~= "" then
    canvas[5] = {
      type = "text",
      text = hs.styledtext.new(line2, {
        font = {name = "Menlo-Regular", size = 11.5},
        color = DIM,
      }),
      frame = {x = TEXT_X, y = 37, w = W - TEXT_X - 14, h = 20},
    }
  end

  -- Click anywhere on the toast to dismiss
  local entry = {canvas = canvas}
  canvas:canvasMouseEvents(true, false, false, false)
  canvas:mouseCallback(function(_, ev) if ev == "mouseDown" then dismiss(entry) end end)

  table.insert(active, entry)
  canvas:show(0.2)

  -- Auto-dismiss after TTL (override with 0 for sticky / dismiss-on-click-only)
  local ttl = ttlOverride or cfg.ttl
  if ttl and ttl > 0 then
    entry.ttl_timer = hs.timer.doAfter(ttl, function() dismiss(entry) end)
  end
end

-- ===== Optional: URL handler for external/sync notifications =====
-- Usage from shell: open "hammerspoon://vault?status=ok&primary=...&subtitle=..."
--   status: "ok" (green border) | "warn" (salmon) | "fail" (red)
-- Uses the GitHub mark icon and is sticky (dismiss-on-click only).
local githubIcon = hs.image.imageFromPath(ASSETS .. "github.svg")

hs.urlevent.bind("vault", function(_, params)
  local statusMap = {ok = "stop", warn = "notification", fail = "error"}
  local eventType = statusMap[params.status or "ok"] or "stop"
  claudeNotify(
    eventType,
    params.primary or "",
    params.subtitle or "vault sync",
    githubIcon,   -- icon override
    0              -- ttl 0 = sticky
  )
end)

-- Visual test entry: `hs -c "claudeNotifyTest()"`
function claudeNotifyTest()
  local title = "Add notification toast for user actions"
  claudeNotify("notification", "", title)
  hs.timer.doAfter(1.5, function() claudeNotify("stop", "готово · 47s", title) end)
  hs.timer.doAfter(3.0, function() claudeNotify("error", "", title) end)
end

-- Auto-reload when this module changes. Anchored in a GLOBAL so the watcher
-- survives being loaded via dofile() (a local would be garbage-collected once
-- the chunk returns, silently stopping the watcher).
if claudeHudConfigWatcher then claudeHudConfigWatcher:stop() end
claudeHudConfigWatcher = hs.pathwatcher.new(
  os.getenv("HOME") .. "/.hammerspoon/claude-hud.lua",
  function() hs.reload() end
):start()

hs.alert.show("Claude HUD ready", 1.0)
