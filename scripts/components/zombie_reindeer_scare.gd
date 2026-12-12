extends Node3D
## Reno zombi low-poly. Reutiliza el modelo original del proyecto sin modificarlo.
const REINDEER := preload("res://scenes/art/characters/reindeer.tscn")

# Animación procedimental. No depende de AnimationPlayer ni de archivos extra.
var _deer: Node3D
var _head_pivot: Node3D
var _legs: Array[Node3D] = []
var _tail: MeshInstance3D
var _clock := 0.0


func _ready() -> void:
	_deer = REINDEER.instantiate() as Node3D
	_deer.name = "ZombieReindeerVisual"
	add_child(_deer)
	_make_undead(_deer)
	_prepare_gallop(_deer)


func _process(delta: float) -> void:
	if not visible or not is_instance_valid(_deer):
		return
	_clock += delta
	# Galope corto e irregular: extremidades contrarias se alternan.
	var cycle := _clock * 22.0
	var phases := [0.0, PI, PI * 0.75, PI * 1.75]
	for i in range(_legs.size()):
		var step := sin(cycle + phases[i])
		_legs[i].rotation.x = step * 0.68
		var shin := _legs[i].get_node_or_null("Shin") as MeshInstance3D
		if shin != null:
			shin.rotation.x = -0.28 - 0.43 * maxf(0.0, -step)
	_deer.position.y = 0.055 * absf(sin(cycle))
	_deer.rotation.z = 0.055 * sin(cycle * 0.5)
	_deer.rotation.x = -0.075 + 0.065 * cos(cycle)
	if is_instance_valid(_head_pivot):
		_head_pivot.rotation.x = -0.09 + 0.16 * sin(cycle + 0.5)
		_head_pivot.rotation.z = 0.11 * sin(cycle * 0.5 + 0.8)
	if is_instance_valid(_tail):
		_tail.rotation.z = 0.20 * sin(cycle * 0.8)


func _prepare_gallop(deer: Node3D) -> void:
	for part in ["Leg00", "Leg01", "Leg10", "Leg11"]:
		var leg := deer.get_node_or_null(part) as Node3D
		if leg != null:
			_legs.append(leg)
	_tail = deer.get_node_or_null("Tail") as MeshInstance3D
	# Un pivote común evita que cabeza, ojos y cuernos se separen.
	_head_pivot = Node3D.new()
	_head_pivot.name = "AnimatedHeadPivot"
	deer.add_child(_head_pivot)
	_head_pivot.position = Vector3(0.0, 1.16, -0.55)
	for part in ["Head", "Muzzle", "Nose", "Ear0", "Ear1", "EarInner0", "EarInner1", "Eye0", "Eye1", "Antler0", "Antler1", "DeadMuzzle", "FracturedAntler"]:
		var node := deer.get_node_or_null(part) as Node3D
		if node != null:
			node.reparent(_head_pivot, true)


func _make_undead(deer: Node3D) -> void:
	var dead_fur := _material(Color(0.18, 0.26, 0.20))
	var dead_neck := _material(Color(0.26, 0.30, 0.23))
	var necrotic := _material(Color(0.11, 0.15, 0.12))
	var bone := _material(Color(0.80, 0.77, 0.60))
	var rot := _material(Color(0.38, 0.055, 0.065))
	var antler := _material(Color(0.49, 0.51, 0.39))
	var eye := _material(Color(0.95, 0.08, 0.045))
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.06, 0.02)
	eye.emission_energy_multiplier = 2.8
	for child in deer.get_children():
		if child is MeshInstance3D:
			var visual := child as MeshInstance3D
			var part_name := String(visual.name)
			if part_name.begins_with("Eye"):
				visual.material_override = eye
				visual.scale *= 1.55
			elif part_name.begins_with("EarInner"):
				visual.material_override = rot
			elif part_name == "Chest" or part_name == "Muzzle":
				visual.material_override = dead_neck
			elif part_name == "Bell" or part_name == "Collar":
				visual.material_override = necrotic
			elif part_name == "Body" or part_name == "Head" or part_name == "Neck" or part_name == "Tail" or part_name.begins_with("Ear"):
				visual.material_override = dead_fur
			elif part_name == "RedNose":
				visual.hide()
			elif part_name == "Nose":
				visual.material_override = necrotic
		elif child is Node3D:
			var group_name := String(child.name)
			if group_name.begins_with("Antler"):
				for piece in child.get_children():
					if piece is MeshInstance3D:
						(piece as MeshInstance3D).material_override = antler
			elif group_name.begins_with("Leg"):
				for part in child.get_children():
					if part is MeshInstance3D and part.name != "Hoof":
						(part as MeshInstance3D).material_override = dead_fur
	# Cuerno partido y cabeza torcida para evitar el aspecto de reno normal.
	var damaged_antler := deer.get_node_or_null("Antler1/Upper") as MeshInstance3D
	if damaged_antler != null:
		damaged_antler.scale.y *= 0.35
	var head := deer.get_node_or_null("Head") as MeshInstance3D
	if head != null:
		head.rotation_degrees.z = -9.0

	# Herida en el lomo: carne oscura y costillas expuestas en un lado.
	_add_sphere(deer, "TornCoat", Vector3(-0.355, 0.91, -0.07), Vector3(0.04, 0.29, 0.48), rot)
	for i in range(3):
		var z := -0.34 + float(i) * 0.22
		var rib := _add_bone(deer, "ExposedRib%d" % i, Vector3(-0.39, 0.89, z), Vector3(0.055, 0.34, 0.065), bone)
		rib.rotation_degrees.z = -25.0 + float(i) * 5.0
	# Marca asimétrica en el hocico y cicatrices.
	_add_sphere(deer, "DeadMuzzle", Vector3(0.13, 1.20, -1.02), Vector3(0.17, 0.055, 0.045), rot)
	var fracture := _add_bone(deer, "FracturedAntler", Vector3(0.43, 1.84, -0.52), Vector3(0.095, 0.22, 0.09), bone)
	fracture.rotation_degrees.z = -36.0


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	return mat


func _add_sphere(root: Node3D, label: String, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = 8
	shape.rings = 4
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = shape
	visual.material_override = mat
	visual.position = pos
	visual.scale = size
	root.add_child(visual)
	return visual


func _add_bone(root: Node3D, label: String, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.36
	mesh.bottom_radius = 0.48
	mesh.height = 1.0
	mesh.radial_segments = 5
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = mat
	visual.position = pos
	visual.scale = size
	root.add_child(visual)
	return visual
