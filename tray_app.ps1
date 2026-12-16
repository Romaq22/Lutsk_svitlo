Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ProjectDir = "C:\Users\roma2\.gemini\antigravity\scratch\lutsk-svitlo"
$Port = 8787
$Url = "http://127.0.0.1:$Port/volynoblenergo_winui_tray.html"
$PythonPath = "C:\Python315\python.exe"
$ChromePath = "C:\Program Files\Google\Chrome\Application\chrome.exe"
$StartupShortcut = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup\LutskSvitlo.lnk"

$script:HttpProc = $null

function Ensure-HttpServer {
    $inUse = $false
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $tcp.Connect("127.0.0.1", $Port)
        $tcp.Close()
        $inUse = $true
    } catch {
        $inUse = $false
    }

    if (-not $inUse) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $PythonPath
        $psi.Arguments = "-m http.server $Port --bind 127.0.0.1"
        $psi.WorkingDirectory = $ProjectDir
        $psi.CreateNoWindow = $true
        $psi.UseShellExecute = $false
        $script:HttpProc = [System.Diagnostics.Process]::Start($psi)
    }
}

function Run-Scraper {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $PythonPath
        $psi.Arguments = "scraper.py"
        $psi.WorkingDirectory = $ProjectDir
        $psi.CreateNoWindow = $true
        $psi.UseShellExecute = $false
        [System.Diagnostics.Process]::Start($psi) | Out-Null
    } catch {}
}

function Open-WidgetWindow {
    Ensure-HttpServer
    if (Test-Path $ChromePath) {
        Start-Process -FilePath $ChromePath -ArgumentList "--app=$Url", "--window-size=420,660"
    } else {
        Start-Process $Url
    }
}

function New-BoltIcon {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 32, 32, 32))
    $g.FillEllipse($bgBrush, 1, 1, 30, 30)

    $borderPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 96, 205, 255)), 1.5
    $g.DrawEllipse($borderPen, 1.5, 1.5, 29, 29)

    $boltPoints = [System.Drawing.Point[]]@(
        (New-Object System.Drawing.Point 18, 5),
        (New-Object System.Drawing.Point 9, 17),
        (New-Object System.Drawing.Point 15, 17),
        (New-Object System.Drawing.Point 13, 27),
        (New-Object System.Drawing.Point 23, 14),
        (New-Object System.Drawing.Point 17, 14)
    )
    $boltBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 108, 203, 95))
    $g.FillPolygon($boltBrush, $boltPoints)

    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

Ensure-HttpServer
Run-Scraper

$notifyIcon = New-Object System.Windows.Forms.NotifyIcon
$notifyIcon.Icon = New-BoltIcon
$notifyIcon.Text = "Волиньобленерго (Луцьк) • 3.1 / 3.2 / 6.1"
$notifyIcon.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip

$itemOpen = $menu.Items.Add("Відкрити віджет (WinUI 3)")
$itemOpen.Font = New-Object System.Drawing.Font($itemOpen.Font, [System.Drawing.FontStyle]::Bold)
$itemOpen.Add_Click({ Open-WidgetWindow })

$itemRefresh = $menu.Items.Add("Оновити графік зараз")
$itemRefresh.Add_Click({ Run-Scraper })

$itemAutostart = New-Object System.Windows.Forms.ToolStripMenuItem "Автозапуск з Windows"
$itemAutostart.Checked = Test-Path $StartupShortcut
$itemAutostart.Add_Click({
    if (Test-Path $StartupShortcut) {
        Remove-Item $StartupShortcut -Force
        $itemAutostart.Checked = $false
    } else {
        $shell = New-Object -ComObject WScript.Shell
        $sc = $shell.CreateShortcut($StartupShortcut)
        $sc.TargetPath = "wscript.exe"
        $sc.Arguments = "`"$ProjectDir\Start-LutskSvitlo.vbs`""
        $sc.WorkingDirectory = $ProjectDir
        $sc.Description = "Волиньобленерго (Луцьк)"
        $sc.Save()
        $itemAutostart.Checked = $true
    }
})
$menu.Items.Add($itemAutostart) | Out-Null

$menu.Items.Add("-") | Out-Null

$itemExit = $menu.Items.Add("Вихід")
$itemExit.Add_Click({
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
    if ($script:HttpProc -and -not $script:HttpProc.HasExited) {
        try { $script:HttpProc.Kill() } catch {}
    }
    [System.Windows.Forms.Application]::Exit()
})

$notifyIcon.ContextMenuStrip = $menu
$notifyIcon.Add_MouseClick({
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        Open-WidgetWindow
    }
})

# Auto-refresh scraper every 20 minutes
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 20 * 60 * 1000
$timer.Add_Tick({ Run-Scraper })
$timer.Start()

[System.Windows.Forms.Application]::Run()
