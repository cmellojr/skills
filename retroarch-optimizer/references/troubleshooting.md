# Troubleshooting

Symptom to cause to fix. Check the audit output and the runtime log
(`logs\retroarch.log`) before changing multiple keys at once.

## Blurry or soft main menu (Ozone / XMB)

- **Symptom:** menu text and icons look upscaled or haloed; games look fine.
- **Cause:** `video_fullscreen_x` / `video_fullscreen_y` set to a small
  resolution (commonly `640x400`) while `video_driver = d3d11`. RetroArch
  renders the menu at that size and stretches it to the desktop.
- **Fix:** set `video_fullscreen_x = "0"` and `video_fullscreen_y = "0"`.
  Confirm the client area equals the desktop resolution before and after.
- **Related:** keep `menu_linear_filter = "false"`; do not use a shader
  pipeline on the menu unless requested.

## Mobile/touch gamepad controls on screen (desktop PC)

- **Symptom:** virtual buttons or a phone-like gamepad overlay over the game.
- **Cause:** `input_overlay_enable = "true"` with
  `input_overlay_enable_autopreferred = "true"`; the auto-preference picks an
  overlay from `overlays\` for the running core.
- **Fix:** set both to `"false"`. Keep `input_overlay = ""`.
  Leave `overlays\` files intact so the user can re-enable them.
- **Related:** `video_layout_enable` controls bezel layouts, not touch
  overlays. Check it too if a bezel art appears.

## Controller works in Windows but not in RetroArch

- **Symptom:** the pad works in Windows or a gamepad tester, but RetroArch logs
  no autoconfig for it and ignores its buttons.
- **Cause:** DirectInput/Bluetooth HID pads (for example an 8BitDo M30 BT) are
  invisible to `input_joypad_driver = "xinput"`.
- **Fix:** set `input_joypad_driver = "dinput"` and `input_driver = "dinput"`,
  keep `input_autodetect_enable = "true"`, relaunch with `--verbose`, and expect
  `[Input] Found joypad driver: "dinput"` plus an `[Autoconf]` line naming the
  pad. Details in `references/input-controllers.md`.

## Arcade buttons wrong or device type ignored (FB Neo / Neo Geo)

- **Symptom:** FBNeo exposes the wrong button count or `input_libretro_device_p1`
  in `retroarch.cfg` or a core override has no effect.
- **Cause:** per-port device types (`5` Classic, `261` 6-Panel, `517` Modern)
  are loaded only from remap files.
- **Fix:** create `config\remaps\<Core Display Name>\<Core Display Name>.rmp`
  (for FBNeo, `FinalBurn Neo`) with `input_libretro_device_p* = "5"`. Confirm
  `[Remap] Core-specific remap found` in the log and no `Unknown device type`.
  Classic maps Neo Geo fire 1-4 to RetroPad B/A/Y/X. See
  `references/input-controllers.md`.

## RetroArch renders at a lower resolution than the window

- **Symptom:** everything (not only text) looks upscaled; log shows
  `Set video size to: 640x400`.
- **Fix:** same as the blurry menu: `video_fullscreen_x/y = "0"`.

## Stutter or frame drops in Saturn, Dreamcast, or arcade games

1. Turn off `run_ahead_enabled` and `run_ahead_secondary_instance`.
2. Confirm `audio_resampler` is not a custom high quality setting.
3. Check RAM: close background apps; 8 GB machines with cloud sync clients
   and browsers often have under 2 GB free.
4. Test `video_threaded = "true"` with `video_hard_sync = "false"`.
5. In the log expect `Threaded video stats: ... Frames dropped: 0`.
6. If ROMs live on a cloud-synced drive, cold loads stutter on cache misses;
   report it as I/O, not emulation.

## Audio crackle or dropouts

- Lower `audio_latency` only after checking CPU load; try `48` then `64`.
- Keep `audio_resampler = "sinc"`; switch drivers between `xaudio` and
  `wasapi` to test, not both at once.
- `audio_wasapi_exclusive_mode` is ignored by `xaudio`.

## Neo Geo / CPS games feel slow (FB Neo)

- **Cause:** `fbneo-recompiler-framework = "disabled"` in
  `config\FinalBurn Neo\FinalBurn Neo.opt` - the interpreter is active.
- **Fix:** set it to `"enabled"` (or delete the line to fall back to the core
  default). Keep the DIP switch entries untouched.

## Frames advance in fast-forward at 100% CPU

- **Cause:** `fastforward_ratio = "0"` is unlimited.
- **Fix:** set `"4.0"` (or `"8.0"` on fast CPUs).

## Cores fail to load after an update

- **Cause:** version skew between a fresh RetroArch build and older cores, or
  the reverse after switching the updater URL to stable.
- **Fix:** keep the updater URL on nightly for cores; update cores from the
  Online Updater, then smoke-test one core per family.
- Stable buildbot has no cores endpoint (404).

## Game stays blank, white, or blue after launch (BIOS / slow boot)

- **Symptom:** process stays alive but the picture is blank, white, or blue, or
  takes 15-45 s to appear.
- **Cause:** missing boot ROM, wrong machine/mode, or slow boot (accurate FDC
  timing). Check the verbose log before changing performance keys.
- **Fix:** `Could not open boot ROM` means BIOS is missing; put the user's own
  BIOS in `system\` or use a supported fallback, never download proprietary
  BIOS. SameBoy DMG needs `dmg_boot.bin`; if missing,
  `sameboy_model = "Game Boy Color"` uses `cgb_boot.bin` as a workaround (test
  affected games/saves). blueMSX needs `Databases\` and `Machines\` from a full
  blueMSX install plus a disk-capable BIOS; C-BIOS has no disk ROM. `.dsk`/`.m3u`
  boot as MSX2+ with `bluemsx_msxtype = "Auto"` and can take ~30-45 s.
- **Per-game fix:** for TurboR-only MSX content, copy
  `config\blueMSX\blueMSX.opt` to `config\blueMSX\<content-basename>.opt`, set
  `bluemsx_msxtype = "MSXturboR"`, and keep `game_specific_options = "true"`.
  Do not change the global machine type.
- **Related:** 32X can stay black ~15 s before boot; FDS requires
  `disksys.rom`. If Mupen64Plus-Next renders black under D3D11, try a per-core
  `config\Mupen64Plus-Next\Mupen64Plus-Next.cfg` with `video_driver = "gl"`
  before changing the global driver.

## Core crashes on every launch (for example MAME 2010)

- **Symptom:** any content using that core exits immediately, often with
  `0xC0000005` in Event Viewer, while other cores work.
- **Cause:** broken core build or incompatible core/content set; re-downloading
  the same build usually reproduces the crash.
- **Fix:** check the core's SHA256/size and smoke-test a known-good ROM. If all
  content crashes, treat the core as unusable: repoint compatible playlists to
  a fallback (MAME 2010 -> MAME 2003; CPS/Neo Geo -> FBNeo), move the core and
  its config to `backup_<date>\quarantine_legacy`, and keep a working fallback
  installed.

## Playlists or history show missing entries

- History/playlists store absolute paths to ROMs. Entries vanish when the
  external drive, cloud mount, or folder is unavailable.
- Entries may be `archive.zip#member.bin`. Check the part before `#` for
  existence; a raw `Test-Path` reports valid entries as missing. The audit
  script splits `#` automatically. Check `core_path` too so entries pointing
  at removed or quarantined cores are visible.
