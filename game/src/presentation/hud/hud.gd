## HUD
##
## In-game overlay:
##   - Distance (top-center)
##   - Coins (top-right)
##   - Pause button (top-left)
##   - Modifier badge (below best, appears while a modifier is active)
##   - Pause modal (hidden by default)
##   - Game Over modal (hidden by default, shown on RUN_FINISHED)
##
## Reads live score/distance by polling RunDirector each frame. Reads best
## score from ISaveService at boot and on RUN_FINISHED. Persists a new
## best via SaveService.mutate.
##
## Layer: presentation.
extends Control

const Events := preload("res://src/core/events.gd")
const ProgressionRules := preload("res://src/core/progression_rules.gd")
const ProgressionContent := preload("res://src/core/progression_content.gd")
const ThemeCatalog := preload("res://src/core/theme_catalog.gd")
const RewardEconomy := preload("res://src/core/reward_economy.gd")
const LevelCatalog := preload("res://src/core/level_catalog.gd")
const PremiumUI := preload("res://src/presentation/ui/premium_ui.gd")
const _MAIN_MENU_PATH := "res://src/presentation/scenes/main_menu.tscn"
const _CHESTS_PATH := "res://src/presentation/scenes/chests.tscn"
const _GAME_WORLD_PATH := "res://src/gameplay/game_world/game_world.tscn"

@export var run_director: NodePath
@export var modifier_manager: NodePath

@onready var _top: Control = $Top
@onready var _score_label: Label = $Top/Score
@onready var _best_label: Label = $Top/Best
@onready var _distance_label: Label = $Top/Distance
@onready var _coins_label: Label = $Top/Coins
@onready var _player_level_label: Label = $Top/PlayerLevel
@onready var _run_level_label: Label = $Top/RunLevel
@onready var _run_level_notice: Label = $Top/RunLevelNotice
@onready var _pause_btn: Button = $Top/PauseBtn
@onready var _modifier_badge: Control = $Top/ModifierBadge
@onready var _modifier_label: Label = $Top/ModifierBadge/Label
@onready var _modifier_time: Label = $Top/ModifierBadge/Time
@onready var _boss_panel: Control = $Top/BossPanel
@onready var _boss_name: Label = $Top/BossPanel/V/Name
@onready var _boss_timer: ProgressBar = $Top/BossPanel/V/Timer
@onready var _boss_warning: Label = $Top/BossWarning
@onready var _boss_defeated: Label = $Top/BossDefeated
@onready var _pause_modal: Control = $PauseModal
@onready var _pause_panel: Control = $PauseModal/Panel
@onready var _pause_resume_btn: Button = $PauseModal/Panel/V/ResumeBtn
@onready var _pause_restart_btn: Button = $PauseModal/Panel/V/RestartBtn
@onready var _go_modal: Control = $GameOverModal
@onready var _go_dim: ColorRect = $GameOverModal/Dim
@onready var _go_panel: Control = $GameOverModal/Panel
@onready var _go_score: Label = $GameOverModal/Panel/V/Score
@onready var _go_best: Label = $GameOverModal/Panel/V/Best
@onready var _go_distance: Label = $GameOverModal/Panel/V/Distance
@onready var _go_coins: Label = $GameOverModal/Panel/V/Coins
@onready var _go_xp: Label = $GameOverModal/Panel/V/XP
@onready var _go_level: Label = $GameOverModal/Panel/V/Level
@onready var _go_level_bar: ProgressBar = $GameOverModal/Panel/V/LevelBar
@onready var _go_restart_btn: Button = $GameOverModal/Panel/V/RestartBtn

var _director: Node
var _mod_mgr: Node
var _best_score: int = 0
var _display_score: float = 0.0
var _target_score: int = 0
var _flash: ColorRect
var _run_coins: int = 0
var _run_powerups: int = 0
var _run_flips: int = 0
var _run_obstacles_avoided: int = 0
var _run_birds_avoided: int = 0
var _run_started_ms: int = 0
var _total_coins: int = 0
var _player_xp: int = 0
var _player_level: int = 1
var _last_run_level: int = 1
var _active_powerups: Dictionary = {}
var _coin_reward_mult: int = 1
var _xp_reward_mult: int = 1
var _go_home_btn: Button
var _go_rewards_btn: Button
var _pause_home_btn: Button
var _pause_started_ms: int = 0
var _level_progress_bar: ProgressBar
var _level_hint_label: Label
var _level_complete_modal: Control
var _active_shift_id: String = ""
var _active_shift_expires_ms: int = 0


