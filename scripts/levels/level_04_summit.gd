extends Node3D
## Level 04: gifts + fallen baubles form steps; tangled lights unroll to the sack.
## Can be tested independently with F6 or reached from the Level 3 slope.

const GIFT = preload("res://scripts/components/summit_gift.gd")
const DECOR = preload("res://scripts/components/summit_decor_item.gd")
const SOCKET = preload("res://scripts/components/summit_decor_socket.gd")
const PUNCH_TREE = preload("res://scripts/components/summit_punch_tree.gd")
const SACK = preload("res://scripts/levels/summit_sack.gd")
const DESTRUCTIBLE = preload("res://scripts/components/destructible.gd")
const SNOW_PINE = preload("res://scenes/art/level_01/snow_pine.tscn")
const RETRO_FX = preload("res://scenes/components/retro_effects.tscn")
const PLACE_AUDIO = preload("res://assets/audio/placement_bell.wav")
const LEVEL_03 := "res://scenes/levels/level_03_chase.tscn"

# Long, walkable snowy hillside, not a vertical cliff.
const SLOPE_START_Z: float = 2.50
const SLOPE_END_Z: float = -18.0
const SUMMIT_HEIGHT: float = 2.15
const GRID: float = 0.35
const BUILD_MIN_Z: float = -28.5
const BUILD_MAX_Z: float = 0.80
const CHRISTMAS_TREE_X: float = 0.0
const CHRISTMAS_TREE_Z: float = -12.0
const CHRISTMAS_TREE_SCALE: float = 6.65  # ~20 metres high, using our existing pine mesh.
const TREE_HEIGHT: float = 20.25
const GIFTS_NEEDED: int = 3
const ORNAMENTS_NEEDED: int = 2
const LIGHTS_NEEDED: int = 1
const BUILD_RADIUS: float = 6.0
const STAGE_RADIUS: float = 5.20
const STAGE_ANGLE_STEP: float = 0.31
const STAGE_FIRST_ANGLE: float = PI * 0.5

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Head/Camera3D
@onready var head: Node3D = $Player/Head
@onready var objective: Label = $Player/HUD/Objective
@onready var hint: Label = $Overlay/Hint
@onready var fade: ColorRect = $Overlay/Fade
@onready var reveal: Control = $Overlay/Reveal
@onready var terrain: Node3D = $Terrain
@onready var gifts_parent: Node3D = $Gifts
@onready var wind: AudioStreamPlayer = $Wind

var gifts: Array[Node3D] = []
var ornaments: Array[Node3D] = []
var sockets: Array[StaticBody3D] = []
var climb_segments: Array[StaticBody3D] = []
var climb_root: Node3D
var climb_unlocked: bool = false
var lights_unrolling: bool = false
var gift_steps_placed: int = 0
var step_sockets: Array[StaticBody3D] = []
var knot_socket: StaticBody3D
var ornaments_placed: int = 0
var lights_placed: int = 0
var progress_label: Label
var sack: StaticBody3D
var tree: StaticBody3D
var preview: MeshInstance3D
var preview_ok: bool = false
var preview_location: Vector3 = Vector3.ZERO
var cinematic: bool = false
var reveal_done: bool = false
var clear_complete: bool = false
var leaving_for_slope: bool = false
var preview_valid_material: StandardMaterial3D
var preview_invalid_material: StandardMaterial3D

func _ready() -> void:
	GameState.current_level = 4
	# The rain in Level 02 already washed the red paint from the elf's hands.
	GameState.skin_color = &"green"
	player.set("placement_delegate", self)
	# Taller jumps only in the giant-tree platforming level.
	player.jump_velocity = 5.15
	var interaction_ray := player.get_node_or_null("Head/Camera3D/InteractionRay") as RayCast3D
	if interaction_ray != null:
		interaction_ray.target_position = Vector3(0, 0, -3.2)
	_create_environment()
	_build_landscape()
	_build_tree()
	_build_sack()
	_spawn_gifts()
	_spawn_decorations()
	_build_sockets()
	_build_light_strands()
	_build_climb_route()
	_build_preview()
	_build_progress_ui()
	_connect_targets()
	if get_tree().get_first_node_in_group("makeshift_retro_fx") == null:
		add_child(RETRO_FX.instantiate())
	reveal.hide()
	fade.hide()
	if GameState.phase == GameState.Phase.DESCENT:
		reveal_done = true
		_set_descent_ui()
	else:
		objective.text = "MAKE/SHIFT CHRISTMAS"
		_set_hint("Rebuild the broken steps: 3 gifts, 2 fallen baubles. Climb the ornaments to the stuck lights. E: pick up/install · Q: put down")
	_start_wind()

func _exit_tree() -> void:
	if is_instance_valid(player) and player.get("placement_delegate") == self:
		player.set("placement_delegate", null)

func get_travel_player() -> Node3D:
	return player

func get_travel_items() -> Node3D:
	return gifts_parent

func prepare_travel_arrival() -> void:
	leaving_for_slope = false
	player.global_position = Vector3(0, 0.06, 8.5)
	player.rotation.y = 0.0
	head.rotation.x = 0.0
	player.velocity = Vector3.ZERO

func travel_failed() -> void:
	leaving_for_slope = false

