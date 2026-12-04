extends Node3D

var runner := Node3D.new()
var shadow := StandardMaterial3D.new()
var costumes: Dictionary[MeshInstance3D, Material] = {}
var limbs: Array[Node3D] = []

func _ready() -> void:
	shadow.albedo_color = Color(0.021, 0.028, 0.034)
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(runner)
	var skin := _material(Color(0.66, 0.78, 0.49))
	var coat := _material(Color(0.46, 0.085, 0.12))
	var hat := _material(Color(0.68, 0.14, 0.17))
	var boots := _material(Color(0.12, 0.075, 0.056))
	var trim := _material(Color(0.94, 0.81, 0.53))
	_taper(runner, Vector3(0, 0.43, 0), 0.13, 0.17, 0.29, coat)
	_taper(runner, Vector3(0, 0.36, 0), 0.165, 0.17, 0.04, trim)
	_ball(runner, Vector3(0, 0.69, 0), 0.135, skin)
	_taper(runner, Vector3(0, 0.87, 0.01), 0.0, 0.159, 0.21, hat).rotation.x = -0.22
	_ball(runner, Vector3(0, 0.98, 0.035), 0.036, trim)
	_ball(runner, Vector3(0, 0.645, -0.129), 0.019, boots)
	for direction in [-1, 1]:
		var side := float(direction)
		var ear := _taper(runner, Vector3(side * 0.14, 0.709, 0), 0.0, 0.051, 0.12, skin)
		ear.rotation.z = -side * 0.91
		_ball(runner, Vector3(side * 0.05, 0.711, -0.119), 0.018, boots)
		var arm := _joint(Vector3(side * 0.16, 0.54, 0))
		_taper(arm, Vector3(side * 0.026, -0.095, 0), 0.055, 0.044, 0.19, coat)
		_ball(arm, Vector3(side * 0.036, -0.205, 0), 0.047, skin)
		var leg := _joint(Vector3(side * 0.076, 0.32, 0))
		_taper(leg, Vector3(0, -0.10, 0), 0.062, 0.04, 0.22, coat)
		_ball(leg, Vector3(0, -0.25, -0.034), 0.062, boots)
	set_revealed(false)

func set_revealed(active: bool) -> void:
	for mesh in costumes:
		mesh.material_override = costumes[mesh] if active else shadow

func set_pose(stride: float, lean: float = 0.0) -> void:
	runner.position.y = absf(stride) * 0.028
	runner.rotation.x = lean
	limbs[0].rotation.x = stride
	limbs[1].rotation.x = -stride
	limbs[2].rotation.x = -stride
	limbs[3].rotation.x = stride

func _joint(at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	runner.add_child(joint)
	limbs.append(joint)
	return joint

func _ball(parent: Node3D, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 8
	shape.rings = 4
	return _mesh(parent, at, shape, material)

func _taper(parent: Node3D, at: Vector3, top: float, bottom: float, height: float, material: Material) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = 8
	return _mesh(parent, at, shape, material)

func _mesh(parent: Node3D, at: Vector3, shape: Mesh, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.position = at
	parent.add_child(mesh)
	costumes[mesh] = material
	return mesh

func _material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.87
	return result
