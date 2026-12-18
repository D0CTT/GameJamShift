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

const VILLAIN_MUSIC_TRACK = preload("res://assets/audio/music/villain_descent_metal.ogg")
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
		var track: AudioStreamOggVorbis = VILLAIN_MUSIC_TRACK.duplicate() as AudioStreamOggVorbis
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

func reset_run() -> void:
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
