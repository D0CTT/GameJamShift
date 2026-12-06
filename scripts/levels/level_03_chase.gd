extends Node3D

enum Stage { APPROACH, GLIMPSE, CHASE, IMPACT, ESCAPED, DEFEAT, DESCENT }

const TRACK = preload("res://scripts/levels/level_03_track.gd")
const PURSUER = preload("res://scripts/levels/level_03_pursuer.gd")
const SLEIGH = preload("res://scripts/levels/level_03_sleigh.gd")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
const RETRO = preload("res://scenes/components/retro_effects.tscn")
const BELL = preload("res://assets/audio/forest_sleigh_bell.wav")
const CHAINS = preload("res://assets/audio/ambience/sleigh_chains_accelerating.wav")
const HIT = preload("res://assets/audio/ambience/sleigh_crash_impact.wav")
const REVEAL = preload("res://assets/audio/boss/elf_evil_laugh.wav")
const STEPS: Array[AudioStream] = [
	preload("res://assets/audio/ambience/snow_step_01.wav"),
	preload("res://assets/audio/ambience/snow_step_03.wav"),
]
const CABIN := "res://scenes/levels/level_02/level_02_cabin.tscn"
const SUMMIT := "res://scenes/levels/level_04/level_04_summit.tscn"
const START := Vector3(0, 0.06, 1.0)
const HIGH_START := Vector3(-0.88, 3.98, -56.45)
const SLEIGH_STOP_Z := -50.2
const SHELF_Z := -52.25

@onready var player: CharacterBody3D = $Player
@onready var head: Node3D = $Player/Head
@onready var camera: Camera3D = $Player/Head/Camera3D
@onready var objective: Label = $Player/HUD/Objective
@onready var track: TRACK = $Track
@onready var pursuer: PURSUER = $Pursuer
@onready var sleigh: SLEIGH = $Sleigh
@onready var steps: AudioStreamPlayer3D = $Pursuer/PursuerSteps
@onready var cue: AudioStreamPlayer = $Cue
@onready var hint: Label = $Overlay/Hint
@onready var result: ColorRect = $Overlay/Result
@onready var result_message: Label = $Overlay/Result/Message

var stage := Stage.APPROACH
var stride_clock := 0.0
var step_index := 0
var checkpoint := START
var leaving := false
var retry_available := false

func _ready() -> void:
	GameState.current_level = 3
	GameState.skin_color = &"villain" if GameState.controlled_elf == &"villain" else &"green"
	add_child(RETRO.instantiate())
	sleigh.pushed.connect(_push_sleigh)
	for snowman in track.snowmen:
		snowman.destroyed.connect(_on_snowman_destroyed)
	LanguageManager.language_changed.connect(_on_language_changed)
	if AudioServer.get_bus_index(&"SFX") >= 0:
		cue.bus = &"SFX"
		steps.bus = &"SFX"
	prepare_travel_arrival()

func get_travel_player() -> Node3D:
	return player

func get_travel_items() -> Node3D:
	return $WorldItems

func prepare_travel_arrival() -> void:
	leaving = false
	if GameState.phase == GameState.Phase.DESCENT:
		stage = Stage.DESCENT
		track.set_descent(true)
		_place_player(HIGH_START, PI)
		_show_crash_aftermath()
		# The fallen pursuer is now the playable villain: no duplicate body.
		if GameState.controlled_elf == &"villain":
			pursuer.hide()
		objective.text = "MAKE SHIT CHRISTMAS"
		objective.add_theme_color_override("font_color", Color(1.0, 0.23, 0.26))
		_update_descent_hint()
	elif GameState.level_03_completed:
		stage = Stage.ESCAPED
		_place_player(HIGH_START, 0.0)
		_show_crash_aftermath()
		hint.text = "Follow the blue lights to the summit."
	else:
		_reset_chase()

func travel_failed() -> void:
	leaving = false

