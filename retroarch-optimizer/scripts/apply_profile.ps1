<#
.SYNOPSIS
    Apply an idempotent tuning profile to a RetroArch installation on Windows.

.DESCRIPTION
    Updates a small, explicit set of performance and quality keys in
    retroarch.cfg, manages run-ahead overrides for light cores, and enables
    the FinalBurn Neo recompiler core option. Writes only what differs from
    the target values. Never touches saves, states, ROM paths, or playlists.

.PARAMETER InstallDir
    Path to the RetroArch install directory (contains retroarch.cfg).

.PARAMETER Profile
    balance (default): 1-frame run-ahead for light cores, off globally and
                       for heavy cores.
    performance:       run-ahead off everywhere; best on weak or thermally
                       limited CPUs.
    latency:           1-frame run-ahead globally; best on capable CPUs.

.PARAMETER DryRun
    Print planned changes without writing any file.

.PARAMETER Backup
    Copy retroarch.cfg, config, playlists, saves, states, and cores into
    <InstallDir>\backup_<timestamp> before writing. Skipped on DryRun.

.PARAMETER Help
    Show usage text and exit.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -DryRun

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -Backup

.NOTES
    Exit codes: 0 success (including nothing to change), 2 invalid arguments
    or unexpected error.
#>
[CmdletBinding()]
param(
    [string]$InstallDir,
    [ValidateSet('balance', 'performance', 'latency')]
    [string]$Profile = 'balance',
    [switch]$DryRun,
    [switch]$Backup,
    [switch]$Help
)

$ErrorActionPreference = 'Stop'

function Show-Usage {
    @'
Usage:
  apply_profile.ps1 -InstallDir <path> [-Profile balance|performance|latency] [-DryRun] [-Backup]
  apply_profile.ps1 -Help

Profiles:
  balance      Default. Run-ahead off globally; 1-frame single-instance
               run-ahead for Snes9x, Genesis Plus GX, FCEUmm, Mesen.
  performance  Run-ahead off everywhere. Use on weak CPUs, low-core-count
               laptops, or Saturn/Dreamcast/MAME heavy workloads.
  latency      1-frame single-instance run-ahead globally and for the four
               light cores. Use on fast CPUs.

Common keys always set:
  video_driver=d3d11, video_vsync=true, video_hard_sync=false,
  video_threaded=true, video_fullscreen_x=0, video_fullscreen_y=0,
  video_smooth=false, video_scale_integer=true, audio_latency=48,
  fastforward_ratio=4.000000, savestate_file_compression=false,
  network_on_demand_thumbnails=false, input_overlay_enable=false,
  input_overlay_enable_autopreferred=false, log_to_file=false

Also:
  config\FinalBurn Neo\FinalBurn Neo.opt -> fbneo-recompiler-framework="enabled"
  config\<Core>\<Core>.cfg -> run-ahead keys for the four light cores

Options:
  -DryRun  Show planned changes; write nothing.
  -Backup  Copy cfg/config/playlists/saves/states/cores to backup_<timestamp> first.
  -Help    Show this text.

Exit codes: 0 ok, 2 invalid input or error.
Close RetroArch before applying changes.
'@ | Write-Output
}

