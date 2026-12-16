Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ProjectDir = "C:\Users\roma2\.gemini\antigravity\scratch\lutsk-svitlo"
$SchedulePath = Join-Path $ProjectDir "schedule.json"
$StatePath = Join-Path $ProjectDir "tray_state.json"
$PythonPath = "C:\Python315\python.exe"
$GithubRawUrl = "https://raw.githubusercontent.com/Romaq22/Lutsk_svitlo/main/schedule.json"
$StartupShortcut = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup\LutskSvitlo.lnk"

$script:AllowedQueues = @("3.2", "6.1")
$script:ActiveQueue = "3.2"
$script:ScheduleData = @{
    "3.2" = @()
    "6.1" = @()
    "updated_at" = "завантаження..."
}
$script:LastCloseTime = [DateTime]::MinValue

if (Test-Path $StatePath) {
    try {
        $st = Get-Content $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($script:AllowedQueues -contains $st.queue) {
            $script:ActiveQueue = $st.queue
        }
    } catch {}
}

function Save-State {
    try {
        @{ queue = $script:ActiveQueue } | ConvertTo-Json | Set-Content $StatePath -Encoding UTF8
    } catch {}
}

function TimeStr-ToMins([string]$s) {
    $parts = $s.Trim().Split(":")
    if ($parts.Length -ne 2) { return 0 }
    return ([int]$parts[0]) * 60 + ([int]$parts[1])
}

function Format-HHMM([int]$mins) {
    if ($mins -ge 1440) { return "24:00" }
    $h = [Math]::Floor($mins / 60)
    $m = $mins % 60
    return "{0:D2}:{1:D2}" -f [int]$h, [int]$m
}

function Format-Duration([int]$mins) {
    $h = [Math]::Floor($mins / 60)
    $m = $mins % 60
    if ($h -gt 0 -and $m -gt 0) { return "$h год $m хв" }
    if ($h -gt 0) { return "$h год" }
    return "$m хв"
}

function Load-ScheduleData {
    $loaded = $false
    if (Test-Path $SchedulePath) {
        try {
            $raw = Get-Content $SchedulePath -Raw -Encoding UTF8 | ConvertFrom-Json
            $script:ScheduleData["3.2"] = @($raw."3.2")
            $script:ScheduleData["6.1"] = @($raw."6.1")
            $script:ScheduleData["updated_at"] = if ($raw.updated_at) { [string]$raw.updated_at } else { "щойно" }
            $loaded = $true
        } catch {}
    }

    if (-not $loaded -or (($script:ScheduleData["3.2"].Count + $script:ScheduleData["6.1"].Count) -eq 0)) {
        try {
            $resp = Invoke-RestMethod -Uri "$GithubRawUrl?t=$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())" -TimeoutSec 8
            $script:ScheduleData["3.2"] = @($resp."3.2")
            $script:ScheduleData["6.1"] = @($resp."6.1")
            $script:ScheduleData["updated_at"] = if ($resp.updated_at) { [string]$resp.updated_at } else { "GitHub" }
        } catch {}
    }
}

function Run-ScraperAsync([scriptblock]$onDone) {
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $PythonPath
        $psi.Arguments = "scraper.py"
        $psi.WorkingDirectory = $ProjectDir
        $psi.CreateNoWindow = $true
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        if ($onDone -and $proc) {
            $pollTimer = New-Object System.Windows.Threading.DispatcherTimer
            $pollTimer.Interval = [TimeSpan]::FromMilliseconds(400)
            $pollTimer.Tag = @{ proc = $proc; cb = $onDone }
            $pollTimer.Add_Tick({
                param($sender, $e)
                $state = $sender.Tag
                if ($state.proc.HasExited) {
                    $sender.Stop()
                    Load-ScheduleData
                    & $state.cb
                }
            })
            $pollTimer.Start()
        }
    } catch {}
}

