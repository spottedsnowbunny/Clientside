# Clientside window app. Opened from the Start Menu / desktop shortcut, or with `cs app`.
# Changes only show on YOUR screen.

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # PowerShell 5's download progress bar makes downloads crawl
. (Join-Path $PSScriptRoot "lib.ps1")

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
# image previews download over https
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

# ---------- look ----------
$ColBg      = [System.Drawing.Color]::FromArgb(49, 51, 56)    # Discord dark grey
$ColPanel   = [System.Drawing.Color]::FromArgb(30, 31, 34)
$ColText    = [System.Drawing.Color]::FromArgb(242, 243, 245)
$ColMuted   = [System.Drawing.Color]::FromArgb(181, 186, 193)
$ColBlurple = [System.Drawing.Color]::FromArgb(88, 101, 242)
$ColRed     = [System.Drawing.Color]::FromArgb(218, 55, 60)
$ColGreen   = [System.Drawing.Color]::FromArgb(35, 165, 90)
$ColButton  = [System.Drawing.Color]::FromArgb(78, 80, 88)
$FontMain   = New-Object System.Drawing.Font("Segoe UI", 10)
$FontBold   = New-Object System.Drawing.Font("Segoe UI Semibold", 10)
$FontTitle  = New-Object System.Drawing.Font("Segoe UI Semibold", 18)

$form = New-Object System.Windows.Forms.Form
$form.Text = "Clientside"
$form.ClientSize = New-Object System.Drawing.Size(540, 784)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false
$form.BackColor = $ColBg
$form.ForeColor = $ColText
$form.Font = $FontMain
$iconPath = Join-Path $PSScriptRoot "clientside.ico"
if (Test-Path $iconPath) { $form.Icon = New-Object System.Drawing.Icon($iconPath) }

# Controls are added to whatever $script:Parent is: the window, or one of the tab pages.
$script:Parent = $form

# Loads a picture without locking the file (so updates can replace it while the app is open)
function Load-Image([string]$path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    return [System.Drawing.Image]::FromStream((New-Object IO.MemoryStream(,$bytes)))
}

function Add-Label([string]$text, [int]$x, [int]$y, $font = $FontMain, $color = $ColText, [int]$w = 170) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Font = $font; $l.ForeColor = $color
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, 24)
    $script:Parent.Controls.Add($l); return $l
}

function Add-Box([int]$x, [int]$y, [int]$w) {
    $t = New-Object System.Windows.Forms.TextBox
    $t.Location = New-Object System.Drawing.Point($x, $y)
    $t.Size = New-Object System.Drawing.Size($w, 26)
    $t.BackColor = $ColPanel; $t.ForeColor = $ColText; $t.BorderStyle = "FixedSingle"
    $script:Parent.Controls.Add($t); return $t
}

function Add-Button([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $back) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = "Flat"; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $back; $b.ForeColor = [System.Drawing.Color]::White
    $b.Font = $FontBold; $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $script:Parent.Controls.Add($b); return $b
}

function Add-ColorPicker($box, [int]$x, [int]$y) {
    $btn = Add-Button "Pick" $x $y 60 26 $ColButton
    $btn.Add_Click({
        $dlg = New-Object System.Windows.Forms.ColorDialog
        $dlg.FullOpen = $true
        if ($dlg.ShowDialog() -eq "OK") {
            $box.Text = "{0:x2}{1:x2}{2:x2}" -f $dlg.Color.R, $dlg.Color.G, $dlg.Color.B
        }
    }.GetNewClosure())
}

function New-Page {
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = New-Object System.Drawing.Point(0, 148)
    $p.Size = New-Object System.Drawing.Size(540, 544)
    $p.BackColor = $ColBg
    $form.Controls.Add($p)
    return $p
}

# ---------- header ----------
Add-Label "Clientside" 20 14 $FontTitle $ColText 300 | ForEach-Object { $_.Height = 40 } | Out-Null
$btnApply = Add-Button "Apply" 410 18 110 36 $ColBlurple
Add-Label "Only you can see these changes. Leave a box empty to keep your real one." 22 56 $FontMain $ColMuted 500 | Out-Null
$warn = Add-Label "" 22 80 $FontBold $ColRed 500

# ---------- tabs ----------
$pages = [ordered]@{}
$tabButtons = @{}
$tabX = 20
foreach ($name in "Profile", "Nitro Looks", "Badges") {
    $tabButtons[$name] = Add-Button $name $tabX 108 130 32 $ColButton
    $pages[$name] = New-Page
    $tabX += 136
}