func _create_environment() -> void:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "ColdSummitEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.055, 0.078, 0.12)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.46, 0.60, 0.82)
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.37, 0.48, 0.63)
	environment.fog_density = 0.008
	environment_node.environment = environment
	add_child(environment_node)
	var light := DirectionalLight3D.new()
	light.name = "Moonlight"
	light.rotation_degrees = Vector3(-48, -32, 0)
	light.light_color = Color(0.73, 0.83, 1.0)
	light.light_energy = 0.85
	light.shadow_enabled = true
	add_child(light)

func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	return mat

func _box(label: String, center: Vector3, dimensions: Vector3, color: Color, solid: bool = true, parent: Node3D = null) -> Node3D:
	var parent_node: Node3D = terrain if parent == null else parent
	var root: Node3D = StaticBody3D.new() if solid else Node3D.new()
	root.name = label
	root.position = center
	parent_node.add_child(root)
	var visual := MeshInstance3D.new()
	visual.name = "VisualMesh"
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	visual.mesh = mesh
	visual.material_override = _material(color)
	root.add_child(visual)
	if solid:
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = dimensions
		shape_node.shape = shape
		root.add_child(shape_node)
	return root

func _mountain(label: String, at: Vector3, proportions: Vector3, color: Color) -> void:
	var rock := MeshInstance3D.new()
	rock.name = label
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 7
	mesh.rings = 4
	rock.mesh = mesh
	rock.material_override = _material(color)
	rock.position = at
	rock.scale = proportions
	terrain.add_child(rock)

func _snow_height(z: float) -> float:
	# Height of the continuous, walkable path leading to the summit.
	var progress: float = clampf((SLOPE_START_Z - z) / (SLOPE_START_Z - SLOPE_END_Z), 0.0, 1.0)
	return progress * SUMMIT_HEIGHT

func _snow_patch(label: String, center: Vector3, dimensions: Vector3, color: Color) -> void:
	# Low polygonal snow banks: decoration only, never invisible obstacles.
	var snow := MeshInstance3D.new()
	snow.name = label
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	snow.mesh = mesh
	snow.material_override = _material(color)
	snow.position = center
	snow.scale = dimensions
	terrain.add_child(snow)

func _build_landscape() -> void:
	# The old rectangular high ledge and its sheer wall are deliberately gone.
	_box("SnowAtBase", Vector3(0, -0.75, 13.35), Vector3(27, 1.5, 21.7), Color(0.79, 0.87, 0.96))
	var run: float = SLOPE_START_Z - SLOPE_END_Z
	var rise: float = SUMMIT_HEIGHT
	var hillside := _box("LongSnowyHillside", Vector3(0, rise * 0.5 - 0.75, (SLOPE_START_Z + SLOPE_END_Z) * 0.5),
		Vector3(27, 1.5, sqrt(run * run + rise * rise)), Color(0.86, 0.92, 0.99))
	hillside.rotation.x = atan2(rise, run)
	_box("SummitSnowfield", Vector3(0, SUMMIT_HEIGHT - 0.75, -27.50),
		Vector3(27, 1.5, 19.0), Color(0.86, 0.93, 0.99))
	# Irregular snow banks frame the hillside but leave a clear central route.
	var banks: Array[Vector4] = [
		Vector4(-9.8, 0.0, 3.7, 0.53), Vector4(10.4, -0.5, 3.1, 0.43),
		Vector4(-8.6, -5.0, 3.7, 0.46), Vector4(9.9, -6.4, 3.2, 0.55),
		Vector4(-10.2, -11.2, 3.8, 0.61), Vector4(10.6, -12.8, 3.1, 0.48),
		Vector4(-9.3, -17.8, 3.8, 0.54), Vector4(11.0, -21.2, 3.6, 0.48),
		Vector4(-8.2, -24.0, 3.6, 0.50), Vector4(7.7, -30.1, 3.4, 0.43),
	]
	for i in range(banks.size()):
		var b: Vector4 = banks[i]
		_snow_patch("WindCarvedSnowBank%02d" % i,
			Vector3(b.x, _snow_height(b.y) + b.w * 0.15, b.y),
			Vector3(b.z, b.w, b.z * 0.68), Color(0.90, 0.95, 1.0) if i % 2 == 0 else Color(0.81, 0.90, 0.98))
	# Small drifts and irregular strips break up the flat white surface.
	for i in range(19):
		var x: float = -7.8 + float(i % 5) * 3.2
		var z: float = 1.0 - float(i) * 1.55
		if z < -19.0 or (absf(x - CHRISTMAS_TREE_X) < 3.4 and absf(z - CHRISTMAS_TREE_Z) < 4.8):
			continue
		_snow_patch("SnowRipple%02d" % i, Vector3(x, _snow_height(z) - 0.13, z),
			Vector3(1.30 + float(i % 3) * 0.30, 0.24, 0.85), Color(0.94, 0.97, 1.0))
	# Mountain silhouettes in the distance.
	for i in range(10):
		var x: float = -18.0 + float(i) * 4.0
		var z: float = -46.0 - absf(sin(float(i) * 1.5)) * 11.0
		_mountain("FarSnowMountain%02d" % i, Vector3(x, -1.0, z),
			Vector3(5.2, 5.3 + float(i % 3) * 2.6, 4.0), Color(0.27, 0.37, 0.52))
	for j in range(8):
		var xx: float = -18.0 + float(j) * 5.0
		_mountain("SideRidge%02d" % j, Vector3(xx, -2.0, 16.0),
			Vector3(4.0, 4.6, 3.8), Color(0.43, 0.54, 0.69))
	# Smaller snowy pines make the giant Christmas tree visibly colossal.
	for i in range(10):
		var x: float = -11.7 if i % 2 == 0 else 11.8
		var z: float = -23.0 + float(i / 2) * 5.2
		var pine := SNOW_PINE.instantiate() as Node3D
		pine.name = "DistantPine_%02d" % i
		pine.position = Vector3(x, _snow_height(z) - 0.06, z)
		pine.scale = Vector3.ONE * (1.55 + float(i % 3) * 0.23)
		terrain.add_child(pine)

