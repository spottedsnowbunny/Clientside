# Shared helpers for the Clientside app (app.ps1) and command (cs.ps1).
# Works in Windows PowerShell 5.1 and PowerShell 7.

# Windows PowerShell 5.1 bug: without this, arrays can be saved as {"value":[...],"Count":n}
Remove-TypeData System.Array -ErrorAction SilentlyContinue

$InstallUrl   = "https://raw.githubusercontent.com/spottedsnowbunny/Clientside/main/install.ps1"
$Root         = Join-Path $env:LOCALAPPDATA "Clientside"
$VencordDir   = Join-Path $Root "Vencord"
$BinDir       = Join-Path $Root "bin"
$SettingsDir  = Join-Path $env:APPDATA "Vencord\settings"
$SettingsFile = Join-Path $SettingsDir "settings.json"
$BridgeDir    = Join-Path $Root "bridge"
# The plugin's own copy of your look + your account ID (doesn't depend on Vencord's settings file)
$StateFile    = Join-Path $BridgeDir "state.json"

# Fields stored in Vencord's EditUsers plugin, and what the app calls them
$ProfileFields = [ordered]@{
    username      = "Display Name"
    usernameColor = "Name Color"
    pronouns      = "Pronouns"
    avatarUrl     = "Avatar (image link)"
    bannerUrl     = "Banner (image link)"
    bannerColor   = "Banner Color"
}

# Nitro shop cosmetics, as EditUsers names them
$CosmeticSlots = [ordered]@{
    decoration    = "Decoration"
    profileEffect = "Profile Effect"
    nameplate     = "Nameplate"
    profileFrame  = "Profile Frame"
}

# ---------- settings.json ----------
function Read-Settings {
    if (Test-Path $SettingsFile) {
        $raw = [IO.File]::ReadAllText($SettingsFile)
        if ($raw.Trim()) { return $raw | ConvertFrom-Json }
    }
    return [pscustomobject]@{}
}

function Save-Settings($obj) {
    New-Item -ItemType Directory -Force -Path $SettingsDir | Out-Null
    if (Test-Path $SettingsFile) { Copy-Item $SettingsFile "$SettingsFile.bak" -Force }
    $json = $obj | ConvertTo-Json -Depth 100
    # Vencord can't read a UTF-8 BOM, so write without one
    [IO.File]::WriteAllText($SettingsFile, $json, (New-Object Text.UTF8Encoding $false))
}

