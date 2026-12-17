extends StaticBody3D
## Sack at the summit; reveal on ascent, throw off the cliff on descent.
signal destroyed(object_id: StringName)
const XRAY_SHADER = preload("res://shaders/destruction_xray.gdshader")
const HAND = preload("res://scenes/art/player/elf_hand.tscn")
const KILLER = preload("res://scripts/levels/level_03_pursuer.gd")
const THROW_SOUND = preload("res://assets/audio/snowball_throw.wav")
const IMPACT_SOUND = preload("res://assets/audio/boss/heavy_impact.wav")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
var controller: Node
var reveal_started: bool = false
var thrown: bool = false
var bag_model: Node3D
var marker: MeshInstance3D
var cinematic_throw: bool = false

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.position.y = 0.56
	var shape := SphereShape3D.new()
	shape.radius = 0.67
	collider.shape = shape
	add_child(collider)
	bag_model = Node3D.new()
	add_child(bag_model)
	var bag := SphereMesh.new()
	bag.radius = 0.57
	bag.height = 1.04
	bag.radial_segments = 8
	bag.rings = 5
	_model("SantaSack", bag, Vector3(0, 0.55, 0), Color(0.58, 0.09, 0.11))
	var neck := CylinderMesh.new()
	neck.bottom_radius = 0.23
	neck.top_radius = 0.14
	neck.height = 0.38
	neck.radial_segments = 7
	_model("SackNeck", neck, Vector3(0, 1.12, 0), Color(0.70, 0.15, 0.16))
	var tie := CylinderMesh.new()
	tie.bottom_radius = 0.22
	tie.top_radius = 0.22
	tie.height = 0.075
	tie.radial_segments = 8
	_model("ClothTie", tie, Vector3(0, 1.04, 0), Color(0.35, 0.20, 0.14))
	var ornament := SphereMesh.new()
	ornament.radius = 0.14
	ornament.height = 0.28
	ornament.radial_segments = 12
	ornament.rings = 7
	var orb := _model("SilverOrnament", ornament, Vector3(0.35, 0.88, 0.31), Color(0.82, 0.89, 0.99))
	var metallic := orb.material_override as StandardMaterial3D
	metallic.metallic = 1.0
	metallic.roughness = 0.09
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.68, 0.75, 0.92)
	glow.light_energy = 0.25
	glow.omni_range = 2.6
	glow.position = Vector3(0, 1.4, 0)
	add_child(glow)
	marker = MeshInstance3D.new()
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.62
	marker_mesh.height = 1.15
	marker.mesh = marker_mesh
	marker.position.y = 0.55
	var xray_mat := ShaderMaterial.new()
	xray_mat.shader = XRAY_SHADER
	xray_mat.render_priority = 100
	marker.material_override = xray_mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	if bool(GameState.destroyed_objects.get(&"summit_sack", false)):
		thrown = true
		hide()
		collision_layer = 0
		collision_mask = 0

