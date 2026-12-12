extends Control
## Tutorial secuencial minimalista con estilo navideño.
## Solo muestra la acción actual y la tecla correspondiente.

const TASKS: Array[String] = ["move", "interact", "drop", "jump", "sprint"]
const TEXT_WHITE := Color(0.97, 0.98, 0.99)
const TEXT_SOFT := Color(0.86, 0.92, 0.88)
const CHRISTMAS_GOLD := Color(0.96, 0.82, 0.45, 1.0)

@onready var player: CharacterBody3D = get_node("../../Clearing/Player") as CharacterBody3D

var action_text: Label
var keys_holder: HBoxContainer
var status_text: Label
var instruction_column: VBoxContainer
var fade_tween: Tween

var started := false
var finished := false
var advancing := false
var previous_position := Vector3.ZERO
var moved := 0.0
var sprinted := 0.0
var drop_armed := false
var drop_timeout := 0.0
var current_index := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel()
	visible = false
	if is_instance_valid(player):
		previous_position = player.global_position
		if player.has_signal("held_item_changed"):
			player.held_item_changed.connect(_on_held_item_changed)
	LanguageManager.language_changed.connect(_on_language_changed)
	_translate()
	_refresh_display()


func _physics_process(delta: float) -> void:
	if finished or not is_instance_valid(player):
		return
	if not _playing():
		visible = false
		if started and not advancing:
			started = false
		if fade_tween and fade_tween.is_running():
			fade_tween.kill()
		drop_armed = false
		return
	if not started:
		started = true
		previous_position = player.global_position
		instruction_column.modulate.a = 0.0
		visible = true
		_fade_to(1.0, 0.4)
	else:
		visible = true

	var now: Vector3 = player.global_position
	var distance := Vector2(now.x - previous_position.x, now.z - previous_position.z).length()
	previous_position = now
	var current := _current_task()
	var moving := Input.get_vector("move_left", "move_right", "move_forward", "move_backward").length() > 0.1

	if current == "move":
		if moving and distance > 0.001 and distance < 0.5:
			moved += distance
			if moved > 1.0:
				_complete_current()
	elif current == "sprint":
		if moving and Input.is_action_pressed("sprint") and distance > 0.001 and distance < 0.65:
			sprinted += distance
			if sprinted > 1.1:
				_complete_current()
	elif current == "jump":
		if Input.is_action_just_pressed("jump") and player.velocity.y > 0.1:
			_complete_current()
	elif current == "drop" and drop_armed:
		drop_timeout -= delta
		if not is_instance_valid(player.get("held_item") as Node3D):
			_complete_current()
			drop_armed = false
		elif drop_timeout <= 0.0:
			drop_armed = false


func _unhandled_input(event: InputEvent) -> void:
	if not _playing() or finished or advancing or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var current := _current_task()
	if current == "interact" and key.is_action_pressed("interact"):
		var ray := player.get_node_or_null("Head/Camera3D/InteractionRay") as RayCast3D
		if is_instance_valid(ray):
			ray.force_raycast_update()
			if ray.is_colliding():
				var target: Object = ray.get_collider()
				if is_instance_valid(target) and (target.has_method("interact_with_player") or target.has_method("interact")):
					_complete_current()
	elif current == "drop":
		if key.physical_keycode == KEY_Q or (InputMap.has_action("drop_item") and key.is_action_pressed("drop_item")):
			if is_instance_valid(player.get("held_item") as Node3D):
				drop_armed = true
				drop_timeout = 0.5


func _on_held_item_changed(item: Node3D) -> void:
	if not _playing() or finished or advancing:
		return
	var current := _current_task()
	if current == "interact" and is_instance_valid(item):
		_complete_current()
	elif current == "drop" and item == null and drop_armed:
		_complete_current()
		drop_armed = false


func _current_task() -> String:
	if current_index < 0 or current_index >= TASKS.size():
		return ""
	return TASKS[current_index]


func _playing() -> bool:
	return (is_instance_valid(player) and bool(player.get("controls_enabled"))
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		and GameState.current_level == 1
		and GameState.phase == GameState.Phase.ASCENT
		and not LevelManager.travel_busy)