function New-BoltIcon([bool]$isOff) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 28, 28, 30))
    $g.FillEllipse($bgBrush, 1, 1, 30, 30)

    $ringColor = if ($isOff) { [System.Drawing.Color]::FromArgb(255, 255, 69, 58) } else { [System.Drawing.Color]::FromArgb(255, 50, 215, 75) }
    $borderPen = New-Object System.Drawing.Pen $ringColor, 2.2
    $g.DrawEllipse($borderPen, 2, 2, 28, 28)

    $boltPoints = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF 18.5, 5.0),
        (New-Object System.Drawing.PointF 9.0, 17.5),
        (New-Object System.Drawing.PointF 15.5, 17.5),
        (New-Object System.Drawing.PointF 13.5, 27.0),
        (New-Object System.Drawing.PointF 23.0, 14.5),
        (New-Object System.Drawing.PointF 16.5, 14.5)
    )
    $boltColor = if ($isOff) { [System.Drawing.Color]::FromArgb(255, 255, 90, 82) } else { [System.Drawing.Color]::FromArgb(255, 255, 214, 10) }
    $boltBrush = New-Object System.Drawing.SolidBrush $boltColor
    $g.FillPolygon($boltBrush, $boltPoints)
    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None"
        AllowsTransparency="True"
        Background="Transparent"
        Topmost="True"
        ShowInTaskbar="False"
        ResizeMode="NoResize"
        SizeToContent="Height"
        Width="378">
    <Border Margin="8" CornerRadius="8" Background="#F2202020" BorderBrush="#24FFFFFF" BorderThickness="1">
        <Border.Effect>
            <DropShadowEffect BlurRadius="18" ShadowDepth="4" Direction="270" Color="#000000" Opacity="0.55"/>
        </Border.Effect>
        <StackPanel>
            <!-- Header -->
            <Border Padding="14,12,14,10" BorderBrush="#14FFFFFF" BorderThickness="0,0,0,1">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0" VerticalAlignment="Center">
                        <TextBlock Text="Волиньобленерго" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                        <TextBlock x:Name="SubtitleText" Text="Луцьк • очікування" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="11" Foreground="#B3B3B3" Margin="0,2,0,0"/>
                    </StackPanel>

                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                        <Border Background="#14FFFFFF" CornerRadius="5" Padding="2" BorderBrush="#12FFFFFF" BorderThickness="1" Margin="0,0,6,0">
                            <StackPanel Orientation="Horizontal">
                                <Button x:Name="BtnQ32" Content="3.2" Width="36" Height="24" FontSize="12" FontWeight="SemiBold" Foreground="#FFFFFF" Background="#383838" BorderThickness="0" Cursor="Hand"/>
                                <Button x:Name="BtnQ61" Content="6.1" Width="36" Height="24" FontSize="12" FontWeight="SemiBold" Foreground="#B3B3B3" Background="Transparent" BorderThickness="0" Cursor="Hand"/>
                            </StackPanel>
                        </Border>
                        <Button x:Name="BtnRefresh" Content="↻" Width="28" Height="28" FontSize="14" Foreground="#E0E0E0" Background="#10FFFFFF" BorderThickness="0" Cursor="Hand" ToolTip="Оновити графік"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Body -->
            <StackPanel Margin="14,12,14,14">
                <!-- Status Card -->
                <Border Background="#2B2B2B" BorderBrush="#16FFFFFF" BorderThickness="1" CornerRadius="5" Padding="12,10" Margin="0,0,0,10">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" VerticalAlignment="Center">
                            <StackPanel Orientation="Horizontal">
                                <Ellipse x:Name="StatusDot" Width="8" Height="8" Fill="#6CCB5F" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                <TextBlock x:Name="StatusTitle" Text="Світло є" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                            </StackPanel>
                            <TextBlock x:Name="StatusSubtext" Text="Завантаження..." FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="11" Foreground="#B3B3B3" Margin="0,4,0,0"/>
                        </StackPanel>
                        <StackPanel Grid.Column="1" VerticalAlignment="Center" HorizontalAlignment="Right">
                            <TextBlock x:Name="CountdownClock" Text="--:--:--" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="20" FontWeight="SemiBold" Foreground="#FFFFFF" HorizontalAlignment="Right"/>
                            <TextBlock Text="залишилось" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="10" Foreground="#9E9E9E" HorizontalAlignment="Right" Margin="0,1,0,0"/>
                        </StackPanel>
                    </Grid>
                </Border>

                <!-- 24h Timeline -->
                <Border Background="#2B2B2B" BorderBrush="#16FFFFFF" BorderThickness="1" CornerRadius="5" Padding="12,10" Margin="0,0,0,10">
                    <StackPanel>
                        <Grid Margin="0,0,0,7">
                            <TextBlock Text="Погодинна шкала (24 год)" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="11" Foreground="#B3B3B3" HorizontalAlignment="Left"/>
                            <TextBlock x:Name="HoverReadout" Text="Наведіть для перегляду" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="11" Foreground="#EAEAEA" HorizontalAlignment="Right"/>
                        </Grid>
                        <Grid Height="16" Margin="0,0,0,5">
                            <UniformGrid x:Name="TimelineGrid" Columns="48" Rows="1" Background="#14000000"/>
                            <Canvas x:Name="NowCanvas" IsHitTestVisible="False">
                                <Rectangle x:Name="NowMarker" Width="2" Height="20" Fill="#FFFFFF" Canvas.Top="-2" Canvas.Left="0"/>
                            </Canvas>
                        </Grid>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="0" Text="00" FontSize="10" Foreground="#9E9E9E"/>
                            <TextBlock Grid.Column="1" Text="06" FontSize="10" Foreground="#9E9E9E"/>
                            <TextBlock Grid.Column="2" Text="12" FontSize="10" Foreground="#9E9E9E"/>
                            <TextBlock Grid.Column="3" Text="18" FontSize="10" Foreground="#9E9E9E"/>
                            <TextBlock Grid.Column="4" Text="24" FontSize="10" Foreground="#9E9E9E"/>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- Intervals List -->
                <Grid Margin="2,0,2,5">
                    <TextBlock Text="Інтервали відключень" FontSize="11" Foreground="#B3B3B3" HorizontalAlignment="Left"/>
                    <TextBlock x:Name="TotalOffText" Text="Разом: 0 хв" FontSize="11" Foreground="#B3B3B3" HorizontalAlignment="Right"/>
                </Grid>
                <Border Background="#2B2B2B" BorderBrush="#16FFFFFF" BorderThickness="1" CornerRadius="5">
                    <StackPanel x:Name="IntervalsPanel"/>
                </Border>
            </StackPanel>
        </StackPanel>
    </Border>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$SubtitleText   = $window.FindName("SubtitleText")
