#!/bin/bash
# Claude Code notification dispatcher → Hammerspoon HUD.
# Called by Notification and Stop hooks; reads hook JSON from stdin
# and invokes the `claudeNotify` Lua function inside Hammerspoon
# via the `hs` CLI. If `hs` isn't available, exits silently — no banner.
# Usage: notify.sh <event-type>   where event-type ∈ {notification, stop}

TYPE="${1:-notification}"
INPUT=$(cat)

# Resolve hs CLI: prefer the PATH symlink (added via Hammerspoon → Preferences →
# "Install Command Line Tool"); otherwise fall back to the binary bundled inside
# Hammerspoon.app. If neither exists, exit silently — no banner.
HS_BIN=""
for c in \
  "$(command -v hs 2>/dev/null)" \
  /opt/homebrew/bin/hs \
  /usr/local/bin/hs \
  /Applications/Hammerspoon.app/Contents/Frameworks/hs/hs
do
  if [ -n "$c" ] && [ -x "$c" ]; then HS_BIN="$c"; break; fi
done
[ -z "$HS_BIN" ] && exit 0

extract() {
  printf '%s' "$INPUT" | python3 -c "
import json, sys
try:
    d = json.load(sys.stdin)
    print(d.get('$1', '') or '', end='')
except Exception:
    pass
" 2>/dev/null
}

SID=$(extract session_id)
TRANSCRIPT=$(extract transcript_path)

# Resolve the session title.
#
# CCD harness stores the *user-visible* title (the one you see in the UI and
# can rename) in per-session metadata at:
#   ~/Library/Application Support/Claude/claude-code-sessions/<ws>/<proj>/local_<id>.json
# Each file carries `cliSessionId` (matches $SID) and `title`.
#
# The transcript JSONL also has `ai-title` entries, but these are generated
# once early in the session and not refreshed — they go stale, and they ignore
# user renames. Use CCD metadata as primary; fall back to ai-title only when
# running outside the harness (plain `claude` CLI).
get_session_title() {
  local sid="$1"
  local transcript="$2"
  python3 -c "
import json, sys, os, glob
sid, transcript = sys.argv[1], sys.argv[2]

# 1. CCD harness metadata — authoritative, reflects user renames
ccd_root = os.path.expanduser(
    '~/Library/Application Support/Claude/claude-code-sessions'
)
if sid and os.path.isdir(ccd_root):
    for f in glob.iglob(os.path.join(ccd_root, '**', 'local_*.json'),
                         recursive=True):
        try:
            with open(f) as fp:
                d = json.load(fp)
            if d.get('cliSessionId') == sid:
                t = (d.get('title') or '').strip()
                if t:
                    print(t, end='')
                    sys.exit(0)
        except Exception:
            pass

# 2. Fallback: latest ai-title in transcript (stale but better than nothing)
if transcript and os.path.isfile(transcript):
    latest = ''
    try:
        with open(transcript) as f:
            for line in f:
                try:
                    d = json.loads(line)
                    if d.get('type') == 'ai-title':
                        latest = d.get('aiTitle') or latest
                except Exception:
                    pass
        print(latest, end='')
    except Exception:
        pass
" "$sid" "$transcript" 2>/dev/null
}

TITLE=$(get_session_title "$SID" "$TRANSCRIPT")

# Format seconds into compact "47s" / "1m 12s" / "1h 03m"
format_duration() {
  local s=$1
  if   [ "$s" -lt 60 ]; then printf '%ds' "$s"
  elif [ "$s" -lt 3600 ]; then printf '%dm %02ds' "$((s/60))" "$((s%60))"
  else printf '%dh %02dm' "$((s/3600))" "$(((s%3600)/60))"
  fi
}

# PRIMARY = optional line 1 override (used to inject "готово · 47s" on stop).
# When empty, Hammerspoon falls back to the per-state default label.
PRIMARY=""

if [ "$TYPE" = "stop" ] && [ -n "$SID" ]; then
  START_FILE="/tmp/claude-turn-start-$SID"
  if [ -f "$START_FILE" ]; then
    START=$(cat "$START_FILE" 2>/dev/null)
    if [ -n "$START" ]; then
      NOW=$(date +%s)
      DUR=$((NOW - START))
      if [ "$DUR" -ge 1 ] && [ "$DUR" -lt 86400 ]; then
        PRIMARY="готово · $(format_duration "$DUR")"
      fi
    fi
    rm -f "$START_FILE"
  fi
fi

# Cap length, strip newlines, escape for Lua single-quoted string
clean() {
  printf '%s' "$1" | tr '\n' ' ' | cut -c1-240 \
    | sed -e 's/\\/\\\\/g' -e "s/'/\\\\'/g"
}

PRIMARY_ESC=$(clean "$PRIMARY")
TITLE_ESC=$(clean "$TITLE")
TYPE_ESC=$(clean "$TYPE")

"$HS_BIN" -c "claudeNotify('$TYPE_ESC', '$PRIMARY_ESC', '$TITLE_ESC')" >/dev/null 2>&1
exit 0