func _complete_current() -> void:
	if advancing or finished:
		return
	if _current_task() == "":
		return
	advancing = true
	status_text.text = "✓"
	status_text.visible = true
	# La instrucción completada permanece brevemente antes de desvanecerse.
	await get_tree().create_timer(0.35, false).timeout
	if not is_inside_tree():
		return
	var fade_out := _fade_to(0.0, 0.28)
	await fade_out.finished
	if not is_inside_tree():
		return
	current_index += 1
	status_text.visible = false
	if current_index >= TASKS.size():
		finished = true
		visible = false
		return
	_refresh_display()
	# La siguiente instrucción aparece con un fade, sin saltos bruscos.
	var fade_in := _fade_to(1.0, 0.34)
	await fade_in.finished
	if is_inside_tree():
		advancing = false


func _fade_to(alpha: float, duration: float) -> Tween:
	if fade_tween and fade_tween.is_running():
		fade_tween.kill()
	fade_tween = create_tween()
	fade_tween.tween_property(instruction_column, "modulate:a", alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return fade_tween


func _build_panel() -> void:
	# No fondo ni panel: solo texto y teclas centrados sobre el juego.
	var column := VBoxContainer.new()
	column.name = "KeyboardTutorialCentered"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.anchor_left = 0.5
	column.anchor_right = 0.5
	column.anchor_top = 1.0
	column.anchor_bottom = 1.0
	column.offset_left = -270.0
	column.offset_right = 270.0
	column.offset_top = -205.0
	column.offset_bottom = -68.0
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	instruction_column = column

	action_text = Label.new()
	action_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_text.add_theme_color_override("font_color", TEXT_WHITE)
	action_text.add_theme_color_override("font_outline_color", Color(0.06, 0.10, 0.08, 0.95))
	action_text.add_theme_constant_override("outline_size", 6)
	action_text.add_theme_font_size_override("font_size", 33)
	column.add_child(action_text)

	keys_holder = HBoxContainer.new()
	keys_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	keys_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_holder.add_theme_constant_override("separation", 10)
	column.add_child(keys_holder)

	status_text = Label.new()
	status_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_text.add_theme_color_override("font_color", CHRISTMAS_GOLD)
	status_text.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.08, 0.98))
	status_text.add_theme_constant_override("outline_size", 5)
	status_text.add_theme_font_size_override("font_size", 25)
	status_text.visible = false
	column.add_child(status_text)

func _refresh_display() -> void:
	var task := _current_task()
	if task == "":
		return
	_clear_keys()
	var spanish: bool = LanguageManager.current_locale == "es"
	var data := _task_data(task, spanish)
	action_text.text = data["title"]
	status_text.visible = false
	for label in data["keys"]:
		if label is String:
			_key(keys_holder, String(label), 63 if String(label).length() == 1 else 138, 57)


func _task_data(task: String, spanish: bool) -> Dictionary:
	match task:
		"move":
			return {
				"title": "Muévete" if spanish else "Move",
				"keys": ["W", "A", "S", "D"]
			}
		"drop":
			return {
				"title": "Suelta el objeto" if spanish else "Drop the item",
				"keys": ["Q"]
			}
		"interact":
			return {
				"title": "Interactúa" if spanish else "Interact",
				"keys": ["E"]
			}
		"jump":
			return {
				"title": "Salta" if spanish else "Jump",
				"keys": ["SPACE"]
			}
		"sprint":
			return {
				"title": "Corre" if spanish else "Sprint",
				"keys": ["SHIFT"]
			}
		_:
			return {"title": "", "keys": []}


func _clear_keys() -> void:
	for child in keys_holder.get_children():
		child.queue_free()


func _key(parent: Container, text: String, width: float, height: float) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.custom_minimum_size = Vector2(width, height)
	cap.add_theme_stylebox_override("panel", _key_box())
	parent.add_child(cap)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", TEXT_SOFT)
	label.add_theme_font_size_override("font_size", 25)
	cap.add_child(label)
	return cap


func _key_box() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.49, 0.08, 0.12, 0.93)
	style.border_color = CHRISTMAS_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(9)
	return style


func _on_language_changed(_locale: String) -> void:
	_translate()


func _translate() -> void:
	_refresh_display()