func _tree_position() -> Vector3:
	return Vector3(CHRISTMAS_TREE_X, _snow_height(CHRISTMAS_TREE_Z) - 0.04, CHRISTMAS_TREE_Z)

func _build_tree() -> void:
	var pine := PUNCH_TREE.new()
	pine.name = "SummitChristmasTree"
	pine.object_id = &"summit_pine"
	pine.style = PUNCH_TREE.DestructionStyle.FALL
	pine.duration = 1.8
	pine.punches_required = 7
	pine.requires_empty_hands = true
	pine.position = _tree_position()
	var visual := Node3D.new()
	visual.name = "Visual"
	pine.add_child(visual)
	var original := SNOW_PINE.instantiate() as Node3D
	original.name = "GiantSnowCoveredChristmasTree"
	original.scale = Vector3.ONE * CHRISTMAS_TREE_SCALE
	visual.add_child(original)
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.00
	shape.height = 5.5
	collider.shape = shape
	collider.position.y = 2.75
	pine.add_child(collider)
	# Visible cut marks progressively expose the damaged trunk in MAKE SHIT.
	for i in range(6):
		var notch := MeshInstance3D.new()
		notch.name = "TrunkCrack%02d" % i
		var cut_mesh := BoxMesh.new()
		cut_mesh.size = Vector3(0.52, 0.055, 0.065)
		notch.mesh = cut_mesh
		notch.material_override = _material(Color(0.28, 0.14, 0.08))
		notch.position = Vector3(0.0, 0.49 + float(i) * 0.10, 1.025)
		visual.add_child(notch)
		notch.hide()
	# Star sits behind the reachable sack at the very top of the tree.
	var star := MeshInstance3D.new()
	star.name = "GoldenTopper"
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.45
	star_mesh.height = 0.90
	star_mesh.radial_segments = 6
	star_mesh.rings = 4
	star.mesh = star_mesh
	star.material_override = _material(Color(1.0, 0.78, 0.30), true)
	star.position = Vector3(0, TREE_HEIGHT + 0.65, 0.36)
	visual.add_child(star)
	terrain.add_child(pine)
	tree = pine
	# Snow heaped up around the trunk, large enough to communicate its scale.
	for i in range(9):
		var ang: float = TAU * float(i) / 9.0
		_snow_patch("SnowBelowGiantTree%02d" % i,
			pine.position + Vector3(cos(ang) * 1.7, 0.0, sin(ang) * 1.7),
			Vector3(1.0, 0.17, 0.85), Color(0.96, 0.98, 1.0))

func _build_sack() -> void:
	# The sack is at the tip of the Christmas tree, NOT on a second mountain.
	var bag := SACK.new()
	bag.name = "GiftSackAtTreeTop"
	bag.controller = self
	var visual := tree.get_node("Visual") as Node3D
	bag.position = Vector3(0, TREE_HEIGHT, 0)
	visual.add_child(bag)
	sack = bag

func _spawn_gifts() -> void:
	# Gifts begin scattered AROUND the tree. Place any 4 UNDER its branches.
	var specs: Array = [
		[1.20, 1.00, Color(0.85, 0.21, 0.23)],
		[1.18, 0.97, Color(0.27, 0.46, 0.72)],
		[1.08, 0.89, Color(0.29, 0.66, 0.45)],
		[1.13, 0.82, Color(0.84, 0.42, 0.22)],
		[1.11, 0.90, Color(0.63, 0.30, 0.76)],
		[0.98, 0.80, Color(0.30, 0.58, 0.67)]
	]
	var positions: Array[Vector2] = [
		Vector2(-7.3, -6.9), Vector2(8.7, -9.1),
		Vector2(-8.3, -14.1), Vector2(7.7, -16.4),
		Vector2(-4.4, -21.2), Vector2(5.2, -3.4)
	]
	for i in range(specs.size()):
		var spec: Array = specs[i]
		var width: float = float(spec[0])
		var height: float = float(spec[1])
		var at: Vector2 = positions[i]
		var gift := GIFT.new()
		gift.name = "Gift_%02d" % (i + 1)
		gift.item_id = StringName("summit_gift_%02d" % (i + 1))
		gift.box_width = width
		gift.box_depth = width
		gift.box_height = height
		gift.paper_color = Color(spec[2])
		gift.position = Vector3(at.x, _snow_height(at.y) + height * 0.5 + 0.06, at.y)
		gifts_parent.add_child(gift)
		gifts.append(gift)

func _spawn_decorations() -> void:
	# Most baubles already hang from the giant tree. Only TWO fell into the snow.
	var colors: Array[Color] = [Color(0.96, 0.28, 0.29), Color(0.26, 0.64, 1.0)]
	var points: Array[Vector2] = [Vector2(-7.3, -17.9), Vector2(6.7, -20.0)]
	for i in range(ORNAMENTS_NEEDED):
		var at: Vector2 = points[i]
		var bauble := DECOR.new()
		bauble.kind = &"ornament"
		bauble.name = "FallenBauble%02d" % i
		bauble.item_id = StringName("summit_ornament_%02d" % i)
		bauble.ornament_color = colors[i]
		bauble.position = Vector3(at.x, _snow_height(at.y) + 0.36, at.y)
		gifts_parent.add_child(bauble)
		ornaments.append(bauble)

