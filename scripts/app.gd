extends Control

const CardWidget = preload("res://scripts/card_widget.gd")
const DropSlot = preload("res://scripts/drop_slot.gd")
const FOUNDERS: Array[String] = ["lucas", "will", "quintus", "pmc", "cert", "chazz", "lev"]

var cards: Dictionary = {}
var decks: Dictionary = {}
var rng := RandomNumberGenerator.new()

var root_layer: Control
var board_layer: Control
var hand_layer: Control
var enemy_hand_layer: Control
var player_slot_controls: Array[Control] = []
var enemy_slot_controls: Array[Control] = []
var status_label: Label
var turn_label: Label
var log_box: RichTextLabel
var player_hp_label: Label
var enemy_hp_label: Label
var player_energy_label: Label
var enemy_energy_label: Label
var player_resource_box: VBoxContainer
var enemy_resource_box: VBoxContainer
var player_deck_label: Label
var enemy_deck_label: Label
var player_grave_label: Label
var enemy_grave_label: Label
var spell_zone: PanelContainer
var preview_panel: PanelContainer
var preview_art: TextureRect
var preview_text: RichTextLabel
var end_turn_button: Button
var player_hp_bar: ProgressBar
var enemy_hp_bar: ProgressBar
var menu_particle_layer: Control
var multiplayer_peer: ENetMultiplayerPeer
var network_status: Label
var menu_music_enabled: bool = true

var click_sfx: AudioStreamPlayer
var hover_sfx: AudioStreamPlayer
var summon_sfx: AudioStreamPlayer
var attack_sfx: AudioStreamPlayer
var ko_sfx: AudioStreamPlayer
var music_player: AudioStreamPlayer
var space_time_sfx: AudioStreamPlayer

var player_deck_name: String = "lucas"
var enemy_deck_name: String = "will"
var player_hp: int = 25
var enemy_hp: int = 25
var player_energy: int = 1
var enemy_energy: int = 1
var player_max_energy: int = 1
var enemy_max_energy: int = 1
var player_hand: Array = []
var enemy_hand: Array = []
var player_deck: Array = []
var enemy_deck: Array = []
var player_slots: Array = [{}, {}, {}, {}, {}]
var enemy_slots: Array = [{}, {}, {}, {}, {}]
var player_graveyard: Array = []
var enemy_graveyard: Array = []
var selected_player_slot: int = -1
var turn_no: int = 1
var game_over: bool = false
var history_snapshot: Dictionary = {}
var player_special: Dictionary = {}
var enemy_special: Dictionary = {}
var last_summoned_side: String = ""
var last_summoned_index: int = -1

func _ready() -> void:
	rng.randomize()
	cards = _read_json("res://data/cards.json")
	decks = _read_json("res://data/decks.json")
	_build_audio()
	show_menu()

func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed == null:
		return {}
	return parsed

func _build_audio() -> void:
	click_sfx = _audio("res://audio/click.wav")
	hover_sfx = _audio("res://audio/hover.wav")
	summon_sfx = _audio("res://audio/summon.wav")
	attack_sfx = _audio("res://audio/attack.wav")
	ko_sfx = _audio("res://audio/ko.wav")
	music_player = _audio("res://audio/menu_theme.mp3")
	space_time_sfx = _audio("res://audio/space_time.wav")
	music_player.volume_db = -10.0
	space_time_sfx.volume_db = -3.0
	music_player.finished.connect(_on_menu_music_finished)

func _audio(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	add_child(p)
	return p

func _play_menu_music() -> void:
	menu_music_enabled = true
	if music_player == null:
		return
	if not music_player.playing:
		music_player.play()

func _stop_menu_music() -> void:
	menu_music_enabled = false
	if music_player != null and music_player.playing:
		music_player.stop()

func _on_menu_music_finished() -> void:
	if menu_music_enabled and root_layer != null and is_instance_valid(root_layer):
		music_player.play()

func _clear_screen() -> void:
	for child in get_children():
		if child in [click_sfx, hover_sfx, summon_sfx, attack_sfx, ko_sfx, music_player, space_time_sfx]:
			continue
		child.queue_free()
	root_layer = null
	board_layer = null
	hand_layer = null
	enemy_hand_layer = null
	player_slot_controls.clear()
	enemy_slot_controls.clear()

func _style(bg: Color, border: Color, radius: int = 18, width: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	return s

func _gold_panel() -> StyleBoxFlat:
	return _style(Color(0.035, 0.025, 0.035, 0.96), Color(0.98, 0.70, 0.18, 0.96), 20, 3)

func _panel(pos: Vector2, panel_size: Vector2, bg: Color, border: Color, radius: int = 18, parent: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.size = panel_size
	p.custom_minimum_size = panel_size
	p.add_theme_stylebox_override("panel", _style(bg, border, radius, 2))
	if parent == null:
		root_layer.add_child(p)
	else:
		parent.add_child(p)
	return p

func _label(text: String, font_size: int = 18, centered: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	return l

func _button(text: String, cb: Callable, gold: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 18 if gold else 15)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if gold:
		b.add_theme_stylebox_override("normal", _style(Color(0.25, 0.10, 0.015, 0.98), Color(1.0, 0.70, 0.12, 1.0), 22, 4))
		b.add_theme_stylebox_override("hover", _style(Color(0.48, 0.20, 0.025, 1.0), Color(1.0, 0.92, 0.42, 1.0), 22, 6))
		b.add_theme_stylebox_override("pressed", _style(Color(0.14, 0.05, 0.01, 1.0), Color(1.0, 0.52, 0.05, 1.0), 22, 4))
	else:
		b.add_theme_stylebox_override("normal", _style(Color(0.035, 0.075, 0.14, 0.98), Color(0.30, 0.68, 1.0, 0.88), 15, 3))
		b.add_theme_stylebox_override("hover", _style(Color(0.07, 0.15, 0.26, 1.0), Color(0.70, 0.90, 1.0, 1.0), 15, 4))
		b.add_theme_stylebox_override("pressed", _style(Color(0.02, 0.045, 0.085, 1.0), Color(1.0, 0.72, 0.20, 0.95), 15, 3))
	b.resized.connect(func():
		b.pivot_offset = b.size * 0.5
	)
	b.mouse_entered.connect(func():
		hover_sfx.play()
		var tw := b.create_tween().set_parallel(true)
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2(1.035, 1.035), 0.10)
		tw.tween_property(b, "modulate", Color(1.10, 1.06, 0.94, 1.0), 0.10)
	)
	b.mouse_exited.connect(func():
		var tw := b.create_tween().set_parallel(true)
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2.ONE, 0.12)
		tw.tween_property(b, "modulate", Color.WHITE, 0.12)
	)
	b.button_down.connect(func():
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.97, 0.97), 0.055)
	)
	b.button_up.connect(func():
		var tw := b.create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2(1.035, 1.035), 0.085)
	)
	b.pressed.connect(func():
		click_sfx.play()
		cb.call()
	)
	return b


func _menu_texture_button(asset_key: String, callback: Callable, pos: Vector2, delay: float) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = load("res://art/ui/menu_buttons/%s_normal.png" % asset_key)
	button.texture_hover = load("res://art/ui/menu_buttons/%s_hover.png" % asset_key)
	button.texture_pressed = load("res://art/ui/menu_buttons/%s_pressed.png" % asset_key)
	button.position = pos
	button.size = button.texture_normal.get_size()
	button.pivot_offset = button.size * 0.5
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.modulate.a = 0.0
	button.position.x -= 44.0
	root_layer.add_child(button)

	var rest_pos := pos
	var enter_tw := button.create_tween().set_parallel(true)
	enter_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	enter_tw.tween_property(button, "position", rest_pos, 0.34).set_delay(delay)
	enter_tw.tween_property(button, "modulate:a", 1.0, 0.22).set_delay(delay)

	var shine := ColorRect.new()
	shine.color = Color(1.0, 0.95, 0.65, 0.0)
	shine.position = Vector2(-34, 8)
	shine.size = Vector2(24, maxf(18.0, button.size.y - 16.0))
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.clip_contents = true
	button.add_child(shine)

	button.mouse_entered.connect(func():
		hover_sfx.play()
		if not is_instance_valid(button):
			return
		var hover_tw := button.create_tween().set_parallel(true)
		hover_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		hover_tw.tween_property(button, "scale", Vector2(1.045, 1.045), 0.10)
		hover_tw.tween_property(button, "position:x", rest_pos.x + 9.0, 0.10)
		hover_tw.tween_property(button, "modulate", Color(1.12, 1.08, 0.92, 1.0), 0.10)
		shine.position.x = -34.0
		shine.color.a = 0.0
		var shine_tw := shine.create_tween().set_parallel(true)
		shine_tw.tween_property(shine, "position:x", button.size.x + 20.0, 0.34)
		shine_tw.tween_property(shine, "color:a", 0.44, 0.10)
		shine_tw.chain().tween_property(shine, "color:a", 0.0, 0.10)
	)

	button.mouse_exited.connect(func():
		if not is_instance_valid(button):
			return
		var exit_tw := button.create_tween().set_parallel(true)
		exit_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		exit_tw.tween_property(button, "scale", Vector2.ONE, 0.12)
		exit_tw.tween_property(button, "position", rest_pos, 0.12)
		exit_tw.tween_property(button, "modulate", Color.WHITE, 0.12)
	)

	button.button_down.connect(func():
		if not is_instance_valid(button):
			return
		var down_tw := button.create_tween()
		down_tw.tween_property(button, "scale", Vector2(0.975, 0.975), 0.055)
	)
	button.button_up.connect(func():
		if not is_instance_valid(button):
			return
		var up_tw := button.create_tween()
		up_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		up_tw.tween_property(button, "scale", Vector2(1.045, 1.045), 0.09)
	)
	button.pressed.connect(func():
		click_sfx.play()
		callback.call()
	)
	return button

func _add_menu_ambient_fx() -> void:
	var fx_layer := Control.new()
	fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.z_index = 2
	root_layer.add_child(fx_layer)
	for i in range(24):
		var spark := ColorRect.new()
		var spark_size := float(rng.randi_range(2, 5))
		spark.size = Vector2(spark_size, spark_size)
		spark.position = Vector2(rng.randf_range(90.0, 1830.0), rng.randf_range(250.0, 980.0))
		spark.color = Color(0.55 + rng.randf() * 0.35, 0.68 + rng.randf() * 0.28, 1.0, 0.18 + rng.randf() * 0.28)
		spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fx_layer.add_child(spark)
		var origin := spark.position
		var drift := Vector2(rng.randf_range(-15.0, 15.0), rng.randf_range(-32.0, -14.0))
		var duration := rng.randf_range(1.4, 2.8)
		var tw := spark.create_tween().set_loops()
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(spark, "position", origin + drift, duration)
		tw.parallel().tween_property(spark, "modulate:a", 0.18, duration)
		tw.tween_property(spark, "position", origin, duration)
		tw.parallel().tween_property(spark, "modulate:a", 1.0, duration)

