## ShiftGate
##
## Curated rule-changing portal for levels. Passing through activates a timed
## modifier (low_gravity, slow_motion, speed_burst) via EventBus and cleanly
## expires it after duration_s.
##
## Layer: gameplay.
class_name ShiftGate
extends Area2D

const Events := preload("res://src/core/events.gd")

@export_enum("low_gravity", "slow_motion", "speed_burst") var modifier_id: String = "low_gravity"
@export var duration_s: float = 5.0
@export var scale_value: float = 0.5

var _triggered: bool = false
var _active: bool = false
var _remaining_s: float = 0.0
var _phase: float = 0.0


func _ready() -> void:
    collision_layer = 0
    collision_mask = 1
    body_entered.connect(_on_body_entered)
    EventBus.subscribe(Events.RUN_FINISHED, _on_run_ended)
    EventBus.subscribe(Events.LEVEL_COMPLETED, _on_run_ended)
    _apply_visual_color()


func _exit_tree() -> void:
    EventBus.unsubscribe(Events.RUN_FINISHED, _on_run_ended)
    EventBus.unsubscribe(Events.LEVEL_COMPLETED, _on_run_ended)
    _deactivate_if_active()


func _process(delta: float) -> void:
    _phase += delta * 4.0
    var beam := get_node_or_null("Beam")
    if beam is ColorRect and not _triggered:
        (beam as ColorRect).modulate.a = 0.65 + sin(_phase) * 0.25
    if _active:
        var real_delta := delta / maxf(0.01, Engine.time_scale)
        _remaining_s -= real_delta
        if _remaining_s <= 0.0:
            _expire()


func _on_body_entered(body: Node) -> void:
    if _triggered or not body.is_in_group("player"):
        return
    _triggered = true
    _active = true
    _remaining_s = duration_s
    set_deferred("monitoring", false)
    var params := _params_for_modifier()
    if modifier_id == "slow_motion":
        Engine.time_scale = scale_value
    EventBus.emit(Events.MODIFIER_ACTIVATED, {
        "id": modifier_id,
        "display_name": _display_name(),
        "duration_s": duration_s,
        "params": params,
    })
    var beam := get_node_or_null("Beam")
    if beam is ColorRect:
        (beam as ColorRect).modulate.a = 0.15


func _expire() -> void:
    if not _active:
        return
    _active = false
    if modifier_id == "slow_motion":
        Engine.time_scale = 1.0
    EventBus.emit(Events.MODIFIER_EXPIRED, {"id": modifier_id})


func _deactivate_if_active() -> void:
    if _active:
        _expire()


func _on_run_ended(_payload: Dictionary) -> void:
    _deactivate_if_active()


func _params_for_modifier() -> Dictionary:
    match modifier_id:
        "low_gravity":
            return {"gravity_scale": scale_value}
        "slow_motion":
            return {"time_scale": scale_value}
        "speed_burst":
            return {"speed_scale": scale_value}
        _:
            return {}


func _display_name() -> String:
    match modifier_id:
        "low_gravity":
            return "LOW G"
        "slow_motion":
            return "SLOW-MO"
        "speed_burst":
            return "SPEED+"
        _:
            return "SHIFT"


func _apply_visual_color() -> void:
    var color := Color(0.0, 0.941, 1.0, 1.0)
    if modifier_id == "slow_motion":
        color = Color(0.58, 0.24, 1.0, 1.0)
    elif modifier_id == "speed_burst":
        color = Color(1.0, 0.76, 0.05, 1.0)
    var beam := get_node_or_null("Beam")
    if beam is ColorRect:
        (beam as ColorRect).color = Color(color.r, color.g, color.b, 0.32)
    var core := get_node_or_null("Core")
    if core is ColorRect:
        (core as ColorRect).color = Color(color.r, color.g, color.b, 0.92)
