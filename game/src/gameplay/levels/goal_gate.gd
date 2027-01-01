## GoalGate
##
## Finish portal for curated levels. When the player enters, emits
## Events.LEVEL_COMPLETED on the EventBus once.
##
## Layer: gameplay.
class_name GoalGate
extends Area2D

const Events := preload("res://src/core/events.gd")

@export var level_id: String = "level_01"

var _triggered: bool = false
var _phase: float = 0.0


func _ready() -> void:
    collision_layer = 0
    collision_mask = 1
    body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
    _phase += delta * 3.2
    var ring := get_node_or_null("Ring")
    if ring is Polygon2D:
        (ring as Polygon2D).scale = Vector2.ONE * (1.0 + sin(_phase) * 0.05)


func _on_body_entered(body: Node) -> void:
    if _triggered or not body.is_in_group("player"):
        return
    _triggered = true
    set_deferred("monitoring", false)
    EventBus.emit(Events.LEVEL_COMPLETED, {
        "level_id": level_id,
        "position": global_position,
        "t_ms": Time.get_ticks_msec(),
    })
    print("GoalGate", "level completed id=%s" % level_id)