- Do not delete entries during performance work. Rescan the playlist or
  reconnect the storage; clean dead entries only if the user asks.

## Saves or settings changed by a test

- Restore from the backup made in workflow step 2:
  `saves\`, `states\`, `config\`, `playlists\`, `retroarch.cfg`.
- Prevent recurrence: run smoke tests with a temporary cfg that redirects
  `savefile_directory`, `savestate_directory`, and `playlist_directory` to temp
  folders. Snapshot real `saves\`, `states\`, `playlists\`, and `config\`
  before and after; runtime logs, history, remap rewrites, and core option
  `.opt` writes can still occur even when saves are redirected.

## Config edits disappear after closing RetroArch

- **Cause:** RetroArch rewrites `retroarch.cfg` on graceful exit; a forced
  kill skips the save, and a later run can overwrite manual edits with the
  in-memory state.
- **Fix:** edit while RetroArch is closed, launch and close gracefully once,
  then re-check keys with `audit_retroarch.ps1 -Json`.

## ":\" paths look broken

- `assets_directory = ":\assets"` and peers are relative to the RetroArch
  install directory. They are valid; do not rewrite to absolute paths.

## GPU selection (Optimus laptops)

- The D3D11 log lists every adapter and the chosen index. Index 0 is used by
  default and is often the discrete GPU (`NVIDIA GeForce ...`).
- Forcing another GPU is a Windows graphics-settings change; propose it only,
  never apply silently.
