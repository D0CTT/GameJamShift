extends Node3D
## Small camera-facing glint. Visual only; never changes collision or pickup logic.
const STAR = preload("res://assets/textures/attention_glint.png")

@export var only_when_looked: bool = false
@export_range(4.0, 40.0, 0.5) var look_angle_degrees: float = 13.0
@export_range(0.5, 5.0, 0.1) var pulse_period: float = 1.4
# Optional discrete glint: one short flash per interval. 0 keeps the old shimmer.
@export_range(0.0, 20.0, 0.1) var flash_interval: float = 0.0
@export_range(0.05, 2.0, 0.05) var flash_duration: float = 0.45
@export_range(0.003, 0.08, 0.001) var sprite_pixel_size: float = 0.01
@export var tint: Color = Color(1.0, 0.83, 0.5)
@export var ignore_depth: bool = false

var target_camera: Camera3D
var enabled: bool = true
var sprite: Sprite3D
var clock: float = 0.0
var opacity: float = 0.0
var was_looking: bool = false

func _ready() -> void:
    sprite = Sprite3D.new()
    sprite.name = "StarSparkle"
    sprite.texture = STAR
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.shaded = false
    sprite.no_depth_test = ignore_depth
    sprite.pixel_size = sprite_pixel_size
    sprite.modulate = Color(tint.r, tint.g, tint.b, 0.0)
    add_child(sprite)
    set_process(true)

func _process(delta: float) -> void:
    if not enabled:
        opacity = move_toward(opacity, 0.0, delta * 5.0)
        _apply_glint()
        return
    # A discrete flash stays fully invisible between pulses. This is used by
    # the carrot, while the mountain sack retains its original look-triggered glow.
    if flash_interval > 0.0:
        clock = fmod(clock + delta, flash_interval)
        var looking_now: bool = not only_when_looked or _is_being_looked_at()
        if looking_now and clock < flash_duration:
            var flash_phase: float = clock / flash_duration
            opacity = pow(maxf(sin(PI * flash_phase), 0.0), 1.5)
        else:
            opacity = 0.0
        _apply_glint()
        return
    var looking: bool = not only_when_looked or _is_being_looked_at()
    if looking:
        if only_when_looked and not was_looking:
            # Immediate shine when the player starts looking towards the distant bag.
            clock = pulse_period * 0.22
        else:
            clock += delta
        var wave: float = sin(TAU * clock / pulse_period)
        var sparkle: float = pow(maxf(wave, 0.0), 3.0)
        var intensity: float = 0.08 + 0.92 * sparkle
        opacity = move_toward(opacity, intensity, delta * 7.0)
    else:
        opacity = move_toward(opacity, 0.0, delta * 2.8)
    was_looking = looking
    _apply_glint()

func _is_being_looked_at() -> bool:
    if not is_instance_valid(target_camera) or not target_camera.is_inside_tree():
        return false
    var offset: Vector3 = global_position - target_camera.global_position
    if offset.length_squared() < 0.001:
        return true
    var forward: Vector3 = -target_camera.global_transform.basis.z.normalized()
    return forward.dot(offset.normalized()) >= cos(deg_to_rad(look_angle_degrees))

func _apply_glint() -> void:
    if not is_instance_valid(sprite):
        return
    sprite.visible = opacity > 0.015
    sprite.modulate = Color(tint.r, tint.g, tint.b, opacity)
    var s: float = 0.82 + 0.26 * opacity
    sprite.scale = Vector3(s, s, 1.0)
