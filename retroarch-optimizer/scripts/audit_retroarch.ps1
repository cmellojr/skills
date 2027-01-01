<#
.SYNOPSIS
    Read-only inventory and health audit for a RetroArch installation (Windows).

.DESCRIPTION
    Inspects an existing RetroArch directory without changing any file:
    version, hardware summary, critical config keys, installed cores,
    per-core overrides, core option highlights, overlays, and playlists.
    Emits a human-readable summary or JSON with -Json.

.PARAMETER InstallDir
    Path to the RetroArch install directory (contains retroarch.exe).

.PARAMETER Json
    Emit a single JSON document to stdout instead of the summary.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64"

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64" -Json

.NOTES
    Exit codes: 0 success, 2 invalid install directory or unexpected error.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InstallDir,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

function Fail {
    param([string]$Message, [int]$Code = 2)
    [Console]::Error.WriteLine("ERROR: $Message")
    exit $Code
}

$root = $null
try {
    if (-not (Test-Path -LiteralPath $InstallDir -PathType Container)) {
        Fail "InstallDir not found: $InstallDir"
    }
    $root = (Resolve-Path -LiteralPath $InstallDir).Path.TrimEnd('\')
    $exe = Join-Path $root 'retroarch.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        Fail "retroarch.exe not found in $root"
    }

    # Version
    $version = ''
    try {
        $version = ((& $exe --version 2>&1 | ForEach-Object { "$_" }) -join ' ').Trim()
    } catch {
        $version = 'unavailable'
    }

    # Hardware (best effort; never fatal)
    $hardware = [ordered]@{}
    try {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        $hardware['cpu'] = ("$($cpu.Name)").Trim()
        $hardware['cores'] = [int]$cpu.NumberOfCores
        $hardware['threads'] = [int]$cpu.NumberOfLogicalProcessors
    } catch { }
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $hardware['os'] = ("$($os.Caption) $($os.Version)").Trim()
        $hardware['ramTotalGB'] = [math]::Round(($os.TotalVisibleMemorySize / 1MB), 1)
        $hardware['ramFreeGB'] = [math]::Round(($os.FreePhysicalMemory / 1MB), 1)
    } catch { }
    try {
        $hardware['gpus'] = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object { $_.Name })
    } catch { }

    # Config
    $cfgPath = Join-Path $root 'retroarch.cfg'
    $cfg = [ordered]@{}
    if (Test-Path -LiteralPath $cfgPath) {
        foreach ($line in [IO.File]::ReadAllLines($cfgPath)) {
            if ($line -match '^\s*([A-Za-z0-9_]+)\s*=\s*"(.*)"\s*$') {
                $cfg[$Matches[1]] = $Matches[2]
            }
        }
    }

    $keySubset = @(
        'video_driver', 'video_fullscreen', 'video_fullscreen_x', 'video_fullscreen_y',
        'video_windowed_fullscreen', 'video_vsync', 'video_hard_sync', 'video_threaded',
        'video_smooth', 'video_scale_integer', 'audio_driver', 'audio_latency',
        'audio_resampler', 'audio_resampler_quality', 'run_ahead_enabled', 'run_ahead_frames',
        'run_ahead_secondary_instance', 'fastforward_ratio', 'savestate_file_compression',
        'network_on_demand_thumbnails', 'input_overlay', 'input_overlay_enable',
        'input_overlay_enable_autopreferred', 'input_joypad_driver', 'video_layout_enable',
        'game_specific_options', 'log_to_file', 'menu_driver',
        'core_updater_buildbot_cores_url'
    )
    $keys = [ordered]@{}
    foreach ($k in $keySubset) {
        if ($cfg.Contains($k)) { $keys[$k] = $cfg[$k] } else { $keys[$k] = $null }
    }

    # Cores
    $coresDir = Join-Path $root 'cores'
    $cores = @()
    if (Test-Path -LiteralPath $coresDir) {
        $cores = @(Get-ChildItem -LiteralPath $coresDir -File -Filter '*_libretro.dll' -ErrorAction SilentlyContinue |
            Sort-Object Name | ForEach-Object {
                [ordered]@{
                    name = $_.BaseName
                    sizeMB = [math]::Round(($_.Length / 1MB), 1)
                    modified = $_.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
                }
            })
    }

    # Per-core setting overrides and .opt files
    $configDir = Join-Path $root 'config'
    $overrides = @()
    $coreOpts = @()
    if (Test-Path -LiteralPath $configDir) {
        $overrides = @(Get-ChildItem -LiteralPath $configDir -Recurse -File -Filter '*.cfg' -ErrorAction SilentlyContinue |
            ForEach-Object {
                $rel = $_.FullName.Substring($configDir.Length).TrimStart('\')
                $runAhead = $null
                try {
                    $match = Select-String -LiteralPath $_.FullName -Pattern '^run_ahead_enabled\s*=\s*"(.*)"' | Select-Object -First 1
                    if ($match) { $runAhead = $match.Matches[0].Groups[1].Value }
                } catch { }
                [ordered]@{ file = $rel; runAheadEnabled = $runAhead }
            })
        $coreOpts = @(Get-ChildItem -LiteralPath $configDir -Recurse -File -Filter '*.opt' -ErrorAction SilentlyContinue |
            ForEach-Object { $_.FullName.Substring($configDir.Length).TrimStart('\') })
    }

    # FB Neo recompiler highlight
    $fbneoRecompiler = $null
    $fbneoOpt = Join-Path $configDir 'FinalBurn Neo\FinalBurn Neo.opt'
    if (Test-Path -LiteralPath $fbneoOpt) {
        $m = Select-String -LiteralPath $fbneoOpt -Pattern '^fbneo-recompiler-framework\s*=\s*"(.*)"' | Select-Object -First 1
        if ($m) { $fbneoRecompiler = $m.Matches[0].Groups[1].Value } else { $fbneoRecompiler = 'not set (core default)' }
    }

    # Playlists (old root location and builtin location)
    $playlists = @()
    $playlistDirs = @((Join-Path $root 'playlists'), (Join-Path $root 'playlists\builtin'))
    foreach ($dir in $playlistDirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $dir -File -Filter '*.lpl' -ErrorAction SilentlyContinue) {
            $items = 0; $missingContent = 0; $missingCore = 0
            try {
                $doc = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $list = @($doc.items)
                $items = $list.Count
                foreach ($it in $list) {
                    $contentPath = ([string]$it.path -split '#', 2)[0]
                    if ($contentPath -and $contentPath -ne 'detect' -and -not (Test-Path -LiteralPath $contentPath)) { $missingContent++ }
                    if ($it.core_path -and $it.core_path -ne 'DETECT' -and -not (Test-Path -LiteralPath $it.core_path)) { $missingCore++ }
                }
            } catch { }
            $rel = $file.FullName.Substring($root.Length).TrimStart('\')
            $playlists += [ordered]@{
                file = $rel; items = $items; missingContent = $missingContent; missingCore = $missingCore
            }
        }
    }

    # Findings
    $findings = @()
    $vdriver = $keys['video_driver']
    $fx = $keys['video_fullscreen_x']; $fy = $keys['video_fullscreen_y']
    if ($vdriver -eq 'd3d11' -and (($fx -and $fx -ne '0') -or ($fy -and $fy -ne '0'))) {
        $findings += "video_fullscreen_x/y set ($fx x $fy) with d3d11: menu may render at that size and blur; set both to 0 or '0'."
    }
    if ($keys['input_overlay_enable'] -eq 'true' -or $keys['input_overlay_enable_autopreferred'] -eq 'true') {
        $findings += "Input overlay enabled (enable=$($keys['input_overlay_enable']) autopreferred=$($keys['input_overlay_enable_autopreferred'])): touch/gamepad overlays may appear on desktop."
    }
    if ($fbneoRecompiler -and $fbneoRecompiler -ne 'enabled' -and $fbneoRecompiler -ne 'not set (core default)') {
        $findings += "FinalBurn Neo recompiler is '$fbneoRecompiler': set fbneo-recompiler-framework to enabled for Neo Geo/CPS speed."
    }
    if ($keys['run_ahead_enabled'] -eq 'true' -and $keys['run_ahead_secondary_instance'] -eq 'true') {
        $findings += "run_ahead_secondary_instance is true: doubles core CPU and RAM; disable on low-power CPUs."
    }
    if ($keys['video_hard_sync'] -eq 'true' -and $keys['video_threaded'] -eq 'true') {
        $findings += "video_hard_sync=true conflicts with video_threaded=true; pick hard sync off or threaded off."
    }
    if ($keys['log_to_file'] -eq 'true') {
        $findings += "log_to_file=true: remember to disable after validation."
    }
    if ($keys['audio_resampler'] -eq 'nearest') {
        $findings += "audio_resampler=nearest: can alias on 32/44.1 kHz cores; sinc is safer."
    }
    $deadContent = 0
    $deadCores = 0
    foreach ($pl in $playlists) {
        $deadContent += [int]$pl['missingContent']
        $deadCores += [int]$pl['missingCore']
    }
    if ($deadContent -gt 0) {
        $findings += "Playlists/history reference $deadContent missing content path(s); usually storage offline or moved (not a performance issue)."
    }
    if ($deadCores -gt 0) {
        $findings += "Playlists reference $deadCores missing core path(s); repoint entries to a working core or remove them with user consent."
    }

    $report = [ordered]@{
        installDir = $root
        version = $version
        hardware = $hardware
        keys = $keys
        cores = $cores
        overrides = $overrides
        coreOptions = $coreOpts
        fbneoRecompiler = $fbneoRecompiler
        playlists = $playlists
        findings = $findings
    }

    if ($Json) {
        $report | ConvertTo-Json -Depth 8
        exit 0
    }

    Write-Output "RetroArch install : $root"
    Write-Output "Version           : $version"
    if ($hardware.Count -gt 0) {
        Write-Output ("Hardware          : {0} | cores/threads {1}/{2} | RAM {3} GB free of {4} GB" -f $hardware['cpu'], $hardware['cores'], $hardware['threads'], $hardware['ramFreeGB'], $hardware['ramTotalGB'])
        if ($hardware['gpus']) { Write-Output ("GPUs              : {0}" -f ($hardware['gpus'] -join '; ')) }
    }
    Write-Output ''
    Write-Output 'Key settings:'
    foreach ($k in @('video_driver', 'video_fullscreen_x', 'video_fullscreen_y', 'video_threaded', 'video_hard_sync', 'video_vsync', 'audio_driver', 'audio_latency', 'run_ahead_enabled', 'run_ahead_frames', 'run_ahead_secondary_instance', 'fastforward_ratio', 'savestate_file_compression', 'network_on_demand_thumbnails', 'input_overlay_enable', 'input_overlay_enable_autopreferred', 'log_to_file')) {
        Write-Output ("  {0,-34} = {1}" -f $k, $keys[$k])
    }
    Write-Output ("  FinalBurn Neo recompiler          = {0}" -f $fbneoRecompiler)
    Write-Output ''
    Write-Output ("Cores ({0}): {1}" -f $cores.Count, (($cores | ForEach-Object { "$($_['name']) ($($_['sizeMB']) MB)" }) -join ', '))
    if ($overrides.Count -gt 0) {
        Write-Output ("Per-core overrides ({0}): {1}" -f $overrides.Count, (($overrides | ForEach-Object { "$($_['file'])" }) -join ', '))
    }
    if ($playlists.Count -gt 0) {
        Write-Output 'Playlists:'
        foreach ($pl in $playlists) {
            Write-Output ("  {0} : {1} items, missing content={2}, missing core={3}" -f $pl['file'], $pl['items'], $pl['missingContent'], $pl['missingCore'])
        }
    }
    Write-Output ''
    if ($findings.Count -eq 0) {
        Write-Output 'Findings: none'
    } else {
        Write-Output 'Findings:'
        foreach ($f in $findings) { Write-Output ("  - " + $f) }
    }

    exit 0
}
catch {
    Fail ("Unexpected error: " + $_.Exception.Message)
}
