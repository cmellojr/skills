# RetroArch Optimizer

A skill for diagnosing and optimizing RetroArch on Windows with a backup-first,
evidence-based workflow. Covers video/audio drivers, frame pacing, run-ahead,
display sharpness, core options, BIOS/core compatibility, controller input and
remaps, input overlays, and validation.

## Install

```bash
npx skills add cmellojr/skills --skill retroarch-optimizer -y
```

Or copy this folder into your agent's skills directory.

## What it does

- **Read-only audit** of version, hardware, key config values, cores,
  per-core overrides, core options, overlays, and playlist health (including
  `zip#member` content paths and missing core references).
- **Idempotent profiles** applied by a script that writes only differing keys:
  - `balance` (default): 1-frame single-instance run-ahead for light cores,
    off globally and for heavy cores.
  - `performance`: run-ahead off everywhere; best for weak or thermally
    limited CPUs.
  - `latency`: 1-frame single-instance run-ahead globally; best on fast CPUs.
- **Targeted fixes**: FinalBurn Neo recompiler enabled, `video_fullscreen_x/y`
  reset to native to fix blurry menus under D3D11, touch overlays disabled on
  desktop, DirectInput controller detection, and FBNeo per-port device remaps.
- **Core/BIOS triage**: missing boot ROM diagnostics, slow-boot waits (blueMSX
  disks, 32X), per-game `.opt` machine overrides, and quarantine/fallback for
  cores that crash on every launch.
- **Validation loop**: log lines, desktop screenshot, playlist validation, and
  an isolated smoke test that redirects saves/states/playlists, snapshots
  `config\`, waits for slow boots, and verifies real data is unchanged.

## Scripts

```powershell
# Read-only audit
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64"
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64" -Json

# Preview and apply a profile
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -Backup
```

Both scripts are non-interactive and print human-readable output; the audit
supports `-Json`. Exit code `0` means success, `2` means invalid input or
runtime error. `apply_profile.ps1 -Help` prints usage.

RetroArch must be closed while applying changes: it rewrites `retroarch.cfg`
on graceful exit.

## References

- `references/index.md` - when to open each reference.
- `references/config-tuning.md` - tuning matrix, profiles, per-core overrides,
  core options.
- `references/input-controllers.md` - joypad drivers, autoconfig, per-port
  device types, remap files, Neo Geo layouts.
- `references/troubleshooting.md` - symptom to cause to fix playbook.
- `references/validation.md` - evidence collection and smoke-test procedure.

## Requirements

- Windows 10/11 with PowerShell 5.1+.
- RetroArch portable or installed (libretro).

## License

Apache-2.0. See the repository `LICENSE`.
