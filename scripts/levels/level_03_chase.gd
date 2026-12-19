extends Node3D
const GAMEPAD = preload("res://scripts/input/gamepad_controls.gd")

enum Stage { APPROACH, GLIMPSE, CHASE, IMPACT, ESCAPED, DEFEAT, DESCENT }

const TORCH = preload("res://scripts/components/level03_torch.gd")
const TRACK = preload("res://scripts/levels/level_03_track.gd")
const PURSUER = preload("res://scripts/levels/level_03_pursuer.gd")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
const CABIN_SHELL = preload("res://scenes/art/level_02/cabin_shell.tscn")
const CABIN_FOREST = preload("res://scenes/art/level_02/cabin_forest.tscn")
const RETRO = preload("res://scenes/components/retro_effects.tscn")
const BELL = preload("res://assets/audio/forest_sleigh_bell.wav")
const CHAINS = preload("res://assets/audio/ambience/sleigh_launch_synced.wav")
const REVEAL = preload("res://assets/audio/boss/elf_evil_laugh.wav")
const CHASE_MUSIC = preload("res://assets/audio/music/level03_terror_ambiental.ogg")
const STEPS: Array[AudioStream] = [
	preload("res://assets/audio/ambience/snow_step_01.wav"),
	preload("res://assets/audio/ambience/snow_step_03.wav"),
]
const CABIN := "res://scenes/levels/level_02/level_02_cabin.tscn"
const SUMMIT := "res://scenes/levels/level_04/level_04_summit.tscn"
# Nivel 2 cruza la puerta en z=-17.05; el mismo punto aquí es +2.95.
const START := Vector3(0, 0.06, 2.95)
const HIGH_START := Vector3(-0.88, 3.98, -56.45)
const PURSUER_GATE_Z := -56.85
const SHELF_Z := -52.25
const EXIT_GATE_Z := -57.45
const REQUIRED_PULLS := 8
const GATE_LIFT_HEIGHT := 3.35
const CHAIN_POSITION := Vector3(-1.75, 4.87, -56.4)
const MUSIC_SETTINGS_PATH := "user://makeshift_menu.cfg"

@onready var player: CharacterBody3D = $Player
@onready var head: Node3D = $Player/Head
@onready var camera: Camera3D = $Player/Head/Camera3D
@onready var objective: Label = $Player/HUD/Objective
@onready var track: TRACK = $Track
@onready var pursuer: PURSUER = $Pursuer
@onready var old_sleigh: Node3D = $Sleigh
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
var exit_door: StaticBody3D
var exit_door_closed: Vector3
var exit_door_tween: Tween
var exit_gate_open: bool = false
var exit_sign: Label3D
var chase_music: AudioStreamPlayer
var music_tween: Tween
var music_target_db: float = -14.0
var chase_elapsed: float = 0.0
var pursuer_laugh: AudioStreamPlayer3D
var next_laugh_in: float = 0.0
var chain_sfx: AudioStreamPlayer
var chain_visual: Node3D
var chain_handle: Node3D
var pull_count: int = 0
var next_pull_key: Key = KEY_E
# Trigger edge detection: holding LT/RT must not count as repeated pulls.
var chain_l2_held: bool = false
var chain_r2_held: bool = false
var chain_pull_until: float = 0.0
var chain_tween: Tween
var chain_prompt: PanelContainer
var chain_prompt_key: Label
var chain_prompt_progress: ProgressBar
var chain_prompt_count: Label
var chain_prompt_tween: Tween
var exit_sealing: bool = false
# Susto al mirar hacia atrás durante la persecución (el resto de etapas es seguro).
var look_back_face: Node3D
var look_back_flash: ColorRect
var screamer_video: VideoStreamPlayer
var thought_panel: PanelContainer
var thought_label: Label
var thought_tween: Tween
var thought_serial: int = 0

func _ready() -> void:
	GameState.current_level = 3
	GameState.skin_color = &"villain" if GameState.controlled_elf == &"villain" else &"green"
	add_child(RETRO.instantiate())
	# The old sled stays in the source scene but is hidden and non-interactive.
	old_sleigh.hide()
	old_sleigh.set_deferred("collision_layer", 0)
	old_sleigh.set_deferred("collision_mask", 0)
	for snowman in track.snowmen:
		snowman.destroyed.connect(_on_snowman_destroyed)
	LanguageManager.language_changed.connect(_on_language_changed)
	if AudioServer.get_bus_index(&"SFX") >= 0:
		cue.bus = &"SFX"
		steps.bus = &"SFX"
	_build_cabin_rear()
	_build_exit_gate()
	_prepare_chase_music()
	_prepare_pursuer_laugh()
	_prepare_chain_sfx()
	_build_chain_prompt()
	_build_thought_subtitles()
	_build_screamer_video()
	objective.text = "" # No static MAKESHIFT label during gameplay.
	# The exit is closed during the chase and open on the return trip.
	prepare_travel_arrival()

