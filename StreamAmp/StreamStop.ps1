# StreamStop.ps1 : beendet das von StreamAmp gestartete VLC (unabhaengig von der Warteschlange)
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pidFile = Join-Path $dir 'radio_pid.txt'
try {
    if (Test-Path $pidFile) {
        $id = 0
        if ([int]::TryParse((Get-Content $pidFile -TotalCount 1), [ref]$id)) {
            Get-Process -Id $id -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'vlc' } | Stop-Process -Force
        }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
    }
    # Sicherheitsnetz: VLC mit unserem Fernsteuerport
    Get-CimInstance Win32_Process -Filter "Name='vlc.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match '54212' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
} catch { }
