extends Node3D
## A reusable snowball puzzle for the clearing only. Combat keeps its own input.
const PICKUP = preload("res://scripts/components/pickup.gd")
const ATTENTION_GLINT = preload("res://scripts/components/attention_glint.gd")
const PROJECTILE = preload("res://scripts/components/snowball_projectile.gd")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
const THROW_SOUND = preload("res://assets/audio/snowball_throw.wav")
const HIT_SOUND = preload("res://assets/audio/snowball_hit.wav")
const BALL_ID: StringName = &"exploration_snowball"

var player: CharacterBody3D
var carrot: StaticBody3D
var ground: StaticBody3D
var target_tree: Node3D
var original_shape: Shape3D
var original_shape_transform: Transform3D
var landing: Vector3
var released := false
var falling := false
var thought_panel: PanelContainer
var thought_label: Label
var thought_shown := false
var carrot_glint: Node3D

func _ready() -> void:
	# All clearing children have entered the tree before this component is added.
	var clearing := get_parent()
	player = clearing.get_node("Player") as CharacterBody3D
	carrot = clearing.get_node("Carrot") as StaticBody3D
	ground = clearing.get_node("Ground") as StaticBody3D
	target_tree = clearing.get_node("BranchTrees/Tree1") as Node3D
	player.set("exploration_snowballs", self)
	# Tree1 faces the open clearing. The broad end is embedded in the foliage.
	carrot.global_position = target_tree.to_global(Vector3(-0.55, 2.25, 0.0))
	carrot.rotation_degrees = Vector3(0, -90, 0)
	landing = target_tree.to_global(Vector3(-1.0, 0.069, 0.0))
	carrot.set("available", false)
	var shape_node := carrot.get_node("CollisionShape3D") as CollisionShape3D
	original_shape = shape_node.shape
	original_shape_transform = shape_node.transform
	# Slightly forgiving target while it is stuck; restore the original pickup size.
	var target_shape := SphereShape3D.new()
	target_shape.radius = 0.18
	shape_node.shape = target_shape
	shape_node.transform = Transform3D.IDENTITY
	# A small, warm blink makes the carrot easier to spot in Tree1 foliage.
	var shine := ATTENTION_GLINT.new()
	shine.name = "CarrotGlint"
	shine.position = Vector3(0.0, 0.25, 0.0)
	shine.target_camera = player.get_node("Head/Camera3D") as Camera3D
	# One quick flash every 5 seconds (no constant glow).
	shine.flash_interval = 5.0
	shine.flash_duration = 0.42
	shine.sprite_pixel_size = 0.007
	shine.tint = Color(1.0, 0.65, 0.25)
	shine.ignore_depth = true
	carrot.add_child(shine)
	carrot_glint = shine


func _can_use() -> bool:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return false
	if GameState.phase != GameState.Phase.ASCENT or not bool(player.get("controls_enabled")):
		return false
	var p := ground.to_local(player.global_position)
	return absf(p.x) < 5.9 and absf(p.z) < 9.0

# Called only after the player's ray hits the ground, not a pickup or a build slot.
func try_form_from_ground(target: Object) -> void:
	if not _can_use() or released or falling or target != ground or not player.is_on_floor():
		return
	if is_instance_valid(player.get("held_item")):
		return
	var item := StaticBody3D.new()
	item.name = "ExplorationSnowball"
	item.set_script(PICKUP)
	item.set("item_id", BALL_ID)
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := SphereShape3D.new()
	shape.radius = 0.10
	col.shape = shape
	item.add_child(col)
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.10
	mesh.height = 0.20
	mesh.radial_segments = 10
	mesh.rings = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.94, 0.98, 1.0)
	material.roughness = 1.0
	mesh.material = material
	visual.mesh = mesh
	item.add_child(visual)
	add_child(item)
	if not bool(player.call("try_pickup", item)):
		item.queue_free()

func try_throw() -> bool:
	if not _can_use():
		return false
	var item := player.get("held_item") as Node3D
	if not is_instance_valid(item) or item.get("item_id") != BALL_ID:
		return false
	var camera := player.get_node("Head/Camera3D") as Camera3D
	var direction := -camera.global_transform.basis.z.normalized()
	var start := camera.global_position + direction * 0.06
	player.set("held_item", null)
	player.set("pickup_parent", null)
	player.set("drop_requested", false)
	item.hide()
	item.queue_free()
	player.emit_signal("held_item_changed", null)
	var shot := PROJECTILE.new()
	add_child(shot)
	shot.setup(start, direction * 12.0, player, true)
	shot.impacted.connect(_on_snowball_impact)
	_play_sound(start, THROW_SOUND)
	return true

