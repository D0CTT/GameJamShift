extends Control
const GAMEPAD = preload("res://scripts/input/gamepad_controls.gd")
## Temporary control reminders; never displays puzzle objectives.
@onready var player: CharacterBody3D = get_node("../../Clearing/Player") as CharacterBody3D
var panel: PanelContainer
var rows: VBoxContainer
var last_message := ""
var elapsed := 0.0
var carry_elapsed := 0.0
var throw_elapsed := 0.0
var carry_seen := false
var throw_seen := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.position = Vector2(48, 48)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10251ee8")
	style.border_color = Color("b99a58")
	style.set_border_width_all(1)
	style.border_width_left = 4
	style.set_corner_radius_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 24
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	panel.add_child(rows)
	panel.hide()
	hide()

func _key(parent: Control, value: String) -> void:
	var cap := Label.new()
	cap.text = value
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.custom_minimum_size = Vector2(38, 38)
	cap.add_theme_font_size_override("font_size", 22)
	cap.add_theme_color_override("font_color", Color("fff1cf"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("365747")
	style.border_color = Color("d6b66e")
	style.set_border_width_all(1)
	style.border_width_bottom = 4
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	cap.add_theme_stylebox_override("normal", style)
	parent.add_child(cap)

func _control(keys: String, action: String) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 12)
	rows.add_child(row)
	if keys == "WASD":
		var cluster := VBoxContainer.new()
		cluster.add_theme_constant_override("separation", 3)
		row.add_child(cluster)
		var top := HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		cluster.add_child(top)
		_key(top, "W")
		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 3)
		cluster.add_child(bottom)
		for k in ["A", "S", "D"]:
			_key(bottom, k)
	else:
		_key(row, keys)
	var caption := Label.new()
	caption.text = action
	caption.add_theme_font_size_override("font_size", 25)
	caption.add_theme_color_override("font_color", Color("f4d18a"))
	row.add_child(caption)

func _render(message: String) -> void:
	if message == last_message:
		return
	last_message = message
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	panel.visible = not message.is_empty()
	if message.is_empty():
		return
	for entry in message.split("    "):
		var parts := entry.split(" · ", false, 1)
		if parts.size() == 2:
			_control(parts[0], parts[1])
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.25)

func _process(delta: float) -> void:
	visible = bool(player.get("controls_enabled")) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and GameState.current_level == 1 and GameState.phase == GameState.Phase.ASCENT and not LevelManager.travel_busy and not GameState.level_01_completed
	if not visible:
		return
	elapsed += delta
	var held := player.get("held_item") as Node3D
	var carrying := is_instance_valid(held)
	var ball := carrying and str(held.get("item_id")) == "exploration_snowball"
	if carrying and not carry_seen:
		carry_seen = true
		carry_elapsed = 7.0
	if ball and not throw_seen:
		throw_seen = true
		throw_elapsed = 7.0
	var es: bool = LanguageManager.current_locale == "es"
	var message := ""
	if GAMEPAD.using_gamepad():
		if ball and throw_elapsed > 0.0:
			message = GAMEPAD.fire_name() + (" · Throw" if not es else " · Lanzar")
			throw_elapsed -= delta
		elif carrying and carry_elapsed > 0.0:
			message = GAMEPAD.confirm_name() + (" · Interact    " if not es else " · Interactuar    ") + GAMEPAD.drop_name() + (" · Drop" if not es else " · Soltar")
			carry_elapsed -= delta
		elif elapsed < 9.0:
			message = "L STICK · Move    R STICK · Look" if not es else "L STICK · Moverse    R STICK · Mirar"
		elif elapsed < 17.0:
			message = GAMEPAD.confirm_name() + (" · Interact    L3 · Sprint    " if not es else " · Interactuar    L3 · Correr    ") + GAMEPAD.jump_name() + (" · Jump" if not es else " · Saltar")
	elif ball and throw_elapsed > 0.0:
		message = "LMB · Throw" if not es else "Clic izquierdo · Lanzar"
		throw_elapsed -= delta
	elif carrying and carry_elapsed > 0.0:
		message = "E · Interact    Q · Drop" if not es else "E · Interactuar    Q · Soltar"
		carry_elapsed -= delta
	elif elapsed < 9.0:
		message = "WASD · Move    Mouse · Look" if not es else "WASD · Moverse    Ratón · Mirar"
	elif elapsed < 17.0:
		message = "E · Interact    Shift · Sprint    Space · Jump" if not es else "E · Interactuar    Shift · Correr    Espacio · Saltar"
	_render(message)
