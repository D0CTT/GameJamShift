extends Node
## The red pursuer throws the protagonist from the tree, shown entirely from
## the protagonist's first-person point of view. The body remains below after impact.

const HERO = preload("res://scenes/art/characters/fallen_elf.tscn")
const KILLER = preload("res://scripts/levels/level_03_pursuer.gd")
const IMPACT = preload("res://assets/audio/boss/heavy_impact.wav")
const FOOTSTEP = preload("res://assets/audio/ambience/snow_step_02.wav")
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
	# Entra de costado desde la penumbra; ya no aparece pegado a la cámara.
	var killer_entry: Vector3 = hero_start + behind * 1.80 + right * 0.55
	var killer_stop: Vector3 = hero_start + behind * 0.82 + right * 0.12
	killer.global_position = killer_entry
	killer.rotation.y = _face_yaw(killer.global_position, hero_start)
	killer.call("set_revealed", true)
	killer.call("set_pose", 0.0)
	# Luz de contraluz rojiza para poder distinguir la silueta y la mitad ósea.
	var rim := OmniLight3D.new()
	rim.name = "KillerElfRimLight"
	rim.light_color = Color(1.0, 0.24, 0.20)
	rim.light_energy = 1.0
	rim.omni_range = 2.4
	rim.position = Vector3(0.24, 0.94, 0.45)
	killer.add_child(rim)

	var tree_root := world.get("tree") as Node3D
	var tree_center: Vector3 = tree_root.global_position if is_instance_valid(tree_root) else hero_start - Vector3.UP * 20.0
	var landing_xz: Vector3 = tree_center + outward * 8.0
	var ground_y: float = float(world.call("_snow_height", landing_xz.z))
	var landing := Vector3(landing_xz.x, ground_y + 0.14, landing_xz.z)

	# POV: primero se ve cómo el elfo entra caminando, sin zoom artificial
	# a la cara; se detiene un instante y se abalanza de golpe.
	first_person.make_current()
	first_person.global_position = camera_start
	first_person.look_at(killer_entry + Vector3.UP * 0.68)
	first_person.fov = 68.0
	shade.color = Color(0, 0, 0, 1.0)
	var fade_into_scene := create_tween()
	fade_into_scene.tween_property(shade, "color:a", 0.0, 0.40)
	await fade_into_scene.finished
	_play_footstep(world, killer_entry)

	var arrival := create_tween()
	arrival.tween_method(Callable(self, "_animate_killer_arrival").bind(
		killer, first_person, killer_entry, killer_stop, camera_start, hero_start
	), 0.0, 1.0, 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await arrival.finished
	killer.call("set_pose", 0.0, -0.22)
	await world.call("show_elf_encounter_dialogue")

	# Empujón seco y cámara sacudida, seguido de la caída en primera persona.
	var look_direction: Vector3 = (killer_stop + Vector3.UP * 0.72 - camera_start).normalized()
	var shove_spot: Vector3 = hero_start + behind * 0.22 + right * 0.06
	var lunge := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lunge.tween_property(killer, "global_position", shove_spot, 0.23)
	lunge.tween_property(first_person, "global_position", camera_start - look_direction * 0.19 + Vector3.UP * 0.07, 0.23)
	lunge.tween_property(first_person, "fov", 73.0, 0.23)
	var lunge_rotation: Vector3 = first_person.global_rotation + Vector3(0.0, 0.0, 0.19)
	lunge.tween_property(first_person, "global_rotation", lunge_rotation, 0.23)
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

func _animate_killer_arrival(
	progress: float,
	killer: Node3D,
	view: Camera3D,
	start: Vector3,
	end: Vector3,
	camera_origin: Vector3,
	hero_position: Vector3
) -> void:
	killer.global_position = start.lerp(end, progress)
	killer.rotation.y = _face_yaw(killer.global_position, hero_position)
	killer.call("set_pose", sin(progress * PI * 4.0) * 0.58 * (1.0 - progress), -0.09 * progress)
	view.global_position = camera_origin + Vector3.UP * (sin(progress * PI * 3.0) * 0.012)
	view.look_at(killer.global_position + Vector3.UP * 0.71)
	view.fov = lerpf(68.0, 61.0, progress)


func _play_footstep(world: Node3D, at: Vector3) -> void:
	var step := AudioStreamPlayer3D.new()
	step.name = "KillerApproachStep"
	step.stream = FOOTSTEP
	step.volume_db = -13.0
	step.unit_size = 3.0
	if AudioServer.get_bus_index("SFX") != -1:
		step.bus = &"SFX"
	world.add_child(step)
	step.global_position = at
	step.finished.connect(step.queue_free)
	step.play()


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
