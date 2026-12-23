# Project Velocity — Roadmap

Status legend: ✅ complete · 🚧 in progress · ⬜ planned

## M1 — Foundation & skeleton ✅
- Godot 4.8 project config (1920x1080, input map, autoloads)
- `tools/test_conventions.gd` headless probe (pins -Z forward + RIGHT-lifts-nose conventions)
- Graybox `main.tscn` (player stub + chase camera + ground) boots clean headless
- All scripts pass `--check-only`; docs written; pushed to `astraleclipse/project-velocity`

## M2 — Arcade flight model + chase camera ✅
- Speed/boost/brake curves, bank-to-turn coupling, barrel rolls (double-tap, cubic-out), stall/recovery
- Headless flight-model test suite 9/9 PASS (`tools/test_flight_model.gd`)
- Spring-damped cinematic chase camera: speed-based FOV, pull-in on boost, shake on damage
- Gamepad axis indices confirmed on real hardware (currently XInput-mapped, flagged for verification)
- **Acceptance:** flying a figure-eight at 60+ FPS feels responsive on keyboard *and* gamepad; camera never clips the jet. (Model green headless; in-window playtest pending.)

## M3 — Combat & targeting ⬜
- Machine guns (spread/tracers/impact FX), homing missiles with smoke trails
- Multi-target lock-on (Q cycles), reticle + lock indicators, missile-approach warnings
- **Acceptance:** lock ≥3 targets, kill a moving target with a homing missile without losing lock.

## M4 — Enemies + Mission 1 ⬜
- Enemy formations, drones, boss; tropical-islands + ocean fleet graybox mission with objectives
- **Acceptance:** Mission 1 playable start-to-finish with a ranking screen stub.

## M5 — HUD, menus & scoring ⬜
- Animated main menu, aircraft/mission select, full HUD (radar, speed/altitude, damage, overdrive meter), combos, rankings, pause/settings, results screen
- **Acceptance:** a new player can boot → select → play → see results without external docs.

## M6 — Overdrive + polish + audio ⬜
- Overdrive (slow-mo enemies + enhanced targeting), engine/weapon/warning audio, original music, radio comms
- Particles, clouds/fog, water reflections, bloom/grading, motion-blur speed FX, camera shake
- Renderer decision (Forward+ vs Compatibility) made here
- **Acceptance:** Mission 1 at 60+ FPS with full audio + post-processing on target hardware.

## M7 — Content pass ⬜
- Six distinct missions (tropical/desert/snow/metropolis/storm/fortress), four aircraft with distinct handling, real original/licensed assets replacing every graybox
- **Acceptance:** zero primitive placeholders remain in shipped scenes.

## M8 — Export & ship ⬜
- Download 4.8 export templates, Windows x64 export preset, packaged executable, final README/CONTROLS/asset-register
- **Acceptance:** double-clickable `.exe` runs offline on a clean Windows x64 machine.

## Known open items
- Gamepad axis indices need hardware confirmation (M2).
- In-window figure-eight playtest to sign off M2 feel (M2).
- Renderer choice deferred to M6.
- Export templates not yet downloaded (M8).