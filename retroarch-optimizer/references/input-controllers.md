# Input Controllers and Remaps

Read when a controller is not detected, buttons are swapped, or a libretro core
needs a specific device type per port (for example four-button Neo Geo on
FinalBurn Neo). Input fixes depend on both the joypad driver and the core's
remap files; change one at a time and confirm each from the verbose log.

## Joypad driver and autoconfig

Windows `xinput` ignores DirectInput-only and many Bluetooth HID pads. If the
pad works in Windows but RetroArch logs no autoconfig and ignores its buttons:

```ini
input_driver = "dinput"
input_joypad_driver = "dinput"
input_autodetect_enable = "true"
auto_remaps_enable = "true"
input_remap_binds_enable = "true"
input_remap_sort_by_controller_enable = "false"
```

Set `input_max_users` at least to the number of ports the core uses.

Example: an 8BitDo M30 in Bluetooth DirectInput mode enumerates as
`VID_2DC8` / `PID_0651` and matches `autoconfig\dinput\8Bitdo_M30_BT.cfg`.
Launch with `--verbose` and expect:

- `[Input] Found joypad driver: "dinput"`
- an `[Autoconf]` line naming the controller on port 1

No `[Autoconf]` line means the profile and active joypad driver do not match.
Do not add manual binds before checking the driver and profile.

## Per-port device type (FinalBurn Neo)

Cores define input device types with numeric IDs. For FinalBurn Neo:

| Device | ID |
|---|---|
| Classic (`RETROPAD_CLASSIC`, four-button arcade) | `5` |
| 6-Panel | `261` |
| Modern | `517` |

`input_libretro_device_p1` ... `pN` are **not** read from `retroarch.cfg` or
from a per-core override (`config\<Core Display Name>\<Core Display Name>.cfg`).
Those files are ignored for device keys. RetroArch loads them from remap files:

- Core-wide: `config\remaps\<Core Display Name>\<Core Display Name>.rmp`
- Per content: `config\remaps\<Core Display Name>\<content>.rmp`

For FinalBurn Neo the core display name is `FinalBurn Neo`. A four-player
Classic remap looks like:

```ini
input_libretro_device_p1 = "5"
input_libretro_device_p2 = "5"
input_libretro_device_p3 = "5"
input_libretro_device_p4 = "5"
input_remap_port_p1 = "0"
input_remap_port_p2 = "1"
input_remap_port_p3 = "2"
input_remap_port_p4 = "3"
input_player1_analog_dpad_mode = "0"
input_player2_analog_dpad_mode = "0"
input_player3_analog_dpad_mode = "0"
input_player4_analog_dpad_mode = "0"
```

Repeat for `p5` only when the core exposes a fifth port. Check the verbose log
for `[Remap] Core-specific remap found at ...` and for the **absence** of
`Unknown device type`. That error means the ID or port key is wrong or the
remap file is under the wrong core folder name.

On graceful exit RetroArch rewrites the `.rmp` and appends `input_turbo_*`
defaults. This is expected; re-check the device keys after the first run. Core
overrides remain valid for other settings such as run-ahead.

## FinalBurn Neo Neo Geo buttons

Neo Geo inputs are `P1 Button A` through `P1 Button D` (`p1 fire 1` through
`p1 fire 4`). With the Classic device, FinalBurn Neo expects:

| Neo Geo input | RetroPad button |
|---|---|
| A (light punch) | B |
| B (light kick) | A |
| C (heavy punch) | Y |
| D (heavy kick) | X |

On an 8BitDo M30 in DirectInput mode this produced a playable layout: physical
`A` = Neo Geo A, `B` = B, `X` = C, `Y` = D; `Start` = Start; `Select/Minus` =
coin. Confirm the labels in-game. If the user prefers another layout, override
the `input_player1_btn_*` binds in a per-content remap instead of changing the
device type.

## Validate and roll back

- Back up `retroarch.cfg`, `config\remaps\`, and the core `.opt` before editing.
- Smoke-test one game: confirm detection, device, all four action buttons,
  Start, and coin.
- Close gracefully, reopen, and re-check keys; RetroArch rewrites cfg and remap
  files on exit.
- Rollback: restore the backed-up files; delete a remap only if it did not
  exist before the change.
