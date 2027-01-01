---
name: retroarch-optimizer
description: >
  Diagnoses and optimizes RetroArch on Windows: video/audio drivers, frame
  pacing, run-ahead, sharpness, core options, input/remaps, overlays, and
  BIOS/core compatibility. Uses a backup-first workflow, per-profile tuning,
  targeted core fixes, and log/screenshot/smoke-test validation. Activate for
  performance or image quality, blurry menus, lag, stutter, controller/button
  issues, desktop touch overlays, missing BIOS, blank/slow boots, broken
  cores/playlists, or stale cores; também ao otimizar RetroArch e emulação lenta.
license: Apache-2.0
metadata:
  category: media
  tags: "retroarch, emulation, performance, configuration, input, bios, validation"
  author: Carlos Mello Jr (cmellojr@gmail.com)
  version: "1.1.0"
  canonical: https://github.com/cmellojr/skills/tree/main/retroarch-optimizer/
compatibility: Windows 10/11 with PowerShell 5.1+; RetroArch portable or installed (libretro)
---

# RetroArch Optimizer (Windows)

Improve RetroArch performance, latency, and image quality without losing saves
or user settings. Optimize one thing at a time, keep evidence, and make every
change reversible.

## Available scripts

- `scripts/audit_retroarch.ps1` - read-only inventory: version, hardware,
  critical config keys, cores, core overrides, overlays, playlist health
  (including `zip#member` entries). Human summary by default; JSON with `-Json`.
  Exit `0` ok, `2` error.
- `scripts/apply_profile.ps1` - idempotent config tuner with profiles
  `balance` (default), `performance`, `latency`. Supports `-DryRun`,
  `-Backup`, and `-Help`.

```powershell
# Read-only audit (relative paths from the skill root)
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64"
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_retroarch.ps1 -InstallDir "C:\RetroArch-Win64" -Json

# Preview edits, then apply with a timestamped backup
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/apply_profile.ps1 -InstallDir "C:\RetroArch-Win64" -Profile balance -Backup
```

Exit codes are non-interactive and CI-friendly: `0` success, `2` invalid path
or runtime error. All script invocations use relative paths from the skill
root; run them from here or prefix with the skill folder.

## Reference files

Read only the file needed for the task:

- `references/index.md` - map of references and when to open each one.
- `references/config-tuning.md` - key-by-key tuning matrix, profiles, per-core
  run-ahead overrides, and core option guidance.
- `references/input-controllers.md` - joypad driver/autoconfig, per-port core
  device types, remap files, and Neo Geo/arcade button layouts.
- `references/troubleshooting.md` - symptom to cause to fix playbook (blurry
  menu, touch overlay, controller detection, wrong buttons, stutter, audio
  crackle, frame drops, dead paths).
- `references/validation.md` - log, screenshot, and isolated smoke-test
  procedures with expected output.

## Workflow

- [ ] 1. **Audit (read-only).** Run `audit_retroarch.ps1`. Identify the
  install dir, RetroArch version, hardware (CPU/RAM/GPU/display), active
  driver keys, cores, per-core overrides, and enabled overlays. Remember that
  `":\cores"`, `":\saves"`, and similar values are **valid relative paths** to
  the install dir, not corruption.
- [ ] 2. **Protect data.** Copy `retroarch.cfg`, `config\`, `playlists\`,
  `saves\`, `states\`, and `cores\` to a timestamped backup
  (`<install>\backup_<date>`). `apply_profile.ps1 -Backup` does this before
  editing. Never test a game against real saves (see step 7).
- [ ] 3. **Update RetroArch (optional).** Latest stable lives at
  `https://buildbot.libretro.com/stable/<version>/windows/x86_64/RetroArch.7z`.
  Extract to temp, copy root files plus `assets`, `autoconfig`, `database`,
  `filters`, `info`, `overlays`, `platforms`, and `shaders` over the install;
  never overwrite `retroarch.cfg`, `saves`, `states`, `playlists`, `config`,
  or `cores`. Verify with `retroarch.exe --version`. **Stable does not host
  cores**: leave `core_updater_buildbot_cores_url` on nightly; recent nightly
  cores run on latest stable (smoke-test one).
- [ ] 4. **Apply a tuning profile.** Preview with `-DryRun`, then apply.
  Choose `balance` for most laptops (fast cores get 1-frame run-ahead;
  heavy cores stay off), `performance` for Saturn/Dreamcast/arcade on weak
  CPUs, or `latency` for fighting games. Details in
  `references/config-tuning.md`.
