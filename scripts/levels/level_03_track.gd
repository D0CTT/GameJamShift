extends Node3D

const DESTRUCTIBLE = preload("res://scripts/components/destructible.gd")
const PINE = preload("res://scenes/art/level_01/snow_pine.tscn")
const ROCK = preload("res://scenes/art/level_01/snow_rock.tscn")
const TORCH = preload("res://scripts/components/level03_torch.gd")
const CABIN_SEAM = preload("res://scripts/components/cabin_mountain_seam.gd")
const RIDGE_WIDTH := 5.6
const TRAIL: Array[Vector2] = [
	Vector2(5.0, -3.0), Vector2(-3.0, -13.0), Vector2(-14.18, -28.0),
	Vector2(-29.28, -41.0), Vector2(-42.25, -52.0), Vector2(-52.0, -64.0),
]
const GAPS: Array[Vector2] = [
	Vector2(-13.0, -14.18), Vector2(-28.0, -29.28), Vector2(-41.0, -42.25),
]
const SNOWMEN: Array[Vector2] = [Vector2(-1.65, -9.0), Vector2(1.7, -25.0), Vector2(-1.65, -47.0)]
const BOULDERS: Array[Vector2] = [Vector2(-1.35, -17.5), Vector2(1.28, -32.5), Vector2(-1.35, -44.4)]
const LOGS: Array[float] = [-22.0, -37.0]

var return_bridges: Array[StaticBody3D] = []
var snowmen: Array[DESTRUCTIBLE] = []

static func trail_height(z: float) -> float:
	return clampf(-z - 3.0, 0.0, 49.0) * 0.08

func _ready() -> void:
	var snow := _material(Color(0.74, 0.83, 0.93))
	var rock := _material(Color(0.21, 0.30, 0.42))
	var wood := _material(Color(0.28, 0.18, 0.13))
	var amber := _material(Color(1.0, 0.58, 0.26), true)
	var cyan := _material(Color(0.50, 0.83, 1.0), true)
	for segment in TRAIL:
		_slope_box(segment, 0.0, RIDGE_WIDTH, 0.55, 0.0, snow)
		_slope_box(segment, -2.78, 0.26, 0.9, 0.8, rock)
		_slope_box(segment, 2.78, 0.26, 0.9, 0.8, rock)
	for gap in GAPS:
		for edge in [gap.x + 0.3, gap.y - 0.3]:
			_beacon(Vector3(-2.2, trail_height(edge), edge), wood, amber)
			_beacon(Vector3(2.2, trail_height(edge), edge), wood, amber)
		var bridge := _slope_box(Vector2(gap.x + 0.18, gap.y - 0.18), 1.72, 1.24, 0.10, 0.03, wood)
		return_bridges.append(bridge)
	_set_details(rock, wood, amber, cyan)
	CABIN_SEAM.attach(self, 0.0)
	# Background continuation: beyond the gameplay transition the old trail ended
	# at z=-64, leaving a visible void when looking through the open gate.
	# This landscape is deliberately NOT another objective or a new barrier.
	_build_exit_horizon(snow, rock)
	for i in range(SNOWMEN.size()):
		_build_snowman(i, SNOWMEN[i], snow, rock, wood)
	set_descent(false)

func set_descent(active: bool) -> void:
	for bridge in return_bridges:
		bridge.visible = active
		bridge.set_deferred("collision_layer", 1 if active else 0)

