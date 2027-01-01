# References Index

Load a file only when its condition applies.

| File | Read when |
|---|---|
| `references/config-tuning.md` | Choosing profile values, editing `retroarch.cfg` keys, adding per-core or per-game `.opt` overrides, or reviewing core options/BIOS-dependent settings before touching them. |
| `references/input-controllers.md` | A controller is not detected or buttons are swapped; a core needs a per-port device type, a Neo Geo/arcade button layout, or a remap file instead of a cfg override. |
| `references/troubleshooting.md` | A concrete symptom must be diagnosed: blurry menu, touch overlay on desktop, stutter, audio crackle, frame drops, blank/white screens, missing BIOS, crashing cores, slow boots, `zip#member` playlist paths, or settings that revert. |
| `references/validation.md` | Running the verification loop: audit JSON, menu log lines, desktop screenshot, slow-boot-aware smoke test, playlist validation, config snapshot, cleanup, and the final report template. |

Rules for all references:

- Values are starting points; confirm each change from the log or a visual
  check before keeping it.
- Never edit files under `saves\` or `states\`; back them up and restore on any
  side effect from a test.
- Keep everything outside the approved scope (Windows power settings, startup
  apps, antivirus exclusions, network drives) as a suggestion only.