func _texture(path: String, pos: Vector2, texture_size: Vector2, parent: Control = null) -> TextureRect:
	var tx := TextureRect.new()
	tx.position = pos
	tx.size = texture_size
	tx.texture = load(path)
	tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx.pivot_offset = texture_size * 0.5
	if parent == null:
		root_layer.add_child(tx)
	else:
		parent.add_child(tx)
	return tx

func _background(path: String = "res://art/ui/arena_premium_v4.png") -> void:
	var tx := TextureRect.new()
	tx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tx.texture = load(path)
	tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_layer.add_child(tx)

func _founder_title(founder: String) -> String:
	match founder:
		"lucas": return "THE SPACE-TIME DRIFTER"
		"will": return "THE GRAMMAR ENFORCER"
		"quintus": return "THE ENLIGHTENED INVESTOR"
		"pmc": return "THE ONE PERCENTOR"
		"cert": return "THE FINAL ROUND"
		"chazz": return "THE HYPE MASTER"
		"lev": return "THE GLOBAL HOOPER"
		_: return "FOUNDER"

func _special_defaults(founder: String) -> Dictionary:
	match founder:
		"lucas": return {"Beer": 0, "Hype": 0}
		"will": return {"Corrections": 0}
		"quintus": return {"Enlightenment": 0, "X-Coins": 0}
		"pmc": return {"Drip": 0}
		"cert": return {"Rage": 0}
		"chazz": return {"Support": 0, "Hype": 0}
		"lev": return {"Passport": 0, "Streak": 0}
		_: return {}

func _resource_color(resource_name: String) -> Color:
	match resource_name:
		"Beer": return Color(1.0, 0.62, 0.12)
		"Hype": return Color(0.55, 0.35, 1.0)
		"Corrections": return Color(0.30, 0.75, 1.0)
		"Enlightenment": return Color(0.35, 1.0, 0.58)
		"X-Coins": return Color(0.95, 0.75, 0.16)
		"Drip": return Color(0.93, 0.70, 0.20)
		"Rage": return Color(1.0, 0.23, 0.20)
		"Support": return Color(0.30, 0.62, 1.0)
		"Passport": return Color(0.25, 0.80, 1.0)
		"Streak": return Color(1.0, 0.48, 0.18)
		_: return Color(0.8, 0.8, 0.9)

# ---------------- MENU ----------------
func show_menu() -> void:
	_clear_screen()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	_play_menu_music()
	_add_menu_ambient_fx()

	# Real interactive buttons are aligned directly over the approved menu artwork.
	# The button textures were cut from that artwork, so there are no mismatched rectangles or overlays.
	var menu_defs: Array = [
		["play", show_play_mode, Vector2(379, 354)],
		["decks", show_deck_builder, Vector2(401, 468)],
		["gallery", show_gallery, Vector2(401, 552)],
		["how", show_help, Vector2(401, 635)],
		["settings", show_settings, Vector2(401, 719)],
		["quit", func(): get_tree().quit(), Vector2(401, 803)]
	]
	for i in range(menu_defs.size()):
		_menu_texture_button(String(menu_defs[i][0]), menu_defs[i][1], menu_defs[i][2], 0.04 + float(i) * 0.055)

	# Animated glows around the featured founder area without duplicating the baked artwork.
	for spec in [
		[Vector2(878, 420), Vector2(275, 330), Color(1.0, 0.28, 0.16, 0.48)],
		[Vector2(1154, 420), Vector2(275, 330), Color(0.20, 0.65, 1.0, 0.48)]
	]:
		var glow_pos: Vector2 = spec[0]
		var glow_size: Vector2 = spec[1]
		var glow_color: Color = spec[2]
		var glow := _panel(glow_pos, glow_size, Color(0,0,0,0), glow_color, 26)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.z_index = 3
		var glow_tw := glow.create_tween().set_loops()
		glow_tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		glow_tw.tween_property(glow, "modulate", Color(1.18, 1.08, 1.0, 1.0), 0.9)
		glow_tw.tween_property(glow, "modulate", Color(0.78, 0.86, 1.0, 0.72), 0.9)

func show_play_mode() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var veil := ColorRect.new()
	veil.color = Color(0.004, 0.008, 0.025, 0.46)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_layer.add_child(veil)
	var panel := _panel(Vector2(640, 300), Vector2(640, 430), Color(0.012,0.02,0.045,0.96), Color(1.0,0.72,0.16,0.96), 30)
	var title := _label("CHOOSE MODE", 38, true)
	title.position=Vector2(70,45); title.size=Vector2(500,52); panel.add_child(title)
	var solo := _button("SOLO BATTLE", show_deck_select, true)
	solo.position=Vector2(110,135); solo.size=Vector2(420,70); panel.add_child(solo)
	var online := _button("ONLINE BETA", show_online_lobby, true)
	online.position=Vector2(110,225); online.size=Vector2(420,70); panel.add_child(online)
	var back := _button("BACK", show_menu, false)
	back.position=Vector2(180,325); back.size=Vector2(280,58); panel.add_child(back)

func show_help() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var veil := ColorRect.new()
	veil.color = Color(0.002, 0.006, 0.02, 0.76)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_layer.add_child(veil)
	var help_panel := _panel(Vector2(470, 150), Vector2(980, 760), Color(0.01,0.02,0.05,0.97), Color(0.98,0.70,0.18,0.95), 30)
	var title := _label("HOW TO PLAY", 40, true)
	title.position = Vector2(90, 45)
	title.size = Vector2(800, 60)
	help_panel.add_child(title)
	var rules := RichTextLabel.new()
	rules.bbcode_enabled = true
	rules.position = Vector2(90, 140)
	rules.size = Vector2(800, 470)
	rules.add_theme_font_size_override("normal_font_size", 20)
	rules.text = "[b]Friendly Fire[/b] is a 1v1 digital card battler.\n\n• Build a 30-card Founder deck.\n• Energy refills and increases each turn, up to 10.\n• You can control up to 5 Legends.\n• Drag Hero/Legend cards to an open board slot.\n• Drag Moves, Gear, Reactions, and Finales to the Action Rift.\n• Click your Legend, then an enemy Legend to attack.\n• If the enemy board is empty, attack the rival directly.\n• Every Founder has their own resource system and Ultimate.\n• Reduce the rival from 25 HP to 0 to win."
	help_panel.add_child(rules)
	var back := _button("BACK", show_menu, true)
	back.position = Vector2(330, 650)
	back.size = Vector2(320, 64)
	help_panel.add_child(back)

func show_settings() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new(); root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var veil := ColorRect.new(); veil.color=Color(0.005,0.008,0.025,0.72); veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root_layer.add_child(veil)
	var p := _panel(Vector2(610,220),Vector2(700,620),Color(0.01,0.02,0.05,0.97),Color(0.98,0.70,0.18,0.95),28)
	var t := _label("SETTINGS",36,true); t.position=Vector2(50,38); t.size=Vector2(600,50); p.add_child(t)
	var fs := _button("TOGGLE FULLSCREEN", func():
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	)
	fs.position=Vector2(140,140); fs.size=Vector2(420,58); p.add_child(fs)
	var music := HSlider.new(); music.min_value=-35; music.max_value=0; music.value=music_player.volume_db; music.position=Vector2(140,250); music.size=Vector2(420,42); p.add_child(music)
	var ml := _label("MUSIC VOLUME",16,true); ml.position=Vector2(140,218); ml.size=Vector2(420,28); p.add_child(ml)
	music.value_changed.connect(func(v): music_player.volume_db=float(v))
	var sfx := HSlider.new(); sfx.min_value=-35; sfx.max_value=4; sfx.value=click_sfx.volume_db; sfx.position=Vector2(140,355); sfx.size=Vector2(420,42); p.add_child(sfx)
	var sl := _label("SFX VOLUME",16,true); sl.position=Vector2(140,323); sl.size=Vector2(420,28); p.add_child(sl)
	sfx.value_changed.connect(func(v):
		for a in [click_sfx,hover_sfx,summon_sfx,attack_sfx,ko_sfx,space_time_sfx]: a.volume_db=float(v)
	)
	var back := _button("BACK",show_menu,true); back.position=Vector2(190,485); back.size=Vector2(320,64); p.add_child(back)

func show_deck_builder() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new(); root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var veil:=ColorRect.new(); veil.color=Color(0,0,0,0.62); veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root_layer.add_child(veil)
	var title:=_label("DECK BUILDER — FOUNDERS COLLECTION",34,true); title.position=Vector2(450,32); title.size=Vector2(1020,52); root_layer.add_child(title)
	var selector:=OptionButton.new(); selector.position=Vector2(70,110); selector.size=Vector2(300,52); root_layer.add_child(selector)
	for key in FOUNDERS: selector.add_item(key.capitalize())
	var sc:=ScrollContainer.new(); sc.position=Vector2(70,185); sc.size=Vector2(1780,765); root_layer.add_child(sc)
	var grid:=GridContainer.new(); grid.columns=7; grid.add_theme_constant_override("h_separation",10); grid.add_theme_constant_override("v_separation",10); sc.add_child(grid)
	var populate := func(founder: String):
		for c in grid.get_children():
			c.queue_free()
		for cid in Array(decks.get(founder, [])):
			var d := card_data(String(cid))
			var tx := TextureRect.new()
			tx.texture = load(String(d.get("art_path", "")))
			tx.custom_minimum_size = Vector2(220, 330)
			tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			grid.add_child(tx)
	populate.call(FOUNDERS[0])
	selector.item_selected.connect(func(idx): populate.call(FOUNDERS[idx]))
	var back:=_button("BACK",show_menu); back.position=Vector2(70,980); back.size=Vector2(180,50); root_layer.add_child(back)

func show_online_lobby() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new(); root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var veil:=ColorRect.new(); veil.color=Color(0.004,0.008,0.025,0.76); veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root_layer.add_child(veil)
	var p:=_panel(Vector2(570,225),Vector2(780,590),Color(0.01,0.02,0.05,0.97),Color(0.35,0.70,1.0,0.95),28)
	var t:=_label("ONLINE MULTIPLAYER — DIRECT IP",34,true); t.position=Vector2(40,35); t.size=Vector2(700,52); p.add_child(t)
	var ip:=LineEdit.new(); ip.placeholder_text="IP address (example: 127.0.0.1)"; ip.text="127.0.0.1"; ip.position=Vector2(160,145); ip.size=Vector2(460,50); p.add_child(ip)
	network_status=_label("Not connected",16,true); network_status.position=Vector2(120,390); network_status.size=Vector2(540,40); p.add_child(network_status)
	var host:=_button("HOST",func(): _network_host()); host.position=Vector2(145,245); host.size=Vector2(220,58); p.add_child(host)
	var join:=_button("JOIN",func(): _network_join(ip.text)); join.position=Vector2(415,245); join.size=Vector2(220,58); p.add_child(join)
	var info:=_label("Host or join a direct-IP match. LAN/direct-IP connectivity is included; public internet play may require port forwarding or a relay service.",14,true); info.position=Vector2(90,448); info.size=Vector2(600,80); info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; p.add_child(info)
	var back:=_button("BACK",show_menu); back.position=Vector2(20,20); back.size=Vector2(130,44); root_layer.add_child(back)

