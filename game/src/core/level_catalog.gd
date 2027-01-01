## LevelCatalog
##
## Pure metadata, star rating evaluation, reward calculation, and
## progression persistence for curated SHIFT // ZERO levels.
##
## Layer: core.
extends RefCounted

const LEVEL_01 := "level_01"

const LEVELS := [
    {
        "id": LEVEL_01,
        "number": 1,
        "name": "SECTOR 01 · ZERO CALIBRATION",
        "scene": "res://src/gameplay/levels/level_01.tscn",
        "data": "res://data/levels/level_01.json",
        "par_time_s": 42.0,
        "total_coins": 30,
        "base_coins": 50,
        "base_xp": 100,
    },
]


static func all() -> Array:
    return LEVELS.duplicate(true)


static func by_id(level_id: String) -> Dictionary:
    for entry in LEVELS:
        if str(entry.get("id", "")) == level_id:
            return entry.duplicate(true)
    return {}


static func evaluate_stars(coins_collected: int, total_coins: int, elapsed_s: float, par_time_s: float) -> int:
    var stars := 1
    var safe_total := maxi(1, total_coins)
    var ratio := float(maxi(0, coins_collected)) / float(safe_total)
    if ratio >= 0.5:
        stars = 2
    if ratio >= 0.8 and elapsed_s <= par_time_s:
        stars = 3
    return stars


static func compute_rewards(level_id: String, stars: int) -> Dictionary:
    var info := by_id(level_id)
    var base_coins := int(info.get("base_coins", 50))
    var base_xp := int(info.get("base_xp", 100))
    var clamped_stars := clampi(stars, 1, 3)
    var bonus_coins := base_coins + (clamped_stars - 1) * 25
    var bonus_xp := base_xp + (clamped_stars - 1) * 40
    return {
        "coins": bonus_coins,
        "xp": bonus_xp,
    }


static func get_level_record(progression: Dictionary, level_id: String) -> Dictionary:
    var levels: Dictionary = progression.get("levels", {})
    var rec: Dictionary = levels.get(level_id, {})
    return {
        "completed": bool(rec.get("completed", false)),
        "best_stars": int(rec.get("best_stars", 0)),
        "best_time_s": float(rec.get("best_time_s", 0.0)),
        "best_score": int(rec.get("best_score", 0)),
        "clears": int(rec.get("clears", 0)),
    }


static func apply_level_completion(
    progression: Dictionary,
    level_id: String,
    stars: int,
    elapsed_s: float,
    score: int,
    bonus_coins: int
) -> Dictionary:
    var next := progression.duplicate(true)
    var levels: Dictionary = next.get("levels", {}).duplicate(true)
    var prev := get_level_record(next, level_id)
    var prev_time := float(prev.get("best_time_s", 0.0))
    var best_time := elapsed_s if (prev_time <= 0.0 or elapsed_s < prev_time) else prev_time
    levels[level_id] = {
        "completed": true,
        "best_stars": maxi(int(prev.get("best_stars", 0)), clampi(stars, 1, 3)),
        "best_time_s": best_time,
        "best_score": maxi(int(prev.get("best_score", 0)), score),
        "clears": int(prev.get("clears", 0)) + 1,
    }
    next["levels"] = levels
    next["total_coins"] = int(next.get("total_coins", 0)) + maxi(0, bonus_coins)
    return next
