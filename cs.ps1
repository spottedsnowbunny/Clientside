# Clientside command line tool. Changes only show on YOUR screen.
# Usage:  cs display 13x   |   cs app   |   cs help

param(
    [Parameter(Position = 0)][string]$Command = "help",
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "lib.ps1")

$Rest = @($Rest | Where-Object { $_ })
$Arg  = ($Rest -join " ").Trim()

function Done($msg) { Write-Host $msg -ForegroundColor Green }
function Send($request, $msg) {
    $result = Send-Changes $request
    Done $msg
    Write-Host ("  " + (Get-ResultMessage $result)) -ForegroundColor DarkGray
}

$Help = @"

  Clientside: change how your Discord profile looks on YOUR screen only

  cs app                       open the Clientside window
  cs display <name>            change your display name
  cs username <name>           change your @username
  cs color <hex>               name color, e.g. cs color ff66cc
  cs pronouns <text>           change your pronouns
  cs avatar <image url>        change your avatar (GIF links animate)
  cs banner <image url>        change your banner (GIF links animate)
  cs bannercolor <hex>         banner color
  cs theme <hex> <hex>         Nitro profile theme (primary, accent), or: cs theme off
  cs decoration <shop link>    wear any shop decoration (also: effect, nameplate, frame; "off" removes)
  cs copy <user id>            copy someone's look: badges (with hover text), theme, shop items
  cs badge discord <name>      add a real Discord badge, e.g. cs badge discord nitro opal
  cs badge add <url> <text>    add a custom badge from an image link
  cs badge remove <name>       remove a badge
  cs badge clear               remove all badges
  cs badges                    list your badges
  cs show                      show your current changes
  cs reset                     restore default (undo everything)
  cs reload                    refresh the open Discord
  cs repair                    re-patch Discord after a Discord update
  cs update                    get the newest Clientside
  cs uninstall                 remove Clientside and unpatch Discord

  Changes show up instantly in the Discord you have open.
  Inside Discord you can type the same things with a $ instead,
  e.g. `$display 13x` or `$badge discord nitro opal`.

"@

