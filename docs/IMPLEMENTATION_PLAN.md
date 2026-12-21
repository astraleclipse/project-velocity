# Project Velocity — Implementation Plan

**Engine:** Godot 4.8 (stable, official build `6b1d9928d`) · **Language:** GDScript · **Target:** native Windows x64 executable, 1920x1080 @ 60+ FPS on RTX 4070 Ti SUPER, fully offline.

---

## 1. Environment findings (inspected before any code)

| Dependency | Status found | Action taken |
|---|---|---|
| Godot 4.x | **Absent** (no engine anywhere on PATH or common install dirs) | Installed **Godot 4.8 stable** via `winget install GodotEngine.GodotEngine` (hash-verified). Console binary verified: `4.8.stable.official.6b1d9928d`. |
| Godot Windows export templates | Absent (needed for M8 export) | Deferred to M8: fetch `Godot_v4.8-stable_export_templates.tpz` into `%APPDATA%\Godot\export_templates-4.8-stable`. |
| git / gh CLI | Absent on this machine | All repo operations go through the **GitHub REST API** with a PAT (workflow already proven on the After Burner project). |
| winget | v1.30.320 available | Used for the Godot install. |

**Convention probe result (M1, `tools/test_conventions.gd`, run headless):**
- Godot 4.8 forward axis is **local -Z** — CONFIRMED.
- Positive rotation around **local RIGHT lifts the nose** — CONFIRMED.
These are now pinned by an automated test, so flight/camera code never relies on guesswork.

---

## 2. Project structure

```
project_velocity/
├── project.godot              # Engine config: 1920x1080 display, full input map, autoloads
├── .gitignore                # .godot/ cache, export/ and build/ output
├── docs/
│   ├── IMPLEMENTATION_PLAN.md # this file
│   ├── ROADMAP.md            # milestone tracker
│   └── TEST_RESULTS.md       # actual verification results per milestone
├── tools/
│   └── test_conventions.gd   # headless SceneTree probe pinning axis/rotation conventions
└── src/
    ├── core/
    │   ├── controls.gd       # merged keyboard/mouse/gamepad input singleton (autoload)
    │   └── game_state.gd     # global signal bus + score/combo state (autoload)
    ├── flight/
    │   ├── player_jet.gd     # player aircraft controller (M1 stub → M2 full flight model)
    │   └── chase_camera.gd   # cinematic chase camera rig (M1 stub → M2 spring/damping)
    └── world/
        ├── main.tscn         # graybox foundation-proof scene (player + chase cam + ground)
        └── main.gd           # main scene entry, pause handling
```

Architecture principle: every system is a separate, swappable component (flight controller, camera, combat, targeting, enemy AI, mission management, scoring, audio, UI, settings/persistence, asset management). No oversized scripts, no hardcoded cross-dependencies — systems talk through the `GameState` signal bus and typed interfaces.

---

## 3. Milestones (full acceptance criteria in ROADMAP.md)

1. **M1 — Foundation & skeleton** *(complete)*: project structure, input map, convention probe, graybox main scene that boots headless and in-window.
2. **M2 — Arcade flight model + chase camera**: speed/boost/brake curves, bank-to-turn coupling, barrel rolls, spring-damped cinematic camera with speed FOV and shake.
3. **M3 — Combat & targeting**: machine guns, homing missiles, multi-target lock-on with reticle/lock indicators, missile warnings.
4. **M4 — Enemies + Mission 1**: formations/drones/boss AI, tropical-islands graybox mission with objectives.
5. **M5 — HUD, menus & scoring**: animated menu, aircraft/mission select, full HUD (radar, speed/altitude, damage, overdrive meter), combos, rankings, pause/settings, results.
6. **M6 — Overdrive + polish + audio**: overdrive slow-mo/enhanced targeting, engine/weapon/warning audio, music, particles, post-processing (bloom/grading), motion effects.
7. **M7 — Content pass**: six distinct missions, four aircraft with distinct handling, real (original/licensed) assets replacing every graybox.
8. **M8 — Export & ship**: Windows x64 export templates, export preset, playable executable, final README/controls/asset-register docs.

---

## 4. Working agreements (from the brief)

- No feature is ever claimed complete without being implemented **and tested** (headless checks where practical, in-window playtests for feel).
- Graybox primitives are allowed in M1–M6 **only** as placeholders; the shipped game contains none.
- Every milestone ends with a git commit (via GitHub REST API), an updated roadmap, and recorded test results.
- Known open items tracked in ROADMAP.md: gamepad axis indices need hardware confirmation (M2); renderer choice Forward+ vs Compatibility deferred to M6.