extends Node
## Estado de la partida; no guarda nodos que desaparecen al cambiar de escena.
enum Phase { ASCENT, DESCENT, COMBAT }

var phase: Phase = Phase.ASCENT
var current_level: int = 1
var level_01_completed: bool = false
var level_03_completed: bool = false
var carried_item_id: StringName = &""
var carried_item_pending: bool = false
var skin_color: StringName = &"red"
var controlled_elf: StringName = &"hero"  # Changed only after the level 4 murder.
var destroyed_objects: Dictionary = {}
var cabin_flags: Dictionary = {} # Level 02 ascension state; retained on the way back.

# Use the new descent theme when installed; never break older project copies.
const VILLAIN_MUSIC_PATH := "res://assets/audio/music/villain_descent_metal.ogg"
const VILLAIN_MUSIC_FALLBACK = preload("res://assets/audio/music/rudolph_boss.ogg")
# Persistent checkpoints. The menu and all four levels share the same file.
const SAVE_PATH := "user://makeshift_save.cfg"
const SAVE_FORMAT_VERSION: int = 2
const SAVE_SCENES: Array[String] = [
	"res://scenes/levels/level_01/level_01_intro.tscn",
	"res://scenes/levels/level_02/level_02_cabin.tscn",
	"res://scenes/levels/level_03/level_03_chase.tscn",
	"res://scenes/levels/level_04/level_04_summit.tscn",
]
# Valid only while Continue is reconstructing the loaded scene.
var resuming_saved_game: bool = false
var resume_position: Vector3 = Vector3.ZERO
var resume_yaw: float = 0.0
var resume_pitch: float = 0.0
var resume_has_position: bool = false
var resume_held_item_id: StringName = &""

const MUSIC_SETTINGS_PATH := "user://makeshift_menu.cfg"
var villain_music: AudioStreamPlayer
var villain_music_fade: Tween

func complete_level_01(item_id: StringName) -> void:
	level_01_completed = true
	prepare_item_transfer(item_id)
	print("Level 1 completed")
	print("Carried item: ", carried_item_id)

func prepare_item_transfer(item_id: StringName) -> void:
	carried_item_id = item_id
	carried_item_pending = true

## Call from the real summit revelation, or the provisional cabin test.
func begin_descent() -> void:
	if phase != Phase.ASCENT:
		return
	phase = Phase.DESCENT
	skin_color = &"green"

