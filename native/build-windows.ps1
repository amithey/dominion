# Builds the Windows release of DOMINION:
#   1. copies the repository's art into the Godot project (prepare-desktop.ps1),
#   2. imports it and exports dist\DOMINION.exe (one file, the game packed inside),
#   3. builds the launcher, dist\DOMINION-Launcher.exe, and the update files it downloads
#      from, dist\update\v<version>-<label> (native/launcher/README.md),
#   4. wraps them in two installers: dist\DOMINION-Setup.exe (launcher and game; the version
#      is in its file properties) and dist\DOMINION-Launcher-Setup.exe (the launcher alone,
#      small, which then downloads the game).
# By default the build is made from the last COMMIT, in a clean copy under %TEMP%:
# two agents share this working folder, and half-finished, uncommitted work of
# either must never reach a release. -Working builds the folder as it is (to try
# uncommitted changes locally).
# Needs the Godot 4.7.2 Windows export template (for the portable Godot, in
# .local-tools\godot\editor_data\export_templates\4.7.2.stable), Inno Setup 6 and the
# .NET SDK 8 or newer.
# Usage:  powershell -ExecutionPolicy Bypass -File native\build-windows.ps1 [-Version 0.9.0] [-Working]
param([string]$Version = "", [switch]$Working)
$ErrorActionPreference = 'Stop'
$native = $PSScriptRoot
$repo = Split-Path -Parent $native
$project = Join-Path $native 'godot'
$dist = Join-Path $repo 'dist'
$godot = Join-Path $repo '.local-tools\godot\Godot_v4.7.2-stable_win64_console.exe'

if (-not $Working) {
    # A clean copy of the last commit, with the local Godot tools linked in.
    $head = (& git -C $repo rev-parse --short HEAD).Trim()
    $stage = Join-Path $env:TEMP 'dominion-release'
    $tools = Join-Path $stage '.local-tools'
    if (Test-Path -LiteralPath $tools) { cmd /c rmdir "$tools" | Out-Null }  # the link only, never its target
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $stage | Out-Null
    $tar = "$stage.tar"
    & git -C $repo archive --format=tar -o $tar HEAD
    # Windows' own tar: from Git Bash, "tar" is GNU tar, which reads "C:" as a remote host.
    & (Join-Path $env:SystemRoot 'System32\tar.exe') -xf $tar -C $stage
    $inner = Join-Path $stage 'native\build-windows.ps1'
    if (-not (Test-Path -LiteralPath $inner)) { throw 'Could not unpack the commit snapshot.' }
    Remove-Item -LiteralPath $tar -Force
    cmd /c mklink /J "$tools" "$(Join-Path $repo '.local-tools')" | Out-Null
    Write-Output "Building from commit $head (uncommitted changes in the working folder are not included)"
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $inner, '-Working')
    if ($Version) { $argsList += @('-Version', $Version) }
    & powershell @argsList
    $code = $LASTEXITCODE
    if ($code -ne 0) { cmd /c rmdir "$tools" | Out-Null; throw "The release build failed ($code)" }
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    Get-ChildItem -LiteralPath $dist -Filter 'DOMINION*.exe' | Remove-Item -Force
    Copy-Item -LiteralPath (Join-Path $stage 'dist\DOMINION.exe') -Destination $dist
    foreach ($name in 'DOMINION-Setup.exe', 'DOMINION-Launcher.exe', 'DOMINION-Launcher-Setup.exe') { Copy-Item -LiteralPath (Join-Path $stage "dist\$name") -Destination $dist }
    if (Test-Path -LiteralPath (Join-Path $dist 'update')) { Remove-Item -LiteralPath (Join-Path $dist 'update') -Recurse -Force }
    Copy-Item -LiteralPath (Join-Path $stage 'dist\update') -Destination $dist -Recurse
    cmd /c rmdir "$tools" | Out-Null
    & (Join-Path $native 'verify-release.ps1') -Directory $dist -ExpectedVersion $Version
    Get-ChildItem -LiteralPath $dist -Filter 'DOMINION*.exe' | ForEach-Object { '{0}  {1:N0} MB  (commit {2})' -f $_.Name, ($_.Length / 1MB), $head }
    exit 0
}
if (-not $Version) {
    $Version = (Select-String -Path (Join-Path $project 'project.godot') -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value
}
# The portable Godot in .local-tools runs self-contained (._sc_), so it keeps its
# templates beside it; an installed Godot keeps them in %APPDATA%.
$template = @((Join-Path $repo '.local-tools\godot\editor_data\export_templates\4.7.2.stable\windows_release_x86_64.exe'),
    (Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $template) { throw 'Godot 4.7.2 Windows export template missing (windows_release_x86_64.exe).' }
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 (ISCC.exe) was not found. Install it with: winget install JRSoftware.InnoSetup' }
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { throw 'The .NET SDK was not found. Install it with: winget install Microsoft.DotNet.SDK.8' }

Write-Output "Building DOMINION $Version"
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $native 'prepare-desktop.ps1')
New-Item -ItemType Directory -Force -Path $dist | Out-Null
& $godot --headless --path $project --import | Out-Null
# Unchanged models come out the same in every build, so that updates stay small.
$ErrorActionPreference = 'Continue'      # (Windows PowerShell takes any line on the error stream for a failure)
$steady = & $godot --headless --path $project --script tools/steady-scenes.gd 2>&1 | Out-String
$ErrorActionPreference = 'Stop'
if ($steady -notmatch 'STEADY_SCENES PASS') { Write-Warning "Some models will look new to the update:`n$steady" } else { ($steady -split "`n" | Select-String 'STEADY_SCENES').Line }
$exe = Join-Path $dist 'DOMINION.exe'
if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe -Force }
& $godot --headless --path $project --export-release 'Windows Desktop' $exe
if (-not (Test-Path -LiteralPath $exe)) { throw 'The Godot export did not produce dist\DOMINION.exe' }
# Older installers are removed.
Get-ChildItem -LiteralPath $dist -Filter 'DOMINION-*.exe' | Remove-Item -Force
$label = (Select-String -Path (Join-Path $project 'project.godot') -Pattern '^config/version_label="(.*)"' -ErrorAction SilentlyContinue).Matches | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 1