$BtnQ32         = $window.FindName("BtnQ32")
$BtnQ61         = $window.FindName("BtnQ61")
$BtnRefresh     = $window.FindName("BtnRefresh")
$StatusDot      = $window.FindName("StatusDot")
$StatusTitle    = $window.FindName("StatusTitle")
$StatusSubtext  = $window.FindName("StatusSubtext")
$CountdownClock = $window.FindName("CountdownClock")
$HoverReadout   = $window.FindName("HoverReadout")
$TimelineGrid   = $window.FindName("TimelineGrid")
$NowMarker      = $window.FindName("NowMarker")
$TotalOffText   = $window.FindName("TotalOffText")
$IntervalsPanel = $window.FindName("IntervalsPanel")

$brushConverter = New-Object System.Windows.Media.BrushConverter
$BrushWhite = $brushConverter.ConvertFromString("#FFFFFF")
$BrushMuted = $brushConverter.ConvertFromString("#B3B3B3")
$BrushDim   = $brushConverter.ConvertFromString("#8E8E8E")
$BrushPill  = $brushConverter.ConvertFromString("#383838")
$BrushTrans = [System.Windows.Media.Brushes]::Transparent
$BrushGreen = $brushConverter.ConvertFromString("#6CCB5F")
$BrushRed   = $brushConverter.ConvertFromString("#FF99A4")
$BrushSlotOn  = $brushConverter.ConvertFromString("#2E7D32")
$BrushSlotOff = $brushConverter.ConvertFromString("#D13438")
$BrushActiveBg = $brushConverter.ConvertFromString("#18FF99A4")
$BrushBorder   = $brushConverter.ConvertFromString("#14FFFFFF")

