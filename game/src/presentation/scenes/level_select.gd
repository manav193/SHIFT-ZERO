## LevelSelect
##
## Campaign sector browser displaying unlock status, modifier previews,
## star ratings, best times, and launch actions for curated SHIFT // ZERO levels.
##
## Layer: presentation.
extends Control

const LevelCatalog := preload("res://src/core/level_catalog.gd")
const ProgressionContent := preload("res://src/core/progression_content.gd")
const PremiumUI := preload("res://src/presentation/ui/premium_ui.gd")

const _MAIN_MENU_PATH := "res://src/presentation/scenes/main_menu.tscn"

var _back_btn: Button
var _stars_label: Label
var _list: VBoxContainer
var _progression: Dictionary = {}


func _ready() -> void:
    var shell := PremiumUI.screen(self, "SECTORS", _on_back_pressed)
    _back_btn = shell.back
    _list = shell.list
    _stars_label = PremiumUI.label("", 26, PremiumUI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
    shell.header.add_child(_stars_label)
    _back_btn.pressed.connect(_on_back_pressed)
    _reload()


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        _on_back_pressed()


func _reload() -> void:
    for child in _list.get_children():
        child.queue_free()
    _load_progression()
    var earned := LevelCatalog.total_stars(_progression)
    var total := LevelCatalog.max_stars()
    _stars_label.text = "★ %d / %d" % [earned, total]
    _list.add_child(PremiumUI.card_text(
        "CAMPAIGN SECTORS",
        "Clear each sector to unlock the next. Collect coins and beat par time for 3★.",
        PremiumUI.CYAN,
        118.0
    ))
    for entry in LevelCatalog.all():
        _add_sector_card(entry)
    PremiumUI.style_tree(_list)


func _load_progression() -> void:
    var save: Object = ServiceLocator.get_service("ISaveService")
    if save == null:
        _progression = ProgressionContent.ensure_progression({})
        return
    var loaded: Result = save.load_state()
    var raw: Dictionary = loaded.value.get("progression", {}) if loaded.ok else {}
    _progression = ProgressionContent.ensure_progression(raw)


func _add_sector_card(entry: Dictionary) -> void:
    var level_id := str(entry.get("id", ""))
    var unlocked := LevelCatalog.is_unlocked(_progression, level_id)
    var rec := LevelCatalog.get_level_record(_progression, level_id)
    var completed := bool(rec.get("completed", false))
    var stars := int(rec.get("best_stars", 0))
    var accent := PremiumUI.GREEN if completed else (PremiumUI.GOLD if unlocked else Color(0.45, 0.52, 0.65, 1.0))

    var card := PremiumUI.card(accent, 196.0)
    card.name = "SectorCard_%s" % level_id
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 18)
    card.add_child(row)

    var num_badge := PremiumUI.label("%02d" % int(entry.get("number", 1)), 42, accent)
    num_badge.custom_minimum_size = Vector2(78, 0)
    row.add_child(num_badge)

    var info := VBoxContainer.new()
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    info.add_theme_constant_override("separation", 6)
    row.add_child(info)

    info.add_child(PremiumUI.label(str(entry.get("name", "SECTOR")).to_upper(), 28, Color.WHITE if unlocked else Color(0.66, 0.72, 0.82, 1.0), HORIZONTAL_ALIGNMENT_LEFT))
    info.add_child(PremiumUI.label(_modifier_summary(entry), 18, PremiumUI.CYAN if unlocked else Color(0.54, 0.6, 0.7, 1.0), HORIZONTAL_ALIGNMENT_LEFT))
    info.add_child(PremiumUI.label(_status_line(entry, rec, unlocked), 20, PremiumUI.GOLD if completed else Color(0.75, 0.88, 1.0, 1.0), HORIZONTAL_ALIGNMENT_LEFT))

    var btn_title := "REPLAY" if completed else ("PLAY" if unlocked else "LOCKED")
    var btn_sub := _star_text(stars) if completed else ("PAR %.0fs" % float(entry.get("par_time_s", 40.0)) if unlocked else "SECTOR %02d" % maxi(1, int(entry.get("number", 2)) - 1))
    var scene_path := str(entry.get("scene", ""))
    var play_btn := PremiumUI.button(btn_title, btn_sub, accent, Callable())
    play_btn.name = "PlayBtn_%s" % level_id
    play_btn.custom_minimum_size = Vector2(168, 108)
    play_btn.disabled = not unlocked
    if unlocked:
        play_btn.pressed.connect(func() -> void: _launch_sector(scene_path, level_id))
    row.add_child(play_btn)

    _list.add_child(card)


func _modifier_summary(entry: Dictionary) -> String:
    var mods: Array = entry.get("modifiers", [])
    var labels: PackedStringArray = []
    for m in mods:
        labels.append(LevelCatalog.modifier_label(str(m)))
    var tagline := str(entry.get("tagline", "")).to_upper()
    if labels.is_empty():
        return tagline
    return "%s  ·  %s" % [tagline, " / ".join(labels)]


func _status_line(entry: Dictionary, rec: Dictionary, unlocked: bool) -> String:
    if not unlocked:
        var req_id := str(entry.get("requires", ""))
        var req_info := LevelCatalog.by_id(req_id)
        var req_num := int(req_info.get("number", 1))
        return "CLEAR SECTOR %02d TO UNLOCK" % req_num
    if bool(rec.get("completed", false)):
        var best_t := float(rec.get("best_time_s", 0.0))
        var clears := int(rec.get("clears", 0))
        return "%s  ·  BEST %.1fs  ·  %d CLEAR%s" % [
            _star_text(int(rec.get("best_stars", 0))),
            best_t,
            clears,
            "" if clears == 1 else "S",
        ]
    return "READY  ·  %d COINS  ·  PAR %.0fs" % [
        int(entry.get("total_coins", 30)),
        float(entry.get("par_time_s", 40.0)),
    ]


func _star_text(stars: int) -> String:
    var out := ""
    for i in 3:
        out += "★" if i < stars else "☆"
    return out


func _launch_sector(scene_path: String, level_id: String) -> void:
    var result: Result = SceneRouter.push(scene_path)
    if not result.ok:
        push_error("LevelSelect", "launch %s failed: %s" % [level_id, result.error])


func _on_back_pressed() -> void:
    var result: Result = SceneRouter.push(_MAIN_MENU_PATH)
    if not result.ok:
        push_error("LevelSelect", "back failed: %s" % result.error)