func _network_host() -> void:
	if not NetworkMatch.status_changed.is_connected(_on_network_status_changed):
		NetworkMatch.status_changed.connect(_on_network_status_changed)
	var err: Error = NetworkMatch.host(7777)
	if err != OK and network_status != null:
		network_status.text = "Could not host: %s" % str(err)

func _network_join(address: String) -> void:
	if not NetworkMatch.status_changed.is_connected(_on_network_status_changed):
		NetworkMatch.status_changed.connect(_on_network_status_changed)
	var err: Error = NetworkMatch.join(address, 7777)
	if err != OK and network_status != null:
		network_status.text = "Could not join: %s" % str(err)

func _on_network_status_changed(message: String) -> void:
	if network_status != null and is_instance_valid(network_status):
		network_status.text = message

func show_deck_select() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")

	var veil := ColorRect.new()
	veil.color = Color(0.01, 0.01, 0.025, 0.42)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_layer.add_child(veil)

	var title := _label("CHOOSE YOUR FOUNDERS", 42, true)
	title.position = Vector2(560, 58)
	title.size = Vector2(800, 62)
	title.add_theme_color_override("font_color", Color(1.0, 0.80, 0.25))
	root_layer.add_child(title)

	var left_stage := _panel(Vector2(315, 150), Vector2(470, 680), Color(0.015,0.02,0.045,0.88), Color(0.28,0.68,1.0,0.95), 28)
	var right_stage := _panel(Vector2(1135, 150), Vector2(470, 680), Color(0.015,0.02,0.045,0.88), Color(1.0,0.34,0.24,0.95), 28)

	var left_label := _label(player_deck_name.capitalize().to_upper(), 24, true)
	left_label.position = Vector2(24, 18); left_label.size = Vector2(422, 34); left_stage.add_child(left_label)
	var right_label := _label(enemy_deck_name.capitalize().to_upper(), 24, true)
	right_label.position = Vector2(24, 18); right_label.size = Vector2(422, 34); right_stage.add_child(right_label)

	var left_card := _texture("res://art/heroes_premium_v3/%s.png" % player_deck_name, Vector2(85, 68), Vector2(300, 438), left_stage)
	var right_card := _texture("res://art/heroes_premium_v3/%s.png" % enemy_deck_name, Vector2(85, 68), Vector2(300, 438), right_stage)

	var lp := _button("◀", func(): _cycle_founder("player", -1, left_card, left_label), true)
	lp.position=Vector2(42,530); lp.size=Vector2(90,58); left_stage.add_child(lp)
	var ln := _button("NEXT", func(): _cycle_founder("player", 1, left_card, left_label), true)
	ln.position=Vector2(145,530); ln.size=Vector2(180,58); left_stage.add_child(ln)
	var lr := _button("▶", func(): _cycle_founder("player", 1, left_card, left_label), true)
	lr.position=Vector2(338,530); lr.size=Vector2(90,58); left_stage.add_child(lr)

	var ep := _button("◀", func(): _cycle_founder("enemy", -1, right_card, right_label), true)
	ep.position=Vector2(42,530); ep.size=Vector2(90,58); right_stage.add_child(ep)
	var en := _button("NEXT", func(): _cycle_founder("enemy", 1, right_card, right_label), true)
	en.position=Vector2(145,530); en.size=Vector2(180,58); right_stage.add_child(en)
	var er := _button("▶", func(): _cycle_founder("enemy", 1, right_card, right_label), true)
	er.position=Vector2(338,530); er.size=Vector2(90,58); right_stage.add_child(er)

	var versus := _label("VS", 40, true)
	versus.position=Vector2(895, 430); versus.size=Vector2(130,60); versus.add_theme_color_override("font_color",Color(1.0,0.72,0.16)); root_layer.add_child(versus)

	var start_btn := _button("START MATCH", start_match, true)
	start_btn.position = Vector2(710, 875); start_btn.size = Vector2(500, 78); root_layer.add_child(start_btn)
	var back_btn := _button("BACK", show_menu, true)
	back_btn.position = Vector2(42, 34); back_btn.size = Vector2(150, 54); root_layer.add_child(back_btn)

func _cycle_founder(which_side: String, delta: int, card_view: TextureRect, founder_label: Label) -> void:
	var current := player_deck_name if which_side == "player" else enemy_deck_name
	var idx: int = FOUNDERS.find(current)
	idx = (idx + delta + FOUNDERS.size()) % FOUNDERS.size()
	if which_side == "player":
		player_deck_name = FOUNDERS[idx]
		current = player_deck_name
	else:
		enemy_deck_name = FOUNDERS[idx]
		current = enemy_deck_name
	card_view.texture = load("res://art/heroes_premium_v3/%s.png" % current)
	founder_label.text = current.capitalize().to_upper()
	var tw := create_tween(); tw.set_parallel(true); tw.set_trans(Tween.TRANS_BACK); tw.set_ease(Tween.EASE_OUT)
	card_view.scale = Vector2(0.92,0.92); card_view.modulate.a = 0.55
	tw.tween_property(card_view,"scale",Vector2.ONE,0.20)
	tw.tween_property(card_view,"modulate:a",1.0,0.14)

func start_match() -> void:
	_stop_menu_music()
	_clear_screen()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/battle_arena_v6.png")
	_init_match_state()
	_build_match_scene()
	_refresh_all()
	_log("[b]BEEF DETECTED[/b] — %s vs %s" % [player_deck_name.capitalize(), enemy_deck_name.capitalize()])

func _init_match_state() -> void:
	player_hp = 25
	enemy_hp = 25
	player_energy = 1
	enemy_energy = 1
	player_max_energy = 1
	enemy_max_energy = 1
	turn_no = 1
	game_over = false
	selected_player_slot = -1
	player_hand.clear()
	enemy_hand.clear()
	player_graveyard.clear()
	enemy_graveyard.clear()
	player_slots = [{}, {}, {}, {}, {}]
	enemy_slots = [{}, {}, {}, {}, {}]
	player_special = _special_defaults(player_deck_name)
	enemy_special = _special_defaults(enemy_deck_name)
	player_deck = Array(decks.get(player_deck_name, [])).duplicate(true)
	enemy_deck = Array(decks.get(enemy_deck_name, [])).duplicate(true)
	_shuffle(player_deck)
	_shuffle(enemy_deck)
	for _i in range(5):
		draw_player()
		draw_enemy()

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp

func _build_match_scene() -> void:
	# Hero portraits live at the board edges like a premium digital card battler.
	_build_hero_panel(enemy_deck_name, Vector2(26, 38), false)
	_build_hero_panel(player_deck_name, Vector2(26, 780), true)

	# Main title / turn indicator.
	turn_label = _label("", 18, true)
	turn_label.position = Vector2(735, 72)
	turn_label.size = Vector2(450, 30)
	root_layer.add_child(turn_label)

	# Hidden opponent hand uses real card backs.
	enemy_hand_layer = Control.new()
	enemy_hand_layer.position = Vector2(650, 92)
	enemy_hand_layer.size = Vector2(640, 118)
	root_layer.add_child(enemy_hand_layer)

	_build_piles(false)
	_build_piles(true)

	# Functional battlefield. The artwork behind it is only scenery; these are the actual zones.
	board_layer = Control.new()
	board_layer.position = Vector2(295, 145)
	board_layer.size = Vector2(1280, 690)
	root_layer.add_child(board_layer)

	var enemy_caption := _label("ENEMY FIELD", 13, true)
	enemy_caption.position = Vector2(260, 17)
	enemy_caption.size = Vector2(760, 24)
	enemy_caption.modulate = Color(0.65, 0.82, 1.0)
	board_layer.add_child(enemy_caption)
	var player_caption := _label("YOUR FIELD", 13, true)
	player_caption.position = Vector2(260, 450)
	player_caption.size = Vector2(760, 24)
	player_caption.modulate = Color(1.0, 0.73, 0.60)
	board_layer.add_child(player_caption)

	# Action Rift is the native spell drop target.
	spell_zone = DropSlot.new()
	spell_zone.position = Vector2(190, 304)
	spell_zone.size = Vector2(900, 86)
	spell_zone.configure(-1, "spell", false)
	spell_zone.set_visuals(
		_style(Color(0.08, 0.01, 0.14, 0.60), Color(0.72, 0.26, 1.0, 0.75), 34, 3),
		_style(Color(0.24, 0.02, 0.38, 0.92), Color(1.0, 0.48, 0.92, 1.0), 34, 6)
	)
	spell_zone.card_dropped.connect(_on_card_dropped)
	board_layer.add_child(spell_zone)
	var rift_label := _label("ACTION RIFT  •  DROP MOVE / GEAR / REACTION / FINALE", 14, true)
	rift_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rift_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rift_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_zone.add_child(rift_label)

	status_label = _label("Your turn.", 16, true)
	status_label.position = Vector2(470, 404)
	status_label.size = Vector2(340, 30)
	board_layer.add_child(status_label)

	var attack_direct_btn := _button("ATTACK", _attack_button)
	attack_direct_btn.position = Vector2(1110, 978)
	attack_direct_btn.size = Vector2(145, 62)
	root_layer.add_child(attack_direct_btn)
	var hero_power_btn := _button("HERO POWER", hero_power)
	hero_power_btn.position = Vector2(1260, 978)
	hero_power_btn.size = Vector2(155, 62)
	root_layer.add_child(hero_power_btn)
	var ultimate_btn := _button("ULTIMATE", use_ultimate, true)
	ultimate_btn.position = Vector2(1420, 978)
	ultimate_btn.size = Vector2(152, 62)
	root_layer.add_child(ultimate_btn)

	# Hand is a free Control, not a Container. Cards never get snapped upward by layout code.
	hand_layer = Control.new()
	hand_layer.position = Vector2(365, 800)
	hand_layer.size = Vector2(1190, 275)
	root_layer.add_child(hand_layer)
	var hand_title := _label("YOUR HAND", 15, true)
	hand_title.position = Vector2(0, 0)
	hand_title.size = Vector2(1190, 24)
	hand_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_layer.add_child(hand_title)

	# Right side is the player's full Founder card, matching the approved reference composition.
	_build_full_hero_card(player_deck_name, Vector2(1628, 118), Vector2(270, 610))
	preview_panel = _panel(Vector2(1628, 742), Vector2(270, 118), Color(0.012, 0.018, 0.035, 0.95), Color(0.40, 0.68, 1.0, 0.55), 18)
	preview_art = TextureRect.new()
	preview_art.position = Vector2(8, 8)
	preview_art.size = Vector2(74, 102)
	preview_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview_panel.add_child(preview_art)
	preview_text = RichTextLabel.new()
	preview_text.bbcode_enabled = true
	preview_text.position = Vector2(88, 8)
	preview_text.size = Vector2(174, 104)
	preview_text.add_theme_font_size_override("normal_font_size", 10)
	preview_panel.add_child(preview_text)
	log_box = null

	end_turn_button = _button("END TURN", end_turn, true)
	end_turn_button.position = Vector2(1628, 888)
	end_turn_button.size = Vector2(270, 84)
	end_turn_button.add_theme_font_size_override("font_size", 25)
	end_turn_button.pivot_offset = end_turn_button.size * 0.5
	root_layer.add_child(end_turn_button)
	var pulse := create_tween().set_loops()
	pulse.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(end_turn_button, "modulate", Color(1.14,1.05,0.90,1.0), 0.75)
	pulse.tween_property(end_turn_button, "modulate", Color.WHITE, 0.75)

	var menu_btn := _button("MENU", show_menu)
	menu_btn.position = Vector2(20, 500)
	menu_btn.size = Vector2(108, 42)
	root_layer.add_child(menu_btn)
	var gallery_btn := _button("GALLERY", show_gallery)
	gallery_btn.position = Vector2(138, 500)
	gallery_btn.size = Vector2(108, 42)
	root_layer.add_child(gallery_btn)

	_show_turn_banner("BATTLE START")