function Show-Tab([string]$name) {
    foreach ($k in $pages.Keys) {
        $pages[$k].Visible = ($k -eq $name)
        if ($k -eq $name) { $tabButtons[$k].BackColor = $ColBlurple } else { $tabButtons[$k].BackColor = $ColButton }
    }
}
foreach ($name in $tabButtons.Keys) {
    $tabButtons[$name].Add_Click({ Show-Tab $this.Text })
}

$boxes = @{}   # EditUsers profile fields, by field name

# ========== Profile tab ==========
$script:Parent = $pages["Profile"]
$y = 8; $gap = 38; $boxX = 200

Add-Label "Display Name" 20 ($y + 3) | Out-Null;       $boxes.username = Add-Box $boxX $y 300; $y += $gap
Add-Label "@Username" 20 ($y + 3) | Out-Null;          $tbHandle = Add-Box $boxX $y 300; $y += $gap
Add-Label "Name Color (hex)" 20 ($y + 3) | Out-Null;   $boxes.usernameColor = Add-Box $boxX $y 230; Add-ColorPicker $boxes.usernameColor 440 $y; $y += 32

$chkRole = New-Object System.Windows.Forms.CheckBox
$chkRole.Text = "Use my name color even over server role colors"
$chkRole.Location = New-Object System.Drawing.Point($boxX, $y)
$chkRole.Size = New-Object System.Drawing.Size(320, 24)
$chkRole.ForeColor = $ColMuted
$script:Parent.Controls.Add($chkRole); $y += $gap

Add-Label "Pronouns" 20 ($y + 3) | Out-Null;           $boxes.pronouns = Add-Box $boxX $y 300; $y += $gap
Add-Label "Banner Color (hex)" 20 ($y + 3) | Out-Null; $boxes.bannerColor = Add-Box $boxX $y 230; Add-ColorPicker $boxes.bannerColor 440 $y; $y += $gap + 8

Add-Label "Animated avatars, banners, profile themes and shop items are on the Nitro Looks tab. Badges are on the Badges tab." 20 $y $FontMain $ColMuted 500 | ForEach-Object { $_.Height = 44 } | Out-Null

# ========== Nitro Looks tab ==========
$script:Parent = $pages["Nitro Looks"]
$y = 4

Add-Label "Animated avatar & banner" 20 $y $FontBold $ColText 300 | Out-Null; $y += 26
Add-Label "Avatar (image link)" 20 ($y + 3) | Out-Null; $boxes.avatarUrl = Add-Box 170 $y 270
$btnPrevAvatar = Add-Button "Preview" 450 $y 70 26 $ColButton; $y += 34
Add-Label "Banner (image link)" 20 ($y + 3) | Out-Null; $boxes.bannerUrl = Add-Box 170 $y 270
$btnPrevBanner = Add-Button "Preview" 450 $y 70 26 $ColButton; $y += 34

$picAvatar = New-Object System.Windows.Forms.PictureBox
$picAvatar.Location = New-Object System.Drawing.Point(20, $y)
$picAvatar.Size = New-Object System.Drawing.Size(84, 84)
$picAvatar.SizeMode = "Zoom"; $picAvatar.BackColor = $ColPanel
$script:Parent.Controls.Add($picAvatar)

$picBanner = New-Object System.Windows.Forms.PictureBox
$picBanner.Location = New-Object System.Drawing.Point(114, $y)
$picBanner.Size = New-Object System.Drawing.Size(406, 84)
$picBanner.SizeMode = "Zoom"; $picBanner.BackColor = $ColPanel
$script:Parent.Controls.Add($picBanner)
$y += 88
$previewNote = Add-Label "GIF links animate (in Discord and here). WebP works in Discord but can't preview here." 20 $y $FontMain $ColMuted 500
$y += 30

Add-Label "Profile theme" 20 $y $FontBold $ColText 140 | Out-Null
Add-Label "the Nitro two-color profile. Leave both empty for none." 132 $y $FontMain $ColMuted 390 | Out-Null; $y += 26
Add-Label "Primary" 20 ($y + 3) $FontMain $ColText 60 | Out-Null; $tbThemePrimary = Add-Box 84 $y 90; Add-ColorPicker $tbThemePrimary 180 $y
Add-Label "Accent" 270 ($y + 3) $FontMain $ColText 56 | Out-Null;  $tbThemeAccent = Add-Box 330 $y 90;  Add-ColorPicker $tbThemeAccent 426 $y
$y += 32

