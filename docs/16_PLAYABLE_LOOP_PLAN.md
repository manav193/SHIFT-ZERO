# 16 — Playable Loop Plan & Level 1 Design (`SECTOR 01 · ZERO CALIBRATION`)

> **Status:** Implemented alongside Level 1 (`level_01.tscn` + `level_01.json`)
> **Architecture Alignment:** `presentation -> gameplay -> systems -> services -> core` (ADR-003 EventBus, ADR-004 ServiceLocator, ADR-011 Data-Driven Gameplay)

---

## 1. Objective

Deliver an **end-to-end playable game loop** for **SHIFT // ZERO** with a complete, hand-crafted, data-driven **Level 1 (`SECTOR 01 · ZERO CALIBRATION`)** while preserving the existing Endless Runner mode (`game_world.tscn`) and all five architectural layer boundaries.

A player can boot the game, launch Level 1 directly from the main menu, play through four escalating tutorial-to-challenge zones using one-touch gravity shifting and rule-changing Shift Gates, experience both **lose** (hazard collision → Game Over → Retry / Home) and **win** (cross the Finish Portal → Level Complete → Star Rating + Rewards + Persistence → Replay / Endless / Home) flows end-to-end.

---

## 2. End-to-End Playable Loop State Machine

```text
[Boot] (boot.tscn)
  │  auto-handoff (0.6s)
  ▼
[MainMenu] (main_menu.tscn)
  ├── PLAY LEVEL 1 ──► [Level 01] (level_01.tscn)
  └── ENDLESS RUN  ──► [Endless World] (game_world.tscn)

[Level 01 Lifecycle — RunDirector FSM]
  READY ──(auto-start / INPUT_TAP)──► RUNNING
    ├──(PauseBtn)───────────────────► PAUSED ──► Resume / Restart / Home
    ├──(Obstacle hit, no shield)────► GAME_OVER ──► Retry / Home / Rewards
    └──(Player enters GoalGate)─────► LEVEL_COMPLETE
                                        ├── Compute 1–3★ rating (LevelCatalog)
                                        ├── Persist stars, best time, coins, XP (ISaveService)
                                        └── Show LevelCompleteModal ──► Play Again / Endless / Home
```

### Invariants
1. **Mutual Exclusion of Win/Lose:** Once `RunDirector` transitions to `LEVEL_COMPLETE`, subsequent obstacle hits are ignored (`_state != State.RUNNING`). Once in `GAME_OVER`, crossing a goal gate cannot trigger `LEVEL_COMPLETE`.
2. **Clean Time Scale Reset:** Any active Slow-Motion / Speed-Burst / Low-Gravity modifier is deactivated and `Engine.time_scale` is restored to `1.0` on `RUN_FINISHED`, `LEVEL_COMPLETED`, Retry, and scene exit.
3. **Modal Input Isolation:** `InputSystem` blocks gameplay taps whenever `PauseModal`, `GameOverModal`, or `LevelCompleteModal` is visible so UI interactions never bleed into gameplay input.

---

## 3. Core Mechanics & Player Movement

