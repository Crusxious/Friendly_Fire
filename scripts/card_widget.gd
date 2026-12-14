extends PanelContainer

signal inspect_request(card_id: String)
signal quick_play_request(hand_index: int)

var card_id: String = ""
var hand_index: int = -1
var card_type: String = ""
var draggable: bool = false
var image_rect: TextureRect
var built: bool = false
var rest_position: Vector2 = Vector2.ZERO
var rest_rotation: float = 0.0
var hover_lift: float = 34.0
var _hovering: bool = false
var _anim: Tween

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	if built:
		return
	built = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	pivot_offset = Vector2(86, 126)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.015, 0.018, 0.035, 1.0)
	frame.border_color = Color(0.95, 0.73, 0.26, 0.96)
	frame.set_border_width_all(3)
	frame.corner_radius_top_left = 14
	frame.corner_radius_top_right = 14
	frame.corner_radius_bottom_left = 14
	frame.corner_radius_bottom_right = 14
	add_theme_stylebox_override("panel", frame)

	image_rect = TextureRect.new()
	image_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image_rect)

	mouse_entered.connect(_on_enter)
	mouse_exited.connect(_on_exit)
	gui_input.connect(_on_gui_input)

func set_card(data: Dictionary, index: int, allow_drag: bool = true) -> void:
	_build_ui()
	card_id = String(data.get("id", ""))
	hand_index = index
	card_type = String(data.get("type", ""))
	draggable = allow_drag
	custom_minimum_size = Vector2(172, 258)
	size = custom_minimum_size
	pivot_offset = size * 0.5
	var p := String(data.get("art_path", ""))
	if p != "":
		image_rect.texture = load(p)

func set_rest_transform(pos: Vector2, rot: float) -> void:
	rest_position = pos
	rest_rotation = rot
	position = pos
	rotation = rot

func _get_drag_data(_at_position: Vector2):
	if not draggable or hand_index < 0:
		return null
	_hovering = false
	if _anim != null and _anim.is_valid():
		_anim.kill()
	position = rest_position
	rotation = rest_rotation
	scale = Vector2.ONE
	var preview := TextureRect.new()
	preview.texture = image_rect.texture
	preview.custom_minimum_size = Vector2(206, 309)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.modulate = Color(1, 1, 1, 0.98)
	preview.rotation = rest_rotation * 0.25
	set_drag_preview(preview)
	return {
		"kind": "hand_card",
		"hand_index": hand_index,
		"card_id": card_id,
		"card_type": card_type
	}

func _on_enter() -> void:
	if not draggable:
		emit_signal("inspect_request", card_id)
		return
	_hovering = true
	emit_signal("inspect_request", card_id)
	if _anim != null and _anim.is_valid():
		_anim.kill()
	_anim = create_tween()
	_anim.set_parallel(true)
	_anim.set_trans(Tween.TRANS_QUAD)
	_anim.set_ease(Tween.EASE_OUT)
	_anim.tween_property(self, "position", rest_position + Vector2(0, -hover_lift), 0.11)
	_anim.tween_property(self, "rotation", rest_rotation * 0.25, 0.11)
	_anim.tween_property(self, "scale", Vector2(1.10, 1.10), 0.11)
	z_index = 50

func _on_exit() -> void:
	_hovering = false
	if _anim != null and _anim.is_valid():
		_anim.kill()
	_anim = create_tween()
	_anim.set_parallel(true)
	_anim.set_trans(Tween.TRANS_QUAD)
	_anim.set_ease(Tween.EASE_OUT)
	_anim.tween_property(self, "position", rest_position, 0.11)
	_anim.tween_property(self, "rotation", rest_rotation, 0.11)
	_anim.tween_property(self, "scale", Vector2.ONE, 0.11)
	z_index = 0

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			emit_signal("quick_play_request", hand_index)
