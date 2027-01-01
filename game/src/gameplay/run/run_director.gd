## RunDirector
##
## Owns the lifecycle of a single run:
##   READY     -> INPUT_TAP  -> RUNNING
##   RUNNING   -> RUN_FINISHED (from Obstacle) -> GAME_OVER
##   GAME_OVER -> INPUT_TAP (after cooldown) -> reload scene
##
## Score & distance:
##   distance = max(0, target.x - start_x)
##   score    = floor(distance / score_distance_per_point)
##   Both exposed live via current_score() / current_distance().
##
## Restart uses `get_tree().reload_current_scene()` -- a clean scene reset.
##
## Layer: gameplay.
class_name RunDirector
extends Node

const GameplayConfig := preload("res://src/gameplay/gameplay_config.gd")
const Events := preload("res://src/core/events.gd")

enum State { READY, RUNNING, GAME_OVER, LEVEL_COMPLETE }

## Node whose X-position measures distance. Usually the Player.
@export var target: NodePath
@export var auto_start_on_ready: bool = true
@export var level_id: String = ""
@export var goal_x: float = 0.0

var _target: Node2D
var _state: int = State.READY
var _start_x: float = 0.0
var _run_start_t_ms: int = 0
var _game_over_t_ms: int = 0
var _paused: bool = false
var _pause_started_ms: int = 0

var _distance_per_point: float = 4.0
var _restart_cooldown_ms: int = 500
var _score_bonus: int = 0
var _double_score_active: bool = false
var _double_score_start_distance: float = 0.0


func _ready() -> void:
    _reload_tunables()
    _resolve_target()
    if _target != null:
        _start_x = _target.position.x
    EventBus.subscribe(Events.INPUT_TAP, _on_input_tap)
    EventBus.subscribe(Events.RUN_FINISHED, _on_run_finished)
    EventBus.subscribe(Events.RUN_PAUSED, _on_run_paused)
    EventBus.subscribe(Events.RUN_RESUMED, _on_run_resumed)
    EventBus.subscribe(Events.LEVEL_COMPLETED, _on_level_completed)
    EventBus.subscribe(Events.REMOTE_CONFIG_ACTIVATED, _on_remote_config_activated)
    EventBus.subscribe(Events.POWERUP_ACTIVATED, _on_powerup_activated)
    EventBus.subscribe(Events.POWERUP_EXPIRED, _on_powerup_expired)
    print("Run", "director ready. state=READY start_x=%.0f" % _start_x)
    if auto_start_on_ready:
        call_deferred("_auto_start_if_ready")


func _exit_tree() -> void:
    EventBus.unsubscribe(Events.INPUT_TAP, _on_input_tap)
    EventBus.unsubscribe(Events.RUN_FINISHED, _on_run_finished)
    EventBus.unsubscribe(Events.RUN_PAUSED, _on_run_paused)
    EventBus.unsubscribe(Events.RUN_RESUMED, _on_run_resumed)
    EventBus.unsubscribe(Events.LEVEL_COMPLETED, _on_level_completed)
    EventBus.unsubscribe(Events.REMOTE_CONFIG_ACTIVATED, _on_remote_config_activated)
    EventBus.unsubscribe(Events.POWERUP_ACTIVATED, _on_powerup_activated)
    EventBus.unsubscribe(Events.POWERUP_EXPIRED, _on_powerup_expired)


## Read-only view of current state -- exposed for tests + HUD.
func state() -> int:
    return _state


func is_running() -> bool:
    return _state == State.RUNNING


func is_level_mode() -> bool:
    return level_id != "" and goal_x > _start_x


func level_progress() -> float:
    if not is_level_mode():
        return 0.0
    var span := maxf(1.0, goal_x - _start_x)
    return clampf(_current_distance() / span, 0.0, 1.0)


func elapsed_s() -> float:
    if _run_start_t_ms <= 0:
        return 0.0
    var reference_ms: int = _pause_started_ms if _paused else Time.get_ticks_msec()
    return maxf(0.0, float(reference_ms - _run_start_t_ms) / 1000.0)


func current_distance() -> float:
    return _current_distance()


func current_score() -> int:
    return _base_score() + _score_bonus + _active_double_score_bonus()


