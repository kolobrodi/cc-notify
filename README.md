# cc-notify

Desktop notifications for [Claude Code](https://claude.com/claude-code) that tell you
**when Claude needs your input** and **when a turn finishes** — with the elapsed time and
the session title — so you can look away while it works and glance back when it matters.

A dark toast "pill" with the Claude Code mascot. Full custom HUD on **macOS** (via
Hammerspoon); native toasts on **Windows** (via BurntToast) with the same icon, labels,
and timing.

![preview](docs/preview.png)

> Labels are in **Russian** by default (`готово`, `нужно действие`, `упал`).
> One line to change them — see [Labels](#labels).

---

## What you get

| State | Trigger | Look |
|-------|---------|------|
| `нужно действие` (needs action) | Claude is waiting on you (permission / input) | salmon |
| `готово · 47s` (done) | Claude finished a turn — with elapsed time | green |
| `упал` (crashed) | error state (manual / URL handler) | red |

- Each toast shows the **session title** — the name you see and rename in the Claude app.
- The "done" toast shows **how long the turn took** (`готово · 47s`, `готово · 2m 13s`).
- Click a toast to dismiss; otherwise it auto-dismisses after a short TTL.

## How it works

Claude Code fires [hooks](https://docs.claude.com/en/docs/claude-code/hooks). cc-notify wires three:

- **`UserPromptSubmit`** — stamps the turn start time (so "done" can show a duration).
- **`Notification`** — Claude needs you → salmon toast.
- **`Stop`** — turn finished → green toast with elapsed time.

A small dispatcher reads each hook's JSON from stdin, resolves the session title, and renders the toast:

- **macOS** — `notify.sh` → Hammerspoon `claudeNotify()` draws a canvas HUD (the full custom design above).
- **Windows** — `notify.ps1` → `New-BurntToastNotification` shows a native toast with the matching mascot icon.

---

## Install

### macOS

Requires [Hammerspoon](https://www.hammerspoon.org/) (the installer offers to `brew install` it).

```bash
git clone https://github.com/kolobrodi/cc-notify.git
cd cc-notify/macos
bash install.sh
```

The installer copies `claude-hud.lua` + icons into `~/.hammerspoon/`, sources it from your
`init.lua` (created if missing, **never** clobbered), drops `notify.sh` into
`~/.claude/scripts/`, and merges the hooks into `~/.claude/settings.json` (backed up first).

If prompted, enable the `hs` command-line tool: **Hammerspoon → Preferences → Install Command Line Tool**
(this is how Claude Code reaches the HUD). Then test:

```bash
hs -c "claudeNotifyTest()"
```

### Windows

Requires Windows 10/11 + PowerShell. The installer installs the
[BurntToast](https://github.com/Windos/BurntToast) module for you.

```powershell
git clone https://github.com/kolobrodi/cc-notify.git
cd cc-notify\windows
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\install.ps1
```

The installer copies the scripts + icons into `%USERPROFILE%\.claude\`, installs BurntToast,
and merges the hooks into `%USERPROFILE%\.claude\settings.json` (backed up first). Test:

```powershell
powershell -NoProfile -File "$env:USERPROFILE\.claude\scripts\notify.ps1" stop
```

Both installers are **idempotent** — safe to re-run, they won't duplicate hooks.

---

## Labels

Russian by default. Change them in one place:

- **macOS** — the `config` table at the top of `~/.hammerspoon/claude-hud.lua`
- **Windows** — the `$States` hashtable at the top of `~/.claude/scripts/notify.ps1`

```lua
-- claude-hud.lua
notification = {label = "needs action", color = SALMON, ttl = 30},
stop         = {label = "done",         color = GOOD,   ttl = 6},
```

## Customizing the look

Everything is in `claude-hud.lua` (macOS): palette (`SALMON` / `GOOD` / `ERR` / `BG`),
size (`W`, `H`), fonts (Menlo), and per-state `ttl`. Edit and save — the config auto-reloads.
The mascot icons live in `assets/` (SVG for macOS, PNG for Windows).

## Manual install (no installer)

The exact hook entries are in [`macos/settings.hooks.json`](macos/settings.hooks.json) and
[`windows/settings.hooks.json`](windows/settings.hooks.json) — merge the `hooks` block into
your `~/.claude/settings.json` by hand, copy the scripts/assets to the paths shown, and (macOS)
add `dofile(os.getenv("HOME") .. "/.hammerspoon/claude-hud.lua")` to your `init.lua`.

## Layout

```
cc-notify/
├── macos/
│   ├── hammerspoon/claude-hud.lua      # the HUD (design + claudeNotify API)
│   ├── hammerspoon/assets/*.svg        # mascot icons, one per state
│   ├── scripts/notify.sh               # hook dispatcher → Hammerspoon
│   ├── settings.hooks.json             # hook entries (reference)
│   └── install.sh
└── windows/
    ├── scripts/notify.ps1              # hook dispatcher → BurntToast
    ├── scripts/turn-start.ps1          # stamps turn start for duration
    ├── assets/*.png                    # mascot icons on a dark pill
    ├── settings.hooks.json             # hook entries (reference)
    └── install.ps1
```

## Uninstall

- Remove the three hook entries from `~/.claude/settings.json`.
- macOS: delete the `dofile(... claude-hud.lua)` line from `~/.hammerspoon/init.lua` and remove `~/.hammerspoon/claude-hud.lua`.
- Delete the scripts/assets under `~/.claude/` (and `~/.hammerspoon/assets/` on macOS).

## License

MIT — see [LICENSE](LICENSE). The Claude Code mascot belongs to Anthropic.