### 3.1 Player Movement (`PlayerController`)
`PlayerController` (`game/src/gameplay/player/player.gd`) supports two data-driven control modes via `@export_enum("hold_lift", "gravity_shift")`:
- **`hold_lift`** *(default for `game_world.tscn` Endless Mode)* — existing hold-to-fly physics preserved unchanged.
- **`gravity_shift`** *(Level 1 signature SHIFT // ZERO mechanic)*:
  - Constant horizontal auto-run (`velocity.x = player_base_speed * speed_multiplier()`).
  - One-touch tap / mouse click / `Space` (`Events.INPUT_TAP`) flips `_gravity_dir` between `+1` (floor) and `-1` (ceiling), gated by `tap_flip_cooldown_ms` (default `80 ms`).
  - Applies a responsive vertical launch impulse (`gravity_shift_flip_impulse = 460.0 px/s`) toward the new gravity direction, bounded by `terminal_velocity` (`1800 px/s`), keeping floor↔ceiling transit crisp (~1.15 s / ~485 px at base speed).
  - Flips visual orientation (`scale.y` sign / squash-and-stretch punch), updates thruster particle direction, emits `Events.PLAYER_GRAVITY_FLIPPED` with the true `dir` (`+1` or `-1`), and emits `Events.PLAYER_LANDED` when touching floor or ceiling.
  - Subscribes to `Events.LEVEL_COMPLETED` to freeze controls cleanly on victory.

### 3.2 Rule-Changing Core Mechanic — Shift Gates (`ShiftGate`)
- Scene & Script: `game/src/gameplay/levels/shift_gate.tscn`, `game/src/gameplay/levels/shift_gate.gd`.
- Neon vertical energy portal placed at curated beats in a level.
- When the player passes through, it triggers a timed modifier (`low_gravity`, `slow_motion`, or `speed_burst`):
  - Emits `Events.MODIFIER_ACTIVATED` (updating `PlayerController`, `HUD` modifier badge + countdown, `AudioSystem`, `VfxSystem`, `HapticsSystem`, and `Engine.time_scale` for `slow_motion`).
  - Automatically expires after `duration_s` and emits `Events.MODIFIER_EXPIRED`, restoring normal physics cleanly (and cancels early if the run ends or completes).

---

## 4. Level 1 Design (`SECTOR 01 · ZERO CALIBRATION`)

All geometry is data-driven in `game/data/levels/level_01.json` and instantiated by `LevelLoader` (`game/src/gameplay/levels/level_loader.gd`).

| Parameter | Value |
|---|---|
| `id` | `level_01` |
| `name` | `SECTOR 01 · ZERO CALIBRATION` |
| `start_x` | `540` |
| `goal_x` | `13340` (`12800 px` total distance ≈ 28–32 s clear time) |
| `control_mode` | `gravity_shift` |
| `min_forced_flip_gap` | `≥ 1050 px` (> 2.1× floor↔ceiling transit distance) |
| `total_coins` | `30` (guides safe trajectories through every zone) |
| `powerups` | `1` (`shield` mid-level safety net) |
| `shift_gates` | `2` (`low_gravity` at `x = 6600`, `slow_motion` at `x = 9800`) |

### Pacing Curve (4 Zones)
1. **Zone 1 — Awakening (`x = 540 .. 3600`):** Safe runway, brief HUD hint (`TAP / SPACE TO SHIFT GRAVITY`), first floor spike (`x = 1800`) with upward coin arc guiding the player to the ceiling, followed by ceiling spike (`x = 2900`) guiding back to the floor.
2. **Zone 2 — Rhythm & Blocks (`x = 3600 .. 6600`):** Center `static_block` (`x = 4000`), alternating floor/ceiling spikes (`x = 5050`, `x = 6150`), and an optional `shield` powerup (`x = 5450`).
3. **Zone 3 — Shift Gate: Low Gravity (`x = 6600 .. 9800`):** Passing through the **LOW GRAVITY** Shift Gate (`x = 6600`, `5.5 s`) drops gravity to `0.5×` for floaty zero-G weaving around staggered floating blocks (`x = 7450`, `x = 8400`, `x = 9250`) lined with collectible coin arcs.
4. **Zone 4 — Final Surge & Portal (`x = 9800 .. 13340`):** Passing through the **SLOW MOTION** Shift Gate (`x = 9800`, `4.5 s`) slows time to `0.65×` for a dramatic vertical column (`x = 10600`) and spike finale (`x = 11500`, `x = 12350`) leading into a victory coin line and the **Finish Portal (`GoalGate`)** at `x = 13340`.

---

## 5. Win / Lose Conditions & Rewards

- **Lose Condition:** Hitting any `Obstacle` without a shield emits `Events.RUN_FINISHED` (`cause: "obstacle"`, `outcome: "lose"`). `HUD` displays `GameOverModal` with Sector progress %, Score, Coins, XP, and `RETRY` / `HOME` / `REWARDS` actions.
- **Win Condition:** Entering `GoalGate` emits `Events.LEVEL_COMPLETED`.
  - **Star Rating (`LevelCatalog.evaluate_stars`):**
    - **1★** — Complete the level.
    - **2★** — Complete + collect at least `50%` of level coins (`≥ 15 / 30`).
    - **3★** — Complete + collect at least `80%` of level coins (`≥ 24 / 30`) within par time (`≤ 42 s`).
  - **Rewards:** Base clear bonus (`+50` coins, `+100` XP) scaled by stars (`+25` coins & `+40` XP per extra star) plus all collected run coins and distance XP.
  - **Persistence:** Saved under `progression.levels[level_id]` (`completed`, `best_stars`, `best_time_s`, `best_score`, `clears`) via `ISaveService.mutate`.

---

## 6. Layer & File Map

| Layer | File | Responsibility |
|---|---|---|
| `core` | `game/src/core/events.gd` | Adds `Events.LEVEL_COMPLETED` and `AnalyticsEvents.LEVEL_COMPLETED` |
| `core` | `game/src/core/level_catalog.gd` | Pure level metadata, star evaluation, reward & save-progression helpers |
| `core` | `game/src/core/progression_content.gd` | Ensures `levels` dictionary exists in progression save schema |
| `systems` | `game/src/systems/input/input_system.gd` | Blocks gameplay taps over `LevelCompleteModal` |
| `systems` | `game/src/systems/audio/audio_system.gd` | Plays victory fanfare cue on `LEVEL_COMPLETED` |
| `systems` | `game/src/systems/vfx/vfx_system.gd` | Spawns celebratory neon burst on `LEVEL_COMPLETED` |
| `systems` | `game/src/systems/haptics/haptics_system.gd` | Fires victory haptic pulse on `LEVEL_COMPLETED` |
| `systems` | `game/src/systems/camera/camera_director.gd` | Subtle celebratory punch on `LEVEL_COMPLETED` |
| `gameplay` | `game/src/gameplay/gameplay_config.gd` | Adds `gravity_shift_flip_impulse` tunable |
| `gameplay` | `game/src/gameplay/player/player.gd` | Supports `gravity_shift` control mode + `LEVEL_COMPLETED` freeze |
| `gameplay` | `game/src/gameplay/run/run_director.gd` | Adds `State.LEVEL_COMPLETE`, level progress tracking, win/lose guard |
| `gameplay` | `game/src/gameplay/levels/goal_gate.gd/.tscn` | Finish portal Area2D emitting `LEVEL_COMPLETED` |
| `gameplay` | `game/src/gameplay/levels/shift_gate.gd/.tscn` | Modifier portal Area2D emitting `MODIFIER_ACTIVATED`/`MODIFIER_EXPIRED` |
| `gameplay` | `game/src/gameplay/levels/level_loader.gd` | Data-driven JSON level builder (obstacles, coins, powerups, shift gates, goal gate) |
| `gameplay` | `game/src/gameplay/levels/level_01.tscn` | Playable Level 1 scene reusing world streamer, parallax, camera, player, HUD |
| `data` | `game/data/levels/level_01.json` | Level 1 layout & pacing definition |
| `presentation` | `game/src/presentation/hud/hud.gd` | Level progress bar, control hint, `LevelCompleteModal` (stars, stats, actions) |
| `presentation` | `game/src/presentation/scenes/main_menu.gd` | Primary **PLAY LEVEL 1** CTA (with star status) + **ENDLESS RUN** button |
| `tests` | `game/tests/unit/core/test_level_catalog.gd` | Unit tests for star ratings, rewards, and level progression persistence |
| `tests` | `game/tests/unit/gameplay/test_level_01_loop.gd` | Unit tests for Level 1 JSON layout fairness, gravity shift movement, win/lose exclusivity, and goal gate flow |
