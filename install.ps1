# Clientside installer
# Run in PowerShell:
#   irm https://raw.githubusercontent.com/spottedsnowbunny/Clientside/main/install.ps1 | iex
#
# What it does:
#   1. Installs Git and Node.js with winget if you don't have them
#   2. Downloads Vencord (open-source Discord client mod) and the Clientside plugin
#   3. Builds them and patches your Discord desktop app
#   4. Adds the Clientside app (Start Menu + desktop) and the `cs` command
# Everything goes in %LOCALAPPDATA%\Clientside. Undo it all with:  cs uninstall

& {
$ErrorActionPreference = "Stop"
# lets npm/pnpm run in this window only; ignored if your PC has a school/work policy
try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force } catch {}

$RepoUrl     = "https://github.com/spottedsnowbunny/Clientside.git"
$VencordUrl  = "https://github.com/Vendicated/Vencord.git"
$Root        = Join-Path $env:LOCALAPPDATA "Clientside"
$RepoDir     = Join-Path $Root "repo"
$VencordDir  = Join-Path $Root "Vencord"
$BinDir      = Join-Path $Root "bin"

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Magenta }
function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (exit code $LASTEXITCODE). Scroll up to see why." } }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
}

function Need-App($cmd, $wingetId, $label) {
    if (Get-Command $cmd -ErrorAction SilentlyContinue) { return }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "$label is missing and winget isn't available. Install $label yourself, then run the install line again."
    }
    Step "Installing $label"
    winget install --id $wingetId -e --silent --accept-package-agreements --accept-source-agreements
    Refresh-Path
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        throw "$label was installed but this window can't see it yet. Open a NEW PowerShell window and run the install line again."
    }
}

function Sync-Repo($url, $dir) {
    if (Test-Path (Join-Path $dir ".git")) {
        git -C $dir fetch -q origin; Check "git fetch"
        git -C $dir reset -q --hard origin/main; Check "git reset"
    } else {
        if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
        git clone -q --depth 1 $url $dir; Check "git clone $url"
    }
}