func _build_hero_panel(founder: String, pos: Vector2, is_player: bool) -> void:
	var border := Color(1.0, 0.27, 0.20, 1.0) if is_player else Color(0.25, 0.66, 1.0, 1.0)
	var p := _panel(pos, Vector2(252, 245), Color(0.01, 0.015, 0.035, 0.98), border, 28)
	_texture("res://art/leaders/%s.png" % founder, Vector2(8, 8), Vector2(236, 145), p)
	var shade := ColorRect.new(); shade.color = Color(0,0,0,0.30); shade.position=Vector2(8,106); shade.size=Vector2(236,47); shade.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(shade)
	var nm := _label(founder.capitalize().to_upper(), 22, true)
	nm.position = Vector2(10, 118); nm.size = Vector2(232, 30); p.add_child(nm)
	var tl := _label(_founder_title(founder), 10, true)
	tl.position = Vector2(10, 147); tl.size = Vector2(232, 24); p.add_child(tl)
	var hp := _label("25", 27, true)
	hp.position = Vector2(174, 174); hp.size = Vector2(68, 58); hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp.add_theme_stylebox_override("normal", _style(Color(0.32, 0.03, 0.055, 0.98), Color(1.0, 0.25, 0.28, 1.0), 30, 4)); p.add_child(hp)
	var hpbar := ProgressBar.new()
	hpbar.name = "HeroHPBar"
	hpbar.min_value = 0.0; hpbar.max_value = 25.0; hpbar.value = 25.0
	hpbar.show_percentage = false
	hpbar.position = Vector2(8, 158); hpbar.size = Vector2(236, 10)
	hpbar.add_theme_stylebox_override("background", _style(Color(0.08,0.02,0.03,0.95),Color(0.28,0.08,0.10,0.9),5,1))
	hpbar.add_theme_stylebox_override("fill", _style(Color(0.92,0.08,0.12,1.0),Color(1.0,0.35,0.25,1.0),5,1))
	p.add_child(hpbar)
	var energy := _label("1/1\nENERGY", 12, true)
	energy.position = Vector2(8, 174); energy.size = Vector2(72, 58); energy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	energy.add_theme_stylebox_override("normal", _style(Color(0.03, 0.12, 0.25, 0.98), Color(0.20, 0.66, 1.0, 1.0), 28, 4)); p.add_child(energy)
	var resources := VBoxContainer.new(); resources.position = Vector2(84, 176); resources.size = Vector2(86, 56); resources.add_theme_constant_override("separation", 1); p.add_child(resources)
	if is_player:
		player_hp_label = hp; player_energy_label = energy; player_resource_box = resources; player_hp_bar = hpbar
	else:
		enemy_hp_label = hp; enemy_energy_label = energy; enemy_resource_box = resources; enemy_hp_bar = hpbar

func _build_full_hero_card(founder: String, pos: Vector2, card_size: Vector2) -> void:
	var p := _panel(pos, card_size, Color(0.015, 0.02, 0.04, 0.98), Color(0.98, 0.62, 0.15, 0.95), 18)
	_texture("res://art/heroes_premium_v3/%s.png" % founder, Vector2(8, 8), Vector2(card_size.x - 16, 235), p)
	var name_label := _label(founder.capitalize(), 25, true)
	name_label.position = Vector2(8, 245)
	name_label.size = Vector2(card_size.x - 16, 34)
	p.add_child(name_label)
	var title := _label(_founder_title(founder), 13, true)
	title.position = Vector2(8, 278)
	title.size = Vector2(card_size.x - 16, 28)
	p.add_child(title)
	var d: Dictionary = cards.get(founder + "_hero", {})
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.position = Vector2(16, 312)
	body.size = Vector2(card_size.x - 32, card_size.y - 324)
	body.add_theme_font_size_override("normal_font_size", 11)
	body.text = String(d.get("description", ""))
	p.add_child(body)

func _build_piles(is_player: bool) -> void:
	var y := 810.0 if is_player else 118.0
	var deck_panel := _panel(Vector2(1468, y), Vector2(110, 146), Color(0.015, 0.02, 0.04, 0.98), Color(0.95, 0.70, 0.18, 0.95), 16)
	_texture("res://art/ui/card_back_premium.jpg", Vector2(10, 8), Vector2(90, 108), deck_panel)
	var dl := _label("DECK: 30", 12, true); dl.position=Vector2(5,118); dl.size=Vector2(100,22); deck_panel.add_child(dl)
	var grave_panel := _panel(Vector2(1468, y + 154), Vector2(110, 78), Color(0.025, 0.025, 0.045, 0.98), Color(0.60, 0.55, 0.70, 0.85), 16)
	var gl := _label("☠\nGRAVE: 0", 13, true); gl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); gl.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; grave_panel.add_child(gl)
	if is_player:
		player_deck_label = dl; player_grave_label = gl
	else:
		enemy_deck_label = dl; enemy_grave_label = gl

func _refresh_all() -> void:
	turn_label.text = "%s VS %s   •   TURN %d" % [player_deck_name.capitalize(), enemy_deck_name.capitalize(), turn_no]
	_animate_hero_health(true, player_hp)
	_animate_hero_health(false, enemy_hp)
	player_energy_label.text = "%d/%d\nENERGY" % [player_energy, player_max_energy]
	enemy_energy_label.text = "%d/%d\nENERGY" % [enemy_energy, enemy_max_energy]
	player_deck_label.text = "DECK: %d" % player_deck.size()
	enemy_deck_label.text = "DECK: %d" % enemy_deck.size()
	player_grave_label.text = "☠\nGRAVE: %d" % player_graveyard.size()
	enemy_grave_label.text = "☠\nGRAVE: %d" % enemy_graveyard.size()
	_refresh_resource_box(player_resource_box, player_special)
	_refresh_resource_box(enemy_resource_box, enemy_special)
	_refresh_boards()
	_refresh_hand()
	_refresh_enemy_hand()

func _refresh_resource_box(box: VBoxContainer, state: Dictionary) -> void:
	for c in box.get_children(): c.queue_free()
	for key in state.keys():
		var l := _label("%s: %s" % [String(key).to_upper(), str(state[key])], 10, true)
		l.add_theme_color_override("font_color", _resource_color(String(key)))
		box.add_child(l)

func _refresh_boards() -> void:
	player_slot_controls.clear()
	enemy_slot_controls.clear()
	for c in board_layer.get_children():
		if c.has_meta("battle_slot"):
			c.queue_free()
	for i in range(5):
		var enemy_slot := _make_slot(enemy_slots[i], false, i)
		enemy_slot.position = Vector2(72 + i * 205, 52)
		enemy_slot.set_meta("battle_slot", true)
		board_layer.add_child(enemy_slot)
		enemy_slot_controls.append(enemy_slot)
		var player_slot := _make_slot(player_slots[i], true, i)
		player_slot.position = Vector2(72 + i * 205, 472)
		player_slot.set_meta("battle_slot", true)
		board_layer.add_child(player_slot)
		player_slot_controls.append(player_slot)

func _make_slot(data: Dictionary, is_player: bool, index: int) -> Control:
	if data.is_empty():
		var drop := DropSlot.new()
		drop.size = Vector2(165, 176)
		drop.custom_minimum_size = drop.size
		drop.configure(index, "unit", false)
		var color := Color(1.0, 0.34, 0.20, 0.70) if is_player else Color(0.25, 0.68, 1.0, 0.70)
		drop.set_visuals(_style(Color(0.018, 0.025, 0.055, 0.72), color, 24, 3), _style(Color(0.06, 0.10, 0.18, 0.94), color, 24, 6))
		drop.card_dropped.connect(_on_card_dropped)
		var l := _label("SUMMON\nLEGEND" if is_player else "OPEN SLOT", 13, true)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.mouse_filter=Control.MOUSE_FILTER_IGNORE; drop.add_child(l)
		return drop
	return _battle_tile(data, is_player, index)

func _battle_tile(data: Dictionary, is_player: bool, index: int) -> Control:
	var p := PanelContainer.new()
	p.size = Vector2(165, 176)
	p.custom_minimum_size = p.size
	p.pivot_offset = p.size * 0.5
	var border := Color(1.0, 0.38, 0.20, 1.0) if is_player else Color(0.28, 0.72, 1.0, 1.0)
	p.add_theme_stylebox_override("panel", _style(Color(0.018, 0.025, 0.05, 0.98), border, 24, 4))
	var art := TextureRect.new()
	art.position = Vector2(7, 7); art.size = Vector2(151, 138); art.texture = load(String(data.get("art_path", ""))); art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED; art.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(art)
	var shade := ColorRect.new(); shade.color=Color(0,0,0,0.50); shade.position=Vector2(7,116); shade.size=Vector2(151,28); shade.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(shade)
	var name_label := _label(String(data.get("name", "")), 10, true); name_label.position=Vector2(10,119); name_label.size=Vector2(145,20); name_label.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(name_label)
	var atk := _label(str(data.get("attack", 0)), 19, true); atk.position=Vector2(4,140); atk.size=Vector2(44,32); atk.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; atk.add_theme_stylebox_override("normal", _style(Color(0.02,0.14,0.30,1),Color(0.28,0.75,1.0,1),20,3)); atk.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(atk)
	var hp := _label(str(data.get("current_hp", data.get("health",0))),19,true); hp.name = "HPValue"; hp.position=Vector2(117,140); hp.size=Vector2(44,32); hp.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; hp.add_theme_stylebox_override("normal",_style(Color(0.32,0.025,0.045,1),Color(1.0,0.28,0.24,1),20,3)); hp.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(hp)
	var hpbar := ProgressBar.new()
	hpbar.name = "HPBar"
	hpbar.min_value = 0.0; hpbar.max_value = float(maxi(1, int(data.get("health",1)))); hpbar.value = float(data.get("current_hp", data.get("health",1))); hpbar.show_percentage=false
	hpbar.position=Vector2(50,150); hpbar.size=Vector2(65,10); hpbar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hpbar.add_theme_stylebox_override("background",_style(Color(0.10,0.025,0.035,0.95),Color(0.28,0.08,0.10,0.8),5,1))
	hpbar.add_theme_stylebox_override("fill",_style(Color(0.93,0.08,0.12,1.0),Color(1.0,0.42,0.24,1.0),5,1))
	p.add_child(hpbar)
	p.mouse_entered.connect(func(): show_preview(data))
	p.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				if is_player:
					selected_player_slot = index
					status_label.text = "Selected %s — choose an enemy." % String(data.get("name", ""))
					_refresh_boards()
				elif selected_player_slot >= 0:
					combat(selected_player_slot, index)
	)
	if is_player and selected_player_slot == index:
		p.modulate = Color(1.22, 1.18, 1.04, 1.0)
	if last_summoned_side == ("player" if is_player else "enemy") and last_summoned_index == index:
		p.scale = Vector2(0.35,0.35); p.modulate.a=0.0
		var tw := create_tween(); tw.set_parallel(true); tw.set_trans(Tween.TRANS_BACK); tw.set_ease(Tween.EASE_OUT); tw.tween_property(p,"scale",Vector2.ONE,0.30); tw.tween_property(p,"modulate:a",1.0,0.18)
	return p