## Música persistente de la fase del villano: sigue sonando al viajar entre niveles.
func start_villain_music() -> void:
	if is_instance_valid(villain_music) and villain_music.playing:
		return
	if not is_instance_valid(villain_music):
		villain_music = AudioStreamPlayer.new()
		villain_music.name = "VillainChristmasChaosMusic"
		var music_source := load(VILLAIN_MUSIC_PATH) as AudioStreamOggVorbis
		if music_source == null:
			music_source = VILLAIN_MUSIC_FALLBACK
		var track: AudioStreamOggVorbis = music_source.duplicate() as AudioStreamOggVorbis
		track.loop = true
		track.loop_offset = 0.0
		villain_music.stream = track
		add_child(villain_music)

	var cfg := ConfigFile.new()
	var user_music: float = 0.8
	if cfg.load(MUSIC_SETTINGS_PATH) == OK:
		user_music = clampf(float(cfg.get_value("menu", "music", 0.8)), 0.0, 1.0)

	var target_db: float = -7.0
	var music_bus: int = AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		villain_music.bus = &"Music"
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(user_music, 0.001)))
	else:
		villain_music.bus = &"Master"
		target_db += linear_to_db(maxf(user_music, 0.0001))
	if user_music <= 0.0:
		target_db = -80.0

	if is_instance_valid(villain_music_fade):
		villain_music_fade.kill()
	villain_music.pitch_scale = 1.0
	villain_music.volume_db = -80.0
	villain_music.play()
	if user_music > 0.0:
		villain_music_fade = create_tween()
		villain_music_fade.tween_property(villain_music, "volume_db", target_db, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func stop_villain_music(fade_seconds: float = 0.45) -> void:
	if is_instance_valid(villain_music_fade):
		villain_music_fade.kill()
	if not is_instance_valid(villain_music) or not villain_music.playing:
		return
	if fade_seconds <= 0.0:
		villain_music.stop()
		villain_music.volume_db = -80.0
		return
	villain_music_fade = create_tween()
	villain_music_fade.tween_property(villain_music, "volume_db", -80.0, fade_seconds).set_trans(Tween.TRANS_SINE)
	villain_music_fade.tween_callback(villain_music.stop)

## Return only known level scenes. Never use a path from disk unvalidated.
func get_saved_scene() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return ""
	if int(cfg.get_value("save", "format_version", -1)) != SAVE_FORMAT_VERSION:
		return ""
	var target: String = str(cfg.get_value("save", "scene_path", ""))
	if target not in SAVE_SCENES or not ResourceLoader.exists(target):
		return ""
	var saved_state = cfg.get_value("save", "state", null)
	if not saved_state is Dictionary:
		return ""
	return target

func has_saved_game() -> bool:
	return not get_saved_scene().is_empty()

## Checkpoints carry phase, puzzle flags, destruction, and optionally a safe pose.
## Scene-local setpieces (the chase and active boss attacks) restart on Continue.
func save_game(scene_path: String, player: Node3D = null) -> bool:
	if scene_path not in SAVE_SCENES:
		return false
	var saved_phase: int = int(phase)
	if saved_phase == int(Phase.COMBAT):
		# Respawn before the duel, not in the middle of a boss attack.
		saved_phase = int(Phase.DESCENT)
	var state := {
		"phase": saved_phase,
		"current_level": current_level,
		"level_01_completed": level_01_completed,
		"level_03_completed": level_03_completed,
		"carried_item_id": str(carried_item_id),
		"carried_item_pending": carried_item_pending,
		"skin_color": str(skin_color),
		"controlled_elf": str(controlled_elf),
		"destroyed_objects": destroyed_objects.duplicate(true),
		"cabin_flags": cabin_flags.duplicate(true),
		"has_position": false,
		"held_item_id": "",
	}
	# Only save a pose during ordinary exploration, never mid-transition,
	# mid-cinematic, in the timed chase, or during a boss encounter.
	if is_instance_valid(player) and (current_level == 2 or current_level == 4 or (current_level == 1 and phase == Phase.DESCENT)) and phase != Phase.COMBAT and bool(player.get("controls_enabled")):
		state["has_position"] = true
		state["position"] = player.global_position
		state["yaw"] = player.rotation.y
		var player_head := player.get_node_or_null("Head") as Node3D
		state["pitch"] = player_head.rotation.x if player_head != null else 0.0
		var held := player.get("held_item") as Node3D
		if is_instance_valid(held):
			state["held_item_id"] = str(held.get("item_id"))
	var cfg := ConfigFile.new()
	cfg.set_value("save", "format_version", SAVE_FORMAT_VERSION)
	cfg.set_value("save", "scene_path", scene_path)
	cfg.set_value("save", "state", state)
	var err: Error = cfg.save(SAVE_PATH)
	if err != OK:
		push_error("Unable to save progress: " + error_string(err))
		return false
	return true

## Restores autoload data BEFORE the destination's _ready() executes.
func load_saved_game() -> String:
	var scene_path: String = get_saved_scene()
	if scene_path.is_empty():
		return ""
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return ""
	var state: Dictionary = cfg.get_value("save", "state", {})
	reset_run()
	var saved_phase: int = int(state.get("phase", 0))
	phase = Phase.DESCENT if saved_phase == int(Phase.DESCENT) else Phase.ASCENT
	current_level = clampi(int(state.get("current_level", 1)), 1, 4)
	level_01_completed = bool(state.get("level_01_completed", false))
	level_03_completed = bool(state.get("level_03_completed", false))
	carried_item_id = StringName(str(state.get("carried_item_id", "")))
	carried_item_pending = bool(state.get("carried_item_pending", false))
	skin_color = StringName(str(state.get("skin_color", "red")))
	controlled_elf = StringName(str(state.get("controlled_elf", "hero")))
	var saved_destroyed = state.get("destroyed_objects", {})
	destroyed_objects = saved_destroyed.duplicate(true) if saved_destroyed is Dictionary else {}
	var saved_cabin = state.get("cabin_flags", {})
	cabin_flags = saved_cabin.duplicate(true) if saved_cabin is Dictionary else {}
	resume_has_position = bool(state.get("has_position", false))
	var stored_position = state.get("position", Vector3.ZERO)
	resume_position = stored_position if stored_position is Vector3 else Vector3.ZERO
	resume_yaw = float(state.get("yaw", 0.0))
	resume_pitch = float(state.get("pitch", 0.0))
	resume_held_item_id = StringName(str(state.get("held_item_id", "")))
	resuming_saved_game = true
	return scene_path

func finish_resume() -> void:
	resuming_saved_game = false
	resume_has_position = false
	resume_held_item_id = &""

func delete_saved_game() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		if err != OK:
			push_warning("Could not remove previous checkpoint: " + error_string(err))

func reset_run() -> void:
	resuming_saved_game = false
	resume_has_position = false
	resume_held_item_id = &""
	stop_villain_music(0.0)
	phase = Phase.ASCENT
	controlled_elf = &"hero"
	current_level = 1
	level_01_completed = false
	level_03_completed = false
	carried_item_id = &""
	carried_item_pending = false
	skin_color = &"red"
	destroyed_objects.clear()
	cabin_flags.clear()
