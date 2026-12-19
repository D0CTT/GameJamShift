extends CharacterBody3D

signal held_item_changed(item: Node3D)
signal died_from_fall(drop_height: float)

const FIST_ATTACK = preload("res://scripts/player/fist_attack.gd")
var fist_attack: Node3D
const CARRY_HANDS = preload("res://scripts/player/carry_hands.gd")
const GAMEPAD = preload("res://scripts/input/gamepad_controls.gd")

@export var speed: float = 3.0
@export var sprint_speed: float = 5.0
@export var jump_velocity: float = 3.5
@export var mouse_sensitivity: float = 0.0025
@export_range(0.7, 5.0, 0.1) var gamepad_look_speed: float = 2.45
# Six metres or more is lethal to the ORIGINAL elf. The villain takes no fall damage.
@export var lethal_fall_height: float = 6.0

@onready var head: Node3D = $Head
@onready var interaction_ray: RayCast3D = $Head/Camera3D/InteractionRay
@onready var hold_point: Marker3D = $Head/Camera3D/HoldPoint

var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
var controls_enabled: bool = true
# Combat sets this only while collecting snow for the rifle.
var combat_reload_active: bool = false
var held_item: Node3D = null
var pickup_parent: Node3D = null
var pickup_transform: Transform3D = Transform3D.IDENTITY
var drop_requested: bool = false
# Assigned only in the level 1 clearing; other levels and combat are unchanged.
var exploration_snowballs: Node3D
# Optional level-specific gift placement; normal Q behaviour remains unchanged.
var placement_delegate: Node
var _fall_tracking: bool = false
var _fall_peak_y: float = 0.0
var _dead_from_fall: bool = false
var _safe_ground_position: Vector3 = Vector3.ZERO
var _has_safe_ground: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interaction_ray.add_exception(self)
	fist_attack = FIST_ATTACK.new()
	fist_attack.name = "FistAttack"
	fist_attack.set("player", self)
	$Head/Camera3D.add_child(fist_attack)
	var carry_view := CARRY_HANDS.new()
	carry_view.name = "CarryHands"
	carry_view.player = self
	hold_point.add_child(carry_view)


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventKey and event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	# R2/RT (or R1/RB) is the same primary action as left mouse click.
	# In the snowball minigame this throws; during descent it punches.
	if event.is_action_pressed("primary_action"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event is InputEventMouseButton:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if is_instance_valid(exploration_snowballs) and bool(exploration_snowballs.call("try_throw")):
			get_viewport().set_input_as_handled()
			return
		if GameState.phase == GameState.Phase.DESCENT:
			fist_attack.call("request_punch")
			get_viewport().set_input_as_handled()
			return
	# Q is independent from mouse-capture state; only disabled cinematics
	# prevent dropping. This also handles a custom drop_item binding.
	var pressed_q: bool = event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_Q or event.keycode == KEY_Q)
	var pressed_mapped_drop: bool = InputMap.has_action("drop_item") and event.is_action_pressed("drop_item")
	if pressed_q or pressed_mapped_drop:
		drop_requested = true
		get_viewport().set_input_as_handled()
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	if event.is_action_pressed("interact"):
		try_interact()


func _physics_process(delta: float) -> void:
	if _dead_from_fall:
		return
	if not _fall_can_kill_hero():
		reset_fall_tracking()
	var can_move: bool = controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
		if can_move and InputMap.has_action("jump") and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	var input_dir := Vector2.ZERO
	var current_speed: float = speed
	if can_move:
		# Look stick: consistent radians/sec, independent of frame rate.
		var look_stick: Vector2 = Input.get_vector("pad_look_left", "pad_look_right", "pad_look_up", "pad_look_down", 0.22)
		if look_stick.length_squared() > 0.0001:
			rotate_y(-look_stick.x * gamepad_look_speed * delta)
			head.rotate_x(-look_stick.y * gamepad_look_speed * delta)
			head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		if not combat_reload_active and InputMap.has_action("sprint") and Input.is_action_pressed("sprint"):
			current_speed = sprint_speed
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	velocity.x = direction.x * current_speed
	velocity.z = direction.z * current_speed
	move_and_slide()
	_check_fall_after_motion()
	if _dead_from_fall:
		return
	if drop_requested:
		drop_requested = false
		if controls_enabled:
			drop_held_item()


