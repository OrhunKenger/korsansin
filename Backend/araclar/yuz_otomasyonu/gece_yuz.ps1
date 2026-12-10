# Gece yüz görevi: Claude (Sonnet) ekranı kullanarak Gemini'de 1 şoför yüzü üretir ve oyuna yükler.
# Görev Zamanlayıcı 03:00-05:00 arası 12 dakikada bir çalıştırır (görev adı: Korsansin Gece Yuz).
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$env:Path = "C:\Users\sinak\.local\bin;C:\Users\sinak\AppData\Local\Programs\Python\Launcher;" + $env:Path
$burasi = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $burasi
$kayit = Join-Path $burasi 'log'
New-Item -ItemType Directory -Force $kayit | Out-Null
$dosya = Join-Path $kayit ((Get-Date -Format 'yyyy-MM-dd') + '.log')

$gorev = Get-Content -Raw -Encoding UTF8 (Join-Path $burasi 'gorev.md')
$izinler = @('mcp__winuse__*', 'Bash(py -3.11 *)', 'Bash(sleep *)')

Add-Content -Encoding UTF8 $dosya ("`n=== " + (Get-Date -Format 'HH:mm:ss') + " başladı")
$sonuc = & claude -p $gorev --model sonnet --allowedTools $izinler --max-turns 80 2>&1
Add-Content -Encoding UTF8 $dosya ($sonuc | Out-String)
Add-Content -Encoding UTF8 $dosya ("=== " + (Get-Date -Format 'HH:mm:ss') + " bitti")
