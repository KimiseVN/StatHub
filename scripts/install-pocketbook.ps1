# Builds the StatHub app for a PocketBook and copies it to a reader connected by
# USB, with the address of this PC and a key that only reads the Overview.
# It needs Zig (scoop install zig), and does not need KOReader.
#
#   powershell -ExecutionPolicy Bypass -File scripts/install-pocketbook.ps1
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
        Where-Object { Test-Path -LiteralPath (Join-Path $_.Root 'system\config') })
    if ($found.Count -ne 1) { throw 'Connect one PocketBook by USB and choose PC connection on it, or pass -Drive.' }
    $Drive = $found[0].Root
}
$applications = Join-Path ($Drive.TrimEnd('\') + '\') 'applications'
if (-not (Test-Path -LiteralPath $applications)) { throw "No applications folder at $applications." }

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

$source = Join-Path $PSScriptRoot '..\extensions\pocketbook'
$build = Join-Path $PSScriptRoot '..\dist\pocketbook'
New-Item -ItemType Directory -Force -Path $build | Out-Null
$program = Join-Path $build 'stathub'
# The reader: ARM with software floating point, and an old C library.
& zig cc -target arm-linux-gnueabi.2.23 -Os -s -Wall -Wextra -o $program (Join-Path $source 'main.c') -ldl -lpthread -lm
if ($LASTEXITCODE) { throw 'The build failed.' }

$target = Join-Path $applications 'stathub'
New-Item -ItemType Directory -Force -Path $target | Out-Null
Copy-Item -LiteralPath $program -Destination $target -Force
[IO.File]::WriteAllText((Join-Path $target 'config.txt'), "address=${Address}:$Port`nkey=$key`nlanguage=$Language`n", [Text.UTF8Encoding]::new($false))
# Line ends must stay as they are for the reader's shell.
$launcher = [IO.File]::ReadAllText((Join-Path $source 'stathub.app')).Replace("`r`n", "`n")
$name = 'StatHub.app'
[IO.File]::WriteAllText((Join-Path $applications $name), $launcher, [Text.UTF8Encoding]::new($false))

# The test version had another name and folder, under the project's old name.
$before = 'StatHop th' + [char]0x1EED + '.app'
if (Test-Path -LiteralPath (Join-Path $applications $before)) {
    Remove-Item -LiteralPath (Join-Path $applications $before), (Join-Path $applications 'stathop') -Recurse -Force
}

# The earlier StatHop: its launcher, icon and KOReader plugin.
foreach ($old in 'StatHop.app', 'icons\stathop.bmp', '.koreader\plugins\stathop.koplugin', '.koreader\stathop-app.log') {
    $path = Join-Path $applications $old
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Recurse -Force
        "Removed $path"
    }
}

# The icon. The reader takes it from an entry in its desktop settings, and keeps
# their MD5 sum beside them.
$icons = Join-Path $applications 'icons'
New-Item -ItemType Directory -Force -Path $icons | Out-Null
Copy-Item -Path (Join-Path $source 'icons\*.bmp') -Destination $icons -Force
$desktop = Join-Path ($Drive.TrimEnd('\') + '\') 'system\config\desktop'
$view = Join-Path $desktop 'view.json'
$sums = Join-Path $desktop 'hash.txt'
function Get-Sum([string]$file) { (Get-FileHash -LiteralPath $file -Algorithm MD5).Hash.ToLowerInvariant() }
if (-not ((Test-Path -LiteralPath $view) -and (Test-Path -LiteralPath $sums))) {
    'No desktop settings on this reader, so the app has no icon of its own.'
} elseif ([IO.File]::ReadAllText($view).Contains('"path": "/mnt/ext1/applications/StatHub.app"')) {
    'The icon is already set up.'
} else {
    $before = Get-Sum $view
    $list = [IO.File]::ReadAllText($sums)
    $text = [IO.File]::ReadAllText($view)
    # A full path: with a relative one the reader did not start the app.
    $text = $text -replace '\r?\n[ \t]*"U_StatHub": \{.*\},', ''
    $entry = '"applications": {' + "`n" + '    "U_StatHub": { "path": "/mnt/ext1/applications/StatHub.app", "title": "StatHub", ' +
        '"icon": { "path": "applications/icons/stathub.bmp" }, "focused_icon": { "path": "applications/icons/stathub_f.bmp" } },'
    $first = [regex]'"applications"\s*:\s*\{'
    $group = [regex]'"apps"\s*:\s*\['
    if (-not $list.Contains("=$before") -or -not $first.IsMatch($text)) {
        'The desktop settings are not as expected and stay as they are.'
    } else {
        $text = $first.Replace($text, $entry, 1)
        if ($text -notmatch '(?m)^\s*"U_StatHub",' -and $group.IsMatch($text)) { $text = $group.Replace($text, '"apps": [' + "`n" + '          "U_StatHub",', 1) }
        $null = $text | ConvertFrom-Json
        $backup = Join-Path $env:APPDATA ('StatHub\reader-backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        New-Item -ItemType Directory -Force -Path $backup | Out-Null
        Copy-Item -Path (Join-Path $desktop 'view.json'), (Join-Path $desktop 'hash.txt*') -Destination $backup
        $utf8 = [Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText($view, $text, $utf8)
        $after = Get-Sum $view
        foreach ($file in $sums, "$sums.back") {
            if (Test-Path -LiteralPath $file) {
                [IO.File]::WriteAllText($file, [IO.File]::ReadAllText($file).Replace("=$before", "=$after"), $utf8)
            }
        }
        "Icon added. The earlier desktop settings are in $backup"
    }
}

"Installed on $target"
"PC address: ${Address}:$Port"
"Next: eject the reader and open $name in Applications."
