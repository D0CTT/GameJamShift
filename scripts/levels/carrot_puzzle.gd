extends Node3D
## A reusable snowball puzzle for the clearing only. Combat keeps its own input.
const PICKUP = preload("res://scripts/components/pickup.gd")
const ATTENTION_GLINT = preload("res://scripts/components/attention_glint.gd")
const PROJECTILE = preload("res://scripts/components/snowball_projectile.gd")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
const THROW_SOUND = preload("res://assets/audio/snowball_throw.wav")
const HIT_SOUND = preload("res://assets/audio/snowball_hit.wav")
const BALL_ID: StringName = &"exploration_snowball"
const COLLECT_PICTURE = preload("res://assets/textures/level_01/snowball_collect.png")
const THROW_PICTURE = preload("res://assets/textures/level_01/snowball_throw.png")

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
var snowball_sign: Node3D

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
	_build_snowball_sign()


# Wooden CONTROLS sign: permanently visible beside the passage to the cabin.
# It is not a puzzle objective and does not obstruct the forest gate.
func _build_snowball_sign() -> void:
	snowball_sign = Node3D.new()
	snowball_sign.name = "IllustratedSnowballSign"
	add_child(snowball_sign)
	# Forest entrance is at z=-6, with a central passage |x| < 1.78.
	# Position the board on the right, facing the clearing (+Z), not the carrot tree.
	snowball_sign.global_position = Vector3(3.14, 0.0, -4.55)
	snowball_sign.rotation.y = 0.0
	snowball_sign.show()

	var timber := _sign_material(Color(0.30, 0.16, 0.08))
	var frame := _sign_material(Color(0.54, 0.32, 0.13))
	var evergreen := _sign_material(Color(0.055, 0.20, 0.14))
	var gold := _sign_material(Color(0.87, 0.66, 0.32))
	# No collision: the board cannot block the player, snowballs or the carrot.
	_sign_box("WoodenPostLeft", Vector3(-0.75, 0.78, -0.07), Vector3(0.10, 1.56, 0.10), timber)
	_sign_box("WoodenPostRight", Vector3(0.75, 0.78, -0.07), Vector3(0.10, 1.56, 0.10), timber)
	_sign_box("NoticeBoard", Vector3(0.0, 1.62, 0.0), Vector3(2.02, 1.36, 0.09), evergreen)
	_sign_box("TopTrim", Vector3(0.0, 2.30, 0.03), Vector3(2.16, 0.065, 0.12), frame)
	_sign_box("BottomTrim", Vector3(0.0, 0.94, 0.03), Vector3(2.16, 0.065, 0.12), frame)
	_sign_box("SideTrimLeft", Vector3(-1.04, 1.62, 0.03), Vector3(0.06, 1.40, 0.12), frame)
	_sign_box("SideTrimRight", Vector3(1.04, 1.62, 0.03), Vector3(0.06, 1.40, 0.12), frame)
	_sign_box("GoldDivider", Vector3(0.0, 1.56, 0.060), Vector3(0.022, 0.84, 0.02), gold)

	_sign_label("SNOWBALL PRACTICE", Vector3(0.0, 2.18, 0.080), 62, 0.00175, Color(0.99, 0.81, 0.45))
	_sign_picture("CollectIllustration", COLLECT_PICTURE, Vector3(-0.51, 1.67, 0.087))
	_sign_picture("ThrowIllustration", THROW_PICTURE, Vector3(0.51, 1.67, 0.087))
	_sign_label("LOOK AT SNOW + E", Vector3(-0.51, 1.12, 0.081), 42, 0.0015, Color(1.0, 0.94, 0.77))
	_sign_label("LEFT CLICK · THROW", Vector3(0.51, 1.12, 0.081), 42, 0.0015, Color(1.0, 0.94, 0.77))

func _sign_material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.84
	return result

func _sign_box(node_name: String, local_position: Vector3, size: Vector3, material: StandardMaterial3D) -> void:
	var box := MeshInstance3D.new()
	box.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	box.mesh = mesh
	box.position = local_position
	snowball_sign.add_child(box)

func _sign_label(line: String, local_position: Vector3, size: int, pixels: float, color: Color) -> void:
	var text := Label3D.new()
	text.text = line
	text.font_size = size
	text.pixel_size = pixels
	text.modulate = color
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.position = local_position
	snowball_sign.add_child(text)

func _sign_picture(node_name: String, picture: Texture2D, local_position: Vector3) -> void:
	var sprite := Sprite3D.new()
	sprite.name = node_name
	sprite.texture = picture
	sprite.pixel_size = 0.00157
	sprite.position = local_position
	sprite.double_sided = true
	snowball_sign.add_child(sprite)

func _needs_carrot_from_tree() -> bool:
	var snowman := get_parent().get_node_or_null("Snowman") as Node3D
	# Stage 3 begins only AFTER placing base, torso and head, and ends
	# immediately after putting the carrot on the snowman.
	return is_instance_valid(snowman) and int(snowman.get("stage")) == 3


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
	thought_panel = preload("res://scripts/ui/dialogue_style.gd").build(player.get_node("HUD"), "CarrotThought", "ELF")
	thought_label = thought_panel.get_node("Content/Line") as Label
	thought_label.text = "The snowman's nose! Maybe if I throw something at it, I can knock it down... but what could I throw?"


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
	var awaiting_carrot: bool = _needs_carrot_from_tree()
	# Only the CARROT glint depends on puzzle progress; the sign is permanent.
	var show_tutorial: bool = awaiting_carrot and not released and not falling and GameState.phase == GameState.Phase.ASCENT
	# Keep the marker only while the carrot has not landed on the ground.
	if is_instance_valid(carrot_glint):
		carrot_glint.set("enabled", show_tutorial)
	# The carrot monologue must NEVER appear before the snowman's head
	# is in place, even if the player explores this tree early.
	if thought_shown or not awaiting_carrot or not _can_use() or released or falling:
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