if ($Help) { Show-Usage; exit 0 }
if (-not $InstallDir) {
    [Console]::Error.WriteLine('ERROR: -InstallDir is required. Use -Help for usage.')
    exit 2
}
if (-not (Test-Path -LiteralPath $InstallDir -PathType Container)) {
    [Console]::Error.WriteLine("ERROR: InstallDir not found: $InstallDir")
    exit 2
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$changes = New-Object System.Collections.ArrayList
$warnings = New-Object System.Collections.ArrayList

function Set-KeyInText {
    param([string]$Text, [string]$Key, [string]$Value)
    $pattern = '(?m)^' + [regex]::Escape($Key) + '[ \t]*=[ \t]*"(.*)"[ \t]*(\r?)$'
    $rx = New-Object System.Text.RegularExpressions.Regex($pattern)
    $m = $rx.Match($Text)
    $newLine = $Key + ' = "' + $Value + '"'
    if ($m.Success) {
        $old = $m.Groups[1].Value
        if ($old -eq $Value) {
            return [pscustomobject]@{ Text = $Text; Old = $Value; New = $Value }
        }
        $out = $Text.Substring(0, $m.Index) + $newLine + $m.Groups[2].Value + $Text.Substring($m.Index + $m.Length)
        return [pscustomobject]@{ Text = $out; Old = $old; New = $Value }
    }
    $nl = "`n"
    if ($Text.Contains("`r`n")) { $nl = "`r`n" }
    $trimmed = $Text
    if ($trimmed.Length -gt 0 -and -not $trimmed.EndsWith("`n")) { $trimmed += $nl }
    $out = $trimmed + $newLine + $nl
    return [pscustomobject]@{ Text = $out; Old = '(absent)'; New = $Value }
}

try {
    $root = (Resolve-Path -LiteralPath $InstallDir).Path.TrimEnd('\')
    $cfgPath = Join-Path $root 'retroarch.cfg'
    if (-not (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
        [Console]::Error.WriteLine("ERROR: retroarch.cfg not found in $root")
        exit 2
    }

    # Target values
    $cfgTargets = [ordered]@{
        'video_driver'                          = 'd3d11'
        'video_vsync'                           = 'true'
        'video_hard_sync'                       = 'false'
        'video_threaded'                        = 'true'
        'video_fullscreen_x'                    = '0'
        'video_fullscreen_y'                    = '0'
        'video_smooth'                          = 'false'
        'video_scale_integer'                   = 'true'
        'audio_latency'                         = '48'
        'fastforward_ratio'                     = '4.000000'
        'savestate_file_compression'            = 'false'
        'network_on_demand_thumbnails'          = 'false'
        'input_overlay_enable'                  = 'false'
        'input_overlay_enable_autopreferred'    = 'false'
        'log_to_file'                           = 'false'
    }
    switch ($Profile) {
        'balance' {
            $cfgTargets['run_ahead_enabled'] = 'false'
            $cfgTargets['run_ahead_frames'] = '1'
            $cfgTargets['run_ahead_secondary_instance'] = 'false'
            $coreRunAheadEnabled = 'true'
        }
        'performance' {
            $cfgTargets['run_ahead_enabled'] = 'false'
            $cfgTargets['run_ahead_frames'] = '1'
            $cfgTargets['run_ahead_secondary_instance'] = 'false'
            $coreRunAheadEnabled = 'false'
        }
        'latency' {
            $cfgTargets['run_ahead_enabled'] = 'true'
            $cfgTargets['run_ahead_frames'] = '1'
            $cfgTargets['run_ahead_secondary_instance'] = 'false'
            $coreRunAheadEnabled = 'true'
        }
    }

    # Build new cfg text and record changes
    $cfgText = [IO.File]::ReadAllText($cfgPath)
    $newCfgText = $cfgText
    foreach ($key in $cfgTargets.Keys) {
        $res = Set-KeyInText -Text $newCfgText -Key $key -Value $cfgTargets[$key]
        $newCfgText = $res.Text
        if ($res.Old -ne $res.New) {
            [void]$changes.Add([ordered]@{ file = 'retroarch.cfg'; key = $key; old = $res.Old; new = $res.New })
        }
    }

    # Per-core run-ahead overrides for light cores
    $lightCores = @('Snes9x', 'Genesis Plus GX', 'FCEUmm', 'Mesen')
    $overrideTargets = [ordered]@{
        'run_ahead_enabled'             = $coreRunAheadEnabled
        'run_ahead_frames'              = '1'
        'run_ahead_hide_warnings'       = 'false'
        'run_ahead_secondary_instance'  = 'false'
    }
    $overrideFiles = @()
    foreach ($core in $lightCores) {
        $rel = 'config\' + $core + '\' + $core + '.cfg'
        $full = Join-Path $root $rel
        $text = ''
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $text = [IO.File]::ReadAllText($full)
        }
        $orig = $text
        foreach ($key in $overrideTargets.Keys) {
            $res = Set-KeyInText -Text $text -Key $key -Value $overrideTargets[$key]
            $text = $res.Text
            if ($res.Old -ne $res.New) {
                [void]$changes.Add([ordered]@{ file = $rel; key = $key; old = $res.Old; new = $res.New })
            }
        }
        if ($text -ne $orig -or -not (Test-Path -LiteralPath $full -PathType Leaf)) {
            $overrideFiles += [pscustomobject]@{ Path = $full; Text = $text; Existed = (Test-Path -LiteralPath $full -PathType Leaf) }
        }
    }

    # FinalBurn Neo recompiler core option
    $fbneoRel = 'config\FinalBurn Neo\FinalBurn Neo.opt'
    $fbneoFull = Join-Path $root $fbneoRel
    $fbneoWrite = $false
    $fbneoText = $null
    if (Test-Path -LiteralPath $fbneoFull -PathType Leaf) {
        $fbneoText = [IO.File]::ReadAllText($fbneoFull)
        $res = Set-KeyInText -Text $fbneoText -Key 'fbneo-recompiler-framework' -Value 'enabled'
        if ($res.Old -ne $res.New) {
            [void]$changes.Add([ordered]@{ file = $fbneoRel; key = 'fbneo-recompiler-framework'; old = $res.Old; new = $res.New })
            $fbneoText = $res.Text
            $fbneoWrite = $true
        }
    } else {
        [void]$warnings.Add("Core option file not found (skipped): $fbneoRel")
    }

    # Report planned changes
    Write-Output ("RetroArch install : $root")
    Write-Output ("Profile           : $Profile")
    Write-Output ("Mode              : " + $(if ($DryRun) { 'DRY RUN (no files written)' } else { 'APPLY' }))
    Write-Output ''
    if ($changes.Count -eq 0) {
        Write-Output 'Changes: none (already at target values)'
    } else {
        Write-Output ("Changes ({0}):" -f $changes.Count)
        foreach ($c in $changes) {
            Write-Output ("  {0} : {1} : {2} -> {3}" -f $c['file'], $c['key'], $c['old'], $c['new'])
        }
    }
    foreach ($w in $warnings) { Write-Output ("WARNING: " + $w) }
    Write-Output ''

    if ($DryRun) {
        if ($Backup) { Write-Output 'Backup: skipped on DryRun' }
        Write-Output 'Dry run complete; nothing written.'
        exit 0
    }

    $backupPath = $null
    if ($Backup) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backupPath = Join-Path $root ("backup_" + $stamp)
        New-Item -ItemType Directory -Path $backupPath -Force | Out-Null
        $toCopy = @('retroarch.cfg', 'config', 'playlists', 'saves', 'states', 'cores')
        foreach ($item in $toCopy) {
            $src = Join-Path $root $item
            if (Test-Path -LiteralPath $src) {
                Copy-Item -LiteralPath $src -Destination (Join-Path $backupPath $item) -Recurse -Force
            }
        }
        Write-Output ("Backup created: $backupPath")
    }

    if ($changes.Count -gt 0) {
        if ($newCfgText -ne $cfgText) {
            [IO.File]::WriteAllText($cfgPath, $newCfgText, $utf8NoBom)
        }
        foreach ($of in $overrideFiles) {
            if ($of.Text -ne $null) {
                $dir = Split-Path -Parent $of.Path
                if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                $current = ''
                if ($of.Existed) { $current = [IO.File]::ReadAllText($of.Path) }
                if ($of.Text -ne $current) { [IO.File]::WriteAllText($of.Path, $of.Text, $utf8NoBom) }
            }
        }
        if ($fbneoWrite -and $fbneoText -ne $null) {
            [IO.File]::WriteAllText($fbneoFull, $fbneoText, $utf8NoBom)
        }
        Write-Output 'Profile applied.'
    } else {
        Write-Output 'Nothing to write.'
    }
    Write-Output 'Close RetroArch before launch; reopen and verify the keys with audit_retroarch.ps1.'
    exit 0
}
catch {
    [Console]::Error.WriteLine("ERROR: " + $_.Exception.Message)
    exit 2
}