$script:IconOn  = New-BoltIcon $false
$script:IconOff = New-BoltIcon $true

$notifyIcon = New-Object System.Windows.Forms.NotifyIcon
$notifyIcon.Icon = $script:IconOn
$notifyIcon.Visible = $true

function Get-ParsedOutages([string]$queue) {
    $rawList = $script:ScheduleData[$queue]
    $res = @()
    foreach ($item in $rawList) {
        $parts = ([string]$item).Split("-")
        if ($parts.Length -eq 2) {
            $res += ,@((TimeStr-ToMins $parts[0]), (TimeStr-ToMins $parts[1]))
        }
    }
    return $res
}

function Update-UI {
    $now = Get-Date
    $nowMins = $now.Hour * 60 + $now.Minute
    $nowSecs = $now.Hour * 3600 + $now.Minute * 60 + $now.Second
    $outages = Get-ParsedOutages $script:ActiveQueue

    # Update queue pills
    $mapBtns = @{ "3.2" = $BtnQ32; "6.1" = $BtnQ61 }
    foreach ($q in $script:AllowedQueues) {
        $b = $mapBtns[$q]
        if ($q -eq $script:ActiveQueue) {
            $b.Background = $BrushPill
            $b.Foreground = $BrushWhite
        } else {
            $b.Background = $BrushTrans
            $b.Foreground = $BrushMuted
        }
    }

    $upd = $script:ScheduleData["updated_at"]
    $SubtitleText.Text = "Луцьк • Черга $($script:ActiveQueue) • $upd"

    $currentOutage = $null
    $nextOutage = $null
    foreach ($pair in $outages) {
        if ($nowMins -ge $pair[0] -and $nowMins -lt $pair[1]) {
            $currentOutage = $pair
            break
        }
    }
    foreach ($pair in $outages) {
        if ($pair[0] -gt $nowMins) {
            $nextOutage = $pair
            break
        }
    }

    $isOff = ($null -ne $currentOutage)
    if ($isOff) {
        $StatusDot.Fill = $BrushRed
        $StatusTitle.Text = "Відключення"
        $StatusSubtext.Text = "Очікуване ввімкнення о $(Format-HHMM $currentOutage[1])"
        $notifyIcon.Icon = $script:IconOff
        $targetMins = $currentOutage[1]
    } else {
        $StatusDot.Fill = $BrushGreen
        $StatusTitle.Text = "Світло є"
        if ($null -ne $nextOutage) {
            $StatusSubtext.Text = "Наступне відключення о $(Format-HHMM $nextOutage[0])"
            $targetMins = $nextOutage[0]
        } elseif ($outages.Count -gt 0) {
            $StatusSubtext.Text = "Сьогодні відключень більше немає"
            $targetMins = 1440 + $outages[0][0]
        } else {
            $StatusSubtext.Text = "Відключень не заплановано"
            $targetMins = 1440
        }
        $notifyIcon.Icon = $script:IconOn
    }

    $diffSecs = [Math]::Max(0, $targetMins * 60 - $nowSecs)
    $remH = [Math]::Floor($diffSecs / 3600)
    $remM = [Math]::Floor(($diffSecs % 3600) / 60)
    $remS = $diffSecs % 60
    $CountdownClock.Text = "{0:D2}:{1:D2}:{2:D2}" -f [int]$remH, [int]$remM, [int]$remS
    $notifyIcon.Text = "Луцьк ($($script:ActiveQueue)): $($StatusTitle.Text) • $($CountdownClock.Text)"

    # Timeline 48 segments
    $TimelineGrid.Children.Clear()
    for ($i = 0; $i -lt 48; $i++) {
        $s = $i * 30
        $e = $s + 30
        $mid = $s + 15
        $segOff = $false
        foreach ($pair in $outages) {
            if ($mid -ge $pair[0] -and $mid -lt $pair[1]) { $segOff = $true; break }
        }
        $rect = New-Object System.Windows.Controls.Border
        $rect.Margin = New-Object System.Windows.Thickness(0.5, 0, 0.5, 0)
        $rect.CornerRadius = New-Object System.Windows.CornerRadius(1)
        $rect.Background = if ($segOff) { $BrushSlotOff } else { $BrushSlotOn }
        $label = "$(Format-HHMM $s) – $(Format-HHMM $e) • $(if ($segOff) { 'Відключення' } else { 'Світло є' })"
        $rect.Tag = $label
        $rect.Add_MouseEnter({
            param($sender, $e)
            $HoverReadout.Text = [string]$sender.Tag
        })
        $rect.Add_MouseLeave({
            $HoverReadout.Text = "Наведіть для перегляду"
        })
        $TimelineGrid.Children.Add($rect) | Out-Null
    }

    $gridWidth = if ($TimelineGrid.ActualWidth -gt 0) { $TimelineGrid.ActualWidth } else { 310 }
    [System.Windows.Controls.Canvas]::SetLeft($NowMarker, ($nowMins / 1440.0) * $gridWidth)

    # Intervals list
    $IntervalsPanel.Children.Clear()
    $totalMins = 0
    foreach ($pair in $outages) { $totalMins += ($pair[1] - $pair[0]) }
    $TotalOffText.Text = "Разом: $(Format-Duration $totalMins)"

    if ($outages.Count -eq 0) {
        $empty = New-Object System.Windows.Controls.TextBlock
        $empty.Text = "Відключень не заплановано"
        $empty.FontSize = 12
        $empty.Foreground = $BrushMuted
        $empty.Margin = New-Object System.Windows.Thickness(12, 9, 12, 9)
        $IntervalsPanel.Children.Add($empty) | Out-Null
    } else {
        for ($idx = 0; $idx -lt $outages.Count; $idx++) {
            $pair = $outages[$idx]
            $isPast = ($nowMins -ge $pair[1])
            $isActive = ($nowMins -ge $pair[0] -and $nowMins -lt $pair[1])

            $rowBorder = New-Object System.Windows.Controls.Border
            $rowBorder.Padding = New-Object System.Windows.Thickness(12, 8, 12, 8)
            if ($idx -lt ($outages.Count - 1)) {
                $rowBorder.BorderBrush = $BrushBorder
                $rowBorder.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
            }
            if ($isActive) { $rowBorder.Background = $BrushActiveBg }

            $rowGrid = New-Object System.Windows.Controls.Grid
            $leftPanel = New-Object System.Windows.Controls.StackPanel
            $leftPanel.Orientation = [System.Windows.Controls.Orientation]::Horizontal
            $leftPanel.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left

            $dot = New-Object System.Windows.Shapes.Ellipse
            $dot.Width = 6; $dot.Height = 6
            $dot.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
            $dot.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
            $dot.Fill = if ($isPast) { $BrushDim } else { $BrushRed }
            $leftPanel.Children.Add($dot) | Out-Null

            $timeTxt = New-Object System.Windows.Controls.TextBlock
            $timeTxt.Text = "$(Format-HHMM $pair[0]) – $(Format-HHMM $pair[1])"
            $timeTxt.FontSize = 12
            $timeTxt.FontWeight = [System.Windows.FontWeights]::Medium
            $timeTxt.Foreground = if ($isPast) { $BrushDim } else { $BrushWhite }
            $leftPanel.Children.Add($timeTxt) | Out-Null

            if ($isActive -or $isPast) {
                $badge = New-Object System.Windows.Controls.TextBlock
                $badge.Text = if ($isActive) { "  зараз" } else { "  минуло" }
                $badge.FontSize = 10
                $badge.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                $badge.Foreground = if ($isActive) { $BrushRed } else { $BrushDim }
                $leftPanel.Children.Add($badge) | Out-Null
            }

            $durTxt = New-Object System.Windows.Controls.TextBlock
            $durTxt.Text = Format-Duration ($pair[1] - $pair[0])
            $durTxt.FontSize = 11
            $durTxt.Foreground = if ($isPast) { $BrushDim } else { $BrushMuted }
            $durTxt.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
            $durTxt.VerticalAlignment = [System.Windows.VerticalAlignment]::Center

            $rowGrid.Children.Add($leftPanel) | Out-Null
            $rowGrid.Children.Add($durTxt) | Out-Null
            $rowBorder.Child = $rowGrid
            $IntervalsPanel.Children.Add($rowBorder) | Out-Null
        }
    }
}

