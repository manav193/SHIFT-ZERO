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
