# cc-notify — Windows installer (run in PowerShell). Turnkey:
#   - installs the BurntToast module (per-user) if missing
#   - copies notify.ps1 / turn-start.ps1 -> %USERPROFILE%\.claude\scripts\
#   - copies the mascot toast icons     -> %USERPROFILE%\.claude\assets\
#   - merges the notification hooks into %USERPROFILE%\.claude\settings.json
#     (backed up first; uses absolute resolved paths; idempotent)
#
#   PS> Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#   PS> .\install.ps1
$ErrorActionPreference = "Stop"

$src        = $PSScriptRoot
$claudeDir  = Join-Path $env:USERPROFILE ".claude"
$scriptsDir = Join-Path $claudeDir "scripts"
$assetsDir  = Join-Path $claudeDir "assets"
$settings   = Join-Path $claudeDir "settings.json"
$ts         = Get-Date -Format "yyyyMMdd-HHmmss"

function Say  ($m) { Write-Host "  $m" }
function Warn ($m) { Write-Host "  ! $m" -ForegroundColor Yellow }

Write-Host "cc-notify - Windows install"
Write-Host "---------------------------"

# 1. BurntToast (native Windows toasts)
if (-not (Get-Module -ListAvailable -Name BurntToast)) {
    Warn "BurntToast module not found - installing (CurrentUser)."
    try {
        try { Install-PackageProvider -Name NuGet -Scope CurrentUser -Force | Out-Null } catch { }
        Install-Module -Name BurntToast -Scope CurrentUser -Force -AllowClobber
        Say "BurntToast installed."
    } catch {
        Warn "Could not auto-install BurntToast: $($_.Exception.Message)"
        Warn "Install manually:  Install-Module BurntToast -Scope CurrentUser"
    }
} else {
    Say "BurntToast already present."
}

# 2. Copy scripts + icons
New-Item -ItemType Directory -Force -Path $scriptsDir, $assetsDir | Out-Null
Copy-Item (Join-Path $src "scripts\notify.ps1")     $scriptsDir -Force
Copy-Item (Join-Path $src "scripts\turn-start.ps1") $scriptsDir -Force
Copy-Item (Join-Path $src "assets\*.png")           $assetsDir  -Force
Say "scripts -> $scriptsDir"
Say "icons   -> $assetsDir"

# 3. Merge hooks into settings.json (backup + idempotent), absolute paths
if (Test-Path $settings) { Copy-Item $settings "$settings.bak-$ts" -Force }

$notify    = Join-Path $scriptsDir "notify.ps1"
$turnStart = Join-Path $scriptsDir "turn-start.ps1"
$ps        = 'powershell -NoProfile -ExecutionPolicy Bypass -File'

# Load existing settings (or start empty) and convert to a mutable hashtable tree
function To-Hashtable($obj) {
    if ($obj -is [System.Collections.IDictionary]) {
        $h = @{}; foreach ($k in $obj.Keys) { $h[$k] = To-Hashtable $obj[$k] }; return $h
    } elseif ($obj -is [PSCustomObject]) {
        $h = @{}; foreach ($p in $obj.PSObject.Properties) { $h[$p.Name] = To-Hashtable $p.Value }; return $h
    } elseif ($obj -is [System.Collections.IEnumerable] -and $obj -isnot [string]) {
        return @($obj | ForEach-Object { To-Hashtable $_ })
    } else { return $obj }
}

$root = @{}
if (Test-Path $settings) {
    $txt = Get-Content -Raw -LiteralPath $settings
    if ($txt.Trim()) { $root = To-Hashtable ($txt | ConvertFrom-Json) }
}
if (-not $root.ContainsKey("hooks") -or $root["hooks"] -isnot [hashtable]) { $root["hooks"] = @{} }
$hooks = $root["hooks"]

function Entry($cmd) { @{ hooks = @(@{ type = "command"; command = $cmd }) } }
$desired = @{
    UserPromptSubmit = Entry ("$ps `"$turnStart`"")
    Notification     = Entry ("$ps `"$notify`" notification")
    Stop             = Entry ("$ps `"$notify`" stop")
}

function IsOurs($entry) {
    foreach ($h in @($entry.hooks)) {
        $c = [string]$h.command
        if ($c -match 'notify\.ps1' -or $c -match 'turn-start\.ps1') { return $true }
    }
    return $false
}

foreach ($event in $desired.Keys) {
    $existing = @()
    if ($hooks.ContainsKey($event)) { $existing = @($hooks[$event] | Where-Object { -not (IsOurs $_) }) }
    $hooks[$event] = @($existing + $desired[$event])
}

# Write UTF-8 WITHOUT BOM (Set-Content -Encoding UTF8 on PS 5.1 adds a BOM that
# some JSON parsers reject).
$json = $root | ConvertTo-Json -Depth 20
[System.IO.File]::WriteAllText($settings, $json, (New-Object System.Text.UTF8Encoding($false)))
Say "hooks merged -> $settings"

Write-Host "---------------------------"
Write-Host "Done. Test the toast:"
Write-Host "  powershell -NoProfile -File `"$notify`" stop"
Write-Host "Then run a Claude Code session - you'll get a toast on completion."