# Gets $obj.$name, creating it as an empty object if it doesn't exist
function Get-Child($obj, [string]$name) {
    $prop = $obj.PSObject.Properties[$name]
    if (-not $prop -or $null -eq $prop.Value) {
        $obj | Add-Member -NotePropertyName $name -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    return $obj.$name
}

function Set-Prop($obj, [string]$name, $value) {
    $obj | Add-Member -NotePropertyName $name -NotePropertyValue $value -Force
}

# ---------- Discord ----------
$Branches = @(
    @{ Proc = "Discord";       Folder = "Discord";       Exe = "Discord.exe" },
    @{ Proc = "DiscordPTB";    Folder = "DiscordPTB";    Exe = "DiscordPTB.exe" },
    @{ Proc = "DiscordCanary"; Folder = "DiscordCanary"; Exe = "DiscordCanary.exe" }
)
$script:WasRunning = @()

function Stop-Discord {
    $script:WasRunning = @()
    foreach ($b in $Branches) {
        $p = Get-Process -Name $b.Proc -ErrorAction SilentlyContinue
        if ($p) {
            $script:WasRunning += $b
            $p | Stop-Process -Force
        }
    }
    if ($script:WasRunning.Count) { Start-Sleep -Seconds 2 }
}

# The Discord versions installed on this PC (stable first, then PTB, then Canary)
function Get-InstalledBranches {
    return @($Branches | Where-Object { Test-Path (Join-Path $env:LOCALAPPDATA "$($_.Folder)\Update.exe") })
}

function Start-Discord {
    $toStart = $script:WasRunning
    if (-not $toStart -or -not $toStart.Count) { $toStart = @(Get-InstalledBranches | Select-Object -First 1) }
    foreach ($b in $toStart) {
        $updater = Join-Path $env:LOCALAPPDATA "$($b.Folder)\Update.exe"
        if (Test-Path $updater) {
            Start-Process $updater -ArgumentList "--processStart", $b.Exe
        }
    }
}

function Invoke-VencordInstaller([string[]]$flags) {
    if (-not (Test-Path $VencordDir)) { throw "Clientside isn't installed. Run the install line first." }
    Stop-Discord
    Push-Location $VencordDir
    try {
        # '--' is quoted so PowerShell passes it through instead of eating it
        & node scripts/runInstaller.mjs '--' @flags --branch auto
    } finally { Pop-Location }
}

# ---------- reading your current look ----------
function Read-BridgeState {
    if (-not (Test-Path $StateFile)) { return $null }
    try {
        $raw = [IO.File]::ReadAllText($StateFile)
        if ($raw.Trim()) { return $raw | ConvertFrom-Json }
    } catch { }
    return $null
}

function Get-MyId($settings) {
    $bs = Read-BridgeState
    if ($bs -and $bs.myId) { return [string]$bs.myId }
    $cs = Get-Child (Get-Child $settings "plugins") "Clientside"
    if (-not $cs.myId) {
        throw "Clientside doesn't know your account yet. Open Discord once (logged in), then try again."
    }
    return [string]$cs.myId
}

# Copies one EditUsers-style override (display name, colors, cosmetics...) into a Get-State result
function Add-OverrideToState($state, $override) {
    if (-not $override) { return }
    foreach ($k in $ProfileFields.Keys) {
        $v = $override.PSObject.Properties[$k]
        if ($v -and $null -ne $v.Value) { $state.Profile[$k] = [string]$v.Value }
    }
    $f = $override.PSObject.Properties["flags"]
    if ($f) { $state.OverrideRoleColor = (([int]$f.Value) -band 64) -ne 0 }
    foreach ($k in $CosmeticSlots.Keys) {
        $c = $override.PSObject.Properties[$k]
        if (-not $c -or -not $c.Value) { continue }
        if ($c.Value -is [string]) {
            $state.Cosmetics[$k] = @{ Sku = ""; Name = "(copied)" }
        } else {
            $state.Cosmetics[$k] = @{ Sku = [string]$c.Value.skuId; Name = [string]$c.Value.name }
        }
    }
}

# Returns @{ Id; Profile = @{field = value}; Handle; Badges; OverrideRoleColor; ThemePrimary; ThemeAccent; Cosmetics }
# Reads the plugin's own state file first, and Vencord's settings file only if that doesn't exist yet.
function Get-State {
    $state = @{
        Id           = ""
        Profile      = @{}
        Handle       = ""
        OverrideRoleColor = $false
        Badges       = @()
        ThemePrimary = ""
        ThemeAccent  = ""
        Cosmetics    = @{}   # slot -> @{ Sku = "..."; Name = "..." }
    }
    foreach ($k in $ProfileFields.Keys) { $state.Profile[$k] = "" }
    foreach ($k in $CosmeticSlots.Keys) { $state.Cosmetics[$k] = @{ Sku = ""; Name = "" } }

    $bs = Read-BridgeState
    if ($bs -and $bs.myId) {
        $state.Id = [string]$bs.myId
        $state.Handle = [string]$bs.handle
        $state.Badges = @($bs.badges | Where-Object { $_ })
        $theme = @($bs.themeColors | Where-Object { $null -ne $_ })
        Add-OverrideToState $state $bs.override
    } else {
        $s = Read-Settings
        $plugins = Get-Child $s "plugins"
        $cs = Get-Child $plugins "Clientside"
        $state.Id = [string]$cs.myId
        $state.Handle = [string]$cs.handle
        $state.Badges = @($cs.badges | Where-Object { $_ })
        $theme = @($cs.themeColors | Where-Object { $null -ne $_ })
        if ($state.Id) {
            $me = (Get-Child (Get-Child $plugins "EditUsers") "users").PSObject.Properties[$state.Id]
            if ($me) { Add-OverrideToState $state $me.Value }
        }
    }

    if ($theme.Count -eq 2) {
        $state.ThemePrimary = "{0:x6}" -f [int]$theme[0]
        $state.ThemeAccent  = "{0:x6}" -f [int]$theme[1]
    }
    return $state
}

# ---------- saving changes ----------

function Test-DiscordRunning {
    foreach ($b in $Branches) {
        if (Get-Process -Name $b.Proc -ErrorAction SilentlyContinue) { return $true }
    }
    return $false
}

# Writes a request straight into Vencord's settings.json. Only safe while Discord is CLOSED,
# otherwise Discord overwrites the file with its own copy.
function Write-ChangesToSettings([hashtable]$Request) {
    $s = Read-Settings
    $id = Get-MyId $s
    $plugins = Get-Child $s "plugins"
    $editUsers = Get-Child $plugins "EditUsers"
    $cs = Get-Child $plugins "Clientside"
    Set-Prop $editUsers "enabled" $true
    Set-Prop $cs "enabled" $true
    $users = Get-Child $editUsers "users"

    if ($Request.reset) {
        $users.PSObject.Properties.Remove($id)
        Set-Prop $cs "badges" @()
        Set-Prop $cs "handle" ""
        Set-Prop $cs "themeColors" $null
    } else {
        $me = Get-Child $users $id
        if ($Request.ContainsKey("profile")) {
            foreach ($k in $Request.profile.Keys) {
                $v = ([string]$Request.profile[$k]).Trim()
                if ($k -like "*Color") { $v = $v.TrimStart("#").ToLower() }
                if ($v) { Set-Prop $me $k $v } else { $me.PSObject.Properties.Remove($k) }
            }
        }
        if ($Request.ContainsKey("overrideRoleColor")) {
            $flags = 0
            if ($me.PSObject.Properties["flags"]) { $flags = [int]$me.flags }
            if ($Request.overrideRoleColor) { $flags = $flags -bor 64 } else { $flags = $flags -band (-bnot 64) }
            if ($flags) { Set-Prop $me "flags" $flags } else { $me.PSObject.Properties.Remove("flags") }
        }
        if (-not @($me.PSObject.Properties).Count) { $users.PSObject.Properties.Remove($id) }

        if ($Request.ContainsKey("cosmetics")) {
            foreach ($k in $Request.cosmetics.Keys) {
                # removing works offline; adding a shop item needs Discord running to look it up
                if (-not ([string]$Request.cosmetics[$k]).Trim()) { $me.PSObject.Properties.Remove($k) }
                else { $script:SkippedShop = $true }
            }
            if (-not @($me.PSObject.Properties).Count) { $users.PSObject.Properties.Remove($id) }
        }
        if ($Request.copyCosmeticsFrom -or $Request.copyLookFrom) { $script:SkippedShop = $true }
        if ($Request.ContainsKey("themeColors")) {
            if ($null -eq $Request.themeColors) {
                Set-Prop $cs "themeColors" $null
            } else {
                $p = [Convert]::ToInt32(([string]$Request.themeColors[0]).TrimStart("#"), 16)
                $a = [Convert]::ToInt32(([string]$Request.themeColors[1]).TrimStart("#"), 16)
                Set-Prop $cs "themeColors" @($p, $a)
            }
        }
        if ($Request.ContainsKey("handle")) {
            $handle = ([string]$Request.handle).Trim().TrimStart("@").ToLower()
            Set-Prop $cs "handle" $handle
        }
        if ($Request.ContainsKey("badges")) { Set-Prop $cs "badges" @($Request.badges | Where-Object { $_ }) }
    }

    Save-Settings $s
}

# Sends changes to Discord.
# -Request keys (all optional):
#     profile = @{ username = "13x"; usernameColor = "ff66cc"; avatarUrl = "https://...gif"; ... }   ("" clears a field)
#     handle = "13x"   badges = @(...)   overrideRoleColor = $true
#     themeColors = @("ff66cc", "5865f2")  ($null turns the theme off)
#     cosmetics = @{ decoration = "<shop link>"; profileEffect = "" }   ("" removes it)
#     copyCosmeticsFrom = "<user id>"
#     copyLookFrom = @{ userId = "<user id>"; badges = $true; cosmetics = $true; theme = $true }
#     reset = $true    (restore default)      reload = $true   (just refresh Discord)
# -OnWait runs while waiting for Discord, so a window can stay responsive.
#
# Returns:
#   "live"       Discord was open and applied it instantly
#   "opened"     Discord was closed, so it was opened and applied it once it loaded
#   "restarted"  Discord didn't answer (25s, or 90s while starting), so it was closed, saved and reopened
function Send-Changes([hashtable]$Request, [scriptblock]$OnWait) {
    if (-not $Request.reload) { $null = Get-MyId (Read-Settings) }  # fail early, before touching Discord

    $Request.id = [guid]::NewGuid().ToString()
    $script:SkippedShop = $false
    $script:LastAckMessage = ""   # what Discord said back, e.g. "Copied their 3 badges + profile theme."
    $running = Test-DiscordRunning

    if (-not $running -and $Request.reload) {
        $script:WasRunning = @()
        Start-Discord
        return "opened"
    }

    # Hand the changes to the plugin inside Discord. Write to a temp file, then rename,
    # so Discord never reads a half-written file.
    New-Item -ItemType Directory -Force -Path $BridgeDir | Out-Null
    $pending = Join-Path $BridgeDir "pending.json"
    $applied = Join-Path $BridgeDir "applied.json"
    Remove-Item $applied -Force -ErrorAction SilentlyContinue
    $json = $Request | ConvertTo-Json -Depth 10 -Compress
    [IO.File]::WriteAllText("$pending.tmp", $json, (New-Object Text.UTF8Encoding $false))
    Move-Item "$pending.tmp" $pending -Force

    if (-not $running) {
        # the plugin picks the file up once Discord has loaded and connected
        $script:WasRunning = @()
        Start-Discord
    }

    $seconds = 25
    if (-not $running) { $seconds = 90 }
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 200
        if ($OnWait) { & $OnWait }
        if (-not (Test-Path $applied)) { continue }

        $ack = $null
        try { $ack = [IO.File]::ReadAllText($applied) | ConvertFrom-Json } catch { }
        if ($ack -and $ack.id -eq $Request.id) {
            if (-not $ack.ok) { throw "Discord couldn't apply that: $($ack.message)" }
            $script:LastAckMessage = [string]$ack.message
            if ($running) { return "live" }
            return "opened"
        }
    }

    # No answer: the mod isn't active (e.g. a Discord update removed it) or Discord is stuck.
    Remove-Item $pending -Force -ErrorAction SilentlyContinue
    Stop-Discord
    if (-not $Request.reload) { Write-ChangesToSettings $Request }
    Start-Discord
    return "restarted"
}

