extends Node
## The Level 3 pursuer SHOVES the original protagonist off the giant tree.
## The fatal story fall is animated on a separate visual actor; gameplay falls
## are managed by player.gd. Only AFTER the impact is control given to the villain.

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

	var original_elf := HERO.instantiate() as Node3D
	original_elf.name = "ProtagonistThrownFromTree"
	world.add_child(original_elf)
	original_elf.global_position = hero_start
	original_elf.rotation.y = player.rotation.y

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

	var shot := Camera3D.new()
	shot.name = "ThrowFromTreeCamera"
	shot.fov = 63.0
	world.add_child(shot)
	var shot_start: Vector3 = hero_start + right * 3.8 - forward * 5.2 + Vector3.UP * 2.8
	var shot_end: Vector3 = landing + outward * 4.0 + Vector3.UP * 6.0
	shot.global_position = shot_start
	shot.look_at(hero_start + Vector3.UP * 0.55)
	shot.make_current()

	# Open directly on the two elves at the tree tip: no skull/fire overlay.
	shade.color = Color(0, 0, 0, 1.0)
	var fade_into_scene := create_tween()
	fade_into_scene.tween_property(shade, "color:a", 0.0, 0.54)
	await fade_into_scene.finished
	# Give the new protagonist's half-skull a legible close-up BEFORE the shove.
	# The other elf is still a separate actor, not a transformation.
	var skull_closeup: Vector3 = killer.global_position + forward * 1.65 + right * 1.00 + Vector3.UP * 0.82
	var reveal_face := create_tween()
	reveal_face.tween_method(Callable(self, "_focus_on_killer").bind(shot, shot_start, skull_closeup, killer),
		0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await reveal_face.finished
	await get_tree().create_timer(0.44, false).timeout
	var pullback := create_tween().set_parallel(true)
	pullback.tween_property(shot, "global_position", shot_start, 0.34).set_trans(Tween.TRANS_SINE)
	pullback.tween_property(shot, "fov", 63.0, 0.34)
	await pullback.finished
	shot.look_at(hero_start + Vector3.UP * 0.55)

	# The murderer lunges and shoves the hero OFF the platform.
	var shove_spot: Vector3 = hero_start + behind * 0.22 + right * 0.06
	var lunge := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lunge.tween_property(killer, "global_position", shove_spot, 0.28)
	lunge.tween_property(shot, "fov", 56.0, 0.28)
	await lunge.finished
	killer.call("set_pose", 0.0, -0.75)
	_sound_at(world, hero_start + Vector3.UP * 0.45, -10.0)
	get_tree().call_group("makeshift_retro_fx", "pulse", 0.58, false)

	var edge: Vector3 = hero_start + outward * 2.45 + Vector3.UP * 0.60
	var launched := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	launched.tween_property(original_elf, "global_position", edge, 0.34)
	launched.tween_property(original_elf, "rotation:z", 0.82, 0.34)
	await launched.finished
	killer.call("set_pose", 0.0)

	# Track the entire fall outside the foliage, then watch the impact in snow.
	var fall := create_tween()
	fall.tween_method(Callable(self, "_animate_fall").bind(original_elf, shot, edge, landing, shot_start, shot_end),
		0.0, 1.0, 1.62).set_trans(Tween.TRANS_LINEAR)
	await fall.finished
	original_elf.global_position = landing
	original_elf.rotation = Vector3(0.0, original_elf.rotation.y, 1.53)
	_sound_at(world, landing + Vector3.UP * 0.20, -4.5)
	SNOW.spawn(world, landing + Vector3.UP * 0.12, 42)
	get_tree().call_group("makeshift_retro_fx", "pulse", 0.94, false)
	await get_tree().create_timer(0.75, false).timeout

	# Only now do we switch characters. The dead original elf stays below.
	var blackout := create_tween()
	blackout.tween_property(shade, "color:a", 1.0, 0.67)
	await blackout.finished
	player.global_position = shove_spot
	player.velocity = Vector3.ZERO
	player.rotation.y = _face_yaw(player.global_position, landing)
	var head := player.get_node("Head") as Node3D
	head.rotation.x = -0.37
	player.call("reset_fall_tracking")
	first_person.make_current()
	killer.queue_free()
	shot.queue_free()
	GameState.controlled_elf = &"villain"
	GameState.begin_descent()
	GameState.skin_color = &"villain"

func _focus_on_killer(progress: float, shot: Camera3D, start: Vector3, closeup: Vector3, killer: Node3D) -> void:
	shot.global_position = start.lerp(closeup, progress)
	shot.fov = lerpf(63.0, 49.0, progress)
	shot.look_at(killer.global_position + Vector3.UP * 0.72)

func _animate_fall(progress: float, hero: Node3D, shot: Camera3D,
	start: Vector3, landing: Vector3, camera_from: Vector3, camera_to: Vector3) -> void:
	var position: Vector3 = start.lerp(landing, progress)
	# Gravity accelerates the drop; a small upward arc comes from the shove.
	position.y = lerpf(start.y, landing.y, pow(progress, 1.8)) + sin(progress * PI) * 0.95
	hero.global_position = position
	hero.rotation.z = lerpf(0.82, 8.0, progress)
	hero.rotation.x = sin(progress * PI) * 0.70
	shot.global_position = camera_from.lerp(camera_to, progress * 0.88)
	shot.look_at(position + Vector3.UP * 0.40)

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
