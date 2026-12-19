extends Node3D
## Three small harmless fires ON THE SNOW around the wreck; the sleigh is not burning.
## Purely cosmetic (no physics bodies, collision shapes or damage).
const FIRE_SOUND = preload("res://assets/audio/ambience/sleigh_fire_loop.wav")
# Soft alpha cards preserve the stylized geometry while removing hard particle rectangles.
const FIRE_PARTICLE_TEXTURE: Texture2D = preload("res://assets/textures/effects/soft_fire_particle.png")
const SMOKE_PARTICLE_TEXTURE: Texture2D = preload("res://assets/textures/effects/soft_smoke_particle.png")

@export var start_active: bool = true
@export_range(0.25, 2.0, 0.05) var intensity: float = 0.75

var burning: bool = false
var flame_clock: float = 0.0
var fire_lights: Array[OmniLight3D] = []
var emitters: Array[CPUParticles3D] = []
var tongues: Array[Node3D] = []
var crackle: AudioStreamPlayer3D

# Offset from the wreck's center. All outside the sides/ends of the vehicle.
const FIRE_SPOTS: Array[Vector3] = [
	Vector3(1.83, 0.00, 0.85),
	Vector3(-1.72, 0.00, -0.93),
	Vector3(0.43, 0.00, 1.81)
]

func _ready() -> void:
	_build_fire()
	set_burning(start_active)

func _mat(color: Color, is_flame: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = FIRE_PARTICLE_TEXTURE if is_flame else SMOKE_PARTICLE_TEXTURE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _gradient(first: Color, middle: Color, last: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, first)
	g.set_color(1, last)
	g.add_point(0.48, middle)
	return g

func _particle_layer(label: String, at: Vector3, amount: int, lifetime: float, dimensions: Vector2, velocity: Vector2, gravity: Vector3, colors: Gradient) -> void:
	var p := CPUParticles3D.new()
	p.name = label
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = 0.6
	p.fixed_fps = 30
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.11, 0.025, 0.11)
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = velocity.x
	p.initial_velocity_max = velocity.y
	p.gravity = gravity
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.0
	p.color_ramp = colors
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = dimensions
	quad.material = _mat(Color.WHITE, label.begins_with("LittleFire"))
	p.mesh = quad
	add_child(p)
	p.position = at
	emitters.append(p)

func _flame_tongue(at: Vector3, height: float) -> void:
	var pivot := Node3D.new()
	pivot.position = at
	add_child(pivot)
	var flame := CylinderMesh.new()
	flame.top_radius = 0.0
	flame.bottom_radius = 0.047
	flame.height = height
	flame.radial_segments = 5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.52, 0.12, 0.9)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.26, 0.04)
	material.emission_energy_multiplier = 0.75
	flame.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = flame
	visual.position.y = height * 0.5
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(visual)
	tongues.append(pivot)

func _build_fire() -> void:
	var flame_colors := _gradient(Color(1.0, 0.88, 0.45, 0.95), Color(1.0, 0.34, 0.035, 0.65), Color(0.80, 0.11, 0.02, 0.0))
	var smoke_colors := _gradient(Color(0.18, 0.19, 0.21, 0.11), Color(0.24, 0.24, 0.25, 0.08), Color(0.29, 0.31, 0.32, 0.0))
	for i in range(FIRE_SPOTS.size()):
		var spot: Vector3 = FIRE_SPOTS[i]
		_particle_layer("LittleFire%d" % i, spot + Vector3.UP * 0.07, 8, 0.55, Vector2(0.12, 0.23), Vector2(0.13, 0.36), Vector3(0, 0.18, 0), flame_colors)
		if i != 1:
			_particle_layer("ThinSmoke%d" % i, spot + Vector3.UP * 0.20, 4, 1.45, Vector2(0.21, 0.21), Vector2(0.11, 0.30), Vector3(0.015, 0.08, 0), smoke_colors)
		for j in range(3):
			var offset: Vector3 = Vector3(float(j - 1) * 0.065, 0.0, 0.035 * float((j + i) % 2))
			_flame_tongue(spot + offset, 0.13 + float((j+i) % 3) * 0.045)
		var light := OmniLight3D.new()
		light.name = "LowFireGlow%d" % i
		light.position = spot + Vector3.UP * 0.25
		light.light_color = Color(1.0, 0.43, 0.13)
		light.light_energy = 0.24
		light.omni_range = 1.9
		light.shadow_enabled = false
		add_child(light)
		fire_lights.append(light)
	crackle = AudioStreamPlayer3D.new()
	crackle.name = "QuietEmbersAudio"
	crackle.position = Vector3(0, 0.10, 0)
	crackle.unit_size = 1.0
	crackle.max_distance = 8.0
	crackle.volume_db = -25.0
	var wav: AudioStreamWAV = FIRE_SOUND.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	crackle.stream = wav
	if AudioServer.get_bus_index("SFX") >= 0:
		crackle.bus = &"SFX"
	add_child(crackle)

func set_burning(enabled: bool) -> void:
	burning = enabled
	for particle in emitters:
		particle.emitting = enabled
		particle.visible = enabled
	for tongue in tongues:
		tongue.visible = enabled
	for light in fire_lights:
		light.visible = enabled
	if enabled and not crackle.playing:
		crackle.play()
	elif not enabled and crackle.playing:
		crackle.stop()

func ignite() -> void:
	set_burning(true)

func _process(delta: float) -> void:
	if not burning:
		return
	flame_clock += delta
	for i in range(fire_lights.size()):
		var light: OmniLight3D = fire_lights[i]
		light.light_energy = intensity * (0.25 + 0.035 * sin(flame_clock * 8.1 + float(i)))
	for i in range(tongues.size()):
		var tongue: Node3D = tongues[i]
		tongue.scale.y = intensity * (0.88 + 0.13 * sin(flame_clock * (4.6 + float(i % 3)) + float(i)))
		tongue.rotation.z = 0.08 * sin(flame_clock * 3.7 + float(i))