function Position-Flyout {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $dpiScale = [System.Windows.PresentationSource]::FromVisual($window).CompositionTarget.TransformToDevice.M11
    if (-not $dpiScale -or $dpiScale -le 0) { $dpiScale = 1.0 }
    $waRight  = $wa.Right / $dpiScale
    $waBottom = $wa.Bottom / $dpiScale
    $window.Left = $waRight - $window.ActualWidth - 8
    $window.Top  = $waBottom - $window.ActualHeight - 8
}

function Toggle-Flyout {
    if ($window.IsVisible) {
        $window.Hide()
        $script:LastCloseTime = [DateTime]::UtcNow
        return
    }
    if (([DateTime]::UtcNow - $script:LastCloseTime).TotalMilliseconds -lt 250) {
        return
    }
    Load-ScheduleData
    Update-UI
    $window.Opacity = 0
    $window.Show()
    $window.UpdateLayout()
    Position-Flyout
    $window.Opacity = 1
    $window.Activate() | Out-Null
}

$BtnQ32.Add_Click({ $script:ActiveQueue = "3.2"; Save-State; Update-UI })
$BtnQ61.Add_Click({ $script:ActiveQueue = "6.1"; Save-State; Update-UI })
$BtnRefresh.Add_Click({
    $SubtitleText.Text = "Оновлення..."
    Run-ScraperAsync { Update-UI }
})

