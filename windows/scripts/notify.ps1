# cc-notify — Windows notification dispatcher → native toast (BurntToast).
# Called by Claude Code's Notification and Stop hooks. Reads the hook JSON from
# stdin and shows a toast with the Claude Code mascot icon, mirroring the macOS
# Hammerspoon HUD (same labels, same "done · 47s" duration line).
#
# If the BurntToast module isn't installed, it exits silently — no toast, no error
# (run install.ps1, which installs BurntToast for you).
#
# Usage:  notify.ps1 <event-type>   where event-type is one of: notification | stop | error
[CmdletBinding()]
param([string]$Type = "notification")

$ErrorActionPreference = "SilentlyContinue"

# ===== Per-state labels (RU) + icon. Edit the labels to taste. =====
$States = @{
    notification = @{ Label = "нужно действие"; Icon = "claudecode-salmon.png" }
    stop         = @{ Label = "готово";          Icon = "claudecode-good.png"   }
    error        = @{ Label = "упал";            Icon = "claudecode-error.png"  }
}
$cfg = $States[$Type]; if (-not $cfg) { $cfg = $States["notification"] }

# ===== Read hook JSON from stdin =====
$raw = [Console]::In.ReadToEnd()
$data = $null
if ($raw) { try { $data = $raw | ConvertFrom-Json } catch { $data = $null } }
$sid        = if ($data) { [string]$data.session_id }      else { "" }
$transcript = if ($data) { [string]$data.transcript_path } else { "" }

# ===== Resolve the user-visible session title =====
# 1) Claude desktop session metadata (authoritative — reflects renames):
#    %APPDATA%\Claude\claude-code-sessions\**\local_*.json  (cliSessionId == sid -> title)
# 2) Fallback: latest "ai-title" entry in the transcript JSONL.
function Get-SessionTitle([string]$sid, [string]$transcript) {
    if ($sid) {
        $ccdRoot = Join-Path $env:APPDATA "Claude\claude-code-sessions"
        if (Test-Path $ccdRoot) {
            $files = Get-ChildItem -Path $ccdRoot -Recurse -Filter "local_*.json" -File -ErrorAction SilentlyContinue
            foreach ($f in $files) {
                try {
                    $d = Get-Content -Raw -LiteralPath $f.FullName | ConvertFrom-Json
                    if ($d.cliSessionId -eq $sid -and $d.title) {
                        return ([string]$d.title).Trim()
                    }
                } catch { }
            }
        }
    }
    if ($transcript -and (Test-Path -LiteralPath $transcript)) {
        $latest = ""
        foreach ($line in [System.IO.File]::ReadLines($transcript)) {
            try {
                $d = $line | ConvertFrom-Json
                if ($d.type -eq "ai-title" -and $d.aiTitle) { $latest = [string]$d.aiTitle }
            } catch { }
        }
        return $latest
    }
    return ""
}
$title = Get-SessionTitle $sid $transcript

# ===== Turn duration ("готово · 47s") on stop =====
function Format-Duration([int]$s) {
    if ($s -lt 60) { return "${s}s" }
    elseif ($s -lt 3600) {
        return ('{0}m {1:D2}s' -f [int]($s / 60), ($s % 60))
    } else {
        return ('{0}h {1:D2}m' -f [int]($s / 3600), [int](($s % 3600) / 60))
    }
}

$primary = ""
if ($Type -eq "stop" -and $sid) {
    $startFile = Join-Path $env:TEMP "claude-turn-start-$sid"
    if (Test-Path -LiteralPath $startFile) {
        $start = (Get-Content -Raw -LiteralPath $startFile).Trim()
        if ($start -match '^\d+$') {
            $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $dur = [int]($now - [int64]$start)
            if ($dur -ge 1 -and $dur -lt 86400) { $primary = "готово · " + (Format-Duration $dur) }
        }
        Remove-Item -LiteralPath $startFile -ErrorAction SilentlyContinue
    }
}

$line1 = if ($primary) { $primary } else { $cfg.Label }
$line2 = $title

# ===== Show the toast =====
if (-not (Get-Module -ListAvailable -Name BurntToast)) { exit 0 }
Import-Module BurntToast -ErrorAction SilentlyContinue
if (-not (Get-Command New-BurntToastNotification -ErrorAction SilentlyContinue)) { exit 0 }

$iconPath = Join-Path (Split-Path -Parent $PSScriptRoot) "assets\$($cfg.Icon)"

$text = if ($line2) { @($line1, $line2) } else { @($line1) }
if (Test-Path -LiteralPath $iconPath) {
    New-BurntToastNotification -Text $text -AppLogo $iconPath -ErrorAction SilentlyContinue
} else {
    New-BurntToastNotification -Text $text -ErrorAction SilentlyContinue
}
exit 0