func _ready() -> void:
    PremiumUI.style_tree(self)
    _director = get_node_or_null(run_director)
    _mod_mgr = get_node_or_null(modifier_manager)
    _pause_modal.visible = false
    _go_modal.visible = false
    _modifier_badge.visible = false
    _run_level_notice.visible = false
    _boss_panel.visible = false
    _boss_warning.visible = false
    _boss_defeated.visible = false
    _pause_btn.pressed.connect(_on_pause_pressed)
    _pause_resume_btn.pressed.connect(_on_resume_pressed)
    _pause_restart_btn.pressed.connect(_on_restart_pressed)
    _go_restart_btn.pressed.connect(_on_restart_pressed)
    _build_pause_actions()
    _build_result_actions()
    _wire_button(_pause_btn)
    _wire_button(_pause_resume_btn)
    _wire_button(_pause_restart_btn)
    _wire_button(_go_restart_btn)
    EventBus.subscribe(Events.INPUT_PAUSE, _on_input_pause)
    EventBus.subscribe(Events.APP_PAUSED, _on_app_paused)
    EventBus.subscribe(Events.RUN_FINISHED, _on_run_finished)
    EventBus.subscribe(Events.RUN_STARTED, _on_run_started)
    EventBus.subscribe(Events.PLAYER_GRAVITY_FLIPPED, _on_gravity_flipped)
    EventBus.subscribe(Events.OBSTACLE_AVOIDED, _on_obstacle_avoided)
    EventBus.subscribe(Events.COIN_COLLECTED, _on_coin_collected)
    EventBus.subscribe(Events.POWERUP_COLLECTED, _on_powerup_collected)
    EventBus.subscribe(Events.POWERUP_ACTIVATED, _on_powerup_activated)
    EventBus.subscribe(Events.POWERUP_EXPIRED, _on_powerup_expired)
    EventBus.subscribe(Events.SHIELD_USED, _on_shield_used)
    EventBus.subscribe(Events.MODIFIER_ACTIVATED, _on_modifier_activated)
    EventBus.subscribe(Events.MODIFIER_EXPIRED, _on_modifier_expired)
    EventBus.subscribe(Events.BOSS_WARNING, _on_boss_warning)
    EventBus.subscribe(Events.BOSS_STARTED, _on_boss_started)
    EventBus.subscribe(Events.BOSS_PROGRESS, _on_boss_progress)
    EventBus.subscribe(Events.BOSS_DEFEATED, _on_boss_defeated)
    EventBus.subscribe(Events.BOSS_FAILED, _on_boss_failed)
    EventBus.subscribe(Events.LEVEL_COMPLETED, _on_level_completed)
    _load_saved_progress()
    _best_label.text = "BEST %d" % _best_score
    _score_label.text = "0 m"
    _distance_label.text = ""
    _coins_label.text = "$ 0"
    _player_level_label.text = "LV %d  %s" % [_player_level, ProgressionRules.prestige_rank_for_level(_player_level).to_upper()]
    _update_run_level(0)
    _make_flash()
    _setup_level_hud()
    _apply_responsive_layout()


func _notification(what: int) -> void:
    if what == NOTIFICATION_RESIZED and is_node_ready():
        _apply_responsive_layout()


func _exit_tree() -> void:
    EventBus.unsubscribe(Events.INPUT_PAUSE, _on_input_pause)
    EventBus.unsubscribe(Events.APP_PAUSED, _on_app_paused)
    EventBus.unsubscribe(Events.RUN_FINISHED, _on_run_finished)
    EventBus.unsubscribe(Events.RUN_STARTED, _on_run_started)
    EventBus.unsubscribe(Events.PLAYER_GRAVITY_FLIPPED, _on_gravity_flipped)
    EventBus.unsubscribe(Events.OBSTACLE_AVOIDED, _on_obstacle_avoided)
    EventBus.unsubscribe(Events.COIN_COLLECTED, _on_coin_collected)
    EventBus.unsubscribe(Events.POWERUP_COLLECTED, _on_powerup_collected)
    EventBus.unsubscribe(Events.POWERUP_ACTIVATED, _on_powerup_activated)
    EventBus.unsubscribe(Events.POWERUP_EXPIRED, _on_powerup_expired)
    EventBus.unsubscribe(Events.SHIELD_USED, _on_shield_used)
    EventBus.unsubscribe(Events.MODIFIER_ACTIVATED, _on_modifier_activated)
    EventBus.unsubscribe(Events.MODIFIER_EXPIRED, _on_modifier_expired)
    EventBus.unsubscribe(Events.BOSS_WARNING, _on_boss_warning)
    EventBus.unsubscribe(Events.BOSS_STARTED, _on_boss_started)
    EventBus.unsubscribe(Events.BOSS_PROGRESS, _on_boss_progress)
    EventBus.unsubscribe(Events.BOSS_DEFEATED, _on_boss_defeated)
    EventBus.unsubscribe(Events.BOSS_FAILED, _on_boss_failed)
    EventBus.unsubscribe(Events.LEVEL_COMPLETED, _on_level_completed)


func _process(delta: float) -> void:
    if _director == null or _go_modal.visible or _pause_modal.visible:
        return
    if _level_complete_modal != null and _level_complete_modal.visible:
        return
    _target_score = _director.current_score()
    _display_score = lerpf(_display_score, float(_target_score), 1.0 - exp(-10.0 * delta))
    if abs(_display_score - float(_target_score)) < 0.05:
        _display_score = float(_target_score)
    var distance_m := int(_director.current_distance() / 100.0)
    if _director.has_method("is_level_mode") and _director.is_level_mode():
        var pct := int(round(_director.level_progress() * 100.0))
        _score_label.text = "%d%%" % pct
        if _level_progress_bar != null:
            _level_progress_bar.value = float(pct)
    else:
        _score_label.text = "%d m" % distance_m
    _distance_label.text = ""
    _update_run_level(distance_m)
    _update_powerup_badge()
    if _mod_mgr != null and _mod_mgr.has_method("active_id"):
        var id: String = _mod_mgr.active_id()
        if id != "" and _modifier_badge.visible:
            _modifier_time.text = "%.1fs" % _mod_mgr.active_remaining_s()
    elif _active_shift_id != "" and _modifier_badge.visible:
        var rem := maxf(0.0, float(_active_shift_expires_ms - Time.get_ticks_msec()) / 1000.0)
        _modifier_time.text = "%.1fs" % rem


