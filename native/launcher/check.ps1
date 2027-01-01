# Checks the built launcher on Windows with small made-up versions, against GitHub's real list of
# versions, and as a window: it opens, updates by itself, replaces itself with a newer launcher, and
# has its picture taken in each state. Needs build\launcher\{app,pack} (see launcher.yml).
param([string]$Out = 'pictures')
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$tools = Join-Path $repo 'build\launcher'
$exe = Join-Path $tools 'app\DOMINION-Launcher.exe'
$pack = Join-Path $tools 'pack\dominion-pack.dll'
$work = Join-Path ([IO.Path]::GetTempPath()) ('launcher-check-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $Out, $work | Out-Null
$Out = (Resolve-Path $Out).Path
$right = 0
function Good($what) { $script:right++; Write-Host "  ok    $what" }
function Must($ok, $what) { if (-not $ok) { throw "FAIL: $what" }; Good $what }
function Run($file, [string[]]$with, $seconds = 60) {
    $p = Start-Process $file -ArgumentList $with -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit($seconds * 1000)) { $p.Kill(); throw "$with did not end" }
    $p.ExitCode
}
function Wait-For([scriptblock]$what, $name, $seconds = 40) {
    for ($i = 0; $i -lt $seconds * 5; $i++) { if (& $what) { Good $name; return }; Start-Sleep -Milliseconds 200 }
    throw "FAIL: $name"
}

# A stand-in for the game: a program that carries a version, and stays open for some seconds.
function Game($version, $seed) {
    $cs = Join-Path $work 'game.cs'
    "[assembly: System.Reflection.AssemblyFileVersion(`"$version.0`")] class G { static void Main() { System.Threading.Thread.Sleep(4000); } }" | Set-Content $cs
    $to = Join-Path $work "game-$version.exe"
    & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe "/out:$to" $cs
    if ($LASTEXITCODE -ne 0) { throw 'The stand-in game was not built.' }
    $noise = New-Object byte[] 6MB; (New-Object Random 5).NextBytes($noise)
    $new = New-Object byte[] 200KB; (New-Object Random $seed).NextBytes($new)
    $f = [IO.File]::Open($to, 'Append'); $f.Write($noise, 0, $noise.Length); $f.Write($new, 0, $new.Length); $f.Close()
    $to
}
function Release($tag, $version, $game, $launcher, $launcherVersion) {
    $d = Join-Path $work "source\$tag"
    & dotnet $pack make $d $version ALPHA abc $launcher $launcherVersion "DOMINION.exe=$game" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'The update files were not made.' }
    Copy-Item $launcher (Join-Path $d 'DOMINION-Launcher.exe')
    "### What is new`n- **Version $version** for the check" | Set-Content (Join-Path $d 'notes.md')
}