## Called after cinematic teleports, scene travel, and when gameplay is disabled.
func reset_fall_tracking() -> void:
	_fall_tracking = false
	_fall_peak_y = global_position.y

func _fall_can_kill_hero() -> bool:
	return (
		controls_enabled
		and GameState.phase == GameState.Phase.ASCENT
		and GameState.controlled_elf != &"villain"
		and not LevelManager.travel_busy
	)

func _check_fall_after_motion() -> void:
	if is_on_floor():
		_safe_ground_position = global_position
		_has_safe_ground = true
	if not _fall_can_kill_hero():
		# Falling off the whole world should not strand the invulnerable villain.
		if GameState.controlled_elf == &"villain" and global_position.y < -18.0 and _has_safe_ground:
			global_position = _safe_ground_position + Vector3.UP * 0.12
			velocity = Vector3.ZERO
		return
	if not is_on_floor():
		if not _fall_tracking:
			_fall_tracking = true
			_fall_peak_y = global_position.y
		else:
			_fall_peak_y = maxf(_fall_peak_y, global_position.y)
		# No ground under a cliff: trigger death even without a landing collision.
		if global_position.y < -8.0 and _fall_peak_y - global_position.y >= lethal_fall_height:
			_die_from_fall(_fall_peak_y - global_position.y)
	elif _fall_tracking:
		var drop_height: float = maxf(0.0, _fall_peak_y - global_position.y)
		reset_fall_tracking()
		if drop_height >= lethal_fall_height:
			_die_from_fall(drop_height)

func _die_from_fall(drop_height: float) -> void:
	if _dead_from_fall or not _fall_can_kill_hero():
		return
	_dead_from_fall = true
	controls_enabled = false
	velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	died_from_fall.emit(drop_height)

	var overlay := CanvasLayer.new()
	overlay.name = "FallRetryOverlay"
	overlay.layer = 120
	add_child(overlay)

	var darkness := ColorRect.new()
	darkness.name = "Darkness"
	overlay.add_child(darkness)
	darkness.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	darkness.color = Color(0.015, 0.018, 0.03, 0.0)
	darkness.mouse_filter = Control.MOUSE_FILTER_STOP

	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420.0, 270.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.97)
	panel_style.border_color = Color(0.62, 0.12, 0.18, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 38.0
	panel_style.content_margin_right = 38.0
	panel_style.content_margin_top = 30.0
	panel_style.content_margin_bottom = 30.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 18)
	panel.add_child(stack)

	var title := Label.new()
	title.text = "YOU DIED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.96, 0.22, 0.28))
	stack.add_child(title)

	var retry_button := _make_fall_menu_button("RETRY")
	stack.add_child(retry_button)
	var exit_button := _make_fall_menu_button("EXIT")
	stack.add_child(exit_button)
	retry_button.pressed.connect(_on_fall_retry_pressed.bind(overlay))
	exit_button.pressed.connect(_on_fall_exit_pressed)

	var fade_in := create_tween()
	fade_in.tween_property(darkness, "color:a", 0.90, 0.28)
	await fade_in.finished
	if is_instance_valid(retry_button):
		retry_button.grab_focus()


func _make_fall_menu_button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(300.0, 54.0)
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.13, 0.19, 0.96)
	normal.border_color = Color(0.48, 0.55, 0.68, 0.72)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(5)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.19, 0.23, 0.31, 1.0)
	hover.border_color = Color(0.82, 0.87, 0.96, 0.95)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.28, 0.12, 0.16, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	return button


func _on_fall_retry_pressed(overlay: CanvasLayer) -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	var scene := get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("retry_after_fall"):
		scene.call("retry_after_fall")
	else:
		# Otros niveles conservan su comportamiento de reintento anterior.
		get_tree().reload_current_scene()


func _on_fall_exit_pressed() -> void:
	get_tree().quit()


