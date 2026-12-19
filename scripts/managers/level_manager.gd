extends Node
const GAMEPAD = preload("res://scripts/input/gamepad_controls.gd")
## El identificador se traduce a una escena reutilizable al llegar al destino.
const ITEM_SCENES: Dictionary = {
	&"powered_lights": preload("res://scenes/components/powered_lights.tscn"),
}

func change_level(level_number: int, scene_path: String) -> void:
	var result := get_tree().change_scene_to_file(scene_path)
	if result != OK:
		push_error("Could not load level: " + scene_path + " (" + error_string(result) + ")")
		return
	GameState.current_level = level_number
	GameState.save_game(scene_path)
	print("Loading level: ", level_number)

## Llamar una sola vez al entrar en el nivel, después del _ready del Player.
## world_parent debe existir en el escenario para que Q pueda devolver el objeto al mundo.
func restore_carried_item(player: Node3D, world_parent: Node3D) -> bool:
	if not GameState.carried_item_pending:
		return true
	var item_id: StringName = GameState.carried_item_id
	if item_id == &"":
		GameState.carried_item_pending = false
		return true
	if not is_instance_valid(player) or not is_instance_valid(world_parent):
		return false
	if not player.has_method("try_pickup") or not world_parent.is_inside_tree():
		return false
	if not ITEM_SCENES.has(item_id):
		push_error("Unknown carried item: " + String(item_id))
		return false
	var packed := ITEM_SCENES[item_id] as PackedScene
	var item := packed.instantiate() as Node3D
	if item == null:
		return false
	world_parent.add_child(item)
	if not bool(player.call("try_pickup", item)):
		item.queue_free()
		push_error("Could not restore carried item: " + String(item_id))
		return false
	GameState.carried_item_pending = false
	print("Restored carried item: ", item_id)
	return true


# Cache de estas dos escenas durante la partida, sin mantener dos mundos activos.
# Los nodos estacionados salen del SceneTree, pero NO se destruyen.
var travel_busy: bool = false
var parked_scenes: Dictionary = {}
var travel_fade: ColorRect

func _ready() -> void:
	GAMEPAD.install()
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().scene_changed.connect(_on_scene_changed)
	var overlay := CanvasLayer.new()
	overlay.layer = 90 # debajo del menú de idiomas (100)
	add_child(overlay)
	travel_fade = ColorRect.new()
	overlay.add_child(travel_fade)
	travel_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	travel_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	travel_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	travel_fade.hide()
	_build_pause_menu()

func travel_between(level_number: int, scene_path: String) -> void:
	if travel_busy:
		return
	var tree := get_tree()
	var source := tree.current_scene
	if not is_instance_valid(source) or not source.has_method("get_travel_player"):
		return
	var source_player := source.call("get_travel_player") as Node3D
	var source_path := source.scene_file_path
	if scene_path == source_path or not is_instance_valid(source_player):
		return
	var destination := parked_scenes.get(scene_path) as Node
	var from_cache := is_instance_valid(destination)
	if not from_cache:
		var packed := load(scene_path) as PackedScene
		if packed != null:
			destination = packed.instantiate()
	if not is_instance_valid(destination) or not destination.has_method("get_travel_player") or not destination.has_method("get_travel_items") or not destination.has_method("prepare_travel_arrival"):
		if is_instance_valid(destination) and not from_cache:
			destination.free()
		if source.has_method("travel_failed"):
			source.call("travel_failed")
		push_error("Invalid travel destination: " + scene_path)
		return

	travel_busy = true
	source_player.call("set_controls_enabled", false)
	travel_fade.show()
	var fade_out := create_tween()
	fade_out.tween_property(travel_fade, "color:a", 1.0, 0.65)
	await fade_out.finished

	# Mover el mismo objeto, no generar una copia. Los objetos soltados con Q
	# se quedan en su escena. El nuevo padre se registra al hacer try_pickup.
	var held := source_player.get("held_item") as Node3D
	var item_id: StringName = &""
	if is_instance_valid(held):
		item_id = StringName(held.get("item_id"))
		source_player.set("held_item", null)
		source_player.set("pickup_parent", null)
		source_player.set("drop_requested", false)
		held.get_parent().remove_child(held)
		source_player.emit_signal("held_item_changed", null)

	parked_scenes.erase(scene_path)
	parked_scenes[source_path] = source
	tree.current_scene = null
	tree.root.remove_child(source)
	GameState.current_level = level_number
	GameState.carried_item_id = item_id
	GameState.carried_item_pending = false
	tree.root.add_child(destination)
	tree.current_scene = destination
	var destination_player := destination.call("get_travel_player") as Node3D
	var item_parent := destination.call("get_travel_items") as Node3D
	destination_player.call("set_controls_enabled", false)
	destination.call("prepare_travel_arrival")
	if is_instance_valid(held):
		item_parent.add_child(held)
		# Si la recogida fallase, queda accesible delante del jugador.
		held.global_position = destination_player.global_position - destination_player.global_transform.basis.z * 0.9 + Vector3.UP * 0.16
		if not bool(destination_player.call("try_pickup", held)):
			held.call("set_returned")
			GameState.carried_item_id = &""
			push_warning("Transferred item placed on the ground")
	var camera := destination_player.get_node_or_null("Head/Camera3D") as Camera3D
	if camera != null:
		camera.make_current()
	# Unos breves instantes en negro para que el nuevo mundo aparezca ya encuadrado.
	await tree.create_timer(0.20, false).timeout
	var fade_in := create_tween()
	fade_in.tween_property(travel_fade, "color:a", 0.0, 0.80)
	await fade_in.finished
	travel_fade.hide()
	destination_player.call("set_controls_enabled", true)
	travel_busy = false
	GameState.save_game(scene_path, destination_player)
	print("Loading level: ", level_number, " | carried: ", item_id)

