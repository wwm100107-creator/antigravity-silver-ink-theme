param(
    [switch]$Quiet,
    [switch]$NoPrompt
)

$ErrorActionPreference = 'Stop'

function U([string]$Text) {
    return [System.Text.RegularExpressions.Regex]::Unescape($Text)
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$NativeDaemonExe = Join-Path $RepoRoot 'daemon\agy_theme_daemon.exe'
$PayloadJs = Join-Path $RepoRoot 'dist\theme_payload.js'
$BuildPy = Join-Path $RepoRoot 'scripts\build_payload.py'
$ConfigJson = Join-Path $RepoRoot 'theme_config.json'
$PidFile = Join-Path $RepoRoot 'daemon.pid'
$IconPath = Join-Path $ScriptDir 'theme_shortcut.ico'
$InstallWinPs1 = Join-Path $ScriptDir 'install-win.ps1'

function Show-TrayToast([string]$Title, [string]$Body) {
    if ($Quiet) { return }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $ni = New-Object System.Windows.Forms.NotifyIcon
        if (Test-Path -LiteralPath $IconPath) {
            $ni.Icon = New-Object System.Drawing.Icon($IconPath)
        } else {
            $ni.Icon = [System.Drawing.SystemIcons]::Application
        }
        $ni.Text = 'Antigravity Silver Ink'
        $ni.Visible = $true
        $ni.ShowBalloonTip(2800, $Title, $Body, [System.Windows.Forms.ToolTipIcon]::Info)
        Start-Sleep -Milliseconds 3200
        $ni.Visible = $false
        $ni.Dispose()
    } catch {
    }
}

function Find-AntigravityExe {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\antigravity\Antigravity.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\Antigravity.exe'),
        (Join-Path $env:ProgramFiles 'Antigravity\Antigravity.exe')
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) {
            return $c
        }
    }
    try {
        $deskLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Antigravity.lnk'
        if (Test-Path -LiteralPath $deskLnk) {
            $wsh = New-Object -ComObject WScript.Shell
            $t = $wsh.CreateShortcut($deskLnk).TargetPath
            if ($t -and (Test-Path -LiteralPath $t)) {
                return $t
            }
        }
    } catch {
    }
    return $null
}

function Get-AntigravityCdpState {
    $portFile = $env:AGY_PORT_FILE
    if (-not $portFile) {
        $c1 = Join-Path $env:APPDATA 'antigravity\DevToolsActivePort'
        $c2 = Join-Path $env:APPDATA 'Antigravity\DevToolsActivePort'
        $portFile = if (Test-Path -LiteralPath $c1) { $c1 } else { $c2 }
    }
    if (-not $portFile -or -not (Test-Path -LiteralPath $portFile)) {
        return $null
    }
    try {
        $portLine = (Get-Content -LiteralPath $portFile -ErrorAction Stop | Select-Object -First 1).Trim()
        $port = 0
        if (-not [int]::TryParse($portLine, [ref]$port) -or $port -le 0) {
            return $null
        }
        $targets = Invoke-RestMethod -Uri "http://127.0.0.1:$port/json" -TimeoutSec 2
        return @{ Port = $port; Targets = @($targets) }
    } catch {
        return $null
    }
}

