# Configuration Tuning

Key-by-key guidance for `retroarch.cfg`, per-core overrides, and core options.
Values are safe defaults to start from; confirm with a smoke test before
declaring victory.

## Media keys (all profiles)

| Key | Recommended | Why |
|---|---|---|
| `video_driver` | `d3d11` (fallback `glcore`) | Lower CPU overhead than OpenGL on Windows; the log names the active GPU. Revert to `glcore` on rendering glitches. |
| `video_vsync` | `true` | Base frame pacing; keep enabled. |
| `video_hard_sync` | `false` | With vsync on, hard sync adds jitter on integrated GPUs. |
| `video_threaded` | `true` | Smoother frame pacing on weak GPUs; costs about one frame of latency. Pair with `video_hard_sync = false`. |
| `video_fullscreen_x` / `y` | `0` / `0` | Native desktop fullscreen. Small values (e.g. 640x400) upscale the menu and blur text under D3D11. |
| `video_smooth` | `false` | Pixel-art sharpness. |
| `video_scale_integer` | `true` | Crisp integer scaling where resolution allows. |
| `audio_latency` | `48` (try `32` if stable) | Lower output latency; raises underrun risk on busy systems. |
| `audio_driver` | `xaudio` (test `wasapi`) | Both are fine on Windows; `audio_wasapi_exclusive_mode` only applies to `wasapi`. |
| `audio_resampler` | keep `sinc` q3 | Do not downgrade to `nearest` without consent; 32/44.1 kHz cores alias audibly. |
| `fastforward_ratio` | `4.0` | Avoids 100% CPU and thermal throttling during fast-forward. `0` means unlimited. |
| `savestate_file_compression` | `false` | Faster saves/loads at the cost of larger state files. |
| `network_on_demand_thumbnails` | `false` | Prevents menu stalls and network fetches while browsing. |
| `input_overlay_enable` | `false` | Hides touch/gamepad overlays on desktop. |
| `input_overlay_enable_autopreferred` | `false` | Stops auto-loading the overlay picked for the core. |
| `log_to_file` | `false` normally; `true` while validating | Keeps logging off after verification. |
| `rewind_enable` | leave `false` unless requested | The 20 MB rewind buffer is only allocated when enabled. |

## Run-ahead profiles

| Profile | Global `run_ahead_enabled` | Global frames | Secondary instance | Per-core overrides (Snes9x, Genesis Plus GX, FCEUmm, Mesen) |
|---|---|---|---|---|
| `balance` (default) | `false` | `1` | `false` | `true`, frames `1`, secondary `false` |
| `performance` | `false` | `1` | `false` | `false`, secondary `false` |
| `latency` | `true` | `1` | `false` | `true`, frames `1`, secondary `false` |

Rules of thumb:

- Never enable `run_ahead_secondary_instance` on 2-core/4-thread 15 W CPUs; it
  doubles emulation cost and RAM.
- Heavy cores (Beetle Saturn, Flycast, MAME 2010, FB Neo on slow CPUs) stay
  without run-ahead. Light 8/16-bit cores tolerate one frame easily.
- More than one frame only on fast CPUs and only when the user asks for it.

## Per-core override files

RetroArch reads setting overrides from:

```
config\<Core Display Name>\<Core Display Name>.cfg
```

Create one file per selected core containing only the keys to override:

```ini
run_ahead_enabled = "true"
run_ahead_frames = "1"
run_ahead_hide_warnings = "false"
run_ahead_secondary_instance = "false"
```

Core options overrides live beside them as `<Core Name>.opt` (managed from the
Quick Menu, not rewritten by hand unless editing a single known option).

Per-game core options live beside the core option file as
`config\<Core Name>\<content-basename>.opt`; they apply only when
`game_specific_options = "true"` in `retroarch.cfg`. Copy the core `.opt` and
edit one known key instead of duplicating everything from memory.

## Core options