func _can_pause() -> bool:
    if _pause_modal.visible or _go_modal.visible:
        return false
    if _level_complete_modal != null and _level_complete_modal.visible:
        return false
    if _director != null and _director.has_method("is_running") and not _director.is_running():
        return false
    return true


func _on_pause_pressed() -> void:
    if not _can_pause():
        return
    _pause_started_ms = Time.get_ticks_msec()
    get_tree().paused = true
    _pause_modal.visible = true
    _animate_modal(_pause_panel)
    EventBus.emit(Events.RUN_PAUSED, {})


func _on_resume_pressed() -> void:
    if not _pause_modal.visible:
        return
    if _pause_started_ms > 0 and _active_shift_expires_ms > 0:
        _active_shift_expires_ms += maxi(0, Time.get_ticks_msec() - _pause_started_ms)
    _pause_started_ms = 0
    _pause_modal.visible = false
    get_tree().paused = false
    EventBus.emit(Events.RUN_RESUMED, {})


func _on_input_pause(_payload: Dictionary) -> void:
    if _pause_modal.visible:
        _on_resume_pressed()
    else:
        _on_pause_pressed()


func _on_app_paused(_payload: Dictionary) -> void:
    _on_pause_pressed()


func _on_restart_pressed() -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    get_tree().reload_current_scene()


func _on_home_pressed() -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    var result: Result = SceneRouter.push(_MAIN_MENU_PATH)
    if not result.ok:
        push_error("HUD", "home failed: %s" % result.error)


func _on_rewards_pressed() -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    var result: Result = SceneRouter.push(_CHESTS_PATH)
    if not result.ok:
        push_error("HUD", "rewards failed: %s" % result.error)


func _on_run_finished(_payload: Dictionary) -> void:
    _flash_screen(Color(1.0, 1.0, 1.0, 0.55), 0.18)
    Engine.time_scale = 0.25
    await get_tree().create_timer(0.3, true, false, true).timeout
    Engine.time_scale = 1.0
    var current: int = 0 if _director == null else _director.current_score()
    var distance: int = 0 if _director == null else int(_director.current_distance())
    var distance_m := int(distance / 100.0)
    var new_best: bool = current > _best_score
    _persist_run_coins()
    var xp_earned := ProgressionRules.run_xp(distance_m, _run_coins, _run_powerups, current) * _xp_reward_mult
    var leveled := _persist_run_xp(xp_earned)
    _persist_run_stats(distance_m, current, xp_earned, _run_coins * _coin_reward_mult)
    if new_best:
        _best_score = current
        _persist_best_score(_best_score, distance)
    _best_label.text = "BEST %d" % _best_score
    _go_score.text = "%d" % current
    _go_best.text = "NEW BEST" if new_best else "BEST %d" % _best_score
    _go_distance.text = "%d m" % distance_m
    _go_coins.text = "COINS EARNED  +%d" % (_run_coins * _coin_reward_mult)
    _go_xp.text = "XP EARNED  +%d" % xp_earned
    _go_level.text = "LEVEL %d  %s%s" % [_player_level, ProgressionRules.prestige_rank_for_level(_player_level).to_upper(), "  LEVEL UP!" if leveled else ""]
    _update_level_bar()
    _go_modal.visible = true
    _animate_modal(_go_panel)
    _go_dim.modulate.a = 0.0
    create_tween().tween_property(_go_dim, "modulate:a", 1.0, 0.18)
    if leveled:
        _show_recent_level_reward()
    _modifier_badge.visible = false


func _on_modifier_activated(payload: Dictionary) -> void:
    var name: String = str(payload.get("display_name", "MOD"))
    var dur := float(payload.get("duration_s", 0.0))
    _active_shift_id = str(payload.get("id", ""))
    _active_shift_expires_ms = Time.get_ticks_msec() + int(dur * 1000.0)
    _modifier_label.text = name
    _modifier_time.text = "%.1fs" % dur
    _modifier_badge.visible = true


func _on_modifier_expired(_payload: Dictionary) -> void:
    _active_shift_id = ""
    _active_shift_expires_ms = 0
    _modifier_badge.visible = false


func _on_boss_warning(payload: Dictionary) -> void:
    _boss_warning.text = "WARNING\n%s  %d" % [str(payload.get("name", "BOSS")).to_upper(), int(payload.get("countdown", 0))]
    _boss_warning.visible = true
    _boss_warning.modulate.a = 1.0
    _boss_warning.scale = Vector2(0.96, 0.96)
    _boss_panel.visible = false


