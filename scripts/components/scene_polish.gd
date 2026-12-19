extends Node3D
## Optional scene-local polish. No changes to puzzles, player controls or cutscenes.
## This node owns only its extra lights, brief pickup feedback and subtle cues.

@export_range(1, 4, 1) var level_id: int = 1

const PICKUP_SOUND: AudioStream = preload("res://assets/audio/ui/polish_pickup.wav")
const REWARD_SOUND: AudioStream = preload("res://assets/audio/ui/polish_reward.wav")
const CABIN_REWARDS := [
	"wreath_placed", "front_open", "lights", "stocking_0",
	"stocking_1", "stocking_2", "fire", "inside_open", "evidence", "rear_open"
]

var _scene: Node3D
var _player: CharacterBody3D
var _camera: Camera3D
var _pickup_audio: AudioStreamPlayer
var _reward_audio: AudioStreamPlayer
var _spark_layer: CanvasLayer
var _spark: Node2D
var _spark_tween: Tween
var _accent_lights: Array[Light3D] = []
var _accent_energy: Array[float] = []
var _accent_phase: Array[float] = []
var _time: float = 0.0
var _previous_cabin_flags: Dictionary = {}
var _previous_chain_pulls: int = 0


func _ready() -> void:
	# Parent levels generate environment and interactables in their own _ready.
	_initialize.call_deferred()


func _initialize() -> void:
	_scene = get_parent() as Node3D
	if _scene == null:
		return
	var player_path := "../Player"
	if level_id == 1:
		player_path = "../Level/Clearing/Player"
	_player = get_node_or_null(player_path) as CharacterBody3D
	if _player != null:
		_camera = _player.get_node_or_null("Head/Camera3D") as Camera3D
		if _player.has_signal("held_item_changed"):
			_player.connect("held_item_changed", Callable(self, "_on_held_item_changed"))
	_setup_audio()
	_setup_visual_feedback()
	_setup_atmosphere()
	if level_id == 1:
		_connect_level_one_puzzles()
	elif level_id == 2:
		_previous_cabin_flags = GameState.cabin_flags.duplicate(true)
	elif level_id == 3:
		_previous_chain_pulls = int(_scene.get("pull_count"))
	set_process(true)


func _setup_audio() -> void:
	_pickup_audio = AudioStreamPlayer.new()
	_pickup_audio.name = "PolishPickupCue"
	_pickup_audio.stream = PICKUP_SOUND
	_pickup_audio.volume_db = -6.0
	add_child(_pickup_audio)
	_reward_audio = AudioStreamPlayer.new()
	_reward_audio.name = "PolishRewardCue"
	_reward_audio.stream = REWARD_SOUND
	_reward_audio.volume_db = -9.0
	add_child(_reward_audio)


func _setup_visual_feedback() -> void:
	_spark_layer = CanvasLayer.new()
	_spark_layer.name = "InteractionSparkLayer"
	_spark_layer.layer = 15
	add_child(_spark_layer)
	_spark = Node2D.new()
	_spark.name = "InteractionSpark"
	_spark.modulate.a = 0.0
	_spark_layer.add_child(_spark)
	# Gold eight-point star, drawn from polygons rather than text or UI panels.
	var ray := Polygon2D.new()
	ray.polygon = PackedVector2Array([
		Vector2(0, -21), Vector2(4, -5), Vector2(19, 0),
		Vector2(4, 5), Vector2(0, 21), Vector2(-4, 5),
		Vector2(-19, 0), Vector2(-4, -5)
	])
	ray.color = Color(1.0, 0.78, 0.37, 0.87)
	_spark.add_child(ray)
	var center := Polygon2D.new()
	center.polygon = PackedVector2Array([
		Vector2(0, -7), Vector2(7, 0), Vector2(0, 7), Vector2(-7, 0)
	])
	center.color = Color(1.0, 0.97, 0.80, 1.0)
	_spark.add_child(center)