function Get-ResultMessage([string]$result) {
    $msg = switch ($result) {
        "live"      { "Applied! Your open Discord updated instantly." }
        "opened"    { "Opened Discord and applied your changes." }
        "restarted" { "Discord didn't answer, so it was restarted with your changes. If nothing changed, click Repair Discord." }
        default     { "Done." }
    }
    if ($result -eq "restarted" -and $script:SkippedShop) {
        $msg += " Shop items need the mod running, so apply those again after repairing."
    }
    return $msg
}

$MaxBadges = 25

function New-Badge([string]$icon, [string]$name) {
    $name = $name.Trim()
    if ($name.Length -gt 60) { $name = $name.Substring(0, 60) }
    return [pscustomobject]@{ icon = $icon.Trim(); name = $name }
}

# ---------- Discord badge catalog ----------
$BadgeDir = Join-Path $PSScriptRoot "badges"
$script:CatalogCache = $null

# Every Discord badge Clientside knows: id, name, category, earned, tooltip, file
function Get-BadgeCatalog {
    if ($null -eq $script:CatalogCache) {
        $file = Join-Path $BadgeDir "catalog.json"
        if (-not (Test-Path $file)) { throw "The badge catalog is missing. Run 'cs update' to reinstall it." }
        $parsed = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) | ConvertFrom-Json
        # PowerShell 5.1 hands back a JSON list as ONE object; piping the variable splits it into badges
        $script:CatalogCache = @($parsed | ForEach-Object { $_ })
    }
    return $script:CatalogCache
}