func _on_boss_started(payload: Dictionary) -> void:
    _boss_warning.visible = false
    _boss_defeated.visible = false
    _boss_panel.visible = true
    _boss_name.text = str(payload.get("name", "BOSS")).to_upper()
    _boss_timer.max_value = float(payload.get("duration_s", 1.0))
    _boss_timer.value = _boss_timer.max_value
    _animate_modal(_boss_panel)


func _on_boss_progress(payload: Dictionary) -> void:
    _boss_panel.visible = true
    _boss_timer.max_value = float(payload.get("duration_s", 1.0))
    _boss_timer.value = float(payload.get("remaining_s", 0.0))


func _on_boss_defeated(payload: Dictionary) -> void:
    _boss_panel.visible = false
    _boss_warning.visible = false
    _boss_defeated.text = "BOSS DEFEATED\n+%d COINS  +%d XP" % [int(payload.get("coins", 0)), int(payload.get("xp", 0))]
    _boss_defeated.visible = true
    _boss_defeated.modulate.a = 1.0
    _boss_defeated.scale = Vector2(0.88, 0.88)
    var tween := create_tween()
    tween.set_trans(Tween.TRANS_BACK)
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(_boss_defeated, "scale", Vector2.ONE, 0.18)
    tween.tween_interval(1.35)
    tween.tween_property(_boss_defeated, "modulate:a", 0.0, 0.25)
    tween.tween_callback(func() -> void: _boss_defeated.visible = false)
    _load_saved_progress()
    _coins_label.text = "$ %d" % _run_coins
    _player_level_label.text = "LV %d  %s" % [_player_level, ProgressionRules.prestige_rank_for_level(_player_level).to_upper()]


func _on_boss_failed(_payload: Dictionary) -> void:
    _boss_panel.visible = false
    _boss_warning.visible = false
    _boss_defeated.visible = false


func _on_coin_collected(payload: Dictionary) -> void:
    _run_coins += int(payload.get("value", 1))
    _coins_label.text = "$ %d" % _run_coins


func _on_powerup_collected(_payload: Dictionary) -> void:
    _run_powerups += 1


func _on_run_started(_payload: Dictionary) -> void:
    _run_coins = 0
    _run_powerups = 0
    _run_flips = 0
    _run_obstacles_avoided = 0
    _run_birds_avoided = 0
    _run_started_ms = Time.get_ticks_msec()
    _load_run_boosters()


func _on_gravity_flipped(_payload: Dictionary) -> void:
    _run_flips += 1


func _on_obstacle_avoided(payload: Dictionary) -> void:
    _run_obstacles_avoided += 1
    if str(payload.get("category", "")) == "bird":
        _run_birds_avoided += 1


func _on_powerup_activated(payload: Dictionary) -> void:
    var id := str(payload.get("id", ""))
    var duration_s := float(payload.get("duration_s", 0.0))
    if id == "":
        return
    _active_powerups[id] = Time.get_ticks_msec() + int(duration_s * 1000.0)
    _update_powerup_badge()


func _on_powerup_expired(payload: Dictionary) -> void:
    _active_powerups.erase(str(payload.get("id", "")))
    _update_powerup_badge()


func _on_shield_used(_payload: Dictionary) -> void:
    _active_powerups.erase("shield")
    _update_powerup_badge()


func _load_saved_progress() -> void:
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        return
    var r: Result = save.load_state()
    if not r.ok:
        return
    var state: Dictionary = r.value
    var stats: Dictionary = state.get("stats", {})
    var progression: Dictionary = state.get("progression", {})
    _best_score = int(stats.get("best_score", 0))
    _total_coins = int(progression.get("total_coins", 0))
    _player_xp = int(progression.get("player_xp", 0))
    _player_level = int(progression.get("player_level", ProgressionRules.level_for_total_xp(_player_xp)))


func _persist_best_score(score: int, distance: int) -> void:
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        return
    save.mutate(func(state: Dictionary) -> Dictionary:
        var stats: Dictionary = state.get("stats", {})
        stats["best_score"] = score
        stats["best_distance"] = float(distance)
        state["stats"] = stats
        return state)
    EventBus.emit(Events.BEST_SCORE_CHANGED, {"best_score": score})


func _persist_run_coins() -> void:
    if _run_coins <= 0:
        return
    var coins_to_add := _run_coins * _coin_reward_mult
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        _total_coins += coins_to_add
        return
    var result: Result = save.mutate(func(state: Dictionary) -> Dictionary:
        var progression: Dictionary = state.get("progression", {})
        progression["total_coins"] = int(progression.get("total_coins", 0)) + coins_to_add
        state["progression"] = progression
        return state)
    if result.ok:
        _total_coins += coins_to_add


