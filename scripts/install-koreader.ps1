# Copies the StatHub plugin to KOReader on a reader connected by USB, with the
# address of this PC and a key that only reads the Overview.
#
#   powershell -ExecutionPolicy Bypass -File scripts/install-koreader.ps1
#
# Delete %APPDATA%\StatHub\ereader.key to turn the reader's access off.
param(
    # The reader's drive, such as F:. It is found by itself when left out.
    [string]$Drive,
    # This PC in the local network. The address of the default route when left out.
    [string]$Address,
    [ValidateSet('vi', 'en')]
    [string]$Language = 'vi'
)

$ErrorActionPreference = 'Stop'
# StatHub always listens on this port, and answers only to its IP address.
$Port = 47745

if (-not $Drive) {
    $found = @(Get-PSDrive -PSProvider FileSystem |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.Root 'applications\.koreader\plugins') })
    if ($found.Count -ne 1) {
        throw 'Connect one reader with KOReader by USB and choose PC connection on it, or pass -Drive.'
    }
    $Drive = $found[0].Root
}
$plugins = Join-Path ($Drive.TrimEnd('\') + '\') 'applications\.koreader\plugins'
if (-not (Test-Path -LiteralPath $plugins)) { throw "KOReader was not found at $plugins." }

if (-not $Address) {
    $Address = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Sort-Object { $_.RouteMetric + $_.InterfaceMetric } |
        ForEach-Object { Get-NetIPAddress -InterfaceIndex $_.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue } |
        Where-Object { $_.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' } |
        Select-Object -First 1 -ExpandProperty IPAddress
}
if (-not $Address -or $Address -notmatch '^([0-9]{1,3}\.){3}[0-9]{1,3}$') {
    throw 'Pass -Address with the address of this PC in the local network, such as 192.168.1.10.'
}

# Keep an existing key, so that a reader set up earlier still works.
$data = Join-Path $env:APPDATA 'StatHub'
# StatHub copies the earlier folder when it first starts. Until then the key is there.
$earlier = Join-Path $env:APPDATA 'SyncVoice'
if (-not (Test-Path -LiteralPath $data) -and (Test-Path -LiteralPath $earlier)) { $data = $earlier }
$keyFile = Join-Path $data 'ereader.key'
# A string, never "no value", which -notmatch would let through.
$key = ''
if (Test-Path -LiteralPath $keyFile) { $key = "$(Get-Content -LiteralPath $keyFile -Raw)".Trim() }
if ($key -notmatch '^[A-Za-z0-9_-]{32,128}$') {
    $bytes = [byte[]]::new(32)
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $random.Dispose()
    $key = [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    New-Item -ItemType Directory -Path (Split-Path -Parent $keyFile) -Force | Out-Null
    Set-Content -LiteralPath $keyFile -Value $key -Encoding ascii
}

$source = Join-Path $PSScriptRoot '..\extensions\koreader\stathub.koplugin'
$target = Join-Path $plugins 'stathub.koplugin'
New-Item -ItemType Directory -Path $target -Force | Out-Null
foreach ($file in '_meta.lua', 'main.lua') {
    Copy-Item -LiteralPath (Join-Path $source $file) -Destination $target -Force
}
$icons = Join-Path $target 'icons'
New-Item -ItemType Directory -Force -Path $icons | Out-Null
Copy-Item -Path (Join-Path $source 'icons\*.svg') -Destination $icons -Force
# Written without a byte order mark, which Lua cannot read.
$config = "return {`n    address = `"${Address}:$Port`",`n    key = `"$key`",`n    language = `"$Language`",`n    autostart = true,`n}`n"
[IO.File]::WriteAllText((Join-Path $target 'config.lua'), $config, [Text.UTF8Encoding]::new($false))

"Installed on $target"
"PC address: ${Address}:$Port"
'Next: eject the reader, restart KOReader, join the same Wi-Fi, then open Tools > StatHub > Show dashboard.'