$gradient = New-Object System.Windows.Forms.Panel
$gradient.Location = New-Object System.Drawing.Point(20, $y)
$gradient.Size = New-Object System.Drawing.Size(500, 24)
$gradient.BackColor = $ColPanel
$script:Parent.Controls.Add($gradient)
$y += 36

Add-Label "Shop items" 20 $y $FontBold $ColText 100 | Out-Null
Add-Label "paste an item's Share link from the Discord Shop" 110 $y $FontMain $ColMuted 270 | Out-Null
$btnShop = Add-Button "Open Discord Shop" 380 ($y - 4) 140 28 $ColButton; $y += 30

$cosmeticBoxes = @{}
$cosmeticNames = @{}
foreach ($k in $CosmeticSlots.Keys) {
    Add-Label $CosmeticSlots[$k] 20 ($y + 3) $FontMain $ColText 110 | Out-Null
    $cosmeticBoxes[$k] = Add-Box 130 $y 240
    $cosmeticNames[$k] = Add-Label "" 378 ($y + 3) $FontMain $ColMuted 142
    $y += 31
}
$y += 4
Add-Label "Copy someone's look" 20 ($y + 3) $FontMain $ColText 130 | Out-Null
$tbCopyFrom = Add-Box 150 $y 220
$btnCopyFrom = Add-Button "Copy their look" 378 $y 142 26 $ColBlurple
$y += 30
$copyChecks = [ordered]@{}
$checkX = 150
foreach ($part in @(@("badges", "Badges"), @("cosmetics", "Shop items"), @("theme", "Profile theme"))) {
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Text = $part[1]; $cb.Checked = $true
    $cb.Location = New-Object System.Drawing.Point($checkX, $y)
    $cb.Size = New-Object System.Drawing.Size(110, 22)
    $cb.ForeColor = $ColMuted
    $script:Parent.Controls.Add($cb)
    $copyChecks[$part[0]] = $cb
    $checkX += 115
}
$y += 24
Add-Label "Paste their user ID. Copies their badges (with hover text like 'Subscriber since...'), theme and shop items. Never their name or avatar." 20 $y $FontMain $ColMuted 500 | ForEach-Object { $_.Height = 20; $_.Font = New-Object System.Drawing.Font("Segoe UI", 8.5) } | Out-Null

# ========== Badges tab ==========
$script:Parent = $pages["Badges"]
$y = 8

# small pictures of every catalog badge, for the list below
$smallIcons = New-Object System.Windows.Forms.ImageList
$smallIcons.ImageSize = New-Object System.Drawing.Size(24, 24)
$smallIcons.ColorDepth = "Depth32Bit"
try {
    foreach ($c in Get-BadgeCatalog) {
        $png = Join-Path $BadgeDir $c.file
        if (Test-Path $png) { $smallIcons.Images.Add("discord:" + $c.id, (Load-Image $png)) }
    }
} catch { }

$badgeList = New-Object System.Windows.Forms.ListView
$badgeList.View = "Details"
$badgeList.HeaderStyle = "Nonclickable"
$badgeList.FullRowSelect = $true
$badgeList.MultiSelect = $false
$badgeList.SmallImageList = $smallIcons
$badgeList.Location = New-Object System.Drawing.Point(20, $y)
$badgeList.Size = New-Object System.Drawing.Size(500, 300)
$badgeList.BackColor = $ColPanel; $badgeList.ForeColor = $ColText; $badgeList.BorderStyle = "FixedSingle"
[void]$badgeList.Columns.Add("Badge", 240)
[void]$badgeList.Columns.Add("Hover text", 236)
$script:Parent.Controls.Add($badgeList)
$y += 308

$btnBrowse = Add-Button "Browse Discord badges..." 20 $y 240 32 $ColBlurple
$btnRemoveBadge = Add-Button "Remove selected badge" 270 $y 250 32 $ColButton
$y += 48