try {
switch ($Command.ToLower()) {
    { $_ -in "display", "displayname", "name" } {
        if (-not $Arg) { throw "Usage: cs display <name>" }
        Send @{ profile = @{ username = $Arg } } "Display name now shows as '$Arg' (only for you)."
    }
    { $_ -in "username", "handle" } {
        if ($Arg) { $msg = "@username now shows as '@$($Arg.TrimStart('@').ToLower())' (only for you)." } else { $msg = "@username is back to your real one." }
        Send @{ handle = $Arg } $msg
    }
    { $_ -in "color", "colour" } {
        if (-not $Arg -or -not (Test-Hex $Arg)) { throw "Usage: cs color ff66cc (6-digit hex)" }
        Send @{ profile = @{ usernameColor = $Arg } } "Name color set."
    }
    "bannercolor" {
        if (-not $Arg -or -not (Test-Hex $Arg)) { throw "Usage: cs bannercolor 5865f2 (6-digit hex)" }
        Send @{ profile = @{ bannerColor = $Arg } } "Banner color set."
    }
    "theme" {
        if ($Arg -match '^(off|none|clear|reset)$') {
            Send @{ themeColors = $null } "Profile theme removed."
        } else {
            if ($Rest.Count -lt 2 -or -not (Test-Hex $Rest[0]) -or -not (Test-Hex $Rest[1])) { throw "Usage: cs theme ff66cc 5865f2   (primary, accent)   or   cs theme off" }
            Send @{ themeColors = @($Rest[0].TrimStart("#"), $Rest[1].TrimStart("#")) } "Profile theme set."
        }
    }
    { $_ -in "decoration", "effect", "nameplate", "frame" } {
        $slot = @{ decoration = "decoration"; effect = "profileEffect"; nameplate = "nameplate"; frame = "profileFrame" }[$_]
        if (-not $Arg) { throw "Usage: cs $_ <Discord Shop link>   or   cs $_ off" }
        $value = $Arg
        if ($Arg -match '^(off|none|clear|reset)$') { $value = "" }
        Send @{ cosmetics = @{ $slot = $value } } "Updated your $($CosmeticSlots[$slot].ToLower())."
    }
    "copy" {
        if ($Arg -notmatch '^\d{17,20}$') { throw "Usage: cs copy <user id>   (Developer Mode on, right-click someone, Copy User ID)" }
        $result = Send-Changes @{ copyLookFrom = @{ userId = $Arg; badges = $true; cosmetics = $true; theme = $true } }
        $summary = $script:LastAckMessage
        if (-not $summary -or $summary -eq "applied") { $summary = "Copied their look." }
        Done $summary
        Write-Host ("  " + (Get-ResultMessage $result)) -ForegroundColor DarkGray
    }
    "pronouns" {
        Send @{ profile = @{ pronouns = $Arg } } "Pronouns updated."
    }
    "avatar" {
        if (-not $Arg -or -not (Test-Url $Arg)) { throw "Usage: cs avatar https://... (direct image link)" }
        Send @{ profile = @{ avatarUrl = $Arg } } "Avatar changed."
    }
    "banner" {
        if (-not $Arg -or -not (Test-Url $Arg)) { throw "Usage: cs banner https://... (direct image link)" }
        Send @{ profile = @{ bannerUrl = $Arg } } "Banner changed."
    }
    "badge" {
        $sub = if ($Rest.Count) { $Rest[0].ToLower() } else { "" }
        $badges = (Get-State).Badges
        switch ($sub) {
            "add" {
                if ($Rest.Count -lt 3) { throw "Usage: cs badge add https://.../icon.png Badge Name" }
                if ($badges.Count -ge $MaxBadges) { throw "You already have $MaxBadges badges. Remove one first." }
                $b = New-Badge $Rest[1] (($Rest[2..($Rest.Count - 1)]) -join " ")
                Send @{ badges = @($badges + $b) } "Added badge '$($b.name)'."
            }
            "discord" {
                $query = (($Rest | Select-Object -Skip 1) -join " ").Trim()
                if (-not $query) {
                    Write-Host ""
                    Get-BadgeCatalog | Group-Object category | ForEach-Object {
                        Write-Host "  $($_.Name)" -ForegroundColor Magenta
                        Write-Host ("    " + (($_.Group | ForEach-Object { $_.id }) -join ", "))
                    }
                    Write-Host ""
                    Write-Host "  Usage: cs badge discord <name or id>    or browse them with pictures: cs app"
                    return
                }
                $hit = Find-CatalogBadge $query
                if (-not $hit) { throw "No Discord badge matches '$query'. Run 'cs badge discord' to see them all." }
                if ($badges.Count -ge $MaxBadges) { throw "You already have $MaxBadges badges. Remove one first." }
                Send @{ badges = @($badges + (New-Badge ("discord:" + $hit.id) $hit.tooltip)) } "Added $($hit.name)."
            }
            "remove" {
                if ($Rest.Count -lt 2) { throw "Usage: cs badge remove <badge name>" }
                $name = (($Rest[1..($Rest.Count - 1)]) -join " ").Trim()
                $kept = @($badges | Where-Object { $_.name -ne $name -and $_.icon -ne "discord:$name" })
                if ($kept.Count -eq $badges.Count) { throw "No badge called '$name'. Run 'cs badges' to see them." }
                Send @{ badges = $kept } "Removed badge '$name'."
            }
            "clear" { Send @{ badges = @() } "All custom badges removed." }
            default { throw "Usage: cs badge discord|add|remove|clear" }
        }
    }
    "badges" {
        $badges = (Get-State).Badges
        if (-not $badges.Count) { Write-Host "No badges yet." } else { $badges | ForEach-Object { Write-Host ("  {0,-34} {1}" -f (Get-BadgeLabel $_), $_.name) } }
    }
    "show" {
        $st = Get-State
        if (-not $st.Id) { throw "Open Discord once (logged in) first." }
        foreach ($k in $ProfileFields.Keys) { Write-Host ("  {0,-20} {1}" -f $ProfileFields[$k], $st.Profile[$k]) }
        Write-Host ("  {0,-20} {1}" -f "@Username", $st.Handle)
        if ($st.ThemePrimary) { Write-Host ("  {0,-20} #{1} / #{2}" -f "Profile theme", $st.ThemePrimary, $st.ThemeAccent) }
        foreach ($k in $CosmeticSlots.Keys) {
            $c = $st.Cosmetics[$k]
            if ($c.Sku -or $c.Name) { Write-Host ("  {0,-20} {1} {2}" -f $CosmeticSlots[$k], $c.Name, $c.Sku) }
        }
        Write-Host ("  {0,-20} {1}" -f "Badges", $st.Badges.Count)
    }
    { $_ -in "reset", "default" } { Send @{ reset = $true } "Restored to default." }
    "reload" { Send @{ reload = $true } "Discord refreshed." }
    "app" {
        Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", "`"$(Join-Path $PSScriptRoot 'app.ps1')`""
    }
    "repair" {
        Invoke-VencordInstaller @("--repair")
        Start-Discord
        Done "Discord re-patched."
    }
    "update" { Invoke-RestMethod $InstallUrl | Invoke-Expression }
    "uninstall" {
        Invoke-VencordInstaller @("--uninstall")
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment", $true)
        try {
            $current = [string]$key.GetValue("Path", "", [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $key.SetValue("Path", (@($current -split ";" | Where-Object { $_ -and $_ -ne $BinDir }) -join ";"), [Microsoft.Win32.RegistryValueKind]::ExpandString)
        } finally { $key.Close() }
        [Environment]::SetEnvironmentVariable("CLIENTSIDE_PATH_REFRESH", "1", "User")
        [Environment]::SetEnvironmentVariable("CLIENTSIDE_PATH_REFRESH", $null, "User")
        foreach ($lnk in (Join-Path ([Environment]::GetFolderPath("Programs")) "Clientside.lnk"),
                         (Join-Path ([Environment]::GetFolderPath("Desktop")) "Clientside.lnk")) {
            Remove-Item $lnk -Force -ErrorAction SilentlyContinue
        }
        Remove-Item $Root -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path $Root) {
            # this command is running from inside that folder, so finish deleting it a moment after it exits
            Start-Process cmd -WindowStyle Hidden -ArgumentList "/c", "ping -n 3 127.0.0.1 >nul & rmdir /s /q `"$Root`""
        }
        Start-Discord
        Done "Clientside removed. Discord is back to normal."
    }
    default { Write-Host $Help }
}
} catch {
    Write-Host ""
    Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
    exit 1
}