func _stage_top(index: int) -> float:
	# Each step rises by a jumpable amount. The initial gift is on the snow.
	return _snow_height(_tree_position().z + STAGE_RADIUS) + 1.00 + float(index) * 0.56

func _stage_at(index: int, center_offset: float) -> Vector3:
	var angle: float = STAGE_FIRST_ANGLE + STAGE_ANGLE_STEP * float(index)
	var base := _tree_position()
	return Vector3(base.x + cos(angle) * STAGE_RADIUS,
		_stage_top(index) - center_offset, base.z + sin(angle) * STAGE_RADIUS)

func _build_sockets() -> void:
	# The gift and missing-bauble sockets ARE the first five physical steps.
	for i in range(GIFTS_NEEDED + ORNAMENTS_NEEDED):
		var slot := SOCKET.new()
		slot.name = "GiftStepSocket%02d" % i if i < GIFTS_NEEDED else "MissingBaubleSocket%02d" % (i - GIFTS_NEEDED)
		slot.controller = self
		slot.kind = &"gift" if i < GIFTS_NEEDED else &"ornament"
		slot.index = i
		slot.position = _stage_at(i, 0.47 if i < GIFTS_NEEDED else 0.72)
		terrain.add_child(slot)
		step_sockets.append(slot)
		sockets.append(slot)
		if i > 0:
			_add_tree_step_support(slot.position, i)
	# No spool collection: the lights are already tangled at an upper branch.
	knot_socket = SOCKET.new()
	knot_socket.name = "TangledLightsAtMidTree"
	knot_socket.controller = self
	knot_socket.kind = &"lights_knot"
	knot_socket.index = 0
	knot_socket.position = _stage_at(7, 0.70) + Vector3.UP * 1.25
	terrain.add_child(knot_socket)
	sockets.append(knot_socket)

func _add_tree_step_support(place: Vector3, index: int) -> void:
	# Wooden branches support each suspended gift/bauble landing.
	var trunk := _tree_position() + Vector3.UP * (float(index) * 0.55 + 0.55)
	var far := place - Vector3.UP * 0.34
	var support := MeshInstance3D.new()
	support.name = "LowPineBranchSupport%02d" % index
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.13
	mesh.bottom_radius = 0.32
	mesh.height = trunk.distance_to(far)
	mesh.radial_segments = 6
	support.mesh = mesh
	support.material_override = _material(Color(0.22, 0.16, 0.10))
	support.position = (trunk + far) * 0.5
	support.quaternion = Quaternion(Vector3.UP, (far - trunk).normalized())
	terrain.add_child(support)

func _build_light_strands() -> void:
	# A conspicuous knot of unlit colored bulbs on a reachable middle branch.
	var knot := Node3D.new()
	knot.name = "StuckUnlitChristmasLights"
	knot.position = _stage_at(7, 0.70) + Vector3.UP * 1.25
	terrain.add_child(knot)
	for i in range(10):
		var part := MeshInstance3D.new()
		part.name = "TangledBulb%02d" % i
		var mesh := SphereMesh.new()
		mesh.radius = 0.105
		mesh.height = 0.21
		mesh.radial_segments = 7
		mesh.rings = 4
		part.mesh = mesh
		part.position = Vector3(sin(float(i) * 2.3) * 0.34, cos(float(i) * 1.8) * 0.21,
			cos(float(i) * 2.3) * 0.34)
		part.material_override = _material(Color(0.35, 0.40, 0.48))
		knot.add_child(part)

func _build_climb_route() -> void:
	# Three pre-existing giant ornaments bridge the gap to the tangled lights.
	for i in range(5, 8):
		_make_fixed_bauble_step(i)
	# The unrolled fairy lights become a WALKABLE glowing spiral to the sack.
	# Hidden and non-collidable until E is pressed at the tangled knot.
	climb_root = Node3D.new()
	climb_root.name = "UnrolledWalkableChristmasLights"
	terrain.add_child(climb_root)
	var start := _stage_at(7, 0.0)
	var base := _tree_position()
	var previous := Vector3(start.x, _stage_top(7) - 0.04, start.z)
	var start_angle: float = STAGE_FIRST_ANGLE + 7.0 * STAGE_ANGLE_STEP
	var count: int = 96
	for i in range(count):
		var progress: float = float(i + 1) / float(count)
		var angle: float = start_angle + progress * TAU * 3.35
		var radius: float = lerpf(STAGE_RADIUS, 1.30, progress)
		var height: float = lerpf(_stage_top(7), base.y + TREE_HEIGHT - 0.24, progress)
		var point := Vector3(base.x + cos(angle) * radius, height, base.z + sin(angle) * radius)
		var piece := _walkable_light_bridge("UnrolledLight%03d" % i, previous, point, i)
		climb_segments.append(piece)
		previous = point
	# The lit strand joins the small snowy resting spot next to the sack.
	var top := base + Vector3(0.0, TREE_HEIGHT - 0.24, 0.0)
	climb_segments.append(_walkable_light_bridge("LastLightsToSack", previous, top, count))
	var landing := StaticBody3D.new()
	landing.name = "SnowyLandingAtSack"
	landing.position = top
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.28
	shape.height = 0.30
	collider.shape = shape
	landing.add_child(collider)
	var visual := MeshInstance3D.new()
	var landing_mesh := CylinderMesh.new()
	landing_mesh.top_radius = 1.28
	landing_mesh.bottom_radius = 1.28
	landing_mesh.height = 0.30
	visual.mesh = landing_mesh
	visual.material_override = _material(Color(0.95, 0.98, 1.0))
	landing.add_child(visual)
	climb_root.add_child(landing)
	climb_segments.append(landing)
	_set_route_enabled(false)

