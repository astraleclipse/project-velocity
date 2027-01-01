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

## M2b — Feedback round: roll direction, auto-level + attitude HUD, stealth airframe, chase camera

User feedback on M2: (1) double-tap A / left stick should barrel-roll the
*opposite* way to stick-right; (2) inverted flight should auto-level toward
the horizon, with a horizon/attitude HUD element; (3) the plane style must
match the reference images (angular faceted stealth).

### 1. Flight-model test suite — 12/12 PASS
Command: `godot_console --headless --path project_velocity --script res://tools/test_flight_model.gd`

```
PASS  cruise: speed holds at 60 with neutral input
PASS  boost: full boost converges on 150
PASS  brake: full brake converges on 22
PASS  bank-to-turn: full roll banks 75 deg and turns the nose right
PASS  pitch: positive pitch input lifts the nose
PASS  barrel roll: double-tap completes a full 360 deg and lands level
PASS  barrel roll: stick-left taps roll the opposite way to stick-right
PASS  auto-level: centred sticks roll an inverted jet back to level
PASS  auto-level: a nose-high attitude trims back to the horizon
PASS  stall: hard pull at low speed stalls the jet
PASS  stall: recovers after the stall timer expires
PASS  motion: the jet flies along its nose at its current speed
RESULT  0 test(s) failed
exit=0
```

The three new tests pin the feedback fixes:
- **Barrel-roll direction** — the roll direction is captured at double-tap
  trigger time (`_roll_dir = signf(roll)` in `player_jet.gd`), so a left-stick
  tap completes the roll the opposite way to a right-stick tap.
- **Auto-leveling** — with both sticks centred the jet rolls back toward the
  horizon (`AUTO_LEVEL_RATE := 1.1`); roll normalisation wraps at function
  scope so a 359° roll trims as −1°.

### 2. Attitude HUD (`src/flight/attitude_hud.gd`)
Control with `_draw()`: rotated horizon frame, pitch ladder, bank ticks.
Godot 4.8 note: `draw_polygon()` requires a `PackedColorArray`; a single
`Color` fill must use `draw_colored_polygon()`. Verified legible in the
capture (level horizon, ladder readable).

### 3. Stealth airframe (`src/flight/jet_model.gd`)
Runtime-built flat-shaded ArrayMesh (SurfaceTool): light silver-gray faceted
hull with dark charcoal accent panels, pointed nose spike, sharp swept delta
wings, twin engine pods with unshaded exhaust-glow quads
(`cull_mode = CULL_DISABLED`). Model spans ~8.5 m length, ~8.7 m width.

### 4. Chase camera — spring convergence and framing
Three fixes made the spring converge *exactly* to the ideal chase pose:
1. **Integration-step clamp** `minf(delta, 1/30)` — symplectic Euler is only
   stable while `dt < 2/sqrt(K)`; a shader-compile frame was blowing the
   spring to inf and then NaN (camera vanished).
2. **`look_at` guard** — a horizontal up vector `(0,0,1)` when the view dir
   is near-parallel to world up, so vertical poses don't warn/roll arbitrarily.
3. **Feedforward time unit** — the velocity feedforward must divide by
   `sdelta` (the spring's integration time unit), not real `delta`.

Verified convergence: with `follow_distance := 10`, `spring_pos=(0, 303.2,
-689)` — exactly the ideal pose 10 m behind a jet at (0, 300, -699), with
`spring_vel` at the cruise equilibrium. The residual `cam_pos`↔`spring_pos`
offset is exactly one frame of jet travel (−1 m at 60 FPS, −8 m on a 30 FPS
capture run): a capture-path artifact, not a rig bug. The PNG is the ground
truth for framing.

**Framing:** at `follow_distance := 10` the ~8.5 m airframe did not fit the
frame (only nose spike and wing leading edges). Raised to `18.0`; the
capture now shows the full aircraft with the HUD legible:

```
PV_DIAG cam_pos=(0.0, 303.2032, -84.00408) cam_look=(0.0, -0.13796, -0.990438)
PV_DIAG spring_pos=(0.0, 303.2032, -83.00408) spring_vel=(0.0, -0.027068, -59.71068)
PV_DIAG jet_pos=(0.0, 300.0, -101.0) jet_nose=(0.0, 0.0, -1.0) jet_up=(0.0, 1.0, 0.0)
PV_DIAG jet_speed=60.0
PV_DIAG jetmodel children=2 surfaces=2
PV_CAPTURE error=0
```

## Not yet tested (deferred by design)
- In-window figure-eight flight playtest / feel pass (M2b acceptance, user).
- Gamepad axis indices on real hardware (M2).
- Windows export (M8 — export templates not yet downloaded).