func _persist_run_stats(distance_m: int, score: int, xp_earned: int, coins_earned: int) -> void:
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        return
    var run_time_s := int(maxi(0, Time.get_ticks_msec() - _run_started_ms) / 1000)
    save.mutate(func(state: Dictionary) -> Dictionary:
        var progression: Dictionary = ProgressionContent.ensure_progression(state.get("progression", {}))
        var stats: Dictionary = progression.get("player_stats", ProgressionContent.default_stats())
        stats["total_runs"] = int(stats.get("total_runs", 0)) + 1
        stats["total_deaths"] = int(stats.get("total_deaths", 0)) + 1
        stats["best_distance"] = maxi(int(stats.get("best_distance", 0)), distance_m)
        stats["best_score"] = maxi(int(stats.get("best_score", 0)), score)
        stats["total_play_time_s"] = int(stats.get("total_play_time_s", 0)) + run_time_s
        stats["gravity_flips"] = int(stats.get("gravity_flips", 0)) + _run_flips
        stats["obstacles_avoided"] = int(stats.get("obstacles_avoided", 0)) + _run_obstacles_avoided
        stats["birds_avoided"] = int(stats.get("birds_avoided", 0)) + _run_birds_avoided
        stats["coins_collected"] = int(stats.get("coins_collected", 0)) + _run_coins
        stats["powerups_collected"] = int(stats.get("powerups_collected", 0)) + _run_powerups
        stats["highest_run_level"] = maxi(int(stats.get("highest_run_level", 1)), _last_run_level)
        stats["longest_combo"] = maxi(int(stats.get("longest_combo", 0)), _run_obstacles_avoided)
        stats["total_distance"] = int(stats.get("total_distance", 0)) + distance_m
        stats["total_score"] = int(stats.get("total_score", 0)) + score
        stats["boss_attempts"] = int(stats.get("boss_attempts", 0)) + int(stats.get("bosses_seen", 0))
        stats["highest_prestige"] = ProgressionRules.prestige_rank_for_level(int(progression.get("player_level", 1)))
        stats["total_seasons_played"] = maxi(1, int(stats.get("total_seasons_played", 1)))
        progression["player_stats"] = stats
        var run := {
            "coins": _run_coins,
            "distance_m": distance_m,
            "highest_run_level": _last_run_level,
            "powerups": _run_powerups,
            "flips": _run_flips,
            "birds_avoided": _run_birds_avoided,
        }
        progression = ProgressionContent.update_daily_progress(progression, ProgressionContent.daily_counters(stats, run, progression))
        progression = ProgressionContent.update_achievements(progression)
        progression = ThemeCatalog.unlock_available(progression)
        progression = ProgressionContent.update_season_after_run(progression, xp_earned, coins_earned, score, distance_m)
        state["progression"] = progression
        return state)


func _persist_run_xp(xp_earned: int) -> bool:
    if xp_earned <= 0:
        return false
    var old_level := _player_level
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        _player_xp += xp_earned
        _player_level = ProgressionRules.level_for_total_xp(_player_xp)
        return _player_level > old_level
    var result: Result = save.mutate(func(state: Dictionary) -> Dictionary:
        var progression: Dictionary = state.get("progression", {})
        var next_xp := int(progression.get("player_xp", 0)) + xp_earned
        progression["player_xp"] = next_xp
        var next_level := ProgressionRules.level_for_total_xp(next_xp)
        progression["player_level"] = next_level
        progression["prestige_rank"] = ProgressionRules.prestige_rank_for_level(next_level)
        progression = ProgressionContent.apply_level_milestones(progression, old_level, next_level)
        state["progression"] = progression
        return state)
    if not result.ok:
        return false
    _player_xp += xp_earned
    _player_level = ProgressionRules.level_for_total_xp(_player_xp)
    _player_level_label.text = "LV %d  %s" % [_player_level, ProgressionRules.prestige_rank_for_level(_player_level).to_upper()]
    var leveled := _player_level > old_level
    if leveled:
        EventBus.emit(Events.PLAYER_LEVEL_UP, {"level": _player_level, "xp": _player_xp})
    return leveled


func _show_recent_level_reward() -> void:
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        return
    var loaded: Result = save.load_state()
    if not loaded.ok:
        return
    var progression: Dictionary = loaded.value.get("progression", {})
    var pending: Array = progression.get("pending_rewards", [])
    var now := Time.get_ticks_msec()
    for i in range(pending.size() - 1, -1, -1):
        var entry: Dictionary = pending[i]
        if not str(entry.get("source", "")).begins_with("Level "):
            continue
        if abs(now - int(entry.get("t_ms", 0))) > 5000:
            continue
        _boss_defeated.text = "MILESTONE REWARD\n%s\n%s" % [str(entry.get("source", "")).to_upper(), RewardEconomy.reward_text(entry.get("reward", {})).to_upper()]
        _boss_defeated.visible = true
        _boss_defeated.modulate.a = 1.0
        _boss_defeated.scale = Vector2(0.88, 0.88)
        var tween := create_tween()
        tween.set_trans(Tween.TRANS_BACK)
        tween.set_ease(Tween.EASE_OUT)
        tween.tween_property(_boss_defeated, "scale", Vector2.ONE, 0.18)
        tween.tween_interval(1.8)
        tween.tween_property(_boss_defeated, "modulate:a", 0.0, 0.25)
        tween.tween_callback(func() -> void: _boss_defeated.visible = false)
        return


func _update_level_bar() -> void:
    var need := ProgressionRules.required_xp_for_level(_player_level)
    var into := ProgressionRules.xp_into_level(_player_xp)
    _go_level_bar.max_value = need
    _go_level_bar.value = into