func _make_fixed_bauble_step(index: int) -> void:
	var sphere := StaticBody3D.new()
	sphere.name = "AlreadyHangingBaubleStep%02d" % index
	sphere.position = _stage_at(index, 0.72)
	var shape_node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.75
	shape_node.shape = shape
	sphere.add_child(shape_node)
	var top_shape := CollisionShape3D.new()
	var step_shape := BoxShape3D.new()
	step_shape.size = Vector3(1.38, 0.13, 1.38)
	top_shape.shape = step_shape
	top_shape.position.y = 0.70
	sphere.add_child(top_shape)
	var visual := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.75
	mesh.height = 1.50
	mesh.radial_segments = 12
	mesh.rings = 7
	visual.mesh = mesh
	var colors: Array[Color] = [Color(0.93, 0.25, 0.28), Color(0.96, 0.80, 0.30), Color(0.24, 0.67, 0.94)]
	visual.material_override = _material(colors[(index - 5) % colors.size()], true)
	sphere.add_child(visual)
	var snow := MeshInstance3D.new()
	var snow_mesh := BoxMesh.new()
	snow_mesh.size = Vector3(1.38, 0.045, 1.38)
	snow.mesh = snow_mesh
	snow.position.y = 0.76
	snow.material_override = _material(Color(0.93, 0.97, 1.0))
	sphere.add_child(snow)
	terrain.add_child(sphere)
	_add_tree_step_support(sphere.position, index)

func _walkable_light_bridge(label: String, first: Vector3, last: Vector3, index: int) -> StaticBody3D:
	var bridge := StaticBody3D.new()
	bridge.name = label
	var displacement: Vector3 = last - first
	bridge.position = (first + last) * 0.5
	bridge.basis = Basis.looking_at(displacement.normalized(), Vector3.UP)
	var length: float = displacement.length() + 0.17
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.64, 0.23, length)
	shape_node.shape = shape
	bridge.add_child(shape_node)
	# A thick woven cable surface; the lights are the path, not a magic ladder.
	var ribbon := MeshInstance3D.new()
	ribbon.name = "BraidedFairyLightWalkway"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.64, 0.22, length)
	ribbon.mesh = mesh
	ribbon.material_override = _material(Color(0.62, 0.55, 0.31), true)
	bridge.add_child(ribbon)
	for side in [-1, 1]:
		for k in range(2):
			var bulb := MeshInstance3D.new()
			bulb.name = "PathBulb"
			var bulb_mesh := SphereMesh.new()
			bulb_mesh.radius = 0.12
			bulb_mesh.height = 0.24
			bulb_mesh.radial_segments = 7
			bulb_mesh.rings = 4
			bulb.mesh = bulb_mesh
			bulb.position = Vector3(float(side) * 0.69, 0.14, (-0.25 + float(k) * 0.5) * length)
			var tint: Color = Color(1.0, 0.31, 0.24) if (index + k) % 3 == 0 else (Color(0.32, 0.80, 1.0) if (index + k) % 3 == 1 else Color(1.0, 0.91, 0.45))
			bulb.material_override = _material(tint, true)
			bridge.add_child(bulb)
	climb_root.add_child(bridge)
	return bridge

func _set_route_enabled(enabled: bool) -> void:
	climb_root.visible = enabled
	for body in climb_segments:
		body.visible = enabled
		body.collision_layer = 1 if enabled else 0
		body.collision_mask = 1 if enabled else 0

func _unroll_lights() -> void:
	if lights_unrolling or climb_unlocked:
		return
	lights_unrolling = true
	_set_hint("The lights are coming loose... Watch the glowing path unwind!")
	var jingle := AudioStreamPlayer3D.new()
	jingle.stream = PLACE_AUDIO
	jingle.volume_db = -6.0
	terrain.add_child(jingle)
	jingle.global_position = knot_socket.global_position
	jingle.finished.connect(jingle.queue_free)
	jingle.play()
	climb_root.show()
	for i in range(climb_segments.size()):
		var part := climb_segments[i]
		part.show()
		part.collision_layer = 1
		part.collision_mask = 1
		if i % 3 == 0:
			await get_tree().create_timer(0.045, false).timeout
	lights_unrolling = false
	climb_unlocked = true
	lights_placed = LIGHTS_NEEDED
	_refresh_tree_progress()
	_set_hint("The fairy lights are now solid! WALK along the glowing spiral to the sack.")

func _build_progress_ui() -> void:
	progress_label = Label.new()
	progress_label.name = "TreeProgress"
	progress_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	progress_label.offset_top = 64.0
	progress_label.offset_bottom = 98.0
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_label.add_theme_font_size_override("font_size", 18)
	progress_label.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))
	progress_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.91))
	progress_label.add_theme_constant_override("shadow_offset_x", 2)
	progress_label.add_theme_constant_override("shadow_offset_y", 2)
	$Overlay.add_child(progress_label)
	_refresh_tree_progress()