# Level 3 starts immediately outside the exact rear wall of Level 2's cabin.
# The scene is shifted so its real rear doorway at z=-16.2 aligns with z=3.8.
func _build_cabin_rear() -> void:
	var cabin := CABIN_SHELL.instantiate() as Node3D
	cabin.name = "Level02CabinRearContinuation"
	cabin.position = Vector3(0, 0, 20.0)
	add_child(cabin)
	var rear := cabin.get_node_or_null("RearDoor") as StaticBody3D
	if rear != null:
		rear.collision_layer = 0
		rear.collision_mask = 0
		var panel := rear.get_node_or_null("Visual") as Node3D
		if panel != null:
			panel.rotation.y = 1.58
	# Conservar los mismos árboles y rocas que están a ambos lados de la
	# cabaña REAL. La antigua escena 3 solo mostraba la carcasa sin ellos.
	# Las filas del fondo NO se copian: están ocultas también en nivel 2.
	var original_forest := CABIN_FOREST.instantiate() as Node3D
	var near_cabin := Node3D.new()
	near_cabin.name = "MatchingLevel02CabinSideTrees"
	add_child(near_cabin)
	for child in original_forest.get_children():
		if not (child is Node3D):
			continue
		var piece := child as Node3D
		var label := String(piece.name)
		if (label.begins_with("ForestTree_") or label.begins_with("SnowRock")) and piece.position.z >= -13.5 and piece.position.z <= -3.75:
			var copy := piece.duplicate() as Node3D
			copy.position.z += 20.0
			near_cabin.add_child(copy)
	original_forest.free()
	# El sendero delantero y la montaña los dibuja el mismo Track
	# utilizado en el nivel 2, sin un segundo camino azul encima.


func get_travel_player() -> Node3D:
	return player

func get_travel_items() -> Node3D:
	return $WorldItems

func prepare_travel_arrival() -> void:
	objective.text = ""
	_hide_elf_thought()
	leaving = false
	exit_sealing = false
	if GameState.phase == GameState.Phase.DESCENT:
		_stop_chase_music(0.0)
		_set_exit_gate_open(true, false)
		stage = Stage.DESCENT
		track.set_descent(true)
		_place_player(HIGH_START, PI)
		_show_crash_aftermath()
		# The fallen pursuer is now the playable villain: no duplicate body.
		if GameState.controlled_elf == &"villain":
			pursuer.hide()
		objective.text = ""
		_update_descent_hint()
	elif GameState.level_03_completed:
		_stop_chase_music(0.0)
		_set_exit_gate_open(true, false)
		stage = Stage.ESCAPED
		_place_player(HIGH_START, 0.0)
		_show_crash_aftermath()
		hint.text = ""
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
			# Si gira la cámara para mirar al duende, la derrota es inmediata.
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and bool(player.get("controls_enabled")) and _is_looking_back():
				_look_back_screamer()
				return
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				_advance_pursuer(delta)
			var chain_near := _near_chain()
			_update_chain_prompt(chain_near)
			hint.text = "" # The chain panel handles the only timed input instruction.
		Stage.ESCAPED:
			_update_chain_prompt(false)
			# Walk a few steps past the arch before the gate slams behind.
			# Exactly matches the arrival offset in level 4 (11.6 -> 8.5).
			if p.z <= -60.55 and not exit_sealing:
				_seal_gate_and_enter_summit()
		Stage.DESCENT:
			if player.is_on_floor():
				checkpoint = p + Vector3.UP * 0.06
			if p.z >= 2.85 and _snowmen_remaining() == 0:
				_travel(2, CABIN)