try {
    $mine = ((Get-Item $exe).VersionInfo.FileVersion -split '\.')[0..2] -join '.'
    $one = Game '1.0.0' 1; $two = Game '1.1.0' 2; $three = Game '1.2.0' 3
    $game = Join-Path $work 'game'; New-Item -ItemType Directory $game | Out-Null
    $source = Join-Path $work 'source'
    $mineExe = Join-Path $game 'DOMINION-Launcher.exe'; Copy-Item $exe $mineExe
    $common = @('--dir', $game, '--source', $source)
    function Same($file) { (Test-Path "$game\DOMINION.exe") -and (Get-FileHash "$game\DOMINION.exe").Hash -eq (Get-FileHash $file).Hash }

    Release 'v1.0.0-alpha' '1.0.0' $one $exe $mine
    $code = Run $mineExe ($common + '--do', 'update')
    Must ($code -eq 0 -and (Same $one)) 'the launcher installs the game'

    # The window by itself: it finds 1.1.0 and updates without a click.
    Release 'v1.1.0-alpha' '1.1.0' $two $exe $mine
    $w = Start-Process $mineExe -ArgumentList $common -PassThru
    Wait-For { try { Same $two } catch { $false } } 'the open launcher updates the game by itself'
    Wait-For { $w.Refresh(); $w.MainWindowHandle -ne 0 } 'and its window stands open'
    Must (-not $w.HasExited) 'and does not close'
    # A second start only brings the first to the front.
    $code = Run $mineExe $common 15
    Must ($code -eq 0 -and -not $w.HasExited) 'a second start does not open a second launcher'
    $null = $w.CloseMainWindow(); Must ($w.WaitForExit(10000)) 'it closes when asked'

    # An update is out: no way to play before it is installed.
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    function Buttons($process) {
        $process.Refresh(); if ($process.MainWindowHandle -eq 0) { return @() }
        $root = [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
        $kind = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
        @($root.FindAll('Descendants', $kind) | ForEach-Object { [pscustomobject]@{ Name = $_.Current.Name; On = $_.Current.IsEnabled; It = $_ } })
    }
    function Has($process, $name) { [bool](Buttons $process | Where-Object { $_.Name -eq $name -and $_.On }) }
    function CanPlay($process) { [bool](Buttons $process | Where-Object { $_.Name -like 'PLAY*' -and $_.On }) }
    function Shut($process) { $null = $process.CloseMainWindow(); if (-not $process.WaitForExit(10000)) { throw 'The launcher did not close.' } }
    $set = "$game\.launcher\settings.json"
    '{"updateByItself":false,"stayOpen":false,"tests":false}' | Set-Content $set -Encoding ascii
    $early = Game '1.1.5' 7
    Release 'v1.1.5-alpha' '1.1.5' $early $exe $mine
    $w = Start-Process $mineExe -ArgumentList $common -PassThru
    Wait-For { Has $w 'UPDATE' } 'an update that waits for a click shows UPDATE'
    Buttons $w | ForEach-Object { Write-Host "        button '$($_.Name)' on: $($_.On) hidden: $($_.It.Current.IsOffscreen)" }
    Must (-not (CanPlay $w)) 'and the game cannot be started before it'
    (Buttons $w | Where-Object Name -eq 'UPDATE').It.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    Wait-For { Has $w 'PLAY' } 'after the update the game can be played'
    Must (Same $early) 'and it is the new one'
    Shut $w
    # The update cannot be fetched: still no way around it. (Its list is damaged.)
    Release 'v1.1.6-alpha' '1.1.6' $two $exe $mine
    [IO.File]::WriteAllBytes("$source\v1.1.6-alpha\update.index", (New-Object byte[] 100))
    $w = Start-Process $mineExe -ArgumentList $common -PassThru
    Wait-For { Has $w 'TRY AGAIN' } 'an update that cannot be fetched says so'
    Must (-not (CanPlay $w)) 'and the game cannot be started either'
    Shut $w
    Remove-Item "$source\v1.1.6-alpha" -Recurse
    # No connection at all: nobody can know of an update, so the game can be played.
    $w = Start-Process $mineExe -ArgumentList '--dir', $game, '--source', (Join-Path $work 'nowhere') -PassThru
    Wait-For { Has $w 'PLAY' } 'without a connection the installed game can be played'
    Shut $w
    Remove-Item $set

    # The game is open: the file is not touched, and the launcher does not start an update.
    Release 'v1.2.0-alpha' '1.2.0' $three $exe $mine
    $g = Start-Process "$game\DOMINION.exe" -PassThru
    $code = Run $mineExe ($common + '--do', 'update')
    Must ($code -ne 0 -and (Same $early)) 'an open game is not replaced'
    $g.WaitForExit()
    $code = Run $mineExe ($common + '--do', 'update')
    Must ($code -eq 0 -and (Same $three)) 'once it is closed, it is'

    # A newer launcher: this one replaces itself and the new one opens. (The same program built with a higher number.)
    & dotnet build (Join-Path $PSScriptRoot 'app') -c Release -o (Join-Path $work 'next') --nologo -v quiet -p:Version=99.0.0 "-p:IntermediateOutputPath=$work\obj\"
    if ($LASTEXITCODE -ne 0) { throw 'The next launcher was not built.' }
    Release 'v1.3.0-alpha' '1.3.0' (Game '1.3.0' 4) (Join-Path $work 'next\DOMINION-Launcher.exe') '99.0.0'
    $w = Start-Process $mineExe -ArgumentList $common -PassThru
    Wait-For { $w.HasExited -and (Get-Item $mineExe).VersionInfo.FileVersion -like '99.*' } 'the launcher replaces itself with a newer one'
    Wait-For { try { Same (Join-Path $work 'game-1.3.0.exe') } catch { $false } } 'and the new one goes on to update the game'
    Get-Process DOMINION-Launcher -ErrorAction SilentlyContinue | ForEach-Object { $null = $_.CloseMainWindow(); $null = $_.WaitForExit(10000) }

    # The real list of versions on GitHub, and pictures with its news.
    $pic = Join-Path $work 'pictures'; New-Item -ItemType Directory "$pic\.launcher" | Out-Null
    gh api "repos/amithey/dominion/releases?per_page=30" | Set-Content "$pic\.launcher\releases.json" -Encoding utf8
    foreach ($state in 'ready', 'update', 'install', 'work', 'failed', 'settings') {
        $code = Run $exe @('--dir', $pic, '--shot', (Join-Path $Out "$state.png"), '--state', $state)
        if (Test-Path "$pic\.launcher\launcher.log") { Get-Content "$pic\.launcher\launcher.log" }
        Must ($code -eq 0 -and (Get-Item (Join-Path $Out "$state.png")).Length -gt 5KB) "picture: $state"
    }
    Remove-Item "$pic\.launcher\releases.json"
    $code = Run $exe @('--dir', $pic, '--do', 'check', '--log', "$work\real.log")
    Get-Content "$work\real.log"
    Must ($code -in 0, 3 -and (Test-Path "$pic\.launcher\releases.json")) "GitHub's own list is read without a sign-in"
    "LAUNCHER_WINDOW PASS: $right right"
} catch {
    Get-ChildItem $work -Recurse -Force -Filter launcher.log | ForEach-Object { Get-Content $_.FullName }
    throw
} finally {
    Get-Process DOMINION-Launcher -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$work*" } | Stop-Process -Force
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