func _refresh_tree_progress() -> void:
	if not is_instance_valid(progress_label):
		return
	if GameState.phase == GameState.Phase.DESCENT:
		progress_label.hide()
		return
	progress_label.text = "GIFT STEPS %d/3    FALLEN BAUBLES %d/2    LIGHTS: %s" % [
		gift_steps_placed, ornaments_placed, "UNROLLED" if climb_unlocked else ("UNROLLING" if lights_unrolling else "TANGLED")]

func _all_lower_steps_done() -> bool:
	return gift_steps_placed >= GIFTS_NEEDED and ornaments_placed >= ORNAMENTS_NEEDED

func try_install_decoration(socket: StaticBody3D, caller: Node) -> void:
	if GameState.phase != GameState.Phase.ASCENT or bool(socket.get("filled")):
		return
	var kind: StringName = socket.get("kind")
	if kind == &"lights_knot":
		if not _all_lower_steps_done():
			_set_hint("Put the missing gifts and baubles back first, then reach these tangled lights.")
			return
		socket.call("set_filled")
		_unroll_lights.call_deferred()
		return
	var item := caller.get("held_item") as Node3D
	if kind == &"gift":
		if not (item is GIFT):
			_set_hint("This gold step needs a GIFT. E: pick one up, then E: fit it here.")
			return
		var gift := item as GIFT
		gift.reparent(socket, false)
		gift.position = Vector3.ZERO
		gift.rotation = Vector3.ZERO
		gift.call("set_placed")
		gift.available = false  # Still solid; it is now part of the staircase.
		gift_steps_placed += 1
	else:
		if not (item is DECOR) or item.get("kind") != &"ornament":
			_set_hint("This missing step needs one of the TWO fallen Christmas baubles.")
			return
		var bauble := item as DECOR
		bauble.reparent(socket, false)
		bauble.position = Vector3.ZERO
		bauble.call("set_installed")  # The installed bauble is a solid, walkable platform.
		ornaments_placed += 1
	socket.call("set_filled")
	caller.set("held_item", null)
	caller.set("pickup_parent", null)
	caller.emit_signal("held_item_changed", null)
	_refresh_tree_progress()
	var sound := AudioStreamPlayer3D.new()
	sound.stream = PLACE_AUDIO
	sound.volume_db = -12.0
	terrain.add_child(sound)
	sound.global_position = socket.global_position
	sound.finished.connect(sound.queue_free)
	sound.play()
	if _all_lower_steps_done():
		_set_hint("The lower steps are complete! Climb the hanging baubles, then E: untangle the lights!")

func _build_preview() -> void:
	preview = MeshInstance3D.new()
	preview.name = "GiftPlacementPreview"
	var mesh := BoxMesh.new()
	preview.mesh = mesh
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview_valid_material = StandardMaterial3D.new()
	preview_valid_material.albedo_color = Color(0.42, 1.0, 0.62, 0.34)
	preview_valid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_valid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview_invalid_material = StandardMaterial3D.new()
	preview_invalid_material.albedo_color = Color(1.0, 0.27, 0.29, 0.28)
	preview_invalid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_invalid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview.hide()
	add_child(preview)

func _connect_targets() -> void:
	if is_instance_valid(sack):
		sack.connect("destroyed", _on_target_destroyed)
	if is_instance_valid(tree):
		tree.connect("destroyed", _on_target_destroyed)
	for gift in gifts:
		gift.connect("destroyed", _on_target_destroyed)

func _start_wind() -> void:
	if wind.stream == null:
		return
	if wind.stream is AudioStreamWAV:
		var loop := wind.stream.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length() * float(loop.mix_rate))
		wind.stream = loop
	if AudioServer.get_bus_index("SFX") != -1:
		wind.bus = &"SFX"
	wind.volume_db = -25.0
	wind.play()

func _physics_process(_delta: float) -> void:
	if leaving_for_slope or LevelManager.travel_busy:
		return
	if cinematic or not is_instance_valid(player):
		preview.hide()
		return
	if GameState.phase == GameState.Phase.ASCENT:
		_update_preview()
		_update_ascent_hint()
		_refresh_tree_progress()
	else:
		preview.hide()
		_update_descent_hint()
		if clear_complete and player.global_position.z >= 11.0 and absf(player.global_position.x) < 4.0:
			leaving_for_slope = true
			LevelManager.travel_between.call_deferred(3, LEVEL_03)

