## Pause UX, keyboard pause toggle, app auto-pause, and pause-safe timer tests.
extends "res://addons/gut/test.gd"

const Events := preload("res://src/core/events.gd")
const RunDirector := preload("res://src/gameplay/run/run_director.gd")
const HUD_SCENE := preload("res://src/presentation/hud/hud.tscn")

var _paused_events: Array = []
var _resumed_events: Array = []
var _input_pause_events: Array = []
var _input_tap_events: Array = []


func before_each():
    get_tree().paused = false
    Engine.time_scale = 1.0
    _paused_events = []
    _resumed_events = []
    _input_pause_events = []
    _input_tap_events = []
    EventBus.clear_all()


func after_each():
    get_tree().paused = false
    Engine.time_scale = 1.0
    EventBus.clear_all()


func _on_run_paused(payload: Dictionary) -> void:
    _paused_events.append(payload)


func _on_run_resumed(payload: Dictionary) -> void:
    _resumed_events.append(payload)


func _on_input_pause(payload: Dictionary) -> void:
    _input_pause_events.append(payload)


func _on_input_tap(payload: Dictionary) -> void:
    _input_tap_events.append(payload)


func _build_hud_and_director() -> Dictionary:
    var root := Node2D.new()
    var player := Node2D.new()
    player.name = "Player"
    player.position = Vector2(540, 1200)
    root.add_child(player)

    var run := RunDirector.new()
    run.name = "RunDirector"
    run.target = NodePath("../Player")
    root.add_child(run)

    var hud := HUD_SCENE.instantiate()
    hud.name = "HUD"
    hud.run_director = NodePath("../RunDirector")
    root.add_child(hud)

    add_child_autofree(root)
    return {"root": root, "run": run, "hud": hud}


func test_input_pause_toggles_pause_and_resume_on_hud():
    var ctx := _build_hud_and_director()
    var hud: Control = ctx["hud"]
    EventBus.subscribe(Events.RUN_PAUSED, _on_run_paused)
    EventBus.subscribe(Events.RUN_RESUMED, _on_run_resumed)

    await get_tree().process_frame
    await get_tree().process_frame

    EventBus.emit(Events.INPUT_PAUSE, {"device": "key"})
    assert_true(get_tree().paused, "INPUT_PAUSE should pause the scene tree")
    assert_true(hud.get_node("PauseModal").visible, "PauseModal should become visible")
    assert_eq(_paused_events.size(), 1, "RUN_PAUSED should fire once")

    EventBus.emit(Events.INPUT_PAUSE, {"device": "key"})
    assert_false(get_tree().paused, "Second INPUT_PAUSE should resume the scene tree")
    assert_false(hud.get_node("PauseModal").visible, "PauseModal should hide on resume")
    assert_eq(_resumed_events.size(), 1, "RUN_RESUMED should fire once")


func test_app_paused_auto_pauses_active_run_and_does_not_auto_resume():
    var ctx := _build_hud_and_director()
    var hud: Control = ctx["hud"]
    EventBus.subscribe(Events.RUN_PAUSED, _on_run_paused)
    EventBus.subscribe(Events.RUN_RESUMED, _on_run_resumed)

    await get_tree().process_frame
    await get_tree().process_frame

    EventBus.emit(Events.APP_PAUSED, {"reason": "background"})
    assert_true(get_tree().paused, "APP_PAUSED should auto-pause active run")
    assert_true(hud.get_node("PauseModal").visible, "PauseModal should open on APP_PAUSED")
    assert_eq(_paused_events.size(), 1, "RUN_PAUSED should emit once")

    EventBus.emit(Events.APP_PAUSED, {"reason": "focus_out"})
    assert_eq(_paused_events.size(), 1, "Duplicate APP_PAUSED while paused must be ignored")

    EventBus.emit(Events.APP_RESUMED, {"reason": "foreground"})
    assert_true(get_tree().paused, "APP_RESUMED must not auto-resume without user action")
    assert_eq(_resumed_events.size(), 0, "RUN_RESUMED should not fire on APP_RESUMED")


func test_pause_ignored_when_run_not_running():
    var ctx := _build_hud_and_director()
    var run: RunDirector = ctx["run"]
    var hud: Control = ctx["hud"]

    await get_tree().process_frame
    await get_tree().process_frame

    EventBus.emit(Events.LEVEL_COMPLETED, {"level_id": "level_01"})
    assert_eq(run.state(), RunDirector.State.LEVEL_COMPLETE)

    EventBus.emit(Events.INPUT_PAUSE, {"device": "key"})
    EventBus.emit(Events.APP_PAUSED, {"reason": "background"})
    assert_false(get_tree().paused, "Cannot pause after level completion")
    assert_false(hud.get_node("PauseModal").visible, "PauseModal must stay hidden after completion")


func test_pause_modal_includes_home_button():
    var ctx := _build_hud_and_director()
    var hud: Control = ctx["hud"]

    await get_tree().process_frame
    var home_btn := hud.get_node_or_null("PauseModal/Panel/V/HomeBtn")
    assert_not_null(home_btn, "PauseModal should expose a HomeBtn")
    assert_eq((home_btn as Button).text, "HOME", "HomeBtn label should be HOME")


func test_run_director_elapsed_excludes_paused_duration():
    var ctx := _build_hud_and_director()
    var run: RunDirector = ctx["run"]

    await get_tree().process_frame
    await get_tree().process_frame

    EventBus.emit(Events.RUN_PAUSED, {})
    run._pause_started_ms -= 5000
    EventBus.emit(Events.RUN_RESUMED, {})

    assert_lt(run.elapsed_s(), 2.0, "Paused duration should not count toward run elapsed_s()")


func test_input_system_allows_pause_but_blocks_tap_while_paused():
    EventBus.subscribe(Events.INPUT_PAUSE, _on_input_pause)
    EventBus.subscribe(Events.INPUT_TAP, _on_input_tap)

    get_tree().paused = true

    var tap_ev := InputEventKey.new()
    tap_ev.keycode = KEY_SPACE
    tap_ev.pressed = true
    InputSystem._unhandled_input(tap_ev)
    assert_eq(_input_tap_events.size(), 0, "INPUT_TAP must be suppressed while tree is paused")

    var pause_ev := InputEventKey.new()
    pause_ev.keycode = KEY_ESCAPE
    pause_ev.pressed = true
    InputSystem._unhandled_input(pause_ev)
    assert_eq(_input_pause_events.size(), 1, "INPUT_PAUSE must still fire while tree is paused")
