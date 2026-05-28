# cc-notify — records the turn start time so the Stop toast can show duration.
# Wired to Claude Code's UserPromptSubmit hook. Reads the hook JSON from stdin,
# writes the current Unix timestamp to %TEMP%\claude-turn-start-<session_id>.
$ErrorActionPreference = "SilentlyContinue"

$raw = [Console]::In.ReadToEnd()
$sid = "x"
if ($raw) {
    try { $d = $raw | ConvertFrom-Json; if ($d.session_id) { $sid = [string]$d.session_id } } catch { }
}

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$path = Join-Path $env:TEMP "claude-turn-start-$sid"
[System.IO.File]::WriteAllText($path, [string]$now)
