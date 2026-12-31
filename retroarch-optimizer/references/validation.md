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

Use a temporary copy of the config whose `savefile_directory` points at a
temp folder, load a core explicitly, and use a copy of the ROM with a unique
basename so any derived save file cannot collide with the real one.

```powershell
$tmp = Join-Path $env:TEMP "ra_smoke"
New-Item -ItemType Directory -Path (Join-Path $tmp "saves") -Force | Out-Null
$testCfg = Join-Path $ra "_smoke.cfg"
$saveDir = (Join-Path $tmp "saves").Replace('\', '/')
(Get-Content -LiteralPath (Join-Path $ra "retroarch.cfg") -Encoding UTF8) `
  -replace '^savefile_directory = ".*"$', "savefile_directory = `"$saveDir`"" |
  Set-Content -LiteralPath $testCfg -Encoding UTF8
Copy-Item -LiteralPath "<path-to-test-rom>" -Destination (Join-Path $tmp "_smoke_rom.smc") -Force
$p = Start-Process -FilePath (Join-Path $ra "retroarch.exe") `
  -ArgumentList "-c `"$testCfg`" -L `"$ra\cores\snes9x_libretro.dll`" `"$(Join-Path $tmp '_smoke_rom.smc')`"" `
  -WorkingDirectory $ra -PassThru
Start-Sleep -Seconds 12
# capture a screenshot here if the user needs visual proof
taskkill /PID $p.Id
Start-Sleep -Seconds 5
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
```

Expected evidence:

- Process stays alive for the full wait and does not exit on its own.
- A new save appears under the temp `saves` folder (for example
  `_smoke_rom.srm`), proving the core ran.
- `playlists\logs\<Core>\<rom>.lrtl` (runtime log, when enabled) or the
  history entry shows the session.
- Real `saves\` files keep their original timestamps.

Cleanup after the smoke test:

```powershell
Remove-Item -LiteralPath (Join-Path $ra "_smoke.cfg") -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $ra "saves\_smoke_rom.srm") -Force -ErrorAction SilentlyContinue
```

If a real save was modified anyway, restore that file from the backup taken
in workflow step 2 and re-check its timestamp.

## 4. Restore logging and confirm final state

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
Rollback: <install>\backup_<timestamp>\
```
