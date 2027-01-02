## Sector Select, Sector 02 (HYPERDRIFT), Next Sector HUD, and ShiftGate real-time timer tests.
extends "res://addons/gut/test.gd"

const Events := preload("res://src/core/events.gd")
const LevelCatalog := preload("res://src/core/level_catalog.gd")
const LevelLoader := preload("res://src/gameplay/levels/level_loader.gd")
const RunDirector := preload("res://src/gameplay/run/run_director.gd")
const ShiftGateScene := preload("res://src/gameplay/levels/shift_gate.tscn")
const LevelSelectScene := preload("res://src/presentation/scenes/level_select.tscn")
const HudScene := preload("res://src/presentation/hud/hud.tscn")


func before_each():
    EventBus.clear_all()
    Engine.time_scale = 1.0


func after_each():
    EventBus.clear_all()
    Engine.time_scale = 1.0


func test_level_02_json_has_valid_structure_all_modifiers_and_fair_gaps():
    var data := LevelLoader.load_level_json("res://data/levels/level_02.json")
    assert_false(data.is_empty(), "level_02.json should load")
    assert_eq(str(data.get("id", "")), LevelCatalog.LEVEL_02)
    assert_gt(float(data.get("goal_x", 0.0)), float(data.get("start_x", 0.0)))
    assert_eq((data.get("coins", []) as Array).size(), 30)

    var gates: Array = data.get("shift_gates", [])
    var gate_ids: Array[String] = []
    for g in gates:
        gate_ids.append(str((g as Dictionary).get("modifier_id", "")))
    assert_has(gate_ids, "speed_burst")
    assert_has(gate_ids, "low_gravity")
    assert_has(gate_ids, "slow_motion")

    # Verify floor <-> ceiling forced-flip obstacles keep generous fair spacing.
    var obstacles: Array = data.get("obstacles", [])
    assert_gt(obstacles.size(), 8)
    for i in range(1, obstacles.size()):
        var prev: Dictionary = obstacles[i - 1]
        var curr: Dictionary = obstacles[i]
        var prev_type := str(prev.get("type", ""))
        var curr_type := str(curr.get("type", ""))
        if (prev_type == "floor_spike" and curr_type == "ceiling_spike") or (prev_type == "ceiling_spike" and curr_type == "floor_spike"):
            var gap := float(curr.get("x", 0.0)) - float(prev.get("x", 0.0))
            assert_gte(gap, 800.0, "forced spike flip gap must remain fair")


func test_shift_gate_slow_motion_uses_real_time_duration():
    var expired: Array[String] = []
    EventBus.subscribe(Events.MODIFIER_EXPIRED, func(p: Dictionary) -> void:
        expired.append(str(p.get("id", ""))))

    var gate := ShiftGateScene.instantiate() as ShiftGate
    gate.modifier_id = "slow_motion"
    gate.duration_s = 1.0
    gate.scale_value = 0.5
    add_child_autofree(gate)
    await get_tree().process_frame

    var player_stub := Node2D.new()
    player_stub.add_to_group("player")
    add_child_autofree(player_stub)

    gate._on_body_entered(player_stub)
    assert_almost_eq(Engine.time_scale, 0.5, 0.01)

    # At time_scale=0.5, a scaled delta of 0.5 represents 1.0s of real time.
    gate._process(0.5)
    assert_almost_eq(Engine.time_scale, 1.0, 0.01)
    assert_eq(expired.size(), 1)
    assert_eq(expired[0], "slow_motion")


func test_level_select_renders_locked_and_unlocked_sector_cards():
    var save: Object = ServiceLocator.get_service("ISaveService")
    var prev_levels: Dictionary = {}
    if save != null:
        var loaded: Result = save.load_state()
        if loaded.ok:
            prev_levels = (loaded.value.get("progression", {}).get("levels", {}) as Dictionary).duplicate(true)
        save.mutate(func(state: Dictionary) -> Dictionary:
            var prog: Dictionary = state.get("progression", {})
            prog["levels"] = {}
            state["progression"] = prog
            return state)

    var screen := LevelSelectScene.instantiate() as Control
    add_child_autofree(screen)
    await get_tree().process_frame

    var btn_01 := screen.find_child("PlayBtn_level_01", true, false) as Button
    var btn_02 := screen.find_child("PlayBtn_level_02", true, false) as Button
    assert_not_null(btn_01)
    assert_not_null(btn_02)
    assert_false(btn_01.disabled, "Sector 01 should be unlocked by default")
    assert_true(btn_02.disabled, "Sector 02 should be locked before Sector 01 is cleared")

    if save != null:
        save.mutate(func(state: Dictionary) -> Dictionary:
            var prog: Dictionary = state.get("progression", {})
            prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 2, 35.0, 2100, 75)
            state["progression"] = prog
            return state)

    var screen_after := LevelSelectScene.instantiate() as Control
    add_child_autofree(screen_after)
    await get_tree().process_frame

    var btn_02_after := screen_after.find_child("PlayBtn_level_02", true, false) as Button
    assert_not_null(btn_02_after)
    assert_false(btn_02_after.disabled, "Sector 02 should unlock after clearing Sector 01")

    if save != null:
        save.mutate(func(state: Dictionary) -> Dictionary:
            var prog: Dictionary = state.get("progression", {})
            prog["levels"] = prev_levels
            state["progression"] = prog
            return state)


func test_hud_level_complete_modal_shows_next_sector_button_for_level_01_only():
    var root := Node2D.new()
    var player := Node2D.new()
    player.name = "Player"
    player.position = Vector2(540, 1200)
    root.add_child(player)

    var run := RunDirector.new()
    run.name = "RunDirector"
    run.target = NodePath("../Player")
    run.level_id = LevelCatalog.LEVEL_01
    run.goal_x = 13340.0
    root.add_child(run)

    var hud := HudScene.instantiate() as Control
    hud.run_director = NodePath("../RunDirector")
    root.add_child(hud)
    add_child_autofree(root)

    await get_tree().process_frame
    await get_tree().process_frame

    EventBus.emit(Events.LEVEL_COMPLETED, {"level_id": LevelCatalog.LEVEL_01})
    await get_tree().process_frame
    var next_btn := hud.find_child("NextSectorBtn", true, false) as Button
    assert_not_null(next_btn, "Level 1 completion should show Next Sector CTA")

    # Completing the final sector (level_02) should not show NextSectorBtn.
    var info_02 := LevelCatalog.by_id(LevelCatalog.LEVEL_02)
    hud._show_level_complete_modal(info_02, 3, 32.0, 155, 220)
    await get_tree().process_frame
    var next_btn_02 := hud.find_child("NextSectorBtn", true, false) as Button
    assert_null(next_btn_02, "Final sector completion should omit Next Sector CTA")