func _on_input_tap(_payload: Dictionary) -> void:
    match _state:
        State.READY:
            _begin_running()
        State.GAME_OVER:
            var now: int = Time.get_ticks_msec()
            if now - _game_over_t_ms >= _restart_cooldown_ms:
                _restart()


func _begin_running() -> void:
    if _state == State.RUNNING:
        return
    _state = State.RUNNING
    _run_start_t_ms = Time.get_ticks_msec()
    _paused = false
    _pause_started_ms = 0
    _score_bonus = 0
    _double_score_active = false
    _double_score_start_distance = _current_distance()
    print("Run", "state=RUNNING")
    # Deferred so RUN_STARTED subscribers activate AFTER the current
    # INPUT_TAP iteration completes.
    EventBus.call_deferred("emit", Events.RUN_STARTED, {"t_ms": _run_start_t_ms, "level_id": level_id})


func _auto_start_if_ready() -> void:
    if _state == State.READY:
        _begin_running()


func _on_run_paused(_payload: Dictionary) -> void:
    if _state != State.RUNNING or _paused:
        return
    _paused = true
    _pause_started_ms = Time.get_ticks_msec()


func _on_run_resumed(_payload: Dictionary) -> void:
    if not _paused:
        return
    var paused_duration_ms: int = maxi(0, Time.get_ticks_msec() - _pause_started_ms)
    _run_start_t_ms += paused_duration_ms
    _paused = false
    _pause_started_ms = 0


func _on_run_finished(payload: Dictionary) -> void:
    if _state != State.RUNNING:
        return
    _state = State.GAME_OVER
    _paused = false
    _pause_started_ms = 0
    _game_over_t_ms = Time.get_ticks_msec()
    var distance: float = _current_distance()
    _bank_double_score_bonus()
    var score: int = current_score()
    print("Run", "state=GAME_OVER distance=%.0f score=%d cause=%s" % [
        distance, score, str(payload.get("cause", "?")),
    ])


func _on_level_completed(payload: Dictionary) -> void:
    if _state != State.RUNNING:
        return
    _state = State.LEVEL_COMPLETE
    _paused = false
    _pause_started_ms = 0
    _bank_double_score_bonus()
    Engine.time_scale = 1.0
    print("Run", "state=LEVEL_COMPLETE level=%s score=%d elapsed=%.2fs" % [
        str(payload.get("level_id", level_id)), current_score(), elapsed_s(),
    ])


func _restart() -> void:
    print("Run", "restart requested -- reloading scene")
    # Reset time_scale in case a modifier left it altered.
    Engine.time_scale = 1.0
    get_tree().reload_current_scene()


func _current_distance() -> float:
    if _target == null:
        return 0.0
    return maxf(0.0, _target.position.x - _start_x)


func _base_score() -> int:
    return int(_current_distance() / maxf(0.001, _distance_per_point))


func _active_double_score_bonus() -> int:
    if not _double_score_active:
        return 0
    var bonus_distance := maxf(0.0, _current_distance() - _double_score_start_distance)
    return int(bonus_distance / maxf(0.001, _distance_per_point))


func _bank_double_score_bonus() -> void:
    if not _double_score_active:
        return
    _score_bonus += _active_double_score_bonus()
    _double_score_active = false
    _double_score_start_distance = _current_distance()


func _resolve_target() -> void:
    if target.is_empty():
        push_warning("Run", "director has no target assigned")
        return
    var n := get_node_or_null(target)
    if n is Node2D:
        _target = n


func _reload_tunables() -> void:
    _distance_per_point = GameplayConfig.get_float("score_distance_per_point")
    _restart_cooldown_ms = GameplayConfig.get_int("run_restart_tap_cooldown_ms")


func _on_remote_config_activated(_payload: Dictionary) -> void:
    _reload_tunables()


func _on_powerup_activated(payload: Dictionary) -> void:
    if _state != State.RUNNING or str(payload.get("id", "")) != "double_score":
        return
    _bank_double_score_bonus()
    _double_score_active = true
    _double_score_start_distance = _current_distance()


func _on_powerup_expired(payload: Dictionary) -> void:
    if str(payload.get("id", "")) == "double_score":
        _bank_double_score_bonus()
