## LevelCatalog unit tests.
extends "res://addons/gut/test.gd"

const LevelCatalog := preload("res://src/core/level_catalog.gd")


func test_evaluate_stars_thresholds():
    assert_eq(LevelCatalog.evaluate_stars(0, 30, 50.0, 42.0), 1)
    assert_eq(LevelCatalog.evaluate_stars(15, 30, 50.0, 42.0), 2)
    assert_eq(LevelCatalog.evaluate_stars(24, 30, 50.0, 42.0), 2)
    assert_eq(LevelCatalog.evaluate_stars(24, 30, 35.0, 42.0), 3)


func test_compute_rewards_scales_with_stars():
    var r1 := LevelCatalog.compute_rewards(LevelCatalog.LEVEL_01, 1)
    var r3 := LevelCatalog.compute_rewards(LevelCatalog.LEVEL_01, 3)
    assert_gt(int(r3.coins), int(r1.coins))
    assert_gt(int(r3.xp), int(r1.xp))


func test_apply_level_completion_keeps_best_stars_and_fastest_time():
    var prog := {}
    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 3, 30.5, 2500, 100)
    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 1, 45.0, 1200, 50)
    var rec := LevelCatalog.get_level_record(prog, LevelCatalog.LEVEL_01)
    assert_true(bool(rec.completed))
    assert_eq(int(rec.best_stars), 3)
    assert_almost_eq(float(rec.best_time_s), 30.5, 0.01)
    assert_eq(int(rec.best_score), 2500)
    assert_eq(int(rec.clears), 2)
    assert_eq(int(prog.total_coins), 150)


func test_unlock_progression_gates_sector_02_on_sector_01():
    var prog := {}
    assert_true(LevelCatalog.is_unlocked(prog, LevelCatalog.LEVEL_01))
    assert_false(LevelCatalog.is_unlocked(prog, LevelCatalog.LEVEL_02))
    assert_false(LevelCatalog.is_unlocked(prog, "nonexistent"))

    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 2, 34.0, 2000, 75)
    assert_true(LevelCatalog.is_unlocked(prog, LevelCatalog.LEVEL_02))


func test_next_level_id_and_star_totals():
    assert_eq(LevelCatalog.next_level_id(LevelCatalog.LEVEL_01), LevelCatalog.LEVEL_02)
    assert_eq(LevelCatalog.next_level_id(LevelCatalog.LEVEL_02), "")
    assert_eq(LevelCatalog.max_stars(), 6)

    var prog := {}
    assert_eq(LevelCatalog.total_stars(prog), 0)
    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 2, 35.0, 1800, 75)
    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_02, 3, 31.0, 2900, 125)
    assert_eq(LevelCatalog.total_stars(prog), 5)


func test_recommended_level_advances_after_clear():
    var prog := {}
    assert_eq(str(LevelCatalog.recommended_level(prog).get("id", "")), LevelCatalog.LEVEL_01)

    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_01, 1, 41.0, 1500, 50)
    assert_eq(str(LevelCatalog.recommended_level(prog).get("id", "")), LevelCatalog.LEVEL_02)

    prog = LevelCatalog.apply_level_completion(prog, LevelCatalog.LEVEL_02, 3, 33.0, 3100, 125)
    assert_eq(str(LevelCatalog.recommended_level(prog).get("id", "")), LevelCatalog.LEVEL_02)