func _input(event: InputEvent) -> void:
	# Alternate the physical triggers during the chase: L2/LT, then R2/RT.
	# These are analogue axes, not face buttons. Only count a new pull after
	# the trigger has been released, so a held trigger never spams the gate.
	if event is InputEventJoypadMotion:
		var trigger_event := event as InputEventJoypadMotion
		if trigger_event.axis == JOY_AXIS_TRIGGER_LEFT or trigger_event.axis == JOY_AXIS_TRIGGER_RIGHT:
			var is_left: bool = trigger_event.axis == JOY_AXIS_TRIGGER_LEFT
			var pressed_now: bool = trigger_event.axis_value >= 0.62
			var held_before: bool = chain_l2_held if is_left else chain_r2_held
			if trigger_event.axis_value <= 0.38 or pressed_now:
				if is_left:
					chain_l2_held = pressed_now
				else:
					chain_r2_held = pressed_now
			if pressed_now and not held_before and stage == Stage.CHASE and _near_chain():
				get_viewport().set_input_as_handled()
				_try_pull_chain(KEY_E if is_left else KEY_Q)
				return
	if event.is_action_pressed("retry_game") and stage == Stage.DEFEAT and retry_available:
		get_viewport().set_input_as_handled()
		_reset_chase()
		player.call("set_controls_enabled", true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if stage == Stage.CHASE and _near_chain():
			if event.physical_keycode == KEY_E or event.physical_keycode == KEY_Q:
				get_viewport().set_input_as_handled()
				_try_pull_chain(event.physical_keycode)
				return
		if stage == Stage.DEFEAT and retry_available and event.physical_keycode == KEY_R:
			get_viewport().set_input_as_handled()
			_reset_chase()
			player.call("set_controls_enabled", true)
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# Large, readable, contextual quick-time prompt. Built in code so the patch
# only replaces this script and works at any screen resolution.
func _build_chain_prompt() -> void:
	chain_prompt = PanelContainer.new()
	chain_prompt.name = "ChainQuickTimePrompt"
	chain_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	chain_prompt.anchor_left = 0.5
	chain_prompt.anchor_right = 0.5
	chain_prompt.anchor_top = 1.0
	chain_prompt.anchor_bottom = 1.0
	chain_prompt.offset_left = -238.0
	chain_prompt.offset_right = 238.0
	chain_prompt.offset_top = -247.0
	chain_prompt.offset_bottom = -68.0
	chain_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chain_prompt.visible = false
	chain_prompt.pivot_offset = Vector2(238.0, 100.0)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.047, 0.11, 0.084, 0.93)
	frame.border_color = Color(0.73, 0.59, 0.35, 0.95)
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(13)
	frame.set_content_margin_all(15)
	frame.shadow_color = Color(0, 0, 0, 0.64)
	frame.shadow_size = 12
	chain_prompt.add_theme_stylebox_override("panel", frame)
	$Overlay.add_child(chain_prompt)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chain_prompt.add_child(content)
	var heading := Label.new()
	heading.text = "RAISE THE GATE"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", Color(0.92, 0.77, 0.45))
	content.add_child(heading)
	var instruction := HBoxContainer.new()
	instruction.alignment = BoxContainer.ALIGNMENT_CENTER
	instruction.add_theme_constant_override("separation", 18)
	content.add_child(instruction)
	var left_note := Label.new()
	left_note.text = "PRESS"
	left_note.add_theme_font_size_override("font_size", 19)
	left_note.add_theme_color_override("font_color", Color(0.88, 0.91, 0.95))
	instruction.add_child(left_note)
	var key_panel := PanelContainer.new()
	key_panel.custom_minimum_size = Vector2(88, 70)
	var key_style := StyleBoxFlat.new()
	key_style.bg_color = Color(0.21, 0.34, 0.27)
	key_style.border_color = Color(0.92, 0.77, 0.45)
	key_style.set_border_width_all(3)
	key_style.set_corner_radius_all(9)
	key_panel.add_theme_stylebox_override("panel", key_style)
	instruction.add_child(key_panel)
	chain_prompt_key = Label.new()
	chain_prompt_key.text = "E"
	chain_prompt_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chain_prompt_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chain_prompt_key.add_theme_font_size_override("font_size", 45)
	chain_prompt_key.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	key_panel.add_child(chain_prompt_key)
	var right_note := Label.new()
	right_note.text = "TO PULL"
	right_note.add_theme_font_size_override("font_size", 19)
	right_note.add_theme_color_override("font_color", Color(0.88, 0.91, 0.95))
	instruction.add_child(right_note)
	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 10)
	content.add_child(progress_row)
	chain_prompt_progress = ProgressBar.new()
	chain_prompt_progress.custom_minimum_size = Vector2(365, 18)
	chain_prompt_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chain_prompt_progress.max_value = REQUIRED_PULLS
	chain_prompt_progress.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.12, 0.14, 0.18)
	bar_bg.set_corner_radius_all(5)
	chain_prompt_progress.add_theme_stylebox_override("background", bar_bg)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.65, 0.19, 0.22)
	bar_fill.set_corner_radius_all(5)
	chain_prompt_progress.add_theme_stylebox_override("fill", bar_fill)
	progress_row.add_child(chain_prompt_progress)
	chain_prompt_count = Label.new()
	chain_prompt_count.text = "0/8"
	chain_prompt_count.add_theme_font_size_override("font_size", 16)
	chain_prompt_count.add_theme_color_override("font_color", Color(1, 0.91, 0.74))
	progress_row.add_child(chain_prompt_count)