function Ensure-BackdropOnLivePages($Targets) {
    foreach ($t in $Targets) {
        if ($t.type -eq 'page' -and $t.webSocketDebuggerUrl -and ($t.url -like '*127.0.0.1*')) {
            $ws = New-Object System.Net.WebSockets.ClientWebSocket
            $cts = New-Object System.Threading.CancellationTokenSource(2500)
            try {
                $ws.ConnectAsync([Uri]$t.webSocketDebuggerUrl, $cts.Token).GetAwaiter().GetResult()
                $expr = "if (localStorage.getItem('agy_wp_enabled_v3') === 'false' && window.__ANTIGRAVITY_APPLY_CUSTOM_THEME__) { window.__ANTIGRAVITY_APPLY_CUSTOM_THEME__({ wpEnabled: true }); }"
                $payload = '{"id":1,"method":"Runtime.evaluate","params":{"expression":"' + $expr.Replace('\', '\\').Replace('"', '\"') + '"}}'
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
                $seg = New-Object System.ArraySegment[byte](,$bytes)
                $ws.SendAsync($seg, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $cts.Token).GetAwaiter().GetResult()
                $buf = New-Object byte[] 4096
                $rseg = New-Object System.ArraySegment[byte](,$buf)
                $null = $ws.ReceiveAsync($rseg, $cts.Token).GetAwaiter().GetResult()
            } catch {
            } finally {
                $ws.Dispose()
                $cts.Dispose()
            }
        }
    }
}

# 1. Ensure dist/theme_payload.js exists
if (-not (Test-Path -LiteralPath $PayloadJs)) {
    $pyCmd = Get-Command python -ErrorAction SilentlyContinue
    if (-not $pyCmd) { $pyCmd = Get-Command python3 -ErrorAction SilentlyContinue }
    if ($pyCmd -and (Test-Path -LiteralPath $BuildPy)) {
        & $pyCmd.Source -X utf8 $BuildPy | Out-Null
    }
}

# 2. If user previously saved wpEnabled=false in theme_config.json, re-enable it cleanly
if (Test-Path -LiteralPath $ConfigJson) {
    try {
        $rawCfg = [System.IO.File]::ReadAllText($ConfigJson, [System.Text.Encoding]::UTF8)
        $parsedCfg = ConvertFrom-Json -InputObject $rawCfg
        if ($parsedCfg -and ($parsedCfg.PSObject.Properties.Name -contains 'wpEnabled') -and ($parsedCfg.wpEnabled -eq $false)) {
            $parsedCfg.wpEnabled = $true
            $outCfg = ($parsedCfg | ConvertTo-Json -Depth 8) + "`n"
            [System.IO.File]::WriteAllText($ConfigJson, $outCfg, [System.Text.UTF8Encoding]::new($false))
        }
    } catch {
    }
}

# 3. Ensure Startup auto-start shortcut exists (when native daemon is present)
if (Test-Path -LiteralPath $NativeDaemonExe) {
    try {
        $startupDir = [Environment]::GetFolderPath('Startup')
        $startupLnk = Join-Path $startupDir 'AntigravityCustomTheme.lnk'
        if (-not (Test-Path -LiteralPath $startupLnk)) {
            $wshStartup = New-Object -ComObject WScript.Shell
            $sc = $wshStartup.CreateShortcut($startupLnk)
            $sc.TargetPath = $NativeDaemonExe
            $sc.Arguments = ''
            $sc.WorkingDirectory = $RepoRoot
            $sc.WindowStyle = 7
            $sc.Description = 'Antigravity Custom Theme Native Daemon (~2 MB RAM)'
            $sc.Save()
        }
    } catch {
    }
}

