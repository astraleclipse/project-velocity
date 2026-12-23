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

## M2 — Arcade flight model

### 1. Flight-model test suite (`tools/test_flight_model.gd`, headless)
Command: `godot_console --headless --path project_velocity --script res://tools/test_flight_model.gd`

```
PASS  cruise: speed holds at 60 with neutral input
PASS  boost: full boost converges on 150
PASS  brake: full brake converges on 22
PASS  bank-to-turn: full roll banks 75 deg and turns the nose right
PASS  pitch: positive pitch input lifts the nose
PASS  barrel roll: double-tap completes a full 360 deg and lands level
PASS  stall: hard pull at low speed stalls the jet
PASS  stall: recovers after the stall timer expires
PASS  motion: the jet flies along its nose at its current speed
RESULT  0 test(s) failed
exit=0
```

The model keeps all state in plain variables (`_speed`, `_heading`, `_roll_deg`)
and writes the node `transform` only at the end of `_integrate()`, so the same
code path is exercised headless and in-game.

### Issues found & fixed during M2
1. **Test factory return type** — `_make_jet()` declared `-> Node3D`, but
   instances come from `load()` of an untyped script, so the declared type
   fought the factory; dropped the return type.
2. **Tree-less `global_position`** — the motion test read/wrote
   `jet.global_position`, which is a no-op for a node outside the scene tree;
   switched to `jet.transform.origin`.
3. **Typed camera reference** — `chase_camera.gd` typed `_jet` as `Node3D`
   while the player script attaches to an untyped parent; dropped the type.
4. **Missing load guard** — the test now exits non-zero if the jet script
   fails to load, matching `test_conventions.gd` behaviour.

### 2. Visual readability redo (capture hook)

The user called the M2 graybox "a floating trapezoid": `main.tscn` had no
lights or environment, and the jet spawned coplanar with the ground plane.
Fixed, each fix verified with an automated in-window screenshot:

1. **Scene readability** — DirectionalLight3D sun, ProceduralSky environment
   and StandardMaterial3D materials added; the airframe graybox is now a
   composed aircraft (fuselage + wings + fin + stabilisers), not a single box.
2. **Spawn overwrite** — `player_jet.gd` snapped the node back to the origin
   on the first physics frame; `_ready()` now adopts `_position` from the
   scene transform (out-of-tree test instances are unaffected).
3. **Dark horizon band** — the sky's `ground_bottom_color` showed through
   between the ground plane's edge and the true horizon; it now matches the
   horizon colour and the ground plane is 20 km.
4. **Chase camera range** — the spring lagged ~15 units behind the jet at
   cruise (steady-state lag = v·damping/stiffness), shrinking the jet to a
   speck; spring tightened to 120/21.5 and follow distance cut to 10.

### 3. Automated frame capture

`main.gd` accepts a `--capture` user argument: it saves one settled frame as
a PNG into `OS.get_user_data_dir()` and quits, so rendering can be verified
programmatically before a human is handed the window.

## Not yet tested (deferred by design)
- In-window figure-eight flight playtest / feel pass (M2 acceptance, user).
- Gamepad axis indices on real hardware (M2).
- Windows export (M8 — export templates not yet downloaded).