func _on_snowball_impact(collider: Object, at: Vector3, _damaging: bool) -> void:
	SNOW_PUFF.spawn(self, to_local(at), 16)
	_play_sound(at, HIT_SOUND)
	if collider == carrot and not released and not falling and GameState.phase == GameState.Phase.ASCENT:
		falling = true
		_release_carrot.call_deferred()

func _release_carrot() -> void:
	# A hit knocks the carrot out of the tree. No rigid-body drift or lost item.
	carrot.collision_layer = 0
	carrot.collision_mask = 0
	var shape_node := carrot.get_node("CollisionShape3D") as CollisionShape3D
	shape_node.shape = original_shape
	shape_node.transform = original_shape_transform
	var start := carrot.global_position
	var pop := create_tween().set_parallel(true)
	pop.tween_property(carrot, "global_position", start + Vector3(-0.28, 0.10, 0), 0.15).set_trans(Tween.TRANS_SINE)
	pop.tween_property(carrot, "rotation:z", 0.55, 0.15)
	await pop.finished
	var fall := create_tween().set_parallel(true)
	fall.tween_property(carrot, "global_position", landing, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(carrot, "rotation", Vector3.ZERO, 0.62).set_trans(Tween.TRANS_SINE)
	await fall.finished
	# The hint is only for the carrot in the tree. Remove it as soon as it lands;
	# the grounded pickup must not continue glowing or pulse again.
	if is_instance_valid(carrot_glint):
		carrot_glint.hide()
		carrot_glint.queue_free()
		carrot_glint = null
	SNOW_PUFF.spawn(self, to_local(landing), 18)
	_play_sound(landing, HIT_SOUND)
	carrot.call("set_returned")
	released = true
	falling = false

func _play_sound(at: Vector3, stream: AudioStream) -> void:
	var audio := AudioStreamPlayer3D.new()
	add_child(audio)
	audio.global_position = at
	audio.stream = stream
	audio.unit_size = 2.0
	audio.max_distance = 16.0
	audio.volume_db = -7.0
	audio.finished.connect(audio.queue_free)
	audio.play()

func _build_thought() -> void:
	# A short inner monologue replaces the old instructional text prompt.
	thought_panel = PanelContainer.new()
	thought_panel.name = "CarrotThought"
	thought_panel.anchor_left = 0.14
	thought_panel.anchor_right = 0.86
	thought_panel.anchor_top = 0.72
	thought_panel.anchor_bottom = 0.83
	thought_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thought_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	thought_panel.hide()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.015, 0.045, 0.055, 0.90)
	style.border_color = Color(0.66, 0.16, 0.19, 0.82)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	thought_panel.add_theme_stylebox_override("panel", style)
	player.get_node("HUD").add_child(thought_panel)

	thought_label = Label.new()
	thought_label.name = "Thought"
	thought_label.text = "The snowman's nose! Maybe if I throw something at it, I can knock it down... but what could I throw?"
	thought_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thought_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	thought_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought_label.add_theme_font_size_override("font_size", 25)
	thought_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	thought_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	thought_label.add_theme_constant_override("shadow_offset_x", 2)
	thought_label.add_theme_constant_override("shadow_offset_y", 2)
	thought_panel.add_child(thought_label)

func _show_carrot_thought() -> void:
	if not is_inside_tree() or not is_instance_valid(thought_panel):
		return
	thought_panel.show()
	thought_panel.modulate.a = 0.0
	var fade_in := create_tween()
	fade_in.tween_property(thought_panel, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await fade_in.finished
	await get_tree().create_timer(6.0, false).timeout
	if not is_inside_tree() or not is_instance_valid(thought_panel):
		return
	var fade_out := create_tween()
	fade_out.tween_property(thought_panel, "modulate:a", 0.0, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await fade_out.finished
	if is_instance_valid(thought_panel):
		thought_panel.hide()

func _process(_delta: float) -> void:
	# Keep the marker only while the carrot has not landed on the ground.
	if is_instance_valid(carrot_glint):
		carrot_glint.set("enabled", not released)
	if thought_shown or not _can_use() or released or falling:
		return
	if player.global_position.distance_to(target_tree.global_position) > 4.5:
		return
	# Trigger only when the player actually turns toward the carrot in the tree.
	var camera := player.get_node("Head/Camera3D") as Camera3D
	if not is_instance_valid(camera):
		return
	var to_carrot := carrot.global_position - camera.global_position
	if to_carrot.length_squared() < 0.001:
		return
	var view_direction := -camera.global_transform.basis.z.normalized()
	if view_direction.dot(to_carrot.normalized()) < 0.58:
		return
	thought_shown = true
	var intro := get_parent().get_parent().get_parent()
	if intro.has_method("_queue_proximity_dialogue"):
		intro.call("_queue_proximity_dialogue", "The snowman's nose! Maybe I could knock it down... but what could I throw?")
	else:
		_build_thought()
		_show_carrot_thought.call_deferred()
