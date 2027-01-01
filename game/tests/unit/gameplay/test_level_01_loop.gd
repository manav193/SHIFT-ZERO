## Level 1 playable loop unit tests.
extends "res://addons/gut/test.gd"

const Events := preload("res://src/core/events.gd")
const LevelLoader := preload("res://src/gameplay/levels/level_loader.gd")
const PlayerController := preload("res://src/gameplay/player/player.gd")
const RunDirector := preload("res://src/gameplay/run/run_director.gd")


func before_each():
    EventBus.clear_all()


func after_each():
    EventBus.clear_all()


func test_level_01_json_has_valid_structure_and_goal():
    var data := LevelLoader.load_level_json("res://data/levels/level_01.json")
    assert_false(data.is_empty(), "level_01.json should load")
    assert_eq(str(data.get("id", "")), "level_01")
    assert_gt(float(data.get("goal_x", 0.0)), float(data.get("start_x", 0.0)))
    assert_gt((data.get("obstacles", []) as Array).size(), 5)
    assert_gt((data.get("shift_gates", []) as Array).size(), 0)
    assert_eq((data.get("coins", []) as Array).size(), 30)


func test_player_gravity_shift_flips_direction_between_floor_and_ceiling():
    var player_scene := preload("res://src/gameplay/player/player.tscn")
    var player := player_scene.instantiate() as PlayerController
    player.control_mode = "gravity_shift"
    add_child_autofree(player)
    await get_tree().process_frame

    assert_eq(player.gravity_direction(), 1)
    player.set_gravity_direction(-1)
    assert_eq(player.gravity_direction(), -1)
    player.set_gravity_direction(1)
    assert_eq(player.gravity_direction(), 1)


func test_run_director_win_and_lose_are_mutually_exclusive():
    var root := Node2D.new()
    var player := Node2D.new()
    player.position = Vector2(540, 1200)
    root.add_child(player)

    var run := RunDirector.new()
    run.target = NodePath("../Player")
    run.level_id = "level_01"
    run.goal_x = 13340.0
    player.name = "Player"
    root.add_child(run)
    add_child_autofree(root)

    await get_tree().process_frame
    await get_tree().process_frame
    assert_true(run.is_running())

    EventBus.emit(Events.LEVEL_COMPLETED, {"level_id": "level_01"})
    assert_eq(run.state(), RunDirector.State.LEVEL_COMPLETE)

    # Subsequent obstacle hit must not overwrite LEVEL_COMPLETE.
    EventBus.emit(Events.RUN_FINISHED, {"cause": "obstacle"})
    assert_eq(run.state(), RunDirector.State.LEVEL_COMPLETE)
