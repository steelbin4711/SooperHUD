# StreamPlay.ps1 - steuert VLC unsichtbar (kein Fenster, kein Taskleisten-Symbol)
# radio_cmd.txt enthaelt pro Zeile einen Befehl:
#   play|<URL>|<Lautstaerke 0-100>   stop   pause   rew (10 s zurueck)   vol|<0-100>   check   meta|<URL>
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$cmdFile = Join-Path $dir 'radio_cmd.txt'
$pidFile = Join-Path $dir 'radio_pid.txt'
$aliveFile = Join-Path $dir 'radio_alive.txt'
$metaFile = Join-Path $dir 'radio_meta.txt'
$rcPort = 54212
if (-not (Test-Path $cmdFile)) { exit }
$lines = @(Get-Content $cmdFile)

function Get-RadioProcess {
    if (-not (Test-Path $pidFile)) { return $null }
    $id = 0
    if (-not [int]::TryParse((Get-Content $pidFile -TotalCount 1), [ref]$id)) { return $null }
    Get-Process -Id $id -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'vlc' }
}
function Stop-Radio {
    $proc = Get-RadioProcess
    if ($proc) { $proc | Stop-Process -Force }
    Remove-Item $pidFile -ErrorAction SilentlyContinue
}
function Find-Vlc {
    $c = @(
        (Join-Path $env:ProgramFiles 'VideoLAN\VLC\vlc.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'VideoLAN\VLC\vlc.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\VideoLAN\VLC\vlc.exe')
    )
    foreach ($x in $c) { if ($x -and (Test-Path $x)) { return $x } }
    $reg = (Get-ItemProperty 'HKLM:\SOFTWARE\VideoLAN\VLC' -ErrorAction SilentlyContinue).InstallDir
    if ($reg -and (Test-Path (Join-Path $reg 'vlc.exe'))) { return (Join-Path $reg 'vlc.exe') }
    $cmd = Get-Command vlc.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}
# Befehl an die VLC-Fernsteuerung (rc) auf 127.0.0.1 schicken
function Send-Rc([string]$text, [int]$retries = 1) {
    for ($i = 0; $i -lt $retries; $i++) {
        try {
            $c = New-Object System.Net.Sockets.TcpClient
            $c.Connect('127.0.0.1', $rcPort)
            $w = New-Object System.IO.StreamWriter($c.GetStream())
            $w.NewLine = "`n"
            $w.WriteLine($text)
            $w.Flush()
            Start-Sleep -Milliseconds 150
            $c.Close()
            return $true
        } catch { Start-Sleep -Milliseconds 300 }
    }
    return $false
}
# 10 Sekunden zurueckspulen: aktuelle Position per rc lesen (get_time), dann "seek <Sekunden>"
function Rewind-Rc([int]$secs = 10) {
    for ($try = 0; $try -lt 3; $try++) {
        try {
            $c = New-Object System.Net.Sockets.TcpClient
            $c.Connect('127.0.0.1', $rcPort)
            $ns = $c.GetStream()
            $ns.ReadTimeout = 1500
            $w = New-Object System.IO.StreamWriter($ns)
            $w.NewLine = "`n"
            $w.WriteLine('get_time')
            $w.Flush()
            $buf = New-Object byte[] 1024
            $acc = ''
            $t = -1
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.ElapsedMilliseconds -lt 2000 -and $t -lt 0) {
                try { $n = $ns.Read($buf, 0, $buf.Length) } catch { break }
                if ($n -le 0) { break }
                $acc += [System.Text.Encoding]::ASCII.GetString($buf, 0, $n)
                if ($acc -match '(?m)(?:^|\s)(\d+)\s*(?:\r?\n|$)') { $t = [int]$Matches[1] }
            }
            if ($t -ge 0) {
                $w.WriteLine("seek " + [Math]::Max(0, $t - $secs))
            } else {
                $w.WriteLine('key key-jump-short')   # Ersatz, falls get_time nichts liefert
            }
            $w.Flush()
            Start-Sleep -Milliseconds 200
            $c.Close()
            return
        } catch { Start-Sleep -Milliseconds 300 }
    }
}
# ICY-Metadaten (aktueller Titel) direkt vom Stream lesen
function Get-IcyTitle([string]$url) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($url)
        $req.Headers.Add('Icy-MetaData', '1')
        $req.Timeout = 6000
        $req.ReadWriteTimeout = 6000
        $req.UserAgent = 'RadioAmp'
        $resp = $req.GetResponse()
        $int = [int]$resp.GetResponseHeader('icy-metaint')
        if ($int -le 0) { $resp.Close(); return '' }
        $st = $resp.GetResponseStream()
        $buf = New-Object byte[] 8192
        $left = $int
        while ($left -gt 0) {
            $n = $st.Read($buf, 0, [Math]::Min($buf.Length, $left))
            if ($n -le 0) { break }
            $left -= $n
        }
        $lenByte = $st.ReadByte()
        $title = ''
        if ($lenByte -gt 0) {
            $len = $lenByte * 16
            $mb = New-Object byte[] $len
            $got = 0
            while ($got -lt $len) {
                $n = $st.Read($mb, $got, $len - $got)
                if ($n -le 0) { break }
                $got += $n
            }
            # ICY-Titel: meist UTF-8, manche Sender liefern Latin-1 -> streng als UTF-8 versuchen, sonst Latin-1
            try { $txt = (New-Object System.Text.UTF8Encoding($false, $true)).GetString($mb, 0, $got) }
            catch { $txt = [System.Text.Encoding]::GetEncoding(28591).GetString($mb, 0, $got) }
            if ($txt -match "StreamTitle='(.*?)';") { $title = $Matches[1] }
        }
        $resp.Close()
        return $title
    } catch { return '' }
}