func _add_accent(at: Vector3, color: Color, strength: float, reach: float, phase: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "PolishWarmAccent%02d" % _accent_lights.size()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = strength
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.6
	lamp.shadow_enabled = false
	_scene.add_child(lamp)
	_accent_lights.append(lamp)
	_accent_energy.append(strength)
	_accent_phase.append(phase)


func _setup_atmosphere() -> void:
	match level_id:
		1:
			# Gentle warm highlights: the forest keeps its existing moon and fog.
			_add_accent(Vector3(-2.8, 2.0, 1.2), Color(1.0, 0.65, 0.40), 0.20, 4.1, 0.4)
			_add_accent(Vector3(0.0, 2.4, -0.5), Color(1.0, 0.82, 0.57), 0.17, 3.8, 2.4)
		2:
			# Only fill dark corners, never override the scripted cabin lights.
			_add_accent(Vector3(-2.30, 1.35, -9.25), Color(1.0, 0.51, 0.29), 0.11, 4.5, 0.2)
			_add_accent(Vector3(1.75, 2.3, -5.8), Color(1.0, 0.77, 0.52), 0.13, 3.3, 1.8)
		3:
			# Readable gate silhouette without making the chase path too bright.
			var gate_pool := SpotLight3D.new()
			gate_pool.name = "PolishGateMoonlight"
			gate_pool.position = Vector3(-1.6, 8.6, -55.6)
			gate_pool.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			gate_pool.spot_range = 10.0
			gate_pool.spot_angle = 40.0
			gate_pool.spot_attenuation = 1.9
			gate_pool.light_color = Color(0.69, 0.78, 1.0)
			gate_pool.light_energy = 0.45
			gate_pool.shadow_enabled = false
			_scene.add_child(gate_pool)
			_accent_lights.append(gate_pool)
			_accent_energy.append(0.45)
			_accent_phase.append(1.8)
		4:
			# A few very weak real lights make the *existing* spiral feel alive.
			# They are visual only and never change staircase collisions or footsteps.
			var route: Array = _scene.get("light_path_centers")
			if route.size() > 5:
				var stride: int = maxi(1, int(route.size() / 8.0))
				var index: int = 5
				while index < route.size():
					var at: Vector3 = route[index]
					var tone := Color(1.0, 0.57, 0.36) if index % 2 == 0 else Color(0.53, 0.76, 1.0)
					_add_accent(at + Vector3.UP * 0.48, tone, 0.22, 4.8, float(index) * 0.27)
					index += stride


func _connect_level_one_puzzles() -> void:
	# Only connect events; do not replace the builder's animations or bells.
	for node in _scene.find_children("*", "", true, false):
		if node.has_signal("piece_placed"):
			node.connect("piece_placed", Callable(self, "_on_piece_placed"))
		if node.has_signal("snowman_completed"):
			node.connect("snowman_completed", Callable(self, "_on_major_completed"))
		if node.has_signal("lights_powered"):
			node.connect("lights_powered", Callable(self, "_on_major_completed"))


func _process(delta: float) -> void:
	_time += delta
	for i in range(_accent_lights.size()):
		var lamp := _accent_lights[i]
		if not is_instance_valid(lamp):
			continue
		var flicker: float = 0.965 + 0.025 * sin(_time * 2.15 + _accent_phase[i]) + 0.010 * sin(_time * 6.4 + _accent_phase[i] * 1.7)
		var energy: float = _accent_energy[i]
		if level_id == 2 and i == 0 and bool(GameState.cabin_flags.get("fire", false)):
			energy += 0.19
		lamp.light_energy = energy * flicker
	if level_id == 2:
		_check_cabin_progress()
	elif level_id == 3:
		var pulls: int = int(_scene.get("pull_count"))
		if pulls > _previous_chain_pulls and _feedback_allowed():
			_flash_spark(false)
		_previous_chain_pulls = pulls


func _feedback_allowed() -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(_camera):
		return false
	if not _player.visible or not _scene.visible:
		return false
	if get_viewport().get_camera_3d() != _camera:
		return false
	return bool(_player.get("controls_enabled"))


func _on_held_item_changed(item: Node3D) -> void:
	if item != null and _feedback_allowed():
		_pickup_audio.pitch_scale = randf_range(0.96, 1.05)
		_pickup_audio.play()
		_flash_spark(false)


func _on_piece_placed(_item_id: StringName) -> void:
	if _feedback_allowed():
		# Builder already plays its own placement bell.
		_flash_spark(false)


func _on_major_completed() -> void:
	if _feedback_allowed():
		_flash_spark(true)
		# Existing puzzle completion audio is preserved and not duplicated.


func _check_cabin_progress() -> void:
	var flags: Dictionary = GameState.cabin_flags
	for flag in CABIN_REWARDS:
		if bool(flags.get(flag, false)) and not bool(_previous_cabin_flags.get(flag, false)) and _feedback_allowed():
			_flash_spark(true)
			if flag == "stocking_0" or flag == "stocking_1" or flag == "stocking_2" or flag == "fire" or flag == "front_open":
				_reward_audio.play()
	_previous_cabin_flags = flags.duplicate(true)


func _flash_spark(major: bool) -> void:
	if not is_instance_valid(_spark):
		return
	if _spark_tween != null and _spark_tween.is_running():
		_spark_tween.kill()
	_spark.position = get_viewport().get_visible_rect().size * 0.5 + Vector2(30.0, -30.0)
	_spark.scale = Vector2.ONE * (0.8 if major else 0.55)
	_spark.modulate = Color(0.96, 1.0, 0.83, 0.95) if major else Color(1.0, 0.90, 0.67, 0.88)
	_spark_tween = create_tween().set_parallel(true)
	_spark_tween.tween_property(_spark, "scale", Vector2.ONE * (1.55 if major else 1.14), 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_spark_tween.tween_property(_spark, "modulate:a", 0.0, 0.40)
