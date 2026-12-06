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
	var bone := _material(Color(0.84, 0.83, 0.73))
	var bone_dark := _material(Color(0.12, 0.10, 0.09))
	_taper(runner, Vector3(0, 0.43, 0), 0.13, 0.17, 0.29, coat)
	_taper(runner, Vector3(0, 0.36, 0), 0.165, 0.17, 0.04, trim)
	_ball(runner, Vector3(0, 0.69, 0), 0.135, skin)
	# RIGHT half is exposed bone. Built on the original elf face, not a
	# burning/skull cutscene overlay: this is the killer's permanent appearance.
	_skull_half(runner, Vector3(0, 0.69, 0), 0.139, bone)
	_ball(runner, Vector3(0.056, 0.711, -0.128), 0.039, bone_dark)
	# Black nasal cavity, bony cheek/jaw, and individually visible teeth.
	_ball(runner, Vector3(0.023, 0.666, -0.137), 0.017, bone_dark)
	_block(runner, Vector3(0.070, 0.610, -0.111), Vector3(0.113, 0.057, 0.070), bone)
	_block(runner, Vector3(0.070, 0.612, -0.150), Vector3(0.107, 0.022, 0.014), bone_dark)
	for tooth in range(3):
		_block(runner, Vector3(0.035 + float(tooth) * 0.031, 0.608, -0.162),
			Vector3(0.020, 0.025, 0.013), bone)
	_taper(runner, Vector3(0, 0.87, 0.01), 0.0, 0.159, 0.21, hat).rotation.x = -0.22
	_ball(runner, Vector3(0, 0.98, 0.035), 0.036, trim)
	_ball(runner, Vector3(0, 0.645, -0.129), 0.019, boots)
	for direction in [-1, 1]:
		var side := float(direction)
		var ear := _taper(runner, Vector3(side * 0.14, 0.709, 0), 0.0, 0.051, 0.12, bone if direction == 1 else skin)
		ear.rotation.z = -side * 0.91
		if direction == -1:
			_ball(runner, Vector3(side * 0.05, 0.711, -0.119), 0.018, boots)
		var arm := _joint(Vector3(side * 0.16, 0.54, 0))
		_taper(arm, Vector3(side * 0.026, -0.095, 0), 0.055, 0.044, 0.19, coat)
		_ball(arm, Vector3(side * 0.036, -0.205, 0), 0.047, bone if direction == 1 else skin)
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


func _block(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	return _mesh(parent, at, shape, material)

func _skull_half(parent: Node3D, at: Vector3, radius: float, material: Material) -> void:
	# Low-poly half sphere, RIGHT half (positive X); no gaps through the head.
	# z=-radius faces forward, matching the original pursuer's eye positions.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lat_steps: int = 12
	var lon_steps: int = 12
	for lat in range(lat_steps):
		var t0: float = PI * float(lat) / float(lat_steps)
		var t1: float = PI * float(lat + 1) / float(lat_steps)
		for lon in range(lon_steps):
			var p0: float = PI * float(lon) / float(lon_steps)
			var p1: float = PI * float(lon + 1) / float(lon_steps)
			var a := _skull_point(radius, t0, p0)
			var b := _skull_point(radius, t0, p1)
			var c := _skull_point(radius, t1, p0)
			var d := _skull_point(radius, t1, p1)
			tool.add_vertex(a)
			tool.add_vertex(b)
			tool.add_vertex(c)
			tool.add_vertex(b)
			tool.add_vertex(d)
			tool.add_vertex(c)
	tool.generate_normals()
	var skull_mesh := tool.commit()
	_mesh(parent, at, skull_mesh, material)

func _skull_point(radius: float, latitude: float, longitude: float) -> Vector3:
	return Vector3(radius * sin(latitude) * sin(longitude),
		radius * cos(latitude), -radius * sin(latitude) * cos(longitude))

func _material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.87
	return result