foreach ($line in $lines) {
    $p = $line -split '\|'
    switch ($p[0]) {
        'stop' { Stop-Radio }
        'check' {
            $alive = 0
            if (Get-RadioProcess) { $alive = 1 }
            Set-Content -Path $aliveFile -Value $alive
        }
        'play' {
            Stop-Radio
            $vlc = Find-Vlc
            if (-not $vlc) { Set-Content -Path $aliveFile -Value 'novlc'; continue }
            $vol = 70
            [void][int]::TryParse($p[2], [ref]$vol)
            $v = [int]([Math]::Max(0, [Math]::Min(100, $vol)) * 2.56)
            $ts = Join-Path $env:TEMP 'RadioAmp'
            New-Item -ItemType Directory -Path $ts -Force | Out-Null
            $a = @('--intf', 'dummy', '--dummy-quiet', '--no-video', '--no-video-title-show',
                   '--extraintf', 'rc', '--rc-host', "127.0.0.1:$rcPort", '--rc-quiet',
                   "--input-timeshift-path=$ts", "--volume=$v", $p[1])
            $proc = Start-Process -FilePath $vlc -ArgumentList $a -WindowStyle Hidden -PassThru
            Set-Content -Path $pidFile -Value $proc.Id
            # Lautstaerke nach dem Start noch einmal ueber die Fernsteuerung setzen
            [void](Send-Rc "volume $v" 8)
        }
        'vol' {
            $vol = 70
            [void][int]::TryParse($p[1], [ref]$vol)
            [void](Send-Rc ("volume " + [int]([Math]::Max(0, [Math]::Min(100, $vol)) * 2.56)) 3)
        }
        'pause' { [void](Send-Rc 'pause' 3) }
        'rew' { Rewind-Rc 10 }
        'meta' {
            if ($p.Count -gt 1) {
                $t = Get-IcyTitle ($line.Substring(5))
                # immer UTF-8 ohne BOM schreiben (Set-Content nutzt in Windows PowerShell 5.1 die ANSI-Codepage)
                [System.IO.File]::WriteAllText($metaFile, [string]$t + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
            }
        }
    }
}