func revive_from_fall(spawn_position: Vector3, spawn_yaw: float = 0.0, head_pitch: float = 0.0) -> void:
	global_position = spawn_position
	rotation.y = spawn_yaw
	head.rotation.x = head_pitch
	velocity = Vector3.ZERO
	_dead_from_fall = false
	controls_enabled = true
	drop_requested = false
	_fall_tracking = false
	_fall_peak_y = spawn_position.y
	_safe_ground_position = spawn_position
	_has_safe_ground = true
	reset_fall_tracking()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func try_interact() -> void:
	# Cabin-only assistance: hanging a stocking should not require hitting the
	# tiny hook exactly. Other levels retain their normal ray interaction.
	var scene: Node = get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("try_cabin_context_interact"):
		if bool(scene.call("try_cabin_context_interact", self, true)):
			return
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var target: Object = interaction_ray.get_collider()
		if is_instance_valid(target):
			if target.has_method("interact_with_player"):
				target.call("interact_with_player", self)
				return
			if target.has_method("interact"):
				target.call("interact")
				return
	# If scenery occludes a boot on the floor, allow a nearby focused pickup.
	if is_instance_valid(scene) and scene.has_method("try_cabin_context_interact"):
		if bool(scene.call("try_cabin_context_interact", self, false)):
			return
	if is_instance_valid(exploration_snowballs) and interaction_ray.is_colliding():
		exploration_snowballs.call("try_form_from_ground", interaction_ray.get_collider())


func try_pickup(item: Node3D) -> bool:
	if is_instance_valid(held_item) or not is_instance_valid(item):
		return false
	if not item.has_method("set_carried") or not item.has_method("set_placed"):
		return false
	pickup_parent = item.get_parent() as Node3D
	pickup_transform = item.transform
	item.call("set_carried")
	item.reparent(hold_point, false)
	item.transform = Transform3D.IDENTITY
	held_item = item
	held_item_changed.emit(held_item)
	return true


func try_place(required_id: StringName, point: Node3D) -> bool:
	if not is_instance_valid(held_item):
		return false
	if held_item.get("item_id") != required_id:
		return false
	var item := held_item
	item.reparent(point, false)
	item.transform = Transform3D.IDENTITY
	item.call("set_placed")
	pickup_parent = null
	held_item = null
	held_item_changed.emit(null)
	return true


func set_controls_enabled(value: bool) -> void:
	controls_enabled = value
	if not value:
		reset_fall_tracking()
		velocity.x = 0.0
		velocity.z = 0.0


# Q must work with every regular carried pickup, including the matchbox.
# We do not abort because a collider was missing or the room was crowded.
# The item always goes back into the level and becomes collectible again.
func drop_held_item() -> void:
	if is_instance_valid(placement_delegate) and placement_delegate.has_method("try_drop_carried"):
		if bool(placement_delegate.call("try_drop_carried", self)):
			return
	var item: Node3D = held_item
	if not is_instance_valid(item) or not item.has_method("set_returned"):
		return
	var parent: Node3D = pickup_parent
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene):
			parent = scene.get_node_or_null("WorldItems") as Node3D
	if not is_instance_valid(parent):
		parent = get_tree().current_scene as Node3D
	if not is_instance_valid(parent):
		return

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	# Try an unobstructed area first; crowded cabins still permit Q via fallback.
	var directions: Array[Vector3] = [
		forward, (forward + right).normalized(), (forward - right).normalized(),
		right, -right, -forward,
	]
	var chosen_position: Vector3 = global_position + right * 0.47 + forward * 0.31
	chosen_position.y = global_position.y + 0.20
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	for direction in directions:
		var candidate: Vector3 = global_position + direction * 0.92
		var wall_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.42,
			candidate + Vector3.UP * 0.42,
			collision_mask,
			exclude_rids
		)
		if not space.intersect_ray(wall_query).is_empty():
			continue
		var floor_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			candidate + Vector3.UP * 1.30,
			candidate - Vector3.UP * 2.00,
			collision_mask,
			exclude_rids
		)
		var floor_hit: Dictionary = space.intersect_ray(floor_query)
		if floor_hit.is_empty():
			continue
		var normal: Vector3 = floor_hit["normal"]
		if normal.y < 0.7:
			continue
		var floor_position: Vector3 = floor_hit["position"]
		chosen_position = floor_position + Vector3.UP * 0.19
		break

	# Original pickup rotation is preserved, but never its camera position.
	var world_basis: Basis = parent.global_transform.basis * pickup_transform.basis
	item.reparent(parent, true)
	item.global_transform = Transform3D(world_basis, chosen_position)
	item.call("set_returned")
	held_item = null
	pickup_parent = null
	drop_requested = false
	held_item_changed.emit(null)