# Adds/removes a folder on your user PATH without turning %VARIABLES% into fixed paths
function Set-UserPathEntry([string]$folder, [bool]$add) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment", $true)
    try {
        $current = [string]$key.GetValue("Path", "", [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $parts = @($current -split ";" | Where-Object { $_ -and $_ -ne $folder })
        if ($add) { $parts += $folder }
        $key.SetValue("Path", ($parts -join ";"), [Microsoft.Win32.RegistryValueKind]::ExpandString)
    } finally { $key.Close() }
    # tell Windows (and new terminals) that PATH changed
    [Environment]::SetEnvironmentVariable("CLIENTSIDE_PATH_REFRESH", "1", "User")
    [Environment]::SetEnvironmentVariable("CLIENTSIDE_PATH_REFRESH", $null, "User")
}

function Stop-Discord {
    $found = $false
    foreach ($name in "Discord", "DiscordPTB", "DiscordCanary") {
        $p = Get-Process -Name $name -ErrorAction SilentlyContinue
        if ($p) { $p | Stop-Process -Force; $found = $true }
    }
    if ($found) { Start-Sleep -Seconds 2 }
}

try {
    Write-Host ""
    Write-Host "  Clientside installer" -ForegroundColor Magenta
    Write-Host "  Client-side only: nobody else sees your changes." -ForegroundColor DarkGray

    # ---- 1. tools ----
    Step "Checking for Git and Node.js"
    Need-App "git" "Git.Git" "Git"
    Need-App "node" "OpenJS.NodeJS.LTS" "Node.js"

    $nodeMajor = [int]((node -v).TrimStart("v").Split(".")[0])
    if ($nodeMajor -lt 22) {
        Step "Updating Node.js (Vencord needs v22 or newer, you have v$nodeMajor)"
        winget upgrade --id OpenJS.NodeJS.LTS -e --silent --accept-package-agreements --accept-source-agreements
        Refresh-Path
        $nodeMajor = [int]((node -v).TrimStart("v").Split(".")[0])
        if ($nodeMajor -lt 22) { throw "Node.js is still v$nodeMajor. Install the latest LTS from nodejs.org, then run this again." }
    }

    $discordFolders = "Discord", "DiscordPTB", "DiscordCanary" | Where-Object { Test-Path (Join-Path $env:LOCALAPPDATA "$_\Update.exe") }
    if (-not $discordFolders) {
        throw "The Discord desktop app isn't installed. Install it from discord.com/download, open it once, then run this again."
    }

    # ---- 2. download ----
    New-Item -ItemType Directory -Force -Path $Root, $BinDir | Out-Null

    Step "Downloading Clientside"
    Sync-Repo $RepoUrl $RepoDir

    Step "Downloading Vencord"
    Sync-Repo $VencordUrl $VencordDir

    $pluginDir = Join-Path $VencordDir "src\userplugins\clientside"
    New-Item -ItemType Directory -Force -Path $pluginDir | Out-Null
    Copy-Item (Join-Path $RepoDir "plugin\*") $pluginDir -Recurse -Force

    # ---- 3. build ----
    Push-Location $VencordDir
    try {
        # e.g. "pnpm@12.15.0" (sometimes with a "+sha512..." suffix, which npm doesn't understand)
        $pnpmWanted = ((Get-Content "package.json" -Raw | ConvertFrom-Json).packageManager) -replace '\+.*$', ''
        if ($pnpmWanted -notmatch '^pnpm@') { $pnpmWanted = "pnpm" }
        $pnpmHave = $null
        if (Get-Command pnpm -ErrorAction SilentlyContinue) { $pnpmHave = "pnpm@" + ((pnpm -v) | Select-Object -Last 1) }
        if ($pnpmHave -ne $pnpmWanted) {
            Step "Installing $pnpmWanted"
            npm install -g $pnpmWanted; Check "npm install pnpm"
            Refresh-Path
        }

        Step "Installing Vencord's packages (first time takes a minute)"
        pnpm install --frozen-lockfile; Check "pnpm install"

        Step "Building"
        pnpm build; Check "pnpm build"

        # ---- 4. patch Discord ----
        Step "Patching Discord"
        Stop-Discord
        # '--' is quoted so PowerShell passes it through instead of eating it
        node scripts/runInstaller.mjs '--' --install --branch auto
    } finally {
        Pop-Location
    }

    # ---- 5. turn the plugins on ----
    # Nothing to do: Clientside turns itself on by default, and turns on EditUsers (which it needs).
    # (Not touching Vencord's settings file here keeps it safe from PowerShell 7 rewriting it.)

    # ---- 6. the `cs` command ----
    Step "Installing the Clientside app and the 'cs' command"
    foreach ($f in "lib.ps1", "app.ps1", "clientside.ico") {
        Copy-Item (Join-Path $RepoDir $f) (Join-Path $BinDir $f) -Force
    }
    # The command script must NOT be called cs.ps1: in PowerShell, typing "cs" would run cs.ps1
    # directly, which Windows blocks by default ("running scripts is disabled"). Named like this,
    # "cs" always runs cs.cmd, which starts it with the block turned off for that one run.
    Copy-Item (Join-Path $RepoDir "cs.ps1") (Join-Path $BinDir "clientside-cli.ps1") -Force
    Remove-Item (Join-Path $BinDir "cs.ps1") -Force -ErrorAction SilentlyContinue
    # Discord badge pictures + catalog for the badge picker
    $badgeSrc = Join-Path $RepoDir "badges"
    $badgeDst = Join-Path $BinDir "badges"
    Remove-Item $badgeDst -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $badgeDst) {
        Copy-Item (Join-Path $badgeSrc "*") $badgeDst -Recurse -Force
    } else {
        Copy-Item $badgeSrc $badgeDst -Recurse -Force
    }
    $shim = "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0clientside-cli.ps1`" %*`r`n"
    [IO.File]::WriteAllText((Join-Path $BinDir "cs.cmd"), $shim, (New-Object Text.ASCIIEncoding))

    Set-UserPathEntry $BinDir $true
    Refresh-Path

    # Start Menu + desktop shortcuts for the app
    $psExe = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
    $appScript = Join-Path $BinDir "app.ps1"
    $shell = New-Object -ComObject WScript.Shell
    foreach ($dir in [Environment]::GetFolderPath("Programs"), [Environment]::GetFolderPath("Desktop")) {
        $lnk = $shell.CreateShortcut((Join-Path $dir "Clientside.lnk"))
        $lnk.TargetPath = $psExe
        $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$appScript`""
        $lnk.WorkingDirectory = $BinDir
        $lnk.IconLocation = (Join-Path $BinDir "clientside.ico") + ",0"
        $lnk.Description = "Change how your Discord profile looks on your screen"
        $lnk.Save()
    }

    # ---- done ----
    Step "Opening Discord"
    $first = @($discordFolders)[0]
    Start-Process (Join-Path $env:LOCALAPPDATA "$first\Update.exe") -ArgumentList "--processStart", "$first.exe"
    Start-Process $psExe -WindowStyle Hidden -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", "`"$appScript`""

    Write-Host ""
    Write-Host "  Done! The Clientside app is opening." -ForegroundColor Green
    Write-Host "    Open it any time from the Start Menu or your desktop (Clientside)."
    Write-Host "    In Discord you can also type:   `$display 13x     (it won't actually send)"
    Write-Host "    Or in a new terminal:           cs display 13x"
    Write-Host "    See every command:              `$cshelp  in Discord, or  cs help"
    Write-Host ""
} catch {
    Write-Host ""
    Write-Host "  Install failed: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host ""
}
}