func _update_run_level(distance_m: int) -> void:
    var info := ProgressionRules.run_level_for_distance_m(distance_m)
    var level := int(info.level)
    var name := str(info.name)
    _run_level_label.text = "RUN LV %d  %s" % [level, name.to_upper()]
    if level != _last_run_level:
        _last_run_level = level
        _show_run_level_notice(level, name)
        EventBus.emit(Events.RUN_LEVEL_CHANGED, {"level": level, "name": name, "distance_m": distance_m})


func _show_run_level_notice(level: int, name: String) -> void:
    _run_level_notice.text = "RUN LEVEL %d  %s" % [level, name.to_upper()]
    _run_level_notice.visible = true
    _run_level_notice.modulate.a = 1.0
    _run_level_notice.scale = Vector2(0.9, 0.9)
    var tween := create_tween()
    tween.set_trans(Tween.TRANS_BACK)
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(_run_level_notice, "scale", Vector2.ONE, 0.18)
    tween.tween_interval(1.0)
    tween.tween_property(_run_level_notice, "modulate:a", 0.0, 0.25)
    tween.tween_callback(func() -> void: _run_level_notice.visible = false)


func _update_powerup_badge() -> void:
    if _modifier_badge.visible and _mod_mgr != null and _mod_mgr.has_method("active_id") and _mod_mgr.active_id() != "":
        return
    var now := Time.get_ticks_msec()
    for id in _active_powerups.keys():
        if id != "shield" and now >= int(_active_powerups[id]):
            _active_powerups.erase(id)
    if _active_powerups.has("shield"):
        _modifier_label.text = "SHIELD"
        _modifier_time.text = "READY"
        _modifier_badge.visible = true
        return
    for id in ["magnet", "double_score"]:
        if _active_powerups.has(id):
            _modifier_label.text = "MAGNET" if id == "magnet" else "2X SCORE"
            var remaining := maxf(0.0, float(int(_active_powerups[id]) - now) / 1000.0)
            _modifier_time.text = "%.1fs" % remaining
            _modifier_badge.visible = true
            return
    if _mod_mgr == null or not _mod_mgr.has_method("active_id") or _mod_mgr.active_id() == "":
        _modifier_badge.visible = false


func _make_flash() -> void:
    _flash = ColorRect.new()
    _flash.anchor_right = 1.0
    _flash.anchor_bottom = 1.0
    _flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _flash.color = Color(1.0, 1.0, 1.0, 0.0)
    add_child(_flash)


func _build_pause_actions() -> void:
    var parent := _pause_restart_btn.get_parent()
    if parent == null:
        return
    _pause_home_btn = Button.new()
    _pause_home_btn.name = "HomeBtn"
    _pause_home_btn.custom_minimum_size = Vector2(0, 104)
    _pause_home_btn.text = "HOME"
    _pause_home_btn.add_theme_font_size_override("font_size", 38)
    _pause_home_btn.pressed.connect(_on_home_pressed)
    parent.add_child(_pause_home_btn)
    PremiumUI.style_button(_pause_home_btn, Color(0.0, 0.82, 1.0, 1.0))
    _wire_button(_pause_home_btn)


func _build_result_actions() -> void:
    var parent := _go_restart_btn.get_parent()
    if parent == null:
        return
    _go_restart_btn.text = "RETRY"
    _go_home_btn = Button.new()
    _go_home_btn.custom_minimum_size = Vector2(0, 104)
    _go_home_btn.text = "HOME"
    _go_home_btn.add_theme_font_size_override("font_size", 38)
    _go_home_btn.pressed.connect(_on_home_pressed)
    parent.add_child(_go_home_btn)
    _go_rewards_btn = Button.new()
    _go_rewards_btn.custom_minimum_size = Vector2(0, 104)
    _go_rewards_btn.text = "REWARDS"
    _go_rewards_btn.add_theme_font_size_override("font_size", 38)
    _go_rewards_btn.pressed.connect(_on_rewards_pressed)
    parent.add_child(_go_rewards_btn)
    PremiumUI.style_button(_go_restart_btn, Color(1.0, 0.76, 0.05, 1.0))
    PremiumUI.style_button(_go_home_btn, Color(0.0, 0.82, 1.0, 1.0))
    PremiumUI.style_button(_go_rewards_btn, Color(1.0, 0.169, 0.839, 1.0))
    _wire_button(_go_home_btn)
    _wire_button(_go_rewards_btn)


func _apply_responsive_layout() -> void:
    var view := get_viewport_rect().size
    if view.x <= 0.0 or view.y <= 0.0:
        return
    var landscape := view.x > view.y
    var ui_scale := _responsive_ui_scale(view, landscape)
    var safe := _safe_margin()
    _top.scale = Vector2(ui_scale, ui_scale)
    _top.offset_left = safe.x
    _top.offset_top = safe.y
    _top.offset_right = -safe.x
    _top.offset_bottom = 430.0 * ui_scale
    _best_label.visible = false
    _player_level_label.visible = false
    _run_level_label.visible = false
    _distance_label.visible = false
    _set_label_size(_score_label, 76 if landscape else 70)
    _set_label_size(_distance_label, 30 if landscape else 28)
    _set_label_size(_best_label, 52 if landscape else 46)
    _set_label_size(_coins_label, 42 if landscape else 38)
    _set_label_size(_player_level_label, 38 if landscape else 34)
    _set_label_size(_run_level_label, 38 if landscape else 34)
    _set_label_size(_run_level_notice, 50 if landscape else 46)
    _pause_btn.custom_minimum_size = Vector2(116, 104) if landscape else Vector2(104, 96)
    if landscape:
        _score_label.offset_top = 16
        _score_label.offset_bottom = 104
        _distance_label.offset_top = 104
        _distance_label.offset_bottom = 106
        _coins_label.offset_top = 42
        _coins_label.offset_bottom = 96
    else:
        _score_label.offset_top = 20
        _score_label.offset_bottom = 108
        _distance_label.offset_top = 108
        _distance_label.offset_bottom = 110
        _coins_label.offset_top = 36
        _coins_label.offset_bottom = 88
    _layout_modal(_pause_panel, Vector2(620, 680) * ui_scale)
    _layout_modal(_go_panel, Vector2(760, 1080) * ui_scale)