# The launcher, and the update files: the game cut into pieces, of which a player downloads only the new ones.
$launcher = Join-Path $native 'launcher'
$tools = Join-Path $repo 'build\launcher'
foreach ($part in 'app', 'pack') {
    & dotnet build (Join-Path $launcher $part) -c Release -o (Join-Path $tools $part) --nologo -v quiet
    if ($LASTEXITCODE -ne 0) { throw "The launcher ($part) could not be built ($LASTEXITCODE)" }
}
$launcherExe = Join-Path $dist 'DOMINION-Launcher.exe'
Copy-Item -LiteralPath (Join-Path $tools 'app\DOMINION-Launcher.exe') -Destination $launcherExe -Force
$launcherVersion = ((Get-Item -LiteralPath $launcherExe).VersionInfo.FileVersion -split '\.')[0..2] -join '.'
$updates = Join-Path $dist 'update'
if (Test-Path -LiteralPath $updates) { Remove-Item -LiteralPath $updates -Recurse -Force }
$commit = if (Test-Path -LiteralPath (Join-Path $repo '.git')) { (& git -C $repo rev-parse --short HEAD).Trim() } else { '-' }
$tag = "v$Version" + $(if ($label) { '-' + $label.ToLowerInvariant() } else { '' })
# The same files under the same names as the installer puts there (installer\dominion.iss).
$shipped = @("DOMINION.exe=$exe", "ALPHA-README.txt=$(Join-Path $native 'installer\ALPHA-README.txt')", "LICENSE.txt=$(Join-Path $repo 'LICENSE')",
    "THIRD-PARTY-NOTICES.txt=$(Join-Path $native 'installer\THIRD-PARTY-NOTICES.txt')")
$shipped += Get-ChildItem (Join-Path $project 'ui\fonts') -Filter '*-OFL.txt' | ForEach-Object { "licenses/$($_.Name)=$($_.FullName)" }
$labelled = if ($label) { $label } else { '-' }
& dotnet (Join-Path $tools 'pack\dominion-pack.dll') make (Join-Path $updates $tag) $Version $labelled $commit $launcherExe $launcherVersion @shipped
if ($LASTEXITCODE -ne 0) { throw "The update files were not made ($LASTEXITCODE)" }

& $iscc "/DAppVersion=$launcherVersion" "/DAppLabel=Launcher" /DLauncherOnly (Join-Path $native 'installer\dominion.iss')
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed for the launcher ($LASTEXITCODE)" }
& $iscc "/DAppVersion=$Version" "/DAppLabel=$label" (Join-Path $native 'installer\dominion.iss')
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed ($LASTEXITCODE)" }
& (Join-Path $native 'verify-release.ps1') -Directory $dist -ExpectedVersion $Version
Get-ChildItem -LiteralPath $dist -Filter 'DOMINION*.exe' | ForEach-Object { '{0}  {1:N0} MB' -f $_.Name, ($_.Length / 1MB) }
