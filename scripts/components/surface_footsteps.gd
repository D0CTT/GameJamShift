extends Node3D
## Pasos propios de los niveles 2 y 4. No modifica la locomocion del jugador.
## CABIN: madera dentro de la casa, nieve en el exterior.
## SUMMIT: nieve, excepto sobre el puente/escalera de luces navidenas.

enum Area { CABIN, SUMMIT }

@export var target_path: NodePath = NodePath("../Player")
@export var area: Area = Area.CABIN
@export_range(-35.0, 0.0, 1.0) var snow_volume_db: float = -13.0
@export_range(-35.0, 0.0, 1.0) var wood_volume_db: float = -10.0

const SNOW_SOUNDS: Array[AudioStream] = [
    preload("res://assets/audio/ambience/snow_step_01.wav"),
    preload("res://assets/audio/ambience/snow_step_02.wav"),
    preload("res://assets/audio/ambience/snow_step_03.wav"),
    preload("res://assets/audio/ambience/snow_step_04.wav"),
]
const WOOD_SOUNDS: Array[AudioStream] = [
    preload("res://assets/audio/ambience/wood_step_01.wav"),
    preload("res://assets/audio/ambience/wood_step_02.wav"),
    preload("res://assets/audio/ambience/wood_step_03.wav"),
    preload("res://assets/audio/ambience/wood_step_04.wav"),
]
const NO_SURFACE: int = 0
const SNOW: int = 1
const WOOD: int = 2

var player: CharacterBody3D
var steps: AudioStreamPlayer
var last_position: Vector3 = Vector3.ZERO
var have_position: bool = false
var was_walking: bool = false
var distance_since_step: float = 0.0
var last_sample_index: int = -1
var last_surface: int = NO_SURFACE

func _ready() -> void:
    player = get_node_or_null(target_path) as CharacterBody3D
    steps = AudioStreamPlayer.new()
    steps.name = "SurfaceStepAudio"
    steps.max_polyphony = 2
    add_child(steps)
    set_physics_process(is_instance_valid(player))

func _physics_process(delta: float) -> void:
    if not is_instance_valid(player):
        _stop_steps()
        return
    var current_position: Vector3 = player.global_position
    var moved: float = 0.0
    if have_position:
        moved = Vector2(current_position.x - last_position.x, current_position.z - last_position.z).length()
    last_position = current_position
    have_position = true

    # Nada de pasos por movimiento de camara, cinematica, teletransporte o caida.
    if not bool(player.get("controls_enabled")) or LevelManager.travel_busy or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not player.is_on_floor():
        _stop_steps()
        return
    if moved > 0.70:
        _stop_steps()
        return
    var horizontal_speed: float = moved / maxf(delta, 0.001)
    if horizontal_speed < 0.30:
        was_walking = false
        distance_since_step = 0.0
        return

    var surface: int = _detect_surface(current_position)
    # La escalera de luces NO es nieve: silenciar incluso la cola del paso previo.
    if surface == NO_SURFACE:
        _stop_steps()
        return
    if surface != last_surface:
        last_surface = surface
        last_sample_index = -1
        distance_since_step = 0.0
        was_walking = false
        steps.stop()
    var running: bool = horizontal_speed > 3.7
    if not was_walking:
        _play_step(surface, running)
    else:
        distance_since_step += moved
        var stride: float = 1.08 if running else 0.76
        if distance_since_step >= stride:
            distance_since_step = fmod(distance_since_step, stride)
            _play_step(surface, running)
    was_walking = true

func _detect_surface(world_position: Vector3) -> int:
    if area == Area.CABIN:
        # La tarima de CabinShell/WoodFloor mide 7.05 x 12.25 m,
        # centrada en (0, -9.98). El resto del nivel es nieve.
        if absf(world_position.x) < 3.47 and world_position.z < -3.88 and world_position.z > -16.10:
            return WOOD
        return SNOW

    # El camino de luces se genera durante _ready() del nivel 4.
    # Preguntar al motor por el collider realmente pisado evita zonas falsas
    # cuando la espiral pasa por encima del suelo nevado.
    var origin: Vector3 = world_position + Vector3.UP * 0.23
    var query := PhysicsRayQueryParameters3D.create(
        origin, world_position + Vector3.DOWN * 0.9, 1, [player.get_rid()]
    )
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty():
        var ground: CollisionObject3D = hit.get("collider") as CollisionObject3D
        if is_instance_valid(ground) and ground.name == &"SolidWalkableLightBridge":
            return NO_SURFACE
    return SNOW

func _play_step(surface: int, running: bool) -> void:
    var sounds: Array[AudioStream] = WOOD_SOUNDS if surface == WOOD else SNOW_SOUNDS
    var idx: int = randi_range(0, sounds.size() - 1)
    if sounds.size() > 1 and idx == last_sample_index:
        idx = (idx + 1) % sounds.size()
    last_sample_index = idx
    steps.stream = sounds[idx]
    steps.volume_db = (wood_volume_db if surface == WOOD else snow_volume_db) + (2.0 if running else 0.0)
    steps.pitch_scale = randf_range(0.94, 1.07)
    steps.play()

func _stop_steps() -> void:
    if is_instance_valid(steps) and steps.playing:
        steps.stop()
    was_walking = false
    distance_since_step = 0.0
    last_sample_index = -1
    last_surface = NO_SURFACE

func _exit_tree() -> void:
    _stop_steps()
    have_position = false