$window.Add_Deactivated({
    $script:LastCloseTime = [DateTime]::UtcNow
    $window.Hide()
})

$window.Add_KeyDown({
    param($sender, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::Escape) {
        $script:LastCloseTime = [DateTime]::UtcNow
        $window.Hide()
    }
})

# Context menu on tray icon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemOpen = $menu.Items.Add("Показати графік")
$itemOpen.Add_Click({ Toggle-Flyout })
$itemRefresh = $menu.Items.Add("Оновити зараз")
$itemRefresh.Add_Click({ Run-ScraperAsync { Update-UI } })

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
    $window.Close()
    [System.Windows.Application]::Current.Shutdown()
})

$notifyIcon.ContextMenuStrip = $menu
$notifyIcon.Add_MouseClick({
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        Toggle-Flyout
    }
})

# 1-second UI countdown timer + 20-min scraper timer
$uiTimer = New-Object System.Windows.Threading.DispatcherTimer
$uiTimer.Interval = [TimeSpan]::FromSeconds(1)
$uiTimer.Add_Tick({
    if ($window.IsVisible) { Update-UI }
    else {
        # Keep tray icon & tooltip fresh in background
        $now = Get-Date
        if ($now.Second -eq 0) { Update-UI }
    }
})
$uiTimer.Start()

$scrapeTimer = New-Object System.Windows.Threading.DispatcherTimer
$scrapeTimer.Interval = [TimeSpan]::FromMinutes(20)
$scrapeTimer.Add_Tick({ Run-ScraperAsync { Update-UI } })
$scrapeTimer.Start()

Load-ScheduleData
Update-UI
Run-ScraperAsync { Update-UI }

$app = New-Object System.Windows.Application
$app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
$app.Run() | Out-Null
