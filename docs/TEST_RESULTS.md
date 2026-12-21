# Project Velocity — Test Results

Actual, reproducible results. Every entry was run on this machine against
Godot 4.8 stable (`4.8.stable.official.6b1d9928d`, console binary).

## M1 — Foundation & skeleton

### 1. Script parse check (`--check-only`)
Command: `godot_console --headless --path project_velocity --check-only --script <file>`

| Script | Result |
|---|---|
| `src/core/controls.gd` | PASS |
| `src/core/game_state.gd` | PASS |
| `src/flight/player_jet.gd` | PASS (after fix, see below) |
| `src/flight/chase_camera.gd` | PASS |
| `src/world/main.gd` | PASS |
| `tools/test_conventions.gd` | PASS |

### 2. Convention probe (`tools/test_conventions.gd`, headless)
```
PASS  probe1: forward axis is -Z
PASS  probe2: positive rotation around RIGHT lifts the nose
RESULT  0 probe(s) failed
exit=0
```
Both engine conventions the flight/camera code depends on are now pinned by
an automated test rather than assumption.

### 3. Full-project headless boot (`--quit`)
Command: `godot_console --headless --path project_velocity --quit`
Result: `exit=0`, no errors, no warnings. Autoloads (`Controls`, `GameState`)
and the graybox `main.tscn` scene load cleanly.

## Issues found & fixed during M1
1. **`player_jet.gd` parse error** — `_controls` typed as `Node` makes property
   reads Variant, breaking `:=` type inference. Fixed with explicit `float`
   types via `get()`. Re-check: PASS.
2. **Probe cosmetics** — `look_at()` on a tree-less node warned, and two
   `Node3D` probes leaked at exit. Fixed by using `Basis.looking_at()` and
   `free()`-ing probe nodes. Re-run: clean, exit 0.

## Not yet tested (deferred by design)
- In-window gameplay feel / performance (M2).
- Gamepad axis indices on real hardware (M2).
- Windows export (M8 — export templates not yet downloaded).