func _refresh_hand() -> void:
	for c in hand_layer.get_children():
		if not (c is Label):
			c.queue_free()
	var count: int = player_hand.size()
	if count == 0:
		return
	var spacing: float = 138.0 if count <= 7 else 112.0
	var card_w: float = 172.0
	var total_w: float = card_w + float(count - 1) * spacing
	var start_x: float = (1190.0 - total_w) * 0.5
	for i in range(count):
		var cid := String(player_hand[i])
		var d := card_data(cid)
		var cw := CardWidget.new()
		cw.set_card(d, i, true)
		var offset_from_center: float = float(i) - float(count - 1) / 2.0
		var x: float = start_x + float(i) * spacing
		var y: float = 30.0 + abs(offset_from_center) * 5.0
		var rot: float = deg_to_rad(offset_from_center * 2.0)
		cw.set_rest_transform(Vector2(x, y), rot)
		cw.inspect_request.connect(func(card_id: String): show_preview(cards.get(card_id, {})))
		cw.quick_play_request.connect(_quick_play)
		hand_layer.add_child(cw)
		cw.modulate.a = 0.0
		cw.scale = Vector2(0.88,0.88)
		var tw := create_tween(); tw.set_parallel(true); tw.tween_property(cw,"modulate:a",1.0,0.16 + i*0.015); tw.tween_property(cw,"scale",Vector2.ONE,0.20 + i*0.012).set_trans(Tween.TRANS_BACK)

func _refresh_enemy_hand() -> void:
	for c in enemy_hand_layer.get_children():
		c.queue_free()
	var count: int = mini(enemy_hand.size(), 8)
	if count == 0:
		return
	var start_x: float = 305.0 - float(count - 1) * 36.0
	for i in range(count):
		var tx := TextureRect.new()
		tx.texture = load("res://art/ui/card_back_premium.jpg")
		tx.position = Vector2(start_x + i * 72.0, 0)
		tx.size = Vector2(92, 134)
		tx.pivot_offset = tx.size * 0.5
		tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tx.rotation = deg_to_rad((float(i) - float(count - 1) / 2.0) * 2.8)
		enemy_hand_layer.add_child(tx)

func _on_card_dropped(hand_index: int, _card_id: String, slot_index: int, zone_kind: String) -> void:
	if zone_kind == "unit":
		try_play_unit(hand_index, slot_index)
	else:
		try_play_spell(hand_index)

func _quick_play(hand_index: int) -> void:
	if hand_index < 0 or hand_index >= player_hand.size(): return
	var d := card_data(String(player_hand[hand_index]))
	if String(d.get("type", "")) == "Hero" or String(d.get("type", "")) == "Legend":
		var slot: int = first_empty(player_slots)
		if slot >= 0: try_play_unit(hand_index, slot)
	else:
		try_play_spell(hand_index)

func try_play_unit(hand_index: int, slot_index: int) -> void:
	if game_over: return
	if hand_index < 0 or hand_index >= player_hand.size(): return
	if slot_index < 0 or slot_index >= player_slots.size(): return
	if not player_slots[slot_index].is_empty(): return
	var cid := String(player_hand[hand_index])
	var d := card_data(cid)
	var cost: int = int(d.get("cost", 0))
	if cost > player_energy:
		status_label.text = "Not enough Energy."
		return
	var t := String(d.get("type", ""))
	if t != "Hero" and t != "Legend": return
	player_energy -= cost
	player_hand.remove_at(hand_index)
	d["current_hp"] = int(d.get("health", 0))
	d["summoning_sickness"] = true
	d["stunned"] = false
	d["shield"] = 0
	player_slots[slot_index] = d
	last_summoned_side = "player"
	last_summoned_index = slot_index
	summon_sfx.play()
	_log("%s summoned [b]%s[/b]." % [player_deck_name.capitalize(), String(d.get("name", ""))])
	if String(d.get("effect_type", "")) != "": resolve_effect(d, true)
	_gain_special_from_card(player_special, player_deck_name, d, true)
	_refresh_all()

func try_play_spell(hand_index: int) -> void:
	if game_over: return
	if hand_index < 0 or hand_index >= player_hand.size(): return
	var cid := String(player_hand[hand_index])
	var d := card_data(cid)
	var t := String(d.get("type", ""))
	if t == "Hero" or t == "Legend": return
	var cost: int = int(d.get("cost", 0))
	if cost > player_energy:
		status_label.text = "Not enough Energy."
		return
	player_energy -= cost
	player_hand.remove_at(hand_index)
	_play_spell_animation(d)
	resolve_effect(d, true)
	_gain_special_from_card(player_special, player_deck_name, d, true)
	_log("%s played [b]%s[/b]." % [player_deck_name.capitalize(), String(d.get("name", ""))])
	_refresh_all()
	check_game_end()

func _play_spell_animation(d: Dictionary) -> void:
	var effect := String(d.get("effect_type", ""))
	var tint := Color(0.58,0.16,0.95,0.0)
	match effect:
		"damage": tint = Color(1.0,0.16,0.10,0.0)
		"heal": tint = Color(0.16,1.0,0.48,0.0)
		"draw": tint = Color(0.18,0.58,1.0,0.0)
		"energy": tint = Color(0.20,0.78,1.0,0.0)
		"buff": tint = Color(1.0,0.68,0.12,0.0)
		"stun": tint = Color(0.46,0.28,1.0,0.0)
		"shield": tint = Color(0.28,0.78,1.0,0.0)
		"revive": tint = Color(0.22,1.0,0.62,0.0)
		_:
			tint = Color(0.64,0.20,1.0,0.0)
	var p := PanelContainer.new()
	p.position = Vector2(780, 310)
	p.size = Vector2(360, 540)
	p.pivot_offset = p.size * 0.5
	p.add_theme_stylebox_override("panel", _gold_panel())
	var art := TextureRect.new(); art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); art.texture=load(String(d.get("art_path",""))); art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED; art.mouse_filter=Control.MOUSE_FILTER_IGNORE; p.add_child(art)
	root_layer.add_child(p)
	p.scale=Vector2(0.18,0.18); p.rotation=deg_to_rad(-11); p.modulate.a=0.0; p.z_index=240
	var flash := ColorRect.new(); flash.color=tint; flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); flash.mouse_filter=Control.MOUSE_FILTER_IGNORE; root_layer.add_child(flash); flash.z_index=225
	var name_label := _label(String(d.get("name","")),28,true); name_label.position=Vector2(510,820); name_label.size=Vector2(900,60); name_label.modulate.a=0.0; root_layer.add_child(name_label); name_label.z_index=245
	var tw := create_tween(); tw.set_parallel(true); tw.set_trans(Tween.TRANS_BACK); tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(p,"scale",Vector2(1.0,1.0),0.24); tw.tween_property(p,"rotation",0.0,0.21); tw.tween_property(p,"modulate:a",1.0,0.12); tw.tween_property(flash,"color:a",0.32,0.12); tw.tween_property(name_label,"modulate:a",1.0,0.14)
	await tw.finished
	# effect-specific movement
	var eff := create_tween(); eff.set_parallel(true)
	if effect == "damage":
		eff.tween_property(p,"position:y",235.0,0.16); eff.tween_property(p,"scale",Vector2(1.12,1.12),0.16)
	elif effect in ["heal","buff","shield"]:
		eff.tween_property(p,"scale",Vector2(1.14,1.14),0.22); eff.tween_property(p,"modulate",Color(1.15,1.15,1.15,1.0),0.20)
	elif effect in ["draw","energy"]:
		eff.tween_property(p,"rotation",deg_to_rad(4),0.12); eff.tween_property(p,"rotation",deg_to_rad(-4),0.12).set_delay(0.12)
	else:
		eff.tween_property(p,"scale",Vector2(1.08,1.08),0.18)
	await eff.finished
	var out := create_tween(); out.set_parallel(true); out.tween_property(p,"modulate:a",0.0,0.20); out.tween_property(p,"scale",Vector2(0.72,0.72),0.20); out.tween_property(flash,"color:a",0.0,0.24); out.tween_property(name_label,"modulate:a",0.0,0.18)
	await out.finished
	p.queue_free(); flash.queue_free(); name_label.queue_free()

func card_data(card_id: String) -> Dictionary:
	return cards.get(card_id, {}).duplicate(true)

func show_preview(d: Dictionary) -> void:
	if d.is_empty() or preview_art == null or preview_text == null: return
	var path := String(d.get("art_path", ""))
	if path != "": preview_art.texture = load(path)
	preview_text.clear()
	preview_text.append_text("[b]%s[/b]\n%s\nCost %s\nATK %s • HP %s\n\n%s" % [String(d.get("name", "")), String(d.get("type", "")), str(d.get("cost", 0)), str(d.get("attack", 0)), str(d.get("health", 0)), String(d.get("description", ""))])

func _log(text: String) -> void:
	var clean := text.replace("[b]","").replace("[/b]","").replace("[color=orange]","").replace("[color=violet]","").replace("[/color]","")
	if root_layer != null and is_instance_valid(root_layer):
		_show_toast(clean)

