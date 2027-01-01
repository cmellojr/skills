# Validation

Collect evidence before and after tuning. Nothing is "done" until the log,
the screen, and one in-game smoke test agree. Replace `$ra` with the RetroArch
install directory (for example `C:\RetroArch-Win64`).

## 1. Verify keys and inventory (always, read-only)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir $ra -Json
```

Expected: exit `0`; the `findings` list is empty or only shows items the user
accepted (for example cloud-synced ROMs).

## 2. Validate the menu, video driver, and audio (GUI run)

RetroArch must be closed while editing files. Enable logging temporarily:

```powershell
$cfg = Join-Path $ra "retroarch.cfg"
(Get-Content -LiteralPath $cfg -Encoding UTF8) -replace '^log_to_file = ".*"$', 'log_to_file = "true"' |
  Set-Content -LiteralPath $cfg -Encoding UTF8
```

Launch into the menu, capture the desktop, and close gracefully:

```powershell
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$p = Start-Process -FilePath (Join-Path $ra "retroarch.exe") -ArgumentList "--verbose --menu" -WorkingDirectory $ra -PassThru
Start-Sleep -Seconds 10
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$bmp.Save((Join-Path $env:TEMP "ra_menu.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
taskkill /PID $p.Id            # no /F: graceful close flushes cfg and log
Start-Sleep -Seconds 5
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
```

Inspect the PNG (open it or pass it to the image reader) for crisp menu text
and icons. Then check `logs\retroarch.log` for:

| Evidence | Expected line |
|---|---|
| Version | `RetroArch <version> (...)` |
| Video driver | `[D3D11] Device created (Feature Level: 11.0)` |
| GPU in use | `[D3D11] Using GPU index 0` plus the adapter name |
| Audio latency | `[XAudio2] Requesting 48 ms latency, using 48 ms latency` |
| Frame pacing | `Threaded video stats: Frames pushed: N, Frames dropped: 0` |

Notes:

- `log_to_file` only emitted a file when launched with `--verbose`.
- A non-verbose launch may leave `logs\` empty; do not treat that as failure.
- Compare the client rectangle with the desktop resolution to confirm native
  fullscreen (`GetClientRect` on `MainWindowHandle`).

## 3. Isolated in-game smoke test (never touch real saves)

Snapshot the real state before testing, then use a temporary config that
redirects `savefile_directory`, `savestate_directory`, and `playlist_directory`
to temp folders. Load a core explicitly and use a copy of the ROM with a unique
basename so any derived file cannot collide with the real one.

```powershell
$tmp = Join-Path $env:TEMP "ra_smoke"
foreach ($d in 'saves','states','playlists') {
  New-Item -ItemType Directory -Path (Join-Path $tmp $d) -Force | Out-Null
}
$snap = {
  param($root)
  Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
    Sort-Object FullName |
    ForEach-Object { '{0}|{1}|{2}' -f $_.FullName.Substring($root.Length), $_.Length, $_.LastWriteTimeUtc.Ticks }
}
$before = @{
  saves = & $snap (Join-Path $ra "saves")
  states = & $snap (Join-Path $ra "states")
  playlists = & $snap (Join-Path $ra "playlists")
  config = & $snap (Join-Path $ra "config")
}
$testCfg = Join-Path $ra "_smoke.cfg"
$saveDir = (Join-Path $tmp "saves").Replace('\', '/')
$stateDir = (Join-Path $tmp "states").Replace('\', '/')
$playlistDir = (Join-Path $tmp "playlists").Replace('\', '/')
(Get-Content -LiteralPath (Join-Path $ra "retroarch.cfg") -Encoding UTF8) `
  -replace '^savefile_directory = ".*"$', "savefile_directory = `"$saveDir`"" `
  -replace '^savestate_directory = ".*"$', "savestate_directory = `"$stateDir`"" `
  -replace '^playlist_directory = ".*"$', "playlist_directory = `"$playlistDir`"" |
  Set-Content -LiteralPath $testCfg -Encoding UTF8
Copy-Item -LiteralPath "<path-to-test-rom>" -Destination (Join-Path $tmp "_smoke_rom.smc") -Force
$p = Start-Process -FilePath (Join-Path $ra "retroarch.exe") `
  -ArgumentList "-c `"$testCfg`" -L `"$ra\cores\snes9x_libretro.dll`" `"$(Join-Path $tmp '_smoke_rom.smc')`"" `
  -WorkingDirectory $ra -PassThru
# 12 s is enough for SNES; allow ~20 s for 32X and ~60 s for blueMSX disks.
Start-Sleep -Seconds 12
# capture a screenshot here if the user needs visual proof
taskkill /PID $p.Id
Start-Sleep -Seconds 5
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
$after = @{
  saves = & $snap (Join-Path $ra "saves")
  states = & $snap (Join-Path $ra "states")
  playlists = & $snap (Join-Path $ra "playlists")
  config = & $snap (Join-Path $ra "config")
}
foreach ($k in $before.Keys) {
  if (Compare-Object -ReferenceObject @($before[$k]) -DifferenceObject @($after[$k])) { "CHANGED: $k" }
}
```

Expected evidence:

- Process stays alive for the full wait and does not exit on its own; a blank
  first frame is not failure if the game appears after the core's boot delay.
- A new save appears under the temp `saves` folder (for example
  `_smoke_rom.srm`), proving the core ran.
- The temp `playlists\logs\<Core>\<rom>.lrtl` (runtime log, when enabled) or
  temp history entry shows the session.
- The post-check prints no `CHANGED:` lines: real `saves\`, `states\`,
  `playlists\`, and `config\` keep their original file list, sizes, and
  timestamps. Core option `.opt` files can be rewritten under `config\<Core>\`
  even when `core_options_path` points elsewhere.
- For controller or remap changes, the log shows `[Input] Found joypad driver`,
  `[Autoconf]`, and `[Remap] Core-specific remap found`, with no
  `Unknown device type`.

Per-game core option checks: confirm `game_specific_options = "true"`, create
`config\<Core>\<content-basename>.opt` (copy the core `.opt` and change one
key), launch that exact content basename, and verify the option takes effect.
Use `-Json` audit output to confirm the `.opt` appears under `coreOptions`.

Cleanup after the smoke test:

```powershell
Remove-Item -LiteralPath (Join-Path $ra "_smoke.cfg") -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $ra "saves\_smoke_rom.srm") -Force -ErrorAction SilentlyContinue
```

If `CHANGED:` appears, restore the affected trees (including `config\`) from
the backup taken in workflow step 2 and re-check before retrying. Real
`playlists\`, remap files, and core option `.opt` files can be rewritten on
graceful exit even when save paths are redirected.

## 4. Validate playlists (`zip#member` paths)

For each `.lpl`, split content paths at `#` before testing existence; test
`core_path` separately so entries pointing at removed or quarantined cores are
counted:

```powershell
$badContent = 0; $badCore = 0
Get-ChildItem -LiteralPath (Join-Path $ra "playlists") -Recurse -File -Filter '*.lpl' |
  ForEach-Object {
    foreach ($it in @((Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).items)) {
      $p = ([string]$it.path -split '#', 2)[0]
      if ($p -and $p -ne 'detect' -and -not (Test-Path -LiteralPath $p)) { $badContent++ }
      if ($it.core_path -and $it.core_path -ne 'DETECT' -and -not (Test-Path -LiteralPath $it.core_path)) { $badCore++ }
    }
  }
"missingContent=$badContent missingCore=$badCore"
```

Expected: `missingContent=0 missingCore=0` (or only entries the user accepted).
`audit_retroarch.ps1 -Json` reports the same counts per playlist.

## 5. Restore logging and confirm final state

```powershell
$cfg = Join-Path $ra "retroarch.cfg"
(Get-Content -LiteralPath $cfg -Encoding UTF8) -replace '^log_to_file = ".*"$', 'log_to_file = "false"' |
  Set-Content -LiteralPath $cfg -Encoding UTF8
Remove-Item -LiteralPath (Join-Path $ra "logs\retroarch.log") -Force -ErrorAction SilentlyContinue
```

Re-run `audit_retroarch.ps1 -Json` and confirm the target keys hold their
values after a graceful exit (RetroArch rewrites the cfg on close).

## Report template

```text
RetroArch <version> at <install dir>
Changed: <key> <old> -> <new>; <core option> <old> -> <new>
Validated: D3D11 on <GPU>; audio 48 ms; Frames dropped: 0; menu text crisp; <core> smoke test OK
Playlists: <n> entries; missing content=0; missing core=0
Rollback: <install>\backup_<timestamp>\
```
