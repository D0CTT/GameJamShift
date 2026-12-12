extends Node3D
# Reusable low-poly flame: a metal cage, ember bed and animated layered fire.
var flames: Array[Node3D] = []
var glow_light: OmniLight3D
var elapsed := 0.0
var phase := 0.0

func _mat(c: Color, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if emissive:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.4
	return m

func _box(size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	add_child(node)
	return node

func _ready() -> void:
	phase = position.x * 2.73 + position.z * 1.51
	var metal := _mat(Color(0.13, 0.12, 0.115))
	var copper := _mat(Color(0.36, 0.22, 0.13))
	var ember := _mat(Color(1.0, 0.25, 0.02), true)
	var outer_fire := _mat(Color(1.0, 0.32, 0.045), true)
	var inner_fire := _mat(Color(1.0, 0.78, 0.16), true)
	# Stem, four cage pillars and upper/lower iron rims.
	_box(Vector3(0.12, 0.28, 0.12), Vector3(0, 0.12, 0), copper)
	_box(Vector3(0.41, 0.09, 0.41), Vector3(0, 0.27, 0), metal)
	_box(Vector3(0.33, 0.06, 0.33), Vector3(0, 0.56, 0), metal)
	for x in [-0.165, 0.165]:
		for z in [-0.165, 0.165]:
			var rail := _box(Vector3(0.038, 0.25, 0.038), Vector3(x, 0.42, z), metal)
			rail.rotation.x = z * 0.25
	_box(Vector3(0.26, 0.045, 0.26), Vector3(0, 0.34, 0), ember)
	# Layered pointed flames (not a glowing sphere).
	for idx in range(3):
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.16 if idx == 0 else (0.105 if idx == 1 else 0.075)
		cone.height = 0.67 if idx == 0 else (0.48 if idx == 1 else 0.31)
		cone.radial_segments = 5
		flame.mesh = cone
		flame.material_override = outer_fire if idx != 2 else inner_fire
		flame.position = Vector3(0.0 if idx == 0 else (-0.07 if idx == 1 else 0.055), 0.71 if idx == 0 else (0.65 if idx == 1 else 0.56), 0.0)
		add_child(flame)
		flames.append(flame)
	glow_light = OmniLight3D.new()
	glow_light.position = Vector3(0, 0.74, 0)
	glow_light.light_color = Color(1.0, 0.38, 0.085)
	glow_light.light_energy = 1.7
	glow_light.omni_range = 5.2
	glow_light.shadow_enabled = false
	add_child(glow_light)
	set_process(true)

func _process(delta: float) -> void:
	elapsed += delta
	var flicker := sin(elapsed * 9.7 + phase) * 0.10 + sin(elapsed * 16.3 + phase * 1.7) * 0.06
	for idx in range(flames.size()):
		var flame := flames[idx]
		var t := elapsed * (6.0 + idx * 1.6) + phase + float(idx)
		flame.scale = Vector3(1.0 + sin(t) * 0.12, 1.0 + flicker + sin(t * 0.73) * 0.09, 1.0 + cos(t * 1.3) * 0.08)
		flame.rotation.z = sin(t * 0.83) * 0.13
		flame.rotation.x = cos(t * 0.67) * 0.11
	glow_light.light_energy = 1.7 + flicker * 1.65
