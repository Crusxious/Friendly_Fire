extends PanelContainer

signal card_dropped(hand_index: int, card_id: String, slot_index: int, zone_kind: String)

var slot_index: int = -1
var zone_kind: String = "unit"
var occupied: bool = false
var normal_style: StyleBoxFlat
var active_style: StyleBoxFlat

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func configure(index: int, kind: String, is_occupied: bool) -> void:
	slot_index = index
	zone_kind = kind
	occupied = is_occupied

func set_visuals(normal: StyleBoxFlat, active: StyleBoxFlat) -> void:
	normal_style = normal
	active_style = active
	add_theme_stylebox_override("panel", normal_style)

func _can_drop_data(_at_position: Vector2, data) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if String(data.get("kind", "")) != "hand_card":
		return false
	var t := String(data.get("card_type", ""))
	var ok := false
	if zone_kind == "unit":
		ok = not occupied and (t == "Hero" or t == "Legend")
	elif zone_kind == "spell":
		ok = not (t == "Hero" or t == "Legend")
	if ok and active_style != null:
		add_theme_stylebox_override("panel", active_style)
	return ok

func _drop_data(_at_position: Vector2, data) -> void:
	if normal_style != null:
		add_theme_stylebox_override("panel", normal_style)
	emit_signal("card_dropped", int(data.get("hand_index", -1)), String(data.get("card_id", "")), slot_index, zone_kind)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and normal_style != null:
		add_theme_stylebox_override("panel", normal_style)