| Core | Option | Value | Note |
|---|---|---|---|
| FinalBurn Neo | `fbneo-recompiler-framework` | `enabled` | **Critical**: `disabled` forces the interpreter and heavily slows Neo Geo/CPS. |
| FinalBurn Neo | `fbneo-frameskip-type` | `disabled` | Keep; rely on CPU speed, not frameskip. |
| FinalBurn Neo | `fbneo-samplerate` | `48000` | Matches the default output rate. |
| Beetle Saturn | `beetle_saturn_cdimagecache` | `disabled` on 8 GB RAM | Caching the CD image speeds loads but eats RAM. |
| Beetle Saturn | `beetle_saturn_midsync` | `disabled` | Mid-frame sync costs CPU without visible gain. |
| Flycast | `reicast_threaded_rendering` | `enabled` | Default and recommended. |
| Flycast | `reicast_internal_resolution` | `640x480` | Keep on weak GPUs; raise only on request. |
| Flycast | `reicast_sh4clock` | `200` | Default full speed; lowering breaks timing. |
| Snes9x | defaults | - | `msu1_enhanced_audio` only matters for MSU-1 hacks. |
| Mesen | defaults | - | Keep `mesen_overclock = None` and sprite limits on. |
| Genesis Plus GX | defaults | - | `genesis_plus_gx_overclock = 100`; sprite limit off only for hacks. |
| FCEUmm | defaults | - | `fceumm_overclocking = disabled`. |
| MAME 2003 | defaults | - | Keep frameskip disabled and 48 kHz sample rate. |
| MAME 2010 | avoid if it crashes | - | Current buildbot builds can crash on every launch (`0xC0000005`); smoke-test once, use MAME 2003 as fallback, and quarantine the dead core. |
| SameBoy | `sameboy_model` | `Game Boy Color` only if `dmg_boot.bin` is missing | Falls back to `cgb_boot.bin`; with a user-supplied DMG boot ROM, keep the default model. |
| blueMSX | `bluemsx_msxtype` | `Auto` | Disk/`.m3u` boots as MSX2+ and takes ~30-45 s (accurate FDC timing). Needs `Databases\` and `Machines\` plus a disk-capable BIOS in `system\`. For TurboR-only content, use a per-game `.opt` with `MSXturboR`. |

Notes:

- MAME 2010 is not dependable across updates or rebuilds; verify with one known
  good ROM, and do not retry the same failing binary.
- If Mupen64Plus-Next renders black under D3D11, test a per-core override
  `video_driver = "gl"` in `config\Mupen64Plus-Next\Mupen64Plus-Next.cfg`
  before changing the global video driver.
- Never download proprietary BIOS or boot ROMs; use files the user supplies.

## Core and asset updates

- Stable RetroArch packages: `https://buildbot.libretro.com/stable/<ver>/windows/x86_64/RetroArch.7z`.
- Core builds (nightly only): `https://buildbot.libretro.com/nightly/windows/x86_64/latest/<core>_libretro.dll.zip`.
- The stable tree has no `cores/` folder; `/stable/<ver>/windows/x86_64/cores/`
  returns 404. Keep `core_updater_buildbot_cores_url` pointing at nightly.
- A core that crashes globally (for example MAME 2010 with `0xC0000005`) is a
  core/build problem, not a tuning problem; keep a working fallback and move
  the broken core plus its config to `backup_<date>\quarantine_legacy`.
- Preserve when overlaying a new stable package: `retroarch.cfg`, `config\`,
  `saves\`, `states\`, `playlists\`, `cores\`, `thumbnails\`, `downloads\`.
- Copy new content trees (`assets`, `autoconfig`, `database`, `filters`,
  `info`, `overlays`, `platforms`, `shaders`) over the old ones without
  deleting extra user files.

## Related work outside RetroArch

Only when the user explicitly approves system changes: disable startup apps,
set the power plan to High Performance on AC, pin frequently played ROMs
locally instead of a cloud-synced drive, exclude the install folder from
real-time antivirus scanning, or force a specific GPU in Windows graphics
settings. Do not apply these silently.