func clear_travel_cache() -> void:
	for scene in parked_scenes.values():
		if is_instance_valid(scene):
			scene.free()
	parked_scenes.clear()

func _exit_tree() -> void:
	clear_travel_cache()


# Pause menu: one consistent entry point on ESC from every gameplay scene.
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
var pause_layer: CanvasLayer
var pause_backdrop: ColorRect
var pause_notice: Label
var pause_resume_button: Button
var pause_active: bool = false
var mouse_mode_before_pause: int = Input.MOUSE_MODE_CAPTURED

func _is_gameplay_scene() -> bool:
	var current: Node = get_tree().current_scene
	return is_instance_valid(current) and current.scene_file_path in GameState.SAVE_SCENES

func _input(event: InputEvent) -> void:
	GAMEPAD.record_event(event)
	var keyboard_pause: bool = event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("ui_cancel"))
	var gamepad_pause: bool = event.is_action_pressed("pause_game")
	if not keyboard_pause and not gamepad_pause:
		return
	if pause_active:
		_resume_game()
		get_viewport().set_input_as_handled()
	elif not travel_busy and _is_gameplay_scene():
		_open_pause()
		get_viewport().set_input_as_handled()

func _pause_style_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(365, 58)
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_color", Color(0.98, 0.94, 0.80))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.57))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.19, 0.14, 0.98)
	normal.border_color = Color(0.64, 0.52, 0.27)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.14, 0.31, 0.21, 1.0)
	hover.border_color = Color(0.96, 0.78, 0.40)
	var pressed: StyleBoxFlat = hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.30, 0.10, 0.10, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	return button

func _build_pause_menu() -> void:
	pause_layer = CanvasLayer.new()
	pause_layer.name = "ChristmasPauseMenu"
	pause_layer.layer = 125
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)

	pause_backdrop = ColorRect.new()
	pause_backdrop.name = "Backdrop"
	pause_backdrop.color = Color(0.008, 0.018, 0.018, 0.76)
	pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_layer.add_child(pause_backdrop)
	pause_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	pause_backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	center.add_child(card)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.025, 0.09, 0.07, 0.97)
	card_style.border_color = Color(0.82, 0.66, 0.32)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(13)
	card_style.shadow_color = Color(0, 0, 0, 0.55)
	card_style.shadow_size = 24
	card.add_theme_stylebox_override("panel", card_style)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 28)
	card.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	margin.add_child(stack)
	var heading := Label.new()
	heading.text = "PAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", Color(0.97, 0.79, 0.43))
	stack.add_child(heading)
	var rule := ColorRect.new()
	rule.color = Color(0.66, 0.16, 0.18)
	rule.custom_minimum_size = Vector2(0, 4)
	stack.add_child(rule)
	pause_resume_button = _pause_style_button("RESUME")
	stack.add_child(pause_resume_button)
	pause_resume_button.pressed.connect(_resume_game)
	var leave_button := _pause_style_button("SAVE & MAIN MENU")
	stack.add_child(leave_button)
	leave_button.pressed.connect(_save_and_return_to_menu)
	pause_notice = Label.new()
	pause_notice.text = "Progress is saved at checkpoints."
	pause_notice.add_theme_color_override("font_color", Color(0.78, 0.83, 0.73))
	pause_notice.add_theme_font_size_override("font_size", 15)
	pause_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(pause_notice)
	pause_backdrop.hide()