# 4. Restart theme daemon cleanly so it freshly attaches and injects into open Antigravity tabs
if (Test-Path -LiteralPath $NativeDaemonExe) {
    Get-Process -Name 'agy_theme_daemon' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $PidFile) {
        $oldPidText = (Get-Content -LiteralPath $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        $oldPid = 0
        if ([int]::TryParse(($oldPidText -as [string]), [ref]$oldPid) -and $oldPid -gt 0) {
            $oldProc = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
            if ($oldProc -and ($oldProc.ProcessName -eq 'agy_theme_daemon' -or $oldProc.ProcessName -eq 'node')) {
                Stop-Process -Id $oldPid -Force -ErrorAction SilentlyContinue
            }
        }
        Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 300
    Start-Process -FilePath $NativeDaemonExe -WorkingDirectory $RepoRoot

    for ($i = 0; $i -lt 16; $i++) {
        Start-Sleep -Milliseconds 250
        if (Test-Path -LiteralPath $PidFile) {
            $newPidText = (Get-Content -LiteralPath $PidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
            $newPid = 0
            if ([int]::TryParse(($newPidText -as [string]), [ref]$newPid) -and $newPid -gt 0) {
                if (Get-Process -Id $newPid -ErrorAction SilentlyContinue) {
                    break
                }
            }
        }
    }
} elseif (Test-Path -LiteralPath $InstallWinPs1) {
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $InstallWinPs1 | Out-Null
}

# 5. Check Antigravity process and CDP attachment state
$agyProcs = @(Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue)
if ($agyProcs.Count -eq 0) {
    $agyExe = Find-AntigravityExe
    if ($agyExe) {
        Start-Process -FilePath $agyExe -ArgumentList '--remote-debugging-port=9222' -WorkingDirectory (Split-Path -Parent $agyExe)
        Show-TrayToast 'Antigravity Silver Ink' (U '\u0110\u00E3 kh\u1EDFi ch\u1EA1y Antigravity k\u00E8m h\u00ECnh n\u1EC1n!')
    } else {
        Show-TrayToast 'Antigravity Silver Ink' (U '\u0110\u00E3 b\u1EADt daemon h\u00ECnh n\u1EC1n. H\u00E3y m\u1EDF Antigravity \u0111\u1EC3 \u00E1p d\u1EE5ng!')
    }
    exit 0
}

$cdp = Get-AntigravityCdpState
if ($cdp) {
    Start-Sleep -Milliseconds 1200
    Ensure-BackdropOnLivePages $cdp.Targets
    Show-TrayToast 'Antigravity Silver Ink' (U '\u0110\u00E3 b\u1EADt h\u00ECnh n\u1EC1n cho Antigravity th\u00E0nh c\u00F4ng!')
    exit 0
}

# Antigravity is running without CDP (--remote-debugging-port=9222)
if (-not $NoPrompt) {
    $owner = $null
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        $owner.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $msg = U 'Antigravity \u0111ang m\u1EDF nh\u01B0ng ch\u01B0a b\u1EADt c\u1ED5ng giao di\u1EC7n (--remote-debugging-port=9222), n\u00EAn ch\u01B0a th\u1EC3 g\u1EAFn h\u00ECnh n\u1EC1n.\r\n\r\nB\u1EA1n c\u00F3 mu\u1ED1n kh\u1EDFi \u0111\u1ED9ng l\u1EA1i Antigravity k\u00E8m h\u00ECnh n\u1EC1n ngay b\u00E2y gi\u1EDD kh\u00F4ng?'
        $title = U 'B\u1EADt H\u00ECnh N\u1EC1n Antigravity'
        $ans = [System.Windows.Forms.MessageBox]::Show(
            $owner,
            $msg,
            $title,
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($ans -eq [System.Windows.Forms.DialogResult]::Yes) {
            $agyExe = Find-AntigravityExe
            if (-not $agyExe) {
                $agyExe = ($agyProcs | Select-Object -First 1).Path
            }
            Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 1500
            if ($agyExe -and (Test-Path -LiteralPath $agyExe)) {
                Start-Process -FilePath $agyExe -ArgumentList '--remote-debugging-port=9222' -WorkingDirectory (Split-Path -Parent $agyExe)
                Show-TrayToast 'Antigravity Silver Ink' (U '\u0110\u00E3 m\u1EDF l\u1EA1i Antigravity k\u00E8m h\u00ECnh n\u1EC1n!')
            }
        }
    } catch {
        try {
            $logPath = Join-Path $RepoRoot 'daemon.log'
            Add-Content -LiteralPath $logPath -Value "[enable-theme] Prompt error: $($_.Exception.Message)" -Encoding UTF8
        } catch {
        }
    } finally {
        if ($owner) { $owner.Dispose() }
    }
}
exit 0