func _model(label: String, mesh: Mesh, point: Vector3, tint: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.position = point
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.73
	instance.material_override = material
	bag_model.add_child(instance)
	return instance

func _process(_delta: float) -> void:
	if is_instance_valid(marker):
		marker.visible = GameState.phase == GameState.Phase.DESCENT and not thrown

func interact_with_player(actor: Node) -> void:
	if thrown or not is_instance_valid(controller):
		return
	if GameState.phase == GameState.Phase.ASCENT and not reveal_started:
		reveal_started = true
		controller.call_deferred("begin_revelation")
	elif GameState.phase == GameState.Phase.DESCENT and actor is CharacterBody3D:
		_throw_into_void(actor as CharacterBody3D)

## Lanza el saco automáticamente durante la revelación, sin devolver el control
## hasta que termina toda la animación y el saco desaparece.
func throw_for_cinematic(thrower: CharacterBody3D) -> void:
	if thrown:
		return
	cinematic_throw = true
	await _throw_into_void(thrower)
	cinematic_throw = false

func _throw_into_void(thrower: CharacterBody3D) -> void:
	if thrown:
		return
	thrown = true
	collision_layer = 0
	collision_mask = 0
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)
	if is_instance_valid(marker):
		marker.hide()

	var camera := thrower.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null:
		_finish_throw()
		return
	# Detach the sack from the tree before animating: it must keep flying even
	# when the tree itself falls or its upper Visual rotates.
	reparent(controller as Node3D, true)
	if thrower.has_method("set_controls_enabled"):
		thrower.call("set_controls_enabled", false)

	var camera_home_transform: Transform3D = camera.transform
	var camera_home_fov: float = camera.fov
	var hands: Array[Node3D] = []
	var cinematic_elf: Node3D = null
	var throw_forward: Vector3 = -thrower.global_transform.basis.z
	throw_forward.y = 0.0
	if throw_forward.length_squared() < 0.01:
		throw_forward = Vector3.FORWARD
	throw_forward = throw_forward.normalized()
	var throw_right: Vector3 = thrower.global_transform.basis.x
	throw_right.y = 0.0
	throw_right = throw_right.normalized()
	var cinematic_camera_origin: Vector3 = Vector3.ZERO

	if cinematic_throw:
		# Plano externo: se ve al elfo y, sobre todo, el saco durante el lanzamiento.
		cinematic_elf = KILLER.new() as Node3D
		cinematic_elf.name = "VillainSackThrowActor"
		controller.add_child(cinematic_elf)
		cinematic_elf.global_position = thrower.global_position
		cinematic_elf.rotation.y = thrower.rotation.y
		cinematic_elf.call("set_revealed", true)
		cinematic_elf.call("set_pose", 0.0, 0.0)
		cinematic_camera_origin = thrower.global_position + throw_right * 3.1 + Vector3.UP * 1.65 + throw_forward * 1.0
		camera.global_position = cinematic_camera_origin
		camera.look_at(self.global_position + Vector3.UP * 0.55)
		camera.fov = 54.0
		camera.make_current()
	else:
		for side_index in range(2):
			var hand := HAND.instantiate() as Node3D
			hand.name = "ThrowSackLeftHand" if side_index == 0 else "ThrowSackRightHand"
			camera.add_child(hand)
			hand.call("configure", side_index == 1, GameState.skin_color, 0.65)
			hand.position = Vector3(-0.27 if side_index == 0 else 0.27, -0.48, -0.45)
			hands.append(hand)

	# Part 1: grip the heavy sack and lift it into the elf's hands.
	var grip_target: Vector3
	if cinematic_throw:
		grip_target = thrower.global_position + throw_forward * 0.56 + Vector3.UP * 0.62
	else:
		grip_target = camera.global_transform * Vector3(0.0, -0.20, -0.91)
	var grab := create_tween().set_parallel(true)
	grab.tween_property(self, "global_position", grip_target, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	grab.tween_property(bag_model, "rotation:z", -0.26, 0.44).set_trans(Tween.TRANS_SINE)
	grab.tween_property(bag_model, "scale", Vector3(1.05, 0.89, 1.05), 0.40).set_trans(Tween.TRANS_SINE)
	for i in range(hands.size()):
		grab.tween_property(hands[i], "position", Vector3(-0.32 if i == 0 else 0.32, -0.17, -0.82), 0.40)
	if cinematic_throw:
		grab.tween_method(Callable(self, "_aim_camera_at_sack").bind(camera), 0.0, 1.0, 0.44)
		grab.tween_property(camera, "fov", 49.0, 0.44).set_trans(Tween.TRANS_SINE)
		if is_instance_valid(cinematic_elf):
			cinematic_elf.call("set_pose", 0.22, -0.08)
	await grab.finished

	# Part 2: wind-up; the camera keeps the sack in frame instead of showing a POV hand animation.
	var windup_target: Vector3
	if cinematic_throw:
		windup_target = thrower.global_position + throw_forward * 0.34 + throw_right * 0.40 + Vector3.UP * 0.68
	else:
		windup_target = camera.global_transform * Vector3(0.46, -0.33, -0.51)
	var windup := create_tween().set_parallel(true)
	windup.tween_property(self, "global_position", windup_target, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	windup.tween_property(bag_model, "rotation:z", 0.45, 0.32)
	windup.tween_property(bag_model, "rotation:y", -0.40, 0.32)
	for i in range(hands.size()):
		windup.tween_property(hands[i], "position", Vector3(0.16 if i == 0 else 0.62, -0.33, -0.48), 0.32)
	if cinematic_throw:
		windup.tween_method(Callable(self, "_aim_camera_at_sack").bind(camera), 0.0, 1.0, 0.32)
		windup.tween_property(camera, "fov", 46.0, 0.32).set_trans(Tween.TRANS_SINE)
		if is_instance_valid(cinematic_elf):
			cinematic_elf.call("set_pose", 0.55, -0.30)
	await windup.finished

	# Part 3: release toward the OUTSIDE of the tree, not through its foliage.
	var tree_node: Node3D = controller.get("tree") as Node3D
	var away: Vector3 = thrower.global_position - tree_node.global_position if is_instance_valid(tree_node) else Vector3.ZERO
	away.y = 0.0
	if away.length_squared() < 0.10:
		away = throw_right
	var direction: Vector3 = (away.normalized() * 1.35 + throw_forward * 0.75).normalized()
	var start: Vector3
	if cinematic_throw:
		start = thrower.global_position + throw_forward * 0.60 + throw_right * 0.42 + Vector3.UP * 0.72
		if is_instance_valid(cinematic_elf):
			cinematic_elf.call("set_pose", -0.85, -0.48)
	else:
		start = camera.global_transform * Vector3(0.25, -0.07, -1.18)
	global_position = start
	_play_sound(THROW_SOUND, start, -6.0)
	SNOW_PUFF.spawn(controller as Node3D, start, 14)
	# The camera follows the sack through the air for the cinematic shot.
	var flight := create_tween()
	if cinematic_throw:
		flight.tween_method(Callable(self, "_flight_frame").bind(start, direction, camera, camera.global_position), 0.0, 2.4, 2.4).set_trans(Tween.TRANS_LINEAR)
	else:
		flight.tween_method(Callable(self, "_flight_frame").bind(start, direction), 0.0, 2.4, 2.4).set_trans(Tween.TRANS_LINEAR)
	if not hands.is_empty():
		var release := create_tween().set_parallel(true)
		for i in range(hands.size()):
			release.tween_property(hands[i], "position", Vector3(-0.24 if i == 0 else 0.24, -0.50, -0.48), 0.29).set_trans(Tween.TRANS_QUAD)
		await release.finished
	for hand in hands:
		if is_instance_valid(hand):
			hand.queue_free()
	if not cinematic_throw and is_instance_valid(thrower) and thrower.has_method("set_controls_enabled"):
		thrower.call("set_controls_enabled", true)

	# A real parabola with momentum and tumbling, rather than a straight tween.
	await flight.finished
	_play_sound(IMPACT_SOUND, global_position, -11.0)
	_finish_throw()
	if cinematic_throw:
		await get_tree().create_timer(0.45, false).timeout
		if is_instance_valid(cinematic_elf):
			cinematic_elf.queue_free()
		camera.transform = camera_home_transform
		camera.fov = camera_home_fov
		camera.make_current()

func _aim_camera_at_sack(_progress: float, tracking_camera: Camera3D) -> void:
	if is_instance_valid(tracking_camera):
		tracking_camera.look_at(global_position + Vector3.UP * 0.55)

func _flight_frame(
	elapsed: float,
	start: Vector3,
	direction: Vector3,
	tracking_camera: Camera3D = null,
	camera_origin: Vector3 = Vector3.ZERO
) -> void:
	var distance: float = 12.0 * elapsed
	var vertical: float = 4.8 * elapsed - 5.2 * elapsed * elapsed
	global_position = start + direction * distance + Vector3.UP * vertical
	bag_model.rotation = Vector3(elapsed * 7.2, elapsed * 3.5, elapsed * 5.5)
	bag_model.scale = Vector3.ONE.lerp(Vector3(0.82, 1.16, 0.82), minf(elapsed / 2.4, 1.0))
	if is_instance_valid(tracking_camera):
		# Mantiene el saco en pantalla y lo sigue durante toda la parábola.
		tracking_camera.global_position = camera_origin + direction * (distance * 0.68) + Vector3.UP * (elapsed * 0.85)
		tracking_camera.look_at(global_position + Vector3.UP * 0.55)

func _play_sound(stream: AudioStream, at: Vector3, volume_db: float) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.unit_size = 4.0
	sound.volume_db = volume_db
	if AudioServer.get_bus_index("SFX") != -1:
		sound.bus = &"SFX"
	controller.add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()

func _finish_throw() -> void:
	GameState.destroyed_objects[&"summit_sack"] = true
	destroyed.emit(&"summit_sack")
	hide()
	set_process(false)