func _set_details(rock: Material, wood: Material, amber: Material, cyan: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 306
	for i in range(32):
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := 5.0 - float(i) * 2.06
		# The shared entrance takes over the near-cabin tree positions.
		# Otherwise Level 3 has trees crossing the cabin shell at z > 3.8.
		if z > -8.0:
			continue
		var pine := PINE.instantiate() as Node3D
		pine.position = Vector3(side * rng.randf_range(3.1, 5.0), trail_height(z) - 0.7, z)
		pine.rotation.y = rng.randf_range(0.0, TAU)
		pine.scale = Vector3.ONE * rng.randf_range(0.7, 1.8)
		add_child(pine)
		var boulder := ROCK.instantiate() as Node3D
		boulder.position = Vector3(side * rng.randf_range(3.2, 4.5), trail_height(z) - 1.15, z - 1.0)
		boulder.scale = Vector3(3.2, rng.randf_range(3.5, 6.0), 3.4)
		add_child(boulder)
	for i in range(13):
		var peak := CylinderMesh.new()
		peak.bottom_radius = rng.randf_range(5.0, 9.0)
		peak.top_radius = 0.25
		peak.height = rng.randf_range(12.0, 23.0)
		peak.radial_segments = 5
		var side := -1.0 if i % 2 == 0 else 1.0
		_mesh(self, peak, rock, Vector3(side * rng.randf_range(14.0, 32.0), -2.0, 3.0 - i * 5.3))
	# Alternate obstructions without cutting off the entire width.
	for block in BOULDERS:
		var center := Vector3(block.x, trail_height(block.y) + 0.1, block.y)
		var body := _box_body(center, Vector3(2.22, 0.72, 1.25))
		var visual := ROCK.instantiate() as Node3D
		visual.scale = Vector3(2.1, 1.7, 1.2)
		body.add_child(visual)
	for z in LOGS:
		var log := _box_body(Vector3(0, trail_height(z) + 0.1, z), Vector3(2.25, 0.29, 0.36))
		log.rotation.y = 0.14 if z > -30.0 else -0.17
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18
		trunk.bottom_radius = 0.20
		trunk.height = 2.32
		trunk.radial_segments = 7
		_mesh(log, trunk, wood, Vector3.ZERO).rotation.z = PI * 0.5
	# First torch is placed by CABIN_SEAM on both sides of the transition.
	_beacon(Vector3(-2.1, trail_height(-54.5), -54.5), wood, amber)
	# Final snowy passage: preserve an open center aisle behind the chain gate.
	# Low-poly rocks and pines give the view depth instead of a featureless void.
	for z in [-56.0, -59.0, -62.0]:
		for side in [-1, 1]:
			var side_x: float = float(side) * (4.65 if z != -59.0 else 5.3)
			var stone := ROCK.instantiate() as Node3D
			stone.name = "PassageRock"
			stone.position = Vector3(side_x, trail_height(z) - 0.8, z)
			stone.scale = Vector3(2.6, 2.5, 2.6)
			add_child(stone)
	for side in [-1, 1]:
		var pine := PINE.instantiate() as Node3D
		pine.name = "ExitPine"
		pine.position = Vector3(float(side) * 7.2, trail_height(-62.0) - 0.45, -62.0)
		pine.scale = Vector3.ONE * 1.45
		add_child(pine)
	# A final pair of the same animated torches, framing the approach.
	for side in [-1, 1]:
		_beacon(Vector3(float(side) * 2.2, trail_height(-61.8), -61.8), wood, amber)
	# Quitar el cierre antiguo en z=+4.8: atravesaba completamente
	# la entrada de la cabaña que ahora es compartida con el nivel 2.
	# La puerta real abierta está en z=+3.8.

# Visible continuation behind the exit gate. The actual level change still happens
# near z=-60.55; these segments stop the player looking into empty sky.
func _build_exit_horizon(snow: Material, rock: Material) -> void:
	# Walkable snow, same width/height as the mountain track. No gap at z=-64.
	_slope_box(Vector2(-64.0, -89.0), 0.0, RIDGE_WIDTH, 0.55, 0.0, snow)
	_slope_box(Vector2(-89.0, -114.0), 0.0, RIDGE_WIDTH + 1.1, 0.55, 0.0, snow)
	for section in [Vector2(-64.0, -89.0), Vector2(-89.0, -114.0)]:
		for side in [-1, 1]:
			_slope_box(section, float(side) * 2.8, 0.3, 0.9, 0.8, rock)
	# Irregular rocky embankments outside the walkable strip, leading toward
	# taller mountain silhouettes in the distance. Do not block the central aisle.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3403
	for i in range(24):
		var z: float = -65.0 - float(i) * 2.6
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * rng.randf_range(5.2, 9.5)
		var outcrop := ROCK.instantiate() as Node3D
		outcrop.name = "ExitMountainRock"
		outcrop.position = Vector3(x, trail_height(z) - 0.65, z)
		outcrop.scale = Vector3(rng.randf_range(2.8, 5.2), rng.randf_range(3.0, 5.2), rng.randf_range(3.0, 5.3))
		add_child(outcrop)
	for i in range(14):
		var z: float = -67.0 - float(i) * 3.1
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pine := PINE.instantiate() as Node3D
		pine.name = "DistantExitPine"
		pine.position = Vector3(side * rng.randf_range(6.6, 12.0), trail_height(z) - 0.5, z)
		pine.scale = Vector3.ONE * rng.randf_range(1.3, 2.5)
		add_child(pine)
	# Far mountains make the end of the vista read as terrain, not a cut-off.
	# Pure visuals: the player never needs to collide with this scenery.
	for i in range(7):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var mountain := CylinderMesh.new()
		mountain.top_radius = 0.25
		mountain.bottom_radius = rng.randf_range(9.0, 14.0)
		mountain.height = rng.randf_range(20.0, 34.0)
		mountain.radial_segments = 5
		_mesh(self, mountain, rock, Vector3(side * rng.randf_range(11.0, 29.0), 0.0, -101.0 - float(i) * 5.0))

func _build_snowman(index: int, spot: Vector2, snow: Material, coal: Material, wood: Material) -> void:
	var body := DESTRUCTIBLE.new()
	body.name = "Snowman%d" % (index + 1)
	body.object_id = StringName("level03_snowman_%d" % (index + 1))
	body.position = Vector3(spot.x, trail_height(spot.y), spot.y)
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 0.97
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.49
	body.add_child(collider)
	for tier in [Vector2(0.28, 0.26), Vector2(0.21, 0.58), Vector2(0.16, 0.86)]:
		_mesh(visual, _sphere(tier.x), snow, Vector3(0, tier.y, 0))
	for side in [-1, 1]:
		_mesh(visual, _sphere(0.026), coal, Vector3(side * 0.06, 0.90, 0.139))
		var arm := _box_mesh(visual, Vector3(0.27, 0.035, 0.04), wood)
		arm.position = Vector3(side * 0.25, 0.63, 0)
		arm.rotation.z = side * 0.47
	var carrot := CylinderMesh.new()
	carrot.top_radius = 0.0
	carrot.bottom_radius = 0.037
	carrot.height = 0.12
	carrot.radial_segments = 5
	_mesh(visual, carrot, _material(Color(1.0, 0.39, 0.13)), Vector3(0, 0.85, 0.19)).rotation.x = PI * 0.5
	add_child(body)
	snowmen.append(body)

# Fully modelled cage-and-flame torch reused everywhere on the mountain path.
func _beacon(base: Vector3, wood: Material, _glow: Material) -> void:
	var post := _box_mesh(self, Vector3(0.13, 1.05, 0.13), wood)
	post.position = base + Vector3.UP * 0.525
	var torch := TORCH.new()
	torch.name = "TrailFlameTorch"
	torch.position = base + Vector3.UP * 1.02
	add_child(torch)

func _slope_box(limits: Vector2, x: float, width: float, depth: float, offset: float, material: Material) -> StaticBody3D:
	var rise := trail_height(limits.y) - trail_height(limits.x)
	var run := limits.x - limits.y
	var pitch := atan2(rise, run)
	var center := Vector3(x, trail_height((limits.x + limits.y) * 0.5) + offset, (limits.x + limits.y) * 0.5)
	var dimensions := Vector3(width, depth, Vector2(rise, run).length())
	var body := _box_body(center - Vector3.UP.rotated(Vector3.RIGHT, pitch) * (depth * 0.5), dimensions)
	body.rotation.x = pitch
	_box_mesh(body, dimensions, material)
	return body

func _box_body(center: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body

func _box_mesh(parent: Node3D, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, material, Vector3.ZERO)

func _mesh(parent: Node3D, shape: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = shape
	visual.material_override = material
	visual.position = at
	parent.add_child(visual)
	return visual

func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 9
	mesh.rings = 4
	return mesh

func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.94
	material.emission_enabled = emissive
	material.emission = color
	return material
