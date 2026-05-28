#!/bin/bash
# cc-notify — macOS installer.
# Wires the Claude Code HUD (Hammerspoon) into your machine, turnkey.
#
#   - copies claude-hud.lua + assets -> ~/.hammerspoon/
#   - sources it from ~/.hammerspoon/init.lua (created if absent; never clobbered)
#   - copies notify.sh -> ~/.claude/scripts/
#   - merges the notification hooks into ~/.claude/settings.json (backed up first)
#
# Re-running is safe (idempotent). Existing files are backed up to *.bak-<ts>.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HS_DIR="$HOME/.hammerspoon"
CLAUDE_DIR="$HOME/.claude"
TS="$(date +%Y%m%d-%H%M%S)"

say()  { printf '  %s\n' "$1"; }
warn() { printf '  ⚠️  %s\n' "$1"; }

echo "cc-notify · macOS install"
echo "──────────────────────────"

# 1. Hammerspoon present?
if [ ! -d "/Applications/Hammerspoon.app" ]; then
  warn "Hammerspoon is not installed."
  if command -v brew >/dev/null 2>&1; then
    say "Installing via Homebrew…"
    brew install --cask hammerspoon
  else
    warn "Install it from https://www.hammerspoon.org/ (or 'brew install --cask hammerspoon'), then re-run."
    exit 1
  fi
fi

# 2. Hammerspoon files
mkdir -p "$HS_DIR/assets"
[ -f "$HS_DIR/claude-hud.lua" ] && cp "$HS_DIR/claude-hud.lua" "$HS_DIR/claude-hud.lua.bak-$TS"
cp "$SRC/hammerspoon/claude-hud.lua" "$HS_DIR/claude-hud.lua"
cp "$SRC/hammerspoon/assets/"*.svg "$HS_DIR/assets/"
say "HUD module + assets -> $HS_DIR"

# 3. Source it from init.lua without clobbering an existing config
LOAD_LINE='dofile(os.getenv("HOME") .. "/.hammerspoon/claude-hud.lua")'
if [ ! -f "$HS_DIR/init.lua" ]; then
  printf '%s\n' "$LOAD_LINE" > "$HS_DIR/init.lua"
  say "Created $HS_DIR/init.lua"
elif ! grep -qF "claude-hud.lua" "$HS_DIR/init.lua"; then
  cp "$HS_DIR/init.lua" "$HS_DIR/init.lua.bak-$TS"
  printf '\n-- cc-notify\n%s\n' "$LOAD_LINE" >> "$HS_DIR/init.lua"
  say "Appended loader to existing init.lua (backup: init.lua.bak-$TS)"
else
  say "init.lua already loads claude-hud.lua"
fi

# 4. notify.sh
mkdir -p "$CLAUDE_DIR/scripts"
cp "$SRC/scripts/notify.sh" "$CLAUDE_DIR/scripts/notify.sh"
chmod +x "$CLAUDE_DIR/scripts/notify.sh"
say "notify.sh -> $CLAUDE_DIR/scripts/"

# 5. Merge hooks into settings.json (backed up; idempotent)
SETTINGS="$CLAUDE_DIR/settings.json"
[ -f "$SETTINGS" ] && cp "$SETTINGS" "$SETTINGS.bak-$TS"
python3 - "$SETTINGS" "$SRC/settings.hooks.json" <<'PY'
import json, os, sys
settings_path, snippet_path = sys.argv[1], sys.argv[2]

settings = {}
if os.path.isfile(settings_path):
    with open(settings_path) as f:
        try: settings = json.load(f)
        except Exception: settings = {}

with open(snippet_path) as f:
    snippet = json.load(f)

hooks = settings.setdefault("hooks", {})
MARKERS = ("notify.sh", "claude-turn-start")

def ours(entry):
    for h in entry.get("hooks", []):
        cmd = h.get("command", "")
        if any(m in cmd for m in MARKERS):
            return True
    return False

for event, entries in snippet.items():
    kept = [e for e in hooks.get(event, []) if not ours(e)]  # drop prior cc-notify entries
    hooks[event] = kept + entries

os.makedirs(os.path.dirname(settings_path), exist_ok=True)
with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)
    f.write("\n")
print("  hooks merged -> " + settings_path)
PY

# 6. Reload Hammerspoon if the CLI is available
HS_BIN=""
for c in "$(command -v hs 2>/dev/null)" /opt/homebrew/bin/hs /usr/local/bin/hs \
         /Applications/Hammerspoon.app/Contents/Frameworks/hs/hs; do
  [ -n "$c" ] && [ -x "$c" ] && { HS_BIN="$c"; break; }
done
if [ -n "$HS_BIN" ]; then
  "$HS_BIN" -c "hs.reload()" >/dev/null 2>&1 || true
  say "Hammerspoon reloaded."
else
  warn "Hammerspoon 'hs' CLI not found. Open Hammerspoon → Preferences → 'Install Command Line Tool',"
  warn "then reload its config. (Required so Claude Code can talk to the HUD.)"
fi

echo "──────────────────────────"
echo "Done. Test it:  hs -c \"claudeNotifyTest()\""
echo "Then start a Claude Code session — you'll get a toast on completion."