- [ ] 5. **Fix core options.** `apply_profile.ps1` enables the FinalBurn Neo
  recompiler (`fbneo-recompiler-framework = "enabled"`); interpreters make
  Neo Geo and CPS games needlessly slow. Keep Snes9x, Mesen, Genesis Plus GX,
  FCEUmm, Flycast, and MAME on defaults unless the matrix says otherwise.
  When only one game needs a different machine or mode, copy the core `.opt` to
  `config\<Core>\<content-basename>.opt`, change that key, and keep
  `game_specific_options = "true"`.
- [ ] 6. **Fix display and input defects separately.** Blurry Ozone text under
  D3D11 means `video_fullscreen_x`/`video_fullscreen_y` are set to a small
  resolution; set both to `0` (native desktop). Touch/gamepad overlay showing
  on a desktop means `input_overlay_enable` or
  `input_overlay_enable_autopreferred` is `true`; set both to `false`. If a
  Bluetooth/DirectInput controller is not detected under XInput, switch
  `input_joypad_driver` (and `input_driver`) to `dinput`. Per-port device types
  and Neo Geo layouts belong in remap files, not core overrides
  (`references/input-controllers.md`). Do not downgrade `audio_resampler` to
  `nearest` without user consent (audible aliasing on 32/44.1 kHz cores).
- [ ] 7. **Validate with evidence.** Follow `references/validation.md`:
  enable `log_to_file` + `--verbose`, confirm the video driver, GPU, audio
  latency, and `Frames dropped: 0`; capture a desktop screenshot for visual
  checks; run one game per touched core using a temporary cfg that redirects
  `savefile_directory`, `savestate_directory`, and `playlist_directory` to temp
  folders, then compare real `saves\`, `states\`, `playlists\`, and `config\`
  snapshots. Wait for slow boots (32X ~15 s, blueMSX disks ~30-45 s); do not
  judge from the first blank frame. Close RetroArch gracefully
  (`taskkill /PID <id>` without `/F`) so config is written, then restore
  `log_to_file = "false"` and delete test artifacts.
- [ ] 8. **Report.** Summarize: version, keys changed (old -> new), core fixes,
  validation evidence (log lines, frames dropped), rollback path. Leave
  untouched everything outside the RetroArch scope the user approved.

## Gotchas

- Forced kill skips config save; a graceful close (WM_CLOSE) writes the cfg.
  RetroArch also rewrites the cfg and remap files on exit (appending
  `input_turbo_*` defaults to `.rmp`), so re-verify edited keys after the first
  run.
- `input_libretro_device_p*` is honored only in remap files
  (`config\remaps\<Core>\<Core>.rmp`), never in `retroarch.cfg` or
  `config\<Core>\<Core>.cfg`; see `references/input-controllers.md`.
- A smoke test with redirected save paths can still append to real `playlists\`
  (history and `logs\<Core>\<rom>.lrtl`), rewrite `config\remaps\`, and write
  core option files under `config\<Core>\*.opt`; redirect `playlist_directory`
  and snapshot `config\` too.
- BIOS-dependent cores can sit on a blank, white, or blue screen without
  exiting; check the verbose log for `Could not open boot ROM` or missing files
  before blaming performance. blueMSX disks take ~30-45 s (accurate FDC timing).
- A core that crashes every launch (for example `0xC0000005`) is not fixed by
  re-downloading the same build; remove its playlist entries, quarantine the
  core and config, and switch compatible sets to a working fallback.
- `video_fullscreen_x`/`y` small values (e.g. 640x400) render the menu at that
  size and upscale it, blurring text under D3D11. `0` means desktop native.
- `input_overlay_enable_autopreferred = "true"` auto-loads touch overlays on
  desktop; harmless files stay in `overlays\` once disabled.
- `audio_wasapi_exclusive_mode` has no effect while `audio_driver = "xaudio"`.
- `run_ahead_secondary_instance = "true"` doubles core CPU and RAM; avoid on
  2-core/4-thread 15 W CPUs.
- Stable buildbot returns 404 for `/stable/<ver>/windows/x86_64/cores/`; cores
  come from `/nightly/windows/x86_64/latest/<core>_libretro.dll.zip`.
- D3D11 picks GPU index 0; the log names the active GPU. On Optimus laptops
  this is usually the discrete GPU.
- ROMs on cloud-synced drives can stutter on load; that is I/O, not emulation.
  Mention it without editing Windows settings unless the user asked.
- PowerShell 5.1: pass `-ExecutionPolicy Bypass -File`; quote paths with
  spaces; use `Get-Content -Encoding UTF8` for cfg edits.