func _update_preview() -> void:
	var item := player.get("held_item") as Node3D
	if item == null or not (item is GIFT):
		preview.hide()
		return
	var gift := item as GIFT
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var viewpoint: Vector3 = camera.global_position
	var endpoint: Vector3 = viewpoint - camera.global_transform.basis.z * 3.5
	var ray := PhysicsRayQueryParameters3D.create(viewpoint, endpoint, 1, [player.get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	var goal: Vector3 = viewpoint + forward * 2.0
	if not hit.is_empty():
		goal = hit["position"] as Vector3
	var x: float = roundf(goal.x / GRID) * GRID
	var z: float = roundf(goal.z / GRID) * GRID
	var down := PhysicsRayQueryParameters3D.create(Vector3(x, 9.0, z), Vector3(x, -2.0, z), 1, [player.get_rid()])
	var surface: Dictionary = get_world_3d().direct_space_state.intersect_ray(down)
	var valid: bool = not surface.is_empty()
	var support: Object = null
	if valid:
		support = surface["collider"]
		var normal: Vector3 = surface["normal"]
		valid = normal.y > 0.90
	var ground_top: float = 0.0
	if valid:
		var contact: Vector3 = surface["position"]
		ground_top = contact.y
	preview_location = Vector3(x, ground_top + gift.box_height * 0.5 + 0.012, z)
	if valid:
		valid = _validate_placement(gift, support)
	preview_ok = valid
	var preview_mesh := preview.mesh as BoxMesh
	preview_mesh.size = Vector3(gift.box_width, gift.box_height, gift.box_depth)
	preview.global_position = preview_location
	preview.material_override = preview_valid_material if valid else preview_invalid_material
	preview.show()

func _validate_placement(gift: GIFT, support: Object) -> bool:
	var p: Vector3 = preview_location
	if absf(p.x) > 10.2 or p.z < BUILD_MIN_Z or p.z > BUILD_MAX_Z:
		return false
	if p.distance_to(player.global_position) > 4.0:
		return false
	if p.y + gift.box_height * 0.5 > 9.0:
		return false
	if Vector2(p.x - CHRISTMAS_TREE_X, p.z - CHRISTMAS_TREE_Z).length() > BUILD_RADIUS:
		return false
	if support is GIFT:
		var lower := support as GIFT
		if lower.is_destroyed or not lower.available:
			return false
		if gift.box_width > lower.box_width + 0.16:
			return false
		if absf(p.x - lower.global_position.x) > (lower.box_width - gift.box_width * 0.65) * 0.5:
			return false
		if absf(p.z - lower.global_position.z) > (lower.box_depth - gift.box_depth * 0.65) * 0.5:
			return false
	# Never place inside the player or interpenetrate existing gifts.
	if absf(p.x - player.global_position.x) < gift.box_width * 0.5 + 0.27 and absf(p.z - player.global_position.z) < gift.box_depth * 0.5 + 0.27 and p.y - gift.box_height * 0.5 < player.global_position.y + 1.05:
		return false
	for other in gifts:
		if other == gift or bool(other.get("is_destroyed")) or not bool(other.get("available")):
			continue
		var other_pos: Vector3 = other.global_position
		var other_w: float = float(other.get("box_width"))
		var other_h: float = float(other.get("box_height"))
		var other_d: float = float(other.get("box_depth"))
		if absf(p.x - other_pos.x) < (gift.box_width + other_w) * 0.5 - 0.035 and absf(p.z - other_pos.z) < (gift.box_depth + other_d) * 0.5 - 0.035:
			if absf(p.y - other_pos.y) < (gift.box_height + other_h) * 0.5 - 0.06:
				return false
	return true

## Called only by Player when Q is pressed; does not affect any other level.
func try_drop_carried(caller: Node3D) -> bool:
	var item := caller.get("held_item") as Node3D
	if item == null:
		return false
	if item is DECOR:
		if GameState.phase != GameState.Phase.ASCENT:
			return true
		var forward: Vector3 = -player.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var put: Vector3 = player.global_position + forward * 1.2
		if put.distance_to(_tree_position()) < 1.5:
			_set_hint("Move away from the trunk before dropping the decoration.")
			return true
		item.reparent(gifts_parent, true)
		item.global_position = Vector3(put.x, _snow_height(put.z) + 0.38, put.z)
		item.call("set_placed")
		caller.set("held_item", null)
		caller.set("pickup_parent", null)
		caller.emit_signal("held_item_changed", null)
		return true
	if not (item is GIFT):
		return false
	if GameState.phase != GameState.Phase.ASCENT:
		return true
	_update_preview()
	if not preview_ok:
		_set_hint("RED = blocked. Look at a flat surface; put larger gifts underneath.")
		return true
	item.reparent(gifts_parent, true)
	item.global_position = preview_location
	item.rotation = Vector3.ZERO
	item.call("set_placed")
	caller.set("held_item", null)
	caller.set("pickup_parent", null)
	caller.emit_signal("held_item_changed", null)
	preview.hide()
	var place_sound := AudioStreamPlayer3D.new()
	place_sound.stream = PLACE_AUDIO
	place_sound.unit_size = 3.0
	place_sound.volume_db = -13.0
	gifts_parent.add_child(place_sound)
	place_sound.global_position = preview_location
	place_sound.finished.connect(place_sound.queue_free)
	place_sound.play()
	_refresh_tree_progress()
	return true

func _update_ascent_hint() -> void:
	var held := player.get("held_item") as Node3D
	if held is GIFT:
		_set_hint("E: place the gift in a GOLD step outline. Q: drop the gift elsewhere.")
		return
	if held is DECOR:
		_set_hint("E: replace a fallen bauble on the next missing step. Q: put it down.")
		return
	var target: Object = _looked_at()
	if target is GIFT:
		_set_hint("E: lift a gift overhead. THREE gifts make the bottom steps.")
	elif target is DECOR:
		_set_hint("E: pick up one of the TWO fallen baubles to repair the staircase.")
	elif target is SOCKET:
		var kind: StringName = target.get("kind")
		if kind == &"lights_knot":
			_set_hint("E: UNROLL THE TANGLED LIGHTS! Their cable becomes the path to the top.")
		elif kind == &"gift":
			_set_hint("Missing GIFT step. Carry a gift and press E here.")
		else:
			_set_hint("Missing BAUBLE step. Carry a fallen ornament and press E here.")
	elif target == sack:
		_set_hint("E: open the sack and discover your reflection.")
	elif climb_unlocked:
		_set_hint("FOLLOW THE GLOWING LIGHTS upward to Santa's sack!")
	elif _all_lower_steps_done():
		_set_hint("Climb the hanging baubles to the TANGLED LIGHTS, then press E to unroll them.")
	else:
		_set_hint("Build the first steps from THREE gifts and TWO fallen baubles. The other ornaments are already hung!")

func _update_descent_hint() -> void:
	if clear_complete:
		_set_hint(tr("The summit is silent. Return downhill along the center of the trail."))
		return
	var target: Object = _looked_at()
	if target == sack and not bool(sack.get("thrown")):
		_set_hint("E: throw Santa's sack into the abyss")
	elif target is GIFT:
		_set_hint("LEFT CLICK: smash the present")
	elif target == tree:
		var punches: int = int(tree.get("punches"))
		_set_hint("LEFT CLICK: CHOP THE TREE WITH YOUR FISTS! %d/7 punches" % punches)
	else:
		_set_hint("MAKE SHIT CHRISTMAS — punch the GIANT TREE until it falls. Destroy the presents; E to throw the sack.")

func _looked_at() -> Object:
	var cast := player.get_node("Head/Camera3D/InteractionRay") as RayCast3D
	cast.force_raycast_update()
	return cast.get_collider() if cast.is_colliding() else null

func _set_hint(message: String) -> void:
	if hint.text != message:
		hint.text = message

func begin_revelation() -> void:
	if cinematic or reveal_done or GameState.phase != GameState.Phase.ASCENT:
		return
	cinematic = true
	preview.hide()
	player.call("set_controls_enabled", false)
	_set_hint("")
	# Look toward the silver ornament resting on the sack.
	var look_to: Vector3 = sack.global_position + Vector3(0.25, 1.00, 0.1) - camera.global_position
	var yaw: float = atan2(-look_to.x, -look_to.z)
	var horizontal: float = Vector2(look_to.x, look_to.z).length()
	var pitch: float = atan2(look_to.y, horizontal)
	var current: float = player.rotation.y
	var aim := create_tween().set_parallel(true)
	aim.tween_property(player, "rotation:y", current + angle_difference(current, yaw), 0.64).set_trans(Tween.TRANS_SINE)
	aim.tween_property(head, "rotation:x", clampf(pitch, -1.25, 1.25), 0.64).set_trans(Tween.TRANS_SINE)
	await aim.finished
	await get_tree().create_timer(0.48, false).timeout
	reveal.modulate.a = 0.0
	reveal.show()
	var appear := create_tween()
	appear.tween_property(reveal, "modulate:a", 1.0, 1.1)
	await appear.finished
	await get_tree().create_timer(2.5, false).timeout
	fade.color = Color(0, 0, 0, 0)
	fade.show()
	var fadeout := create_tween()
	fadeout.tween_property(fade, "color:a", 1.0, 0.72)
	await fadeout.finished
	reveal.hide()
	GameState.begin_descent()
	GameState.current_level = 4
	reveal_done = true
	_set_descent_ui()
	await get_tree().create_timer(0.34, false).timeout
	var fadein := create_tween()
	fadein.tween_property(fade, "color:a", 0.0, 0.90)
	await fadein.finished
	fade.hide()
	player.call("set_controls_enabled", true)
	cinematic = false

func _set_descent_ui() -> void:
	objective.text = "MAKE SHIT CHRISTMAS"
	objective.add_theme_color_override("font_color", Color(1.0, 0.19, 0.23))
	_set_hint("The truth is out. E: throw the sack; LEFT CLICK: chop the tree and smash gifts.")
	_refresh_tree_progress()
	# Old gifts stay wherever the player stacked them; no reset at phase switch.
	for gift in gifts:
		gift.call("_refresh_marker")

func _on_target_destroyed(_id: StringName) -> void:
	if _id == &"summit_pine":
		_set_route_enabled(false)
	_settle_floating_gifts()
	if not bool(GameState.destroyed_objects.get(&"summit_sack", false)):
		return
	if not bool(GameState.destroyed_objects.get(&"summit_pine", false)):
		return
	for gift in gifts:
		if not bool(gift.get("is_destroyed")):
			return
	clear_complete = true
	_update_descent_hint()

func _settle_floating_gifts() -> void:
	# If supporting gifts are destroyed, upper gifts settle instead of levitating.
	var space := get_world_3d().direct_space_state
	for gift in gifts:
		if bool(gift.get("is_destroyed")) or not bool(gift.get("available")):
			continue
		var position: Vector3 = gift.global_position
		var gift_height: float = float(gift.get("box_height"))
		var lower_start := position - Vector3.UP * (gift_height * 0.5 + 0.05)
		var lower_end := Vector3(position.x, -2.0, position.z)
		var query := PhysicsRayQueryParameters3D.create(lower_start, lower_end, 1, [(gift as CollisionObject3D).get_rid(), player.get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var top: Vector3 = hit["position"]
		var desired_y: float = top.y + gift_height * 0.5 + 0.012
		if position.y > desired_y + 0.07:
			create_tween().tween_property(gift, "global_position:y", desired_y, 0.28)
