extends Node
## The red pursuer throws the protagonist from the tree, shown entirely from
## the protagonist's first-person point of view. The body remains below after impact.

const HERO = preload("res://scenes/art/characters/fallen_elf.tscn")
const KILLER = preload("res://scripts/levels/level_03_pursuer.gd")
const IMPACT = preload("res://assets/audio/boss/heavy_impact.wav")
const SNOW = preload("res://scripts/components/snow_puff.gd")

func play(world: Node3D, player: CharacterBody3D, first_person: Camera3D, shade: ColorRect) -> void:
	var hero_start: Vector3 = player.global_position
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = player.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var behind: Vector3 = -forward
	var outward: Vector3 = (right * 0.82 - forward * 0.56).normalized()

	var camera_home_transform: Transform3D = first_person.transform
	var camera_home_fov: float = first_person.fov
	var camera_start: Vector3 = first_person.global_position

	var original_elf := HERO.instantiate() as Node3D
	original_elf.name = "ProtagonistThrownFromTree"
	world.add_child(original_elf)
	original_elf.global_position = hero_start
	original_elf.rotation.y = player.rotation.y
	# Avoid clipping the POV camera into the duplicate elf's head during the shove.
	original_elf.hide()

	# The SAME red-coated pursuer from level 3, not a transformed hero.
	var killer := KILLER.new() as Node3D
	killer.name = "ElfWhoCausedIt"
	world.add_child(killer)
	killer.global_position = hero_start + behind * 0.95 + right * 0.15
	killer.rotation.y = _face_yaw(killer.global_position, hero_start)
	killer.call("set_revealed", true)
	killer.call("set_pose", 0.0)

	var tree_root := world.get("tree") as Node3D
	var tree_center: Vector3 = tree_root.global_position if is_instance_valid(tree_root) else hero_start - Vector3.UP * 20.0
	var landing_xz: Vector3 = tree_center + outward * 8.0
	var ground_y: float = float(world.call("_snow_height", landing_xz.z))
	var landing := Vector3(landing_xz.x, ground_y + 0.14, landing_xz.z)

	# Keep the real player camera active: the shove and the entire fall are POV.
	first_person.make_current()
	first_person.global_position = camera_start
	first_person.look_at(killer.global_position + Vector3.UP * 0.72)
	first_person.fov = 63.0
	shade.color = Color(0, 0, 0, 1.0)
	var fade_into_scene := create_tween()
	fade_into_scene.tween_property(shade, "color:a", 0.0, 0.54)
	await fade_into_scene.finished

	# The killer leans into the player's personal space for a clear reveal.
	var killer_focus: Vector3 = killer.global_position + Vector3.UP * 0.72
	var look_direction: Vector3 = (killer_focus - camera_start).normalized()
	var closeup_position: Vector3 = camera_start + look_direction * 0.18
	var reveal_face := create_tween().set_parallel(true)
	reveal_face.tween_property(first_person, "global_position", closeup_position, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	reveal_face.tween_property(first_person, "fov", 49.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await reveal_face.finished
	await get_tree().create_timer(0.44, false).timeout
	var pullback := create_tween().set_parallel(true)
	pullback.tween_property(first_person, "global_position", camera_start, 0.34).set_trans(Tween.TRANS_SINE)
	pullback.tween_property(first_person, "fov", 63.0, 0.34)
	await pullback.finished

	# The murderer lunges and shoves the hero OFF the platform.
	var shove_spot: Vector3 = hero_start + behind * 0.22 + right * 0.06
	var lunge := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lunge.tween_property(killer, "global_position", shove_spot, 0.28)
	lunge.tween_property(first_person, "global_position", camera_start - look_direction * 0.16 + Vector3.UP * 0.08, 0.28)
	lunge.tween_property(first_person, "fov", 57.0, 0.28)
	var lunge_rotation: Vector3 = first_person.global_rotation + Vector3(0.0, 0.0, 0.16)
	lunge.tween_property(first_person, "global_rotation", lunge_rotation, 0.28)
	await lunge.finished
	killer.call("set_pose", 0.0, -0.75)
	_sound_at(world, hero_start + Vector3.UP * 0.45, -10.0)
	get_tree().call_group("makeshift_retro_fx", "pulse", 0.58, false)

	var edge: Vector3 = hero_start + outward * 2.45 + Vector3.UP * 0.60
	var camera_edge: Vector3 = edge + Vector3.UP * 0.88
	var launch_rotation: Vector3 = first_person.global_rotation + Vector3(0.10, 0.0, 0.30)
	var launched := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	launched.tween_property(original_elf, "global_position", edge, 0.34)
	launched.tween_property(original_elf, "rotation:z", 0.82, 0.34)
	launched.tween_property(first_person, "global_position", camera_edge, 0.34)
	launched.tween_property(first_person, "global_rotation", launch_rotation, 0.34)
	launched.tween_property(first_person, "fov", 72.0, 0.34)
	await launched.finished
	killer.call("set_pose", 0.0)

	# Track the fall from the elf's eyes, tumbling toward the snowy landing.
	var camera_landing: Vector3 = landing + outward * 0.85 + Vector3.UP * 1.20
	var fall_rotation: Vector3 = first_person.global_rotation
	var fall := create_tween()
	fall.tween_method(Callable(self, "_animate_first_person_fall").bind(
		original_elf, first_person, edge, landing, camera_edge, camera_landing, fall_rotation
	), 0.0, 1.0, 1.62).set_trans(Tween.TRANS_LINEAR)
	await fall.finished
	original_elf.global_position = landing
	original_elf.rotation = Vector3(0.0, original_elf.rotation.y, 1.53)
	original_elf.show()
	first_person.global_position = camera_landing
	first_person.look_at(landing + Vector3.UP * 0.30)
	first_person.fov = 78.0
	_sound_at(world, landing + Vector3.UP * 0.20, -4.5)
	SNOW.spawn(world, landing + Vector3.UP * 0.12, 42)
	get_tree().call_group("makeshift_retro_fx", "pulse", 0.94, false)
	await get_tree().create_timer(0.75, false).timeout

	# Blackout hides the switch: the player wakes up controlling the villain.
	var blackout := create_tween()
	blackout.tween_property(shade, "color:a", 1.0, 0.67)
	await blackout.finished
	player.global_position = shove_spot
	player.velocity = Vector3.ZERO
	player.rotation.y = _face_yaw(player.global_position, landing)
	var head := player.get_node("Head") as Node3D
	head.rotation.x = -0.37
	first_person.transform = camera_home_transform
	first_person.fov = camera_home_fov
	first_person.make_current()
	player.call("reset_fall_tracking")
	killer.queue_free()
	GameState.controlled_elf = &"villain"
	GameState.begin_descent()
	GameState.skin_color = &"villain"

func _animate_first_person_fall(
	progress: float,
	hero: Node3D,
	camera: Camera3D,
	start: Vector3,
	landing: Vector3,
	camera_from: Vector3,
	camera_to: Vector3,
	camera_rotation_start: Vector3
) -> void:
	var position: Vector3 = start.lerp(landing, progress)
	position.y = lerpf(start.y, landing.y, pow(progress, 1.8)) + sin(progress * PI) * 0.95
	hero.global_position = position
	hero.rotation.z = lerpf(0.82, 8.0, progress)
	hero.rotation.x = sin(progress * PI) * 0.70

	var camera_position: Vector3 = camera_from.lerp(camera_to, progress)
	camera_position.y = lerpf(camera_from.y, camera_to.y, pow(progress, 1.8)) + sin(progress * PI) * 1.25
	camera.global_position = camera_position
	var camera_rotation: Vector3 = camera_rotation_start
	camera_rotation.x -= 0.62 * progress
	camera_rotation.y += sin(progress * PI) * 0.48
	camera_rotation.z += 2.45 * progress
	camera.global_rotation = camera_rotation
	camera.fov = lerpf(72.0, 84.0, progress)

func _face_yaw(source: Vector3, target: Vector3) -> float:
	var direction: Vector3 = target - source
	return atan2(-direction.x, -direction.z)

func _sound_at(world: Node3D, at: Vector3, volume_db: float) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.name = "ElfThrowImpact"
	sound.stream = IMPACT
	sound.unit_size = 3.0
	sound.volume_db = volume_db
	if AudioServer.get_bus_index("SFX") != -1:
		sound.bus = &"SFX"
	world.add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()