Add-Label "Custom badge" 20 $y $FontBold $ColText 200 | Out-Null; $y += 26
Add-Label "Icon" 20 ($y + 3) $FontMain $ColMuted 40 | Out-Null
$tbBadgeIcon = Add-Box 62 $y 120
Add-Label "Hover" 192 ($y + 3) $FontMain $ColMuted 46 | Out-Null
$tbBadgeName = Add-Box 240 $y 170
$btnAddBadge = Add-Button "Add" 420 $y 100 26 $ColBlurple
$y += 30
Add-Label "Icon = an emoji or an image link. Hover = the text that shows when you hover it." 20 $y $FontMain $ColMuted 500 | Out-Null

# ---------- bottom buttons ----------
$script:Parent = $form
$btnReset  = Add-Button "Restore Default" 20 696 160 34 $ColRed
$btnReload = Add-Button "Reload Discord" 190 696 160 34 $ColButton
$btnRepair = Add-Button "Repair Discord" 360 696 160 34 $ColButton
$status = Add-Label "" 20 736 $FontMain $ColMuted 500
$status.Height = 44

Show-Tab "Profile"

# ---------- state ----------
$script:Badges = New-Object System.Collections.ArrayList
$script:HasId = $false
$script:Loading = $false
$script:UserEdited = $false   # true once you've typed or changed something since the last load
$script:LoadedCosmetics = @{}   # slot -> text shown when loaded, to tell what you changed
$script:KeepStreams = @()       # animated GIF previews need their data kept around

function Show-Badges {
    $badgeList.BeginUpdate()
    $badgeList.Items.Clear()
    foreach ($b in $script:Badges) {
        $item = New-Object System.Windows.Forms.ListViewItem((Get-BadgeLabel $b))
        if ($smallIcons.Images.ContainsKey($b.icon)) { $item.ImageKey = $b.icon }
        [void]$item.SubItems.Add([string]$b.name)
        [void]$badgeList.Items.Add($item)
    }
    $badgeList.EndUpdate()
}

function Add-BadgeToList($badge) {
    if ($script:Badges.Count -ge $MaxBadges) { throw "$MaxBadges badges max. Remove one first." }
    [void]$script:Badges.Add($badge)
    $script:UserEdited = $true
    Show-Badges
}

# Unlocks Apply etc. once Discord has told Clientside who you are
function Set-Unlocked([bool]$hasId) {
    $script:HasId = $hasId
    if ($hasId) { $warn.Text = "" } else { $warn.Text = "Open Discord and log in. This unlocks by itself once Discord has loaded." }
    $btnApply.Enabled = $hasId; $btnReset.Enabled = $hasId; $btnCopyFrom.Enabled = $hasId
}

function Load-State {
    $st = Get-State
    $script:Loading = $true   # filling the boxes isn't you editing them
    try {
    foreach ($k in $boxes.Keys) { $boxes[$k].Text = $st.Profile[$k] }
    $tbHandle.Text = $st.Handle
    $chkRole.Checked = $st.OverrideRoleColor
    $tbThemePrimary.Text = $st.ThemePrimary
    $tbThemeAccent.Text = $st.ThemeAccent
    foreach ($k in $CosmeticSlots.Keys) {
        $cosmeticBoxes[$k].Text = $st.Cosmetics[$k].Sku
        $cosmeticNames[$k].Text = $st.Cosmetics[$k].Name
        $script:LoadedCosmetics[$k] = $st.Cosmetics[$k].Sku
    }
    $script:Badges.Clear()
    foreach ($b in $st.Badges) { [void]$script:Badges.Add($b) }
    Show-Badges
    $gradient.Invalidate()
    } finally { $script:Loading = $false }

    $script:UserEdited = $false
    Set-Unlocked ([bool]$st.Id)
}

function Busy([string]$msg) {
    $status.ForeColor = $ColMuted; $status.Text = $msg
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor; $form.Refresh()
}
function Ok([string]$msg) {
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    $status.ForeColor = $ColGreen; $status.Text = $msg
}
function Note([string]$msg, $color = $ColMuted) {
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    $status.ForeColor = $color; $status.Text = $msg
}
function Fail($err) {
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    $status.ForeColor = $ColRed; $status.Text = "Something went wrong."
    [System.Windows.Forms.MessageBox]::Show($err.Exception.Message, "Clientside", "OK", "Error") | Out-Null
}