function Get-CatalogBadge([string]$id) {
    return (Get-BadgeCatalog | Where-Object { $_.id -eq $id } | Select-Object -First 1)
}

# "nitro opal", "boost 9", "sapling", "Account Age: Sapling" -> catalog entry (same rules as the plugin)
function Find-CatalogBadge([string]$query) {
    $norm = { param($t) (($t.ToLower() -replace '[^a-z0-9]+', ' ').Trim()) }
    $q = & $norm $query
    if (-not $q) { return $null }
    $all = Get-BadgeCatalog
    foreach ($test in
        { param($b) (& $norm $b.id) -eq $q },
        { param($b) (& $norm $b.name) -eq $q },
        { param($b) (& $norm $b.id).StartsWith($q) -or (& $norm $b.name).StartsWith($q) },
        { param($b) (& $norm $b.id).Contains($q) -or (& $norm $b.name).Contains($q) }) {
        $hit = $all | Where-Object { & $test $_ } | Select-Object -First 1
        if ($hit) { return $hit }
    }
    return $null
}

# What to call a saved badge in lists
function Get-BadgeLabel($badge) {
    if ($badge.icon -like "discord:*") {
        try {
            $entry = Get-CatalogBadge $badge.icon.Substring(8)
            if ($entry) { return $entry.name }
        } catch { }
    }
    return [string]$badge.icon
}

function Test-Hex([string]$v) { return (-not $v) -or ($v.TrimStart("#") -match '^[0-9a-fA-F]{6}$') }
function Test-Url([string]$v) { return (-not $v) -or ($v -match '^https?://\S+$') }
