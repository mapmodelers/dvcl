# dvcl-gui.ps1 - changelist window for Diversion: Local / Depot trees and pending changelists side by side.
# Launch with dvcl-gui.cmd (needs -STA). Optional arg: a folder inside a Diversion workspace.

param([string]$StartDir = '', [switch]$SelfCheck, [string]$Shot = '')   # -Shot <png>: README screenshot (tests\screenshot.ps1)

# Startup telemetry (TIMING lines in <repo>\.dvcl\dvcl.log)
$script:ScriptStart = Get-Date
$script:Clock = [Diagnostics.Stopwatch]::StartNew()
$script:FirstShown = $false
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
# Window is launched without a console: show fatal errors in a message box
trap { [void][System.Windows.Forms.MessageBox]::Show(($_.Exception.Message + "`r`n`r`n" + $_.InvocationInfo.PositionMessage), 'dvcl - fatal error', 'OK', 'Error'); break }
. (Join-Path $PSScriptRoot 'DvclCore.ps1')
. (Join-Path $PSScriptRoot 'DvclDock.ps1')
if ($SelfCheck -or $Shot) { $script:ShareOff = $true }   # made-up files on screen: no card written
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------------------------------------------------------- settings (last repo, window size)
$script:SettingsFile = Join-Path $env:APPDATA 'dvcl\settings.json'
function Load-Settings {
    try { if (Test-Path -LiteralPath $script:SettingsFile) { return (Get-Content -LiteralPath $script:SettingsFile -Raw | ConvertFrom-Json) } } catch {}
    return [pscustomobject]@{ lastRepo = ''; w = 980; h = 640; ui = 'dark' }
}
function Save-Settings {
    if ($Shot) { return }   # screenshot runs never touch the user's settings
    try {
        $dir = Split-Path -Parent $script:SettingsFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        # self-check runs keep the user's layout
        $lay = $settings.layout; if (-not $SelfCheck -and $script:LayoutReady) { $lay = Get-Layout }
        $last = [string]$script:Root; if ($SelfCheck -and $settings.lastRepo) { $last = [string]$settings.lastRepo }
        $j = Settings-Json $last $lay
        if ($j -ne $script:LastSettingsJson) { Set-Content -LiteralPath $script:SettingsFile -Value $j -Encoding UTF8; $script:LastSettingsJson = $j }
    } catch {}
}
# Window size / place / maximized, theme, panels, open shelves and closed changelists
function Settings-Json([string]$last, $lay) {
    $b = $(if ($form.WindowState -eq 'Normal') { $form.Bounds } else { $form.RestoreBounds })
    return ([pscustomobject]@{ lastRepo = $last; w = $b.Width; h = $b.Height; x = $b.X; y = $b.Y; max = ($form.WindowState -eq 'Maximized')
        ui = $(if ($script:Dark) { 'dark' } else { 'light' }); layout = $lay
        openShelves = @($script:OpenShelves); closedCls = @($script:ClosedCLs); groupOfpa = [bool]$script:GroupOfpa; cols = $script:HiddenCols
        ueEngine = $(if ($script:UeEngineSeen) { [string]$script:UeEngineSeen } else { [string]$settings.ueEngine }) } | ConvertTo-Json -Depth 8)
}
$settings = Load-Settings

# ---------------------------------------------------------------- tool info (update, bug report)
$script:ToolDir = Split-Path -Parent $PSScriptRoot
$script:GhRepo  = 'mapmodelers/dvcl'
function Get-LocalVersion {
    try { return (Get-Content -LiteralPath (Join-Path $script:ToolDir 'VERSION') -Raw).Trim() } catch { return '0.0.0' }
}
$script:RunVersion = Get-LocalVersion   # a newer version on disk restarts the window when it is opened again

# ---------------------------------------------------------------- look
$fontUi   = New-Object System.Drawing.Font('Segoe UI', 9)
$fontBold = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$fontMono = New-Object System.Drawing.Font('Consolas', 9)
# ---- theme: palette read by everything that colors (light = Windows defaults, dark = VS-like)
$script:Dark = $false
$script:PalLight = @{
    Back = [System.Drawing.SystemColors]::Control; Fore = [System.Drawing.SystemColors]::ControlText; Input = [System.Drawing.SystemColors]::Window
    Row = [System.Drawing.Color]::FromArgb(45, 45, 45); Muted = [System.Drawing.Color]::FromArgb(110, 110, 110); Stale = [System.Drawing.Color]::DarkGray; Shelf = [System.Drawing.Color]::FromArgb(120, 80, 30)
    Log = [System.Drawing.Color]::FromArgb(250, 250, 250); Link = [System.Drawing.Color]::FromArgb(0, 90, 190)
    Border = [System.Drawing.SystemColors]::ControlDark; Hi = [System.Drawing.SystemColors]::Highlight; Sel = [System.Drawing.SystemColors]::Highlight
    Bar = [System.Drawing.Color]::FromArgb(226, 226, 226); BarHover = [System.Drawing.Color]::FromArgb(204, 204, 204); BarLine = [System.Drawing.Color]::FromArgb(190, 190, 190)
    offline = [System.Drawing.Color]::FromArgb(255, 236, 160); online = [System.Drawing.Color]::FromArgb(214, 240, 214)
    busy = [System.Drawing.Color]::FromArgb(210, 228, 250); down = [System.Drawing.Color]::FromArgb(250, 215, 215); loading = [System.Drawing.SystemColors]::Control
    A = [System.Drawing.Color]::FromArgb(0, 140, 60); M = [System.Drawing.Color]::FromArgb(30, 30, 30); D = [System.Drawing.Color]::FromArgb(200, 40, 40)
    R = [System.Drawing.Color]::FromArgb(140, 80, 0); X = [System.Drawing.Color]::FromArgb(200, 0, 160); Q = [System.Drawing.Color]::Gray
}
$script:PalDark = @{
    Back = [System.Drawing.Color]::FromArgb(45, 45, 48); Fore = [System.Drawing.Color]::FromArgb(225, 225, 225); Input = [System.Drawing.Color]::FromArgb(30, 30, 30)
    Row = [System.Drawing.Color]::FromArgb(205, 205, 205); Muted = [System.Drawing.Color]::FromArgb(140, 140, 140); Stale = [System.Drawing.Color]::FromArgb(115, 115, 115); Shelf = [System.Drawing.Color]::FromArgb(205, 165, 110)
    Log = [System.Drawing.Color]::FromArgb(24, 24, 24); Link = [System.Drawing.Color]::FromArgb(110, 175, 255)
    Border = [System.Drawing.Color]::FromArgb(63, 63, 70); Hi = [System.Drawing.Color]::FromArgb(62, 62, 66); Sel = [System.Drawing.Color]::FromArgb(0, 120, 215)
    Bar = [System.Drawing.Color]::FromArgb(54, 54, 58); BarHover = [System.Drawing.Color]::FromArgb(76, 76, 82); BarLine = [System.Drawing.Color]::FromArgb(28, 28, 30)
    offline = [System.Drawing.Color]::FromArgb(92, 74, 20); online = [System.Drawing.Color]::FromArgb(35, 80, 45)
    busy = [System.Drawing.Color]::FromArgb(35, 60, 100); down = [System.Drawing.Color]::FromArgb(110, 40, 40); loading = [System.Drawing.Color]::FromArgb(45, 45, 48)
    A = [System.Drawing.Color]::FromArgb(110, 205, 120); M = [System.Drawing.Color]::FromArgb(235, 235, 235); D = [System.Drawing.Color]::FromArgb(240, 105, 105)
    R = [System.Drawing.Color]::FromArgb(230, 160, 70); X = [System.Drawing.Color]::FromArgb(240, 110, 220); Q = [System.Drawing.Color]::FromArgb(160, 160, 160)
}
$script:Pal = $script:PalLight
$colKind = @{
    'A' = [System.Drawing.Color]::FromArgb(0, 140, 60)
    'M' = [System.Drawing.Color]::FromArgb(30, 30, 30)
    'D' = [System.Drawing.Color]::FromArgb(200, 40, 40)
    'R' = [System.Drawing.Color]::FromArgb(140, 80, 0)
    '!' = [System.Drawing.Color]::FromArgb(200, 0, 160)
    '?' = [System.Drawing.Color]::Gray
}

# ---------------------------------------------------------------- main window
# Layout: toolbar / state bar / zones [left | center | right] over [bottom] / status bar.
# Panels (Local, Depot, Changelists, Submitted, History, Log) are tabs in those zones (DvclDock.ps1).
# Taskbar: dvcl's own app id (before any window), so Windows shows dvcl's icon, not PowerShell's
$script:AppIdSource = @'
using System; using System.Runtime.InteropServices;
namespace DvclNative { public static class AppId {
  [DllImport("shell32.dll", SetLastError = true)] static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);
  public static int Set(string id) { return SetCurrentProcessExplicitAppUserModelID(id); }
} }
'@
try { if (Ensure-Native 'DvclNative.AppId' 'dvclappid' $script:AppIdSource) { [void][DvclNative.AppId]::Set('MapModelers.dvcl') } } catch {}
$form = New-Object System.Windows.Forms.Form
$form.Text = 'dvcl (experimental)'
$form.Font = $fontUi
$form.StartPosition = 'CenterScreen'
$form.Width = [int]$settings.w; $form.Height = [int]$settings.h
# where it was last, if that place is still on a screen
if ($null -ne $settings.x -and $null -ne $settings.y -and -not $SelfCheck -and -not $Shot) {
    $r0 = New-Object System.Drawing.Rectangle([int]$settings.x, [int]$settings.y, [int]$settings.w, [int]$settings.h)
    if (@([System.Windows.Forms.Screen]::AllScreens | Where-Object { $_.WorkingArea.IntersectsWith($r0) }).Count) { $form.StartPosition = 'Manual'; $form.Location = $r0.Location }
}
$form.MinimumSize = New-Object System.Drawing.Size(760, 440)
$form.KeyPreview = $true
$ico = Join-Path $script:ToolDir 'dvcl.ico'
if (Test-Path -LiteralPath $ico) { $form.Icon = New-Object System.Drawing.Icon($ico) }

$tool = New-Object System.Windows.Forms.ToolStrip
$tool.GripStyle = 'Hidden'
function Add-Btn([string]$text, [string]$tip, [scriptblock]$onClick) {
    $b = New-Object System.Windows.Forms.ToolStripButton
    $b.Text = $text; $b.ToolTipText = $tip; $b.DisplayStyle = 'Text'
    $b.Add_Click($onClick)
    [void]$tool.Items.Add($b)
    return $b
}
function Add-DropBtn([string]$text, [string]$tip) {
    $b = New-Object System.Windows.Forms.ToolStripDropDownButton
    $b.Text = $text; $b.ToolTipText = $tip; $b.DisplayStyle = 'Text'
    [void]$tool.Items.Add($b)
    return $b
}
function Add-DropItem($drop, [string]$text, [string]$tip, [scriptblock]$onClick) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem($text)
    $mi.ToolTipText = $tip; $mi.Add_Click($onClick)
    [void]$drop.DropDownItems.Add($mi)
    return $mi
}

# State bar, a section of its own in grey: the connection (icon + OFFLINE / ONLINE / BUSY / NO DIVERSION;
# hovering shows what a click does: CONNECT / DISCONNECT / RETRY), the branch the workspace is on (its
# color chip, commit, up to date or not), then a line of text. Only the small icons carry color.
$modeBar = New-Object System.Windows.Forms.Panel
$modeBar.Dock = 'Top'; $modeBar.Height = 36
$modeLine = New-Object System.Windows.Forms.Panel; $modeLine.Dock = 'Bottom'; $modeLine.Height = 1
$modeLineTop = New-Object System.Windows.Forms.Panel; $modeLineTop.Dock = 'Top'; $modeLineTop.Height = 1
$modeFlow = New-Object System.Windows.Forms.FlowLayoutPanel
$modeFlow.Dock = 'Fill'; $modeFlow.WrapContents = $false; $modeFlow.BackColor = [System.Drawing.Color]::Transparent
# connection icons (18 px): online = green disc with a plugged plug; offline = grey ring, plug apart, slash;
# busy = blue ring; down = red disc with a cross
function New-ConnIcon([string]$kind) {
    $bmp = New-Object System.Drawing.Bitmap(18, 18); $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
    $grey = [System.Drawing.Color]::FromArgb(140, 140, 140)
    switch ($kind) {
        'online' {
            $g.FillEllipse((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(96, 166, 112))), 0, 0, 17, 17)
            $w = [System.Drawing.Brushes]::White; $p = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 1.6)
            $g.DrawLine($p, 2.5, 8.5, 5, 8.5); $g.FillRectangle($w, 5, 5.5, 4, 6); $g.DrawLine($p, 9, 7, 11, 7); $g.DrawLine($p, 9, 10, 11, 10); $g.FillRectangle($w, 11, 5.5, 3, 6); $g.DrawLine($p, 14, 8.5, 15.5, 8.5)
        }
        'offline' {
            $p = New-Object System.Drawing.Pen($grey, 1.6); $b = New-Object System.Drawing.SolidBrush($grey)
            $g.DrawEllipse($p, 1, 1, 15, 15)
            $g.FillRectangle($b, 3.5, 6, 3, 5); $g.DrawLine($p, 6.5, 7, 8, 7); $g.DrawLine($p, 6.5, 10, 8, 10); $g.FillRectangle($b, 11, 6, 3, 5)
            $g.DrawLine($p, 4, 14, 14, 4)
        }
        'busy' {
            $p = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(92, 138, 196), 2.4)
            $g.DrawArc($p, 2, 2, 13, 13, -90, 270)
        }
        'down' {
            $g.FillEllipse((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(196, 102, 102))), 0, 0, 17, 17)
            $p = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 2); $g.DrawLine($p, 5.5, 5.5, 11.5, 11.5); $g.DrawLine($p, 11.5, 5.5, 5.5, 11.5)
        }
        default { $g.DrawEllipse((New-Object System.Drawing.Pen($grey, 1.6)), 1, 1, 15, 15) }
    }
    $g.Dispose(); return $bmp
}
$script:ConnIcons = @{}; foreach ($k in 'online', 'offline', 'busy', 'down', 'loading') { $script:ConnIcons[$k] = New-ConnIcon $k }
# branch icon (grey): a fork, two commits on a line and one on the side
$script:ChipIcons = @{}
function Branch-Chip([string]$branch) {
    $k = [string]$script:Dark
    if (-not $script:ChipIcons.ContainsKey($k)) {
        $bmp = New-Object System.Drawing.Bitmap(14, 14); $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
        $c = $(if ($script:Dark) { [System.Drawing.Color]::FromArgb(170, 170, 170) } else { [System.Drawing.Color]::FromArgb(100, 100, 100) })
        $p = New-Object System.Drawing.Pen($c, 1.5); $b = New-Object System.Drawing.SolidBrush($c)
        $g.DrawLine($p, 3.5, 2.5, 3.5, 11.5); $g.DrawBezier($p, 3.5, 9, 3.5, 6.5, 10.5, 7.5, 10.5, 4.5)
        $g.FillEllipse($b, 1.5, 0.5, 4, 4); $g.FillEllipse($b, 1.5, 9.5, 4, 4); $g.FillEllipse($b, 8.5, 2, 4, 4)
        $g.Dispose(); $script:ChipIcons[$k] = $bmp
    }
    return $script:ChipIcons[$k]
}
# the connection: icon + state, drawn by dvcl (a PictureBox: no text of its own to overlap); hover = the action
$modeLbl = New-Object System.Windows.Forms.PictureBox
$modeLbl.Width = 150; $modeLbl.Height = 28; $modeLbl.Margin = New-Object System.Windows.Forms.Padding(6, 3, 6, 3)
$script:ModeFont = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
$modeLbl.Tag = ''; $script:ModeShown = '...'; $script:ModeHover = $false; $script:ModeImage = $null
$modeLbl.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'
    if ($script:ModeImage) { $g.DrawImage($script:ModeImage, 8, [int](($s.Height - 18) / 2), 18, 18) }
    $col = $(if ($s.Enabled) { $script:Pal.Fore } else { $script:Pal.Muted })
    [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$s.Text, $script:ModeFont, (New-Object System.Drawing.Rectangle(32, 0, ($s.Width - 34), $s.Height)), $col, ([System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix))
})
$modeLbl.Add_EnabledChanged({ $modeLbl.Invalidate() })
$modeSep = New-Object System.Windows.Forms.Label; $modeSep.AutoSize = $false; $modeSep.Width = 1; $modeSep.Height = 20; $modeSep.Margin = New-Object System.Windows.Forms.Padding(4, 8, 10, 0)
$modeDesc = New-Object System.Windows.Forms.Label
$modeDesc.AutoSize = $true; $modeDesc.Margin = New-Object System.Windows.Forms.Padding(14, 10, 4, 0)
$branchLbl = New-Object System.Windows.Forms.Label
$branchLbl.AutoSize = $true; $branchLbl.Margin = New-Object System.Windows.Forms.Padding(2, 10, 4, 0)
# the branch the workspace is on: a pill tinted with the branch's color (grey for main), branch icon + name
$chipBox = New-Object System.Windows.Forms.PictureBox; $chipBox.Size = New-Object System.Drawing.Size(90, 24); $chipBox.BackColor = [System.Drawing.Color]::Transparent; $chipBox.Margin = New-Object System.Windows.Forms.Padding(0, 6, 4, 0)
$script:ChipBranch = ''; $script:ChipFont = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
function Mix-Color($a, $b, [double]$k) { return [System.Drawing.Color]::FromArgb([int]($a.R + ($b.R - $a.R) * $k), [int]($a.G + ($b.G - $a.G) * $k), [int]($a.B + ($b.B - $a.B) * $k)) }
$chipBox.Add_Paint({
    param($s, $e)
    $br = [string]$script:ChipBranch; if (-not $br) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $bc = Branch-Color $br $script:Dark
    $fill = Mix-Color $script:Pal.Bar $bc $(if ($script:Dark) { 0.32 } else { 0.28 })
    $r = New-Object System.Drawing.RectangleF(0.5, 0.5, ($s.Width - 1.5), ($s.Height - 1.5)); $rad = 10
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $gp.AddArc($r.X, $r.Y, $rad, $rad, 180, 90); $gp.AddArc($r.Right - $rad, $r.Y, $rad, $rad, 270, 90); $gp.AddArc($r.Right - $rad, $r.Bottom - $rad, $rad, $rad, 0, 90); $gp.AddArc($r.X, $r.Bottom - $rad, $rad, $rad, 90, 90); $gp.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush($fill)), $gp); $g.DrawPath((New-Object System.Drawing.Pen($bc, 1)), $gp)
    # branch icon in the branch color
    $p = New-Object System.Drawing.Pen($bc, 1.5); $b = New-Object System.Drawing.SolidBrush($bc); $y0 = [int](($s.Height - 14) / 2)
    $g.DrawLine($p, 9.5, ($y0 + 2.5), 9.5, ($y0 + 11.5)); $g.DrawBezier($p, 9.5, ($y0 + 9), 9.5, ($y0 + 6.5), 16.5, ($y0 + 7.5), 16.5, ($y0 + 4.5))
    $g.FillEllipse($b, 7.5, ($y0 + 0.5), 4, 4); $g.FillEllipse($b, 7.5, ($y0 + 9.5), 4, 4); $g.FillEllipse($b, 14.5, ($y0 + 2), 4, 4)
    [System.Windows.Forms.TextRenderer]::DrawText($g, $br, $script:ChipFont, (New-Object System.Drawing.Rectangle(24, 0, ($s.Width - 26), $s.Height)), $script:Pal.Fore, ([System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix))
})
$branchLbl.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Regular)
# Shown while dvcl works (loading, scanning, going online...): the rest of the window is greyed out
$busyBar = New-Object System.Windows.Forms.ProgressBar
$busyBar.Style = 'Marquee'; $busyBar.MarqueeAnimationSpeed = 30; $busyBar.Width = 140; $busyBar.Height = 16
$busyBar.Margin = New-Object System.Windows.Forms.Padding(18, 9, 4, 0); $busyBar.Visible = $false
$busyLbl = New-Object System.Windows.Forms.Label
$busyLbl.AutoSize = $true; $busyLbl.Margin = New-Object System.Windows.Forms.Padding(4, 9, 4, 0); $busyLbl.Visible = $false
$busyLbl.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$modeFlow.Controls.AddRange(@($modeLbl, $modeSep, $chipBox, $branchLbl, $modeDesc, $busyBar, $busyLbl))
$modeBar.Controls.Add($modeFlow); $modeBar.Controls.Add($modeLine); $modeBar.Controls.Add($modeLineTop)
$modeTip = New-Object System.Windows.Forms.ToolTip
$modeTip.SetToolTip($branchLbl, "The branch this workspace is on (synced to), its commit, and whether the branch has newer commits.`r`nAuto-update (others' commits arriving by themselves) is a setting in the Diversion app: keep it off. Get latest pulls them when you choose.")
$modeLbl.Add_MouseEnter({ $script:ModeHover = $true; Paint-ModeBtn })
$modeLbl.Add_MouseLeave({ $script:ModeHover = $false; Paint-ModeBtn })

$split = New-Object System.Windows.Forms.SplitContainer
$split.Dock = 'Fill'; $split.Orientation = 'Horizontal'

$main = New-Object System.Windows.Forms.SplitContainer
$main.Dock = 'Fill'; $main.Orientation = 'Vertical'
$split.Panel1.Controls.Add($main)

# Left: Local (this PC) | Depot (Diversion, at your workspace commit), side by side, each with a path bar
$trees = New-Object System.Windows.Forms.SplitContainer
$trees.Dock = 'Fill'; $trees.Orientation = 'Vertical'
$tabLocal = New-Object System.Windows.Forms.Panel; $tabLocal.Dock = 'Fill'
$tabDepot = New-Object System.Windows.Forms.Panel; $tabDepot.Dock = 'Fill'
function New-Head([string]$text, [string]$tip) {
    $l = New-Object System.Windows.Forms.Label
    $l.Dock = 'Top'; $l.Height = 22; $l.TextAlign = 'MiddleLeft'; $l.Font = $fontBold; $l.Text = $text
    $l.Padding = New-Object System.Windows.Forms.Padding(4, 0, 0, 0)
    return $l
}
function New-BrowseTree {
    $t = New-Object System.Windows.Forms.TreeView
    $t.Dock = 'Fill'; $t.HideSelection = $false; $t.FullRowSelect = $true; $t.ItemHeight = 20; $t.Font = $fontUi; $t.ShowNodeToolTips = $false
    return $t
}
# Path bar: editable path (Enter = go to it) + Copy + Explorer. Controls carry their tree kind in Tag.
function New-PathBar([string]$kind) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = 'Top'; $p.Height = 28; $p.Padding = New-Object System.Windows.Forms.Padding(2, 3, 2, 2)
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Dock = 'Fill'; $tb.Font = $fontMono; $tb.Tag = $kind
    $bExp = New-Object System.Windows.Forms.Button
    $bExp.Text = 'Explorer'; $bExp.Dock = 'Right'; $bExp.Width = 66; $bExp.FlatStyle = 'System'; $bExp.Tag = $kind
    $bCopy = New-Object System.Windows.Forms.Button
    $bCopy.Text = 'Copy'; $bCopy.Dock = 'Right'; $bCopy.Width = 52; $bCopy.FlatStyle = 'System'; $bCopy.Tag = $kind
    $p.Controls.Add($tb); $p.Controls.Add($bCopy); $p.Controls.Add($bExp)
    return [pscustomobject]@{ Panel = $p; Box = $tb; Copy = $bCopy; Explorer = $bExp }
}
$tvLocal = New-BrowseTree; $tvLocal.Tag = 'local'; $tvLocal.AllowDrop = $false
$tvDepot = New-BrowseTree; $tvDepot.Tag = 'depot'; $tvDepot.AllowDrop = $false
$barLocal = New-PathBar 'local'
$barDepot = New-PathBar 'depot'
$tabLocal.Controls.Add($tvLocal); $tabLocal.Controls.Add($barLocal.Panel)
$tabDepot.Controls.Add($tvDepot); $tabDepot.Controls.Add($barDepot.Panel)
$main.Panel1.Controls.Add($trees)

# ---- state icons (drawn here, no image files): file / folder + a colored badge per state
#   + added (green)   dot modified (white)   x deleted (red)   > renamed (orange)   ! conflict (magenta)
$icons = New-Object System.Windows.Forms.ImageList
$icons.ImageSize = New-Object System.Drawing.Size(16, 16); $icons.ColorDepth = 'Depth32Bit'
$script:BadgeColor = @{
    'C' = [System.Drawing.Color]::FromArgb(140, 140, 140)
    # soft, not vivid: the badge says the state, the icons stay grey
    'A' = [System.Drawing.Color]::FromArgb(96, 166, 112); 'M' = [System.Drawing.Color]::FromArgb(92, 138, 196)
    'D' = [System.Drawing.Color]::FromArgb(196, 102, 102); 'R' = [System.Drawing.Color]::FromArgb(200, 150, 86)
    '!' = [System.Drawing.Color]::FromArgb(178, 102, 166); '?' = [System.Drawing.Color]::Gray
}
function New-Icon([string]$base, [string]$badge, $fill = $null) {
    $bmp = New-Object System.Drawing.Bitmap(16, 16)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $grey = [System.Drawing.Color]::FromArgb(120, 120, 120)
    switch ($base) {
        'file'   {
            # page with a folded corner
            $g.SmoothingMode = 'None'
            $pts = [System.Drawing.Point[]]@((New-Object System.Drawing.Point(3, 1)), (New-Object System.Drawing.Point(9, 1)), (New-Object System.Drawing.Point(12, 4)), (New-Object System.Drawing.Point(12, 14)), (New-Object System.Drawing.Point(3, 14)))
            $g.FillPolygon((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(205, 205, 205))), $pts)
            $g.DrawPolygon((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(130, 130, 130))), $pts)
            $g.DrawLine((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(130, 130, 130))), 9, 1, 9, 4); $g.DrawLine((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(130, 130, 130))), 9, 4, 12, 4)
            $g.SmoothingMode = 'AntiAlias'
        }
        'faded'  { $g.DrawRectangle((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 190, 190))), 3, 1, 9, 13) }
        'folder' { $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 165, 165)); $g.FillRectangle($b, 1, 3, 6, 3); $g.FillRectangle($b, 1, 5, 14, 9) }
        'folderoff' { $pn = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(170, 170, 170)); $g.DrawRectangle($pn, 1, 3, 5, 2); $g.DrawRectangle($pn, 1, 5, 13, 8) }
        'cl'     { $g.FillRectangle((New-Object System.Drawing.SolidBrush($(if ($fill) { $fill } else { [System.Drawing.Color]::FromArgb(175, 175, 175) }))), 2, 2, 12, 12); foreach ($y in 5, 8, 11) { $g.DrawLine([System.Drawing.Pens]::White, 4, $y, 11, $y) } }
        'shelf'  {
            # zipped folder
            $g.SmoothingMode = 'None'
            $b = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 165, 165)); $g.FillRectangle($b, 1, 3, 6, 3); $g.FillRectangle($b, 1, 5, 14, 9)
            $z = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(60, 60, 60))
            foreach ($y in 5, 7, 9) { $g.FillRectangle($z, 6, $y, 2, 1); $g.FillRectangle($z, 8, ($y + 1), 2, 1) }
            $g.FillRectangle($z, 6, 11, 4, 3)
        }
        'cldef'  { $g.FillRectangle((New-Object System.Drawing.SolidBrush($(if ($fill) { $fill } else { [System.Drawing.Color]::FromArgb(125, 125, 125) }))), 2, 2, 12, 12); foreach ($y in 5, 8, 11) { $g.DrawLine([System.Drawing.Pens]::White, 4, $y, 11, $y) } }
    }
    if ($badge) {
        $c = $script:BadgeColor[$badge]
        # dark ring keeps the badge apart from the page
        $g.FillEllipse((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(40, 40, 40))), 6, 6, 11, 11)
        $g.FillEllipse((New-Object System.Drawing.SolidBrush($c)), 7, 7, 9, 9)
        $w = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 1.6)
        switch ($badge) {
            'A' { $g.DrawLine($w, 11.5, 9, 11.5, 14); $g.DrawLine($w, 9, 11.5, 14, 11.5) }
            'M' { $g.FillEllipse([System.Drawing.Brushes]::White, 10, 10, 3, 3) }
            'D' { $g.DrawLine($w, 9.5, 9.5, 13.5, 13.5); $g.DrawLine($w, 13.5, 9.5, 9.5, 13.5) }
            'R' { $g.DrawLine($w, 9, 11.5, 14, 11.5); $g.DrawLine($w, 12, 9.5, 14, 11.5); $g.DrawLine($w, 12, 13.5, 14, 11.5) }
            '!' { $g.DrawLine($w, 11.5, 8.5, 11.5, 12); $g.FillRectangle([System.Drawing.Brushes]::White, 11, 13, 1.6, 1.6) }
            'C' { $g.DrawLine($w, 9, 11.8, 10.9, 13.6); $g.DrawLine($w, 10.9, 13.6, 14.2, 9.4) }
        }
    }
    $g.Dispose()
    return $bmp
}
$icons.Images.Add('none', (New-Object System.Drawing.Bitmap(16, 16)))
foreach ($b in 'file', 'folder', 'folderoff', 'cl', 'cldef', 'shelf') { $icons.Images.Add($b, (New-Icon $b '')) }
$icons.Images.Add('stale', (New-Icon 'faded' ''))
foreach ($k in 'A', 'M', 'D', 'R', '!', '?', 'C') { $icons.Images.Add(('file-' + $k), (New-Icon 'file' $k)); $icons.Images.Add(('folder-' + $k), (New-Icon 'folder' $k)) }
# Small marks over a file icon: L = locked (top left padlock), O = newer on the branch (top right amber
# arrow), S = shelved (bottom left box). Made on demand, kept in the icon list.
function Add-Overlays($bmp, [string]$flags) {
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
    if ($flags.Contains('L')) {
        $c = [System.Drawing.Color]::FromArgb(110, 110, 110)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, 235, 235))), 0, 2, 7, 7)
        $g.DrawArc((New-Object System.Drawing.Pen($c, 1.3)), 1.5, 0.5, 4, 5, 180, 180)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush($c)), 0.5, 3.5, 6, 4.5)
    }
    if ($flags.Contains('O')) {
        $a = [System.Drawing.Color]::FromArgb(205, 160, 70)
        $pts = [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF(10.5, 0.5)), (New-Object System.Drawing.PointF(15.5, 0.5)), (New-Object System.Drawing.PointF(13, 5.5)))
        $g.FillPolygon((New-Object System.Drawing.SolidBrush($a)), $pts)
    }
    if ($flags.Contains('S')) { $g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 128, 92))), 0, 11, 5, 5); $g.DrawLine([System.Drawing.Pens]::White, 1, 13, 4, 13) }
    $g.Dispose()
}
function State-IconKey([bool]$isDir, [string]$k, [string]$flags) {
    $base = $(if ($isDir) { 'folder' } else { 'file' })
    $key = $(if ($k) { $base + '-' + $k } else { $base })
    if (-not $flags) { return $key }
    $full = $key + '+' + $flags
    if (-not $icons.Images.ContainsKey($full)) { $bmp = New-Icon $base $k; Add-Overlays $bmp $flags; $icons.Images.Add($full, $bmp) }
    return $full
}
foreach ($fl in 'L', 'O', 'S') { [void](State-IconKey $false '' $fl) }
# Local / Depot trees exist before the icons: attach the list here
$tvLocal.ImageList = $icons; $tvDepot.ImageList = $icons
function Set-Icon($node, [string]$key) { $node.ImageKey = $key; $node.SelectedImageKey = $key }
# Changelist rows: main text (name) + a muted part (folder, counts); the node text holds both
function Set-Row($node, [string]$main, [string]$sub) {
    $node.Text = $main + $(if ($sub) { '   ' + $sub } else { '' })
    $node.Tag.PSObject.Properties.Add([psnoteproperty]::new('Main', $main))
    $node.Tag.PSObject.Properties.Add([psnoteproperty]::new('Sub', $sub))
}
function Path-Leaf([string]$p) { $i = $p.LastIndexOf('/'); if ($i -lt 0) { return $p }; return $p.Substring($i + 1) }
function Path-Dir([string]$p) { $i = $p.LastIndexOf('/'); if ($i -lt 0) { return '' }; return $p.Substring(0, $i) }
# Icon of a pending item: folder or file + its state
function Pending-IconKey($p) {
    $base = 'file'; if ([System.IO.Directory]::Exists((Full-Path $p.Path))) { $base = 'folder' }
    return ($base + '-' + (Kind-Letter $p.Kind))
}

# Right: pending changelists
$tv = New-Object System.Windows.Forms.TreeView
$tv.Dock = 'Fill'; $tv.CheckBoxes = $false; $tv.HideSelection = $false; $tv.FullRowSelect = $false; $tv.DrawMode = 'OwnerDrawText'
# Multi-selection like Explorer (click, Ctrl+click, Shift+click, Ctrl+A): selected file paths
$script:Sel = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$tv.ShowLines = $true; $tv.AllowDrop = $true; $tv.ItemHeight = 22; $tv.ImageList = $icons; $tv.ShowNodeToolTips = $false
$tv.Font = $fontBold   # changelist rows bold; file rows set back to regular (avoids clipped bold text)
# Icon legend: shown when hovering the Changelists tab (no header row)
$script:Legend = @(@('file-A', 'added'), @('file-M', 'modified'), @('file-D', 'deleted'), @('file-R', 'renamed'), @('file-!', 'conflict'), @('folder-M', 'OFPA files of a level'), @('file-C', 'in a changelist, no change (same as depot)'), @('file+L', 'locked'), @('file+O', 'newer on the branch: Get latest'), @('file+S', 'shelved'), @('shelf', 'shelved files'))
$script:LegendTip = New-Object System.Windows.Forms.ToolTip
$script:LegendTip.OwnerDraw = $true; $script:LegendTip.InitialDelay = 300; $script:LegendTip.AutoPopDelay = 15000
$script:LegendTip.Add_Popup({ param($s, $e) $e.ToolTipSize = New-Object System.Drawing.Size(230, (12 + 20 * $script:Legend.Count)) })
$script:LegendTip.Add_Draw({
    param($s, $e)
    $bg = $(if ($script:Dark) { [System.Drawing.Color]::FromArgb(37, 37, 38) } else { [System.Drawing.Color]::FromArgb(250, 250, 250) })
    $fg = $(if ($script:Dark) { [System.Drawing.Color]::FromArgb(205, 205, 205) } else { [System.Drawing.Color]::FromArgb(45, 45, 45) })
    $b = New-Object System.Drawing.SolidBrush($bg); $e.Graphics.FillRectangle($b, $e.Bounds); $b.Dispose()
    $e.Graphics.DrawRectangle((New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(110, 110, 110))), 0, 0, ($e.Bounds.Width - 1), ($e.Bounds.Height - 1))
    $y = 6
    foreach ($lg in $script:Legend) {
        $e.Graphics.DrawImage($icons.Images[$lg[0]], 10, ($y + 2), 16, 16)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $lg[1], $fontUi, (New-Object System.Drawing.Rectangle(34, $y, 190, 20)), $fg, [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, NoPrefix, SingleLine')
        $y += 20
    }
})
$padPending = New-Object System.Windows.Forms.Panel
$padPending.Controls.Add($tv)

$logBox = New-Object System.Windows.Forms.TextBox
$logBox.Dock = 'Fill'; $logBox.Multiline = $true; $logBox.ReadOnly = $true; $logBox.ScrollBars = 'Vertical'
$logBox.Font = $fontMono; $logBox.BackColor = [System.Drawing.Color]::FromArgb(250, 250, 250); $logBox.WordWrap = $false
$padLog = New-Object System.Windows.Forms.Panel
$padLog.Controls.Add($logBox)

# Zones and panels (submitted / history: DvclViews.ps1)
. (Join-Path $PSScriptRoot 'DvclViews.ps1')
foreach ($k in 'left', 'center', 'right', 'bottom') { [void](New-Zone $k) }
$trees.Panel1.Controls.Add($script:Zones.left.Root); $trees.Panel2.Controls.Add($script:Zones.center.Root)
$main.Panel2.Controls.Add($script:Zones.right.Root); $split.Panel2.Controls.Add($script:Zones.bottom.Root)
$vSub = New-CommitView 'submitted'; $vHist = New-CommitView 'history'
Register-Pad 'local' 'Local' $tabLocal 'left'
Register-Pad 'depot' 'Depot' $tabDepot 'center'
Register-Pad 'pending' 'Changelists' $padPending 'right'
Register-Pad 'submitted' 'Submitted' $vSub.Root 'right'
Register-Pad 'log' 'Log' $padLog 'bottom'
Register-Pad 'history' 'History' $vHist.Root 'bottom'
# Branches: one row per branch (head commit, the dvcl changelists made on it); double-click to switch
$padBranches = New-Object System.Windows.Forms.Panel
$lvBr = New-Object System.Windows.Forms.ListView
$lvBr.View = 'Details'; $lvBr.FullRowSelect = $true; $lvBr.HideSelection = $false; $lvBr.Dock = 'Fill'; $lvBr.Font = $fontUi
foreach ($col in @(@('Branch', 140), @('Head', 110), @('Date', 120), @('Last commit', 300), @('Workspaces on it', 300), @('dvcl changelists', 260))) { [void]$lvBr.Columns.Add($col[0], $col[1]) }
$brBar = New-Object System.Windows.Forms.FlowLayoutPanel; $brBar.Dock = 'Top'; $brBar.Height = 30; $brBar.WrapContents = $false
$btnBrLoad = New-Object System.Windows.Forms.Button; $btnBrLoad.Text = 'Refresh'; $btnBrLoad.AutoSize = $true; $btnBrLoad.Font = $fontUi
$lblBr = New-Object System.Windows.Forms.Label; $lblBr.AutoSize = $true; $lblBr.Font = $fontUi; $lblBr.Margin = New-Object System.Windows.Forms.Padding(8, 8, 4, 0)
$lblBr.Text = 'Branches (double-click one to switch to it); below, the last 80 commits of this workspace, one colored lane per branch they were made on.'
$brBar.Controls.Add($btnBrLoad); $brBar.Controls.Add($lblBr)
# history graph below the branch list: one row per commit, a colored lane per branch
$lvGr = New-Object System.Windows.Forms.ListView
$lvGr.View = 'Details'; $lvGr.FullRowSelect = $true; $lvGr.HideSelection = $false; $lvGr.Dock = 'Fill'; $lvGr.Font = $fontUi; $lvGr.OwnerDraw = $true
foreach ($col in @(@('Graph', 90), @('Commit', 70), @('Branch', 110), @('Date', 120), @('Author', 110), @('Description', 520))) { [void]$lvGr.Columns.Add($col[0], $col[1]) }
$lvGr.Add_DrawColumnHeader({ param($s, $e) $e.DrawDefault = $true })
$lvGr.Add_DrawItem({ param($s, $e) })
$lvGr.Add_DrawSubItem({
    param($s, $e)
    if ($e.ColumnIndex -ne 0) { $e.DrawDefault = $true; return }
    $sel = $e.Item.Selected
    $bg = $(if ($sel) { $script:Pal.Sel } else { $s.BackColor })
    $b = New-Object System.Drawing.SolidBrush($bg); $e.Graphics.FillRectangle($b, $e.Bounds); $b.Dispose()
    $i = $e.ItemIndex; $r = $e.Bounds; $cy = $r.Y + [int]($r.Height / 2)
    $e.Graphics.SmoothingMode = 'AntiAlias'
    foreach ($L in @($script:GraphLanes)) {
        if ($i -lt $L.Min -or $i -gt $L.Max) { continue }
        $x = $r.X + 10 + 14 * $L.Index
        $pen = New-Object System.Drawing.Pen($L.Color, 2)
        $y1 = $(if ($i -eq $L.Min) { $cy } else { $r.Y }); $y2 = $(if ($i -eq $L.Max) { $cy } else { $r.Bottom })
        if ($y2 -gt $y1) { $e.Graphics.DrawLine($pen, $x, $y1, $x, $y2) }
        # a side lane joins the current branch's lane at its ends
        if ($L.Index -gt 0 -and ($i -eq $L.Min -or $i -eq $L.Max)) { $e.Graphics.DrawLine($pen, ($r.X + 10), $cy, $x, $cy) }
        $pen.Dispose()
    }
    $row = $e.Item.Tag
    if ($row) {
        $L = $script:GraphLanes[$row.Lane]; $x = $r.X + 10 + 14 * $row.Lane
        $db = New-Object System.Drawing.SolidBrush($L.Color); $e.Graphics.FillEllipse($db, ($x - 4), ($cy - 4), 8, 8); $db.Dispose()
    }
})
$brSplit = New-Object System.Windows.Forms.SplitContainer; $brSplit.Dock = 'Fill'; $brSplit.Orientation = 'Horizontal'
$brSplit.Panel1.Controls.Add($lvBr); $brSplit.Panel2.Controls.Add($lvGr)
$padBranches.Controls.Add($brSplit); $padBranches.Controls.Add($brBar)
function Show-Graph {
    $script:GraphLanes = @()
    $gd = $script:GraphData; if (-not $gd) { $lvGr.Items.Clear(); return }
    $k = 0; $script:GraphLanes = @($gd.Lanes | ForEach-Object { [pscustomobject]@{ Index = $k; Name = $_.Name; Min = $_.Min; Max = $_.Max; Color = (Branch-Color $_.Name $script:Dark) }; $k++ })
    if ($lvGr.Columns[0].Width -gt 0) { $lvGr.Columns[0].Width = [Math]::Max(40, 20 + 14 * $script:GraphLanes.Count) }
    $lvGr.BeginUpdate(); $lvGr.Items.Clear()
    foreach ($c in @($gd.Rows)) {
        $it = New-Object System.Windows.Forms.ListViewItem('')
        foreach ($v in @([string]$c.Num, $c.Branch, (Format-CommitDate ([string]$c.Date)), $c.Author, ((([string]$c.Desc) -split "`n")[0]))) { [void]$it.SubItems.Add([string]$v) }
        $it.Tag = $c
        [void]$lvGr.Items.Add($it)
    }
    $lvGr.EndUpdate()
}
function Show-BranchRows {
    $lvBr.BeginUpdate(); $lvBr.Items.Clear()
    foreach ($b in @($script:BrRows)) {
        $it = New-Object System.Windows.Forms.ListViewItem($(if ($b.Name -ieq $script:Branch) { '* ' + $b.Name } else { $b.Name }))
        foreach ($v in @($b.Head, $b.Date, $b.Desc, $b.Workspaces, $b.Cls)) { [void]$it.SubItems.Add([string]$v) }
        $it.Tag = $b.Name
        $it.BackColor = Branch-Tint $b.Name $script:Pal.Input $script:Dark
        if ($b.Name -ieq $script:Branch) { $it.Font = $fontBold }
        [void]$lvBr.Items.Add($it)
    }
    $lvBr.EndUpdate()
}
# Branches panel: the last list shows at once (kept in .dvcl\branches-cache.xml), then it is read
# again in the background: when the panel is shown, after a branch change, every 5 minutes, Refresh
$script:BrLoading = $false; $script:BrAt = $null; $script:BrFor = ''; $script:BrCacheTried = $false
function Branches-CacheFile { return (Dvcl-File 'branches-cache.xml') }
function Set-BranchesInfo([string]$extra) {
    $t = 'Branches (double-click one to switch to it); below, the last 80 commits of this workspace, one colored lane per branch they were made on.'
    if ($script:BrAt) { $t += '   Updated ' + $script:BrAt.ToString('HH:mm') }
    if ($extra) { $t += '   ' + $extra }
    $lblBr.Text = $t
}
function Show-BranchesCache {
    if ($script:BrCacheTried -or -not $script:Root) { return }
    $script:BrCacheTried = $true
    try {
        $f = Branches-CacheFile
        if (-not (Test-Path -LiteralPath $f)) { return }
        $c = Import-Clixml -LiteralPath $f
        $script:BrRows = @($c.Rows); $script:GraphData = $c.Graph; $script:BrAt = [datetime]$c.At; $script:BrFor = [string]$c.For
        $script:BrRowsShown = $true; Show-BranchRows; Show-Graph; Set-BranchesInfo ''
    } catch { Write-Log ('branches cache not read: ' + $_.Exception.Message) }
}
# $force: Refresh button / branch changed; else at most every 5 minutes, and only while the panel shows
function Start-BranchesAsync([bool]$force = $false) {
    if (-not $script:Root -or $script:BrLoading) { return }
    Show-BranchesCache
    if (-not $force) {
        if (-not (Pad-Showing 'branches')) { return }
        if ($script:BrAt -and $script:BrFor -eq [string]$script:Branch -and ((Get-Date) - $script:BrAt).TotalMinutes -lt 5) { return }
    }
    if ($script:SyncMode) {
        $script:BrLoading = $true
        try { $res = & (Join-Path $PSScriptRoot 'dvcl-branches.ps1') -Workspace $script:Root -Branch ([string]$script:Branch) } catch { $res = [pscustomobject]@{ Error = $_.Exception.Message } }
        Apply-Branches $res; return
    }
    $script:BrLoading = $true; Set-BranchesInfo 'refreshing...'
    $ps = [powershell]::Create()
    [void]$ps.AddCommand((Join-Path $PSScriptRoot 'dvcl-branches.ps1')).AddParameter('Workspace', $script:Root).AddParameter('Branch', [string]$script:Branch)
    $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Args = @('(branches)'); Done = 'Apply-Branches'; Raw = $true; Quiet = $true; LogLines = $false; Sw = [Diagnostics.Stopwatch]::StartNew(); Busy = $false }
    [void]$script:Jobs.Add($job)
    $jobTimer.Start()
}
function Apply-Branches($r) {
    $script:BrLoading = $false
    if ($r.Error) { Write-Log ('branches: ' + $r.Error); Set-BranchesInfo 'not refreshed (Diversion did not answer)'; return }
    $script:BrRows = @($r.Rows); $script:GraphData = $r.Graph; $script:BrAt = Get-Date; $script:BrFor = [string]$script:Branch
    $script:BrRowsShown = $true
    Show-BranchRows; Show-Graph; Set-BranchesInfo ''
    try { [pscustomobject]@{ Rows = $script:BrRows; Graph = $script:GraphData; At = $script:BrAt; For = $script:BrFor } | Export-Clixml -LiteralPath (Branches-CacheFile) -Depth 6 } catch { Write-Log ('branches cache not written: ' + $_.Exception.Message) }
}
function Do-LoadBranches { Start-BranchesAsync $true }
$btnBrLoad.Add_Click({ Do-LoadBranches })
$lvBr.Add_DoubleClick({ if ($lvBr.SelectedItems.Count) { Do-BranchSwitch ([string]$lvBr.SelectedItems[0].Tag) } })
# right-click a branch: switch to it, merge it into the current one, delete it (the header keeps its column menu)
$brRowMenu = New-Object System.Windows.Forms.ContextMenuStrip
foreach ($mm in @(@('Switch to this branch', { Do-BranchSwitch ([string]$lvBr.SelectedItems[0].Tag) }), @('Merge it into the current branch...', { Do-BranchMerge ([string]$lvBr.SelectedItems[0].Tag) }), @('Delete branch...', { Do-BranchDelete ([string]$lvBr.SelectedItems[0].Tag) }))) {
    $mi0 = New-Object System.Windows.Forms.ToolStripMenuItem([string]$mm[0]); $mi0.Add_Click($mm[1]); [void]$brRowMenu.Items.Add($mi0)
}
$lvBr.Add_MouseUp({
    param($s, $e)
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
    $hit = $lvBr.HitTest($e.Location); if (-not $hit.Item) { return }
    $lvBr.SelectedItems.Clear(); $hit.Item.Selected = $true
    try { Theme-Strip $brRowMenu } catch {}
    $brRowMenu.Show($lvBr, $e.Location)
})
Register-Pad 'branches' 'Branches' $padBranches 'bottom'

# Workspaces: the workspaces of this repository (Diversion's list) with what each dvcl says of its own in
# the shared folder (DvclCore: Share-*): a row each in its own color, yours first; below, the changelists
# with pending files of the workspaces shown (All / Mine / Others, or the row selected). Read only.
$padWs = New-Object System.Windows.Forms.Panel
$wsBar = New-Object System.Windows.Forms.FlowLayoutPanel; $wsBar.Dock = 'Top'; $wsBar.Height = 30; $wsBar.WrapContents = $false
$btnWsLoad = New-Object System.Windows.Forms.Button; $btnWsLoad.Text = 'Refresh'; $btnWsLoad.AutoSize = $true; $btnWsLoad.Font = $fontUi
$btnWsFolder = New-Object System.Windows.Forms.Button; $btnWsFolder.Text = 'Shared folder...'; $btnWsFolder.AutoSize = $true; $btnWsFolder.Font = $fontUi
$lblWs = New-Object System.Windows.Forms.Label; $lblWs.AutoSize = $true; $lblWs.Font = $fontUi; $lblWs.Margin = New-Object System.Windows.Forms.Padding(8, 8, 4, 0)
$wsBar.Controls.Add($btnWsLoad)
# whose changelists the lower list shows (the one shown in bold)
$script:WsShow = 'All'; $script:WsShowBtns = @{}
foreach ($wsx in 'All', 'Mine', 'Others') {
    $wsb = New-Object System.Windows.Forms.Button; $wsb.Text = $wsx; $wsb.Tag = $wsx; $wsb.AutoSize = $true; $wsb.AutoSizeMode = 'GrowAndShrink'; $wsb.Font = $(if ($wsx -eq 'All') { $fontBold } else { $fontUi })
    $wsb.Margin = New-Object System.Windows.Forms.Padding($(if ($wsx -eq 'All') { 10 } else { 0 }), 3, 0, 3)
    $wsb.Add_Click({ param($s, $e) Set-WsShow ([string]$s.Tag) }); $script:WsShowBtns[$wsx] = $wsb; $wsBar.Controls.Add($wsb)
}
$btnWsFolder.Margin = New-Object System.Windows.Forms.Padding(12, 3, 3, 3)
$wsBar.Controls.Add($btnWsFolder); $wsBar.Controls.Add($lblWs)
$lvWs = New-Object System.Windows.Forms.ListView
$lvWs.View = 'Details'; $lvWs.FullRowSelect = $true; $lvWs.HideSelection = $false; $lvWs.MultiSelect = $false; $lvWs.Dock = 'Fill'; $lvWs.Font = $fontUi
foreach ($col in @(@('Workspace', 215), @('Position', 95), @('Pending', 215), @('Branch', 80), @('Commit', 105), @('Seen', 80), @('Sync', 45))) { [void]$lvWs.Columns.Add($col[0], $col[1]) }
$tvWs = New-Object System.Windows.Forms.TreeView
$tvWs.Dock = 'Fill'; $tvWs.HideSelection = $false; $tvWs.ShowLines = $true; $tvWs.ItemHeight = 20; $tvWs.ImageList = $icons; $tvWs.Font = $fontUi
$wsSplit = New-Object System.Windows.Forms.SplitContainer; $wsSplit.Orientation = 'Horizontal'; $wsSplit.SplitterDistance = 38; $wsSplit.Dock = 'Fill'
$wsSplit.Panel1.Controls.Add($lvWs); $wsSplit.Panel2.Controls.Add($tvWs)
$padWs.Controls.Add($wsSplit); $padWs.Controls.Add($wsBar)
$script:WsData = $null; $script:WsAt = $null; $script:WsLoading = $false; $script:WsRows = @(); $script:WsCards = @(); $script:WsFilling = $false
function Ws-DrawColor([string]$hex) { try { return [System.Drawing.ColorTranslator]::FromHtml($hex) } catch { return [System.Drawing.Color]::Gray } }
# a changelist icon in a workspace's color (made once per color)
function Ws-IconKey([string]$hex) {
    $k = 'clws' + $hex
    if (-not $icons.Images.ContainsKey($k)) { $icons.Images.Add($k, (New-Icon 'cl' '' (Ws-DrawColor $hex))) }
    return $k
}
# this workspace's card, from what the window shows now
function My-WsCard { Share-Card $script:Pending ([string]$script:Branch) ([string]$script:WsCommit) (-not $script:Offline) }
function Ws-Compute {
    $d = $script:WsData
    $wl = @(); $ids = @{}; $heads = @{}; $lg = @()
    if ($d) { $wl = @($d.List); if ($d.Ids) { $ids = $d.Ids }; if ($d.Heads) { $heads = $d.Heads }; $lg = @($d.Log) }
    $script:WsCards = @(Read-ShareCards)
    $script:WsRows = @(Workspace-Rows $wl $ids $heads $lg (My-WsCard) $script:WsCards ([string]$script:Branch) (Read-WsColors) (Read-WsNotes 'names'))
}
function Set-WsInfo {
    $d = Share-Dir
    if (-not $d) { $lblWs.Text = 'Not shared: Shared folder... picks a folder synced between your computers (Google Drive, OneDrive, Dropbox, a network share). The same one on each.'; return }
    if (-not (Share-Ready)) { $lblWs.Text = 'The shared folder is not there now: ' + $d + '  (is its sync running on this computer?)'; return }
    $n = @($script:WsCards).Count
    $lblWs.Text = 'Shared folder: ' + $d + '   ' + $n + ' other workspace' + $(if ($n -ne 1) { 's' } else { '' }) + ' there' + $(if ($script:WsLoading) { '   refreshing...' } else { '' })
}
function Show-Workspaces {
    $script:WsFilling = $true
    try {
        $sel = ''; if ($lvWs.SelectedItems.Count) { $sel = [string]$lvWs.SelectedItems[0].Tag }
        $lvWs.BeginUpdate(); $lvWs.Items.Clear()
        foreach ($r in @($script:WsRows)) {
            $it = New-Object System.Windows.Forms.ListViewItem(([string][char]0x25A0 + ' ' + (Ws-FullName $r) + $(if ($r.This) { '  (this)' } else { '' })))
            $it.UseItemStyleForSubItems = $false; $it.ForeColor = Ws-DrawColor $r.Color
            foreach ($v in @((Ws-PositionText $r), (Ws-PendingText $r), $r.Branch, $r.Commit, (Ws-SeenText $r.At), $r.Sync)) { [void]$it.SubItems.Add([string]$v) }
            $it.Tag = [string]$r.Id
            [void]$lvWs.Items.Add($it)
            if ($sel -and $r.Id -eq $sel) { $it.Selected = $true }
        }
        $lvWs.EndUpdate()
    } finally { $script:WsFilling = $false }
    Show-WsChangelists; Set-WsInfo
}
function Set-WsShow([string]$mode) {
    $script:WsShow = $mode
    foreach ($k in @($script:WsShowBtns.Keys)) { $script:WsShowBtns[$k].Font = $(if ($k -eq $mode) { $fontBold } else { $fontUi }) }
    $script:WsFilling = $true; try { $lvWs.SelectedItems.Clear() } finally { $script:WsFilling = $false }
    Show-WsChangelists
}
function Show-WsChangelists {
    $pick = ''; if ($lvWs.SelectedItems.Count) { $pick = [string]$lvWs.SelectedItems[0].Tag }
    $mode = $script:WsShow
    $tvWs.BeginUpdate(); $tvWs.Nodes.Clear()
    foreach ($r in @($script:WsRows)) {
        if ($pick) { if ($r.Id -ne $pick) { continue } }
        elseif (($mode -eq 'Mine' -and -not $r.This) -or ($mode -eq 'Others' -and $r.This)) { continue }
        if (-not $r.Card) { continue }
        $ik = Ws-IconKey $r.Color; $wc = Ws-DrawColor $r.Color
        $groups = New-Object System.Collections.ArrayList
        if ($r.Default -gt 0) { [void]$groups.Add(@('default', [int]$r.Default, '', @($r.Card.def.files))) }
        foreach ($c in @($r.Cls)) { [void]$groups.Add(@(('#' + $c.id + ' ' + $c.name), [int]$c.n, [string]$c.desc, @($c.files))) }
        foreach ($g in $groups) {
            $t = [string]$g[0] + '   ' + $g[1] + ' file' + $(if ($g[1] -ne 1) { 's' } else { '' }) + '   ' + $r.Short + $(if ($g[2]) { '   ' + $g[2] } else { '' })
            $n = New-Object System.Windows.Forms.TreeNode($t)
            $n.ImageKey = $ik; $n.SelectedImageKey = $ik; $n.ForeColor = $wc
            $n.Tag = [pscustomobject]@{ Files = @($g[3]); More = ([int]$g[1] - @($g[3]).Count); Filled = $false }
            $ph = New-Object System.Windows.Forms.TreeNode('...'); $ph.ImageKey = 'none'; $ph.SelectedImageKey = 'none'; [void]$n.Nodes.Add($ph)
            [void]$tvWs.Nodes.Add($n)
        }
    }
    if ($tvWs.Nodes.Count -eq 0) {
        $msg = $(if (-not (Share-Dir)) { 'Shared folder... (above): pick a folder synced between your computers to see the changelists of your other workspaces here.' } else { 'No pending files in the workspaces shown.' })
        $e0 = New-Object System.Windows.Forms.TreeNode($msg); $e0.ImageKey = 'none'; $e0.SelectedImageKey = 'none'; $e0.ForeColor = [System.Drawing.Color]::Gray
        [void]$tvWs.Nodes.Add($e0)
    }
    $tvWs.EndUpdate()
}
# a changelist's files, when it is opened
function Fill-WsNode($n) {
    $t = $n.Tag
    if (-not $t -or $t.Filled) { return }
    $t.Filled = $true
    $tvWs.BeginUpdate(); $n.Nodes.Clear()
    foreach ($l in @($t.Files)) {
        $l = [string]$l; if ($l.Length -lt 3) { continue }
        $k = 'file-' + $l.Substring(0, 1); if (-not $icons.Images.ContainsKey($k)) { $k = 'file' }
        $fn = New-Object System.Windows.Forms.TreeNode($l.Substring(2)); $fn.ImageKey = $k; $fn.SelectedImageKey = $k
        [void]$n.Nodes.Add($fn)
    }
    if ($t.More -gt 0) { $mn = New-Object System.Windows.Forms.TreeNode(('... and ' + $t.More + ' more')); $mn.ImageKey = 'none'; $mn.SelectedImageKey = 'none'; [void]$n.Nodes.Add($mn) }
    $tvWs.EndUpdate()
}
$tvWs.Add_BeforeExpand({ param($s, $e) Fill-WsNode $e.Node })
# The rows again from the cards (files, quick); Diversion asked again in the background when $force or its
# last answer is older than 5 minutes (2 while the panel shows; without a shared folder only for the panel)
function Ws-Refresh([bool]$force) {
    if (-not $script:Root) { return }
    try { Ws-Compute } catch { Write-Log ('workspaces: ' + $_.Exception.Message) }
    Show-WsChips
    $showing = Pad-Showing 'workspaces'
    if ($showing) { Show-Workspaces }
    if (-not $force -and ($script:SyncMode -or (-not $showing -and -not (Share-Dir)))) { return }   # SyncMode: self-check, no dv call of its own
    $age = 999; if ($script:WsAt) { $age = ((Get-Date) - $script:WsAt).TotalMinutes }
    if ($force -or $age -ge $(if ($showing) { 2 } else { 5 })) { Start-WorkspacesAsync }
}
function Start-WorkspacesAsync {
    if ($script:WsLoading -or -not $script:Root) { return }
    $script:WsLoading = $true; Set-WsInfo
    if ($script:SyncMode) {
        try { $res = & (Join-Path $PSScriptRoot 'dvcl-workspaces.ps1') -Workspace $script:Root } catch { $res = [pscustomobject]@{ Files = @(); Error = $_.Exception.Message } }
        Apply-Workspaces $res; return
    }
    $ps = [powershell]::Create()
    [void]$ps.AddCommand((Join-Path $PSScriptRoot 'dvcl-workspaces.ps1')).AddParameter('Workspace', $script:Root)
    $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Args = @('(workspaces)'); Done = 'Apply-Workspaces'; Raw = $true; Quiet = $true; LogLines = $false; Sw = [Diagnostics.Stopwatch]::StartNew(); Busy = $false }
    [void]$script:Jobs.Add($job); $jobTimer.Start()
}
function Apply-Workspaces($r) {
    $script:WsLoading = $false; $script:WsAt = Get-Date
    if ($r.Error) { Write-Log ('workspaces: ' + $r.Error) } else { $script:WsData = $r }
    try { Ws-Compute } catch { Write-Log ('workspaces: ' + $_.Exception.Message) }
    Show-WsChips
    if (Pad-Showing 'workspaces') { Show-Workspaces } else { Set-WsInfo }
}
function Do-WsFolder {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'A folder synced between your computers (Google Drive, OneDrive, Dropbox, a network share). dvcl keeps one small file per workspace in it: branch, commit, pending changelists and their files.'
    $start = Share-Dir
    if (-not $start) { foreach ($cand in @($env:OneDrive, [System.IO.Path]::Combine([string]$env:USERPROFILE, 'Google Drive'), 'G:\My Drive', [System.IO.Path]::Combine([string]$env:USERPROFILE, 'Dropbox'))) { if ($cand -and (Test-Path -LiteralPath $cand)) { $start = $cand; break } } }
    if ($start) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return }
    Set-ShareDir $dlg.SelectedPath
    Say ('Shared folder: ' + $dlg.SelectedPath + ' (pick the same one on your other computers)') 'Green'
    [void](Write-ShareCard $script:Pending)
    Ws-Refresh $true
}
function Do-WsShareOff {
    $f = Share-File
    if (-not (Ask-YesNo ('Stop sharing this workspace from this computer?' + $(if ($f) { "`n`nIts last card stays in`n" + $f + "`n(delete it there if you want)." } else { '' })) 'Workspaces')) { return }
    Set-ShareDir ''
    Say 'Not shared any more from this computer.' 'Gray'
    Ws-Refresh $false
}
$wsFolderMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miWsPick = New-Object System.Windows.Forms.ToolStripMenuItem('Pick the shared folder...'); $miWsPick.Add_Click({ Do-WsFolder }); [void]$wsFolderMenu.Items.Add($miWsPick)
$miWsOff = New-Object System.Windows.Forms.ToolStripMenuItem('Stop sharing from this computer'); $miWsOff.Add_Click({ Do-WsShareOff }); [void]$wsFolderMenu.Items.Add($miWsOff)
$btnWsFolder.Add_Click({ $miWsOff.Enabled = [bool](Share-Dir); try { Theme-Strip $wsFolderMenu } catch {}; $wsFolderMenu.Show($btnWsFolder, (New-Object System.Drawing.Point(0, $btnWsFolder.Height))) })
# right-click a workspace: its name and its color, kept in the shared folder (the same on all your computers)
function Do-WsNote([string]$what) {
    if ($lvWs.SelectedItems.Count -eq 0) { return }
    $id = [string]$lvWs.SelectedItems[0].Tag
    $cur = @($script:WsRows | Where-Object { $_.Id -eq $id }); if ($cur.Count -eq 0) { return }
    switch ($what) {
        'name' { $nn = Ask-Branch 'Workspace name' ('Name to show for ' + $cur[0].Name + ' on all your computers, for example Laptop:') ([string]$cur[0].Label); if (-not $nn) { return }; Save-WsNote 'names' $id $nn }
        'color' {
            $cd = New-Object System.Windows.Forms.ColorDialog; $cd.FullOpen = $true; $cd.Color = Ws-DrawColor $cur[0].Color
            if ($cd.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return }
            Save-WsNote 'colors' $id ('#{0:X2}{1:X2}{2:X2}' -f $cd.Color.R, $cd.Color.G, $cd.Color.B)
        }
        'reset' { Save-WsNote 'names' $id ''; Save-WsNote 'colors' $id '' }
    }
    Ws-Refresh $false
}
$wsRowMenu = New-Object System.Windows.Forms.ContextMenuStrip
foreach ($wsm in @(@('Name...', 'name'), @('Color...', 'color'), @('Default name and color', 'reset'))) {
    $wmi = New-Object System.Windows.Forms.ToolStripMenuItem([string]$wsm[0]); $wmi.Tag = $wsm[1]
    $wmi.Add_Click({ param($s, $e) Do-WsNote ([string]$s.Tag) }); [void]$wsRowMenu.Items.Add($wmi)
}
$lvWs.Add_MouseUp({
    param($s, $e)
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
    $hit = $lvWs.HitTest($e.Location); if (-not $hit.Item) { return }
    $lvWs.SelectedItems.Clear(); $hit.Item.Selected = $true
    $on = Share-Ready
    foreach ($mi in $wsRowMenu.Items) { $mi.Enabled = $on; $mi.ToolTipText = $(if ($on) { 'Kept in the shared folder: the same on all your computers' } else { 'Needs the shared folder (Shared folder...)' }) }
    try { Theme-Strip $wsRowMenu } catch {}
    $wsRowMenu.Show($lvWs, $e.Location)
})
$btnWsLoad.Add_Click({ Ws-Refresh $true })
$lvWs.Add_SelectedIndexChanged({ if (-not $script:WsFilling) { Show-WsChangelists } })
Register-Pad 'workspaces' 'Workspaces' $padWs 'right'

foreach ($id in @($script:Pads.Keys)) { Dock-Pad $id $script:Pads[$id].Home -1 $false }

# Column chooser: right-click a list's column header, tick the columns to show (a hidden one has width 0);
# remembered per list in the settings (cols)
$script:HiddenCols = @{}; $script:ColWidths = @{}
try { if ($settings.cols) { foreach ($p in $settings.cols.PSObject.Properties) { $script:HiddenCols[$p.Name] = @(@($p.Value) | ForEach-Object { [int]$_ }) } } } catch {}
function Set-ColShown($lv, [string]$key, [int]$i, [bool]$on) {
    $wk = $key + ':' + $i
    if ($on) { $lv.Columns[$i].Width = $(if ($script:ColWidths.ContainsKey($wk)) { $script:ColWidths[$wk] } else { 100 }) }
    else { if ($lv.Columns[$i].Width -gt 0) { $script:ColWidths[$wk] = $lv.Columns[$i].Width }; $lv.Columns[$i].Width = 0 }
    $h = @(@($script:HiddenCols[$key]) | Where-Object { $_ -ne $null -and $_ -ne $i }); if (-not $on) { $h += $i }
    $script:HiddenCols[$key] = @($h | Sort-Object -Unique)
}
function Add-ColumnChooser($lv, [string]$key) {
    for ($i = 0; $i -lt $lv.Columns.Count; $i++) { $script:ColWidths[$key + ':' + $i] = $lv.Columns[$i].Width }
    foreach ($i in @($script:HiddenCols[$key])) { if ($null -ne $i -and $i -ge 0 -and $i -lt $lv.Columns.Count) { $lv.Columns[$i].Width = 0 } }
    $cm = New-Object System.Windows.Forms.ContextMenuStrip
    $cm.Tag = [pscustomobject]@{ Lv = $lv; Key = $key }
    $cm.Add_Opening({
        param($s, $e)
        $lv = $s.Tag.Lv
        $pt = $lv.PointToClient([System.Windows.Forms.Cursor]::Position)
        $hb = 26; if ($lv.Items.Count -gt 0 -and $lv.TopItem) { $hb = $lv.TopItem.Bounds.Top }
        if ($pt.Y -ge $hb) { $e.Cancel = $true; return }   # not on the header: the list's own menu
        $s.Items.Clear()
        $hd = New-Object System.Windows.Forms.ToolStripMenuItem('Columns shown'); $hd.Enabled = $false; [void]$s.Items.Add($hd)
        for ($i = 0; $i -lt $lv.Columns.Count; $i++) {
            $mi = New-Object System.Windows.Forms.ToolStripMenuItem([string]$lv.Columns[$i].Text)
            $mi.Checked = ($lv.Columns[$i].Width -gt 0); $mi.Tag = [pscustomobject]@{ Lv = $lv; Key = $s.Tag.Key; Index = $i }
            $mi.Add_Click({
                param($o, $a)
                $t = $o.Tag; $shown = @(0..($t.Lv.Columns.Count - 1) | Where-Object { $t.Lv.Columns[$_].Width -gt 0 }).Count
                if ($o.Checked -and $shown -le 1) { return }   # one column stays
                Set-ColShown $t.Lv $t.Key $t.Index (-not $o.Checked)
            })
            [void]$s.Items.Add($mi)
        }
        $e.Cancel = $false
    })
    $lv.ContextMenuStrip = $cm
}
Add-ColumnChooser $vSub.List 'submitted'; Add-ColumnChooser $vHist.List 'history'; Add-ColumnChooser $lvBr 'branches'; Add-ColumnChooser $lvGr 'graph'; Add-ColumnChooser $lvWs 'workspaces'

$status = New-Object System.Windows.Forms.StatusStrip
$statusLbl = New-Object System.Windows.Forms.ToolStripStatusLabel
$statusLbl.Spring = $true; $statusLbl.TextAlign = 'MiddleLeft'
[void]$status.Items.Add($statusLbl)
# Status bar, right of the text: this workspace behind its branch, then the other workspaces in their
# color (pending files, behind, last seen when not recent). From the Workspaces panel's data; click = the panel.
$status.ShowItemToolTips = $true
$sbMine = New-Object System.Windows.Forms.ToolStripStatusLabel; $sbMine.Visible = $false
$sbMine.Add_Click({ Activate-Pad 'workspaces' }); [void]$status.Items.Add($sbMine)
$script:SbPeers = @()
foreach ($wsi in 1..3) { $sl = New-Object System.Windows.Forms.ToolStripStatusLabel; $sl.Visible = $false; $sl.Add_Click({ Activate-Pad 'workspaces' }); [void]$status.Items.Add($sl); $script:SbPeers += $sl }
function Show-WsChips {
    $rows = @($script:WsRows)
    $me = @($rows | Where-Object { $_.This })
    if ($me.Count -and $null -ne $me[0].Behind -and $me[0].Behind -ne 0) {
        $sbMine.Text = [string][char]0x25A0 + ' ' + (Ws-PositionText $me[0]); $sbMine.ForeColor = Ws-DrawColor $me[0].Color
        $sbMine.ToolTipText = 'This workspace is at ' + $me[0].Commit + ', ' + (Ws-PositionText $me[0]) + ' (' + $me[0].Branch + '): Get latest brings the new commits.'
        $sbMine.Visible = $true
    } else { $sbMine.Visible = $false; $sbMine.Text = '' }
    $others = @($rows | Where-Object { -not $_.This -and $_.Known })
    for ($i = 0; $i -lt $script:SbPeers.Count; $i++) {
        $l = $script:SbPeers[$i]
        if ($i -ge $others.Count) { $l.Visible = $false; $l.Text = ''; continue }
        $r = $others[$i]; $pos = Ws-PositionText $r; $seen = Ws-SeenText $r.At
        $old = ($r.At -and ([DateTime]::UtcNow - [datetime]$r.At).TotalMinutes -ge 60)
        $l.Text = [string][char]0x25A0 + ' ' + $r.Short + ': ' + $(if ($r.N -gt 0) { [string]$r.N + ' pending' } else { 'nothing pending' }) + $(if ($pos -and $pos -ne 'up to date') { ', ' + $pos } else { '' }) + $(if ($old) { ' (' + $seen + ')' } else { '' })
        $l.ForeColor = Ws-DrawColor $r.Color
        $l.ToolTipText = (Ws-FullName $r) + "`n" + (Ws-PendingText $r) + "`n" + $r.Branch + ' at ' + $r.Commit + $(if ($pos) { ', ' + $pos } else { '' }) + "`nseen " + $seen + $(if ($r.Sync -eq 'off') { ', sync off' } else { '' })
        $l.Visible = $true
    }
}
# Every minute: this workspace's card (written when it changed, else every 5 minutes), the others read again
$wsTimer = New-Object System.Windows.Forms.Timer; $wsTimer.Interval = 30000
$wsTimer.Add_Tick({
    $wsTimer.Interval = 60000
    if ($SelfCheck -or $Shot -or -not $script:Root -or -not $script:FirstShown -or $script:OpDepth -gt 0) { return }
    if (-not $script:ListPartial) { try { [void](Write-ShareCard $script:Pending) } catch {} }
    try { Ws-Refresh $false } catch { Write-Log ('workspaces: ' + $_.Exception.Message) }
})
$wsTimer.Start()

# Docking order: last added docks first (toolbar on top, state bar under it, status bottom, split fills)
$form.Controls.Add($split)
$form.Controls.Add($modeBar)
$form.Controls.Add($tool)
$form.Controls.Add($status)

$script:OnSay = {
    param($t, $c)
    $logBox.AppendText((Get-Date -Format 'HH:mm:ss') + '  ' + $t + "`r`n")
    [System.Windows.Forms.Application]::DoEvents()
}
$script:OnDv = {
    param($l)
    $logBox.AppendText('          dv | ' + $l + "`r`n")
    [System.Windows.Forms.Application]::DoEvents()
}

# ---------------------------------------------------------------- helpers
$script:Pending = @()
$script:Busy = $false

# UI lock: while dvcl works (sync call or background job) the toolbar, trees and state-bar button
# are disabled (greyed) and the state bar shows a moving bar + what is running. Nested: counted.
$script:BusyDepth = 0
function Begin-Busy([string]$what) {
    $script:BusyDepth++
    if (-not $what) { $what = 'Working...' }
    $busyLbl.Text = $what; $busyBar.Visible = $true; $busyLbl.Visible = $true
    if ($script:OpDepth -gt 0) { Op-Step $what }
    # actions locked; trees, panels and log stay usable (each action also refuses while one runs)
    $tool.Enabled = $false; $modeLbl.Enabled = $false
    $form.UseWaitCursor = $true
    [System.Windows.Forms.Application]::DoEvents()
}
function End-Busy {
    if ($script:BusyDepth -gt 0) { $script:BusyDepth-- }
    if ($script:BusyDepth -gt 0) { return }
    $busyBar.Visible = $false; $busyLbl.Visible = $false
    $tool.Enabled = $true; $modeLbl.Enabled = $true
    $form.UseWaitCursor = $false
}

function Run-Busy([scriptblock]$sb, [string]$what = 'Working...') {
    if ($script:Busy) { return }
    $script:Busy = $true
    Begin-Busy $what
    try { & $sb }
    catch {
        $m = $_.Exception.Message
        & $script:OnSay ("ERROR: " + $m) 'Red'
        [void][System.Windows.Forms.MessageBox]::Show($form, $m, 'dvcl', 'OK', 'Error')
    }
    finally { End-Busy; $script:Busy = $false }
}

# ---------------------------------------------------------------- actions
# One action at a time (unshelve, revert, shelve, submit, get latest, online / offline): the state bar
# shows it and its current step, the log lists the steps. Meanwhile other actions are refused (toolbar
# off, menus and drops say wait); trees, panels and log stay usable. The changelist tree is not
# redrawn until the action is done, then drawn once.
$script:OpDepth = 0; $script:TreeDirty = $false; $script:BuildCount = 0
$script:OpCurrent = ''; $script:OpLater = @{}; $script:OpTitle = ''
function Begin-Op([string]$title) {
    $script:OpDepth++
    if ($script:OpDepth -gt 1) { return }
    $script:OpTitle = $title; $script:OpCurrent = ''; $script:TreeDirty = $false
    $script:OpClock = [Diagnostics.Stopwatch]::StartNew()
    Write-Log ('ACTION ' + $title)
    Begin-Busy $title
}
# a step of the action (each busy text): state bar "action: step", log line
function Op-Step([string]$what) {
    if ($script:OpDepth -eq 0 -or -not $what -or $what -eq $script:OpCurrent -or $what -eq $script:OpTitle) { return }
    $script:OpCurrent = $what
    $busyLbl.Text = $script:OpTitle + ':  ' + $what + '...'
    Write-Log ('  step ' + $what)
    [System.Windows.Forms.Application]::DoEvents()
}
# another action while one runs: refused, said in the log
function Op-Busy {
    if ($script:OpDepth -gt 0 -or $script:BusyDepth -gt 0) {
        & $script:OnSay ('Wait: ' + $(if ($script:OpTitle -and $script:OpDepth -gt 0) { $script:OpTitle } else { 'dvcl' }) + ' is still running.') 'Yellow'
        return $true
    }
    return $false
}
function End-Op {
    if ($script:OpDepth -gt 1) { $script:OpDepth--; return }
    if ($script:OpDepth -eq 0) { return }
    # the refresh that ends the action (status / folder scan) finishes first
    Op-Step 'Updating the view'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (($script:StatusRunning -or @($script:Jobs | Where-Object { $_.Busy }).Count) -and $sw.ElapsedMilliseconds -lt 20000) {
        [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 40
    }
    $script:OpDepth = 0
    if ($script:TreeDirty) { $script:TreeDirty = $false; Build-Tree }
    if ($script:OpClock) { Write-Timing ('action ' + $script:OpTitle) $script:OpClock.Elapsed.TotalMilliseconds }
    End-Busy
    # shelf list / branch head skipped during the action: read once now, in the background
    if ($script:OpLater['shelf']) { Start-DvAsync @('shelf') 'Apply-DvShelves' $true $true '' }
    if ($script:OpLater['head']) { Start-DvAsync @('show', [string]$script:OpLater['head']) 'Apply-Head' $true $true }
    $script:OpLater = @{}
}

function Ask-YesNo([string]$text, [string]$title = 'dvcl') {
    return ([System.Windows.Forms.MessageBox]::Show($form, $text, $title, 'YesNo', 'Warning') -eq 'Yes')
}

# Small modal dialog: optional single-line name + optional multi-line text. Returns $null on cancel.
function Show-Dialog([string]$title, [string]$nameLabel, [string]$nameValue, [string]$textLabel, [string]$textValue) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = $title; $d.Font = $fontUi; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.StartPosition = 'CenterParent'; $d.Width = 460; $d.ShowInTaskbar = $false
    $y = 12; $nameTb = $null; $textTb = $null
    if ($nameLabel) {
        $l = New-Object System.Windows.Forms.Label; $l.Text = $nameLabel; $l.Left = 12; $l.Top = $y; $l.AutoSize = $true; $d.Controls.Add($l); $y += 20
        $nameTb = New-Object System.Windows.Forms.TextBox; $nameTb.Left = 12; $nameTb.Top = $y; $nameTb.Width = 420; $nameTb.Text = $nameValue; $d.Controls.Add($nameTb); $y += 34
    }
    if ($textLabel) {
        $l2 = New-Object System.Windows.Forms.Label; $l2.Text = $textLabel; $l2.Left = 12; $l2.Top = $y; $l2.AutoSize = $true; $d.Controls.Add($l2); $y += 20
        $textTb = New-Object System.Windows.Forms.TextBox; $textTb.Left = 12; $textTb.Top = $y; $textTb.Width = 420; $textTb.Height = 90
        $textTb.Multiline = $true; $textTb.ScrollBars = 'Vertical'; $textTb.AcceptsReturn = $true; $textTb.Text = $textValue; $d.Controls.Add($textTb); $y += 100
    }
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'OK'; $ok.Left = 276; $ok.Top = $y; $ok.Width = 75; $ok.DialogResult = 'OK'
    $ca = New-Object System.Windows.Forms.Button; $ca.Text = 'Cancel'; $ca.Left = 357; $ca.Top = $y; $ca.Width = 75; $ca.DialogResult = 'Cancel'
    $d.Controls.Add($ok); $d.Controls.Add($ca); $d.AcceptButton = $ok; $d.CancelButton = $ca
    $d.ClientSize = New-Object System.Drawing.Size(446, ($y + 36))
    Theme-Walk $d
    $res = $d.ShowDialog($form)
    if ($res -ne 'OK') { return $null }
    $n = ''; $t = ''
    if ($nameTb) { $n = $nameTb.Text.Trim() }
    if ($textTb) { $t = $textTb.Text.Trim() }
    return [pscustomobject]@{ Name = $n; Text = $t }
}

# Submit dialog: description + checked file list. Returns $null or { Desc; Items }
function Show-SubmitDialog([string]$clName, [string]$desc, $items) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = "Submit changelist '" + $clName + "'"; $d.Font = $fontUi; $d.StartPosition = 'CenterParent'
    $d.Width = 760; $d.Height = 520; $d.MinimumSize = New-Object System.Drawing.Size(500, 360); $d.ShowInTaskbar = $false
    $l = New-Object System.Windows.Forms.Label; $l.Text = 'Description:'; $l.Dock = 'Top'; $l.Height = 20
    $tb = New-Object System.Windows.Forms.TextBox; $tb.Multiline = $true; $tb.Dock = 'Top'; $tb.Height = 90; $tb.ScrollBars = 'Vertical'; $tb.AcceptsReturn = $true; $tb.Text = $desc
    $l2 = New-Object System.Windows.Forms.Label; $l2.Text = 'Files (uncheck to leave them pending):'; $l2.Dock = 'Top'; $l2.Height = 24; $l2.TextAlign = 'BottomLeft'
    $cl = New-Object System.Windows.Forms.CheckedListBox; $cl.Dock = 'Fill'; $cl.CheckOnClick = $true; $cl.Font = $fontMono; $cl.HorizontalScrollbar = $true
    foreach ($p in $items) { [void]$cl.Items.Add(((Kind-Letter $p.Kind) + '  ' + $p.Path), $true) }
    $bar = New-Object System.Windows.Forms.Panel; $bar.Dock = 'Bottom'; $bar.Height = 40
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Submit'; $ok.Width = 90; $ok.Anchor = 'Top,Right'; $ok.Top = 8; $ok.Left = $bar.Width - 200
    $ca = New-Object System.Windows.Forms.Button; $ca.Text = 'Cancel'; $ca.Width = 90; $ca.Anchor = 'Top,Right'; $ca.Top = 8; $ca.Left = $bar.Width - 100; $ca.DialogResult = 'Cancel'
    $bar.Controls.Add($ok); $bar.Controls.Add($ca)
    $ok.Add_Click({
        if (-not $tb.Text.Trim()) { [void][System.Windows.Forms.MessageBox]::Show($d, 'A description is required.', 'Submit', 'OK', 'Warning'); return }
        if ($cl.CheckedIndices.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($d, 'No file checked.', 'Submit', 'OK', 'Warning'); return }
        $d.DialogResult = 'OK'; $d.Close()
    })
    $sz = New-Object System.Windows.Forms.Label; $sz.Dock = 'Bottom'; $sz.Height = 22; $sz.TextAlign = 'MiddleLeft'
    $sz.Text = 'Size: ' + (Size-Summary $items)
    $d.Controls.Add($cl); $d.Controls.Add($l2); $d.Controls.Add($tb); $d.Controls.Add($l); $d.Controls.Add($sz); $d.Controls.Add($bar)
    $d.CancelButton = $ca
    $d.Add_Shown({ $ok.Left = $bar.ClientSize.Width - 200; $ca.Left = $bar.ClientSize.Width - 100; $tb.Focus() })
    Theme-Walk $d
    if ($d.ShowDialog($form) -ne 'OK') { return $null }
    $sel = @(); foreach ($i in $cl.CheckedIndices) { $sel += $items[$i] }
    return [pscustomobject]@{ Desc = $tb.Text.Trim(); Items = $sel }
}

# Read-only text window (history)
function Show-TextDialog([string]$title, [string[]]$lines) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = $title; $d.Font = $fontUi; $d.StartPosition = 'CenterParent'; $d.Width = 820; $d.Height = 480; $d.ShowInTaskbar = $false
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Dock = 'Fill'; $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Both'; $tb.WordWrap = $false; $tb.Font = $fontMono
    $tb.Text = ($lines -join "`r`n")
    $bar = New-Object System.Windows.Forms.FlowLayoutPanel; $bar.Dock = 'Bottom'; $bar.Height = 38; $bar.FlowDirection = 'RightToLeft'; $bar.Padding = New-Object System.Windows.Forms.Padding(6)
    $bClose = New-Object System.Windows.Forms.Button; $bClose.Text = 'Close'; $bClose.DialogResult = 'Cancel'
    $bar.Controls.Add($bClose)
    $d.Controls.Add($tb); $d.Controls.Add($bar); $d.CancelButton = $bClose
    $d.Add_Shown({ $tb.SelectionLength = 0 })
    Theme-Walk $d
    [void]$d.ShowDialog($form)
}

# ---------------------------------------------------------------- pending changelists tree
$script:Paused = $false
$script:Offline = $false
$script:BaselineFresh = $false

$script:MaxRows = 1500
# OFPA actor files: one line per level (View menu, kept in settings; on unless turned off)
$script:GroupOfpa = ($settings.groupOfpa -ne $false)
function Build-Tree {
    if ($script:OpDepth -gt 0) { $script:TreeDirty = $true; return }
    $script:BuildCount++
    $bsw = [Diagnostics.Stopwatch]::StartNew()
    if (-not $script:ListPartial) { Write-PendingFile $script:Pending }; Write-ShelvedFile $script:ShelfMap
    $tFiles = $bsw.Elapsed.TotalMilliseconds
    # keep what the user selected across rebuilds (refresh, theme, outside changes)
    $keepSel = $null; if ($tv.SelectedNode -and $tv.SelectedNode.Tag) { $t = $tv.SelectedNode.Tag; $keepSel = [string]$t.Type + '|' + $(if ($t.Type -eq 'file') { $t.Item.Path } elseif ($t.Type -eq 'cl') { $t.Name } else { [string]$t.Path + [string]$t.Cl }) }
    $script:InBuild = $true; $tv.BeginUpdate()
    $tv.Nodes.Clear()
    $set = Pending-Set $script:Pending; $own = Owner-Index; $script:OwnIdx = $own; Rebuild-ShelvedIdx; $tPrep = $bsw.Elapsed.TotalMilliseconds
    $marks = ($script:LockIdx.Count + $script:IncomingIdx.Count + $script:ShelvedIdx.Count) -gt 0
    # grouped by branch: default, the changelists of the branch the workspace is on, then the other
    # branches' ones (by branch name), each group by number
    $cur = [string]$script:Branch
    $sorted = @($script:CLs | Sort-Object @{ Expression = { $b = $(if ($_.branch) { [string]$_.branch } else { $cur }); $(if ($b -ieq $cur) { '0' } else { '1' + $b.ToLowerInvariant() }) } }, @{ Expression = { [int]$_.id } })
    $names = @('default') + @($sorted | ForEach-Object { $_.name })
    foreach ($name in $names) {
        $items = Get-CLItems $script:Pending $name $own
        $stale = @(); $d = ''; $c = $null
        # row: "#12  [branch]  name" (bold), then the description (regular), then the counts (muted)
        if ($name -ne 'default') {
            $c = Find-CL $name
            $stale = Stale-Of $script:Pending $c $set
            $clBr = $(if ($c.branch) { [string]$c.branch } else { $cur })
            $label = '#' + $c.id + $(if ($clBr) { '  [' + $clBr + ']' } else { '' })
            if ($c.desc) { $d = ($c.desc -replace '\s+', ' ').Trim() }
            # name derived from the description: the description alone says it
            if (-not $d -or -not $name.StartsWith((Slug-Base (($c.desc -split "`n")[0])), [StringComparison]::OrdinalIgnoreCase)) { $label += '  ' + $name }
        } else { $label = 'default' + $(if ($cur) { '  [' + $cur + ']' } else { '' }) }
        $shs = @(); if ($script:ShelfMap -and $script:ShelfMap.ContainsKey($name.ToLowerInvariant())) { $shs = @($script:ShelfMap[$name.ToLowerInvariant()]) }
        $count = '   (' + $items.Count
        if ($stale.Count -gt 0) { $count += ' +' + $stale.Count + ' stale' }
        if ($shs.Count -gt 0) { $count += ', ' + $shs.Count + ' shelved' }
        $count += ')'
        $n = [System.Windows.Forms.TreeNode]::new(($label + $(if ($d) { '   ' + $d } else { '' }) + $count))
        $n.Tag = [pscustomobject]@{ Type = 'cl'; Name = $name; Stale = $stale.Count; Desc = $d }
        Set-Row $n $label ($count.Trim())
        Set-Icon $n $(if ($name -eq 'default') { 'cldef' } else { 'cl' })
        # OFPA actor files: one line per level instead of one per file
        $plainItems = @($items); $ofpa = @()
        if ($script:GroupOfpa) { $so = Split-Ofpa $items; $plainItems = @($so.Plain); $ofpa = @($so.Groups) }
        # a huge list freezes the TreeView (48k rows = 80 s): show the first ones, the rest stay in the changelist
        $shown = 0; $batch = New-Object 'System.Collections.Generic.List[System.Windows.Forms.TreeNode]'
        foreach ($p in $plainItems) {
            if ($shown -ge $script:MaxRows) {
                $more = [System.Windows.Forms.TreeNode]::new(('+' + ($plainItems.Count - $shown) + ' more'))
                $more.Tag = [pscustomobject]@{ Type = 'more'; Cl = $name }; $more.ForeColor = $script:Pal.Stale; $more.NodeFont = $fontUi; Set-Icon $more 'none'
                if ($batch.Count) { $n.Nodes.AddRange($batch.ToArray()); $batch.Clear() }
                [void]$n.Nodes.Add($more); break
            }
            $shown++
            # hot loop (thousands of rows): no helper calls, same result as Set-Row / Set-Icon / Pending-IconKey
            $k = $script:KindCache[[string]$p.Kind]; if (-not $k) { $k = Kind-Letter $p.Kind }
            $pp = [string]$p.Path; $ix = $pp.LastIndexOf('/')
            $leaf = $(if ($ix -lt 0) { $pp } else { $pp.Substring($ix + 1) }); $dir = $(if ($ix -lt 0) { '' } else { $pp.Substring(0, $ix) })
            # a name with a dot is taken as a file without asking the disk
            $ik = 'file-' + $k; if ($leaf.IndexOf('.') -lt 0 -and [System.IO.Directory]::Exists([System.IO.Path]::Combine($script:Root, $pp.Replace('/', '\')))) { $ik = 'folder-' + $k }
            $f = [System.Windows.Forms.TreeNode]::new($(if ($dir) { $leaf + '   ' + $dir } else { $leaf }))
            $f.Tag = [pscustomobject]@{ Type = 'file'; Item = $p; Cl = $name; Main = $leaf; Sub = $dir }
            if ($marks) { $fs = File-State $pp; if ($fs.Flags) { $ik = State-IconKey $ik.StartsWith('folder') $k $fs.Flags } }
            $f.ToolTipText = $pp; $f.ForeColor = $colKind[$k]; $f.ImageKey = $ik; $f.SelectedImageKey = $ik; $f.NodeFont = $fontUi
            $batch.Add($f)
        }
        if ($batch.Count) { $n.Nodes.AddRange($batch.ToArray()); $batch.Clear() }
        foreach ($og in $ofpa) {
            $k = Kind-Letter (@($og.Items)[0].Kind); if (@($og.Items | Where-Object { (Kind-Letter $_.Kind) -ne $k }).Count) { $k = 'M' }
            $f = [System.Windows.Forms.TreeNode]::new($og.Name)
            $f.Tag = [pscustomobject]@{ Type = 'ofpa'; Items = @($og.Items); Keys = @($og.Items | ForEach-Object { $_.Path }); Folder = $og.Folder; Cl = $name }
            Set-Row $f ($og.Name + '   OFPA ' + $og.What) (Kinds-Text $og.Items)
            $f.ToolTipText = $og.Folder + "`r`nOne line for this level's actor files (View > OFPA files: one line per level)"
            $f.ForeColor = $colKind[$k]; Set-Icon $f ('folder-' + $k); $f.NodeFont = $fontUi
            [void]$n.Nodes.Add($f)
        }
        # Entries kept although dv does not report them (committed elsewhere, or sync paused)
        foreach ($sp in $stale) {
            $f = [System.Windows.Forms.TreeNode]::new($sp)
            $f.Tag = [pscustomobject]@{ Type = 'stale'; Path = $sp; Cl = $name }
            Set-Row $f (Path-Leaf $sp) ((Path-Dir $sp) + '   no change'); $f.ToolTipText = $sp + "`r`nIn this changelist, no change (same as depot): submitted, reverted or saved unchanged. Right-click > Remove"
            $sst = File-State $sp; Set-Icon $f (State-IconKey $false 'C' $sst.Flags)
            $f.ForeColor = $script:Pal.Stale
            $f.NodeFont = $fontUi
            [void]$n.Nodes.Add($f)
        }
        # Shelves of this changelist (collapsed): local ones list their files
        foreach ($sh in $shs) {
            # "Shelved files (n)" under the changelist; shelf name in the tooltip
            $label = 'Shelved files' + $(if ($sh.Count -ge 0) { ' (' + $sh.Count + ')' } else { '' }) + '   ' + $(if ($sh.Local) { 'local' } else { 'Diversion' }) + $(if ($sh.Created) { ', ' + $sh.Created } else { '' })
            $sn = [System.Windows.Forms.TreeNode]::new($label)
            $sn.ToolTipText = 'shelf ' + $(if ($sh.Local) { $sh.Id } else { $sh.Name + ' (' + $sh.Id + ')' })
            $sn.Tag = [pscustomobject]@{ Type = 'shelf'; Shelf = $sh; Cl = $name }; $sn.NodeFont = $fontUi
            Set-Row $sn ('Shelved files' + $(if ($sh.Count -ge 0) { ' (' + $sh.Count + ')' } else { '' })) ($(if ($sh.Local) { 'local' } else { 'Diversion' }) + $(if ($sh.Created) { ', ' + $sh.Created } else { '' }))
            $sn.ForeColor = $script:Pal.Shelf; Set-Icon $sn 'shelf'
            $shFiles = @($sh.Files); $shGroups = @()
            if ($script:GroupOfpa) { $so = Split-Ofpa $shFiles; $shFiles = @($so.Plain); $shGroups = @($so.Groups) }
            foreach ($og in $shGroups) {
                $k = Kind-Letter (@($og.Items)[0].Kind)
                $fn = [System.Windows.Forms.TreeNode]::new($og.Name)
                $fn.Tag = [pscustomobject]@{ Type = 'shelfgroup'; Paths = @($og.Items | ForEach-Object { $_.Path }); Keys = @($og.Items | ForEach-Object { 'shelf|' + [string]$sh.Id + '|' + $_.Path }); Cl = $name; ShelfId = [string]$sh.Id; Folder = $og.Folder }
                Set-Row $fn ($og.Name + '   OFPA ' + $og.What) (Kinds-Text $og.Items)
                $fn.ToolTipText = $og.Folder; $fn.NodeFont = $fontUi; $fn.ForeColor = $script:Pal.Muted; Set-Icon $fn ('folder-' + $k)
                [void]$sn.Nodes.Add($fn)
            }
            foreach ($sf in $shFiles) {
                $k = Kind-Letter $sf.Kind
                $fn = [System.Windows.Forms.TreeNode]::new($sf.Path)
                $fn.Tag = [pscustomobject]@{ Type = 'shelffile'; Path = $sf.Path; Cl = $name; ShelfId = [string]$sh.Id }; $fn.NodeFont = $fontUi
                Set-Row $fn (Path-Leaf $sf.Path) (Path-Dir $sf.Path); $fn.ToolTipText = $sf.Path
                $fn.ForeColor = $script:Pal.Muted; Set-Icon $fn ('file-' + $k)
                [void]$sn.Nodes.Add($fn)
            }
            [void]$n.Nodes.Add($sn)
        }
        [void]$tv.Nodes.Add($n)
    }
    $tNodes = $bsw.Elapsed.TotalMilliseconds
    $tv.ExpandAll()
    foreach ($cn in $tv.Nodes) {
        if ($script:ClosedCLs.Contains([string]$cn.Tag.Name)) { $cn.Collapse() }
        if ($keepSel -eq ('cl|' + $cn.Tag.Name)) { $tv.SelectedNode = $cn }
        foreach ($x in $cn.Nodes) {
            if ($x.Tag.Type -eq 'shelf') { if ($script:OpenShelves.Contains([string]$x.Tag.Shelf.Id)) { $x.Expand() } else { $x.Collapse() } }
            if ($x.Tag.Type -eq 'file') {
                if ($keepSel -eq ('file|' + $x.Tag.Item.Path)) { $tv.SelectedNode = $x }
            }
        }
    }
    if ($tv.Nodes.Count -gt 0) { $tv.Nodes[0].EnsureVisible() }
    $tExp = $bsw.Elapsed.TotalMilliseconds
    $tv.EndUpdate(); $script:InBuild = $false
    Write-Timing ('build-tree parts: files ' + [int]$tFiles + ', clear+index ' + [int]($tPrep - $tFiles) + ', nodes ' + [int]($tNodes - $tPrep) + ', expand ' + [int]($tExp - $tNodes) + ', draw') ($bsw.Elapsed.TotalMilliseconds - $tExp)
}

$script:Shelves = @(); $script:ShelfMap = @{}
$script:OpenShelves = New-Object 'System.Collections.Generic.HashSet[string]'
$script:ClosedCLs = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($x in @($settings.openShelves)) { if ($x) { [void]$script:OpenShelves.Add([string]$x) } }
foreach ($x in @($settings.closedCls)) { if ($x) { [void]$script:ClosedCLs.Add([string]$x) } }
# Local shelves + last known Diversion shelves, grouped by changelist (creates missing changelists)
function Load-Shelves {
    $script:Shelves = @(@(Get-LocalShelves) + @(Read-DvShelfCache))
    $script:ShelfMap = Map-Shelves $script:Shelves
    Queue-ShelfFiles
}
function Apply-DvShelves($r) {
    if ($r.Code -ne 0) { return }
    $list = @(Read-Shelves $r.Lines)
    Save-DvShelfCache $list
    # redrawn only when the list changed
    $before = (@($script:Shelves | ForEach-Object { [string]$_.Id + '=' + [string]$_.Count }) -join '|')
    Load-Shelves
    if ((@($script:Shelves | ForEach-Object { [string]$_.Id + '=' + [string]$_.Count }) -join '|') -ne $before) { Build-Tree }
}
# Diversion shelves whose file list is not known yet: `dv shelf show` in the background, one shelf
# at a time (read-only, works offline); each shelf tried once per session
$script:ShelfQueue = New-Object System.Collections.Queue; $script:ShelfFetching = ''
$script:ShelfTried = New-Object 'System.Collections.Generic.HashSet[string]'
function Queue-ShelfFiles {
    if (-not $script:Root) { return }
    foreach ($sh in @($script:Shelves)) {
        if ($sh.Local -or $sh.Count -ge 0 -or -not $script:ShelfTried.Add([string]$sh.Id)) { continue }
        $script:ShelfQueue.Enqueue([string]$sh.Id)
    }
    Next-ShelfFiles
}
function Next-ShelfFiles {
    if ($script:ShelfFetching -or $script:ShelfQueue.Count -eq 0) { return }
    $script:ShelfFetching = [string]$script:ShelfQueue.Dequeue()
    Start-DvAsync @('shelf', 'show', $script:ShelfFetching) 'Apply-ShelfFiles' $true $true
}
function Apply-ShelfFiles($r) {
    $id = $script:ShelfFetching; $script:ShelfFetching = ''
    if ($r.Code -eq 0 -and $id) { Save-ShelfFiles $id (Parse-Status $r.Lines) }
    if ($script:ShelfQueue.Count -eq 0) { Load-Shelves; Build-Tree } else { Next-ShelfFiles }
}
# Unshelve into a changelist ($cl: the shelf's own, or any other). $only: some of its files.
# Diversion shelves go online for this only, then back offline. Asks only when it would overwrite
# files you have changed.
# Files Unreal (or another program) holds open cannot be written: say so before anything happens
# (no going online for nothing). $true = stopped.
function Stop-IfLocked([string[]]$paths, [string]$what) {
    $l = @($paths | Where-Object { $_ -and (Test-Locked $_) })
    if ($l.Count -eq 0) { return $false }
    $list = ($l | Select-Object -First 12) -join "`r`n"; if ($l.Count -gt 12) { $list += "`r`n... and " + ($l.Count - 12) + " more" }
    & $script:OnSay ($what + ' not done: ' + $l.Count + ' file(s) open in Unreal or another program') 'Red'
    [void][System.Windows.Forms.MessageBox]::Show($form, ($what + " not done, nothing was changed.`r`n`r`nThese " + $l.Count + " file(s) are open in Unreal (or another program), so they cannot be written now:`r`n`r`n" + $list), $what, 'OK', 'Warning')
    return $true
}

# Before writing $paths: files Unreal holds are released through the dvcl link (no restart), unless
# one has unsaved changes in Unreal (then nothing happens). $true = go on. $script:UeUsed = reload after.
$script:UeUsed = $false
# size + time of each file before the write: after it, Unreal reloads only the files that changed
function File-Stamp([string]$rel) {
    $f = Full-Path $rel
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return 'none' }
    $i = Get-Item -LiteralPath $f; return ([string]$i.Length + ':' + $i.LastWriteTimeUtc.Ticks)
}
function Ue-StampNow([string]$rel) { $s = File-Stamp $rel; if ($script:UeStamp[$rel] -and ([string]$script:UeStamp[$rel]).Split(':').Count -gt 2) { $s += ':' + (File-Hash $rel) }; return $s }
function Ue-Prepare([string[]]$paths, [string]$what) {
    $script:UeUsed = $false
    $paths = @($paths | Where-Object { $_ })
    $script:UeStamp = @{}; foreach ($p in $paths) { $script:UeStamp[$p] = File-Stamp $p }
    $eng0 = Find-UeEngine; if ($eng0) { $script:UeEngineSeen = $eng0 }
    $script:UeEditor = [bool]$eng0
    $locked = @($paths | Where-Object { Test-Locked $_ })
    # files Unreal has loaded: content hash too, so a rewrite with the same size and time still counts
    foreach ($p in $locked) { $script:UeStamp[$p] = (File-Stamp $p) + ':' + (File-Hash $p) }
    if ($locked.Count -eq 0) { $script:UeUsed = $script:UeEditor; return $true }
    if (-not $script:UeEditor) { return (-not (Stop-IfLocked $locked $what)) }
    $script:UeRel = $null
    Run-Busy { $script:UeRel = Ue-Release $locked } 'Asking Unreal to release the files'
    $r = $script:UeRel
    if (-not $r) { return $false }
    if ($r.Unsaved.Count) {
        $list = ($r.Unsaved | Select-Object -First 12) -join "`r`n"
        [void][System.Windows.Forms.MessageBox]::Show($form, ($what + " not done, nothing was changed.`r`n`r`nThese assets have unsaved changes in Unreal. Save them (or revert them there), then try again:`r`n`r`n" + $list), $what, 'OK', 'Warning')
        return $false
    }
    if ($r.State -eq 'nolink') { & $script:OnSay 'Unreal holds these files and the dvcl link is not installed: Tools > Unreal link (install once, then restart Unreal).' 'Yellow' }
    elseif ($r.State -ne 'ok') { & $script:OnSay ('Unreal link: ' + $r.State + ' (see dvcl.log)') 'Yellow' }
    $script:UeUsed = ($r.State -eq 'ok')
    # whatever is still held (no link, another program): stop here, Unreal takes back what it let go
    if (Stop-IfLocked $locked $what) {
        if ($r.Released.Count) { $script:UeRel2 = $r.Released; Run-Busy { Ue-Reload $script:UeRel2 } 'Unreal reloading the assets' }
        $script:UeUsed = $false; return $false
    }
    return $true
}
# After writing: the editor reloads what it had loaded and rescans the files
function Ue-Finish([string[]]$paths) {
    if (-not $script:UeUsed) { return }
    $script:UeUsed = $false
    $script:UePaths = @(@($paths) | Where-Object { $_ -and (-not $script:UeStamp -or -not $script:UeStamp.ContainsKey($_) -or (Ue-StampNow $_) -ne $script:UeStamp[$_]) })
    Write-Log ('unreal: ' + $script:UePaths.Count + ' of ' + @($paths).Count + ' file(s) changed, reloaded')
    if ($script:UePaths.Count -eq 0) { return }
    Run-Busy { Ue-Reload $script:UePaths } 'Unreal reloading the changed assets'
}

function Do-Unshelve($sh, [string]$cl, [string[]]$only) {
    if (Op-Busy) { return }
    if (-not $cl) { $cl = 'default' }
    # a Diversion shelf is applied whole (the others are put back after): all its files get written
    $writes = @(@($sh.Files) | ForEach-Object { $_.Path } | Where-Object { $sh.Local -eq $false -or -not $only -or $only -icontains $_ })
    $files = @($sh.Files); if ($only) { $files = @($files | Where-Object { $only -icontains $_.Path }) }
    $mine = @($files | Where-Object { $script:PendingByPath.ContainsKey($_.Path) } | ForEach-Object { $_.Path })
    if ($mine.Count) {
        $list = ($mine | Select-Object -First 12) -join "`r`n"; if ($mine.Count -gt 12) { $list += "`r`n... and " + ($mine.Count - 12) + " more" }
        if (-not (Ask-YesNo ("These " + $mine.Count + " file(s) have your own changes; unshelving overwrites them (yours are copied to .dvcl\get-backup first):`r`n`r`n" + $list) 'Unshelve')) { return }
    }
    Begin-Op ('Unshelving ' + $(if ($sh.Local) { $sh.Id } else { $sh.Name }) + ' into ' + $(if ($cl -ieq 'default') { 'default' } else { (CL-Label (Find-CL $cl)) }))
    try {
    # asked first: Unreal only lets go of the files once the answer is yes
    if (-not (Ue-Prepare $writes 'Unshelve')) { return }
    if ($mine.Count) {
        $script:UnMine = $mine; $script:UnBkOk = $false
        Run-Busy { $bk = Backup-Files $script:UnMine 'unshelve'; if ($bk) { Say ('Your versions copied to ' + $bk) 'Gray' }; $script:UnBkOk = $true } 'Copying your versions'
        if (-not $script:UnBkOk) { Ue-Finish $writes; return }
    }
    $script:UnSh = $sh; $script:UnOnly = $only; $script:UnCl = $cl; $script:UnDone = $null
    try {
        if ($sh.Local) {
            Run-Busy { Apply-LocalShelf $script:UnSh.Id $script:UnOnly; $script:UnDone = $files } 'Unshelving'
        } else {
            if (-not (Ensure-Online 'Unshelve')) { Back-Offline; return }
            # Unreal takes the files back right after the write, before sync is paused again
            try { Run-Busy { $script:UnDone = Apply-DvShelf $script:UnSh $script:UnOnly } 'Unshelving' }
            finally { try { Ue-Finish $writes } finally { Back-Offline } }
        }
    } finally { Ue-Finish $writes }
    if ($script:UnDone -and $cl -ine 'default') { Run-Busy { Move-ToCL $script:UnCl @($script:UnDone) } 'Moving the files to the changelist' }
    Refresh-All
    } finally { End-Op }
}
function Do-DeleteShelf($sh) {
    if (Op-Busy) { return }
    $label = $(if ($sh.Local) { $sh.Id } else { $sh.Name })
    if (-not (Ask-YesNo ("Delete shelf '" + $label + "'? Cannot be undone.") 'Delete shelf')) { return }
    Begin-Op ('Deleting shelf ' + $label)
    try {
    if ($sh.Local) { Run-Busy { Delete-LocalShelf $sh.Id } }
    else {
        if (-not (Ensure-Online 'Delete shelf')) { Back-Offline; return }
        try { Run-Busy { Delete-Shelf $sh.Id } 'Deleting the shelf' } finally { Back-Offline }
    }
    Refresh-All
    } finally { End-Op }
}

function Total-Entries { $t = 0; foreach ($c in $script:CLs) { $t += $c.files.Count }; return $t }

# ---------------------------------------------------------------- background dv runs
# dv status can wait a minute for Diversion to finish syncing; dv ls takes seconds. These run in a
# background runspace so the window stays usable; a timer hands the result to a function by name.
# Self-check runs them inline ($script:SyncMode) so its checks see the results.
$script:Jobs = New-Object System.Collections.ArrayList
$script:SyncMode = $false
$script:DvJobScript = {
    param($root, [string[]]$a)
    $ErrorActionPreference = 'Continue'
    Set-Location -LiteralPath $root
    try { $o = @(& dv @a 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE }
    catch { $o = @('dv could not be started: ' + $_.Exception.Message + ' (is Diversion installed and dv in PATH?)'); $c = 9009 }
    [pscustomobject]@{ Out = $o; Code = $c }
}.ToString()

# $busy: text shown while it runs, with the window locked ('' = quiet check, window stays usable)
function Start-DvAsync([string[]]$a, [string]$onDone, [bool]$quiet, [bool]$logLines, [string]$busy = '') {
    Write-Log ("RUN dv " + ($a -join ' ') + "   (background)")
    $sw = [Diagnostics.Stopwatch]::StartNew()
    if ($busy) { Begin-Busy $busy }
    if ($script:SyncMode) {
        $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        Push-Location -LiteralPath $script:Root
        try { $out = @(& dv @a 2>&1 | ForEach-Object { "$_" }); $code = $LASTEXITCODE }
        catch { $out = @('dv could not be started: ' + $_.Exception.Message); $code = 9009 }
        finally { Pop-Location; $ErrorActionPreference = $prev }
        try { & $onDone (Finish-Dv $a $out ([int]$code) $quiet $logLines $sw.Elapsed.TotalMilliseconds) }
        finally { if ($busy) { End-Busy } }
        return
    }
    try {
        $ps = [powershell]::Create()
        [void]$ps.AddScript($script:DvJobScript).AddArgument($script:Root).AddArgument([string[]]$a)
        $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Args = $a; Done = $onDone; Raw = $false; Quiet = $quiet; LogLines = $logLines; Sw = $sw; Busy = [bool]$busy }
    } catch { if ($busy) { End-Busy }; throw }
    [void]$script:Jobs.Add($job)
    $jobTimer.Start()
}

# Offline folder scan in a background runspace: runs src\dvcl-scan.ps1 (same engine)
# Pending list right after dvcl paused sync: Diversion's last list as offline scan would give it
function Pending-FromLast($known) {
    $res = New-Object System.Collections.ArrayList
    foreach ($p in @($known)) {
        $k = Kind-Letter $p.Kind; $ex = Test-Path -LiteralPath (Full-Path $p.Path)
        if ($k -eq 'D') { if (-not $ex) { [void]$res.Add([pscustomobject]@{ Index = $res.Count + 1; Kind = 'Deleted'; Path = $p.Path; Old = $null }) } }
        elseif ($ex) { [void]$res.Add([pscustomobject]@{ Index = $res.Count + 1; Kind = $(if ($k -eq 'A') { 'New' } else { 'Modified' }); Path = $p.Path; Old = $null }) }
    }
    return $res
}
$script:PausedAt = $null
function Start-ScanAsync {
    if ($script:PausedAt -and ((Get-Date) - $script:PausedAt).TotalSeconds -lt 60 -and (Test-OfflineFlag)) {
        $script:PausedAt = $null
        $f = Pending-FromLast (Read-LastStatus)
        Write-Log ('offline scan skipped: sync paused just now, ' + $f.Count + ' pending from Diversion')
        Apply-Scan ([pscustomobject]@{ Files = $f; Fresh = $false; Error = $null })
        return
    }
    $script:PausedAt = $null
    if ($script:SyncMode) {
        Begin-Busy 'Scanning folder'
        try { $f = Get-OfflinePending; Apply-Scan ([pscustomobject]@{ Files = $f; Fresh = [bool]$script:BaselineFresh; Error = $null }) }
        catch { Apply-Scan ([pscustomobject]@{ Files = @(); Fresh = $false; Error = $_.Exception.Message }) }
        finally { End-Busy }
        return
    }
    $ps = [powershell]::Create()
    [void]$ps.AddCommand((Join-Path $PSScriptRoot 'dvcl-scan.ps1')).AddParameter('Workspace', $script:Root)
    $lock = -not $script:QuietRefresh
    if ($lock) { Begin-Busy 'Scanning folder' }
    $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Args = @('(folder scan)'); Done = 'Apply-Scan'; Raw = $true; Quiet = $true; LogLines = $false; Sw = [Diagnostics.Stopwatch]::StartNew(); Busy = $lock }
    [void]$script:Jobs.Add($job)
    $jobTimer.Start()
}

$jobTimer = New-Object System.Windows.Forms.Timer
$jobTimer.Interval = 150
$jobTimer.Add_Tick({
    foreach ($j in @($script:Jobs)) {
        if (-not $j.Handle.IsCompleted) { continue }
        [void]$script:Jobs.Remove($j)
        $res = $null
        try { $o = $j.PS.EndInvoke($j.Handle); if ($o.Count -gt 0) { $res = $o[0] } }
        catch { if ($j.Raw) { $res = [pscustomobject]@{ Files = @(); Fresh = $false; Error = $_.Exception.Message } } else { $res = [pscustomobject]@{ Out = @('background dv failed: ' + $_.Exception.Message); Code = 9009 } } }
        finally { $j.PS.Dispose() }
        if ($j.Raw) {
            if ($null -eq $res -or $null -eq $res.PSObject.Properties['Files']) { $res = [pscustomobject]@{ Files = @(); Fresh = $false; Rows = @(); Graph = $null; Error = 'background job returned nothing' } }
            try { & $j.Done $res } catch { & $script:OnSay ('ERROR: ' + $_.Exception.Message) 'Red' }
            finally { if ($j.Busy) { End-Busy } }
            continue
        }
        if ($null -eq $res) { $res = [pscustomobject]@{ Out = @('dv returned nothing'); Code = 9009 } }
        try { & $j.Done (Finish-Dv $j.Args @($res.Out) ([int]$res.Code) $j.Quiet $j.LogLines $j.Sw.Elapsed.TotalMilliseconds) }
        catch { & $script:OnSay ('ERROR: ' + $_.Exception.Message) 'Red' }
        finally { if ($j.Busy) { End-Busy } }
    }
    if ($script:Jobs.Count -eq 0) { $jobTimer.Stop() }
})

# While Diversion is still syncing, re-read the status every 4 s until it is done
$pollTimer = New-Object System.Windows.Forms.Timer
$pollTimer.Interval = 4000; $script:PollN = 0; $script:AutoPoll = $false; $script:SideAt = $null
$pollTimer.Add_Tick({ $pollTimer.Stop(); $script:AutoPoll = $true; Refresh-All })

# ---------------------------------------------------------------- state bar
$script:Mode = ''
$script:Head = ''
$script:ModeText = @{
    'offline' = 'Nothing syncs. Submit and Get latest go online, then back.'
    'online'  = 'Syncing to your private workspace.'
    'down'    = 'Diversion app closed or no network.'
    'busy'    = ''
    'loading' = ''
}
function Set-Mode([string]$state, [string]$desc) {
    $script:Mode = $state
    switch ($state) {
        'offline' { $script:ModeShown = 'OFFLINE'; $script:ModeIcon = 'offline'; $modeLbl.Tag = $(if (Safety-On) { '' } else { 'on' }) }
        'online'  { $script:ModeShown = 'ONLINE'; $script:ModeIcon = 'online'; $modeLbl.Tag = 'off' }
        'busy'    { $script:ModeShown = 'BUSY'; $script:ModeIcon = 'busy'; $modeLbl.Tag = '' }
        'down'    { $script:ModeShown = 'NO DIVERSION'; $script:ModeIcon = 'down'; $modeLbl.Tag = 'retry' }
        default   { $script:ModeShown = '...'; $script:ModeIcon = 'loading'; $modeLbl.Tag = '' }
    }
    $modeBar.BackColor = $script:Pal.Bar; $modeLine.BackColor = $script:Pal.BarLine; $modeLineTop.BackColor = $script:Pal.BarLine; $modeSep.BackColor = $script:Pal.BarLine
    $modeDesc.ForeColor = $script:Pal.Muted
    $tip = @{ 'on' = 'Offline: nothing syncs. Click to CONNECT (resume sync).'; 'off' = 'Online: syncing to your private workspace. Click to DISCONNECT (pause sync).'; 'retry' = 'Diversion app closed or no network. Click to RETRY.' }[[string]$modeLbl.Tag]
    if (-not $tip) { $tip = $(if ($state -eq 'offline') { 'Offline, and Stay offline is on (Tools): dvcl goes online only for an action (Submit, Get latest...), then back.' } else { 'dvcl is working.' }) }
    $modeTip.SetToolTip($modeLbl, $tip)
    Paint-ModeBtn
    if (-not $desc) { $desc = $script:ModeText[$state] }
    $modeDesc.Text = $desc
    [System.Windows.Forms.Application]::DoEvents()
}
# the connection button: state at rest; on hover (when a click does something) the action and its result icon
function Paint-ModeBtn {
    $act = [string]$modeLbl.Tag
    if ($script:ModeHover -and $act -and $modeLbl.Enabled) {
        $modeLbl.Text = @{ 'on' = 'CONNECT'; 'off' = 'DISCONNECT'; 'retry' = 'RETRY' }[$act]
        $script:ModeImage = $script:ConnIcons[@{ 'on' = 'online'; 'off' = 'offline'; 'retry' = 'busy' }[$act]]
        $modeLbl.BackColor = $script:Pal.BarHover
    } else {
        $modeLbl.Text = $script:ModeShown; $script:ModeImage = $script:ConnIcons[[string]$script:ModeIcon]; $modeLbl.BackColor = $script:Pal.Bar
    }
    # wide enough for the longest word it shows (DISCONNECT / NO DIVERSION): the bar does not jump on hover
    $modeLbl.Width = 44 + [Math]::Max([System.Windows.Forms.TextRenderer]::MeasureText('NO DIVERSION', $script:ModeFont).Width, [System.Windows.Forms.TextRenderer]::MeasureText([string]$modeLbl.Text, $script:ModeFont).Width)
    $modeLbl.Invalidate()
    $modeLbl.Cursor = $(if ($act) { [System.Windows.Forms.Cursors]::Hand } else { [System.Windows.Forms.Cursors]::Default })
}
$modeLbl.Add_Click({
    $script:ModeHover = $false; Paint-ModeBtn
    switch ([string]$modeLbl.Tag) { 'on' { Do-Sync $true } 'off' { Do-Sync $false } 'retry' { Refresh-All } default { } }
})

# "main @ dv.commit.52 - branch: up to date / NEW COMMITS / checked when online"
function Set-BranchInfo {
    if (-not $script:Branch) { $branchLbl.Text = ''; return }
    $h = ''
    if ($script:Offline) { $h = '' }
    elseif ($script:Head -and $script:WsCommit) { if ($script:Head -eq $script:WsCommit) { $h = 'up to date' } else { $h = 'NEW COMMITS' } }
    $branchLbl.Text = $(if ($script:WsCommit) { '@ ' + $script:WsCommit } else { '' }) + $(if ($h) { '  -  ' + $h } else { '' })
    $script:ChipBranch = $script:Branch
    $chipBox.Width = 34 + [System.Windows.Forms.TextRenderer]::MeasureText($script:Branch, $script:ChipFont).Width; $chipBox.Invalidate()
    $modeTip.SetToolTip($chipBox, 'The workspace is on branch ' + $script:Branch + ' (synced to it). Its color tints this bar chip.')
    if ($ddBranch) { $ddBranch.Text = 'Branch: ' + $script:Branch }
    # the changelists keep the normal background: their icons carry the branch color
    if ($tv.BackColor.ToArgb() -ne $script:Pal.Input.ToArgb()) { $tv.BackColor = $script:Pal.Input; $tv.Invalidate() }
    if ($script:BrRowsShown) { Show-BranchRows }
    $branchLbl.ForeColor = $(if ($h -like '*NEW COMMITS*') { $script:Pal.Link } else { $script:Pal.Fore })
    if ($h -eq 'NEW COMMITS') { Start-Incoming }
}

# ---------------------------------------------------------------- refresh
$script:StatusRunning = $false
$script:RefreshAgain = $false
$script:WsCommit = ''

# Reads the status in the background (dv status --nowait: answers at once, no wait for sync)
# $quiet: refresh by itself after a file change (no lock, no busy bar, tree redrawn only if it changed)
function Refresh-All([bool]$quiet = $false) {
    if (-not $script:Root) { $statusLbl.Text = 'No Diversion repo selected (Repo...)'; $tv.Nodes.Clear(); return }
    if ($script:StatusRunning) { if (-not $quiet) { $script:RefreshAgain = $true }; return }
    if (-not $script:SyncMode -and (-not $script:FsWatch -or $script:FsWatch.Path -ne $script:Root)) { Start-FsWatch }
    Load-Db
    $script:StatusRunning = $true; $script:QuietRefresh = $quiet
    if (-not $quiet) { $statusLbl.Text = 'Reading status' }
    if (-not $script:Mode) { Set-Mode 'loading' '' }
    # Offline (dvcl paused sync): Diversion is not asked at all (its first answer takes ~20 s);
    # branch/commit come from the last online read, files from the folder scan.
    if (Test-OfflineFlag) {
        $h = Read-LastHead
        Write-Log 'offline: dv status skipped'
        $script:LastStatusArgs = @('(offline, not asked)')
        Apply-Status ([pscustomobject]@{ Code = 0; SyncBusy = $false; Lines = @(('On branch ' + $h.Branch), ('Cloud workspace is over commit ' + $h.Commit), 'Workspace sync is paused.') })
        return
    }
    $script:LastStatusArgs = Status-Args $false
    Start-DvAsync $script:LastStatusArgs 'Apply-Status' $true $true $(if ($quiet) { '' } else { 'Reading status' })
}

# ---------------------------------------------------------------- up to date by itself
# A watcher on the workspace folder (compiled helper: every file event is filtered off the window's
# thread, nothing per event reaches the window). Unreal's busy folders (Saved, Intermediate,
# DerivedDataCache) and dvcl / Diversion data are left out. Every second the window asks "anything
# changed?"; 2 s after the last change (and at most every 10 s) the list is refreshed in the
# background: no lock, the tree is redrawn only if the list changed. Hidden window: when shown.
$script:FsNoise = @('/.dvcl/', '/.diversion/', '/saved/', '/intermediate/', '/deriveddatacache/', '/.vs/', '/.git/')
$script:FsDirty = $false; $script:FsWatch = $null; $script:FsLast = [datetime]::MinValue; $script:FsRefreshed = [datetime]::MinValue
$script:FsSource = @'
using System; using System.IO; using System.Threading;
namespace DvclNative {
  public class FolderWatch : IDisposable {
    FileSystemWatcher w; string root; string[] noise; int dirty; public string LastPath = "";
    readonly System.Collections.Generic.Dictionary<string, bool> seen = new System.Collections.Generic.Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase); bool many;
    public string Path { get { return root; } }
    public FolderWatch(string root, string[] noise) {
      this.root = root; this.noise = noise;
      w = new FileSystemWatcher(root); w.IncludeSubdirectories = true; w.InternalBufferSize = 65536;
      w.NotifyFilter = NotifyFilters.FileName | NotifyFilters.DirectoryName | NotifyFilters.LastWrite | NotifyFilters.Size;
      // a folder's own "changed" only says that something in it did: that file has its own event
      w.Changed += (s, e) => { if (!Directory.Exists(e.FullPath)) Check(e.FullPath); }; w.Created += On; w.Deleted += On;
      w.Renamed += (s, e) => { Check(e.FullPath); Check(e.OldFullPath); };
      w.Error += (s, e) => { lock (seen) { many = true; } LastPath = "(too many changes at once)"; Interlocked.Exchange(ref dirty, 1); };
      w.EnableRaisingEvents = true;
    }
    void On(object s, FileSystemEventArgs e) { Check(e.FullPath); }
    public static bool IsNoise(string rel, string[] noise) {
      string r = "/" + rel.Replace('\\', '/').ToLowerInvariant() + "/";
      foreach (var n in noise) if (r.Contains(n)) return true;
      return false;
    }
    void Check(string full) {
      string rel = full.StartsWith(root, StringComparison.OrdinalIgnoreCase) ? full.Substring(root.Length) : full;
      if (IsNoise(rel, noise)) return;
      lock (seen) { if (seen.Count < 40) seen[rel.Replace('\\', '/').TrimStart('/')] = true; else many = true; }
      LastPath = rel; Interlocked.Exchange(ref dirty, 1);
    }
    public bool Take() { return Interlocked.Exchange(ref dirty, 0) == 1; }
    // the paths changed since the last call; null = more than 40
    public string[] TakePaths() { lock (seen) { string[] r = null; if (!many) { r = new string[seen.Count]; seen.Keys.CopyTo(r, 0); } seen.Clear(); many = false; return r; } }
    public void Dispose() { try { w.EnableRaisingEvents = false; w.Dispose(); } catch { } }
  }
}
'@
function Fs-Noise([string]$rel) {
    $r = '/' + $rel.ToLowerInvariant().Replace('\', '/') + '/'
    foreach ($d in $script:FsNoise) { if ($r.Contains($d)) { return $true } }
    return $false
}
# Files the ignore rules hide change nothing in the list (logs written all day): no refresh for them.
# $paths: FolderWatch.TakePaths ($null = too many to look at: refresh)
$script:FsRules = $null; $script:FsHidden = @{}
function Fs-Matters($paths) {
    if ($null -eq $paths) { return $true }
    if ($null -eq $script:FsRules -or @(@($paths) | Where-Object { $_ -match '(^|/)\.(dv|git)ignore$' }).Count) { $script:FsRules = Read-Ignore; $script:FsHidden = @{} }
    foreach ($p in @($paths)) {
        $p = [string]$p; if (-not $p) { continue }
        if (-not $script:FsHidden.ContainsKey($p)) { if ($script:FsHidden.Count -gt 2000) { $script:FsHidden = @{} }; $script:FsHidden[$p] = [bool](Test-Ignored $p '' $false $script:FsRules) }
        if (-not $script:FsHidden[$p]) { $script:FsWhat = $p; return $true }
    }
    return $false
}
function Stop-FsWatch { if ($script:FsWatch) { try { $script:FsWatch.Dispose() } catch {}; $script:FsWatch = $null } }
function Start-FsWatch {
    Stop-FsWatch; $script:FsRules = $null; $script:FsHidden = @{}
    if (-not $script:Root -or -not (Test-Path -LiteralPath $script:Root)) { return }
    if (-not (Ensure-Native 'DvclNative.FolderWatch' 'dvclwatch' $script:FsSource)) { Write-Log 'folder watcher not available: refresh by hand'; return }
    try {
        $script:FsWatch = [DvclNative.FolderWatch]::new($script:Root, [string[]]$script:FsNoise)
        Write-Log 'watching the workspace folder for changes'
    } catch { Write-Log ('folder watcher not started: ' + $_.Exception.Message) }
}
# Stay offline: every 15 s, sync left on (a dvcl that stopped, or turned on elsewhere) is paused
$safeTimer = New-Object System.Windows.Forms.Timer
$safeTimer.Interval = 15000
$safeTimer.Add_Tick({
    if (-not $script:Root) { return }
    # another dvcl (an agent's command, another window) is online for its action: say so, never pause it
    $oth = $null; try { $oth = Get-OtherOnline } catch {}
    if ($oth -and $script:OpDepth -eq 0) {
        $since = ''; try { $since = ' since ' + ([datetime]$oth.since).ToString('HH:mm') } catch {}
        $t = 'Another dvcl is online: ' + $oth.what + $since + '. Its upload goes on; it pauses sync when done.'
        if ($script:OtherText -ne $t) { $script:OtherText = $t; Write-Log ('shown: ' + $t) }
        if ($script:UploadText) { $t += '  ' + $script:UploadText }
        if ($modeDesc.Text -ne $t) { $modeDesc.Text = $t }
        $script:OtherShown = $true
    } elseif ($script:OtherShown -and $script:OpDepth -eq 0) { $script:OtherShown = $false; Set-Mode $script:Mode '' }
    if ($script:OpDepth -gt 0 -or $script:BusyDepth -gt 0 -or $script:WentOnline) { return }
    if (-not (Safety-On)) { return }
    $script:SafeDeep = ($script:Mode -eq 'online')
    if (-not $script:SafeDeep -and -not (Read-OnlineMark)) { return }
    $script:SafeDid = ''
    Run-Busy { $script:SafeDid = Safety-Check $false $script:SafeDeep } 'Stay offline: pausing sync'
    if ($script:SafeDid) { & $script:OnSay ('Stay offline: sync paused (' + $script:SafeDid + ').') 'Yellow'; Refresh-All $true }
})
$fsTimer = New-Object System.Windows.Forms.Timer
$fsTimer.Interval = 1000
$fsTimer.Add_Tick({
    $w = $script:FsWatch; if (-not $w) { return }
    if ($w.Take()) {
        # an action writes files itself and refreshes when done
        if ($script:OpDepth -eq 0) { $script:FsWhat = $w.LastPath; if (Fs-Matters $w.TakePaths()) { $script:FsDirty = $true; $script:FsLast = Get-Date } }
    }
    if (-not $script:FsDirty -or -not $form.Visible) { return }
    $now = Get-Date
    if (($now - $script:FsLast).TotalSeconds -lt 2 -or ($now - $script:FsRefreshed).TotalSeconds -lt 10) { return }
    if ($script:OpDepth -gt 0 -or $script:BusyDepth -gt 0 -or $script:StatusRunning) { return }
    $script:FsDirty = $false; $script:FsRefreshed = $now
    Write-Log ('files changed (' + $script:FsWhat + '): list refreshed')
    Refresh-All $true
})

# Reads the status now and waits until Diversion has synced everything (before submit / shelve / revert)
function Refresh-Now {
    $script:okNow = $false
    # before an action: only what Diversion lists counts
    Run-Busy { Load-Db; $script:WholeList = $true; try { Apply-Status (Invoke-Dv (Status-Args $true) $true) } finally { $script:WholeList = $false }; $script:okNow = $true } 'Uploading'
    return $script:okNow
}

function Apply-Status($r) {
    $script:StatusRunning = $false
    $unreachable = $false
    try { $st = Read-Status $r }
    catch {
        # not a workspace (wrong folder picked): nothing to scan, ask for the right one
        if ($_.Exception.Message -match 'not a diversion repository') {
            & $script:OnSay ('Not a Diversion workspace: ' + $script:Root) 'Red'
            $tv.Nodes.Clear(); Set-Mode 'down' 'Not a Diversion workspace: Repo... to pick yours'
            $statusLbl.Text = 'Not a Diversion workspace: ' + $script:Root
            $setupTimer.Start(); return
        }
        # Diversion not answering (app closed, no network): work offline from the folder scan
        & $script:OnSay ('ERROR: ' + $_.Exception.Message) 'Red'
        $unreachable = $true
        $st = [pscustomobject]@{ Files = @(); Branch = ''; Commit = ''; Paused = $true; Syncing = $false; Upload = '' }
    }
    $script:ListOld = $false; $script:ListPartial = $false
    $script:Offline = [bool]$st.Paused -or (Test-OfflineFlag)
    if ($script:Offline) {
        # folder scan in the background (seconds on big projects), then the same display path
        $script:StatusRunning = $true
        $script:ScanSt = $st; $script:ScanUnreachable = $unreachable
        $statusLbl.Text = 'Offline: scanning your folder for changes...'
        Start-ScanAsync
        return
    } elseif (-not $st.Syncing) {
        Save-LastStatus $st.Files
        Save-LastHead $st.Branch $st.Commit
        # online without dvcl's offline flag: a leftover baseline is stale
        $bl = Dvcl-File 'baseline.tsv'; if (Test-Path -LiteralPath $bl) { Remove-Item -LiteralPath $bl -Force }
    }
    elseif (-not $script:WholeList) {
        # still syncing: Diversion lists nothing (or a part) until it is done; the list from before stays on screen
        $was = @(); if ($script:PendingRoot -eq $script:Root) { $was = @($script:Pending) }; if ($was.Count -eq 0) { $was = @(Read-PendingFile) }
        $script:ListOld = ($was.Count -gt @($st.Files).Count); $script:ListPartial = -not $script:ListOld
        $st.Files = Keep-List $st.Files $was $true
    }
    Show-Pending $st $unreachable
}

function Apply-Scan($res) {
    $script:StatusRunning = $false
    $st = $script:ScanSt
    if ($res.Error) { & $script:OnSay ('ERROR: folder scan failed: ' + $res.Error) 'Red' }
    $st.Files = @($res.Files)
    $script:BaselineFresh = [bool]$res.Fresh
    Show-Pending $st $script:ScanUnreachable
}

function Show-Pending($st, [bool]$unreachable) {
    # shelves and the branch's head: asked at each refresh of yours, else (file changes, syncing) every 2 minutes
    $side = (-not $script:QuietRefresh -and -not $script:AutoPoll) -or $st.Commit -ne $script:WsCommit -or -not $script:SideAt -or ((Get-Date) - $script:SideAt).TotalMinutes -ge 2
    $script:AutoPoll = $false; $script:PendingRoot = $script:Root
    Load-Shelves
    $script:Pending = $st.Files
    $script:Paused = $script:Offline
    $script:WsCommit = $st.Commit
    # file marks (locks, newer on the branch): last known at once, locks read again in the background
    Load-StateCaches; if ($script:IncomingFor -and -not $script:IncomingFor.StartsWith([string]$st.Commit + '|')) { $script:IncomingIdx = @{}; $script:IncomingFor = '' }
    Start-Locks
    $script:PendingByPath = @{}
    foreach ($p in $st.Files) { $script:PendingByPath[$p.Path] = $p }
    # the branch first: the changelist rows show it ([branch]) and are grouped by it
    $script:Branch = $st.Branch
    $sig = (@($st.Files | ForEach-Object { [string]$_.Kind + '|' + $_.Path }) -join "`n") + "`n#" + [string]$st.Branch
    $same = ($script:QuietRefresh -and $sig -eq $script:PendingSig)
    $script:PendingSig = $sig
    $sw = [Diagnostics.Stopwatch]::StartNew()
    if (-not $same) { Build-Tree; Write-Timing ('build-pending-tree (' + $st.Files.Count + ' files)') $sw.Elapsed.TotalMilliseconds }
    # Diversion shelves: listed online in the background (no lock), cached for offline
    if ($side -and -not $script:Offline -and -not $unreachable) { $script:SideAt = Get-Date; if ($script:OpDepth -gt 0) { $script:OpLater['shelf'] = $true } else { Start-DvAsync @('shelf') 'Apply-DvShelves' $true $true '' } }
    $note = ''; if ($script:BaselineFresh) { $note = '  (tracking from now)' }
    if ($script:Offline) { $rn = Record-Note $st.Commit; if ($rn) { $note += '  ' + $rn.Substring(0, $rn.IndexOf(':')) + ': Tools > Refresh offline record' } }
    if ($unreachable) { Set-Mode 'down' '' }
    elseif ($script:Offline) { Set-Mode 'offline' ($script:ModeText['offline'] + $note) }
    elseif ($st.Syncing) { Set-Mode 'online' ('Syncing...' + $(if ($st.Upload) { '  ' + $st.Upload } else { '' })) }
    else { Set-Mode 'online' '' }
    Set-BranchInfo
    if (-not $same) { $script:LocalBuilt = $false; $script:DepotBuilt = $false; Show-Tab }
    $script:QuietRefresh = $false
    $sync = 'sync on'
    if ($st.Syncing) { $sync = 'sync on - Diversion still syncing, list updates by itself' }
    if ($script:Offline) { $sync = 'OFFLINE' }
    $script:UploadText = [string]$st.Upload
    $statusLbl.Text = $script:Root + $(if (Ws-Name) { '  (' + (Ws-Name) + ')' } else { '' }) + '    ' + $st.Files.Count + ' pending' + $(if ($script:ListOld) { ' (as before: Diversion is still syncing)' } else { '' }) + '    dvcl ' + (Get-LocalVersion)
    $form.Text = 'dvcl ' + $(if ($script:Branch) { '[' + $script:Branch + '] ' } else { '' }) + '- ' + (Split-Path -Leaf $script:Root) + '   (experimental)'
    if (-not $script:FirstShown) { $script:FirstShown = $true; Write-Timing 'script-start-to-pending-list' $script:Clock.Elapsed.TotalMilliseconds }
    # still syncing: asked again after 4 s, then less and less often (30 s at most)
    if ($st.Syncing -and -not $script:Paused -and -not $script:SyncMode -and $script:OpDepth -eq 0) { $script:PollN++; $pollTimer.Interval = [Math]::Min(30000, 2000 + 2000 * $script:PollN); $pollTimer.Start() } else { $script:PollN = 0 }
    if ($side -and $st.Branch -and -not $script:Offline) { if ($script:OpDepth -gt 0) { $script:OpLater['head'] = $st.Branch } else { Start-DvAsync @('show', $st.Branch) 'Apply-Head' $true $true } }
    Views-Refresh
    Start-BranchesAsync ($script:BrAt -and $script:BrFor -ne [string]$script:Branch -and (Pad-Showing 'branches'))
    if ($script:RefreshAgain) { $script:RefreshAgain = $false; Refresh-All }
}

# Branch head vs workspace commit: "Get latest" says when the branch has new commits
function Apply-Head($r) {
    $script:Head = ''
    if ($r.Code -eq 0) { $script:Head = Read-HeadCommit $r.Lines }
    if ($script:Head -and $script:WsCommit -and $script:Head -ne $script:WsCommit) {
        $btnGet.Text = 'Get latest (new commits)'; $btnGet.ForeColor = [System.Drawing.Color]::FromArgb(0, 100, 200)
        $btnGet.ToolTipText = 'The branch is at ' + $script:Head + ', your workspace at ' + $script:WsCommit + '. Click to pull (dv update).'
    } else {
        $btnGet.Text = 'Get latest'; $btnGet.ForeColor = [System.Drawing.SystemColors]::ControlText
        $btnGet.ToolTipText = "Pull the branch's new commits into your workspace (dv update)"
    }
    Set-BranchInfo
}

# Changelist of the selected node ('default' if nothing selected)
function Selected-CL {
    $n = $tv.SelectedNode
    if (-not $n) { return 'default' }
    if ($n.Tag.Type -eq 'cl') { return $n.Tag.Name }
    return $n.Tag.Cl
}

# Target files: selected files, else the selected changelist's files
# Selectable rows: pending files and shelved files (key "shelf|<id>|<path>": a file can be both)
function Node-Key($n) {
    if (-not $n -or -not $n.Tag) { return $null }
    if ($n.Tag.Type -eq 'file') { return $n.Tag.Item.Path }
    if ($n.Tag.Type -eq 'shelffile') { return ('shelf|' + $n.Tag.ShelfId + '|' + $n.Tag.Path) }
    return $null
}
# all keys of a row: one for a file, every file's for an OFPA line
function Node-Keys($n) {
    if (-not $n -or -not $n.Tag) { return @() }
    if ($n.Tag.Type -in 'ofpa', 'shelfgroup') { return @($n.Tag.Keys) }
    $k = Node-Key $n; if ($k) { return @($k) }; return @()
}
function Is-Sel($n) {
    if ($n -and $n.Tag -and $n.Tag.Type -in 'ofpa', 'shelfgroup') { $ks = @($n.Tag.Keys); return ($ks.Count -gt 0 -and @($ks | Where-Object { -not $script:Sel.Contains($_) }).Count -eq 0) }
    $k = Node-Key $n; return ($k -and $script:Sel.Contains($k))
}
# Rows a Shift+click range runs over, top to bottom (shelved files only when their shelf is open)
function Sel-Nodes {
    $l = New-Object System.Collections.ArrayList
    foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) {
            if ($fn.Tag.Type -in 'file', 'ofpa') { [void]$l.Add($fn) }
            elseif ($fn.Tag.Type -eq 'shelf' -and $fn.IsExpanded) { foreach ($sf in $fn.Nodes) { [void]$l.Add($sf) } }
        } }
    return ,$l
}
# Selected shelved files of one shelf
function Sel-ShelfPaths([string]$shelfId) { return @($script:Sel | Where-Object { $_ -like ('shelf|' + $shelfId + '|*') } | ForEach-Object { $_.Substring(('shelf|' + $shelfId + '|').Length) }) }
# Selected pending items: selected files, and the selected files of OFPA lines
function Sel-Items {
    $sel = New-Object System.Collections.ArrayList
    foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) {
            if ($fn.Tag.Type -eq 'file') { if (Is-Sel $fn) { [void]$sel.Add($fn.Tag.Item) } }
            elseif ($fn.Tag.Type -eq 'ofpa') { foreach ($it in @($fn.Tag.Items)) { if ($script:Sel.Contains($it.Path)) { [void]$sel.Add($it) } } }
        } }
    return ,$sel
}
function Target-Items {
    $sel = Sel-Items
    if ($sel.Count -gt 0) { return ,$sel.ToArray() }
    $n = $tv.SelectedNode
    if (-not $n) { return ,@() }
    if ($n.Tag.Type -eq 'file') { return ,@($n.Tag.Item) }
    if ($n.Tag.Type -eq 'ofpa') { return ,@($n.Tag.Items) }
    if ($n.Tag.Type -in 'stale', 'shelf', 'shelffile', 'shelfgroup') { return ,@() }
    if ($n.Tag.Type -eq 'more') { return ,@(Get-CLItems $script:Pending $n.Tag.Cl) }
    return ,@(Get-CLItems $script:Pending $n.Tag.Name)
}

# Pending file nodes only (not changelist rows, not "not pending" entries)
function File-Nodes { $l = New-Object System.Collections.ArrayList; foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) { if ($fn.Tag.Type -eq 'file') { [void]$l.Add($fn) } } }; return ,$l }

# ---------------------------------------------------------------- actions
function Do-NewCL([object[]]$moveItems) {
    if (Op-Busy) { return }
    # Only a description. The internal name is derived from it (ply file -> ply_file).
    $r = Show-Dialog 'New changelist' $null $null 'Description:' ''
    if (-not $r -or -not $r.Text) { return $null }
    $script:made = $null
    Run-Busy {
        $c = New-CL (Unique-Name (($r.Text -split "`n")[0])) $r.Text
        if ($moveItems -and $moveItems.Count -gt 0) { Move-ToCL $c.name $moveItems }
        $script:made = $c.name
        Build-Tree
    }
    return $script:made
}

function Do-Move([string]$to, $items) {
    if (Op-Busy) { return }
    if (-not $items -or $items.Count -eq 0) { return }
    Run-Busy { Move-ToCL $to $items; Build-Tree }
}

function Do-Submit {
    if (Op-Busy) { return }
    $name = Selected-CL
    Begin-Op ('Submitting ' + $name)
    try {
    $bp = ClBranch-Problem (Find-CL $name) (Current-Branch)
    if ($bp) { [void][System.Windows.Forms.MessageBox]::Show($form, ('Not submitted: ' + $bp), 'Submit', 'OK', 'Warning'); return }
    if ($script:Offline) { if (-not (Ensure-Online 'Submit')) { Back-Offline; return } }
    elseif (-not (Refresh-Now)) { return }
    try {
        $items = Get-CLItems $script:Pending $name
        if ($items.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($form, "Changelist '" + $name + "' has no pending file.", 'Submit'); return }
        $desc = ''; if ($name -ne 'default') { $desc = (Find-CL $name).desc }
        $r = Show-SubmitDialog $name $desc $items
        if (-not $r) { return }
        Run-Busy {
            if ($name -ne 'default' -and $r.Desc -ne $desc) { Set-CLDesc $name $r.Desc }
            Submit-Items $name $r.Items $r.Desc $script:Pending
        }
    } finally { Back-Offline }
    Refresh-All
    } finally { End-Op }
}

# Shelve = a Diversion shelf (team-visible) attached to the changelist: the selected files, else the
# changelist's files. Goes online for this only, then back offline.
function Do-Shelve {
    if (Op-Busy) { return }
    $name = Selected-CL
    $paths = @(Target-Items | ForEach-Object { $_.Path })
    if ($paths.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($form, "Changelist '" + $name + "' has no pending file.", 'Shelve'); return }
    Begin-Op ('Shelving ' + $paths.Count + ' file(s) of ' + $name)
    try {
    if (-not (Ensure-Online 'Shelve')) { Back-Offline; return }
    try {
        # Diversion's own list once synced (same paths)
        $items = @($script:Pending | Where-Object { $paths -icontains $_.Path })
        if ($items.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($form, 'Diversion lists none of these files as changed.', 'Shelve'); return }
        $script:ShName = $name + '_' + (Get-Date -Format 'yyyyMMdd-HHmm'); $script:ShItems = $items
        Run-Busy { [void](Shelve-Items $script:ShName $script:ShItems) } 'Shelving'
    } finally { Back-Offline }
    Refresh-All
    } finally { End-Op }
}

function Do-Revert {
    if (Op-Busy) { return }
    $items = Target-Items
    if ($items.Count -eq 0) { return }
    $list = (@($items | Select-Object -First 15 | ForEach-Object { (Kind-Letter $_.Kind) + '  ' + $_.Path }) -join "`r`n")
    if ($items.Count -gt 15) { $list += "`r`n... and " + ($items.Count - 15) + " more" }
    $q = "Discard local changes of " + $items.Count + " path(s)?`r`n(Your versions are copied to .dvcl\revert-backup on this PC; new files are skipped.)`r`n`r`n" + $list
    if (-not (Ask-YesNo $q 'Revert')) { return }
    Begin-Op ('Reverting ' + $items.Count + ' file(s)')
    try {
    $writes = @($items | Where-Object { (Kind-Letter $_.Kind) -ne 'A' } | ForEach-Object { $_.Path })
    if (-not (Ue-Prepare $writes 'Revert')) { return }
    $prefix = Selected-CL
    if (-not (Ensure-Online 'Revert')) { Back-Offline; return }
    try {
        Run-Busy {
            # only what is still pending once Diversion has synced
            $now = Pending-Set $script:Pending
            $still = @($items | Where-Object { $now.ContainsKey($_.Path.ToLowerInvariant()) })
            [void](Revert-Items $prefix $still)
        } 'Reverting'
    } finally { try { Ue-Finish $writes } finally { Back-Offline } }
    Refresh-All
    } finally { End-Op }
}

function Do-EditDesc {
    if (Op-Busy) { return }
    $name = Selected-CL
    if ($name -eq 'default') { return }
    $c = Find-CL $name
    $r = Show-Dialog ("Changelist '" + $name + "'") $null $null 'Description:' $c.desc
    if (-not $r) { return }
    Run-Busy { Set-CLDesc $name $r.Text; Build-Tree }
}

function Do-DeleteCL {
    if (Op-Busy) { return }
    $name = Selected-CL
    if ($name -eq 'default') { return }
    if ($script:ShelfMap.ContainsKey($name.ToLowerInvariant())) { [void][System.Windows.Forms.MessageBox]::Show($form, "'" + $name + "' has shelves. Delete them first.", 'Delete changelist', 'OK', 'Information'); return }
    if (-not (Ask-YesNo ("Delete changelist '" + $name + "'?`r`nIts files go back to default. Nothing is reverted.") 'Delete changelist')) { return }
    Run-Busy { Remove-CL $name; Build-Tree }
}

function Do-Shelves {
    if (Op-Busy) { return }
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Shelves'; $d.Font = $fontUi; $d.StartPosition = 'CenterParent'; $d.Width = 560; $d.Height = 380; $d.ShowInTaskbar = $false
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.MultiSelect = $false; $lv.HideSelection = $false
    [void]$lv.Columns.Add('Shelf', 300); [void]$lv.Columns.Add('Where', 80); [void]$lv.Columns.Add('Created', 140)
    $bar = New-Object System.Windows.Forms.FlowLayoutPanel; $bar.Dock = 'Bottom'; $bar.Height = 38; $bar.FlowDirection = 'RightToLeft'; $bar.Padding = New-Object System.Windows.Forms.Padding(6)
    $bClose = New-Object System.Windows.Forms.Button; $bClose.Text = 'Close'; $bClose.DialogResult = 'Cancel'
    $bDel   = New-Object System.Windows.Forms.Button; $bDel.Text = 'Delete...'
    $bApply = New-Object System.Windows.Forms.Button; $bApply.Text = 'Unshelve'
    $bar.Controls.AddRange(@($bClose, $bDel, $bApply))
    $d.Controls.Add($lv); $d.Controls.Add($bar); $d.CancelButton = $bClose
    $fill = {
        $lv.Items.Clear()
        $all = @(Get-LocalShelves)
        if (-not $script:Offline) { $all += @(Get-Shelves) }
        foreach ($s in $all) {
            $label = $s.Name; $where = 'Diversion'
            if ($s.Local) { $label = $s.Id; $where = 'local' }
            $it = New-Object System.Windows.Forms.ListViewItem($label)
            [void]$it.SubItems.Add($where); [void]$it.SubItems.Add($s.Created); $it.Tag = $s
            [void]$lv.Items.Add($it)
        }
    }
    $bApply.Add_Click({
        if ($lv.SelectedItems.Count -eq 0) { return }
        $s = $lv.SelectedItems[0].Tag
        if ($s.Local) {
            $d.Close(); Do-Unshelve $s (Shelf-ClName $s); return
        } else {
            if (-not (Ensure-Online 'Unshelving from Diversion')) { return }
            if (-not (Ask-YesNo ("Apply shelf '" + $s.Name + "' to your workspace? (the shelf is kept)") 'Unshelve')) { return }
            Run-Busy { Apply-Shelf $s.Id }
        }
        $d.Close()
    })
    $bDel.Add_Click({
        if ($lv.SelectedItems.Count -eq 0) { return }
        $s = $lv.SelectedItems[0].Tag
        if (-not (Ask-YesNo ("Permanently delete shelf '" + $s.Name + "'? This cannot be undone.") 'Delete shelf')) { return }
        Run-Busy { if ($s.Local) { Delete-LocalShelf $s.Id } else { Delete-Shelf $s.Id }; & $fill }
    })
    $d.Add_Shown({ Run-Busy { & $fill } })
    Theme-Walk $d
    [void]$d.ShowDialog($form)
    Refresh-All
}

function Do-ChangeRepo { if (Op-Busy) { return }; Do-Setup '' }
# First run / Repo...: pick the Diversion workspace (found on this PC, or browse); checked with dv
function Do-Setup([string]$why) {
    $script:InSetup = $true
    try {
        $hasDv = [bool](Get-Command dv -ErrorAction SilentlyContinue)
        $script:SetupList = @(); Run-Busy { $script:SetupList = @(Find-Workspaces) } 'Looking for Diversion workspaces'
        $d = New-Object System.Windows.Forms.Form
        $d.Text = 'dvcl - your Diversion workspace'; $d.Font = $fontUi; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
        $d.StartPosition = 'CenterParent'; $d.Width = 640; $d.Height = 400; $d.ShowInTaskbar = $false
        $l = New-Object System.Windows.Forms.Label; $l.Left = 14; $l.Top = 12; $l.Width = 600; $l.Height = 64
        $l.Text = $(if ($why) { $why + "`r`n" } else { '' }) + "Pick the folder of your Diversion workspace (the one Diversion Desktop synced / cloned). dvcl remembers it." +
            $(if (-not $hasDv) { "`r`nDiversion's dv command was not found: install Diversion Desktop, sign in, then reopen dvcl." } else { '' })
        if (-not $hasDv) { $l.ForeColor = [System.Drawing.Color]::FromArgb(230, 120, 60) }
        $lb = New-Object System.Windows.Forms.ListBox; $lb.Left = 14; $lb.Top = 82; $lb.Width = 596; $lb.Height = 210
        foreach ($w in $script:SetupList) { [void]$lb.Items.Add($w) }
        if ($lb.Items.Count) { $lb.SelectedIndex = 0 } else { [void]$lb.Items.Add('(none found: Browse... to pick it)') }
        $bu = New-Object System.Windows.Forms.Button; $bu.Text = 'Use this workspace'; $bu.Left = 14; $bu.Top = 304; $bu.Width = 150; $bu.Enabled = ($script:SetupList.Count -gt 0)
        $bb = New-Object System.Windows.Forms.Button; $bb.Text = 'Browse...'; $bb.Left = 172; $bb.Top = 304; $bb.Width = 110
        $bc = New-Object System.Windows.Forms.Button; $bc.Text = 'Cancel'; $bc.Left = 510; $bc.Top = 304; $bc.Width = 100; $bc.DialogResult = 'Cancel'
        $d.Controls.AddRange(@($l, $lb, $bu, $bb, $bc)); $d.CancelButton = $bc; $d.AcceptButton = $bu
        $script:SetupPick = ''
        $bu.Add_Click({ if ($lb.SelectedIndex -ge 0 -and $script:SetupList.Count) { $script:SetupPick = [string]$lb.SelectedItem; $d.Close() } })
        $lb.Add_DoubleClick({ if ($lb.SelectedIndex -ge 0 -and $script:SetupList.Count) { $script:SetupPick = [string]$lb.SelectedItem; $d.Close() } })
        $bb.Add_Click({
            $fb = New-Object System.Windows.Forms.FolderBrowserDialog; $fb.Description = 'Your Diversion workspace folder (it holds a .diversion folder)'
            if ($fb.ShowDialog($d) -eq 'OK') { $script:SetupPick = $fb.SelectedPath; $d.Close() }
        })
        Theme-Walk $d
        [void]$d.ShowDialog($form)
        if (-not $script:SetupPick) { if (-not $script:Root) { $statusLbl.Text = 'No Diversion workspace picked: Repo... to pick it' }; return }
        $root = Find-DvRoot $script:SetupPick
        if (-not $root) { [void][System.Windows.Forms.MessageBox]::Show($form, 'No Diversion workspace (.diversion folder) at or above this folder.', 'dvcl', 'OK', 'Warning'); Do-Setup ''; return }
        $script:SetupRoot = $root; $script:SetupCheck = ''
        Run-Busy { $script:SetupCheck = Test-DvWorkspace $script:SetupRoot } 'Asking Diversion about this workspace'
        if ($script:SetupCheck -ne 'ok') {
            $msg = switch -Wildcard ($script:SetupCheck) { 'nodv' { "Diversion's dv command was not found: install Diversion Desktop and sign in." } 'notrepo' { "Diversion does not know this folder as a workspace. Open Diversion Desktop, sign in with the account that has it, and check the workspace is synced to this folder." } default { 'Diversion answered: ' + $script:SetupCheck } }
            [void][System.Windows.Forms.MessageBox]::Show($form, ($root + "`r`n`r`n" + $msg), 'dvcl', 'OK', 'Warning')
            Do-Setup ''; return
        }
        Set-DvRoot $root; Save-Settings
        Write-Log ('==== dvcl window ' + (Get-LocalVersion) + ': workspace picked')
        Refresh-All
    } finally { $script:InSetup = $false }
}
# Diversion said "not a workspace" during a refresh: ask once the refresh is over
$setupTimer = New-Object System.Windows.Forms.Timer
$setupTimer.Interval = 200
$setupTimer.Add_Tick({ $setupTimer.Stop(); if (-not $script:InSetup -and -not $script:SyncMode) { Do-Setup ('Diversion says ' + $script:Root + ' is not a workspace.') } })

function Do-ShowInExplorer {
    $rel = Selected-Rel
    if (-not $rel) { return }
    $full = Join-Path $script:Root ($rel -replace '/', '\')
    if (Test-Path -LiteralPath $full) { Start-Process explorer.exe ('/select,"' + $full + '"') }
    else { Start-Process explorer.exe ('"' + (Split-Path -Parent $full) + '"') }
}

# Repo-relative path of the selected pending / not-pending file ('' if none)
function Selected-Rel {
    $n = $tv.SelectedNode
    if (-not $n) { return '' }
    if ($n.Tag.Type -eq 'file') { return $n.Tag.Item.Path }
    if ($n.Tag.Type -eq 'stale') { return $n.Tag.Path }
    if ($n.Tag.Type -eq 'ofpa') { return $n.Tag.Folder }
    return ''
}

# State bar button. Going offline waits until Diversion has synced, then records the folder.
function Do-Sync([bool]$on) {
    if (Op-Busy) { return }
    if ($on -and (Safety-On)) { [void][System.Windows.Forms.MessageBox]::Show($form, "Stay offline is on (Tools > Stay offline): dvcl goes online only for an action, then pauses sync again.", 'Go online', 'OK', 'Information'); return }
    Begin-Op $(if ($on) { 'Going online' } else { 'Going offline' })
    try {
        Set-Mode 'busy' ''
        Run-Busy { Set-Sync $on } $(if ($on) { 'Resuming sync' } else { 'Pausing sync' })
        Refresh-All
    } finally { End-Op }
}

# After an action that went online only for itself: pause sync again (new baseline taken)
$script:WentOnline = $false
function Back-Offline {
    $script:WasBack = $false
    if (-not $script:WentOnline) { return }
    $script:WentOnline = $false
    Set-Mode 'busy' ''
    Run-Busy { Set-Sync $false } 'Going offline'
    if (Test-OfflineFlag) { $script:PausedAt = Get-Date }
    $script:WasBack = $true
}

# Actions that need the server go online by themselves (no question): resume sync, wait until
# Diversion has uploaded the pending changes to your private workspace, then the caller continues
# and Back-Offline pauses sync again. The state bar shows each step.
function Ensure-Online([string]$what) {
    if (-not $script:Offline) { return $true }
    Set-Mode 'busy' $what
    $script:okOn = $false
    Run-Busy { Set-Sync $true; $script:okOn = $true } 'Going online'
    if (-not $script:okOn) { return $false }
    $script:WentOnline = $true
    Set-Mode 'busy' $what
    if (-not (Refresh-Now)) { return $false }
    if ($script:Offline) { [void][System.Windows.Forms.MessageBox]::Show($form, 'Diversion still reports sync as paused. Try again in a moment.', $what, 'OK', 'Warning'); return $false }
    Set-Mode 'busy' $what
    return $true
}

# Get latest: the files of the newer commits are released in Unreal first and reloaded after
function Do-RefreshRecord {
    if (Op-Busy) { return }
    Begin-Op 'Refreshing the offline record'
    try {
        if (-not (Ensure-Online 'Refresh offline record')) { Back-Offline; return }
        try { Run-Busy { Refresh-Record } 'Waiting for Diversion, then taking the record' } finally { Back-Offline }
        Refresh-All
    } finally { End-Op }
}
function Do-GetLatest {
    if (Op-Busy) { return }
    Begin-Op 'Getting latest'
    try {
    if (-not (Ensure-Online 'Get latest')) { Back-Offline; return }
    $script:Incoming = @(); $script:GlDetail = @(); $script:GlClash = @(); $script:GlMine = @(); $script:GlBk = ''
    try {
        Run-Busy { $script:GlDetail = @(Incoming-Detail $script:WsCommit); $script:Incoming = @($script:GlDetail | ForEach-Object { $_.Path }) } 'Listing the incoming files'
        # files you changed that the branch changed too: you choose which version each one keeps
        $script:GlClash = Get-Clashes @($script:Pending) $script:GlDetail
        if ($script:GlClash.Count) {
            $m = Show-ResolveDialog $script:GlClash
            if ($null -eq $m) { Say 'Get latest cancelled: nothing changed.' 'Gray'; return }
            $script:GlMine = @($m)
        }
        if (-not (Ue-Prepare $script:Incoming 'Get latest')) { return }
        try {
            Run-Busy {
                if ($script:GlClash.Count) { $script:GlBk = Backup-Files @($script:GlClash | ForEach-Object { $_.Path }) 'get' }
                Get-LatestResolved $script:GlClash $script:GlMine $script:GlBk
                Say ("Got " + $script:Incoming.Count + " changed file(s).") 'Gray'
                Refresh-Record; $script:IncomingIdx = @{}; $script:IncomingFor = ''
            } 'Getting latest'
        } finally { Ue-Finish $script:Incoming }
    } finally { Back-Offline }
    Refresh-All
    } finally { End-Op }
}

# Get latest, files changed both here and on the branch: which version each one keeps. Your versions
# of all of them are copied first (.dvcl\get-backup), whatever is chosen. Returns the paths that keep
# yours (empty: all take the branch's), $null = cancelled (nothing done).
function Show-ResolveDialog($clashes) {
    $clashes = @($clashes)
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Get latest: files changed here and on the branch'; $d.Font = $fontUi; $d.StartPosition = 'CenterParent'
    $d.Width = 1000; $d.Height = 520; $d.MinimumSize = New-Object System.Drawing.Size(660, 320); $d.ShowInTaskbar = $false
    $top = New-Object System.Windows.Forms.Label; $top.Dock = 'Top'; $top.Height = 58; $top.Padding = New-Object System.Windows.Forms.Padding(6)
    $top.Text = [string]$clashes.Count + " file(s) you changed were changed on the branch too. Choose which version each one keeps (double-click a row to switch it).`r`nWhatever you choose, your versions are copied to .dvcl\get-backup first. A file that keeps yours stays pending: your next submit puts it on top of the branch's."
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Dock = 'Fill'; $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.MultiSelect = $true; $lv.HideSelection = $false
    [void]$lv.Columns.Add('Keeps', 110); [void]$lv.Columns.Add('File', 390); [void]$lv.Columns.Add('Here', 210); [void]$lv.Columns.Add('On the branch', 270)
    foreach ($c in $clashes) {
        $it = New-Object System.Windows.Forms.ListViewItem("Branch's")
        [void]$it.SubItems.Add([string]$c.Path)
        $o = Owner-Of $c.Path
        $here = (Kind-Word $c.Mine) + $(if ($o) { ', #' + $o.id + ' ' + $o.name } else { ', default' })
        try { $fi = New-Object System.IO.FileInfo((Full-Path $c.Path)); if ($fi.Exists) { $here += ', ' + $fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm') } } catch {}
        [void]$it.SubItems.Add($here)
        $t = $c.Theirs
        $th = $(if ($t -is [string]) { 'changed' } else { (Kind-Word ([string]$t.Kind)) + ' by ' + $t.Author + ', ' + $t.Date + ' (' + $t.Commit + ')' + $(if ($t.Desc) { ': ' + $t.Desc } else { '' }) })
        [void]$it.SubItems.Add($th)
        $it.Tag = [string]$c.Path
        [void]$lv.Items.Add($it)
    }
    $bar = New-Object System.Windows.Forms.FlowLayoutPanel; $bar.Dock = 'Bottom'; $bar.Height = 40; $bar.FlowDirection = 'RightToLeft'; $bar.Padding = New-Object System.Windows.Forms.Padding(6)
    $bCa = New-Object System.Windows.Forms.Button; $bCa.Text = 'Cancel'; $bCa.DialogResult = 'Cancel'
    $bOk = New-Object System.Windows.Forms.Button; $bOk.AutoSize = $true
    $bAllM = New-Object System.Windows.Forms.Button; $bAllM.Text = 'All yours'; $bAllM.AutoSize = $true
    $bAllT = New-Object System.Windows.Forms.Button; $bAllT.Text = "All branch's"; $bAllT.AutoSize = $true
    $bSelM = New-Object System.Windows.Forms.Button; $bSelM.Text = 'Selected: yours'; $bSelM.AutoSize = $true
    $bSelT = New-Object System.Windows.Forms.Button; $bSelT.Text = "Selected: branch's"; $bSelT.AutoSize = $true
    $bar.Controls.AddRange(@($bCa, $bOk, $bAllM, $bAllT, $bSelM, $bSelT))
    $upd = {
        $nm = @($lv.Items | Where-Object { $_.Text -eq 'Yours' }).Count
        $bOk.Text = 'Get latest (' + ($lv.Items.Count - $nm) + " branch's, " + $nm + ' yours)'
    }
    $set = {
        param($rows, [bool]$mine)
        foreach ($r in @($rows)) { if ($mine) { $r.Text = 'Yours'; $r.ForeColor = [System.Drawing.Color]::DarkOrange } else { $r.Text = "Branch's"; $r.ForeColor = $lv.ForeColor } }
        & $upd
    }
    $bAllM.Add_Click({ & $set @($lv.Items) $true })
    $bAllT.Add_Click({ & $set @($lv.Items) $false })
    $bSelM.Add_Click({ & $set @($lv.SelectedItems) $true })
    $bSelT.Add_Click({ & $set @($lv.SelectedItems) $false })
    $lv.Add_DoubleClick({ foreach ($r in @($lv.SelectedItems)) { & $set @($r) ($r.Text -ne 'Yours') } })
    $bOk.Add_Click({ $d.DialogResult = 'OK'; $d.Close() })
    $d.Controls.Add($lv); $d.Controls.Add($top); $d.Controls.Add($bar); $d.CancelButton = $bCa
    & $upd
    Theme-Walk $d
    # self-check: drives the dialog itself (select, click), no user needed
    if ($script:ResolveAuto) { $d.Add_Shown({ & $script:ResolveAuto $d $lv $bSelM $bCa $bOk }) }
    if ($d.ShowDialog($form) -ne 'OK') { return $null }
    $mine = @($lv.Items | Where-Object { $_.Text -eq 'Yours' } | ForEach-Object { [string]$_.Tag })
    Write-Log ('get: resolve dialog: ' + $mine.Count + ' of ' + $clashes.Count + ' keep yours')
    return ,$mine
}

# ---- branches (window): switch / new / merge, online only for that action, as the command line
function Ask-Branch([string]$title, [string]$prompt, [string]$default) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    return ([Microsoft.VisualBasic.Interaction]::InputBox($prompt, $title, $default)).Trim()
}
# Checklist before a branch switch: Switch is enabled only when nothing blocks (Unreal closed, no
# pending file, no other dvcl working online); "Check again" after closing things
function Show-SwitchCheck([string]$name) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Switch branch'; $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MinimizeBox = $false; $d.MaximizeBox = $false
    $d.ClientSize = New-Object System.Drawing.Size(680, 300); $d.Font = $fontUi
    $tb = New-Object System.Windows.Forms.TextBox; $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.Dock = 'Fill'; $tb.ScrollBars = 'Vertical'
    $bar = New-Object System.Windows.Forms.FlowLayoutPanel; $bar.Dock = 'Bottom'; $bar.Height = 40; $bar.FlowDirection = 'RightToLeft'
    $bCancel = New-Object System.Windows.Forms.Button; $bCancel.Text = 'Cancel'; $bCancel.AutoSize = $true; $bCancel.DialogResult = 'Cancel'
    $bGo = New-Object System.Windows.Forms.Button; $bGo.Text = 'Switch'; $bGo.AutoSize = $true
    $bAgain = New-Object System.Windows.Forms.Button; $bAgain.Text = 'Check again'; $bAgain.AutoSize = $true
    $bar.Controls.Add($bCancel); $bar.Controls.Add($bGo); $bar.Controls.Add($bAgain)
    $d.Controls.Add($tb); $d.Controls.Add($bar); $d.CancelButton = $bCancel
    $script:SwName = $name
    $fill = {
        $l = New-Object System.Collections.Generic.List[string]
        $l.Add("Switch the workspace from '" + $script:Branch + "' to '" + $script:SwName + "'."); $l.Add('')
        try {
            $c = Get-SwitchCheck $script:SwName $false
            foreach ($b in @($c.Block)) { $l.Add('[X]  ' + $b) }
            foreach ($w in @($c.Warn)) { $l.Add('[!]  ' + $w) }
            if (@($c.Block).Count -eq 0) { $l.Add('[OK] Unreal closed, no pending file, no other dvcl working online.') }
            $bGo.Enabled = (@($c.Block).Count -eq 0)
        } catch { $l.Add('[X]  ' + $_.Exception.Message); $bGo.Enabled = $false }
        $l.Add(''); $l.Add('Agents working in this workspace should be idle. Diversion checks again once online; nothing is switched if it lists pending files.')
        $tb.Text = $l -join "`r`n"; $tb.SelectionLength = 0
    }
    $bAgain.Add_Click($fill)
    $bGo.Add_Click({ $d.DialogResult = 'OK'; $d.Close() })
    & $fill
    Theme-Walk $d
    return ($d.ShowDialog($form) -eq 'OK')
}
function Do-BranchSwitch([string]$name = '') {
    if (Op-Busy) { return }
    if ($name) {
        if ($name -ieq $script:Branch) { return }
    } else {
        $list = @(); Run-Busy { $script:BrList = @(Get-Branches) } 'Listing branches'; $list = @($script:BrList)
        $name = Ask-Branch 'Switch branch' ("Branches: " + ($list -join ', ') + "`r`n`r`nSwitch the workspace to (now on " + $script:Branch + "):") ''
    }
    if (-not $name -or $name -ieq $script:Branch) { return }
    if (-not (Show-SwitchCheck $name)) { return }
    $script:BrName = $name
    Begin-Op ('Switching to branch ' + $name)
    try {
        if (-not (Ensure-Online 'Switch branch')) { Back-Offline; return }
        try { Run-Busy { Switch-Branch $script:BrName $false } 'Switching branch' } finally { Back-Offline }
        Refresh-All
    } finally { End-Op }
}
function Do-BranchNew {
    if (Op-Busy) { return }
    $name = Ask-Branch 'New branch' ("Name of the new branch, made from the head of " + $script:Branch + " (letters, digits, _ - .).`r`nThe workspace stays on " + $script:Branch + ".") ''
    if (-not $name) { return }
    if ($name -notmatch '^[A-Za-z0-9_\-\.]{1,60}$') { [void][System.Windows.Forms.MessageBox]::Show($form, 'Use letters, digits, _ - . (max 60).', 'New branch', 'OK', 'Warning'); return }
    $np = Branch-NameProblem $name
    if ($np -and -not (Ask-YesNo ($np + "`r`n`r`nCreate it anyway?") 'New branch')) { return }
    $script:BrName = $name
    Begin-Op ('Creating branch ' + $name)
    try {
        if (-not (Ensure-Online 'New branch')) { Back-Offline; return }
        try { Run-Busy { $r = Invoke-Dv @('branch', '-c', $script:BrName, '--no-checkout'); if ($r.Code -ne 0) { Fail ("dv branch failed: " + ($r.Lines -join ' ')) }; Say ("Branch '" + $script:BrName + "' created. Switch to it: Branch > Switch to...") 'Green' } 'Creating branch' } finally { Back-Offline }
    } finally { End-Op }
}
function Do-BranchMerge([string]$from = '') {
    if (Op-Busy) { return }
    if (-not $from) { $from = Ask-Branch 'Merge a branch' ("Merge which branch into " + $script:Branch + "? Conflicts are resolved in the Diversion app.") '' }
    if (-not $from -or $from -ieq $script:Branch) { return }
    if (Find-UeEngine) { [void][System.Windows.Forms.MessageBox]::Show($form, 'Unreal is open: close it first (the merge writes into this workspace).', 'Merge', 'OK', 'Warning'); return }
    if (@($script:Pending).Count) { [void][System.Windows.Forms.MessageBox]::Show($form, ([string]@($script:Pending).Count + ' pending file(s): submit or shelve them before merging into ' + $script:Branch + '.'), 'Merge', 'OK', 'Warning'); return }
    if (-not (Ask-YesNo ("Merge '" + $from + "' into '" + $script:Branch + "' now?") 'Merge')) { return }
    $script:BrName = $from
    Begin-Op ('Merging ' + $from)
    try {
        if (-not (Ensure-Online 'Merge')) { Back-Offline; return }
        try { Run-Busy { $r = Invoke-Dv @('merge', $script:BrName); if ($r.Code -ne 0) { Fail ("dv merge failed: " + ($r.Lines -join ' ')) }; Say ("Merged '" + $script:BrName + "'. Conflicts, if any: resolve them in the Diversion app.") 'Green' } 'Merging' } finally { Back-Offline }
        Refresh-All
    } finally { End-Op }
}

# Delete a branch (Branches panel, right-click): refused on the current branch, with a workspace or a dvcl
# changelist on it; not merged = asked again (it can lose its commits)
function Do-BranchDelete([string]$name) {
    if (Op-Busy) { return }
    if (-not $name) { return }
    $script:BrDelWhy = ''; $script:BrDelOk = $false
    Run-Busy { $script:BrDelWhy = Get-BranchDeleteProblem $name $false; $script:BrDelOk = $true } 'Checking the branch'
    if (-not $script:BrDelOk) { return }
    if ($script:BrDelWhy) {
        if ($script:BrDelWhy -notlike '*is not merged*') { [void][System.Windows.Forms.MessageBox]::Show($form, ('Not deleted: ' + $script:BrDelWhy), 'Delete branch', 'OK', 'Warning'); return }
        if (-not (Ask-YesNo ($script:BrDelWhy + "`r`n`r`nDelete it anyway?") 'Delete branch')) { return }
    } elseif (-not (Ask-YesNo ("Delete branch '" + $name + "'? It is merged into " + $script:Branch + ".") 'Delete branch')) { return }
    $script:BrName = $name
    Begin-Op ('Deleting branch ' + $name)
    try {
        if (-not (Ensure-Online 'Delete branch')) { Back-Offline; return }
        try { Run-Busy { Remove-Branch $script:BrName } 'Deleting the branch' } finally { Back-Offline }
        Start-BranchesAsync $true
    } finally { End-Op }
}

function Do-History([string]$rel) { Show-History $rel }

# Not-pending entries: one changelist ($name) or all ('')
function Do-CleanStale([string]$name) {
    if (Op-Busy) { return }
    $n = 0; foreach ($c in $script:CLs) { if (-not $name -or $c.name -ieq $name) { $n += (Stale-Of $script:Pending $c).Count } }
    if ($n -eq 0) { return }
    if (-not (Ask-YesNo ("Remove " + $n + " entr" + $(if ($n -eq 1) { 'y' } else { 'ies' }) + " that are no longer pending (already submitted or reverted)?`r`nFiles are not touched.") 'Remove not-pending entries')) { return }
    Run-Busy { [void](Clean-Stale $script:Pending $name $false); Build-Tree }
}

function Do-RemoveEntry([string]$rel) {
    if (Op-Busy) { return }
    if (-not $rel) { return }
    Run-Busy { Detach $rel; Save-Db; Say ("Removed from its changelist: " + $rel) 'Green'; Build-Tree }
}

function Do-Lock([string[]]$paths, [bool]$on) {
    if (Op-Busy) { return }
    $paths = @($paths | Where-Object { $_ })
    if ($paths.Count -eq 0) { return }
    if (-not (Ensure-Online 'Locking')) { Back-Offline; return }
    try { Run-Busy { Lock-Paths $paths $on } } finally { Back-Offline; if ($script:WasBack) { Refresh-All } }
    Start-Locks $true
}

function Do-ShowLocks {
    $script:locks = $null
    Run-Busy { $script:locks = Get-Locks }
    if ($null -ne $script:locks) {
        $l = @($script:locks); if ($l.Count -eq 0) { $l = @('(no locks)') }
        Show-TextDialog 'Locks' $l
    }
}

# Selective sync of one folder on this PC
function Do-FolderSync([string]$rel, [bool]$on) {
    if (Op-Busy) { return }
    if (-not $rel) { return }
    if (-not $on -and -not (Ask-YesNo ("Stop downloading '" + $rel + "' on this PC?`r`nDiversion stops syncing it here; its local files may be removed from this PC. It stays in Diversion, and you can download it again from the Depot tree.`r`nDiversion refuses this while you have pending files.") 'Stop downloading folder')) { return }
    Run-Busy { Set-FolderSync $rel $on }
    Refresh-All
}

# ---------------------------------------------------------------- Unreal link (Tools > Unreal link)
# The engine: the open editor's, else the last one seen open (kept in settings), else chosen by hand
function Ue-EnginePath {
    $e = Find-UeEngine
    if ($e) { $script:UeEngineSeen = $e; return $e }
    if ($script:UeEngineSeen) { return [string]$script:UeEngineSeen }
    if ($settings.ueEngine -and (Test-Path -LiteralPath (Join-Path ([string]$settings.ueEngine) 'Engine\Build\BatchFiles\RunUAT.bat'))) { return [string]$settings.ueEngine }
    return ''
}
# Installed in that engine? Same source as this dvcl (= up to date)? Editor open?
function Ue-LinkStatus {
    $eng = Ue-EnginePath
    $src = Join-Path $script:ToolDir 'ue\DvclLink\Source\DvclLink\Private\DvclLinkLibrary.cpp'
    $inst = $(if ($eng) { Join-Path $eng 'Engine\Plugins\Marketplace\DvclLink' } else { '' })
    $installed = [bool]($inst -and (Test-Path -LiteralPath (Join-Path $inst 'DvclLink.uplugin')))
    # dvcl 0.24 and older installed it in Engine\Plugins (broke C++ project builds): needs Update
    $oldPlace = [bool]($eng -and (Test-Path -LiteralPath (Join-Path $eng 'Engine\Plugins\DvclLink\DvclLink.uplugin')))
    if ($oldPlace) { $installed = $true; $inst = Join-Path $eng 'Engine\Plugins\DvclLink' }
    $cpp = $(if ($inst) { Join-Path $inst 'Source\DvclLink\Private\DvclLinkLibrary.cpp' } else { '' })
    $same = $installed -and (Test-Path -LiteralPath $cpp) -and (Test-Path -LiteralPath $src) -and ((Get-FileHash -LiteralPath $cpp -Algorithm MD5).Hash -eq (Get-FileHash -LiteralPath $src -Algorithm MD5).Hash)
    if ($oldPlace) { $same = $false }
    return [pscustomobject]@{ Engine = $eng; Installed = $installed; UpToDate = [bool]$same; Editor = [bool](Find-UeEngine); OldPlace = $oldPlace }
}
function Do-UeLink {
    if (Op-Busy) { return }
    $st = Ue-LinkStatus
    $ans = ''
    if ($st.Editor) {
        $script:UeAns = $null
        Run-Busy { $script:UeAns = Invoke-Ue "import unreal`nprint(unreal.DvclLinkLibrary.version() if hasattr(unreal, 'DvclLinkLibrary') else 'DVCL nolink')" } 'Asking Unreal'
        $a = $script:UeAns
        if (-not $a) { $ans = 'open, no answer' }
        elseif ($a.State -eq 'ok') { $ans = 'open, the link answers (' + ((@($a.Lines | Where-Object { $_ -like 'dvcl link*' }) | Select-Object -First 1)) + ')' }
        elseif ($a.State -eq 'nolink') { $ans = 'open, the link is not loaded' + $(if ($st.Installed) { ' (restart Unreal once)' } else { '' }) }
        elseif ($a.State -eq 'nopython') { $ans = 'open, but Python 3 is not found on this PC (needed to talk to Unreal)' }
        else { $ans = 'open, does not answer: Project Settings > Plugins > Python > Enable Remote Execution' }
    } else { $ans = 'not open' }
    $plug = $(if (-not $st.Engine) { '?' } elseif (-not $st.Installed) { 'not installed' } elseif ($st.OldPlace) { 'installed in the old place (breaks C++ project builds): Update' } elseif ($st.UpToDate) { 'installed, up to date' } else { 'installed, update available' })
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Unreal link'; $d.Font = $fontUi; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.StartPosition = 'CenterParent'; $d.Width = 600; $d.Height = 300; $d.ShowInTaskbar = $false
    $l = New-Object System.Windows.Forms.Label; $l.Left = 14; $l.Top = 12; $l.Width = 560; $l.Height = 190
    $l.Text = "Lets dvcl revert, unshelve and get latest with Unreal open: Unreal lets go of the files, dvcl writes them, Unreal reloads them.`r`n`r`n" +
        "Engine:   " + $(if ($st.Engine) { $st.Engine } else { 'not found (open Unreal once, or Choose engine)' }) + "`r`n" +
        "Plugin:   " + $plug + "`r`n" +
        "Unreal:   " + $ans + "`r`n`r`n" +
        "Install builds the plugin for this engine (a few minutes, Unreal closed) and puts it in the engine, on for every project. Then open Unreal. Needs Visual Studio, Python 3, and in Unreal: Python Editor Script plugin with Enable Remote Execution."
    $d.Controls.Add($l)
    $bi = New-Object System.Windows.Forms.Button; $bi.Text = $(if (-not $st.Installed) { 'Install' } elseif ($st.UpToDate) { 'Reinstall' } else { 'Update' }); $bi.Left = 14; $bi.Top = 214; $bi.Width = 110; $bi.Enabled = [bool]$st.Engine
    $be = New-Object System.Windows.Forms.Button; $be.Text = 'Choose engine...'; $be.Left = 132; $be.Top = 214; $be.Width = 130
    $bc = New-Object System.Windows.Forms.Button; $bc.Text = 'Close'; $bc.Left = 474; $bc.Top = 214; $bc.Width = 100; $bc.DialogResult = 'Cancel'
    $br = New-Object System.Windows.Forms.Button; $br.Text = 'Remove'; $br.Left = 270; $br.Top = 214; $br.Width = 90; $br.Enabled = [bool]$st.Installed
    $d.Controls.AddRange(@($bi, $be, $br, $bc)); $d.CancelButton = $bc
    $script:UeLinkPick = ''
    $bi.Add_Click({ $d.Tag = 'install'; $d.Close() })
    $br.Add_Click({ $d.Tag = 'remove'; $d.Close() })
    $be.Add_Click({
        $fb = New-Object System.Windows.Forms.FolderBrowserDialog; $fb.Description = 'Unreal engine folder (the one with Engine inside, e.g. UE_5.8)'
        if ($fb.ShowDialog($d) -eq 'OK') {
            if (Test-Path -LiteralPath (Join-Path $fb.SelectedPath 'Engine\Build\BatchFiles\RunUAT.bat')) { $script:UeEngineSeen = $fb.SelectedPath; $d.Tag = 'again'; $d.Close() }
            else { [void][System.Windows.Forms.MessageBox]::Show($d, 'No Unreal engine there (Engine\Build\BatchFiles\RunUAT.bat missing).', 'Unreal link', 'OK', 'Warning') }
        }
    })
    Theme-Walk $d
    [void]$d.ShowDialog($form)
    if ($d.Tag -eq 'again') { Do-UeLink; return }
    if ($d.Tag -eq 'remove') {
        if (Get-Process UnrealEditor -ErrorAction SilentlyContinue) { [void][System.Windows.Forms.MessageBox]::Show($form, 'Close Unreal first, then Remove again.', 'Unreal link', 'OK', 'Warning'); return }
        if (-not (Ask-YesNo ('Remove the dvcl link from ' + $st.Engine + '?') 'Unreal link')) { return }
        $gone = @()
        foreach ($pd in @((Join-Path $st.Engine 'Engine\Plugins\Marketplace\DvclLink'), (Join-Path $st.Engine 'Engine\Plugins\DvclLink'))) {
            if (Test-Path -LiteralPath $pd) { try { Remove-Item -LiteralPath $pd -Recurse -Force; $gone += $pd } catch { & $script:OnSay ('Could not remove ' + $pd + ': ' + $_.Exception.Message) 'Red' } }
        }
        & $script:OnSay ('Unreal link removed (' + $gone.Count + ' folder(s)).') 'Gray'
        return
    }
    if ($d.Tag -ne 'install') { return }
    if (Get-Process UnrealEditor -ErrorAction SilentlyContinue) {
        [void][System.Windows.Forms.MessageBox]::Show($form, "Close Unreal first (save your work), then Install again.`r`nThe engine's plugin files cannot be replaced while it runs.", 'Unreal link', 'OK', 'Warning'); return
    }
    $script:UeInstEng = $st.Engine
    Begin-Op 'Installing the Unreal link'
    try {
        $script:UeInst = $null
        Run-Busy { $script:UeInst = Invoke-Pumped (Join-Path $PSHOME 'powershell.exe') @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:ToolDir 'ue\install.ps1'), $script:UeInstEng) $script:ToolDir } 'Building the plugin for your engine (a few minutes)'
        $last = @($script:UeInst.Lines | Where-Object { $_ -match '^(OK|FAIL)' }) | Select-Object -Last 1
        if ($script:UeInst -and $script:UeInst.Code -eq 0 -and $last -like 'OK*') {
            & $script:OnSay 'Unreal link installed. Open Unreal: it is on in every project of this engine.' 'Green'
            [void][System.Windows.Forms.MessageBox]::Show($form, "Unreal link installed.`r`nOpen Unreal: it is on in every project of this engine.", 'Unreal link', 'OK', 'Information')
        } else {
            $msg = $(if ($last) { $last } else { 'see ue\install.log' })
            & $script:OnSay ('Unreal link install failed: ' + $msg) 'Red'
            [void][System.Windows.Forms.MessageBox]::Show($form, ("Install failed:`r`n" + $msg + "`r`n`r`nDetails: ue\install.log"), 'Unreal link', 'OK', 'Error')
        }
    } finally { End-Op }
}

function Do-Recover {
    if (Op-Busy) { return }
    Run-Busy {
        if ($script:Paused) { Fail "Sync is paused: resume sync first, then recover." }
        [void](Recover-Pruned $script:Pending); Build-Tree
    }
}

# ---------------------------------------------------------------- Local / Depot trees
$script:PendingByPath = @{}
# ---------------------------------------------------------------- file state (icons + hover card, every view)
# One state per repo path: pending kind (A M D R !), C = in a changelist with no change (same as depot),
# and marks: L locked, O newer on the branch, S shelved. Indexes are lower-case paths.
$script:OwnIdx = @{}; $script:ShelvedIdx = @{}; $script:LockIdx = @{}; $script:IncomingIdx = @{}; $script:LastChange = @{}
$script:LocksAt = $null; $script:IncomingFor = ''; $script:LcBusy = ''; $script:StateCachesRead = $false
function Rebuild-ShelvedIdx {
    $script:ShelvedIdx = @{}
    if (-not $script:ShelfMap) { return }
    foreach ($k in @($script:ShelfMap.Keys)) { foreach ($sh in @($script:ShelfMap[$k])) { foreach ($f in @($sh.Files)) {
        if (-not $f -or -not $f.Path) { continue }
        $l = ([string]$f.Path).ToLowerInvariant(); if (-not $script:ShelvedIdx.ContainsKey($l)) { $script:ShelvedIdx[$l] = New-Object System.Collections.ArrayList }
        [void]$script:ShelvedIdx[$l].Add($(if ($sh.Local) { [string]$sh.Id + ' (local)' } else { [string]$sh.Name }))
    } } }
}
function File-State([string]$rel) {
    $l = $rel.ToLowerInvariant(); $k = ''
    $p = $script:PendingByPath[$rel]; if ($p) { $k = Kind-Letter $p.Kind }
    $cl = $script:OwnIdx[$l]
    if (-not $k -and $cl) { $k = 'C' }
    $f = ''
    if ($script:LockIdx.ContainsKey($l)) { $f += 'L' }
    if ($script:IncomingIdx.ContainsKey($l)) { $f += 'O' }
    if ($script:ShelvedIdx.ContainsKey($l)) { $f += 'S' }
    return [pscustomobject]@{ Rel = $rel; Kind = $k; Flags = $f; Pending = $p; Cl = $cl }
}
function Cl-Text($c) {
    if (-not $c) { return 'default' + $(if ($script:Branch) { ' [' + $script:Branch + ']' } else { '' }) }
    $b = $(if ($c.branch) { [string]$c.branch } else { [string]$script:Branch })
    return ('#' + $c.id + $(if ($b) { ' [' + $b + ']' } else { '' }) + ' ' + $c.name)
}
# The hover card of a file: what it is, where it stands, who holds it, what is coming
function State-Tip($st) {
    $l = $st.Rel.ToLowerInvariant()
    $t = New-Object System.Collections.Generic.List[string]
    $t.Add($st.Rel)
    $kind = @{ 'A' = 'new, pending'; 'M' = 'modified, pending'; 'D' = 'deleted, pending'; 'R' = 'renamed, pending'; '!' = 'CONFLICT, pending'; 'C' = 'in a changelist, no change (same as depot)'; '?' = 'pending' }[[string]$st.Kind]
    if (-not $kind) { $kind = 'no change (same as depot)' }
    $t.Add('State: ' + $kind)
    if ($st.Pending -or $st.Kind -eq 'C') { $t.Add('Changelist: ' + (Cl-Text $st.Cl)) }
    if ($st.Pending -and $st.Pending.Old) { $t.Add('Renamed from: ' + $st.Pending.Old) }
    if ($script:LockIdx.ContainsKey($l)) { $lk = $script:LockIdx[$l]; $t.Add('Locked' + $(if ($lk.Who) { ' by ' + $lk.Who } else { '' }) + '   (' + $lk.Line + ')') }
    if ($script:IncomingIdx.ContainsKey($l)) { $in = $script:IncomingIdx[$l]; $t.Add('Newer on ' + $script:Branch + ': ' + $in.Commit + ' by ' + $in.Author + ', ' + $in.Date + ': ' + $in.Desc + '   -> Get latest') }
    if ($script:ShelvedIdx.ContainsKey($l)) { $t.Add('Shelved in: ' + (@($script:ShelvedIdx[$l]) -join ', ')) }
    if ($script:LastChange.ContainsKey($l)) { $lc = $script:LastChange[$l]; if ($lc) { $t.Add('Last commit: ' + $lc.Id + ' by ' + $lc.Author + ', ' + (Format-CommitDate $lc.Date) + ': ' + (($lc.Desc -split "`n")[0]) + $(if ($lc.Workspace) { '  (' + $lc.Workspace + ')' } else { '' })) } else { $t.Add('Last commit: none (never submitted)') } }
    else { $t.Add('Last commit: reading...') }
    try { $fi = New-Object System.IO.FileInfo((Full-Path $st.Rel)); if ($fi.Exists) { $t.Add('On disk: ' + ('{0:N1} MB' -f ($fi.Length / 1MB)) + ', saved ' + $fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm')) } elseif (-not [System.IO.Directory]::Exists($fi.FullName)) { $t.Add('On disk: not on this PC') } } catch {}
    return ($t -join "`r`n")
}
# last commit of a hovered file: dv log -n 1 in the background, one at a time, kept for the session
function Want-LastChange([string]$rel) {
    $l = $rel.ToLowerInvariant()
    if ($script:LastChange.ContainsKey($l) -or $script:LcBusy -or $script:SyncMode -or -not $script:Root) { return }
    $script:LcBusy = $rel
    Start-DvAsync @('log', $rel, '-n', '1', '--date', 'iso') 'Apply-LastChange' $true $false ''
}
function Apply-LastChange($r) {
    $rel = $script:LcBusy; $script:LcBusy = ''
    if (-not $rel) { return }
    $c = $null; if ($r.Code -eq 0) { $c = @(Parse-Log $r.Lines | Select-Object -First 1)[0] }
    $script:LastChange[$rel.ToLowerInvariant()] = $c
    # the card already open for this file: shown again with its last commit
    if ($script:CardShown -and $script:CardFor -and $script:CardFor.Rel -eq $rel) { Card-Show }
}
# The hover card: shows only after the mouse rests ~1.2 s on the same file (not on every pass), hides as
# soon as the mouse moves to another row, leaves or clicks. Its last commit is asked for while it waits.
$script:Card = New-Object System.Windows.Forms.ToolTip; $script:Card.UseAnimation = $false; $script:Card.UseFading = $false
$script:CardFor = $null; $script:CardShown = $false
$cardTimer = New-Object System.Windows.Forms.Timer; $cardTimer.Interval = 1200
function Card-Hide {
    $cardTimer.Stop()
    if ($script:CardFor -and $script:CardShown) { try { $script:Card.Hide($script:CardFor.Ctl) } catch {} }
    $script:CardShown = $false; $script:CardFor = $null
}
function Card-Arm($ctl, $obj, [string]$rel, [string]$prefix = '') {
    if ($script:CardFor -and $script:CardFor.Obj -eq $obj) { return }
    Card-Hide
    $script:CardFor = [pscustomobject]@{ Ctl = $ctl; Obj = $obj; Rel = $rel; Prefix = $prefix }
    Want-LastChange $rel
    $cardTimer.Start()
}
function Card-Under($ctl) {
    $pt = $ctl.PointToClient([System.Windows.Forms.Cursor]::Position)
    if ($ctl -is [System.Windows.Forms.TreeView]) { return $ctl.GetNodeAt($pt) } else { return $ctl.GetItemAt($pt.X, $pt.Y) }
}
function Card-Show {
    $f = $script:CardFor; if (-not $f) { return }
    if ((Card-Under $f.Ctl) -ne $f.Obj) { Card-Hide; return }
    $pt = $f.Ctl.PointToClient([System.Windows.Forms.Cursor]::Position)
    $script:Card.Show(($f.Prefix + (State-Tip (File-State $f.Rel))), $f.Ctl, ($pt.X + 14), ($pt.Y + 22), 30000)
    $script:CardShown = $true
}
$cardTimer.Add_Tick({ $cardTimer.Stop(); Card-Show })
# a file row of any tree: arm the card
function Hover-Node($node) {
    if (-not $node -or -not $node.Tag) { return }
    $ty = [string]$node.Tag.Type; $rel = ''
    if ($ty -eq 'lfile') { $rel = Norm $node.Tag.Path } elseif ($ty -in 'dfile', 'stale', 'shelffile') { $rel = [string]$node.Tag.Path } elseif ($ty -eq 'file') { $rel = [string]$node.Tag.Item.Path }
    if (-not $rel) { return }
    Card-Arm $node.TreeView $node $rel
}
# locks: dv lock in the background (slow, ~10 s), at start then every 10 minutes and after a lock change
function Start-Locks([bool]$force = $false) {
    if (-not $script:Root -or $script:SyncMode) { return }
    if (-not $force -and $script:LocksAt -and ((Get-Date) - $script:LocksAt).TotalMinutes -lt 10) { return }
    $script:LocksAt = Get-Date
    Start-DvAsync @('lock') 'Apply-Locks' $true $false ''
}
function Set-LockIdx($rows) {
    $idx = @{}; foreach ($x in @($rows)) { if ($x -and $x.Path) { $idx[([string]$x.Path).ToLowerInvariant()] = $x } }
    $changed = ((@($idx.Keys | Sort-Object) -join '|') -ne (@($script:LockIdx.Keys | Sort-Object) -join '|'))
    $script:LockIdx = $idx
    return $changed
}
function Apply-Locks($r) {
    if ($r.Code -ne 0) { return }
    try { [System.IO.File]::WriteAllLines((Dvcl-File 'locks-cache.txt'), [string[]]@($r.Lines), $script:Utf8) } catch {}
    if (Set-LockIdx @(Parse-Locks $r.Lines)) { Restate-Views }
}
# newer files on the branch: listed in the background when the branch has new commits (kept for offline)
function Start-Incoming {
    if (-not $script:Root -or $script:SyncMode -or -not $script:Head -or -not $script:WsCommit -or $script:Head -eq $script:WsCommit) { return }
    $key = $script:WsCommit + '|' + $script:Head
    if ($script:IncomingFor -eq $key) { return }
    $script:IncomingFor = $key
    $ps = [powershell]::Create()
    [void]$ps.AddCommand((Join-Path $PSScriptRoot 'dvcl-incoming.ps1')).AddParameter('Workspace', $script:Root).AddParameter('WsCommit', $script:WsCommit)
    $job = [pscustomobject]@{ PS = $ps; Handle = $ps.BeginInvoke(); Args = @('(incoming)'); Done = 'Apply-Incoming'; Raw = $true; Quiet = $true; LogLines = $false; Sw = [Diagnostics.Stopwatch]::StartNew(); Busy = $false }
    [void]$script:Jobs.Add($job); $jobTimer.Start()
}
function Set-IncomingIdx($rows) { $idx = @{}; foreach ($x in @($rows)) { if ($x -and $x.Path) { $idx[([string]$x.Path).ToLowerInvariant()] = $x } }; $script:IncomingIdx = $idx }
function Apply-Incoming($r) {
    if ($r.Error) { Write-Log ('incoming: ' + $r.Error); $script:IncomingFor = ''; return }
    Set-IncomingIdx @($r.Rows)
    try {
        $lines = @("#dvcl-incoming1`t" + $script:WsCommit + "`t" + $script:Head) + @(@($r.Rows) | ForEach-Object { $_.Path + "`t" + $_.Commit + "`t" + $_.Author + "`t" + $_.Date + "`t" + $_.Desc })
        [System.IO.File]::WriteAllLines((Dvcl-File 'incoming-cache.tsv'), [string[]]$lines, $script:Utf8)
    } catch {}
    Restate-Views
}
# caches read once per session (locks; newer files, if taken at this workspace commit)
function Load-StateCaches {
    if ($script:StateCachesRead -or -not $script:Root) { return }
    $script:StateCachesRead = $true
    try { $f = Dvcl-File 'locks-cache.txt'; if (Test-Path -LiteralPath $f) { [void](Set-LockIdx @(Parse-Locks ([System.IO.File]::ReadAllLines($f)))) } } catch {}
    try {
        $f = Dvcl-File 'incoming-cache.tsv'
        if (Test-Path -LiteralPath $f) {
            $all = [System.IO.File]::ReadAllLines($f); $h = $all[0].Split("`t")
            if ($h.Count -gt 2 -and $h[1] -eq $script:WsCommit) {
                Set-IncomingIdx @($all | Select-Object -Skip 1 | ForEach-Object { $x = $_.Split("`t"); if ($x.Count -ge 5) { [pscustomobject]@{ Path = $x[0]; Commit = $x[1]; Author = $x[2]; Date = $x[3]; Desc = $x[4] } } })
                $script:IncomingFor = $script:WsCommit + '|' + $h[2]
            }
        }
    } catch {}
}
# the icons of every view again (marks changed)
function Restate-Views { Build-Tree; $script:LocalBuilt = $false; $script:DepotBuilt = $false; Show-Tab }
$script:LocalBuilt = $false
$script:DepotPaths = $null

# A node that still has to load its children carries one placeholder child with no Tag.
function Add-Placeholder($node) { $ph = $node.Nodes.Add('...'); $ph.ImageKey = 'none'; $ph.SelectedImageKey = 'none' }
function Is-Unloaded($node) { return ($node.Nodes.Count -eq 1 -and $null -eq $node.Nodes[0].Tag) }

# Icon + color by state; folders also get the badge when they are pending themselves (new folder)
function Mark-Pending($node, [string]$rel) {
    $isDir = $node.Tag.Type -in 'dir', 'ddir'
    $st = File-State $rel
    if ($st.Kind -and $st.Kind -ne 'C') { $node.ForeColor = $colKind[$st.Kind] }
    Set-Icon $node (State-IconKey $isDir $st.Kind $(if ($isDir) { '' } else { $st.Flags }))
}

# Tags: Local { Type dir|lfile; Path = full Windows path; Name }  Depot { Type ddir|dfile; Path = repo path; Name }
function Add-LocalChildren($nodes, [string]$dir) {
    try {
        $dirs  = @([System.IO.Directory]::GetDirectories($dir) | Sort-Object)
        $files = @([System.IO.Directory]::GetFiles($dir) | Sort-Object)
    } catch { return }
    foreach ($d in $dirs) {
        $name = [System.IO.Path]::GetFileName($d)
        if ($name -eq '.diversion' -or $name -eq '.dvcl') { continue }
        $n = [System.Windows.Forms.TreeNode]::new($name)
        $n.Tag = [pscustomobject]@{ Type = 'dir'; Path = $d; Name = $name }
        Mark-Pending $n (Norm $d)
        Add-Placeholder $n
        [void]$nodes.Add($n)
    }
    foreach ($f in $files) {
        $name = [System.IO.Path]::GetFileName($f)
        $n = [System.Windows.Forms.TreeNode]::new($name)
        $n.Tag = [pscustomobject]@{ Type = 'lfile'; Path = $f; Name = $name }
        Mark-Pending $n (Norm $f)
        [void]$nodes.Add($n)
    }
}

function Add-DepotChildren($nodes, [string]$dir) {
    $c = Get-DepotChildren $script:DepotPaths $dir
    foreach ($d in $c.Dirs) {
        $rel = $d; if ($dir) { $rel = $dir + '/' + $d }
        $n = [System.Windows.Forms.TreeNode]::new($d)
        $n.Tag = [pscustomobject]@{ Type = 'ddir'; Path = $rel; Name = $d }
        Mark-Pending $n $rel
        # not downloaded on this PC (selective sync): grey
        if (-not [System.IO.Directory]::Exists((Join-Path $script:Root ($rel -replace '/', '\')))) { $n.ForeColor = $script:Pal.Stale; Set-Icon $n 'folderoff'; $n.ToolTipText = 'not on this PC' }
        Add-Placeholder $n
        [void]$nodes.Add($n)
    }
    foreach ($f in $c.Files) {
        $rel = $f; if ($dir) { $rel = $dir + '/' + $f }
        $n = [System.Windows.Forms.TreeNode]::new($f)
        $n.Tag = [pscustomobject]@{ Type = 'dfile'; Path = $rel; Name = $f }
        Mark-Pending $n $rel
        [void]$nodes.Add($n)
    }
}

function Load-Children($node) {
    if (-not (Is-Unloaded $node)) { return }
    $node.Nodes.Clear()
    if ($node.Tag.Type -eq 'dir') { Add-LocalChildren $node.Nodes $node.Tag.Path }
    elseif ($node.Tag.Type -eq 'ddir') { Add-DepotChildren $node.Nodes $node.Tag.Path }
}

function Tree-Of([string]$kind) { if ($kind -eq 'depot') { return $tvDepot } else { return $tvLocal } }
function Bar-Of([string]$kind) { if ($kind -eq 'depot') { return $barDepot } else { return $barLocal } }

# Path shown in the path bar: Local = full Windows path, Depot = repo path
function Node-Display($node) { if (-not $node -or -not $node.Tag) { return '' }; return [string]$node.Tag.Path }
# Repo-relative path of a Local / Depot node
function Node-Rel($node) {
    if (-not $node -or -not $node.Tag) { return '' }
    if ($node.Tag.Type -in 'dir', 'lfile') { return (Norm $node.Tag.Path) }
    return [string]$node.Tag.Path
}

# Fill both trees after a refresh, then go back to the paths shown in their path bars.
# The depot list (dv ls, can take seconds) is kept per workspace commit: reloaded only when it changes.
$script:DepotBuilt = $false; $script:DepotLoading = $false; $script:DepotCommit = $null
function Show-Tab {
    if (-not $script:Root) { return }
    if (-not $script:LocalBuilt) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $tvLocal.BeginUpdate(); $tvLocal.Nodes.Clear()
        Add-LocalChildren $tvLocal.Nodes $script:Root
        $tvLocal.EndUpdate(); $script:LocalBuilt = $true
        if ($barLocal.Box.Text) { Navigate-Tree 'local' $barLocal.Box.Text $true }
        Write-Timing 'build-local-tree' $sw.Elapsed.TotalMilliseconds
    }
    if (-not $script:DepotBuilt) {
        if ($null -ne $script:DepotPaths -and $script:DepotPaths.Length -gt 0 -and $script:DepotCommit -eq $script:WsCommit) { Build-DepotTree }
        elseif ($null -ne ($cached = Read-DepotCache $script:WsCommit)) {
            # same commit as last time: the saved list is exact, no dv ls (15-40 s)
            $script:DepotPaths = $cached; $script:DepotCommit = $script:WsCommit
            Write-Log ('depot: cache for ' + $script:WsCommit + ' (' + $cached.Length + ' paths)')
            Build-DepotTree
        }
        elseif (-not $script:DepotLoading) {
            # new commit: dv ls in the background WITHOUT locking the window (only the Depot tree waits)
            $script:DepotLoading = $true
            $tvDepot.Nodes.Clear(); $ph = $tvDepot.Nodes.Add('Loading depot...'); $ph.ImageKey = 'none'; $ph.SelectedImageKey = 'none'
            Start-DvAsync @('ls') 'Apply-Depot' $true $false ''
        }
    }
}

function Build-DepotTree {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $tvDepot.BeginUpdate(); $tvDepot.Nodes.Clear()
    Add-DepotChildren $tvDepot.Nodes ''
    $tvDepot.EndUpdate(); $script:DepotBuilt = $true
    if ($barDepot.Box.Text) { Navigate-Tree 'depot' $barDepot.Box.Text $true }
    Write-Timing ('build-depot-tree (' + $script:DepotPaths.Length + ' paths)') $sw.Elapsed.TotalMilliseconds
}

function Apply-Depot($r) {
    $script:DepotLoading = $false
    try { $paths = Read-DepotResult $r }
    catch {
        $tvDepot.Nodes.Clear(); $ph = $tvDepot.Nodes.Add('Depot unavailable. F5.'); $ph.ImageKey = 'none'; $ph.SelectedImageKey = 'none'
        & $script:OnSay ('ERROR: ' + $_.Exception.Message) 'Red'; $script:DepotPaths = $null; return
    }
    $script:DepotPaths = $paths; $script:DepotCommit = $script:WsCommit
    Save-DepotCache $script:WsCommit $paths
    Build-DepotTree
}

# Expands a tree down to a path and selects it. Accepts a full Windows path inside the workspace,
# a repo path (MyGame/Content/...) and either slash. $quiet: no log line when not found.
function Navigate-Tree([string]$kind, [string]$text, [bool]$quiet = $false) {
    $t = ([string]$text).Trim().Trim('"')
    if (-not $t -or -not $script:Root) { return }
    $tree = Tree-Of $kind
    $rootFwd = ($script:Root -replace '\\', '/').TrimEnd('/')
    if (($t -replace '\\', '/').TrimEnd('/') -ieq $rootFwd) { $tree.SelectedNode = $null; return }
    $rel = Norm $t
    if ($rel -match '^[A-Za-z]:') { if (-not $quiet) { Say ("Not inside this workspace: " + $t) 'Yellow' }; return }
    $nodes = $tree.Nodes; $found = $null
    foreach ($seg in ($rel -split '/')) {
        if (-not $seg) { continue }
        $hit = $null
        foreach ($n in $nodes) { if ($n.Tag -and $n.Tag.Name -ieq $seg) { $hit = $n; break } }
        if (-not $hit) { if (-not $quiet) { Say ("Not found in the " + $kind + " tree: " + $rel) 'Yellow' }; break }
        $found = $hit
        Load-Children $hit
        if ($hit.Nodes.Count -gt 0) { $hit.Expand() }
        $nodes = $hit.Nodes
    }
    if ($found) { $tree.SelectedNode = $found; $found.EnsureVisible() }
}

$tvLocal.Add_BeforeExpand({ param($s, $e) Load-Children $e.Node })
$tvDepot.Add_BeforeExpand({ param($s, $e) Load-Children $e.Node })
$script:DrawTreeNode = {
    param($s, $e)
    if (-not $script:Dark -or $s.Focused -or -not ($e.State -band [System.Windows.Forms.TreeNodeStates]::Selected) -or $e.Bounds.Width -le 0) { $e.DrawDefault = $true; return }
    $b = New-Object System.Drawing.SolidBrush($script:Pal.Hi)
    $e.Graphics.FillRectangle($b, $e.Bounds); $b.Dispose()
    $fnt = $e.Node.NodeFont; if (-not $fnt) { $fnt = $s.Font }
    $fc = $e.Node.ForeColor; if ($fc.IsEmpty) { $fc = $script:Pal.Fore }
    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Node.Text, $fnt, $e.Bounds, $fc, [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, NoPrefix, SingleLine')
}
foreach ($t0 in @($tvLocal, $tvDepot, $tvWs)) { $t0.Add_DrawNode($script:DrawTreeNode) }
foreach ($t0 in @($tv, $tvLocal, $tvDepot, $tvWs)) { $t0.Add_LostFocus({ param($s, $e) $s.Invalidate() }); $t0.Add_GotFocus({ param($s, $e) $s.Invalidate() }) }
$tvLocal.Add_AfterSelect({ param($s, $e) $barLocal.Box.Text = Node-Display $e.Node; if ($e.Node.Tag) { History-Follow (Node-Rel $e.Node) } })
$tvDepot.Add_AfterSelect({ param($s, $e) $barDepot.Box.Text = Node-Display $e.Node; if ($e.Node.Tag) { History-Follow (Node-Rel $e.Node) } })
$tv.Add_AfterSelect({ param($s, $e) if ($e.Node.Tag -and $e.Node.Tag.Type -in 'file', 'stale', 'shelffile') { $r = Selected-Rel; if (-not $r -and $e.Node.Tag.Path) { $r = $e.Node.Tag.Path }; History-Follow $r } })

foreach ($b in @($barLocal, $barDepot)) {
    $b.Box.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Return') { Navigate-Tree $s.Tag $s.Text; $e.Handled = $true; $e.SuppressKeyPress = $true } })
    $b.Copy.Add_Click({ param($s, $e) $t = (Bar-Of $s.Tag).Box.Text; if ($t) { [System.Windows.Forms.Clipboard]::SetText($t) } })
    $b.Explorer.Add_Click({ param($s, $e) Open-PathInExplorer $s.Tag (Bar-Of $s.Tag).Box.Text })
}

function Open-InExplorer([string]$full) {
    if (Test-Path -LiteralPath $full -PathType Leaf) { Start-Process explorer.exe ('/select,"' + $full + '"') }
    elseif (Test-Path -LiteralPath $full) { Start-Process explorer.exe ('"' + $full + '"') }
    else { Say ("Not on disk: " + $full) 'Yellow' }
}
# Path bar text -> Explorer. Depot paths are repo paths: mapped to the workspace folder.
function Open-PathInExplorer([string]$kind, [string]$text) {
    $t = ([string]$text).Trim().Trim('"')
    if (-not $t) { if ($script:Root) { Open-InExplorer $script:Root }; return }
    if ($t -notmatch '^[A-Za-z]:') { $t = Join-Path $script:Root ($t -replace '/', '\') }
    Open-InExplorer $t
}
foreach ($t0 in @($tv, $tvLocal, $tvDepot)) {
    $t0.Add_NodeMouseHover({ param($s, $e) Hover-Node $e.Node })
    $t0.Add_MouseMove({ param($s, $e) if ($script:CardFor -and $script:CardFor.Ctl -eq $s -and (Card-Under $s) -ne $script:CardFor.Obj) { Card-Hide } })
    $t0.Add_MouseLeave({ Card-Hide }); $t0.Add_MouseDown({ Card-Hide })
}
$tvLocal.Add_NodeMouseDoubleClick({ param($s, $e) if ($e.Node.Tag -and $e.Node.Tag.Type -eq 'lfile') { Open-InExplorer $e.Node.Tag.Path } })
$tvDepot.Add_NodeMouseDoubleClick({ param($s, $e) if ($e.Node.Tag -and $e.Node.Tag.Type -eq 'dfile') { Open-InExplorer (Join-Path $script:Root ($e.Node.Tag.Path -replace '/', '\')) } })

# Pending items at or under a repo path ('' = everything)
function Pending-Under([string]$rel) {
    if (-not $rel) { return ,@($script:Pending) }
    return ,@($script:Pending | Where-Object { $_.Path -ieq $rel -or $_.Path.StartsWith($rel + '/', [StringComparison]::OrdinalIgnoreCase) })
}

# Drag a file or folder from Local / Depot onto a changelist: moves its pending files there
#   ...and onto the other tree: finds it there
$script:DragFind = $null
function Start-TreeDrag($src, [string]$rel, $items) {
    $script:DragFind = $rel
    $script:DragItems = $(if ($items -and @($items).Count -gt 0) { @($items) } else { $null })
    try { [void]$src.DoDragDrop('dvcl', [System.Windows.Forms.DragDropEffects]'Move, Link') }
    finally { $script:DragFind = $null; $script:DragItems = $null }
}
$dragFromTree = {
    param($s, $e)
    if (-not $e.Item.Tag) { return }
    $rel = Node-Rel $e.Item
    Start-TreeDrag $s $rel (Pending-Under $rel)
}
$tvLocal.Add_ItemDrag($dragFromTree)
$tvDepot.Add_ItemDrag($dragFromTree)

# Drop on Local / Depot (from a tree, a changelist or Windows Explorer): show it in that tree
function Drop-FindPath($data) {
    if ($data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $f = @($data.GetData([System.Windows.Forms.DataFormats]::FileDrop)); if ($f.Count) { return [string]$f[0] } }
    return $script:DragFind
}
$findDragOver = {
    param($s, $e)
    if (Drop-FindPath $e.Data) {
        if ($e.AllowedEffect -band [System.Windows.Forms.DragDropEffects]::Link) { $e.Effect = [System.Windows.Forms.DragDropEffects]::Link } else { $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy }
    } else { $e.Effect = [System.Windows.Forms.DragDropEffects]::None }
}
$findDrop = { param($s, $e) $p = Drop-FindPath $e.Data; if ($p) { $s.Focus(); Navigate-Tree $s.Tag $p } }
foreach ($t in @($tvLocal, $tvDepot)) { $t.AllowDrop = $true; $t.Add_DragEnter($findDragOver); $t.Add_DragOver($findDragOver); $t.Add_DragDrop($findDrop) }

# Right-click on Local / Depot
$menuL = New-Object System.Windows.Forms.ContextMenuStrip
function CL-MenuText([string]$nm) { if ($nm -eq 'default') { return 'default' }; $c = Find-CL $nm; if ($c) { return ('#' + $c.id + '  ' + $nm) }; return $nm }
$treeMenu = {
    param($s, $e)
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Right -or -not $e.Node.Tag) { return }
    $s.SelectedNode = $e.Node
    $rel = Node-Rel $e.Node
    $script:MenuItems = Pending-Under $rel
    $script:MenuRel = $rel
    $script:MenuDisplay = Node-Display $e.Node
    $menuL.Items.Clear()
    $n = $script:MenuItems.Count
    $mv = Add-MenuItem $menuL ("Move " + $n + " pending file(s) to") $null ($n -gt 0)
    foreach ($nm in (@('default') + @($script:CLs | ForEach-Object { $_.name }))) {
        $mi = Add-MenuItem $mv (CL-MenuText $nm) $null $true
        $mi.Tag = $nm
        $mi.Add_Click({ param($src, $ev) Do-Move $src.Tag $script:MenuItems })
    }
    [void]$mv.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void](Add-MenuItem $mv 'New changelist...' { [void](Do-NewCL $script:MenuItems) })
    [void]$menuL.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $isFile = $e.Node.Tag.Type -in 'lfile', 'dfile'
    [void](Add-MenuItem $menuL 'History' { Do-History $script:MenuRel } $isFile)
    if ($isFile) {
        [void](Add-MenuItem $menuL 'Lock' { Do-Lock @($script:MenuRel) $true })
        [void](Add-MenuItem $menuL 'Unlock' { Do-Lock @($script:MenuRel) $false })
    } else {
        [void](Add-MenuItem $menuL 'Download this folder to this PC' { Do-FolderSync $script:MenuRel $true })
        [void](Add-MenuItem $menuL 'Stop downloading this folder...' { Do-FolderSync $script:MenuRel $false })
    }
    $script:MenuOther = $(if ($s.Tag -eq 'depot') { 'local' } else { 'depot' })
    [void](Add-MenuItem $menuL ('Show in ' + $(if ($script:MenuOther -eq 'depot') { 'Depot' } else { 'Local' }) + ' tree') { Navigate-Tree $script:MenuOther $script:MenuRel })
    $mx = Add-MenuItem $menuL 'Show in Explorer' { Open-PathInExplorer 'local' $script:MenuDisplay }; $mx.ShortcutKeyDisplayString = 'Ctrl+Shift+S'
    [void](Add-MenuItem $menuL 'Copy path' { [System.Windows.Forms.Clipboard]::SetText($script:MenuDisplay) })
    Theme-Strip $menuL
    $menuL.Show($s, $e.Location)
}
$tvLocal.Add_NodeMouseClick($treeMenu)
$tvDepot.Add_NodeMouseClick($treeMenu)

# ---------------------------------------------------------------- update / bug report (GitHub)
# git status --porcelain lines -> the changed files (git's warnings on the way left out)
function Update-LocalChanges([string[]]$lines) { @(@($lines) | Where-Object { [string]$_ -match '^[ MADRCUT?]{2} \S' }) }
# git in dvcl's own folder. Its messages on stderr ("From https://..." at each pull) are not errors: the exit code is
function Run-Git([string[]]$a) {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $o = @(& git -C $script:ToolDir @a 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    return [pscustomobject]@{ Code = $c; Lines = $o }
}
function Do-Update {
    if (Op-Busy) { return }
    $script:Restart = $false
    Run-Busy {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $wc = New-Object System.Net.WebClient
        $wc.Headers['User-Agent'] = 'dvcl'
        $remote = $wc.DownloadString('https://raw.githubusercontent.com/' + $script:GhRepo + '/main/VERSION').Trim()
        $local = Get-LocalVersion
        if ([version]$remote -le [version]$local) {
            # updated outside this window: it still runs the older version
            if ([version]$local -gt [version]$script:RunVersion) { $script:Restart = Ask-YesNo ('dvcl ' + $local + ' is on disk, this window still runs ' + $script:RunVersion + '. Restart it now?') 'Update'; return }
            [void][System.Windows.Forms.MessageBox]::Show($form, ('dvcl ' + $local + ' is up to date.'), 'Update'); return
        }
        if (-not (Ask-YesNo ('Update dvcl ' + $local + ' to ' + $remote + '?') 'Update')) { return }
        $git = Get-Command git -ErrorAction SilentlyContinue
        if ($git -and (Test-Path -LiteralPath (Join-Path $script:ToolDir '.git'))) {
            # changes in dvcl's own folder stop a git pull: listed, and set aside (git stash, kept) if you say so
            $ch = @(Update-LocalChanges (Run-Git @('status', '--porcelain')).Lines)
            if ($ch.Count) {
                $more = $(if ($ch.Count -gt 8) { "`n... and " + ($ch.Count - 8) + ' more' } else { '' })
                if (-not (Ask-YesNo ("dvcl's own folder has local changes, an update cannot go over them:`n`n" + (@($ch | Select-Object -First 8) -join "`n") + $more + "`n`nSet them aside and update? (git stash: nothing lost, git stash pop brings them back)") 'Update')) { return }
                $g = Run-Git @('stash', 'push', '-u', '-m', ('dvcl update ' + (Get-Date -Format 'yyyy-MM-dd HH:mm') + ': local changes set aside'))
                if ($g.Code -ne 0) { Fail ('git stash failed: ' + ($g.Lines -join ' ')) }
                & $script:OnSay ('Local changes of the dvcl folder set aside: git -C "' + $script:ToolDir + '" stash list') 'Gray'
            }
            $g = Run-Git @('pull', '--ff-only')
            if ($g.Code -ne 0) { Fail ('git pull failed: ' + ($g.Lines -join ' ')) }
        } else {
            $zip = Join-Path $env:TEMP 'dvcl-update.zip'
            $x = Join-Path $env:TEMP ('dvcl-update-' + [guid]::NewGuid().ToString('N'))
            $wc.DownloadFile('https://github.com/' + $script:GhRepo + '/archive/refs/heads/main.zip', $zip)
            Expand-Archive -LiteralPath $zip -DestinationPath $x -Force
            $top = Get-ChildItem -LiteralPath $x -Directory | Select-Object -First 1
            Copy-Item -Path (Join-Path $top.FullName '*') -Destination $script:ToolDir -Recurse -Force
            Remove-Item -LiteralPath $zip, $x -Recurse -Force -ErrorAction SilentlyContinue
        }
        & $script:OnSay ('Updated to ' + $remote) 'Green'
        $script:Restart = Ask-YesNo ('dvcl updated to ' + $remote + '. Restart now?') 'Update'
    }
    if ($script:Restart) {
        Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"' + (Join-Path $script:ToolDir 'src\dvcl-gui.ps1') + '"'), ('"' + $script:Root + '"'))
        $form.Close()
    }
}

# Opens a new GitHub issue with versions only (no paths, no log: add what you want to share)
function Get-BugUrl {
    $body = "What happened:`n`n`nSteps to reproduce:`n1. `n`n---`ndvcl " + (Get-LocalVersion) + ' / Windows ' + [Environment]::OSVersion.Version + ' / PowerShell ' + $PSVersionTable.PSVersion
    return ('https://github.com/' + $script:GhRepo + '/issues/new?body=' + [Uri]::EscapeDataString($body))
}
# Text safe to post publicly: your folders, user, PC, e-mail and Diversion ids replaced
function Sanitize-Text([string]$t) {
    if (-not $t) { return $t }
    $pairs = @()
    if ($script:Root) { $pairs += ,@($script:Root.TrimEnd('\'), '<workspace>'); $pairs += ,@(($script:Root.TrimEnd('\') -replace '\\', '/'), '<workspace>') }
    if ($env:USERPROFILE) { $pairs += ,@($env:USERPROFILE, '<home>') }
    if ($script:ToolDir) { $pairs += ,@($script:ToolDir.TrimEnd('\'), '<dvcl>') }
    foreach ($pv in $pairs) { if ($pv[0]) { $t = [regex]::Replace($t, [regex]::Escape($pv[0]), $pv[1], 'IgnoreCase') } }
    if ($script:Root) { $leaf = Split-Path -Leaf $script:Root.TrimEnd('\'); if ($leaf.Length -ge 3) { $t = [regex]::Replace($t, ('\b' + [regex]::Escape($leaf) + '\b'), '<ws>', 'IgnoreCase') } }
    foreach ($w in @($env:USERNAME, $env:COMPUTERNAME)) { if ($w -and $w.Length -ge 3) { $t = [regex]::Replace($t, ('\b' + [regex]::Escape($w) + '\b'), '<user-or-pc>', 'IgnoreCase') } }
    $t = [regex]::Replace($t, '[\w.+-]+@[\w-]+\.[\w.-]+', '<email>')
    $t = [regex]::Replace($t, 'dv\.(ws|repo|branch|commit|shelf)\.[0-9a-f-]{8,}', 'dv.$1.<id>')
    return $t
}
# Report bug: a report file (version, system, dvcl's own log lines, cleaned) on the desktop, shown
# in Explorer, and a new GitHub issue with the summary filled in: drag the file into it.
function Do-ReportBug {
    $dvv = ''; try { $dvv = ((@(& dv version 2>&1 | ForEach-Object { "$_" }) | Select-Object -First 1)) } catch {}
    $lines = @()
    if ($script:Log -and (Test-Path -LiteralPath $script:Log)) {
        # dvcl's own lines only: Diversion's answers (file lists, commit texts) and ignore rules left out
        $lines = @(Get-Content -LiteralPath $script:Log -Tail 3000 | Where-Object { $_ -notmatch '^\[[^\]]+\]\s+(\||sample \|)' -and $_ -notmatch 'ignore file ' } | Select-Object -Last 400)
    }
    $sum = 'dvcl ' + (Get-LocalVersion) + ' / Windows ' + [Environment]::OSVersion.Version + ' / PowerShell ' + $PSVersionTable.PSVersion + ' / dv ' + $dvv + ' / ' + $(if ($script:Offline) { 'offline' } else { 'online' }) + ' / stay offline ' + $(if ($script:Root) { [string](Safety-On) } else { '?' })
    $rep = @('dvcl bug report ' + (Get-Date -Format s), $sum, '', 'Review before attaching: file paths from your project can appear below.', '', '---- dvcl log (last lines) ----') + $lines
    $f = Join-Path ([Environment]::GetFolderPath('Desktop')) 'dvcl-bug-report.txt'
    [System.IO.File]::WriteAllText($f, (Sanitize-Text ($rep -join "`r`n")), $script:Utf8)
    Start-Process explorer.exe ('/select,"' + $f + '"')
    $body = "What happened:`n`n`nSteps to reproduce:`n1. `n`nReport file: drag dvcl-bug-report.txt (on your desktop) here.`n`n---`n" + (Sanitize-Text $sum)
    Start-Process ('https://github.com/' + $script:GhRepo + '/issues/new?body=' + [Uri]::EscapeDataString($body))
    & $script:OnSay 'Bug report: dvcl-bug-report.txt on your desktop (cleaned of your paths, user and ids); a GitHub issue is open to attach it.' 'Gray'
}

# ---------------------------------------------------------------- theme
# Dark toolbars / menus without white outlines, dark scrollbars, dark title bar (compiled once, cached)
$script:UiSource = @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
namespace DvclNative {
  public class DarkColors : ProfessionalColorTable {
    Color b, bd, hl;
    public DarkColors(Color back, Color border, Color high) { b = back; bd = border; hl = high; UseSystemColors = false; }
    public override Color ToolStripGradientBegin { get { return b; } }
    public override Color ToolStripGradientMiddle { get { return b; } }
    public override Color ToolStripGradientEnd { get { return b; } }
    public override Color ToolStripBorder { get { return b; } }
    public override Color ToolStripDropDownBackground { get { return b; } }
    public override Color ToolStripContentPanelGradientBegin { get { return b; } }
    public override Color ToolStripContentPanelGradientEnd { get { return b; } }
    public override Color StatusStripGradientBegin { get { return b; } }
    public override Color StatusStripGradientEnd { get { return b; } }
    public override Color MenuStripGradientBegin { get { return b; } }
    public override Color MenuStripGradientEnd { get { return b; } }
    public override Color MenuBorder { get { return bd; } }
    public override Color MenuItemBorder { get { return hl; } }
    public override Color MenuItemSelected { get { return hl; } }
    public override Color MenuItemSelectedGradientBegin { get { return hl; } }
    public override Color MenuItemSelectedGradientEnd { get { return hl; } }
    public override Color MenuItemPressedGradientBegin { get { return hl; } }
    public override Color MenuItemPressedGradientMiddle { get { return hl; } }
    public override Color MenuItemPressedGradientEnd { get { return hl; } }
    public override Color ImageMarginGradientBegin { get { return b; } }
    public override Color ImageMarginGradientMiddle { get { return b; } }
    public override Color ImageMarginGradientEnd { get { return b; } }
    public override Color ButtonSelectedHighlight { get { return hl; } }
    public override Color ButtonSelectedBorder { get { return hl; } }
    public override Color ButtonSelectedGradientBegin { get { return hl; } }
    public override Color ButtonSelectedGradientMiddle { get { return hl; } }
    public override Color ButtonSelectedGradientEnd { get { return hl; } }
    public override Color ButtonPressedGradientBegin { get { return hl; } }
    public override Color ButtonPressedGradientMiddle { get { return hl; } }
    public override Color ButtonPressedGradientEnd { get { return hl; } }
    public override Color ButtonCheckedGradientBegin { get { return hl; } }
    public override Color ButtonCheckedGradientMiddle { get { return hl; } }
    public override Color ButtonCheckedGradientEnd { get { return hl; } }
    public override Color SeparatorDark { get { return bd; } }
    public override Color SeparatorLight { get { return b; } }
    public override Color GripDark { get { return b; } }
    public override Color GripLight { get { return b; } }
    public override Color OverflowButtonGradientBegin { get { return b; } }
    public override Color OverflowButtonGradientMiddle { get { return b; } }
    public override Color OverflowButtonGradientEnd { get { return b; } }
  }
  public class DarkRenderer : ToolStripProfessionalRenderer {
    public DarkRenderer(ProfessionalColorTable t) : base(t) { RoundedEdges = false; }
    protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e) { if (e.ToolStrip is ToolStripDropDown) base.OnRenderToolStripBorder(e); }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = e.Item.ForeColor; base.OnRenderArrow(e); }
  }
  public static class Win {
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string id);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  }
}
'@
$script:UiOk = $null
function Ensure-Ui {
    if ($null -eq $script:UiOk) { $script:UiOk = Ensure-Native 'DvclNative.DarkRenderer' 'dvclui' $script:UiSource @('System.Windows.Forms', 'System.Drawing') }
    return $script:UiOk
}

function Theme-Walk($root) {
    $P = $script:Pal; $d = $script:Dark; $ui = Ensure-Ui
    foreach ($c in @($root) + @(Get-Descendants $root)) {
        if ($c -eq $modeBar -or $c -eq $modeFlow -or $c -eq $modeLbl -or $c -eq $modeLine -or $c -eq $modeLineTop -or $c -eq $modeSep -or $c -eq $modeDesc -or $c -is [System.Windows.Forms.ProgressBar] -or $c -is [System.Windows.Forms.PictureBox]) { continue }
        if ($c -is [System.Windows.Forms.TreeView] -or $c -is [System.Windows.Forms.ListView] -or $c -is [System.Windows.Forms.CheckedListBox] -or ($c -is [System.Windows.Forms.TextBox])) {
            $c.BackColor = $(if ($c -eq $logBox) { $P.Log } else { $P.Input }); $c.ForeColor = $P.Fore
            if ($c -is [System.Windows.Forms.TreeView]) { $c.LineColor = $P.Muted }
            # no light 3D frames in dark; dark scrollbars / expanders (Windows 10+)
            if ($c -is [System.Windows.Forms.TreeView] -or $c -is [System.Windows.Forms.TextBox] -or $c -is [System.Windows.Forms.ListView]) { $c.BorderStyle = $(if ($d) { 'FixedSingle' } else { 'Fixed3D' }) }
            if ($c -is [System.Windows.Forms.TextBox] -and -not $c.Multiline -and $d) { $c.BorderStyle = 'FixedSingle' }
            if ($ui) { try { [void][DvclNative.Win]::SetWindowTheme($c.Handle, $(if ($d) { 'DarkMode_Explorer' } else { 'Explorer' }), $null) } catch {} }
            if ($c -is [System.Windows.Forms.ListView] -and $ui) {
                # column header (LVM_GETHEADER)
                try { $hh = [DvclNative.Win]::SendMessage($c.Handle, 0x101F, [IntPtr]::Zero, [IntPtr]::Zero); if ($hh -ne [IntPtr]::Zero) { [void][DvclNative.Win]::SetWindowTheme($hh, $(if ($d) { 'DarkMode_ItemsView' } else { 'Explorer' }), $null) } } catch {}
            }
            if ($c -is [System.Windows.Forms.TreeView]) {
                # double-buffered (TVM_SETEXTENDEDSTYLE, TVS_EX_DOUBLEBUFFER): no flicker on selection repaint
                if ($ui) { try { [void][DvclNative.Win]::SendMessage($c.Handle, 0x112C, [IntPtr]4, [IntPtr]4) } catch {} }
                # dark: no tree lines = dark expand arrows instead of light +/- boxes; dark path tooltip (TVM_GETTOOLTIPS)
                if ($c -eq $tv) { $c.ShowLines = -not $d }
                # dark: the selection of an unfocused tree is drawn dark (Windows draws it light)
                $c.DrawMode = $(if ($d -or $c -eq $tv) { 'OwnerDrawText' } else { 'Normal' })
                if ($ui) { try { $tt = [DvclNative.Win]::SendMessage($c.Handle, 0x1119, [IntPtr]::Zero, [IntPtr]::Zero); if ($tt -ne [IntPtr]::Zero) { [void][DvclNative.Win]::SetWindowTheme($tt, $(if ($d) { 'DarkMode_Explorer' } else { 'Explorer' }), $null) } } catch {} }
            }
        }
        elseif ($c -is [System.Windows.Forms.Button]) {
            if ($d) { $c.FlatStyle = 'Flat'; $c.BackColor = $P.Back; $c.ForeColor = $P.Fore; $c.FlatAppearance.BorderColor = $P.Border; $c.FlatAppearance.MouseOverBackColor = $P.Hi }
            else { $c.FlatStyle = 'System'; $c.UseVisualStyleBackColor = $true; $c.ForeColor = $P.Fore }
        }
        elseif ($c -is [System.Windows.Forms.Label]) { if ($c -ne $branchLbl) { $c.ForeColor = $P.Fore } }
        elseif ($c -is [System.Windows.Forms.ToolStrip]) { Theme-Strip $c }
        elseif ($c -is [System.Windows.Forms.Form] -or $c -is [System.Windows.Forms.Panel] -or $c -is [System.Windows.Forms.SplitContainer] -or $c -is [System.Windows.Forms.FlowLayoutPanel]) { $c.BackColor = $P.Back; $c.ForeColor = $P.Fore }
        if ($c -is [System.Windows.Forms.Form]) { Set-TitleDark $c $d }
    }
}
# Toolbars, status bar and menus: dark renderer without outlines, or back to Windows look
function Theme-Strip($c) {
    $P = $script:Pal
    if ($script:Dark -and (Ensure-Ui)) { $c.Renderer = New-Object DvclNative.DarkRenderer (New-Object DvclNative.DarkColors $P.Back, $P.Border, $P.Hi) }
    else { $c.RenderMode = 'ManagerRenderMode' }
    $c.BackColor = $P.Back; $c.ForeColor = $P.Fore
    foreach ($it in $c.Items) {
        if ($it -ne $btnGet -or $btnGet.Text -eq 'Get latest') { $it.ForeColor = $P.Fore }
        if ($it -is [System.Windows.Forms.ToolStripDropDownItem]) { foreach ($sub in $it.DropDownItems) { $sub.ForeColor = $P.Fore }; Theme-Strip $it.DropDown }
    }
}
function Get-Descendants($c) { foreach ($x in $c.Controls) { $x; Get-Descendants $x } }

# Windows 10/11 dark title bar (best effort)
function Set-TitleDark($f, [bool]$on) {
    if (-not (Ensure-Ui)) { return }
    try { $v = [int]$on; [void][DvclNative.Win]::DwmSetWindowAttribute($f.Handle, 20, [ref]$v, 4) } catch {}
}

function Apply-Theme([bool]$dark, [bool]$rebuild = $true) {
    $script:Dark = $dark
    $script:Pal = $(if ($dark) { $script:PalDark } else { $script:PalLight })
    foreach ($k in 'A', 'M', 'D', 'R') { $colKind[$k] = $script:Pal[$k] }
    $colKind['!'] = $script:Pal.X; $colKind['?'] = $script:Pal.Q
    Theme-Walk $form
    foreach ($f in (Float-Forms)) { Theme-Docked $f }
    Style-Zones
    foreach ($v in @($script:Views.Values)) { $v.Info.LinkColor = $script:Pal.Link; $v.Info.ActiveLinkColor = $script:Pal.Link; if ($v.Commits.Count) { Fill-Commits $v } }
    foreach ($m in @($menu, $menuL, $trayMenu, $script:TabMenu, $script:ViewMenu)) { if ($m) { Theme-Strip $m } }
    $btnTheme.Text = $(if ($dark) { 'Light' } else { 'Dark' })
    if ($script:Mode) { Set-Mode $script:Mode $modeDesc.Text }
    Set-BranchInfo; Show-WsChips
    if ($rebuild -and $script:Root) { Build-Tree; $script:LocalBuilt = $false; $script:DepotBuilt = $false; Show-Tab }
    Save-Settings
}

# ---------------------------------------------------------------- outside changes
# Another dvcl window, the command line or an agent may change changelists / shelves meanwhile:
# every change re-reads the file first (core), and this timer shows outside changes within 2 s.
$script:DbStamp = 0; $script:ShelfStamp = 0
function Get-Stamps {
    $a = 0; $b = 0
    try { if ($script:Db -and (Test-Path -LiteralPath $script:Db)) { $a = (Get-Item -LiteralPath $script:Db).LastWriteTimeUtc.Ticks } } catch {}
    try { $sd = Dvcl-File 'shelves'; if (Test-Path -LiteralPath $sd) { $b = (Get-Item -LiteralPath $sd).LastWriteTimeUtc.Ticks } } catch {}
    return @($a, $b)
}
# settings saved within 3 s of any change (a killed or updated window keeps its layout)
$saveTimer = New-Object System.Windows.Forms.Timer
$saveTimer.Interval = 3000
$saveTimer.Add_Tick({ if ($script:Root -and $script:LayoutReady) { Save-Layout; Save-Settings } })
$watchTimer = New-Object System.Windows.Forms.Timer
$watchTimer.Interval = 2000
$watchTimer.Add_Tick({
    if (-not $script:Root -or $script:BusyDepth -gt 0 -or $script:StatusRunning) { return }
    $st = Get-Stamps
    if ($script:DbStamp -eq 0) { $script:DbStamp = $st[0]; $script:ShelfStamp = $st[1]; return }
    if ($st[0] -ne $script:DbStamp -or $st[1] -ne $script:ShelfStamp) {
        $script:DbStamp = $st[0]; $script:ShelfStamp = $st[1]
        Load-Db; Load-Shelves; Build-Tree
        Write-Log 'changelists / shelves changed: view updated'
    }
})

# ---------------------------------------------------------------- toolbar
[void](Add-Btn 'Refresh' 'Reload pending changes (F5)' { Refresh-All })
[void]$tool.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void](Add-Btn 'New' 'New changelist; selected files move into it (Ctrl+N)' { [void](Do-NewCL (Target-Items-IfChecked)) })
[void](Add-Btn 'Submit...' 'Submit the selected changelist (Ctrl+Enter)' { Do-Submit })
[void](Add-Btn 'Shelve' 'Shelve the selected files or changelist to Diversion (team-visible), workspace untouched' { Do-Shelve })
[void](Add-Btn 'Revert...' 'Discard local changes of the selected files (your versions copied to .dvcl\revert-backup)' { Do-Revert })
[void](Add-Btn 'Shelves' 'List, unshelve or delete shelves' { Do-Shelves })
[void](Add-Btn 'Locks' 'Files locked in this repository' { Do-ShowLocks })
[void]$tool.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$btnGet = Add-Btn 'Get latest' "Pull the branch's new commits into your workspace (dv update)" { Do-GetLatest }
$ddTools = Add-DropBtn 'Tools' 'Changelist maintenance'
[void](Add-DropItem $ddTools 'Remove all not-pending entries' 'Drop entries Diversion no longer reports (committed elsewhere)' { Do-CleanStale '' })
[void](Add-DropItem $ddTools 'Recover entries lost by dvcl 0.2' 'Put back files that dvcl 0.2 dropped from changelists while sync was paused' { Do-Recover })
[void](Add-DropItem $ddTools 'Refresh offline record' "Online for this only: Diversion's own pending list and a new folder snapshot at the workspace's commit (fixes false changes after the workspace moved while offline)" { Do-RefreshRecord })
$miSafe = Add-DropItem $ddTools 'Stay offline (safety)' 'Sync is on only during an action (submit, shelve, revert, unshelve, get latest), never left on. A dvcl that stopped while online is undone within 15 s. Uploads only happen during those actions.' {
    if (Op-Busy) { return }
    Set-Safety (-not (Safety-On)); $miSafe.Checked = (Safety-On)
    & $script:OnSay ('Stay offline: ' + $(if (Safety-On) { 'on' } else { 'off' })) 'Gray'
    if ($script:Mode) { Set-Mode $script:Mode $modeDesc.Text }
}
$ddTools.Add_DropDownOpening({ if ($script:Root) { $miSafe.Checked = (Safety-On) } })
[void](Add-DropItem $ddTools 'Unreal link...' 'Revert / unshelve / get latest with Unreal open: status, install or update the dvcl link plugin' { Do-UeLink })
$ddBranch = Add-DropBtn 'Branch' 'The branch the workspace is on. Switch (refused with pending files), new branch, merge a branch into this one'
[void](Add-DropItem $ddBranch 'Switch to...' 'Switch the workspace to another branch (no pending files, Unreal closed)' { Do-BranchSwitch })
[void](Add-DropItem $ddBranch 'New branch...' 'Create a branch from the head of the current one (the workspace stays put)' { Do-BranchNew })
[void](Add-DropItem $ddBranch 'Merge a branch into this one...' 'dv merge: conflicts are resolved in the Diversion app' { Do-BranchMerge })
[void]$tool.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$ddView = Add-DropBtn 'View' 'Panels: drag a tab to move it, out of the window for its own window; right-click a tab for more'
foreach ($pid0 in @($script:Pads.Keys)) {
    $mi = Add-DropItem $ddView ($script:Pads[$pid0].Title) ('Bring ' + $script:Pads[$pid0].Title + ' to front') { param($src, $ev) Activate-Pad $src.Tag; $z = Zone-Of $src.Tag; if ($z -and $z.Form) { $z.Form.Activate() } }
    $mi.Tag = $pid0
}
[void]$ddView.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$miOfpa = Add-DropItem $ddView 'OFPA files: one line per level' "Unreal's one-file-per-actor files (__ExternalActors__) shown as one line per level, in changelists and shelves. Selecting the line selects all its files." { $script:GroupOfpa = -not $script:GroupOfpa; $miOfpa.Checked = $script:GroupOfpa; $script:Sel.Clear(); Build-Tree; Save-Settings }
$miOfpa.Checked = $script:GroupOfpa
[void](Add-DropItem $ddView 'Reset layout' 'Panels back to their places' { Reset-Layout })
[void](Add-Btn 'Repo...' 'Pick your Diversion workspace' { Do-ChangeRepo })
$bBug = Add-Btn 'Report bug' 'Open a new issue on GitHub' { Do-ReportBug }; $bBug.Alignment = 'Right'
$bUpd = Add-Btn 'Update' 'Check GitHub for a new version and update' { Do-Update }; $bUpd.Alignment = 'Right'
$btnTheme = Add-Btn 'Dark' 'Dark / light theme' { Apply-Theme (-not $script:Dark) }; $btnTheme.Alignment = 'Right'

# Selected files only (used by "New changelist": nothing selected = empty changelist)
function Target-Items-IfChecked {
    $sel = Sel-Items
    return ,$sel.ToArray()
}

# ---------------------------------------------------------------- tree events

$tv.Add_NodeMouseDoubleClick({ param($s, $e) if ($e.Node.Tag.Type -eq 'file') { $tv.SelectedNode = $e.Node; Do-ShowInExplorer } elseif ($e.Node.Tag.Type -eq 'cl') { $tv.SelectedNode = $e.Node; Do-EditDesc } })

# Drag files onto a changelist (or onto a file of it)
$tv.Add_AfterExpand({ param($s, $e) if ($script:InBuild) { return }; if ($e.Node.Tag.Type -eq 'shelf') { [void]$script:OpenShelves.Add([string]$e.Node.Tag.Shelf.Id) } elseif ($e.Node.Tag.Type -eq 'cl') { [void]$script:ClosedCLs.Remove([string]$e.Node.Tag.Name) } })
$tv.Add_AfterCollapse({ param($s, $e) if ($script:InBuild) { return }; if ($e.Node.Tag.Type -eq 'shelf') { [void]$script:OpenShelves.Remove([string]$e.Node.Tag.Shelf.Id) } elseif ($e.Node.Tag.Type -eq 'cl') { [void]$script:ClosedCLs.Add([string]$e.Node.Tag.Name) } })
$script:DragShelf = $null
$tv.Add_ItemDrag({
    param($s, $e)
    if ($e.Item.Tag.Type -in 'shelf', 'shelffile', 'shelfgroup') {
        # a shelf, or shelved files (the selected ones if this one is selected), onto a changelist = unshelve there
        $shn = $(if ($e.Item.Tag.Type -eq 'shelf') { $e.Item } else { $e.Item.Parent })
        $only = $null
        if ($e.Item.Tag.Type -in 'shelffile', 'shelfgroup') {
            if (Is-Sel $e.Item) { $only = @(Sel-ShelfPaths ([string]$shn.Tag.Shelf.Id)) } elseif ($e.Item.Tag.Type -eq 'shelfgroup') { $only = @($e.Item.Tag.Paths) } else { $only = @($e.Item.Tag.Path) }
            if ($only.Count -ge @($shn.Tag.Shelf.Files).Count) { $only = $null }
        }
        $script:DragShelf = @{ Shelf = $shn.Tag.Shelf; Only = $only }
        try { [void]$tv.DoDragDrop('dvcl', [System.Windows.Forms.DragDropEffects]'Move, Link') } finally { $script:DragShelf = $null }
        return
    }
    if ($e.Item.Tag.Type -notin 'file', 'ofpa') { return }
    # dragging a file outside the selection drags it alone (and selects it), like Explorer
    if (-not (Is-Sel $e.Item)) { Select-Click $e.Item ([System.Windows.Forms.Keys]::None) }
    $items = Target-Items-IfChecked
    Start-TreeDrag $tv $(if ($e.Item.Tag.Type -eq 'ofpa') { $e.Item.Tag.Folder } else { $e.Item.Tag.Item.Path }) $items
})
$tv.Add_DragOver({
    param($s, $e)
    $pt = $tv.PointToClient((New-Object System.Drawing.Point($e.X, $e.Y)))
    $n = $tv.GetNodeAt($pt)
    if ($n -and ($script:DragItems -or ($script:DragShelf -and $n.Tag.Type -eq 'cl'))) { $tv.SelectedNode = $n; $e.Effect = [System.Windows.Forms.DragDropEffects]::Move } else { $e.Effect = [System.Windows.Forms.DragDropEffects]::None }
})
$tv.Add_DragDrop({
    param($s, $e)
    $pt = $tv.PointToClient((New-Object System.Drawing.Point($e.X, $e.Y)))
    $n = $tv.GetNodeAt($pt)
    if ($n -and $script:DragShelf -and $n.Tag.Type -eq 'cl') { $d = $script:DragShelf; Do-Unshelve $d.Shelf ([string]$n.Tag.Name) $d.Only; return }
    if (-not $n -or -not $script:DragItems) { return }
    $to = $n.Tag.Name; if ($n.Tag.Type -ne 'cl') { $to = $n.Tag.Cl }
    Do-Move $to $script:DragItems
})

# Multi-select like Explorer: click = this file, Ctrl+click = add/remove, Shift+click = range
# (Ctrl+Shift = add range), arrows move it, Ctrl+A = all files, Esc = none.
# Clicking a changelist selects the changelist (= all its files for the commands).
$script:Anchor = $null
$tv.Add_NodeMouseClick({
    param($s, $e)
    $mods = [System.Windows.Forms.Control]::ModifierKeys
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Right) {
        # right-click outside the selection: that item alone
        if (-not (Is-Sel $e.Node)) { $tv.SelectedNode = $e.Node; Select-Click $e.Node ([System.Windows.Forms.Keys]::None) }
        return
    }
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
    if ($tv.HitTest($e.Location).Location -eq [System.Windows.Forms.TreeViewHitTestLocations]::PlusMinus) { return }
    Select-Click $e.Node $mods
})
$tv.Add_AfterSelect({
    param($s, $e)
    if ($e.Action -ne [System.Windows.Forms.TreeViewAction]::ByKeyboard) { return }
    $mods = [System.Windows.Forms.Control]::ModifierKeys
    if ($mods -band [System.Windows.Forms.Keys]::Control) { $tv.Invalidate(); return }   # Ctrl+arrows: move without selecting
    Select-Click $e.Node ($mods -band [System.Windows.Forms.Keys]::Shift)
})
function Select-Click($node, $mods) {
    $shift = ($mods -band [System.Windows.Forms.Keys]::Shift); $ctrl = ($mods -band [System.Windows.Forms.Keys]::Control)
    $ks = @(Node-Keys $node)
    if ($ks.Count -eq 0) {
        if (-not $ctrl) { $script:Sel.Clear() }; $script:Anchor = $null; $tv.Invalidate(); return
    }
    if ($shift -and $script:Anchor -and $script:Anchor.TreeView) {
        $all = Sel-Nodes; $a = $all.IndexOf($script:Anchor); $b = $all.IndexOf($node)
        if (-not $ctrl) { $script:Sel.Clear() }
        if ($a -ge 0 -and $b -ge 0) { for ($i = [Math]::Min($a, $b); $i -le [Math]::Max($a, $b); $i++) { foreach ($k in @(Node-Keys $all[$i])) { [void]$script:Sel.Add($k) } } }
    } elseif ($ctrl) {
        # an OFPA line = all its files at once
        if (Is-Sel $node) { foreach ($k in $ks) { [void]$script:Sel.Remove($k) } } else { foreach ($k in $ks) { [void]$script:Sel.Add($k) } }
        $script:Anchor = $node
    } else { $script:Sel.Clear(); foreach ($k in $ks) { [void]$script:Sel.Add($k) }; $script:Anchor = $node }
    $tv.Invalidate()
}
# Click below the last row: nothing selected, like Explorer
function Tree-EmptyClick($pt) { if (-not $tv.GetNodeAt($pt)) { $script:Sel.Clear(); $script:Anchor = $null; $tv.SelectedNode = $null; $tv.Invalidate() } }
$tv.Add_MouseDown({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Tree-EmptyClick $e.Location } })
function Check-AllFiles([bool]$on) {
    $script:Sel.Clear()
    if ($on) { foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) { if ($fn.Tag.Type -eq 'file') { [void]$script:Sel.Add($fn.Tag.Item.Path) } elseif ($fn.Tag.Type -eq 'ofpa') { foreach ($k in @($fn.Tag.Keys)) { [void]$script:Sel.Add($k) } } } } }
    $tv.Invalidate()
}
# Draws the selection (selected files; a selected changelist or other row)
$tv.Add_DrawNode({
    param($s, $e)
    $n = $e.Node
    if ($e.Bounds.Width -le 0 -or $e.Bounds.Height -le 0) { return }
    $on = (Is-Sel $n) -or ($n -eq $s.SelectedNode -and $n.Tag -and -not (Node-Key $n))
    $cur = ($n -eq $s.SelectedNode)
    $fnt = $n.NodeFont; if (-not $fnt) { $fnt = $s.Font }
    $main = [string]$n.Text; $sub = ''; $dsc = ''
    if ($n.Tag -and $n.Tag.PSObject.Properties['Main']) { $main = [string]$n.Tag.Main; $sub = [string]$n.Tag.Sub }
    if ($n.Tag -and $n.Tag.PSObject.Properties['Desc']) { $dsc = [string]$n.Tag.Desc }
    $fl = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, NoPrefix, SingleLine, NoPadding'
    $big = New-Object System.Drawing.Size(8000, $e.Bounds.Height)
    $w1 = [System.Windows.Forms.TextRenderer]::MeasureText($e.Graphics, $main, $fnt, $big, $fl).Width
    $wd = $(if ($dsc) { [System.Windows.Forms.TextRenderer]::MeasureText($e.Graphics, ('   ' + $dsc), $fontUi, $big, $fl).Width } else { 0 })
    $w2 = $(if ($sub) { [System.Windows.Forms.TextRenderer]::MeasureText($e.Graphics, ('   ' + $sub), $fnt, $big, $fl).Width } else { 0 })
    $r = New-Object System.Drawing.Rectangle($e.Bounds.X, $e.Bounds.Y, ([Math]::Max($e.Bounds.Width, $w1 + $wd + $w2 + 6)), $e.Bounds.Height)
    $bg = $s.BackColor
    if ($on) { $bg = $(if ($s.Focused) { $script:Pal.Sel } elseif ($script:Dark) { $script:Pal.Hi } else { [System.Drawing.Color]::FromArgb(217, 217, 217) }) }
    $b = New-Object System.Drawing.SolidBrush($bg); $e.Graphics.FillRectangle($b, $r); $b.Dispose()
    # one text grey for every row (state = icon), headers brighter, entries not pending dimmer
    $fc = $script:Pal.Row; $sc = $script:Pal.Muted
    if ($n.Tag -and $n.Tag.Type -eq 'cl') { $fc = $script:Pal.Fore }
    elseif ($n.Tag -and $n.Tag.Type -in 'stale', 'more') { $fc = $script:Pal.Stale }
    if ($on -and $s.Focused) { $fc = [System.Drawing.Color]::White; $sc = [System.Drawing.Color]::FromArgb(215, 225, 240) }
    $x = $r.X + 3
    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $main, $fnt, (New-Object System.Drawing.Rectangle($x, $r.Y, ($w1 + 4), $r.Height)), $fc, $fl)
    if ($dsc) { [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, ('   ' + $dsc), $fontUi, (New-Object System.Drawing.Rectangle(($x + $w1), $r.Y, ($wd + 4), $r.Height)), $fc, $fl) }
    if ($sub) { [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, ('   ' + $sub), $fnt, (New-Object System.Drawing.Rectangle(($x + $w1 + $wd), $r.Y, ($w2 + 4), $r.Height)), $sc, $fl) }
    if ($cur -and $s.Focused -and -not $on) { [System.Windows.Forms.ControlPaint]::DrawFocusRectangle($e.Graphics, $r) }
})
$tv.Add_KeyDown({
    param($s, $e)
    if ($e.Control -and $e.KeyCode -eq 'A') { Check-AllFiles $true; $e.Handled = $true; $e.SuppressKeyPress = $true }
    elseif ($e.KeyCode -eq 'Escape') { Check-AllFiles $false; $e.Handled = $true }
})

# Right-click menus
$menu = New-Object System.Windows.Forms.ContextMenuStrip
function Add-MenuItem($parent, [string]$text, [scriptblock]$onClick, [bool]$enabled = $true) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem($text)
    $mi.Enabled = $enabled
    if ($onClick) { $mi.Add_Click($onClick) }
    if ($parent -is [System.Windows.Forms.ContextMenuStrip]) { [void]$parent.Items.Add($mi) } else { [void]$parent.DropDownItems.Add($mi) }
    return $mi
}
$tv.Add_NodeMouseClick({
    param($s, $e)
    if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
    $tv.SelectedNode = $e.Node
    $menu.Items.Clear()
    # right-click on an OFPA line outside the selection: that line becomes the selection
    if ($e.Node.Tag.Type -in 'ofpa', 'shelfgroup' -and -not (Is-Sel $e.Node)) { Select-Click $e.Node ([System.Windows.Forms.Keys]::None) }
    if ($e.Node.Tag.Type -in 'shelf', 'shelffile', 'shelfgroup') {
        $script:MenuShelf = $e.Node.Tag; if ($e.Node.Tag.Type -in 'shelffile', 'shelfgroup') { $script:MenuShelf = $e.Node.Parent.Tag }
        $script:MenuShelfPath = $(if ($e.Node.Tag.Type -eq 'shelffile') { $e.Node.Tag.Path } else { '' })
        $script:MenuShelfSel = @(Sel-ShelfPaths ([string]$script:MenuShelf.Shelf.Id))
        $nf = @($script:MenuShelf.Shelf.Files).Count
        $part = ($script:MenuShelfSel.Count -gt 0 -and $script:MenuShelfSel.Count -lt $nf)
        $script:MenuUnOnly = $(if ($part) { $script:MenuShelfSel } else { $null })
        $un = Add-MenuItem $menu ($(if ($part) { 'Unshelve ' + $script:MenuShelfSel.Count + ' selected file(s) into' } else { 'Unshelve' + $(if ($nf) { ' ' + $nf + ' file(s)' } else { '' }) + ' into' })) $null
        # the shelf's own changelist first, then default, then the others
        $targets = @($script:MenuShelf.Cl) + @('default') + @($script:CLs | ForEach-Object { $_.name })
        $seen = @{}
        foreach ($t in $targets) {
            if (-not $t -or $seen.ContainsKey($t.ToLowerInvariant())) { continue }; $seen[$t.ToLowerInvariant()] = 1
            $mi = Add-MenuItem $un (CL-MenuText $t) $null; $mi.Tag = $t
            $mi.Add_Click({ param($src, $ev) Do-Unshelve $script:MenuShelf.Shelf ([string]$src.Tag) $script:MenuUnOnly })
        }
        # these shelved files are also checked out in another changelist: move them to this shelf's one
        # (no file is touched). One item per changelist they are in. Scope: the selected / clicked
        # shelved files, else the whole shelf.
        $scope = @($script:MenuShelf.Shelf.Files | ForEach-Object { $_.Path })
        if ($script:MenuShelfSel.Count) { $scope = @($script:MenuShelfSel) } elseif ($script:MenuShelfPath) { $scope = @($script:MenuShelfPath) }
        $groups = [ordered]@{}
        foreach ($sp in $scope) {
            $pi = $script:PendingByPath[$sp]; if (-not $pi) { continue }
            $o = Owner-Of $sp; $on = $(if ($o) { $o.name } else { 'default' })
            if ($on -ieq $script:MenuShelf.Cl) { continue }
            if (-not $groups.Contains($on)) { $groups[$on] = New-Object System.Collections.ArrayList }
            [void]$groups[$on].Add($pi)
        }
        foreach ($gk in @($groups.Keys)) {
            $mi = Add-MenuItem $menu ("Move " + $groups[$gk].Count + " checked-out file(s) from " + (CL-MenuText $gk) + " to " + (CL-MenuText $script:MenuShelf.Cl)) $null
            $mi.Tag = @($groups[$gk].ToArray())
            $mi.Add_Click({ param($src, $ev) Do-Move $script:MenuShelf.Cl @($src.Tag) })
        }
        [void](Add-MenuItem $menu 'Delete shelf...' { Do-DeleteShelf $script:MenuShelf.Shelf })
        if ($script:MenuShelf.Shelf.Local) { [void](Add-MenuItem $menu 'Open shelf folder' { Open-InExplorer ([System.IO.Path]::Combine((Dvcl-File 'shelves'), $script:MenuShelf.Shelf.Id)) }) }
        if ($script:MenuShelfPath) {
            [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
            [void](Add-MenuItem $menu 'Show in Local tree' { Navigate-Tree 'local' $script:MenuShelfPath })
            [void](Add-MenuItem $menu 'Show in Depot tree' { Navigate-Tree 'depot' $script:MenuShelfPath })
        }
        Theme-Strip $menu; $menu.Show($tv, $e.Location); return
    }
    $isCl = $e.Node.Tag.Type -eq 'cl'
    $clName = Selected-CL
    $items = Target-Items
    $mv = Add-MenuItem $menu ("Move " + $items.Count + " file(s) to") $null ($items.Count -gt 0)
    foreach ($nm in (@('default') + @($script:CLs | ForEach-Object { $_.name }))) {
        $target = $nm
        $mi = Add-MenuItem $mv (CL-MenuText $nm) $null ($nm -ne $clName -or (Target-Items-IfChecked).Count -gt 0)
        $mi.Tag = $target
        $mi.Add_Click({ param($src, $ev) Do-Move $src.Tag (Target-Items) })
    }
    [void]$mv.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void](Add-MenuItem $mv 'New changelist...' { [void](Do-NewCL (Target-Items)) })
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void](Add-MenuItem $menu ("Submit '" + $clName + "'...") { Do-Submit })
    [void](Add-MenuItem $menu ("Shelve '" + $clName + "'...") { Do-Shelve })
    [void](Add-MenuItem $menu ("Revert " + $items.Count + " file(s)...") { Do-Revert } ($items.Count -gt 0))
    [void](Add-MenuItem $menu ("Lock " + $items.Count + " file(s)") { Do-Lock @(Target-Items | ForEach-Object { $_.Path }) $true } ($items.Count -gt 0))
    [void](Add-MenuItem $menu ("Unlock " + $items.Count + " file(s)") { Do-Lock @(Target-Items | ForEach-Object { $_.Path }) $false } ($items.Count -gt 0))
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    if ($isCl) {
        [void](Add-MenuItem $menu 'Edit description...' { Do-EditDesc } ($clName -ne 'default'))
        [void](Add-MenuItem $menu 'Delete changelist' { Do-DeleteCL } ($clName -ne 'default'))
        [void](Add-MenuItem $menu 'New changelist...' { [void](Do-NewCL (Target-Items-IfChecked)) })
        $ns = [int]$e.Node.Tag.Stale
        [void](Add-MenuItem $menu ('Remove ' + $ns + ' not-pending entr' + $(if ($ns -eq 1) { 'y' } else { 'ies' })) { Do-CleanStale (Selected-CL) } ($ns -gt 0))
    } else {
        $isStale = $e.Node.Tag.Type -eq 'stale'
        if ($isStale) { [void](Add-MenuItem $menu 'Remove from changelist' { Do-RemoveEntry (Selected-Rel) }) }
        [void](Add-MenuItem $menu 'Show in Local tree' { Navigate-Tree 'local' (Selected-Rel) })
        [void](Add-MenuItem $menu 'Show in Depot tree' { Navigate-Tree 'depot' (Selected-Rel) })
        if ($e.Node.Tag.Type -ne 'ofpa') { [void](Add-MenuItem $menu 'History' { Do-History (Selected-Rel) }) }
        $mx = Add-MenuItem $menu 'Show in Explorer' { Do-ShowInExplorer }; $mx.ShortcutKeyDisplayString = 'Ctrl+Shift+S'
        [void](Add-MenuItem $menu 'Copy path' { [System.Windows.Forms.Clipboard]::SetText(($script:Root + '\' + ((Selected-Rel) -replace '/', '\'))) })
    }
    Theme-Strip $menu
    $menu.Show($tv, $e.Location)
})

# Keyboard
# Ctrl+Shift+S: show the selected item in Explorer, in the tree used last (Local, Depot or changelists)
$script:LastTree = $tv
foreach ($t in @($tv, $tvLocal, $tvDepot)) { $t.Add_Enter({ param($s, $e) $script:LastTree = $s }) }
function Do-OpenSelected {
    $t = $script:LastTree
    if ($t -eq $tv) { Do-ShowInExplorer; return }
    $n = $t.SelectedNode
    if (-not $n -or -not $n.Tag) { return }
    if ($t -eq $tvLocal) { Open-InExplorer $n.Tag.Path } else { Open-PathInExplorer 'depot' $n.Tag.Path }
}

$form.Add_KeyDown({
    param($s, $e)
    if ($script:BusyDepth -gt 0 -or $script:OpDepth -gt 0) { $e.Handled = $true; $e.SuppressKeyPress = $true; return }
    if ($e.Control -and $e.Shift -and $e.KeyCode -eq 'S') { Do-OpenSelected; $e.Handled = $true; $e.SuppressKeyPress = $true; return }
    if ($e.KeyCode -eq 'F5') { Refresh-All; $e.Handled = $true }
    elseif ($e.Control -and $e.KeyCode -eq 'N') { [void](Do-NewCL (Target-Items-IfChecked)); $e.Handled = $true }
    elseif ($e.Control -and $e.KeyCode -eq 'Return') { Do-Submit; $e.Handled = $true }
})

$form.Add_Shown({
    # saved panel layout (self-check and screenshot: default)
    $lay = $null; if (-not $SelfCheck -and -not $Shot) { $lay = $settings.layout }
    try { Apply-Layout $lay } catch { Write-Log ('layout: ' + $_.Exception.Message); Apply-Layout $null }
    # Repo: argument / current folder, else last used, else ask
    $root = $null
    if ($StartDir) { $root = Find-DvRoot $StartDir }
    if (-not $root -and $settings.lastRepo) { $root = Find-DvRoot $settings.lastRepo }
    # a workspace dvcl never used here: Diversion confirms it first (else: setup)
    $setupWhy = ''
    if ($root -and -not $SelfCheck -and -not $Shot -and -not (Test-Path -LiteralPath (Join-Path $root '.dvcl'))) {
        $v = Test-DvWorkspace $root
        if ($v -ne 'ok') { $setupWhy = $(if ($v -eq 'nodv') { "Diversion's dv command was not found." } else { $root + ' is not a Diversion workspace (' + $v + ').' }); $root = $null }
    }
    $script:SyncMode = [bool]$SelfCheck -or [bool]$Shot
    if ($settings.max -and -not $SelfCheck -and -not $Shot) { $form.WindowState = 'Maximized' }
    # dv / Unreal calls keep the window working (repaint, scroll, browse) while they run
    if (-not $script:SyncMode) { $script:PumpUi = { [System.Windows.Forms.Application]::DoEvents() } }
    # going offline waits at most 5 min for a download in progress (then the stay-offline timer pauses after it)
    $script:DownloadWaitMin = 5
    if (-not $SelfCheck -and -not $Shot) { $saveTimer.Start(); $fsTimer.Start(); $safeTimer.Start() }
    if ($Shot -or $settings.ui -ne 'light') { Apply-Theme $true $false }   # dark unless chosen light (screenshot: dark)
    if (-not $SelfCheck -and -not $Shot) { $watchTimer.Start() }
    if ($root) {
        Set-DvRoot $root; Save-Settings
        Write-Log ("==== dvcl window " + (Get-LocalVersion))
        try { Write-Timing 'powershell-start-to-script' ($script:ScriptStart - (Get-Process -Id $PID).StartTime).TotalMilliseconds } catch {}
        Write-Timing 'script-start-to-window' $script:Clock.Elapsed.TotalMilliseconds
        # stay offline: sync left on (a dvcl that stopped while online) is paused before anything else
        if (-not $SelfCheck -and -not $Shot -and (Safety-On) -and ((Read-OnlineMark) -or -not (Test-OfflineFlag))) {
            Run-Busy { $script:SafeDid = Safety-Check $false $true } 'Stay offline: checking sync'
            if ($script:SafeDid) { & $script:OnSay ('Stay offline: sync paused (' + $script:SafeDid + ').') 'Yellow' }
        }
        Refresh-All
    } else { Do-Setup $setupWhy }
    if ($SelfCheck) { Run-GuiSelfCheck; $form.Close() }
    if ($Shot) { Take-Shot $Shot; $form.Close() }
})

# README screenshot of the window as it is (demo workspace from tests\screenshot.ps1)
function Take-Shot([string]$png) {
    $form.WindowState = 'Normal'; $form.Width = 1280; $form.Height = 700
    [System.Windows.Forms.Application]::DoEvents()
    $split.SplitterDistance = [int]($split.Height * 0.6)
    $main.SplitterDistance = [int]($main.Width * 0.5)
    $trees.SplitterDistance = [int]($trees.Width * 0.5)
    # History panel with demo commits (the demo workspace has no Diversion): two not got yet
    $hp = 'MyGame/Content/Maps/Town/Town.umap'
    $mk = { param($n, $a, $d, $t) [pscustomobject]@{ Id = ('dv.commit.' + $n); Num = $n; Author = $a; Date = $d; Desc = $t } }
    $vHist.Commits = @((& $mk 14 'sam' '2026-11-12T09:10:00Z' 'Town: market square props'), (& $mk 13 'mapmodelers' '2026-11-11T17:42:00Z' 'Town: road decals and curbs'),
        (& $mk 12 'mapmodelers' '2026-11-10T16:20:00Z' 'Town blockout: roads and plots'), (& $mk 9 'sam' '2026-11-07T11:05:00Z' 'Town map, first pass'))
    $script:CommitFiles['dv.commit.13'] = [pscustomobject]@{ Ok = $true; Raw = @(); Files = @(
            [pscustomobject]@{ Kind = 'M'; Path = $hp }, [pscustomobject]@{ Kind = 'A'; Path = 'MyGame/Content/Maps/Town/Decals/DI_Curb_01.uasset' },
            [pscustomobject]@{ Kind = 'A'; Path = 'MyGame/Content/Maps/Town/Decals/DI_Road_Crack_02.uasset' }, [pscustomobject]@{ Kind = 'D'; Path = 'MyGame/Content/Maps/Town/Decals/DI_Old_Paint.uasset' }) }
    $vHist.Follow.Checked = $false; $vHist.Path.Text = $hp; $vHist.Loaded = $script:Root + '|' + $hp + '|' + $vHist.Limit
    Activate-Pad 'history'; Fill-Commits $vHist
    $vHist.List.Items[1].Selected = $true
    # shallowest modified file: shown without scrolling the trees sideways
    $first = @($script:Pending | Where-Object { (Kind-Letter $_.Kind) -eq 'M' } | Sort-Object { ($_.Path -split '/').Count }, { $_.Path.Length }) | Select-Object -First 1
    if ($first) { Navigate-Tree 'local' $first.Path $true; Navigate-Tree 'depot' $first.Path $true }
    $tv.Focus(); if ($first) { foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) { if ($fn.Tag.Type -eq 'file' -and $fn.Tag.Item.Path -eq $first.Path) { $tv.SelectedNode = $fn } } } }
    # workspaces: this one and a made-up laptop (status bar; the panel in front when DVCL_SHOT_PAD asks for it)
    $script:WsLoading = $true   # made up: Diversion is not asked
    if ($env:DVCL_SHOT_PAD) { Activate-Pad $env:DVCL_SHOT_PAD }
    $lap = [pscustomobject]@{ v = 1; ws = 'Town @ LAPTOP'; wsId = 'dv.ws.2'; branch = 'main'; commit = 'dv.commit.9'; sync = 'off'; n = 4; at = [DateTime]::UtcNow.AddMinutes(-12).ToString('o')
        def = [pscustomobject]@{ n = 1; files = @('M MyGame/Config/DefaultEngine.ini') }
        cls = @([pscustomobject]@{ id = 7; name = 'market_props'; desc = 'market square props'; branch = 'main'; n = 3; files = @('A MyGame/Content/Props/Stall/SM_Stall.uasset', 'A MyGame/Content/Props/Stall/T_Stall_BC.uasset', 'M MyGame/Content/Maps/Town/Town.umap') }) }
    $two = @([pscustomobject]@{ Name = 'Town @ STUDIO'; Id = 'dv.ws.1'; BranchId = 'dv.branch.1' }, [pscustomobject]@{ Name = 'Town @ LAPTOP'; Id = 'dv.ws.2'; BranchId = 'dv.branch.1' })
    $script:WsRows = @(Workspace-Rows $two @{ 'dv.branch.1' = 'main' } @{} $vHist.Commits (Share-Card $script:Pending 'main' 'dv.commit.12' $false) @($lap) 'main' @{} @{ 'dv.ws.2' = 'Laptop' })
    Show-Workspaces; Show-WsChips
    $lblWs.Text = 'Shared folder: D:\Sync\dvcl   1 other workspace there'
    foreach ($wn in $tvWs.Nodes) { if ($wn.Text -like '#7*') { $wn.Expand() } }
    $logBox.Clear()
    for ($i = 0; $i -lt 5; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
    $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
    $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

# ---------------------------------------------------------------- self-check (dvcl-gui -SelfCheck): drives the real window, writes a report, closes.
# Report: <tool>\tests\gui-selfcheck.txt (gitignored). Changes nothing: no submit, shelve, revert, sync, update or browser.
function Selfcheck-AsyncDone($res) { $script:scAsync = $res }

function Run-GuiSelfCheck {
    $r = New-Object System.Collections.ArrayList
    function C([string]$n, [bool]$c, [string]$d = '') { if ($c) { $script:scOk++ ; [void]$r.Add('PASS  ' + $n) } else { $script:scKo++; [void]$r.Add('FAIL  ' + $n + '   ' + $d) } }
    $script:scOk = 0; $script:scKo = 0
    try {
        C 'repo opened' ([bool]$script:Root)
        C 'icon loaded' ($null -ne $form.Icon)
        C 'version file' ((Get-LocalVersion) -ne '0.0.0') (Get-LocalVersion)
        C 'layout: default zones: Local | Depot | Changelists, Log below' ($trees.Panel1.Contains($tvLocal) -and $trees.Panel2.Contains($tvDepot) -and $main.Panel2.Contains($tv) -and $split.Panel2.Contains($logBox) -and $trees.Panel1.Width -gt 80 -and $trees.Panel2.Width -gt 80 -and $main.Panel2.Width -gt 100) ("" + $trees.Panel1.Width + ' / ' + $trees.Panel2.Width + ' / ' + $main.Panel2.Width)
        $n = 0; foreach ($z in @($script:Zones.Values)) { $n += $z.Pads.Count }
        C 'dock: 8 panels (Branches and Workspaces too), each in exactly one zone' ($script:Pads.Count -eq 8 -and $n -eq 8 -and @($script:Pads.Values | Where-Object { -not $_.Zone }).Count -eq 0) ([string]$n)
        $tb = [System.Drawing.Color]::White
        C 'branch: no tint on main, a soft one per job branch (same name, same color)' ((Branch-Tint 'main' $tb $false).ToArgb() -eq $tb.ToArgb() -and (Branch-Tint 'rural' $tb $false).ToArgb() -ne $tb.ToArgb() -and (Branch-Tint 'rural' $tb $false).ToArgb() -eq (Branch-Tint 'Rural' $tb $false).ToArgb() -and (Branch-Tint 'rural' $tb $false).R -gt 200)
        Set-ColShown $lvGr 'graph' 4 $false; $hc = ($lvGr.Columns[4].Width -eq 0 -and @($script:HiddenCols['graph']) -contains 4); Set-ColShown $lvGr 'graph' 4 $true
        C 'columns: a column hidden / shown again from the header menu, remembered in the settings' ($hc -and $lvGr.Columns[4].Width -gt 0 -and @($script:HiddenCols['graph']) -notcontains 4 -and $vSub.List.ContextMenuStrip -and $lvBr.ContextMenuStrip -and (Settings-Json '' $null) -like '*"cols"*')
        $brKeep = @($script:BrRows); $brAtKeep = $script:BrAt; $brCf = Branches-CacheFile; $brBak = $null; if (Test-Path -LiteralPath $brCf) { $brBak = [System.IO.File]::ReadAllBytes($brCf) }
        Apply-Branches ([pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'main'; Head = 'dv.commit.1'; Date = ''; Desc = 'x'; Workspaces = 'Town @ PC1 (this)'; Cls = '' }); Graph = $null; Error = $null })
        $script:BrCacheTried = $false; $script:BrRows = @(); Show-BranchesCache
        C 'branches: last list kept and shown again at start (cache), workspaces column filled' (@($script:BrRows).Count -eq 1 -and [string]$script:BrRows[0].Workspaces -eq 'Town @ PC1 (this)' -and $lvBr.Items.Count -eq 1 -and $lblBr.Text -like '*Updated*')
        $script:BrRows = $brKeep; $script:BrAt = $brAtKeep
        # ---- Workspaces panel, status bar: made-up cards of two workspaces (put back after)
        $wsKeep = @($script:WsRows); $wsShow = $script:WsShow
        $fm = [ordered]@{ v = 1; ws = 'Town @ PC1'; wsId = 'dv.ws.a1'; branch = 'main'; commit = 'dv.commit.9'; sync = 'off'; n = 2; def = [ordered]@{ n = 1; files = @('M Game/A.uasset') }; cls = @([ordered]@{ id = 3; name = 'roof'; desc = 'roof tiles'; branch = 'main'; n = 1; files = @('A Game/B.uasset') }); at = '' }
        $fo = [pscustomobject]@{ v = 1; ws = 'Town @ PC2'; wsId = 'dv.ws.b2'; branch = 'main'; commit = 'dv.commit.7'; sync = 'on'; n = 3; def = [pscustomobject]@{ n = 3; files = @('M Game/C.uasset', 'M Game/D.uasset', 'D Game/E.uasset') }; cls = @(); at = [DateTime]::UtcNow.AddMinutes(-90).ToString('o') }
        $fw = @([pscustomobject]@{ Name = 'Town @ PC1'; Id = 'dv.ws.a1'; BranchId = 'dv.branch.1' }, [pscustomobject]@{ Name = 'Town @ PC2'; Id = 'dv.ws.b2'; BranchId = 'dv.branch.1' })
        $script:WsRows = @(Workspace-Rows $fw @{ 'dv.branch.1' = 'main' } @{} @(Parse-Log @('commit dv.commit.9', 'commit dv.commit.8', 'commit dv.commit.7')) $fm @($fo) 'main' @{} @{})
        Set-WsShow 'All'; Show-Workspaces; $nAll = $tvWs.Nodes.Count
        Set-WsShow 'Others'; $nOth = $tvWs.Nodes.Count; Fill-WsNode $tvWs.Nodes[0]; $nOthF = $tvWs.Nodes[0].Nodes.Count
        Set-WsShow 'Mine'; $nMine = $tvWs.Nodes.Count
        C 'workspaces: a row each in its color (this one first), commits behind, pending per changelist; All / Others / Mine below' ($lvWs.Items.Count -eq 2 -and $lvWs.Items[0].Text -like '*Town @ PC1*(this)*' -and $lvWs.Items[0].SubItems[1].Text -eq 'up to date' -and $lvWs.Items[0].SubItems[2].Text -eq '2 files: default 1, #3 1' -and $lvWs.Items[1].SubItems[1].Text -eq '2 behind' -and $lvWs.Items[1].SubItems[2].Text -eq '3 files: default 3' -and $nAll -eq 3 -and $nOth -eq 1 -and $nOthF -eq 3 -and $nMine -eq 2 -and $lvWs.Items[0].ForeColor.ToArgb() -ne $lvWs.Items[1].ForeColor.ToArgb()) ('rows ' + $lvWs.Items.Count + ' all ' + $nAll + ' others ' + $nOth + '/' + $nOthF + ' mine ' + $nMine)
        Show-WsChips
        C 'workspaces: status bar has the other workspace in its color (pending, behind, last seen)' ($script:SbPeers[0].Text -like '* PC2: 3 pending, 2 behind (1 h ago)' -and $script:SbPeers[0].ForeColor.ToArgb() -eq $lvWs.Items[1].ForeColor.ToArgb() -and $script:SbPeers[1].Text -eq '' -and $sbMine.Text -eq '') ([string]$script:SbPeers[0].Text)
        $script:WsRows = $wsKeep; Set-WsShow $wsShow; Show-Workspaces; Show-WsChips
        C 'update: local changes of dvcl''s own folder found (git status lines), a warning left out' (@(Update-LocalChanges @(' M src/a.ps1', '?? tools/b.ps1', 'warning: LF will be replaced by CRLF')).Count -eq 2)
        $frK = $script:FsRules; $fhK = $script:FsHidden; $script:FsRules = @((New-IgnoreRule '*.log' $false $false $false ''), (New-IgnoreRule 'Saved' $true $false $false '')); $script:FsHidden = @{}
        C 'up to date by itself: files the ignore rules hide do not refresh the list, any other does' (-not (Fs-Matters @('Game/tools/run.log', 'Game/Saved/x.bin')) -and (Fs-Matters @('Game/tools/run.log', 'Game/Content/A.uasset')) -and (Fs-Matters $null) -and -not (Fs-Matters @()))
        $script:FsRules = $frK; $script:FsHidden = $fhK
        $rg = $null; if (Get-Command git -ErrorAction SilentlyContinue) { try { $rg = Run-Git @('rev-parse', '--verify', 'no-such-name') } catch { $rg = [pscustomobject]@{ Code = 0; Lines = @([string]$_) } } }
        C 'update: what git writes on stderr is not taken for an error, its exit code is' ($null -eq $rg -or ($rg.Code -ne 0 -and @($rg.Lines).Count -ge 1)) ($(if ($rg) { [string]$rg.Code + ' ' + ($rg.Lines -join ' ') } else { '' }))
        if ($brBak) { [System.IO.File]::WriteAllBytes($brCf, $brBak) } else { Remove-Item -LiteralPath $brCf -ErrorAction SilentlyContinue }
        # file state: icons with marks, C = in a changelist with no change, hover card
        $oKeep = $script:OwnIdx; $lKeep = $script:LockIdx; $iKeep = $script:IncomingIdx
        $script:OwnIdx = @{ 'game/t/same.uasset' = [pscustomobject]@{ id = 7; name = 'town'; branch = 'job001'; files = @() } }
        $script:LockIdx = @{ 'game/t/same.uasset' = [pscustomobject]@{ Path = 'Game/T/same.uasset'; Who = 'sam'; Line = 'Game/T/same.uasset locked by sam' } }
        $script:IncomingIdx = @{ 'game/t/same.uasset' = [pscustomobject]@{ Path = 'Game/T/same.uasset'; Commit = 'dv.commit.9'; Author = 'al'; Date = '2026-11-28 10:00'; Desc = 'roof' } }
        $fs = File-State 'Game/T/same.uasset'; $ftip = State-Tip $fs; $fk = State-IconKey $false $fs.Kind $fs.Flags
        $script:OwnIdx = $oKeep; $script:LockIdx = $lKeep; $script:IncomingIdx = $iKeep
        C 'file state: in a changelist with no change = C, locked + newer marks, hover card says it all' ($fs.Kind -eq 'C' -and $fs.Flags -eq 'LO' -and $fk -eq 'file-C+LO' -and $icons.Images.ContainsKey($fk) -and $ftip -like '*no change (same as depot)*' -and $ftip -like '*#7 `[job001`] town*' -and $ftip -like '*Locked by sam*' -and $ftip -like '*Newer on*dv.commit.9 by al*Get latest*') ($fk + ' | ' + ($ftip -replace "`r`n", ' / '))
        C 'hover card: shows after a moment (not on every pass), no instant tooltips on the trees' ($cardTimer.Interval -ge 1000 -and -not $tv.ShowNodeToolTips -and -not $tvLocal.ShowNodeToolTips -and -not $tvDepot.ShowNodeToolTips -and -not $vSub.Files.ShowItemToolTips)
        C 'branch switch: checklist dialog and checks in place' ((Get-Command Show-SwitchCheck -ErrorAction SilentlyContinue) -and (Get-Command Get-SwitchCheck -ErrorAction SilentlyContinue) -and $lvBr.Columns[4].Text -eq 'Workspaces on it')
        # get latest: the per-file choice (dialog driven by the check itself)
        $rc = @([pscustomobject]@{ Path = 'X/a.uasset'; Mine = 'M'; Theirs = [pscustomobject]@{ Path = 'X/a.uasset'; Kind = 'M'; Commit = 'dv.commit.9'; Author = 'sam'; Date = '2026-12-21 10:00'; Desc = 'x' } }, [pscustomobject]@{ Path = 'X/b.uasset'; Mine = 'D'; Theirs = 'X/b.uasset' })
        $script:scRes = ''
        $script:ResolveAuto = { param($dd, $ll, $bm, $bc, $bo) $ll.Items[1].Selected = $true; $bm.PerformClick(); $script:scRes = $bo.Text + ' | ' + $ll.Items[0].Text + ',' + $ll.Items[1].Text + ' | ' + $ll.Items[0].SubItems[3].Text; $bo.PerformClick() }
        $rm = Show-ResolveDialog $rc
        $script:ResolveAuto = { param($dd, $ll, $bm, $bc, $bo) $bc.PerformClick() }
        $rn = Show-ResolveDialog $rc
        $script:ResolveAuto = $null
        C 'get latest: files changed on both sides listed with who / when, per-file choice returned, Cancel = nothing' ($null -ne $rm -and @($rm).Count -eq 1 -and @($rm)[0] -eq 'X/b.uasset' -and $script:scRes -like "Get latest (1 branch's, 1 yours) | Branch's,Yours | modified by sam, 2026-12-21 10:00 (dv.commit.9)*" -and $null -eq $rn) ($script:scRes + ' :: ' + (@($rm) -join ','))
        C 'submitted: Workspace column (from the [ws: ...] line dvcl adds)' ($vSub.List.Columns[3].Text -eq 'Workspace' -and $vSub.List.Columns[4].Text -eq 'Description')
        $cln = @($tv.Nodes | Where-Object { $_.Tag -and $_.Tag.Type -eq 'cl' })
        C 'changelists: grey icons, [branch] after the number, default first, plain background' ($cln.Count -ge 1 -and @($cln | Where-Object { $_.ImageKey -notin 'cl', 'cldef' }).Count -eq 0 -and $cln[0].Tag.Name -eq 'default' -and (-not $script:Branch -or [string]$cln[0].Tag.Main -like ('default  `[' + $script:Branch + '`]')) -and $tv.BackColor.ToArgb() -eq $script:Pal.Input.ToArgb()) (($cln | Select-Object -First 3 | ForEach-Object { [string]$_.Tag.Main }) -join ' | ')
        $script:ModeHover = $true; Paint-ModeBtn; $hv = $modeLbl.Text; $script:ModeHover = $false; Paint-ModeBtn
        $want = @{ 'on' = 'CONNECT'; 'off' = 'DISCONNECT'; 'retry' = 'RETRY'; '' = $script:ModeShown }[[string]$modeLbl.Tag]
        C 'state bar: grey section, connection icon, hover shows what a click does' ($modeBar.BackColor.ToArgb() -eq $script:Pal.Bar.ToArgb() -and $script:ModeImage -and $hv -eq $want -and $modeLbl.Text -eq $script:ModeShown -and $script:ChipBranch -eq $script:Branch -and $chipBox.Width -gt 34) ($hv + ' / ' + $modeLbl.Text + ' / tag ' + [string]$modeLbl.Tag)
        C 'branch: shown in the title (taskbar) and the Branch menu' (($script:Branch -eq '' -or ($form.Text -like ('dvcl `[' + $script:Branch + '`]*') -and $ddBranch.Text -eq ('Branch: ' + $script:Branch)))) ($form.Text + ' | ' + $ddBranch.Text)
        Dock-Pad 'pending' 'bottom'; Dock-Pad 'submitted' 'bottom'; Dock-Pad 'workspaces' 'bottom'; [System.Windows.Forms.Application]::DoEvents()
        $f1 = $split.Panel2.Contains($tv) -and $main.Panel2Collapsed
        Apply-Layout $null
        C 'dock: moved panels fold their empty zone; reset puts them back' ($f1 -and $main.Panel2.Contains($tv) -and -not $main.Panel2Collapsed -and (Zone-Of 'submitted').Name -eq 'right')
        $zf = Float-Pad 'history' (New-Object System.Drawing.Rectangle(($form.Left + 40), ($form.Top + 40), 400, 300)); [System.Windows.Forms.Application]::DoEvents()
        $f2 = ($zf.Form.Visible -and $vHist.Root.FindForm() -eq $zf.Form -and $zf.Form.Owner -eq $form)
        $zf.Form.Close(); [System.Windows.Forms.Application]::DoEvents()
        C 'dock: own window; closing it puts the panel back' ($f2 -and (Zone-Of 'history').Name -eq 'bottom' -and $script:Zones.Count -eq 4) ([string]$script:Zones.Count)
        Dock-Pad 'log' 'left'; $zf = Float-Pad 'depot' (New-Object System.Drawing.Rectangle(($form.Left + 60), ($form.Top + 60), 400, 300)); Dock-Pad 'history' $zf.Name
        $saved = (Get-Layout) | ConvertTo-Json -Depth 8 | ConvertFrom-Json
        Apply-Layout $null; Apply-Layout $saved; [System.Windows.Forms.Application]::DoEvents()
        $zd = Zone-Of 'depot'
        C 'dock: layout saved and restored (zones, own window with 2 tabs)' ((Zone-Of 'log').Name -eq 'left' -and $zd.Form -and $zd.Pads.Count -eq 2 -and (Zone-Of 'history') -eq $zd) ("" + (Zone-Of 'log').Name + ' / ' + $zd.Name)
        Apply-Layout $null
        C 'dock: tabs styled, menus ready' ($script:Zones.right.Strip.Controls.Count -eq 3 -and $script:TabMenu -and $script:ViewMenu)
        # Submitted / History: real dv answers (INFO only: depends on Diversion being reachable)
        Load-Commits 'submitted' $true
        [void]$r.Add('INFO  submitted: ' + $vSub.Info.Text)
        [void]$r.Add('INFO  submitted: ' + $vSub.Commits.Count + ' parsed; first: ' + (@($vSub.Commits | Select-Object -First 1 | ForEach-Object { $_.Id + ' | ' + $_.Author + ' | ' + $_.Date + ' | ' + ($_.Desc -replace "`n", ' / ') }) -join ''))
        foreach ($l in @($vSub.Raw | Select-Object -First 12)) { [void]$r.Add('INFO  dv log | ' + $l) }
        if ($vSub.Commits.Count) {
            $cid = $vSub.Commits[0].Id; Load-Files 'submitted' $cid; $cf = $script:CommitFiles[$cid]
            if ($cf) { [void]$r.Add('INFO  commit files: ' + @($cf.Files).Count + ' parsed; first: ' + (@($cf.Files | Select-Object -First 2 | ForEach-Object { $_.Kind + ' ' + $_.Path }) -join ' ; ')); foreach ($l in @($cf.Raw | Select-Object -First 10)) { [void]$r.Add('INFO  dv show | ' + $l) } }
            else { [void]$r.Add('INFO  commit files: dv show failed') }
            C 'submitted: commits listed with numbers' ($vSub.List.Items.Count -gt 0 -and $vSub.List.Items[0].Text -match '^\d+$') $vSub.List.Items[0].Text
            C 'submitted: dates as yyyy-MM-dd HH:mm (local)' ($vSub.List.Items[0].SubItems[1].Text -match '^\d{4}-\d\d-\d\d \d\d:\d\d$') $vSub.List.Items[0].SubItems[1].Text
            C 'submitted: commit files parsed' ($cf -and @($cf.Files).Count -gt 0)
        }
        $vHist.Path.Text = ''; Load-Commits 'history' $true
        C 'history: asks for a path when none' ($vHist.Info.Text -like 'Select a file*') $vHist.Info.Text
        C 'icons: image list set on the three trees' ((@($tv, $tvLocal, $tvDepot) | Where-Object { $_.ImageList -and $_.ImageList.Images.ContainsKey('file-A') }).Count -eq 3 -and $icons.Images.Count -ge 18) ([string]$icons.Images.Count)
        C 'numbers: changelist rows start with #id' (@($tv.Nodes | Where-Object { $_.Tag.Name -ne 'default' -and $_.Text -notmatch '^#\d+  ' }).Count -eq 0)
        C 'find: Local and Depot accept drops' ($tvLocal.AllowDrop -and $tvDepot.AllowDrop)
        if (Find-UeEngine) { $uv = Invoke-Ue "import unreal`nprint(unreal.DvclLinkLibrary.version() if hasattr(unreal, 'DvclLinkLibrary') else 'DVCL nolink')"; [void]$r.Add('INFO  unreal link: ' + $uv.State + ' ' + (($uv.Lines | Select-Object -First 3) -join ' / ')) } else { [void]$r.Add('INFO  unreal link: no editor running') }
        C 'restart: running version matches disk, restart path known' ($script:RunVersion -eq (Get-LocalVersion) -and $script:SelfPath -and (Test-Path -LiteralPath $script:SelfPath))
        C 'theme: changelist tree lines follow theme (none in dark)' ($tv.ShowLines -eq (-not $script:Dark))
        C 'theme: unfocused selections drawn dark (trees, commit lists)' (($tvLocal.DrawMode -eq 'OwnerDrawText') -eq $script:Dark -and $tv.DrawMode -eq 'OwnerDrawText' -and $vSub.List.OwnerDraw -and $vHist.Files.OwnerDraw)
        C 'icons: changelist rows have the changelist icon' (@($tv.Nodes | Where-Object { $_.ImageKey -notin 'cl', 'cldef' }).Count -eq 0)
        C 'layout: path bars present' ($tabLocal.Contains($barLocal.Box) -and $tabDepot.Contains($barDepot.Box))
        C 'toolbar: Get latest + Tools + Locks' ((@($tool.Items | Where-Object { $_.Text -like 'Get latest*' -or $_.Text -in 'Tools', 'Locks' })).Count -eq 3)
        C 'state bar: label and button match the state' ((($script:Offline -and $modeLbl.Text -eq 'OFFLINE' -and [string]$modeLbl.Tag -in @('on', '')) -or (-not $script:Offline -and $modeLbl.Text -eq 'ONLINE' -and [string]$modeLbl.Tag -eq 'off')) -or $script:Mode -eq 'down') ($modeLbl.Text + ' / ' + [string]$modeLbl.Tag)
        [void]$r.Add('INFO  state bar: ' + $modeLbl.Text + ' | ' + $modeDesc.Text + ' | ' + $branchLbl.Text)
        # another dvcl (command line, another session) online right now: the workspace state is
        # changing under this check, the offline / online round trip is skipped
        $other = [bool](Read-OnlineMark)
        if ($other) { [void]$r.Add('SKIP  offline / online checks (another dvcl has sync on right now)') }
        elseif (Test-OfflineFlag) { C 'offline launch: Diversion not asked' (@($script:LastStatusArgs) -join ' ' -like '*offline*') (@($script:LastStatusArgs) -join ' ') }
        else { C 'status read without waiting for sync (--nowait)' (@($script:LastStatusArgs) -contains '--nowait') (@($script:LastStatusArgs) -join ' ') }
        C 'log panel: no dv status dump' (-not $logBox.Text.Contains('dv | In repo'))
        [void]$r.Add('INFO  workspace ' + $script:WsCommit + '   branch head ' + $script:Head + '   button: ' + $btnGet.Text)
        if ($script:Offline) { [void]$r.Add('SKIP  branch head (offline)') } else { C 'branch head read from dv show' ([bool]$script:Head) 'see RUN dv show in dvcl.log' }
        try { $lk = Get-Locks; C 'locks list readable' $true; [void]$r.Add('INFO  locks: ' + @($lk).Count) } catch { C 'locks list readable' $false $_.Exception.Message }
        # background runner (normal launches): window keeps pumping messages while dv runs
        $wasDark = $script:Dark
        Apply-Theme (-not $wasDark); $c1 = $tvLocal.BackColor; $m1 = $colKind['M']
        Apply-Theme $wasDark; $c2 = $tvLocal.BackColor
        C 'theme: toggle recolors trees and file states, then restores' ($c1 -ne $c2 -and $m1 -ne $colKind['M'] -and $btnTheme.Text -eq $(if ($wasDark) { 'Light' } else { 'Dark' })) ("" + $c1 + ' / ' + $c2)
        C 'tray: icon + Open / Exit menu ready (off in self-check)' ($notify.Icon -and $trayMenu.Items.Count -eq 3 -and -not $script:TrayOn)
        C 'window unlocked when idle' ($script:BusyDepth -eq 0 -and $tool.Enabled -and $split.Enabled -and -not $busyBar.Visible) ("depth " + $script:BusyDepth)
        $script:SyncMode = $false; $script:scAsync = $null; $ticks = 0
        $swA = [Diagnostics.Stopwatch]::StartNew()
        Start-DvAsync (Status-Args $false) 'Selfcheck-AsyncDone' $true $true 'Selfcheck: reading status...'
        C 'actions locked while loading, panels usable, progress shown' (-not $tool.Enabled -and $split.Enabled -and $busyBar.Visible -and $busyLbl.Text -like 'Selfcheck*')
        while ($null -eq $script:scAsync -and $swA.Elapsed.TotalSeconds -lt 90) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 30; $ticks++ }
        $script:SyncMode = $true
        C 'window unlocked again after loading' ($script:BusyDepth -eq 0 -and $tool.Enabled -and $split.Enabled)
        C 'background dv status (window keeps repainting meanwhile)' ($null -ne $script:scAsync -and $script:scAsync.Code -eq 0 -and $ticks -gt 2) ("ticks " + $ticks)
        [void]$r.Add('INFO  background dv status: ' + [int]$swA.Elapsed.TotalMilliseconds + 'ms, ' + $ticks + ' UI pumps meanwhile')
        [void]$r.Add('INFO  sync paused: ' + $script:Paused + '   pending: ' + $script:Pending.Count + '   changelists: ' + $script:CLs.Count + '   entries: ' + (Total-Entries))
        C 'state bar shows OFFLINE only when offline' (($modeLbl.Text -eq 'OFFLINE') -eq [bool]$script:Offline -or $script:Mode -eq 'down')
        [void]$r.Add('INFO  offline: ' + [bool]$script:Offline + '   offline flag: ' + (Test-OfflineFlag) + '   baseline fresh: ' + [bool]$script:BaselineFresh)
        $clNodes = @($tv.Nodes | Where-Object { $_.Tag.Type -eq 'cl' })
        C 'pending tree: default + changelists' ($clNodes.Count -eq (1 + $script:CLs.Count)) ([string]$clNodes.Count)
        $shNodes = 0; foreach ($cn in $tv.Nodes) { foreach ($x in $cn.Nodes) { if ($x.Tag.Type -eq 'shelf') { $shNodes++ } } }
        C 'shelves shown under their changelists' ($shNodes -eq @($script:Shelves).Count) ("" + $shNodes + ' / ' + @($script:Shelves).Count)
        $dvs = @($script:Shelves | Where-Object { -not $_.Local })
        if ($dvs.Count) {
            C 'shelves: Diversion shelves list their files (read offline, kept)' (@($dvs | Where-Object { $_.Count -lt 1 }).Count -eq 0) ((@($dvs | ForEach-Object { $_.Name + ':' + $_.Count }) -join ', '))
            $shFileNodes = 0; foreach ($cn in $tv.Nodes) { foreach ($x in $cn.Nodes) { if ($x.Tag.Type -eq 'shelf' -and -not $x.Tag.Shelf.Local) { foreach ($y in $x.Nodes) { if ($y.Tag.Type -eq 'shelfgroup') { $shFileNodes += @($y.Tag.Paths).Count } else { $shFileNodes++ } } } } }
            C 'shelves: their files are in the tree' ($shFileNodes -eq (($dvs | Measure-Object -Property Count -Sum).Sum)) ([string]$shFileNodes)
        } else { [void]$r.Add('SKIP  Diversion shelf files (no Diversion shelf)') }
        [void]$r.Add('INFO  shelves: ' + (@($script:Shelves | ForEach-Object { $(if ($_.Local) { $_.Id } else { $_.Name }) + ' -> ' + (Shelf-ClName $_) }) -join ', '))
        $files = File-Nodes
        # OFPA lines count for their files
        $nOfpa = 0; foreach ($cn in $tv.Nodes) { foreach ($x in $cn.Nodes) { if ($x.Tag.Type -eq 'ofpa') { $nOfpa += @($x.Tag.Items).Count } } }
        C 'pending tree: all pending files shown' (($files.Count + $nOfpa) -eq $script:Pending.Count) ("" + $files.Count + ' rows + ' + $nOfpa + ' in OFPA lines / ' + $script:Pending.Count)
        $staleShown = 0; foreach ($cn in $tv.Nodes) { foreach ($fn in $cn.Nodes) { if ($fn.Tag.Type -eq 'stale') { $staleShown++ } } }
        $staleReal = 0; foreach ($c in $script:CLs) { $staleReal += (Stale-Of $script:Pending $c).Count }
        C 'not-pending entries shown, not dropped' ($staleShown -eq $staleReal) ("" + $staleShown + ' / ' + $staleReal)
        foreach ($c in $script:CLs) { [void]$r.Add('INFO  changelist ' + $c.name + ': ' + (Get-CLItems $script:Pending $c.name).Count + ' pending, ' + (Stale-Of $script:Pending $c).Count + ' not pending') }
        # offline view without touching Diversion: dvcl's offline flag only, then back
        if ($other) { }
        elseif (-not $script:Offline) {
            $onl = @($script:Pending | ForEach-Object { $_.Path.ToLowerInvariant() } | Sort-Object)
            $te = Total-Entries
            Set-OfflineFlag $true
            try {
                Refresh-All
                C 'offline view: state bar OFFLINE, folder scanned' ($modeLbl.Text -eq 'OFFLINE' -and $script:Offline)
                $offl = @($script:Pending | ForEach-Object { $_.Path.ToLowerInvariant() } | Sort-Object)
                $extra = @($offl | Where-Object { $onl -notcontains $_ }); $miss = @($onl | Where-Object { $offl -notcontains $_ })
                C 'offline view: same pending files as Diversion' ($extra.Count -eq 0 -and $miss.Count -eq 0) ("extra " + $extra.Count + ", missing " + $miss.Count)
                foreach ($x in ($extra | Select-Object -First 5)) { [void]$r.Add('INFO  offline extra: ' + $x) }
                foreach ($x in ($miss | Select-Object -First 5)) { [void]$r.Add('INFO  offline missing: ' + $x) }
                C 'offline view: changelists unchanged' ((Total-Entries) -eq $te)
            } finally { Set-OfflineFlag $false }
            Refresh-All
            C 'back online: state bar ONLINE, test baseline removed' ($modeLbl.Text -eq 'ONLINE' -and -not (Test-Path -LiteralPath (Dvcl-File 'baseline.tsv')))
        } else { [void]$r.Add('SKIP  offline view test (already offline)') }
        $before = Total-Entries
        Refresh-All
        C 'refresh drops no changelist entry' ((Total-Entries) -eq $before) ("" + $before + ' -> ' + (Total-Entries))
        $files = File-Nodes
        if ($files.Count -ge 3) {
            Check-AllFiles $false
            C 'no tick boxes: Explorer-style selection' (-not $tv.CheckBoxes)
            Select-Click $files[0] ([System.Windows.Forms.Keys]::None)
            Select-Click $files[2] ([System.Windows.Forms.Keys]::Shift)
            C 'shift-click selects a range of 3 files' ((@($files | Where-Object { Is-Sel $_ })).Count -eq 3)
            Select-Click $files[1] ([System.Windows.Forms.Keys]::Control)
            C 'ctrl-click removes one' ((@($files | Where-Object { Is-Sel $_ })).Count -eq 2)
            C 'targets = selected files' ((Target-Items).Count -eq 2)
            Select-Click $files[1] ([System.Windows.Forms.Keys]::None)
            C 'plain click = that file alone' ((@($files | Where-Object { Is-Sel $_ })).Count -eq 1 -and (Is-Sel $files[1]))
            Build-Tree; $fl = File-Nodes; C 'selection kept across a rebuild' ((@($fl | Where-Object { Is-Sel $_ })).Count -eq 1)
            $tv.Focus(); $pt = New-Object System.Drawing.Point(5, ($tv.ClientSize.Height - 3))
            if (-not $tv.GetNodeAt($pt)) { Tree-EmptyClick $pt; C 'click on empty space clears the selection' ($script:Sel.Count -eq 0 -and -not $tv.SelectedNode) } else { [void]$r.Add('SKIP  empty-space test (tree full)') }
            Select-Click $tv.Nodes[0] ([System.Windows.Forms.Keys]::None); C 'clicking a changelist clears file selection' ($script:Sel.Count -eq 0)
            $shn = @($tv.Nodes | ForEach-Object { $_.Nodes } | Where-Object { $_.Tag.Type -eq 'shelf' -and $_.Nodes.Count -ge 2 } | Select-Object -First 1)
            if ($shn.Count) {
                $shn[0].Expand(); Select-Click $shn[0].Nodes[0] ([System.Windows.Forms.Keys]::None); Select-Click $shn[0].Nodes[1] ([System.Windows.Forms.Keys]::Control)
                C 'shelved files: multi-select (ctrl-click 2)' ((Is-Sel $shn[0].Nodes[0]) -and (Is-Sel $shn[0].Nodes[1]) -and @(Sel-ShelfPaths ([string]$shn[0].Tag.Shelf.Id)).Count -eq 2)
            } else { [void]$r.Add('SKIP  shelved-file test (no shelf with 2+ files)') }
            Check-AllFiles $true; C 'select all' ((@($files | Where-Object { Is-Sel $_ })).Count -eq $files.Count)
            Check-AllFiles $false; C 'clear' ($script:Sel.Count -eq 0)
        } else { [void]$r.Add('SKIP  multi-select (needs 3+ pending files)') }

        C 'local tree filled' ($tvLocal.Nodes.Count -gt 0) ([string]$tvLocal.Nodes.Count)
        C 'local: .diversion hidden' (-not (@($tvLocal.Nodes | Where-Object { $_.Text -eq '.diversion' })).Count)
        $ld = @($tvLocal.Nodes | Where-Object { $_.Tag.Type -eq 'dir' }) | Select-Object -First 1
        if ($ld) {
            $ld.Expand(); C 'local: folder expands' (-not (Is-Unloaded $ld))
            $tvLocal.SelectedNode = $ld; [System.Windows.Forms.Application]::DoEvents()
            C 'local path bar follows selection' ($barLocal.Box.Text -eq $ld.Tag.Path) $barLocal.Box.Text
            $top = Node-Rel $ld
            $under = (Pending-Under $top).Count
            $expect = (@($script:Pending | Where-Object { $_.Path.StartsWith($top + '/', [StringComparison]::OrdinalIgnoreCase) -or $_.Path -ieq $top })).Count
            C 'drag source: folder gives its pending files' ($under -eq $expect) ("" + $under + ' / ' + $expect)
        }
        $pf = @($script:Pending | Where-Object { (Kind-Letter $_.Kind) -eq 'M' }) | Select-Object -First 1
        if (-not $pf) { $pf = @($script:Pending | Where-Object { $_.Path -match '\.[A-Za-z0-9]+$' }) | Select-Object -First 1 }
        if ($pf) {
            $full = Join-Path $script:Root ($pf.Path -replace '/', '\')
            $barLocal.Box.Text = ''
            Navigate-Tree 'local' $full $true
            C 'path bar: go to a pending file (local)' ($tvLocal.SelectedNode -and $tvLocal.SelectedNode.Tag.Path -ieq $full) ([string]$barLocal.Box.Text)
            C 'local tree: pending file has its state icon' ($tvLocal.SelectedNode -and $tvLocal.SelectedNode.ImageKey -like 'file-*') ([string]$tvLocal.SelectedNode.ImageKey)
            $script:LocalBuilt = $false; Show-Tab
            C 'local tree keeps its path after rebuild' ($tvLocal.SelectedNode -and $tvLocal.SelectedNode.Tag.Path -ieq $full)
        } else { [void]$r.Add('SKIP  path bar navigation (no pending file)') }

        C 'depot: dv ls parsed' ($script:DepotPaths.Length -gt 0) ([string]$script:DepotPaths.Length)
        C 'depot tree filled' ($tvDepot.Nodes.Count -gt 0)
        C 'depot: no raw dv lines' (-not (@($tvDepot.Nodes | Where-Object { $_.Text -match '^\((F|D)\)' })).Count)
        [void]$r.Add('INFO  depot top folders not on this PC: ' + (@($tvDepot.Nodes | Where-Object { $_.ImageKey -eq 'folderoff' })).Count)
        $dd = @($tvDepot.Nodes | Where-Object { $_.Tag.Type -eq 'ddir' }) | Select-Object -First 1
        if ($dd) { $dd.Expand(); C 'depot: folder expands' (-not (Is-Unloaded $dd) -and $dd.Nodes.Count -gt 0) }
        if ($pf -and (Kind-Letter $pf.Kind) -eq 'M') {
            Navigate-Tree 'depot' $pf.Path $true
            C 'path bar: go to a pending file (depot)' ($tvDepot.SelectedNode -and $tvDepot.SelectedNode.Tag.Path -ieq $pf.Path) ([string]$barDepot.Box.Text)
            C 'depot path bar shows the repo path' ($barDepot.Box.Text -ieq $pf.Path) $barDepot.Box.Text
        }
        C 'depot list kept for the same commit (no reload on refresh)' ($script:DepotCommit -eq $script:WsCommit)
        C 'Ctrl+Shift+S target follows the last tree used' ($null -ne $script:LastTree)

        # action: state bar shows it, other actions refused, panels usable, tree drawn once at the end
        $bt0 = $script:BuildCount
        Begin-Op 'Test action'
        Begin-Busy 'Step one'; $lbl1 = $busyLbl.Text; End-Busy
        Build-Tree; Build-Tree
        $blocked = Op-Busy
        $cov = $busyBar.Visible -and -not $tool.Enabled -and $split.Enabled -and $form.Enabled -and $blocked -and $script:BuildCount -eq $bt0
        Begin-Op 'nested'; End-Op; $still = $busyBar.Visible -and $script:OpDepth -eq 1
        End-Op
        C 'action: shown in the state bar with its step, other actions refused, panels usable, nothing redrawn' ($cov -and $still -and $lbl1 -like 'Test action:*Step one*') ($lbl1)
        C 'action: done, actions back, tree drawn once' (-not $busyBar.Visible -and $tool.Enabled -and $script:OpDepth -eq 0 -and $script:BuildCount -eq ($bt0 + 1) -and -not (Op-Busy)) ([string]($script:BuildCount - $bt0))
        # dv run while the window keeps working: same answer as the normal call
        $sv = $script:PumpUi; $script:PumpUi = { [System.Windows.Forms.Application]::DoEvents() }
        try { $pa = Invoke-Dv (Status-Args $false) $true } finally { $script:PumpUi = $sv }
        $pb = Invoke-Dv (Status-Args $false) $true
        C 'dv run with the window working: same answer as the normal call' ([bool](Dv-Exe) -and $pa.Code -eq $pb.Code -and (($pa.Lines -join "`n") -ceq ($pb.Lines -join "`n"))) ('' + $pa.Code + '/' + $pb.Code + ' ' + @($pa.Lines).Count + '/' + @($pb.Lines).Count + ' ' + (Dv-Exe))
        $sj = (Settings-Json 'x' $null) | ConvertFrom-Json
        C 'settings: place, maximized, open shelves and closed changelists kept' ($null -ne $sj.x -and $null -ne $sj.y -and $null -ne $sj.max -and $null -ne $sj.PSObject.Properties['openShelves'] -and $null -ne $sj.PSObject.Properties['closedCls'])
        # OFPA: a level's actor files as one line; selecting it = all its files
        $svP = $script:Pending; $svG = $script:GroupOfpa; $script:GroupOfpa = $true
        $tp = 'dvcl-selfcheck/Content/__ExternalActors__/Maps/T'
        $script:Pending = @(@($svP) + @([pscustomobject]@{ Index = 0; Kind = 'Modified'; Path = ($tp + '/0/AB/a1.uasset'); Old = $null }, [pscustomobject]@{ Index = 0; Kind = 'Modified'; Path = ($tp + '/1/CD/a2.uasset'); Old = $null }, [pscustomobject]@{ Index = 0; Kind = 'New'; Path = ($tp + '/2/EF/a3.uasset'); Old = $null }))
        try {
            Build-Tree
            $on = $null; foreach ($cn in $tv.Nodes) { foreach ($x in $cn.Nodes) { if ($x.Tag.Type -eq 'ofpa' -and $x.Tag.Folder -eq $tp) { $on = $x } } }
            $fnl = File-Nodes; $ofx = @($fnl | Where-Object { $_.Tag.Item.Path -like ($tp + '/*') }).Count
            if ($on) { Select-Click $on ([System.Windows.Forms.Keys]::None) }
            $ti = Target-Items
            C 'OFPA: a level''s actor files on one line, selecting it selects them all' ($on -and $ofx -eq 0 -and @($on.Tag.Items).Count -eq 3 -and $ti.Count -eq 3 -and (Is-Sel $on) -and $on.Text -like 'T   OFPA actors*3 files*') ($(if ($on) { $on.Text + ' | rows ' + $ofx + ', items ' + @($on.Tag.Items).Count + ', selected ' + @($ti).Count + ', line selected ' + (Is-Sel $on) } else { 'no line' }))
            $script:GroupOfpa = $false; Build-Tree
            $fnl = File-Nodes
            C 'OFPA: off = one row per file' (@($fnl | Where-Object { $_.Tag.Item.Path -like ($tp + '/*') }).Count -eq 3) ([string]@($fnl | Where-Object { $_.Tag.Item.Path -like ($tp + '/*') }).Count)
        } finally { $script:Pending = $svP; $script:GroupOfpa = $svG; $script:Sel.Clear(); Build-Tree }
        $fr = $null; foreach ($cn in $tv.Nodes) { foreach ($x in $cn.Nodes) { if (-not $fr -and $x.Tag.Type -eq 'file') { $fr = $x } } }
        if ($fr) { C 'rows: file name first, folder after (muted), full path in the tooltip' ($fr.Tag.Main -eq (Path-Leaf $fr.Tag.Item.Path) -and $fr.Tag.Sub -eq (Path-Dir $fr.Tag.Item.Path) -and $fr.ToolTipText -eq $fr.Tag.Item.Path) $fr.Text }
        C 'rows: one text grey for files in both themes' ($script:PalDark.Row -and $script:PalLight.Row)
        C 'up to date by itself: Unreal busy folders and dvcl data ignored, assets watched' ((Fs-Noise 'mapping-x/Saved/Logs/a.log') -and (Fs-Noise '\.dvcl\dvcl.log') -and (Fs-Noise 'g/Intermediate/x') -and -not (Fs-Noise 'g/Content/Maps/A.umap') -and -not (Fs-Noise 'g/Content/__ExternalActors__/M/0/AB/x.uasset'))
        $fw = Ensure-Native 'DvclNative.FolderWatch' 'dvclwatch' $script:FsSource
        C 'up to date by itself: folder watcher compiled, filters off the window thread' ($fw -and [DvclNative.FolderWatch]::IsNoise('g\Saved\Logs\a.log', [string[]]$script:FsNoise) -and -not [DvclNative.FolderWatch]::IsNoise('g\Content\A.uasset', [string[]]$script:FsNoise))
        C 'legend: on the Changelists tab, not above the list' ($script:LegendTip -and $script:LegendTip.OwnerDraw -and $padPending.Controls.Count -eq 1)
        C 'stay offline: on by default, in Tools, Go online hidden while offline' ((Safety-On) -and @($ddTools.DropDownItems | Where-Object { $_.Text -eq 'Stay offline (safety)' }).Count -eq 1 -and (-not $script:Offline -or -not [string]$modeLbl.Tag))
        $fws = @(Find-Workspaces)
        C 'setup: workspaces found on this PC include this one, not the user folder' (@($fws | Where-Object { $_ -ieq $script:Root }).Count -eq 1 -and @($fws | Where-Object { $_ -ieq $env:USERPROFILE }).Count -eq 0) ([string]$fws.Count)
        C 'setup: Diversion confirms this workspace' ((Test-DvWorkspace $script:Root) -eq 'ok')
        $pf = Dvcl-File 'pending.tsv'
        C 'Unreal revision control: pending list written for it (one line per pending file)' ((Test-Path -LiteralPath $pf) -and (@(Get-Content -LiteralPath $pf | Where-Object { $_ -and -not $_.StartsWith('#') }).Count -eq @($script:Pending).Count)) ([string]@($script:Pending).Count)
        $us = Ue-LinkStatus
        C 'unreal link: status read (engine / installed / up to date / editor)' ($null -ne $us -and $null -ne $us.PSObject.Properties['UpToDate'] -and $null -ne $us.PSObject.Properties['Editor'])
        [void]$r.Add('INFO  unreal link status: engine found ' + [bool]$us.Engine + ', installed ' + $us.Installed + ', up to date ' + $us.UpToDate + ', editor open ' + $us.Editor)
        C 'title says experimental' ($form.Text -like '*(experimental)*') $form.Text
        C 'unreal link: in the Tools menu' (@($ddTools.DropDownItems | Where-Object { $_.Text -eq 'Unreal link...' }).Count -eq 1)
        $pl = @(Pending-FromLast @([pscustomobject]@{ Kind = 'A'; Path = 'dvcl-no-such/x.uasset' }, [pscustomobject]@{ Kind = 'D'; Path = 'dvcl-no-such/y.uasset' }))
        C 'after pause: pending taken from Diversion list (new gone = dropped, deleted kept)' ($pl.Count -eq 1 -and $pl[0].Kind -eq 'Deleted' -and $pl[0].Path -eq 'dvcl-no-such/y.uasset') ([string]$pl.Count)
        C 'unreal: file stamp of a missing file' ((File-Stamp 'dvcl-no-such/z.uasset') -eq 'none')

        $u = Get-BugUrl
        C 'bug report: GitHub issue URL' ($u.StartsWith('https://github.com/' + $script:GhRepo + '/issues/new'))
        C 'bug report: no local path in it' (-not ([Uri]::UnescapeDataString($u)).ToLower().Contains(([string]$script:Root).ToLower()))
        $san = Sanitize-Text ($script:Root + '\a.uasset ' + $env:USERPROFILE + '\x mail me@test.org dv.ws.d447b521-dbf2-40a6 ' + $env:COMPUTERNAME)
        C 'bug report: report cleaned (workspace, home, e-mail, ids, PC)' (-not $san.ToLower().Contains(([string]$script:Root).ToLower()) -and $san -like '*<workspace>*' -and $san -like '*<email>*' -and $san -like '*dv.ws.<id>*' -and $san -notlike ('*' + $env:USERPROFILE + '*')) $san
        C 'taskbar: dvcl app id (own icon, not PowerShell)' ([bool]('DvclNative.AppId' -as [type]))
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $wc = New-Object System.Net.WebClient; $wc.Headers['User-Agent'] = 'dvcl'
            $remote = $wc.DownloadString('https://raw.githubusercontent.com/' + $script:GhRepo + '/main/VERSION').Trim()
            [void]$r.Add('INFO  update: GitHub has ' + $remote + ', local ' + (Get-LocalVersion))
        } catch { [void]$r.Add('INFO  update: GitHub VERSION not reachable (' + $_.Exception.Message + ')') }
    } catch { $script:scKo++; [void]$r.Add('FAIL  exception: ' + $_.Exception.Message + ' @ line ' + $_.InvocationInfo.ScriptLineNumber) }
    [void]$r.Insert(0, ('GUI SELFCHECK ' + (Get-Date -Format s) + ': ' + $script:scOk + ' passed, ' + $script:scKo + ' failed'))
    $out = Join-Path $script:ToolDir 'tests\gui-selfcheck.txt'
    Set-Content -LiteralPath $out -Value $r -Encoding UTF8
}
# ---------------------------------------------------------------- tray + single window
# Closing the window (X) hides it to the notification area; tray icon: click = open, right-click > Exit.
# One window per workspace: launching dvcl again brings the running one back.
$script:TrayOn = $false; $script:ReallyExit = $false; $script:TrayTipShown = $false
$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Icon = $(if ($form.Icon) { $form.Icon } else { [System.Drawing.SystemIcons]::Application })
$notify.Text = 'dvcl (experimental)'
$notify.ContextMenuStrip = $trayMenu
function Show-FromTray {
    # dvcl was updated while this window was running: restart on the new version
    if ($script:TrayOn -and (Get-LocalVersion) -ne $script:RunVersion) { Restart-Dvcl; return }
    $form.Show(); Show-Floats
    if ($form.WindowState -eq 'Minimized') { $form.WindowState = 'Normal' }
    $form.Activate(); $form.BringToFront()
}
function Exit-Dvcl {
    # quitting in the middle of an action (submit, switch...) can leave sync online: ask first
    if (($script:OpDepth -gt 0 -or $script:Busy) -and -not (Ask-YesNo "An action is still running. Quit anyway?`r`nSync may stay online until dvcl runs again." 'Exit dvcl')) { return }
    $script:ReallyExit = $true; $form.Close()
}
$script:SelfPath = $PSCommandPath
function Restart-Dvcl { Say ('dvcl ' + (Get-LocalVersion) + ' on disk: restarting') 'Gray'; $script:Restart = $true; Exit-Dvcl }
[void](Add-MenuItem $trayMenu 'Open dvcl' { Show-FromTray })
[void]$trayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void](Add-MenuItem $trayMenu 'Exit' { Exit-Dvcl })
$trayMenu.Add_Opening({ Theme-Strip $trayMenu })
$notify.Add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Show-FromTray } })

function Claim-Instance([string]$root) {
    $sha = [System.Security.Cryptography.SHA1]::Create()
    $key = 'dvcl-' + (-join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($root.ToLowerInvariant().TrimEnd('\'))) | Select-Object -First 8 | ForEach-Object { $_.ToString('x2') }))
    $created = $false
    $script:InstMutex = [System.Threading.Mutex]::new($true, ('Local\' + $key + '-m'), [ref]$created)
    if (-not $created) {
        try { $ev = [System.Threading.EventWaitHandle]::OpenExisting('Local\' + $key + '-e'); [void]$ev.Set() } catch {}
        return $false
    }
    $script:ShowEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, ('Local\' + $key + '-e'))
    return $true
}
$instTimer = New-Object System.Windows.Forms.Timer
$instTimer.Interval = 300
$instTimer.Add_Tick({ if ($script:ShowEvent -and $script:ShowEvent.WaitOne(0)) { Show-FromTray } })

$form.Add_FormClosing({
    param($s, $e)
    if ($script:TrayOn -and -not $script:ReallyExit -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) {
        $e.Cancel = $true
        Save-Layout; Hide-Floats
        $form.Hide()
        if (-not $script:TrayTipShown) { $script:TrayTipShown = $true; $notify.ShowBalloonTip(2500, 'dvcl', 'Still running here. Right-click > Exit to quit.', [System.Windows.Forms.ToolTipIcon]::Info) }
        return
    }
    Save-Settings
    $jobTimer.Stop(); $pollTimer.Stop(); $watchTimer.Stop(); $instTimer.Stop(); $saveTimer.Stop(); $fsTimer.Stop(); $safeTimer.Stop(); Stop-FsWatch
    foreach ($j in @($script:Jobs)) { try { $j.PS.Stop(); $j.PS.Dispose() } catch {} }
    $notify.Visible = $false; $notify.Dispose()
    if ($script:InstMutex) { try { $script:InstMutex.ReleaseMutex() } catch {}; $script:InstMutex.Dispose(); $script:InstMutex = $null }
    if ($script:Restart) {
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"' + $script:SelfPath + '"'))
        if ($script:Root) { $a += ('"' + $script:Root.TrimEnd('\') + '"') }
        Start-Process powershell -ArgumentList $a -WindowStyle Hidden
    }
})

# Normal launch: one window per workspace, tray icon on
if (-not $SelfCheck -and -not $Shot) {
    $r0 = $null
    if ($StartDir) { $r0 = Find-DvRoot $StartDir }
    if (-not $r0 -and $settings.lastRepo) { $r0 = Find-DvRoot $settings.lastRepo }
    if ($r0 -and -not (Claim-Instance $r0)) { exit }
    $nt = 'dvcl - ' + $(if ($r0) { Split-Path -Leaf $r0 } else { 'no repo' }); if ($nt.Length -gt 48) { $nt = $nt.Substring(0, 48) }
    $notify.Text = $nt + ' (experimental)'   # tray tooltip: 63 characters at most
    if ($notify.Text.Length -gt 63) { $notify.Text = $notify.Text.Substring(0, 63) }
    $notify.Visible = $true; $script:TrayOn = $true
    $instTimer.Start()
}
[System.Windows.Forms.Application]::Run($form)