func _update_chain_prompt(show_prompt: bool, pulled: bool = false) -> void:
	if not is_instance_valid(chain_prompt):
		return
	var should_show := show_prompt and stage == Stage.CHASE and pull_count < REQUIRED_PULLS
	if not should_show:
		chain_prompt.hide()
		if is_instance_valid(chain_prompt_tween):
			chain_prompt_tween.kill()
		chain_prompt.scale = Vector2.ONE
		return
	chain_prompt.show()
	chain_prompt_key.text = (GAMEPAD.chain_left_name() if next_pull_key == KEY_E else GAMEPAD.chain_right_name()) if GAMEPAD.using_gamepad() else ("E" if next_pull_key == KEY_E else "Q")
	chain_prompt_key.add_theme_font_size_override("font_size", 40 if GAMEPAD.using_gamepad() else 45)
	chain_prompt_progress.value = pull_count
	chain_prompt_count.text = "%d/%d" % [pull_count, REQUIRED_PULLS]
	if pulled:
		if is_instance_valid(chain_prompt_tween):
			chain_prompt_tween.kill()
		chain_prompt.scale = Vector2(1.075, 1.075)
		chain_prompt_tween = create_tween()
		chain_prompt_tween.tween_property(chain_prompt, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Same restrained gold/evergreen subtitle style used in Level 1.
func _build_thought_subtitles() -> void:
	thought_panel = preload("res://scripts/ui/dialogue_style.gd").build($Overlay, "ElfThoughts", "ELF")
	thought_label = thought_panel.get_node("Content/Line") as Label


func _hide_elf_thought() -> void:
	thought_serial += 1
	if is_instance_valid(thought_tween):
		thought_tween.kill()
	if is_instance_valid(thought_panel):
		thought_panel.hide()

func _show_elf_thought(line: String, hold: float = 2.4) -> void:
	if not is_instance_valid(thought_panel):
		return
	_hide_elf_thought()
	thought_serial += 1
	var serial: int = thought_serial
	thought_label.text = line
	var speaker := thought_panel.get_node("Content/Speaker") as Label
	speaker.text = "???" if GameState.controlled_elf == &"villain" else "ELF"
	thought_panel.modulate.a = 0.0
	thought_panel.show()
	thought_tween = create_tween()
	thought_tween.tween_property(thought_panel, "modulate:a", 1.0, 0.19)
	thought_tween.tween_interval(hold)
	thought_tween.tween_property(thought_panel, "modulate:a", 0.0, 0.28)
	thought_tween.tween_callback(func() -> void:
		if serial == thought_serial and is_instance_valid(thought_panel):
			thought_panel.hide()
	)

func _near_chain() -> bool:
	var p := player.global_position
	return Vector2(p.x - CHAIN_POSITION.x, p.z - CHAIN_POSITION.z).length() < 2.35 and absf(p.y - CHAIN_POSITION.y) < 2.7

func _try_pull_chain(key: Key) -> void:
	if stage != Stage.CHASE or not _near_chain() or key != next_pull_key:
		return
	if Time.get_ticks_msec() / 1000.0 < chain_pull_until:
		return
	chain_pull_until = Time.get_ticks_msec() / 1000.0 + 0.23
	pull_count += 1
	next_pull_key = KEY_Q if key == KEY_E else KEY_E
	chain_sfx.pitch_scale = randf_range(0.92, 1.10)
	chain_sfx.play()
	_update_chain_prompt(true, true)
	if is_instance_valid(chain_tween):
		chain_tween.kill()
	chain_handle.position.y = 0.0
	chain_tween = create_tween()
	chain_tween.tween_property(chain_handle, "position:y", -0.36, 0.11).set_trans(Tween.TRANS_CUBIC)
	chain_tween.tween_property(chain_handle, "position:y", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# The chain lifts the portcullis one notch with each alternating key.
	# Only the vertical position changes; the door never swings.
	if is_instance_valid(exit_door_tween):
		exit_door_tween.kill()
	var lift_height: float = GATE_LIFT_HEIGHT * float(pull_count) / float(REQUIRED_PULLS)
	var target_y: float = exit_door_closed.y + lift_height
	exit_door_tween = create_tween()
	exit_door_tween.tween_property(exit_door, "position:y", target_y + 0.055, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	exit_door_tween.tween_property(exit_door, "position:y", target_y, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if pull_count >= REQUIRED_PULLS:
		_finish_chain_escape()

func _finish_chain_escape() -> void:
	stage = Stage.IMPACT
	hint.text = ""
	_show_elf_thought("It's open. I have to get out of here!", 2.0)
	_update_chain_prompt(false)
	_set_exit_gate_open(true, true)
	_stop_chase_music(0.35)
	# The chase has ended, so the player can run straight to the stairs.
	GameState.level_03_completed = true
	checkpoint = HIGH_START
	stage = Stage.ESCAPED
	create_tween().tween_property(camera, "fov", 75.0, 0.35)

# The gate falls behind the player before the level transition.
# Freeze controls during the brief close so nobody can be trapped in the panel.
func _seal_gate_and_enter_summit() -> void:
	if exit_sealing or leaving or stage != Stage.ESCAPED:
		return
	exit_sealing = true
	player.call("set_controls_enabled", false)
	player.velocity = Vector3.ZERO
	hint.text = ""
	if is_instance_valid(exit_door_tween):
		exit_door_tween.kill()
	# Let the player turn their head toward the gate before it falls.
	# Slower than a teleport: a heavy vertical gate, with a final jolt.
	exit_door_tween = create_tween()
	exit_door_tween.tween_property(exit_door, "position:y", exit_door_closed.y + 0.16, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	exit_door_tween.tween_property(exit_door, "position:y", exit_door_closed.y, 0.13).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if is_instance_valid(chain_sfx):
		chain_sfx.pitch_scale = 0.73
		chain_sfx.play()
	await exit_door_tween.finished
	if not is_inside_tree() or stage != Stage.ESCAPED:
		return
	exit_gate_open = false
	exit_door.set_deferred("collision_layer", 1)
	exit_door.set_deferred("collision_mask", 1)
	await get_tree().create_timer(0.25, false).timeout
	if is_inside_tree():
		_travel(4, SUMMIT)

# Video original en Ogg Theora: Godot 4 lo reproduce con su propia pista Vorbis.
# Se muestra encima del HUD, sin elementos adicionales ni fondo del escenario.
func _build_screamer_video() -> void:
	screamer_video = VideoStreamPlayer.new()
	screamer_video.name = "ElfVideoScreamer"
	screamer_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screamer_video.expand = true
	screamer_video.autoplay = false
	screamer_video.loop = false
	screamer_video.volume_db = -3.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		screamer_video.bus = &"SFX"
	screamer_video.stream = load("res://assets/video/elf_screamer.ogv") as VideoStream
	$Overlay.add_child(screamer_video)
	screamer_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screamer_video.hide()


func _reset_chase() -> void:
	_hide_elf_thought()
	objective.text = ""
	if is_instance_valid(screamer_video):
		screamer_video.stop()
		screamer_video.hide()
	if is_instance_valid(look_back_face):
		look_back_face.queue_free()
	if is_instance_valid(look_back_flash):
		look_back_flash.queue_free()
	look_back_face = null
	look_back_flash = null
	exit_sealing = false
	if is_instance_valid(chain_sfx):
		chain_sfx.stop()
	_stop_chase_music(0.0)
	_set_exit_gate_open(false, false)
	pull_count = 0
	_update_chain_prompt(false)
	next_pull_key = KEY_E
	chain_pull_until = 0.0
	if is_instance_valid(chain_handle):
		chain_handle.position.y = 0.0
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
	hint.text = ""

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
	hint.text = ""
	_show_elf_thought("I can't look back. I have to keep moving!", 2.7)
	_start_chase_music()
	next_laugh_in = 1.15
	player.call("set_controls_enabled", true)
	create_tween().tween_property(camera, "fov", 81.0, 0.45)

func _advance_pursuer(delta: float) -> void:
	_update_pursuer_laugh(delta)
	var p := player.global_position
	var lead := pursuer.position.z - p.z
	var speed := lerpf(3.35, 4.65, smoothstep(5.5, 15.0, lead))
	# Pulse and pitch tighten as the pursuer closes in, without a loud stinger.
	if is_instance_valid(chase_music) and chase_music.playing:
		var danger := 1.0 - smoothstep(2.0, 15.0, lead)
		chase_music.pitch_scale = 1.0
		chase_elapsed += delta
		if chase_elapsed > 2.4:
			chase_music.volume_db = lerpf(chase_music.volume_db, music_target_db + 1.0 * danger, minf(delta * 2.0, 1.0))
	var was_moving := pursuer.position.z > PURSUER_GATE_Z
	pursuer.position.z = maxf(PURSUER_GATE_Z, pursuer.position.z - speed * delta)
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
	if p.distance_to(pursuer.position) < 1.25 or (p.z <= SHELF_Z and pursuer.position.z <= PURSUER_GATE_Z + 0.12):
		_lose(true)

# El camino de la persecución avanza hacia -Z. Detectamos la dirección horizontal
# de la CÁMARA, no solo el cuerpo; también funciona al girar con el ratón.
func _is_looking_back() -> bool:
	var view_forward: Vector3 = -camera.global_transform.basis.z
	var planar := Vector3(view_forward.x, 0.0, view_forward.z)
	if planar.length_squared() < 0.001:
		return false
	return planar.normalized().dot(Vector3.FORWARD) < -0.50


# Muerte instantánea en términos jugables: se inmoviliza y termina la persecución
# en el mismo frame, mostrando brevemente el rostro real del elfo antes del retry.
func _look_back_screamer() -> void:
	_play_video_screamer(true)


# El mismo susto de video se usa tanto al mirar atrás como al ser alcanzado.
# La muerte es inmediata: el jugador deja de controlar al personaje en el
# mismo frame en que se activa el screamer. Tras el video aparece R/Reintentar.
func _play_video_screamer(looked_back: bool) -> void:
	if stage == Stage.DEFEAT or stage == Stage.DESCENT:
		return
	stage = Stage.DEFEAT
	retry_available = false
	player.call("set_controls_enabled", false)
	player.velocity = Vector3.ZERO
	_update_chain_prompt(false)
	if is_instance_valid(chain_sfx):
		chain_sfx.stop()
	if is_instance_valid(pursuer_laugh):
		pursuer_laugh.stop()
	_stop_chase_music(0.0)
	steps.stop()
	hint.text = ""
	result.hide()
	if is_instance_valid(screamer_video) and screamer_video.stream != null:
		screamer_video.show()
		screamer_video.play()
	else:
		# Si falta el OGV, sigue siendo posible volver a intentar.
		_play_cue(REVEAL, -7.0)
	await get_tree().create_timer(1.65, false).timeout
	if not is_inside_tree() or stage != Stage.DEFEAT:
		return
	if is_instance_valid(screamer_video):
		screamer_video.stop()
		screamer_video.hide()
	var spanish: bool = LanguageManager.current_locale == "es"
	if looked_back:
		result_message.text = "Miraste atrás. El elfo te atrapó.\n\nR · Reintentar" if spanish else "You looked back. The elf caught you.\n\nR · Try again"
	else:
		result_message.text = "El elfo te atrapó.\n\nR · Reintentar" if spanish else "The elf caught you.\n\nR · Try again"
	result.show()
	retry_available = true


func _lose(caught: bool) -> void:
	if caught:
		_play_video_screamer(false)
		return
	if is_instance_valid(chain_sfx):
		chain_sfx.stop()
	stage = Stage.DEFEAT
	_update_chain_prompt(false)
	_stop_chase_music(0.32)
	player.call("set_controls_enabled", false)
	hint.text = ""
	steps.stop()
	var spanish: bool = LanguageManager.current_locale == "es"
	result_message.text = "Caíste por el barranco.\n\nR · Reintentar" if spanish else "You fell into the ravine.\n\nR · Try again"
	result.show()
	retry_available = true

func _show_crash_aftermath() -> void:
	_set_exit_gate_open(true, false)
	pursuer.position = Vector3(-2.2, TRACK.trail_height(-49.6) + 0.12, -49.6)
	pursuer.rotation.z = PI * 0.5
	pursuer.set_revealed(true)
	pursuer.set_pose(0.0)
	pursuer.show()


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
	hint.text = "" # Return is communicated by the scene, not an objective banner.

func _travel(level_number: int, scene_path: String) -> void:
	_stop_chase_music(0.16)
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

# -- Level 03: an exit opened by alternating pulls while the elf pursues. --
func _gate_material(tint: Color, glow: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.82
	mat.emission_enabled = glow
	if glow:
		mat.emission = tint
		mat.emission_energy_multiplier = 1.65
	return mat

func _gate_box(parent: Node3D, label: String, size: Vector3, offset: Vector3, tint: Color, glow: bool = false) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = label
	var box := BoxMesh.new()
	box.size = size
	visual.mesh = box
	visual.material_override = _gate_material(tint, glow)
	visual.position = offset
	parent.add_child(visual)
	return visual

func _build_exit_gate() -> void:
	var root := Node3D.new()
	root.name = "ChainLockedExit"
	add_child(root)
	var ground_y: float = TRACK.trail_height(EXIT_GATE_Z)
	var pine := Color(0.38, 0.22, 0.15)
	var old_wood := Color(0.23, 0.14, 0.11)
	var frost := Color(0.86, 0.94, 1.0)
	# A full-width solid vertical sliding gate, lifted by the chain.
	exit_door = StaticBody3D.new()
	exit_door.name = "HeavyWoodenExitDoor"
	exit_door_closed = Vector3(-2.625, ground_y + 1.25, EXIT_GATE_Z)
	exit_door.position = exit_door_closed
	root.add_child(exit_door)
	var blocker := CollisionShape3D.new()
	var panel_shape := BoxShape3D.new()
	panel_shape.size = Vector3(5.25, 2.52, 0.45)
	blocker.shape = panel_shape
	blocker.position.x = 2.625
	exit_door.add_child(blocker)
	for i in range(8):
		var x: float = -2.29 + float(i) * 0.655
		_gate_box(exit_door, "FrozenPlank%02d" % i, Vector3(0.64, 2.48, 0.30),
			Vector3(x + 2.625, 0, 0), pine if i % 2 == 0 else old_wood)
	for y in [-0.73, 0.69]:
		_gate_box(exit_door, "HorizontalBrace", Vector3(5.15, 0.19, 0.41), Vector3(2.625, y, 0.18), old_wood)
	_gate_box(exit_door, "SnowCap", Vector3(5.24, 0.17, 0.50), Vector3(2.625, 1.32, 0.01), frost)
	# Metal reinforcement on a vertically sliding door (no hinges).
	for band_y in [-0.78, 0.78]:
		_gate_box(exit_door, "IronReinforcement", Vector3(5.15, 0.12, 0.48), Vector3(2.625, band_y, 0.24), Color(0.10, 0.11, 0.12))
	# The frame and its two posts remain in place when the barrier rises.
	for side in [-1, 1]:
		var post := StaticBody3D.new()
		post.name = "GatePost"
		post.position = Vector3(float(side) * 2.69, ground_y + 1.63, EXIT_GATE_Z)
		root.add_child(post)
		var post_collision := CollisionShape3D.new()
		var post_shape := BoxShape3D.new()
		post_shape.size = Vector3(0.46, 3.24, 0.7)
		post_collision.shape = post_shape
		post.add_child(post_collision)
		_gate_box(post, "PostWood", Vector3(0.46, 3.24, 0.7), Vector3.ZERO, old_wood)
		# Guide rail above the doorway makes the rising gate readable.
		_gate_box(root, "GateVerticalGuide", Vector3(0.12, 5.85, 0.19), Vector3(float(side) * 2.44, ground_y + 2.93, EXIT_GATE_Z + 0.31), Color(0.13, 0.13, 0.15))
		# Real animated flame with cage, not a cube or static glowing sphere.
		var torch := TORCH.new()
		torch.name = "BurningTorch"
		torch.position = Vector3(0.0, 1.55, 0.40)
		post.add_child(torch)
	_gate_box(root, "GateArch", Vector3(5.8, 0.30, 0.75),
		Vector3(0, ground_y + 3.20, EXIT_GATE_Z), old_wood)
	_gate_box(root, "FrostedArchEdge", Vector3(2.40, 0.10, 0.17),
		Vector3(0, ground_y + 3.23, EXIT_GATE_Z + 0.42), frost)
	exit_sign = Label3D.new()
	exit_sign.name = "ExitDirectionSign"
	exit_sign.text = "EXIT"
	exit_sign.font_size = 44
	exit_sign.pixel_size = 0.008
	exit_sign.outline_size = 9
	exit_sign.modulate = Color(0.56, 0.63, 0.68)
	exit_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	exit_sign.position = Vector3(0, ground_y + 3.54, EXIT_GATE_Z + 0.22)
	root.add_child(exit_sign)
	_build_chain_mechanism(root, ground_y)

func _set_exit_gate_open(open_gate: bool, animate: bool) -> void:
	if not is_instance_valid(exit_door):
		return
	if is_instance_valid(exit_door_tween):
		exit_door_tween.kill()
	exit_gate_open = open_gate
	if is_instance_valid(exit_sign):
		exit_sign.text = "EXIT"
	# Raising the panel, not rotating it. Keep the collision until fully lifted.
	exit_door.rotation = Vector3.ZERO
	if open_gate:
		var raised_y: float = exit_door_closed.y + GATE_LIFT_HEIGHT
		if animate:
			exit_door_tween = create_tween()
			exit_door_tween.tween_property(exit_door, "position:y", raised_y + 0.08, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			exit_door_tween.tween_property(exit_door, "position:y", raised_y, 0.13).set_trans(Tween.TRANS_SINE)
			exit_door_tween.tween_callback(func() -> void:
				exit_door.set_deferred("collision_layer", 0)
				exit_door.set_deferred("collision_mask", 0)
			)
		else:
			exit_door.position = exit_door_closed + Vector3.UP * GATE_LIFT_HEIGHT
			exit_door.set_deferred("collision_layer", 0)
			exit_door.set_deferred("collision_mask", 0)
	else:
		exit_door.position = exit_door_closed
		exit_door.set_deferred("collision_layer", 1)
		exit_door.set_deferred("collision_mask", 1)

# The elf laughs from its actual location while actively chasing the player.
# Irregular pauses and subtle pitch changes prevent a robotic repeating loop.
func _build_chain_mechanism(root: Node3D, ground_y: float) -> void:
	chain_visual = Node3D.new()
	chain_visual.name = "GateChainMechanism"
	chain_visual.position = Vector3(CHAIN_POSITION.x, ground_y + 0.05, CHAIN_POSITION.z)
	root.add_child(chain_visual)
	# Steel pulley wheel and wall-mounted chain guide.
	_gate_box(chain_visual, "PulleySupport", Vector3(0.52, 0.27, 0.43), Vector3(0, 1.83, -0.12), Color(0.15, 0.15, 0.17))
	var pulley := MeshInstance3D.new()
	pulley.name = "PulleyWheel"
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.25
	wheel.bottom_radius = 0.25
	wheel.height = 0.12
	pulley.mesh = wheel
	pulley.rotation.x = PI * 0.5
	pulley.position.y = 1.79
	pulley.material_override = _gate_material(Color(0.27, 0.28, 0.30))
	chain_visual.add_child(pulley)
	chain_handle = Node3D.new()
	chain_handle.name = "PullableChain"
	chain_visual.add_child(chain_handle)
	var steel := _gate_material(Color(0.45, 0.47, 0.49))
	for i in range(8):
		var link := MeshInstance3D.new()
		link.name = "IronLink%02d" % i
		var torus := TorusMesh.new()
		torus.inner_radius = 0.065
		torus.outer_radius = 0.098
		link.mesh = torus
		link.material_override = steel
		link.rotation.x = PI * 0.5 if i % 2 == 0 else 0.0
		link.position = Vector3(0, 1.54 - i * 0.16, 0)
		link.scale = Vector3(1.0, 1.45, 1.0)
		chain_handle.add_child(link)
	_gate_box(chain_handle, "GripHandle", Vector3(0.39, 0.10, 0.12), Vector3(0, 0.24, 0), Color(0.35, 0.28, 0.23))

func _prepare_chain_sfx() -> void:
	chain_sfx = AudioStreamPlayer.new()
	chain_sfx.name = "GateChainClank"
	chain_sfx.stream = CHAINS
	chain_sfx.volume_db = -6.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		chain_sfx.bus = &"SFX"
	add_child(chain_sfx)

func _prepare_pursuer_laugh() -> void:
	pursuer_laugh = AudioStreamPlayer3D.new()
	pursuer_laugh.name = "ChaseLaugh"
	pursuer_laugh.stream = REVEAL
	pursuer_laugh.position = Vector3(0, 0.95, 0)
	pursuer_laugh.volume_db = 3.0
	pursuer_laugh.unit_size = 5.0
	pursuer_laugh.max_distance = 42.0
	pursuer_laugh.attenuation_filter_cutoff_hz = 4200.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		pursuer_laugh.bus = &"SFX"
	pursuer.add_child(pursuer_laugh)

func _update_pursuer_laugh(delta: float) -> void:
	if stage != Stage.CHASE or not is_instance_valid(pursuer_laugh):
		return
	next_laugh_in -= delta
	if next_laugh_in > 0.0 or pursuer_laugh.playing:
		return
	pursuer_laugh.pitch_scale = randf_range(0.90, 1.13)
	pursuer_laugh.play()
	next_laugh_in = randf_range(8.0, 11.0)

func _stop_pursuer_laugh() -> void:
	if is_instance_valid(pursuer_laugh):
		pursuer_laugh.stop()
	next_laugh_in = 0.0

# -- Original Christmas chase cue, played only during the pursuit. --
func _prepare_chase_music() -> void:
	chase_music = AudioStreamPlayer.new()
	chase_music.name = "Level03Music"
	add_child(chase_music)
	var source := CHASE_MUSIC.duplicate() as AudioStreamOggVorbis
	source.loop = true
	source.loop_offset = 0.0
	chase_music.stream = source
	var config := ConfigFile.new()
	var music_level: float = 0.8
	if config.load(MUSIC_SETTINGS_PATH) == OK:
		music_level = clampf(float(config.get_value("menu", "music", 0.8)), 0.0, 1.0)
	var bus_index := AudioServer.get_bus_index(&"Music")
	if bus_index >= 0:
		chase_music.bus = &"Music"
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(music_level, 0.001)))
		music_target_db = -2.0 if music_level > 0 else -80.0
	else:
		chase_music.bus = &"Master"
		music_target_db = -2.0 + linear_to_db(maxf(music_level, 0.001)) if music_level > 0 else -80.0
	chase_music.volume_db = -80.0
	if music_level <= 0.0:
		push_warning("Level 3: music slider is muted (0). Raise it in Settings.")
	else:
		print("Level 3: chase audio loaded, music setting=", music_level, ", bus=", chase_music.bus)

# No music before Stage.CHASE: only footsteps, effects and world ambience.
func _start_chase_music() -> void:
	if not is_instance_valid(chase_music) or music_target_db <= -79.0:
		return
	if is_instance_valid(music_tween):
		music_tween.kill()
	chase_music.stop()
	var chase := CHASE_MUSIC.duplicate() as AudioStreamOggVorbis
	chase.loop = true
	chase_music.stream = chase
	chase_music.volume_db = music_target_db - 2.0
	chase_music.play()
	chase_music.pitch_scale = 1.0
	chase_elapsed = 0.0
	music_tween = create_tween()
	music_tween.tween_property(chase_music, "volume_db", music_target_db, 0.18)

func _stop_chase_music(seconds: float = 0.40) -> void:
	_stop_pursuer_laugh()
	if not is_instance_valid(chase_music):
		return
	if is_instance_valid(music_tween):
		music_tween.kill()
	if not chase_music.playing:
		return
	if seconds <= 0.0:
		chase_music.stop()
		chase_music.volume_db = -80.0
		return
	music_tween = create_tween()
	music_tween.tween_property(chase_music, "volume_db", -80.0, seconds)
	music_tween.tween_callback(chase_music.stop)

func _play_cue(stream: AudioStream, volume: float) -> void:
	cue.stream = stream
	cue.volume_db = volume
	cue.play()