func _open_pause() -> void:
	if pause_active or not _is_gameplay_scene():
		return
	pause_active = true
	mouse_mode_before_pause = Input.mouse_mode
	pause_notice.text = "Progress is saved at checkpoints."
	pause_backdrop.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_resume_button.grab_focus()

func _resume_game() -> void:
	if not pause_active:
		return
	pause_active = false
	pause_backdrop.hide()
	get_tree().paused = false
	Input.mouse_mode = mouse_mode_before_pause

func _save_and_return_to_menu() -> void:
	if not pause_active:
		return
	var current: Node = get_tree().current_scene
	if not is_instance_valid(current):
		return
	var saved_player: Node3D = null
	if current.has_method("get_travel_player"):
		saved_player = current.call("get_travel_player") as Node3D
	if not GameState.save_game(current.scene_file_path, saved_player):
		pause_notice.text = "Save failed. Check disk permissions."
		return
	_resume_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.stop_villain_music(0.0)
	clear_travel_cache()
	var err: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if err != OK:
		push_error("Unable to open main menu: " + error_string(err))
		_open_pause()

## Called by SceneTree once the destination has completed _ready().
func _on_scene_changed(scene: Node) -> void:
	if not GameState.resuming_saved_game or not is_instance_valid(scene):
		return
	_restore_loaded_player.call_deferred(scene)

func _find_saved_pickup(parent: Node, wanted_id: StringName) -> Node3D:
	for child in parent.get_children():
		if child is Node3D and child.has_method("set_carried") and child.has_method("set_placed") and StringName(str(child.get("item_id"))) == wanted_id:
			return child as Node3D
		var nested := _find_saved_pickup(child, wanted_id)
		if nested != null:
			return nested
	return null

func _restore_loaded_player(scene: Node) -> void:
	if not GameState.resuming_saved_game or not is_instance_valid(scene):
		return
	if not scene.has_method("get_travel_player"):
		GameState.finish_resume()
		return
	var player := scene.call("get_travel_player") as Node3D
	if not is_instance_valid(player):
		GameState.finish_resume()
		return
	if GameState.resume_has_position:
		player.global_position = GameState.resume_position
		player.rotation.y = GameState.resume_yaw
		var head := player.get_node_or_null("Head") as Node3D
		if is_instance_valid(head):
			head.rotation.x = GameState.resume_pitch
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		if player.has_method("reset_fall_tracking"):
			player.call("reset_fall_tracking")
	var stored_item: StringName = GameState.resume_held_item_id
	if stored_item != &"" and not is_instance_valid(player.get("held_item")):
		var pickup := _find_saved_pickup(scene, stored_item)
		# Transferred items (the lights from level 1) only existed in the
		# parked scene and must be re-instantiated after a fresh launch.
		if not is_instance_valid(pickup) and ITEM_SCENES.has(stored_item) and scene.has_method("get_travel_items"):
			var item_parent := scene.call("get_travel_items") as Node3D
			var packed := ITEM_SCENES[stored_item] as PackedScene
			if is_instance_valid(item_parent) and packed != null:
				pickup = packed.instantiate() as Node3D
				item_parent.add_child(pickup)
		if is_instance_valid(pickup):
			player.call("try_pickup", pickup)
	var camera := player.get_node_or_null("Head/Camera3D") as Camera3D
	if is_instance_valid(camera):
		camera.make_current()
	GameState.finish_resume()
