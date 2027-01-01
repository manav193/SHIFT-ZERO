## LevelLoader
##
## Instantiates curated level geometry (obstacles, coins, powerups,
## ShiftGates, and GoalGate) from a JSON level definition.
##
## Layer: gameplay.
class_name LevelLoader
extends Node2D

const COIN_SCENE := preload("res://src/gameplay/collectibles/coin.tscn")
const POWERUP_SCENE := preload("res://src/gameplay/collectibles/powerup.tscn")
const SHIFT_GATE_SCENE := preload("res://src/gameplay/levels/shift_gate.tscn")
const GOAL_GATE_SCENE := preload("res://src/gameplay/levels/goal_gate.tscn")

const _OBSTACLE_SCENES := {
    "floor_spike": preload("res://src/gameplay/obstacles/floor_spike.tscn"),
    "ceiling_spike": preload("res://src/gameplay/obstacles/ceiling_spike.tscn"),
    "static_block": preload("res://src/gameplay/obstacles/static_block.tscn"),
    "floating_block": preload("res://src/gameplay/obstacles/floating_block.tscn"),
    "vertical_column": preload("res://src/gameplay/obstacles/vertical_column.tscn"),
}

@export var level_data_path: String = "res://data/levels/level_01.json"

var _level_data: Dictionary = {}


func _ready() -> void:
    _level_data = load_level_json(level_data_path)
    if _level_data.is_empty():
        push_error("LevelLoader", "failed to load level data: %s" % level_data_path)
        return
    _build_level(_level_data)


static func load_level_json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {}
    var parsed: Variant = JSON.parse_string(f.get_as_text())
    f.close()
    if parsed is Dictionary:
        return parsed
    return {}


func level_data() -> Dictionary:
    return _level_data


func _build_level(data: Dictionary) -> void:
    _spawn_obstacles(data.get("obstacles", []))
    _spawn_shift_gates(data.get("shift_gates", []))
    _spawn_powerups(data.get("powerups", []))
    _spawn_coins(data.get("coins", []))
    _spawn_goal(str(data.get("id", "level_01")), float(data.get("goal_x", 13340.0)))


func _spawn_obstacles(entries: Array) -> void:
    for item in entries:
        if not (item is Dictionary):
            continue
        var type_id := str(item.get("type", ""))
        if not _OBSTACLE_SCENES.has(type_id):
            continue
        var scene: PackedScene = _OBSTACLE_SCENES[type_id]
        var obs := scene.instantiate() as Node2D
        obs.position = Vector2(float(item.get("x", 0.0)), float(item.get("y", 1200.0)))
        var sc: Variant = item.get("scale", [1.0, 1.0])
        if sc is Array and (sc as Array).size() >= 2:
            obs.scale = Vector2(float(sc[0]), float(sc[1]))
        if obs is Obstacle:
            (obs as Obstacle).obstacle_id = type_id
        add_child(obs)


func _spawn_shift_gates(entries: Array) -> void:
    for item in entries:
        if not (item is Dictionary):
            continue
        var gate := SHIFT_GATE_SCENE.instantiate() as ShiftGate
        if gate == null:
            continue
        gate.position = Vector2(float(item.get("x", 0.0)), 1200.0)
        gate.modifier_id = str(item.get("modifier_id", "low_gravity"))
        gate.duration_s = float(item.get("duration_s", 5.0))
        gate.scale_value = float(item.get("scale_value", 0.5))
        add_child(gate)


func _spawn_powerups(entries: Array) -> void:
    for item in entries:
        if not (item is Dictionary):
            continue
        var p := POWERUP_SCENE.instantiate() as PowerupCollectible
        if p == null:
            continue
        p.position = Vector2(float(item.get("x", 0.0)), float(item.get("y", 1200.0)))
        p.powerup_id = str(item.get("id", "shield"))
        p.duration_s = float(item.get("duration_s", 0.0))
        add_child(p)


func _spawn_coins(entries: Array) -> void:
    for item in entries:
        if not (item is Dictionary):
            continue
        var coin := COIN_SCENE.instantiate() as Node2D
        coin.position = Vector2(float(item.get("x", 0.0)), float(item.get("y", 1200.0)))
        add_child(coin)


func _spawn_goal(id: String, x_pos: float) -> void:
    var goal := GOAL_GATE_SCENE.instantiate() as GoalGate
    if goal == null:
        return
    goal.position = Vector2(x_pos, 1200.0)
    goal.level_id = id
    add_child(goal)