func _physics_process(delta: float) -> void:
	if leaving or LevelManager.travel_busy:
		return
	var p := player.global_position
	if p.y < TRACK.trail_height(p.z) - 2.1:
		match stage:
			Stage.DESCENT, Stage.ESCAPED:
				_place_player(checkpoint, player.rotation.y)
			Stage.APPROACH, Stage.CHASE:
				_lose(false)
		return
	match stage:
		Stage.APPROACH:
			if p.z <= -4.1:
				_reveal_shadow()
		Stage.CHASE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				_advance_pursuer(delta)
			if p.z < SHELF_Z:
				hint.text = "E · Look at the sleigh and push."
			elif p.z < -15.0:
				hint.text = ""
		Stage.ESCAPED:
			if p.z <= -58.6:
				_travel(4, SUMMIT)
		Stage.DESCENT:
			if player.is_on_floor():
				checkpoint = p + Vector3.UP * 0.06
			if p.z >= 2.6 and _snowmen_remaining() == 0:
				_travel(2, CABIN)

func _unhandled_key_input(event: InputEvent) -> void:
	if not retry_available or stage != Stage.DEFEAT:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_reset_chase()
		player.call("set_controls_enabled", true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _reset_chase() -> void:
	stage = Stage.APPROACH
	stride_clock = 0.0
	retry_available = false
	result.hide()
	pursuer.hide()
	pursuer.set_revealed(false)
	pursuer.set_pose(0.0)
	pursuer.rotation = Vector3.ZERO
	camera.fov = 75.0
	_place_player(START, 0.0)
	hint.text = "Follow the lanterns uphill."

func _reveal_shadow() -> void:
	stage = Stage.GLIMPSE
	player.call("set_controls_enabled", false)
	hint.text = ""
	pursuer.position = Vector3(0.1, 0.0, 2.5)
	pursuer.show()
	_play_cue(BELL, -12.0)
	await _aim_at(pursuer.position + Vector3.UP * 0.72, 0.52).finished
	await get_tree().create_timer(0.48, false).timeout
	await _aim_at(Vector3(0, TRACK.trail_height(-11.0) + 0.85, -11.0), 0.42).finished
	stage = Stage.CHASE
	hint.text = "RUN · Shift to sprint · Space to jump"
	player.call("set_controls_enabled", true)
	create_tween().tween_property(camera, "fov", 81.0, 0.45)

func _advance_pursuer(delta: float) -> void:
	var p := player.global_position
	var lead := pursuer.position.z - p.z
	var speed := lerpf(3.35, 4.65, smoothstep(5.5, 15.0, lead))
	var was_moving := pursuer.position.z > SLEIGH_STOP_Z
	pursuer.position.z = maxf(SLEIGH_STOP_Z, pursuer.position.z - speed * delta)
	var lane_x := clampf(p.x, -1.7, 1.7)
	for block in TRACK.BOULDERS:
		if absf(pursuer.position.z - block.y) < 2.1:
			lane_x = -signf(block.x) * 0.9
	pursuer.position.x = move_toward(pursuer.position.x, lane_x, delta * 3.2)
	pursuer.position.y = TRACK.trail_height(pursuer.position.z)
	for gap in TRACK.GAPS:
		if pursuer.position.z < gap.x and pursuer.position.z > gap.y:
			var progress := inverse_lerp(gap.x, gap.y, pursuer.position.z)
			pursuer.position.y += sin(progress * PI) * 0.43
	for log_z in TRACK.LOGS:
		var distance := absf(pursuer.position.z - log_z)
		if distance < 0.85:
			pursuer.position.y += cos(distance / 0.85 * PI * 0.5) * 0.38
	if was_moving:
		stride_clock += delta * 18.0
		pursuer.set_pose(sin(stride_clock) * 0.73, 0.14)
		var foot := int(stride_clock / PI)
		if foot != step_index:
			step_index = foot
			steps.stream = STEPS[foot % STEPS.size()]
			steps.pitch_scale = 0.79
			steps.play()
	else:
		pursuer.set_pose(0.0)
	if p.z >= SHELF_Z and p.distance_to(pursuer.position) < 1.05:
		_lose(true)

func _push_sleigh(caller: Node3D) -> void:
	if caller != player or stage != Stage.CHASE or player.position.z >= SHELF_Z:
		return
	stage = Stage.IMPACT
	hint.text = ""
	player.call("set_controls_enabled", false)
	sleigh.set_deferred("collision_layer", 0)
	_play_cue(CHAINS, -10.0)
	var impact := pursuer.position
	await _aim_at(sleigh.position.lerp(impact, 0.7) + Vector3.UP * 0.4, 0.48).finished
	var slide := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	slide.tween_property(sleigh, "position", impact + Vector3.UP * 0.09, 0.72)
	slide.tween_property(sleigh, "rotation:y", -0.16, 0.72)
	await slide.finished
	_play_cue(HIT, -9.0)
	SNOW_PUFF.spawn(self, impact + Vector3.UP * 0.24, 50)
	pursuer.set_revealed(true)
	var tumble := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tumble.tween_property(pursuer, "position", Vector3(-2.2, TRACK.trail_height(-49.6) + 0.12, -49.6), 0.52)
	tumble.tween_property(pursuer, "rotation:z", PI * 0.5, 0.52)
	tumble.tween_property(sleigh, "position", Vector3(1.8, TRACK.trail_height(-49.15) + 0.09, -49.15), 0.52)
	tumble.tween_property(sleigh, "rotation:z", -0.13, 0.52)
	await tumble.finished
	GameState.level_03_completed = true
	checkpoint = HIGH_START
	await _aim_at(Vector3(0, 4.95, -60), 0.52).finished
	stage = Stage.ESCAPED
	hint.text = "Follow the blue lights to the summit."
	player.call("set_controls_enabled", true)
	create_tween().tween_property(camera, "fov", 75.0, 0.35)

func _lose(caught: bool) -> void:
	stage = Stage.DEFEAT
	player.call("set_controls_enabled", false)
	hint.text = ""
	steps.stop()
	if caught:
		pursuer.set_revealed(true)
		pursuer.set_pose(0.0)
		var toward_player := pursuer.position.direction_to(Vector3(player.position.x, pursuer.position.y, player.position.z))
		if not toward_player.is_zero_approx():
			pursuer.rotation.y = atan2(-toward_player.x, -toward_player.z)
		await _aim_at(pursuer.position + Vector3.UP * 0.7, 0.34).finished
		_play_cue(REVEAL, -16.0)
		hint.text = "Everything is fine."
		await get_tree().create_timer(1.35, false).timeout
	hint.text = ""
	result_message.text = "Caught by the elf.\n\nR · Try again" if caught else "You fell into the ravine.\n\nR · Try again"
	result.show()
	retry_available = true

func _show_crash_aftermath() -> void:
	pursuer.position = Vector3(-2.2, TRACK.trail_height(-49.6) + 0.12, -49.6)
	pursuer.rotation.z = PI * 0.5
	pursuer.set_revealed(true)
	pursuer.set_pose(0.0)
	pursuer.show()
	sleigh.position = Vector3(1.8, TRACK.trail_height(-49.15) + 0.09, -49.15)
	sleigh.rotation = Vector3(0.0, -0.16, -0.13)
	sleigh.set_deferred("collision_layer", 0)

func _on_snowman_destroyed(_id: StringName) -> void:
	_update_descent_hint()

func _on_language_changed(_locale: String) -> void:
	if is_inside_tree() and stage == Stage.DESCENT:
		_update_descent_hint()

func _snowmen_remaining() -> int:
	var remaining := 0
	for snowman in track.snowmen:
		if not snowman.is_destroyed:
			remaining += 1
	return remaining

func _update_descent_hint() -> void:
	var remaining := _snowmen_remaining()
	hint.text = "Return to the cabin below." if remaining == 0 else tr("Destroy the snowmen · %d/%d · Left click") % [track.snowmen.size() - remaining, track.snowmen.size()]

func _travel(level_number: int, scene_path: String) -> void:
	leaving = true
	LevelManager.travel_between.call_deferred(level_number, scene_path)

func _place_player(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.rotation.y = yaw
	head.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	checkpoint = at

func _aim_at(target: Vector3, duration: float) -> Tween:
	var direction := target - camera.global_position
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := atan2(direction.y, Vector2(direction.x, direction.z).length())
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player, "rotation:y", player.rotation.y + angle_difference(player.rotation.y, yaw), duration)
	tween.tween_property(head, "rotation:x", clampf(pitch, -1.25, 1.25), duration)
	return tween

func _play_cue(stream: AudioStream, volume: float) -> void:
	cue.stream = stream
	cue.volume_db = volume
	cue.play()