func _responsive_ui_scale(view: Vector2, landscape: bool) -> float:
    var short_side: float = minf(view.x, view.y)
    var base := clampf(short_side / 900.0, 1.0, 1.35)
    return clampf(base + (0.18 if landscape else 0.08), 1.08, 1.55)


func _safe_margin() -> Vector2:
    var margin := Vector2(34.0, 34.0)
    if DisplayServer.get_name() != "headless":
        var safe_rect := DisplayServer.get_display_safe_area()
        var screen := DisplayServer.screen_get_size()
        if screen.x > 0 and screen.y > 0:
            margin.x = maxf(margin.x, float(safe_rect.position.x) * 1080.0 / float(screen.x))
            margin.y = maxf(margin.y, float(safe_rect.position.y) * 2400.0 / float(screen.y))
    return margin


func _set_label_size(label: Label, size_px: int) -> void:
    label.add_theme_font_size_override("font_size", size_px)


func _layout_modal(panel: Control, size_px: Vector2) -> void:
    panel.offset_left = -size_px.x * 0.5
    panel.offset_right = size_px.x * 0.5
    panel.offset_top = -size_px.y * 0.5
    panel.offset_bottom = size_px.y * 0.5


func _flash_screen(color: Color, duration: float) -> void:
    if _flash == null:
        return
    _flash.color = color
    var tween := create_tween()
    tween.tween_property(_flash, "color:a", 0.0, duration)


func _animate_modal(panel: Control) -> void:
    panel.scale = Vector2(0.86, 0.86)
    panel.modulate.a = 0.0
    var tween := create_tween()
    tween.set_trans(Tween.TRANS_BACK)
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(panel, "scale", Vector2.ONE, 0.22)
    tween.parallel().tween_property(panel, "modulate:a", 1.0, 0.16)


func _wire_button(button: Button) -> void:
    button.mouse_entered.connect(func() -> void: _button_to(button, Vector2(1.04, 1.04), 0.08))
    button.mouse_exited.connect(func() -> void: _button_to(button, Vector2.ONE, 0.10))
    button.button_down.connect(func() -> void: _button_to(button, Vector2(0.94, 0.94), 0.05))
    button.button_up.connect(func() -> void: _button_to(button, Vector2(1.04, 1.04), 0.08))


func _button_to(button: Button, target_scale: Vector2, duration: float) -> void:
    var tween := create_tween()
    tween.set_trans(Tween.TRANS_QUAD)
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(button, "scale", target_scale, duration)


func _load_run_boosters() -> void:
    _coin_reward_mult = 1
    _xp_reward_mult = 1
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        return
    var loaded: Result = save.load_state()
    if not loaded.ok:
        return
    var state: Dictionary = loaded.value
    var progression: Dictionary = RewardEconomy.ensure_progression(state.get("progression", {}))
    var active: Array = progression.get("active_run_boosters", [])
    _coin_reward_mult = 2 if active.has("coin_booster") else 1
    _xp_reward_mult = 2 if active.has("xp_booster") else 1


func _setup_level_hud() -> void:
    if _director == null or not _director.has_method("is_level_mode") or not _director.is_level_mode():
        return
    _level_progress_bar = ProgressBar.new()
    _level_progress_bar.anchor_left = 0.25
    _level_progress_bar.anchor_right = 0.75
    _level_progress_bar.offset_top = 114.0
    _level_progress_bar.offset_bottom = 132.0
    _level_progress_bar.max_value = 100.0
    _level_progress_bar.value = 0.0
    _level_progress_bar.show_percentage = false
    PremiumUI.style_progress(_level_progress_bar)
    _top.add_child(_level_progress_bar)

    _level_hint_label = PremiumUI.label("TAP / SPACE TO SHIFT GRAVITY", 28, PremiumUI.CYAN)
    _level_hint_label.anchor_left = 0.1
    _level_hint_label.anchor_right = 0.9
    _level_hint_label.anchor_top = 0.78
    _level_hint_label.anchor_bottom = 0.85
    add_child(_level_hint_label)
    var tween := create_tween()
    tween.tween_interval(3.0)
    tween.tween_property(_level_hint_label, "modulate:a", 0.0, 0.5)
    tween.tween_callback(func() -> void:
        if is_instance_valid(_level_hint_label):
            _level_hint_label.visible = false)