func _animate_hero_health(is_player: bool, target_hp: int) -> void:
	var label := player_hp_label if is_player else enemy_hp_label
	var bar := player_hp_bar if is_player else enemy_hp_bar
	if label == null or bar == null:
		return
	var old_value: float = bar.value
	var clamped: float = clampf(float(target_hp), 0.0, 25.0)
	var tw := create_tween()
	tw.tween_method(func(v: float):
		bar.value = v
		label.text = str(int(round(v)))
	, old_value, clamped, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _animate_tile_damage(ctrl: Control, old_hp: int, new_hp: int, damage: int) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var bar := ctrl.get_node_or_null("HPBar") as ProgressBar
	var hp_value := ctrl.get_node_or_null("HPValue") as Label
	var float_text := _label("-%d" % damage, 28, true)
	float_text.position = ctrl.global_position + Vector2(ctrl.size.x * 0.5 - 35.0, 34.0)
	float_text.size = Vector2(70, 44)
	float_text.add_theme_color_override("font_color", Color(1.0, 0.20, 0.15))
	root_layer.add_child(float_text)
	float_text.z_index = 340
	var ftw := create_tween().set_parallel(true)
	ftw.tween_property(float_text, "position:y", float_text.position.y - 68.0, 0.44)
	ftw.tween_property(float_text, "modulate:a", 0.0, 0.44)
	ftw.finished.connect(func():
		if is_instance_valid(float_text):
			float_text.queue_free()
	)
	if bar != null:
		var old_bar: float = float(old_hp)
		var target_bar: float = float(maxi(0, new_hp))
		var htw := create_tween()
		htw.tween_method(func(v: float):
			bar.value = v
			if hp_value != null:
				hp_value.text = str(int(round(v)))
		, old_bar, target_bar, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var start_pos := ctrl.position
	var shake := create_tween()
	shake.tween_property(ctrl, "position", start_pos + Vector2(-7, 0), 0.045)
	shake.tween_property(ctrl, "position", start_pos + Vector2(7, 0), 0.045)
	shake.tween_property(ctrl, "position", start_pos, 0.055)

func draw_player() -> void:
	if not player_deck.is_empty(): player_hand.append(player_deck.pop_back())

func draw_enemy() -> void:
	if not enemy_deck.is_empty(): enemy_hand.append(enemy_deck.pop_back())

func first_occupied(arr: Array) -> int:
	for i in range(arr.size()):
		if not arr[i].is_empty(): return i
	return -1

func first_empty(arr: Array) -> int:
	for i in range(arr.size()):
		if arr[i].is_empty(): return i
	return -1

func lowest_hp_index(arr: Array) -> int:
	var idx: int = -1
	var low: int = 9999
	for i in range(arr.size()):
		if not arr[i].is_empty():
			var hp: int = int(arr[i].get("current_hp", 0))
			if hp < low:
				low = hp
				idx = i
	return idx

func resolve_effect(d: Dictionary, from_player: bool) -> void:
	var effect := String(d.get("effect_type", ""))
	var value: int = int(d.get("value", 0))
	var friendly: Array = player_slots if from_player else enemy_slots
	var enemies: Array = enemy_slots if from_player else player_slots
	if effect == "rewind":
		if from_player:
			space_time_sfx.play()
			rewind_last_enemy_turn()
		return
	match effect:
		"damage":
			var e: int = first_occupied(enemies)
			if e >= 0:
				enemies[e]["current_hp"] = int(enemies[e].get("current_hp", 0)) - value
				check_ko(enemies, e)
			else:
				if from_player: enemy_hp -= value
				else: player_hp -= value
		"draw":
			for _i in range(value):
				if from_player: draw_player()
				else: draw_enemy()
		"heal":
			var h: int = lowest_hp_index(friendly)
			if h >= 0:
				friendly[h]["current_hp"] = mini(int(friendly[h].get("health", 0)), int(friendly[h].get("current_hp", 0)) + value)
			else:
				if from_player: player_hp += value
				else: enemy_hp += value
		"buff", "summon_buff":
			var b: int = first_occupied(friendly)
			if b >= 0:
				friendly[b]["attack"] = int(friendly[b].get("attack", 0)) + value
		"stun":
			var s: int = first_occupied(enemies)
			if s >= 0: enemies[s]["stunned"] = true
		"energy":
			if from_player: player_energy += value
			else: enemy_energy += value
		"shield":
			var sh: int = first_occupied(friendly)
			if sh >= 0: friendly[sh]["shield"] = int(friendly[sh].get("shield", 0)) + value
		"tax":
			if from_player: enemy_energy = maxi(0, enemy_energy - value)
			else: player_energy = maxi(0, player_energy - value)
		"hype":
			if from_player: _add_resource(player_special, "Hype", value, 5)
			else: _add_resource(enemy_special, "Hype", value, 5)
		"revive":
			var slot: int = first_empty(friendly)
			var gy: Array = player_graveyard if from_player else enemy_graveyard
			if slot >= 0 and not gy.is_empty():
				var revive := card_data(String(gy.pop_back()))
				revive["current_hp"] = value
				revive["summoning_sickness"] = true
				friendly[slot] = revive
		"resource":
			var resource_key := String(d.get("resource_key", ""))
			if resource_key != "":
				if from_player:
					_add_resource(player_special, resource_key, value, 9)
				else:
					_add_resource(enemy_special, resource_key, value, 9)
		_:
			pass

func _add_resource(state: Dictionary, key: String, amount: int, cap: int = 99) -> void:
	if not state.has(key): return
	state[key] = clampi(int(state[key]) + amount, 0, cap)

func _gain_special_from_card(state: Dictionary, founder: String, d: Dictionary, _player_side: bool) -> void:
	var t := String(d.get("type", ""))
	var effect := String(d.get("effect_type", ""))
	match founder:
		"lucas":
			if "beer" in String(d.get("name", "")).to_lower(): _add_resource(state, "Beer", 1, 5)
			if effect in ["damage", "rewind", "hype"]: _add_resource(state, "Hype", 1, 5)
		"will":
			if t == "Reaction" or effect in ["tax", "stun"]: _add_resource(state, "Corrections", 1, 5)
		"quintus":
			if effect in ["draw", "heal", "energy"]: _add_resource(state, "Enlightenment", 1, 5)
			if effect == "energy": _add_resource(state, "X-Coins", 1, 9)
		"pmc":
			if t == "Gear" or effect in ["buff", "heal"]: _add_resource(state, "Drip", 1, 5)
		"cert":
			if effect == "damage": _add_resource(state, "Rage", 1, 5)
		"chazz":
			if effect == "buff": _add_resource(state, "Support", 1, 5)
			if t == "Reaction": _add_resource(state, "Hype", 1, 5)
		"lev":
			if effect in ["draw", "energy", "heal"]: _add_resource(state, "Passport", 1, 5)

func combat(player_idx: int, enemy_idx: int) -> void:
	if player_idx < 0 or enemy_idx < 0: return
	if player_slots[player_idx].is_empty() or enemy_slots[enemy_idx].is_empty(): return
	var attacker: Dictionary = player_slots[player_idx]
	var defender: Dictionary = enemy_slots[enemy_idx]
	if bool(attacker.get("summoning_sickness", false)):
		status_label.text = "That Legend just entered and cannot attack yet."
		selected_player_slot = -1
		_refresh_boards()
		return
	if bool(attacker.get("stunned", false)):
		attacker["stunned"] = false
		status_label.text = "That Legend is stunned and loses its attack."
		selected_player_slot = -1
		_refresh_boards()
		return
	await _animate_attack(player_idx, enemy_idx)
	var a_atk: int = int(attacker.get("attack", 0))
	var d_atk: int = int(defender.get("attack", 0))
	var d_shield: int = int(defender.get("shield", 0))
	var a_shield: int = int(attacker.get("shield", 0))
	var to_defender: int = maxi(0, a_atk - d_shield)
	var to_attacker: int = maxi(0, d_atk - a_shield)
	var old_defender_hp: int = int(defender.get("current_hp", 0))
	var old_attacker_hp: int = int(attacker.get("current_hp", 0))
	defender["current_hp"] = old_defender_hp - to_defender
	attacker["current_hp"] = old_attacker_hp - to_attacker
	attacker["summoning_sickness"] = true
	attack_sfx.play()
	_log("%s attacked %s." % [String(attacker.get("name", "")), String(defender.get("name", ""))])
	if player_deck_name == "lucas" and String(attacker.get("id", "")) == "lucas_hero" and int(attacker.get("current_hp", 0)) > 0 and to_attacker >= to_defender:
		_add_resource(player_special, "Hype", 1, 5)
	if player_deck_name == "lev": _add_resource(player_special, "Streak", 1, 5)
	if enemy_deck_name == "cert" and to_defender > 0: _add_resource(enemy_special, "Rage", 1, 5)
	if enemy_idx < enemy_slot_controls.size(): _animate_tile_damage(enemy_slot_controls[enemy_idx], old_defender_hp, int(defender.get("current_hp",0)), to_defender)
	if player_idx < player_slot_controls.size() and to_attacker > 0: _animate_tile_damage(player_slot_controls[player_idx], old_attacker_hp, int(attacker.get("current_hp",0)), to_attacker)
	await get_tree().create_timer(0.34).timeout
	check_ko(enemy_slots, enemy_idx)
	check_ko(player_slots, player_idx)
	selected_player_slot = -1
	_refresh_all()
	check_game_end()

func _animate_attack(player_idx: int, enemy_idx: int) -> void:
	if player_idx >= player_slot_controls.size() or enemy_idx >= enemy_slot_controls.size():
		return
	var a := player_slot_controls[player_idx]
	var d := enemy_slot_controls[enemy_idx]
	if not is_instance_valid(a) or not is_instance_valid(d):
		return
	var start := a.position
	var target := d.position + Vector2(0, 250)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_IN)
	tw.tween_property(a, "position", start + Vector2(0,-20), 0.07)
	tw.tween_property(a, "position", target, 0.13)
	tw.tween_callback(func():
		d.modulate = Color(2.0,0.42,0.42,1.0)
		d.rotation = deg_to_rad(3)
		attack_sfx.play()
		_spawn_impact(d.global_position + d.size*0.5)
	)
	tw.tween_property(a, "position", start, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(d, "modulate", Color.WHITE, 0.20)
	tw.parallel().tween_property(d, "rotation", 0.0, 0.20)
	await tw.finished

func check_ko(arr: Array, idx: int) -> void:
	if idx < 0 or idx >= arr.size() or arr[idx].is_empty():
		return
	if int(arr[idx].get("current_hp", 0)) <= 0:
		var dead: Dictionary = arr[idx]
		ko_sfx.play()
		_log("[color=orange]%s was KO'd and sent to the Graveyard.[/color]" % String(dead.get("name", "")))
		var side_player: bool = arr == player_slots
		var controls: Array[Control] = player_slot_controls if side_player else enemy_slot_controls
		if idx < controls.size() and is_instance_valid(controls[idx]):
			var ctrl := controls[idx]
			var tw := create_tween(); tw.set_parallel(true); tw.tween_property(ctrl,"scale",Vector2(0.15,0.15),0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN); tw.tween_property(ctrl,"rotation",deg_to_rad(18 if side_player else -18),0.24); tw.tween_property(ctrl,"modulate:a",0.0,0.20)
		if side_player:
			player_graveyard.append(dead["id"])
		else:
			enemy_graveyard.append(dead["id"])
		arr[idx] = {}

func _attack_button() -> void:
	if selected_player_slot < 0:
		status_label.text = "Select one of your Legends, then click an enemy target."
		_show_toast("Choose an attacker first.")
		return
	if first_occupied(enemy_slots) >= 0:
		status_label.text = "Choose the enemy Legend you want to attack."
		return
	attack_direct()

func attack_direct() -> void:
	if selected_player_slot < 0:
		status_label.text = "Select one of your Legends first."
		return
	if first_occupied(enemy_slots) >= 0:
		status_label.text = "Clear the enemy field first."
		return
	var attacker: Dictionary = player_slots[selected_player_slot]
	if attacker.is_empty():
		return
	if bool(attacker.get("summoning_sickness", false)):
		status_label.text = "That Legend cannot attack yet."
		return
	if bool(attacker.get("stunned", false)):
		attacker["stunned"] = false
		status_label.text = "That Legend was stunned and loses its attack."
		selected_player_slot = -1
		_refresh_all()
		return
	var attack_slot: int = selected_player_slot
	var damage: int = int(attacker.get("attack", 0))
	await _animate_player_direct_attack(attack_slot, damage)
	enemy_hp -= damage
	attacker["summoning_sickness"] = true
	attack_sfx.play()
	_log("%s dealt %d direct damage." % [String(attacker.get("name", "")), damage])
	selected_player_slot = -1
	_refresh_all()
	check_game_end()

func _animate_player_direct_attack(player_idx: int, damage: int) -> void:
	if player_idx < 0 or player_idx >= player_slot_controls.size():
		return
	var attacker_ctrl := player_slot_controls[player_idx]
	if not is_instance_valid(attacker_ctrl):
		return
	var start_pos := attacker_ctrl.position
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(attacker_ctrl, "position", start_pos + Vector2(0, -18), 0.06)
	tw.tween_property(attacker_ctrl, "position", start_pos + Vector2(-165, -315), 0.16)
	tw.tween_callback(func():
		_spawn_impact(Vector2(148, 165))
		attack_sfx.play()
		var dmg := _label("-%d" % damage, 36, true)
		dmg.position = Vector2(95, 130)
		dmg.size = Vector2(110, 60)
		dmg.add_theme_color_override("font_color", Color(1.0, 0.18, 0.14))
		root_layer.add_child(dmg)
		dmg.z_index = 350
		var dt := create_tween().set_parallel(true)
		dt.tween_property(dmg, "position:y", 70.0, 0.44)
		dt.tween_property(dmg, "modulate:a", 0.0, 0.44)
		dt.finished.connect(func():
			if is_instance_valid(dmg):
				dmg.queue_free()
		)
	)
	tw.tween_property(attacker_ctrl, "position", start_pos, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished

func hero_power() -> void:
	if game_over: return
	if player_energy < 2:
		status_label.text = "Hero Power requires 2 Energy."
		return
	player_energy -= 2
	match player_deck_name:
		"lucas":
			_add_resource(player_special, "Beer", 1, 5)
			_add_resource(player_special, "Hype", 1, 5)
			_log("Lucas used [b]Crack Another One[/b]: +1 Beer, +1 Hype.")
		"will":
			_add_resource(player_special, "Corrections", 1, 5)
			enemy_energy = maxi(0, enemy_energy - 1)
			_log("Will made a correction: +1 Correction, enemy loses 1 Energy.")
		"quintus":
			_add_resource(player_special, "Enlightenment", 1, 5)
			_add_resource(player_special, "X-Coins", 1, 9)
			draw_player()
			_log("Quintus invested in the future: +1 Enlightenment, +1 X-Coin, draw 1.")
		"pmc":
			_add_resource(player_special, "Drip", 1, 5)
			var b: int = first_occupied(player_slots)
			if b >= 0: player_slots[b]["attack"] = int(player_slots[b].get("attack", 0)) + 2
			_log("PMC applied premium Drip: +1 Drip and +2 ATK to an ally.")
		"cert":
			_add_resource(player_special, "Rage", 1, 5)
			var e: int = first_occupied(enemy_slots)
			if e >= 0:
				enemy_slots[e]["current_hp"] = int(enemy_slots[e].get("current_hp", 0)) - 2
				check_ko(enemy_slots, e)
			_log("Cert built Rage and fired a 2-damage punish.")
		"chazz":
			_add_resource(player_special, "Support", 1, 5)
			_add_resource(player_special, "Hype", 1, 5)
			var c: int = first_occupied(player_slots)
			if c >= 0: player_slots[c]["attack"] = int(player_slots[c].get("attack", 0)) + 2
			_log("Chazz hyped the team: +1 Support, +1 Hype, ally +2 ATK.")
		"lev":
			_add_resource(player_special, "Passport", 1, 5)
			player_hp += 2
			draw_player()
			_log("Lev stamped the Passport: heal 2 and draw 1.")
	_refresh_all()

func use_ultimate() -> void:
	if game_over: return
	match player_deck_name:
		"lucas":
			if int(player_special.get("Hype", 0)) < 5:
				status_label.text = "Lucas needs 5 Hype."
				return
			space_time_sfx.play()
			_show_ultimate_flash("LUCAS — SPACE-TIME REWIND", Color(0.62,0.16,1.0,0.85))
			player_special["Hype"] = 0
			rewind_last_enemy_turn()
			_log("[color=violet][b]LUCAS ULTIMATE — I TRAVELED THROUGH SPACE AND TIME![/b][/color]")
		"will":
			if int(player_special.get("Corrections", 0)) < 5:
				status_label.text = "Will needs 5 Corrections."
				return
			player_special["Corrections"] = 0
			enemy_energy = 0
			draw_player()
			_log("[b]CORRECTION REQUIRED[/b] — Will shuts down the enemy's Energy and draws 1.")
		"quintus":
			if int(player_special.get("Enlightenment", 0)) < 5:
				status_label.text = "Quintus needs 5 Enlightenment."
				return
			player_special["Enlightenment"] = 0
			var bonus: int = 1 + int(floor(float(player_special.get("X-Coins", 0)) / 2.0))
			for i in range(player_slots.size()):
				if not player_slots[i].is_empty():
					player_slots[i]["attack"] = int(player_slots[i].get("attack", 0)) + bonus
					player_slots[i]["current_hp"] = int(player_slots[i].get("current_hp", 0)) + bonus
			_log("[b]TRUST THE PROCESS[/b] — Quintus converts insight into a team-wide buff.")
		"pmc":
			if int(player_special.get("Drip", 0)) < 5:
				status_label.text = "PMC needs 5 Drip."
				return
			player_special["Drip"] = 0
			for i in range(player_slots.size()):
				if not player_slots[i].is_empty():
					player_slots[i]["attack"] = int(player_slots[i].get("attack", 0)) + 2
					player_slots[i]["current_hp"] = int(player_slots[i].get("current_hp", 0)) + 2
			_log("[b]ONE PERCENTERS ONLY[/b] — the whole team gets +2/+2.")
		"cert":
			if int(player_special.get("Rage", 0)) < 5:
				status_label.text = "Cert needs 5 Rage."
				return
			player_special["Rage"] = 0
			var slot: int = first_empty(player_slots)
			if slot >= 0 and not player_graveyard.is_empty():
				var revived := card_data(String(player_graveyard.pop_back()))
				revived["current_hp"] = maxi(1, int(revived.get("health", 1)))
				revived["attack"] = int(revived.get("attack", 0)) * 2
				revived["summoning_sickness"] = false
				player_slots[slot] = revived
			_log("[b]RUN IT BACK![/b] — Cert brings a Legend back with doubled ATK.")
		"chazz":
			if int(player_special.get("Support", 0)) < 5:
				status_label.text = "Chazz needs 5 Support."
				return
			player_special["Support"] = 0
			for i in range(player_slots.size()):
				if not player_slots[i].is_empty():
					player_slots[i]["attack"] = int(player_slots[i].get("attack", 0)) + 3
			_log("[b]EVERYBODY CAN WIN[/b] — Chazz gives the whole squad +3 ATK.")
		"lev":
			if int(player_special.get("Passport", 0)) < 5:
				status_label.text = "Lev needs 5 Passport Stamps."
				return
			player_special["Passport"] = 0
			player_special["Streak"] = 5
			player_hp += 5
			draw_player()
			draw_player()
			_log("[b]INTERNATIONAL BUSINESS[/b] — Lev heals 5, draws 2, and maxes Streak.")
	_refresh_all()
	check_game_end()

func lucas_ultimate() -> void:
	if player_deck_name != "lucas": return
	if int(player_special.get("Hype", 0)) < 5:
		status_label.text = "Lucas needs 5 Hype."
		return
	space_time_sfx.play()
	_add_resource(player_special, "Hype", -5, 5)
	rewind_last_enemy_turn()
	_refresh_all()

func snapshot_state() -> Dictionary:
	return {
		"player_hp": player_hp, "enemy_hp": enemy_hp,
		"player_energy": player_energy, "enemy_energy": enemy_energy,
		"player_max_energy": player_max_energy, "enemy_max_energy": enemy_max_energy,
		"player_hand": player_hand.duplicate(true), "enemy_hand": enemy_hand.duplicate(true),
		"player_deck": player_deck.duplicate(true), "enemy_deck": enemy_deck.duplicate(true),
		"player_slots": player_slots.duplicate(true), "enemy_slots": enemy_slots.duplicate(true),
		"player_graveyard": player_graveyard.duplicate(true), "enemy_graveyard": enemy_graveyard.duplicate(true),
		"player_special": player_special.duplicate(true), "enemy_special": enemy_special.duplicate(true)
	}

func rewind_last_enemy_turn() -> void:
	if history_snapshot.is_empty(): return
	player_hp = int(history_snapshot["player_hp"])
	enemy_hp = int(history_snapshot["enemy_hp"])
	player_energy = int(history_snapshot["player_energy"])
	enemy_energy = int(history_snapshot["enemy_energy"])
	player_max_energy = int(history_snapshot["player_max_energy"])
	enemy_max_energy = int(history_snapshot["enemy_max_energy"])
	player_hand = history_snapshot["player_hand"].duplicate(true)
	enemy_hand = history_snapshot["enemy_hand"].duplicate(true)
	player_deck = history_snapshot["player_deck"].duplicate(true)
	enemy_deck = history_snapshot["enemy_deck"].duplicate(true)
	player_slots = history_snapshot["player_slots"].duplicate(true)
	enemy_slots = history_snapshot["enemy_slots"].duplicate(true)
	player_graveyard = history_snapshot["player_graveyard"].duplicate(true)
	enemy_graveyard = history_snapshot["enemy_graveyard"].duplicate(true)
	player_special = history_snapshot["player_special"].duplicate(true)
	enemy_special = history_snapshot["enemy_special"].duplicate(true)
	_log("[color=violet][b]I TRAVELED THROUGH SPACE AND TIME![/b][/color] The enemy turn was rewound.")

func end_turn() -> void:
	if game_over: return
	history_snapshot = snapshot_state()
	selected_player_slot = -1
	for i in range(player_slots.size()):
		if not player_slots[i].is_empty(): player_slots[i]["summoning_sickness"] = false
	await enemy_turn()
	if game_over: return
	turn_no += 1
	player_max_energy = mini(10, player_max_energy + 1)
	player_energy = player_max_energy
	draw_player()
	if player_deck_name == "quintus": _add_resource(player_special, "Enlightenment", 1, 5)
	status_label.text = "Your turn."
	_refresh_all()
	_show_turn_banner("YOUR TURN")

func enemy_turn() -> void:
	enemy_max_energy = mini(10, enemy_max_energy + 1)
	enemy_energy = enemy_max_energy
	for i in range(enemy_slots.size()):
		if not enemy_slots[i].is_empty(): enemy_slots[i]["summoning_sickness"] = false
	draw_enemy()
	# Play up to two affordable cards.
	for _play in range(2):
		var chosen: int = -1
		for i in range(enemy_hand.size()):
			var d := card_data(String(enemy_hand[i]))
			if int(d.get("cost", 0)) <= enemy_energy:
				if (String(d.get("type", "")) == "Hero" or String(d.get("type", "")) == "Legend") and first_empty(enemy_slots) >= 0:
					chosen = i
					break
				elif String(d.get("type", "")) != "Hero" and String(d.get("type", "")) != "Legend":
					chosen = i
					break
		if chosen < 0: break
		var cid := String(enemy_hand[chosen])
		var d := card_data(cid)
		enemy_energy -= int(d.get("cost", 0))
		enemy_hand.remove_at(chosen)
		var t := String(d.get("type", ""))
		if t == "Hero" or t == "Legend":
			var slot: int = first_empty(enemy_slots)
			d["current_hp"] = int(d.get("health", 0))
			d["summoning_sickness"] = true
			d["stunned"] = false
			d["shield"] = 0
			enemy_slots[slot] = d
			last_summoned_side = "enemy"
			last_summoned_index = slot
			summon_sfx.play()
			if String(d.get("effect_type", "")) != "":
				resolve_effect(d, false)
			_gain_special_from_card(enemy_special, enemy_deck_name, d, false)
			_log("%s summoned [b]%s[/b]." % [enemy_deck_name.capitalize(), String(d.get("name", ""))])
		else:
			resolve_effect(d, false)
			_gain_special_from_card(enemy_special, enemy_deck_name, d, false)
			_log("%s played [b]%s[/b]." % [enemy_deck_name.capitalize(), String(d.get("name", ""))])
	# Attack with ready units.
	for i in range(enemy_slots.size()):
		if enemy_slots[i].is_empty(): continue
		if bool(enemy_slots[i].get("summoning_sickness", false)): continue
		if bool(enemy_slots[i].get("stunned", false)):
			enemy_slots[i]["stunned"] = false
			continue
		var target: int = first_occupied(player_slots)
		if target >= 0:
			var atk: int = int(enemy_slots[i].get("attack", 0))
			var ret: int = int(player_slots[target].get("attack", 0))
			var old_player_card_hp: int = int(player_slots[target].get("current_hp", 0))
			var old_enemy_card_hp: int = int(enemy_slots[i].get("current_hp", 0))
			await _animate_enemy_attack(i, target)
			player_slots[target]["current_hp"] = old_player_card_hp - atk
			enemy_slots[i]["current_hp"] = old_enemy_card_hp - ret
			if target < player_slot_controls.size(): _animate_tile_damage(player_slot_controls[target], old_player_card_hp, int(player_slots[target].get("current_hp",0)), atk)
			if i < enemy_slot_controls.size() and ret > 0: _animate_tile_damage(enemy_slot_controls[i], old_enemy_card_hp, int(enemy_slots[i].get("current_hp",0)), ret)
			await get_tree().create_timer(0.30).timeout
			check_ko(player_slots, target)
			check_ko(enemy_slots, i)
		else:
			var direct_damage: int = int(enemy_slots[i].get("attack", 0))
			await _animate_enemy_direct_attack(i, direct_damage)
			player_hp -= direct_damage
			attack_sfx.play()
			_animate_hero_health(true, player_hp)
	if enemy_deck_name == "cert" and player_hp < 25: _add_resource(enemy_special, "Rage", 1, 5)
	_refresh_all()
	check_game_end()

func _animate_enemy_attack(enemy_idx: int, player_idx: int) -> void:
	if enemy_idx >= enemy_slot_controls.size() or player_idx >= player_slot_controls.size():
		return
	var a := enemy_slot_controls[enemy_idx]
	var d := player_slot_controls[player_idx]
	if not is_instance_valid(a) or not is_instance_valid(d): return
	var start := a.position
	var target := d.position - Vector2(0, 250)
	var tw := create_tween(); tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(a,"position",start+Vector2(0,18),0.07)
	tw.tween_property(a,"position",target,0.13)
	tw.tween_callback(func():
		d.modulate=Color(2.0,0.45,0.45,1.0)
		_spawn_impact(d.global_position+d.size*0.5)
		attack_sfx.play()
	)
	tw.tween_property(a,"position",start,0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(d,"modulate",Color.WHITE,0.20)
	await tw.finished

func _animate_enemy_direct_attack(enemy_idx: int, damage: int) -> void:
	if enemy_idx >= enemy_slot_controls.size(): return
	var a := enemy_slot_controls[enemy_idx]
	if not is_instance_valid(a): return
	var start := a.position
	var tw := create_tween(); tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(a,"position",start+Vector2(-160,320),0.18)
	tw.tween_callback(func():
		_spawn_impact(Vector2(150,900))
		attack_sfx.play()
		var dmg := _label("-%d" % damage,34,true); dmg.position=Vector2(150,780); dmg.size=Vector2(100,55); dmg.add_theme_color_override("font_color",Color(1,0.22,0.18)); root_layer.add_child(dmg); dmg.z_index=330
		var dt:=create_tween(); dt.set_parallel(true); dt.tween_property(dmg,"position:y",710.0,0.42); dt.tween_property(dmg,"modulate:a",0.0,0.42); dt.finished.connect(func():
			if is_instance_valid(dmg):
				dmg.queue_free()
		)
	)
	tw.tween_property(a,"position",start,0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished

func check_game_end() -> void:
	if enemy_hp <= 0:
		enemy_hp = 0
		game_over = true
		show_end_overlay("YOU WIN")
	elif player_hp <= 0:
		player_hp = 0
		game_over = true
		show_end_overlay("YOU LOSE")

func show_end_overlay(text: String) -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_layer.add_child(shade)
	var p := _panel(Vector2(660, 330), Vector2(600, 350), Color(0.02, 0.025, 0.05, 0.99), Color(1.0, 0.72, 0.18, 0.98), 26)
	p.z_index = 100
	var l := _label(text, 58, true)
	l.position = Vector2(30, 50)
	l.size = Vector2(540, 80)
	p.add_child(l)
	var rematch := _button("REMATCH", start_match, true)
	rematch.position = Vector2(110, 170)
	rematch.size = Vector2(380, 62)
	p.add_child(rematch)
	var menu := _button("MAIN MENU", show_menu)
	menu.position = Vector2(160, 250)
	menu.size = Vector2(280, 48)
	p.add_child(menu)

# ---------------- GALLERY ----------------
func _show_ultimate_flash(text: String, tint: Color) -> void:
	var overlay := ColorRect.new(); overlay.color=Color(tint.r,tint.g,tint.b,0.0); overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE; root_layer.add_child(overlay); overlay.z_index=280
	var label := _label(text,46,true); label.position=Vector2(480,420); label.size=Vector2(960,120); label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; label.add_theme_color_override("font_color",Color(1,1,1)); overlay.add_child(label)
	var tw:=create_tween(); tw.tween_property(overlay,"color:a",0.60,0.12); tw.tween_interval(0.45); tw.tween_property(overlay,"color:a",0.0,0.25); tw.finished.connect(func():
		if is_instance_valid(overlay):
			overlay.queue_free()
	)

func _spawn_impact(global_pos: Vector2) -> void:
	for i in range(8):
		var shard := ColorRect.new()
		shard.color = Color(1.0, 0.55 + float(i%3)*0.12, 0.12, 0.95)
		shard.size = Vector2(10, 28)
		shard.position = global_pos - shard.size*0.5
		shard.rotation = deg_to_rad(float(i)*45.0)
		shard.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root_layer.add_child(shard)
		shard.z_index = 250
		var dir := Vector2.RIGHT.rotated(deg_to_rad(float(i)*45.0))
		var tw := create_tween(); tw.set_parallel(true); tw.tween_property(shard,"position",shard.position+dir*95.0,0.24); tw.tween_property(shard,"modulate:a",0.0,0.24); tw.tween_property(shard,"scale",Vector2(0.2,1.6),0.24); tw.finished.connect(func():
			if is_instance_valid(shard):
				shard.queue_free()
		)

func _show_turn_banner(text: String) -> void:
	var banner := Label.new()
	banner.text = text
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 42)
	banner.add_theme_color_override("font_color", Color(1.0,0.83,0.30))
	banner.add_theme_stylebox_override("normal", _style(Color(0.02,0.025,0.06,0.88),Color(1.0,0.65,0.12,0.95),28,4))
	banner.position = Vector2(650, 450)
	banner.size = Vector2(620, 100)
	banner.modulate.a = 0.0
	banner.scale = Vector2(0.8,0.8)
	banner.pivot_offset = banner.size*0.5
	root_layer.add_child(banner)
	banner.z_index = 300
	var tw := create_tween(); tw.set_parallel(true); tw.tween_property(banner,"modulate:a",1.0,0.12); tw.tween_property(banner,"scale",Vector2.ONE,0.18).set_trans(Tween.TRANS_BACK)
	await tw.finished
	var out := create_tween(); out.tween_interval(0.55); out.tween_property(banner,"modulate:a",0.0,0.20); out.finished.connect(func():
		if is_instance_valid(banner):
			banner.queue_free()
	)

func _show_toast(text: String) -> void:
	var toast := _label(text,16,true)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.position=Vector2(620,930); toast.size=Vector2(680,78); toast.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toast.add_theme_stylebox_override("normal",_style(Color(0.01,0.02,0.05,0.94),Color(0.31,0.72,1.0,0.85),18,2))
	root_layer.add_child(toast); toast.z_index=400
	var tw:=create_tween(); tw.tween_interval(1.8); tw.tween_property(toast,"modulate:a",0.0,0.25); tw.finished.connect(func():
		if is_instance_valid(toast):
			toast.queue_free()
	)

func show_gallery() -> void:
	_clear_screen()
	_play_menu_music()
	root_layer = Control.new()
	root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_layer)
	_background("res://art/ui/menu_stage_clean_v3.png")
	var title := _label("FRIENDLY FIRE — CARD GALLERY", 36, true)
	title.position = Vector2(480, 25)
	title.size = Vector2(960, 60)
	root_layer.add_child(title)
	var back := _button("BACK", show_menu)
	back.position = Vector2(30, 25)
	back.size = Vector2(130, 44)
	root_layer.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(40, 100)
	scroll.size = Vector2(1840, 930)
	root_layer.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 22)
	scroll.add_child(grid)
	for cid in cards.keys():
		var d = cards[cid]
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(205, 310)
		p.add_theme_stylebox_override("panel", _gold_panel())
		var tx := TextureRect.new()
		tx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tx.texture = load(String(d.get("art_path", "")))
		tx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p.add_child(tx)
		grid.add_child(p)