# hex text -> Color, or $null
function Get-HexColor([string]$hex) {
    $h = $hex.Trim().TrimStart("#")
    if ($h -notmatch '^[0-9a-fA-F]{6}$') { return $null }
    return [System.Drawing.Color]::FromArgb([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

# Downloads an image link into a picture box. GIFs keep animating.
function Show-Preview([string]$url, $box) {
    $url = $url.Trim()
    if (-not $url) { $box.Image = $null; return }
    if (-not (Test-Url $url)) { throw "That should be a direct image link starting with https://" }
    Busy "Loading preview..."
    try {
        $res = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 15
        $bytes = $res.RawContentStream.ToArray()
    } catch {
        throw "Couldn't download that image. Make sure it's a direct image link (it should end in .gif, .png, .jpg or .webp)."
    }
    try {
        $stream = New-Object IO.MemoryStream(,$bytes)
        $box.Image = [System.Drawing.Image]::FromStream($stream)
        $script:KeepStreams += $stream
        Ok "Preview loaded."
    } catch {
        $box.Image = $null
        Note "That image can't be previewed here (WebP and some formats). It can still work in Discord."
    }
}

# ---------- events ----------
$markEdited = { if (-not $script:Loading) { $script:UserEdited = $true } }
foreach ($tb in @($boxes.Values) + @($cosmeticBoxes.Values) + @($tbHandle, $tbThemePrimary, $tbThemeAccent)) { $tb.Add_TextChanged($markEdited) }
$chkRole.Add_CheckedChanged($markEdited)


$gradient.Add_Paint({
    param($sender, $e)
    $c1 = Get-HexColor $tbThemePrimary.Text
    $c2 = Get-HexColor $tbThemeAccent.Text
    $rect = $sender.ClientRectangle
    if ($c1 -and $c2 -and $rect.Width -gt 0) {
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $c1, $c2, [single]0)
        $e.Graphics.FillRectangle($brush, $rect)
        $brush.Dispose()
    } else {
        $e.Graphics.DrawString("Theme preview: pick a primary and accent color", $FontMain, (New-Object System.Drawing.SolidBrush($ColMuted)), 6, 3)
    }
})
$tbThemePrimary.Add_TextChanged({ $gradient.Invalidate() })
$tbThemeAccent.Add_TextChanged({ $gradient.Invalidate() })

$btnPrevAvatar.Add_Click({ try { Show-Preview $boxes.avatarUrl.Text $picAvatar } catch { Fail $_ } })
$btnPrevBanner.Add_Click({ try { Show-Preview $boxes.bannerUrl.Text $picBanner } catch { Fail $_ } })

$btnShop.Add_Click({
    try { Start-Process "discord://-/shop" } catch { Start-Process "https://discord.com/shop" }
    Note "In the Shop, open an item, click Share and copy the link, then paste it here."
})

$btnAddBadge.Add_Click({
    $icon = $tbBadgeIcon.Text.Trim(); $hoverText = $tbBadgeName.Text.Trim()
    if (-not $icon -or -not $hoverText) { Note "A custom badge needs an emoji or image link, and hover text." $ColRed; return }
    if ($script:Badges.Count -ge $MaxBadges) { Note "$MaxBadges badges max. Remove one first." $ColRed; return }
    if ($icon -match '^\w+://' -and -not (Test-Url $icon)) { Note "Image links need to start with https://" $ColRed; return }
    if ($icon -like "discord:*") { Note "Use 'Browse Discord badges' to add Discord badges." $ColRed; return }
    Add-BadgeToList (New-Badge $icon $hoverText)
    $tbBadgeIcon.Text = ""; $tbBadgeName.Text = ""
    Note "Badge added. Click Apply to save."
})

$btnRemoveBadge.Add_Click({
    $i = -1
    if ($badgeList.SelectedIndices.Count) { $i = $badgeList.SelectedIndices[0] }
    if ($i -lt 0) { Note "Click a badge in the list first." $ColRed; return }
    $script:Badges.RemoveAt($i)
    $script:UserEdited = $true
    Show-Badges
    Note "Badge removed. Click Apply to save."
})

# ---------- Discord badge picker ----------
# Controls live in $script:P so the click handlers can always find them.
function Open-BadgePicker {
    $script:P = @{}
    $P = $script:P

    $P.form = New-Object System.Windows.Forms.Form
    $P.form.Text = "Browse Discord badges"
    $P.form.ClientSize = New-Object System.Drawing.Size(660, 590)
    $P.form.StartPosition = "CenterParent"
    $P.form.FormBorderStyle = "FixedDialog"
    $P.form.MaximizeBox = $false; $P.form.MinimizeBox = $false
    $P.form.BackColor = $ColBg; $P.form.ForeColor = $ColText; $P.form.Font = $FontMain
    if ($form.Icon) { $P.form.Icon = $form.Icon }

    # the Add-* helpers put controls on the main window; adding them here moves them over
    function Put($c) { $P.form.Controls.Add($c); return $c }

    Put (Add-Label "Search" 20 18 $FontMain $ColMuted 56) | Out-Null
    $P.search = Put (Add-Box 80 15 230)
    Put (Add-Label "Category" 330 18 $FontMain $ColMuted 66) | Out-Null

    $P.cat = New-Object System.Windows.Forms.ComboBox
    $P.cat.DropDownStyle = "DropDownList"
    $P.cat.Location = New-Object System.Drawing.Point(400, 14)
    $P.cat.Size = New-Object System.Drawing.Size(240, 26)
    $P.cat.BackColor = $ColPanel; $P.cat.ForeColor = $ColText; $P.cat.FlatStyle = "Flat"
    [void]$P.cat.Items.Add("All badges")
    foreach ($c in (Get-BadgeCatalog | ForEach-Object { $_.category } | Select-Object -Unique)) { [void]$P.cat.Items.Add($c) }
    $P.cat.SelectedIndex = 0
    Put $P.cat | Out-Null

    $P.big = New-Object System.Windows.Forms.ImageList
    $P.big.ImageSize = New-Object System.Drawing.Size(48, 48)
    $P.big.ColorDepth = "Depth32Bit"
    foreach ($c in Get-BadgeCatalog) {
        $png = Join-Path $BadgeDir $c.file
        if (Test-Path $png) { $P.big.Images.Add($c.id, (Load-Image $png)) }
    }

    $P.grid = New-Object System.Windows.Forms.ListView
    $P.grid.View = "LargeIcon"
    $P.grid.LargeImageList = $P.big
    $P.grid.MultiSelect = $false
    $P.grid.HideSelection = $false
    $P.grid.Location = New-Object System.Drawing.Point(20, 50)
    $P.grid.Size = New-Object System.Drawing.Size(620, 320)
    $P.grid.BackColor = $ColPanel; $P.grid.ForeColor = $ColText; $P.grid.BorderStyle = "FixedSingle"
    Put $P.grid | Out-Null

    # preview
    $P.pic = New-Object System.Windows.Forms.PictureBox
    $P.pic.Location = New-Object System.Drawing.Point(20, 384)
    $P.pic.Size = New-Object System.Drawing.Size(96, 96)
    $P.pic.SizeMode = "Zoom"
    $P.pic.BackColor = $ColPanel
    Put $P.pic | Out-Null

    $P.name = Put (Add-Label "Pick a badge to see it here" 130 384 (New-Object System.Drawing.Font("Segoe UI Semibold", 14)) $ColText 510)
    $P.name.Height = 30
    $P.catLabel = Put (Add-Label "" 130 416 $FontBold $ColMuted 510)
    $P.earned = Put (Add-Label "" 130 440 $FontMain $ColText 510)
    $P.earned.Height = 42

    Put (Add-Label "Hover text" 20 499 $FontMain $ColMuted 86) | Out-Null
    $P.hover = Put (Add-Box 110 496 340)
    $P.addBtn = Put (Add-Button "Add to my badges" 460 492 180 32 $ColBlurple)
    $P.addBtn.Enabled = $false

    $P.status = Put (Add-Label "Double-click a badge to add it straight away." 20 540 $FontMain $ColMuted 500)
    $P.done = Put (Add-Button "Done" 540 536 100 34 ([System.Drawing.Color]::FromArgb(78, 80, 88)))

    $P.fill = {
        $q = $script:P.search.Text.Trim().ToLower()
        $cat = [string]$script:P.cat.SelectedItem
        $script:P.grid.BeginUpdate()
        $script:P.grid.Items.Clear()
        foreach ($c in Get-BadgeCatalog) {
            if ($cat -ne "All badges" -and $c.category -ne $cat) { continue }
            if ($q -and -not ($c.name.ToLower().Contains($q) -or $c.category.ToLower().Contains($q) -or $c.id.Contains($q))) { continue }
            $item = New-Object System.Windows.Forms.ListViewItem($c.name, $c.id)
            $item.Tag = $c
            [void]$script:P.grid.Items.Add($item)
        }
        $script:P.grid.EndUpdate()
        $script:P.status.ForeColor = $ColMuted
        $script:P.status.Text = "$($script:P.grid.Items.Count) badges. Double-click one to add it straight away."
    }

    $P.addSelected = {
        if (-not $script:P.grid.SelectedItems.Count) { return }
        $c = $script:P.grid.SelectedItems[0].Tag
        $hoverText = $script:P.hover.Text.Trim()
        if (-not $hoverText) { $hoverText = $c.tooltip }
        try {
            Add-BadgeToList (New-Badge ("discord:" + $c.id) $hoverText)
            $script:P.status.ForeColor = [System.Drawing.Color]::FromArgb(35, 165, 90)
            $script:P.status.Text = "Added $($c.name) ($($script:Badges.Count)/$MaxBadges). Click Apply on the main window to show it."
        } catch {
            $script:P.status.ForeColor = $ColRed
            $script:P.status.Text = $_.Exception.Message
        }
    }

    $P.search.Add_TextChanged({ & $script:P.fill })
    $P.cat.Add_SelectedIndexChanged({ & $script:P.fill })

    $P.grid.Add_SelectedIndexChanged({
        if (-not $script:P.grid.SelectedItems.Count) { $script:P.addBtn.Enabled = $false; return }
        $c = $script:P.grid.SelectedItems[0].Tag
        $png = Join-Path $BadgeDir $c.file
        if (Test-Path $png) { $script:P.pic.Image = (Load-Image $png) }
        $script:P.name.Text = $c.name
        $script:P.catLabel.Text = $c.category
        $script:P.earned.Text = "How it's earned: " + $c.earned
        $script:P.hover.Text = $c.tooltip
        $script:P.addBtn.Enabled = $true
    })

    $P.grid.Add_DoubleClick({ & $script:P.addSelected })
    $P.addBtn.Add_Click({ & $script:P.addSelected })
    $P.done.Add_Click({ $script:P.form.Close() })

    & $P.fill
    [void]$P.form.ShowDialog($form)
    $P.form.Dispose()
}

$btnBrowse.Add_Click({
    try { Open-BadgePicker } catch { Fail $_ }
    $status.ForeColor = $ColMuted
    $status.Text = "Click Apply to send your badges to Discord."
})

$KeepAlive = { [System.Windows.Forms.Application]::DoEvents() }

function Set-Buttons([bool]$on) {
    foreach ($b in $btnReload, $btnRepair, $btnAddBadge, $btnRemoveBadge, $btnBrowse, $btnPrevAvatar, $btnPrevBanner) { $b.Enabled = $on }
    # these also need Discord to have told us who you are
    foreach ($b in $btnApply, $btnReset, $btnCopyFrom) { $b.Enabled = $on -and $script:HasId }
}

function Clear-Fields {
    foreach ($k in $boxes.Keys) { $boxes[$k].Text = "" }
    $tbHandle.Text = ""
    $chkRole.Checked = $false
    $tbThemePrimary.Text = ""; $tbThemeAccent.Text = ""
    foreach ($k in $CosmeticSlots.Keys) { $cosmeticBoxes[$k].Text = ""; $cosmeticNames[$k].Text = ""; $script:LoadedCosmetics[$k] = "" }
    $picAvatar.Image = $null; $picBanner.Image = $null
    $script:Badges.Clear()
    Show-Badges
}

# After Discord applies something, read back what it saved (shop item names etc.)
function Refresh-AfterApply {
    $until = (Get-Date).AddMilliseconds(700)
    while ((Get-Date) -lt $until) { Start-Sleep -Milliseconds 50; & $KeepAlive }
    try { Load-State } catch { }
}

$btnApply.Add_Click({
    try {
        foreach ($k in "usernameColor", "bannerColor") {
            if (-not (Test-Hex $boxes[$k].Text.Trim())) { throw "$($ProfileFields[$k]) should be a 6-digit hex code like ff66cc (or click Pick)." }
        }
        foreach ($k in "avatarUrl", "bannerUrl") {
            if (-not (Test-Url $boxes[$k].Text.Trim())) { throw "$($ProfileFields[$k]) should be a direct image link starting with https://" }
        }
        $p = $tbThemePrimary.Text.Trim(); $a = $tbThemeAccent.Text.Trim()
        if (($p -and -not $a) -or ($a -and -not $p)) { throw "The profile theme needs both a primary and an accent color (or leave both empty for none)." }
        if (-not (Test-Hex $p) -or -not (Test-Hex $a)) { throw "Theme colors should be 6-digit hex codes like ff66cc (or click Pick)." }

        $prof = @{}
        foreach ($k in $boxes.Keys) { $prof[$k] = $boxes[$k].Text.Trim() }

        $request = @{
            profile           = $prof
            handle            = $tbHandle.Text.Trim()
            badges            = @($script:Badges)
            overrideRoleColor = $chkRole.Checked
            themeColors       = $null
        }
        if ($p) { $request.themeColors = @($p, $a) }

        # only send shop items you changed, so unchanged ones aren't looked up again
        $changed = @{}
        foreach ($k in $CosmeticSlots.Keys) {
            $text = $cosmeticBoxes[$k].Text.Trim()
            if ($text -ne [string]$script:LoadedCosmetics[$k]) { $changed[$k] = $text }
        }
        if ($changed.Count) { $request.cosmetics = $changed }

        Set-Buttons $false
        Busy "Applying..."
        $result = Send-Changes $request $KeepAlive
        Ok (Get-ResultMessage $result)
        if ($result -ne "restarted") { Refresh-AfterApply }
    } catch { Fail $_ } finally { Set-Buttons $true }
})

$btnCopyFrom.Add_Click({
    try {
        $id = $tbCopyFrom.Text.Trim()
        if ($id -notmatch '^\d{17,20}$') { throw "Paste a Discord user ID (a long number). In Discord: Settings > Advanced > Developer Mode on, then right-click someone > Copy User ID." }
        $copy = @{ userId = $id }
        foreach ($k in $copyChecks.Keys) { $copy[$k] = $copyChecks[$k].Checked }
        if (-not ($copy.badges -or $copy.cosmetics -or $copy.theme)) { throw "Tick at least one thing to copy: Badges, Shop items or Profile theme." }
        Set-Buttons $false
        Busy "Copying their look..."
        $result = Send-Changes @{ copyLookFrom = $copy } $KeepAlive
        $summary = $script:LastAckMessage
        if (-not $summary -or $summary -eq "applied") { $summary = "Copied!" }
        Ok ($summary + " " + (Get-ResultMessage $result))
        $tbCopyFrom.Text = ""
        Refresh-AfterApply
    } catch { Fail $_ } finally { Set-Buttons $true }
})

$btnReset.Add_Click({
    $answer = [System.Windows.Forms.MessageBox]::Show("Restore your profile to default? This removes every Clientside change.", "Clientside", "YesNo", "Question")
    if ($answer -ne "Yes") { return }
    try {
        Set-Buttons $false
        Busy "Restoring default..."
        $result = Send-Changes @{ reset = $true } $KeepAlive
        Clear-Fields
        Ok ("Restored to default. " + (Get-ResultMessage $result))
    } catch { Fail $_ } finally { Set-Buttons $true }
})

$btnReload.Add_Click({
    try {
        Set-Buttons $false
        Busy "Reloading Discord..."
        $result = Send-Changes @{ reload = $true } $KeepAlive
        switch ($result) {
            "live"   { Ok "Discord reloaded." }
            "opened" { Ok "Discord opened." }
            default  { Ok "Discord restarted." }
        }
    } catch { Fail $_ } finally { Set-Buttons $true }
})

$btnRepair.Add_Click({
    try {
        Set-Buttons $false
        Busy "Re-patching Discord... (this can take a minute)"
        Invoke-VencordInstaller @("--repair") | Out-Null
        Start-Discord
        Ok "Discord re-patched."
    } catch { Fail $_ } finally { Set-Buttons $true }
})

try { Load-State } catch { $warn.Text = "Couldn't read your settings: $($_.Exception.Message)" }

# If Discord hasn't told us who you are yet, keep checking until it has
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 3000
$timer.Add_Tick({
    if ($script:HasId) { $timer.Stop(); return }
    $st = $null
    try { $st = Get-State } catch { return }
    if (-not $st.Id) { return }
    $timer.Stop()
    # Discord is ready. Fill in your current look, unless you've already started typing.
    if ($script:UserEdited) { Set-Unlocked $true } else { try { Load-State } catch { Set-Unlocked $true } }
})
$timer.Start()

[void]$form.ShowDialog()