func _on_level_completed(payload: Dictionary) -> void:
    _flash_screen(Color(0.27, 1.0, 0.42, 0.45), 0.22)
    _modifier_badge.visible = false
    var level_id := str(payload.get("level_id", LevelCatalog.LEVEL_01))
    var info := LevelCatalog.by_id(level_id)
    var total_coins := int(info.get("total_coins", 30))
    var par_time_s := float(info.get("par_time_s", 42.0))
    var elapsed_s: float = 0.0 if _director == null else float(_director.elapsed_s())
    var score: int = 0 if _director == null else int(_director.current_score())
    var stars := LevelCatalog.evaluate_stars(_run_coins, total_coins, elapsed_s, par_time_s)
    var rewards := LevelCatalog.compute_rewards(level_id, stars)
    var bonus_coins := int(rewards.get("coins", 50))
    var bonus_xp := int(rewards.get("xp", 100))
    _persist_run_coins()
    _persist_run_xp(bonus_xp)
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save != null:
        save.mutate(func(state: Dictionary) -> Dictionary:
            var progression: Dictionary = ProgressionContent.ensure_progression(state.get("progression", {}))
            progression = LevelCatalog.apply_level_completion(progression, level_id, stars, elapsed_s, score, bonus_coins)
            state["progression"] = progression
            return state)
    _show_level_complete_modal(info, stars, elapsed_s, _run_coins + bonus_coins, bonus_xp)


func _show_level_complete_modal(info: Dictionary, stars: int, elapsed_s: float, coins_earned: int, xp_earned: int) -> void:
    if _level_complete_modal != null and is_instance_valid(_level_complete_modal):
        _level_complete_modal.queue_free()
    _level_complete_modal = Control.new()
    _level_complete_modal.name = "LevelCompleteModal"
    _level_complete_modal.process_mode = Node.PROCESS_MODE_ALWAYS
    _level_complete_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(_level_complete_modal)

    var dim := ColorRect.new()
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    dim.color = Color(0.0, 0.0, 0.0, 0.68)
    _level_complete_modal.add_child(dim)

    var panel := PanelContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_top = 0.5
    panel.anchor_right = 0.5
    panel.anchor_bottom = 0.5
    var view := get_viewport_rect().size
    var modal_w := minf(740.0, maxf(320.0, view.x - 48.0))
    var modal_h := minf(920.0, maxf(420.0, view.y - 48.0))
    _layout_modal(panel, Vector2(modal_w, modal_h))
    PremiumUI.style_panel(panel, PremiumUI.GREEN)
    _level_complete_modal.add_child(panel)

    var v := VBoxContainer.new()
    v.alignment = BoxContainer.ALIGNMENT_CENTER
    v.add_theme_constant_override("separation", 14)
    panel.add_child(v)

    v.add_child(PremiumUI.label("SECTOR CLEAR", 52, PremiumUI.GREEN))
    v.add_child(PremiumUI.label(str(info.get("name", "SECTOR 01")).to_upper(), 22, Color(0.75, 0.88, 1.0, 1.0)))
    var star_text := ""
    for i in 3:
        star_text += "★ " if i < stars else "☆ "
    v.add_child(PremiumUI.label(star_text.strip_edges(), 48, PremiumUI.GOLD))
    v.add_child(PremiumUI.label("TIME  %.1fs  ·  COINS  +%d  ·  XP  +%d" % [elapsed_s, coins_earned, xp_earned], 24, Color.WHITE))

    var next_id := LevelCatalog.next_level_id(str(info.get("id", "")))
    if next_id != "":
        var next_info := LevelCatalog.by_id(next_id)
        var next_scene := str(next_info.get("scene", ""))
        var next_btn := PremiumUI.button(
            "NEXT SECTOR",
            str(next_info.get("name", "NEXT SECTOR")).to_upper(),
            PremiumUI.GOLD,
            func() -> void: _on_next_sector_pressed(next_scene)
        )
        next_btn.name = "NextSectorBtn"
        next_btn.custom_minimum_size = Vector2(0, 88)
        _wire_button(next_btn)
        v.add_child(next_btn)

    var replay_btn := PremiumUI.button("PLAY AGAIN", "", PremiumUI.GREEN, _on_restart_pressed)
    replay_btn.custom_minimum_size = Vector2(0, 74)
    _wire_button(replay_btn)
    var endless_btn := PremiumUI.button("ENDLESS RUN", "", PremiumUI.CYAN, _on_endless_pressed)
    endless_btn.custom_minimum_size = Vector2(0, 74)
    _wire_button(endless_btn)
    var home_btn := PremiumUI.button("HOME", "", PremiumUI.PINK, _on_home_pressed)
    home_btn.custom_minimum_size = Vector2(0, 74)
    _wire_button(home_btn)
    v.add_child(replay_btn)
    v.add_child(endless_btn)
    v.add_child(home_btn)
    _animate_modal(panel)


func _on_next_sector_pressed(scene_path: String) -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    var result: Result = SceneRouter.push(scene_path)
    if not result.ok:
        push_error("HUD", "next sector failed: %s" % result.error)


func _on_endless_pressed() -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    var result: Result = SceneRouter.push(_GAME_WORLD_PATH)
    if not result.ok:
        push_error("HUD", "endless failed: %s" % result.error)
