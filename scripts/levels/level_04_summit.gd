extends Node3D
## Level 04: fully decorated giant Christmas tree, with a solid illuminated spiral from the snow to its tip.
## Can be tested independently with F6 or reached from the Level 3 slope.

const GIFT = preload("res://scripts/components/summit_gift.gd")
const PUNCH_TREE = preload("res://scripts/components/summit_punch_tree.gd")
const SACK = preload("res://scripts/levels/summit_sack.gd")
const SNOW_PINE = preload("res://scenes/art/level_01/snow_pine.tscn")
const RETRO_FX = preload("res://scenes/components/retro_effects.tscn")
const TRUNK_WEAR_SHADER = preload("res://shaders/summit_tree_wear.gdshader")
const LEVEL_03 := "res://scenes/levels/level_03/level_03_chase.tscn"
const TAKEOVER = preload("res://scripts/levels/summit_elf_takeover.gd")
const ENTRY_TORCH = preload("res://scripts/components/level03_torch.gd")
const CALM_CHRISTMAS_TRACK = preload("res://assets/audio/music/level04_navidad_en_paz.ogg")
const VILLAIN_TITLE_IMAGE = preload("res://assets/ui/make_shit_christmas.png")
const VILLAIN_TITLE_LAUGH: AudioStream = preload("res://assets/audio/boss/elf_evil_laugh.wav")
const AUDIO_SETTINGS_PATH := "user://makeshift_menu.cfg"
const SUMMIT_NIGHT_PANORAMA_PATH := "res://assets/textures/skyboxes/level04_night_panorama.png"

# Long, walkable snowy hillside, not a vertical cliff.
const SLOPE_START_Z: float = 2.50
const SLOPE_END_Z: float = -18.0
const SUMMIT_HEIGHT: float = 2.15
const CHRISTMAS_TREE_X: float = 0.0
const CHRISTMAS_TREE_Z: float = -12.0
const CHRISTMAS_TREE_SCALE: float = 6.65  # ~20 metres high, using our existing pine mesh.
const TREE_HEIGHT: float = 20.25

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Head/Camera3D
@onready var head: Node3D = $Player/Head
@onready var objective: Label = $Player/HUD/Objective
@onready var hint: Label = $Overlay/Hint
@onready var fade: ColorRect = $Overlay/Fade
@onready var terrain: Node3D = $Terrain
@onready var gifts_parent: Node3D = $Gifts
@onready var wind: AudioStreamPlayer = $Wind

var gifts: Array[Node3D] = []
var climb_segments: Array[StaticBody3D] = []
var climb_root: Node3D
var route_surface_collision: StaticBody3D
var light_path_centers: Array[Vector3] = []
var tree_decorations: Node3D
var tree_collapse_started: bool = false
var tree_trunk_mesh: MeshInstance3D
var tree_trunk_wear_material: ShaderMaterial
var bark_chip_pool: Array[MeshInstance3D] = []
var tree_damage_facing_angle: float = 0.0
var sack: SACK
var tree: StaticBody3D
var cinematic: bool = false
var reveal_done: bool = false
var clear_complete: bool = false
var leaving_for_slope: bool = false
var arrival_gate: StaticBody3D
var arrival_gate_closed_y: float = 1.25
var gate_arrival_animated: bool = false
var summit_music: AudioStreamPlayer
var summit_music_fade: Tween
var _last_safe_ground: Vector3 = Vector3(0.0, 0.12, 8.0)
var opening_dialogue_active: bool = false
var opening_dialogue_panel: PanelContainer
var opening_dialogue_label: Label
var opening_dialogue_speaker: Label
var opening_dialogue_tween: Tween
var villain_title: TextureRect
var villain_title_backdrop: ColorRect

func _ready() -> void:
	GameState.current_level = 4
	GameState.skin_color = &"villain" if GameState.controlled_elf == &"villain" else &"green"
	# No placing gifts or decorations: the Christmas tree is already finished.
	# Keep the normal pickup/drop system from the rest of the game intact.
	player.set("placement_delegate", null)
	player.jump_velocity = 5.15
	player.floor_snap_length = 0.30
	var interaction_ray := player.get_node_or_null("Head/Camera3D/InteractionRay") as RayCast3D
	if interaction_ray != null:
		interaction_ray.target_position = Vector3(0, 0, -3.2)
	_create_environment()
	_build_landscape()
	_build_passage_from_level03()
	_build_world_guards()
	_build_tree()
	_build_sack()
	_spawn_gifts()
	_build_climb_route()
	_spawn_decorations()
	_bind_tree_decorations()
	_connect_targets()
	if get_tree().get_first_node_in_group("makeshift_retro_fx") == null:
		add_child(RETRO_FX.instantiate())
	_build_villain_title_card()
	_build_opening_dialogue_panel()
	fade.hide()
	hint.hide()
	objective.hide()
	if GameState.phase == GameState.Phase.DESCENT:
		reveal_done = true
		_set_descent_ui()
		GameState.start_villain_music()
	else:
		# No mostrar el rótulo MAKE/SHIFT CHRISTMAS al entrar al nivel.
		objective.text = ""
		_set_hint("")
		_show_intro_dialogue()
	_start_wind()
	_start_summit_music()

func get_travel_player() -> Node3D:
	return player

func get_travel_items() -> Node3D:
	return gifts_parent

func prepare_travel_arrival() -> void:
	leaving_for_slope = false
	player.global_position = Vector3(0, 0.16, 8.5)
	_last_safe_ground = player.global_position
	player.rotation.y = 0.0
	head.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	# The gate is behind the player's start, matching the exit from level 3.
	if GameState.phase == GameState.Phase.ASCENT and is_instance_valid(arrival_gate):
		arrival_gate.position.y = arrival_gate_closed_y
		gate_arrival_animated = true
		_start_summit_music()
	else:
		_stop_summit_music(true)

func travel_failed() -> void:
	leaving_for_slope = false


## Reintenta el ascenso desde la entrada sin reconstruir ni recargar el nivel.
func retry_after_fall() -> void:
	if not is_instance_valid(player):
		return
	var start_position := Vector3(0.0, 0.16, 8.5)
	_last_safe_ground = start_position
	player.call("revive_from_fall", start_position, 0.0, 0.0)
	if is_instance_valid(camera):
		camera.make_current()

func _create_environment() -> void:
	# Load the panorama at runtime, with a raw-image fallback so a missing import
	# cache cannot silently leave the level with a flat-color background.
	var panorama_texture := load(SUMMIT_NIGHT_PANORAMA_PATH) as Texture2D
	if panorama_texture == null:
		var panorama_image := Image.new()
		if panorama_image.load(SUMMIT_NIGHT_PANORAMA_PATH) == OK:
			panorama_texture = ImageTexture.create_from_image(panorama_image)
	if panorama_texture == null:
		push_error("Level 4 skybox could not load: " + SUMMIT_NIGHT_PANORAMA_PATH)
		return

	var environment_node := WorldEnvironment.new()
	environment_node.name = "ColdSummitEnvironment"
	var environment := Environment.new()
	var night_sky := Sky.new()
	var night_panorama := PanoramaSkyMaterial.new()
	night_panorama.panorama = panorama_texture
	night_sky.sky_material = night_panorama
	environment.background_mode = Environment.BG_SKY
	environment.sky = night_sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.46, 0.60, 0.82)
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.28, 0.40, 0.58)
	environment.fog_density = 0.0022
	environment_node.environment = environment
	add_child(environment_node)
	# Assign it directly to the active camera too. This takes priority if another
	# persistent WorldEnvironment from a previous level is still in the scene tree.
	camera.environment = environment
	# Visible fallback dome: the panorama remains visible even if a different
	# WorldEnvironment is installed by the level manager or a persistent effect.
	var sky_dome := MeshInstance3D.new()
	sky_dome.name = "Level04PanoramaDome"
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 360.0
	dome_mesh.height = 720.0
	dome_mesh.radial_segments = 64
	dome_mesh.rings = 32
	sky_dome.mesh = dome_mesh
	var dome_material := StandardMaterial3D.new()
	dome_material.albedo_texture = panorama_texture
	dome_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dome_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	dome_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dome_material.render_priority = -10
	# BaseMaterial3D has no FOG_MODE_DISABLED member; keep the unshaded dome fog-independent via its sky rendering setup.
	sky_dome.material_override = dome_material
	sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_dome.position = Vector3.ZERO
	add_child(sky_dome)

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

# Scenic backdrop only: no bodies, no collisions and no cone-shaped mountains.
func _scenery_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	tool.set_color(tint)
	tool.add_vertex(a)
	tool.set_color(tint)
	tool.add_vertex(b)
	tool.set_color(tint)
	tool.add_vertex(c)


func _ridge_top(x: float, base_y: float, rise: float, roughness: float, phase: float) -> float:
	# Several long waves form broad and irregular ranges, not identical spikes.
	var long_wave: float = sin(x * 0.045 + phase) * 0.54
	var medium_wave: float = sin(x * 0.093 + phase * 1.63) * 0.27
	var rough_wave: float = cos(x * 0.173 + phase * 0.47) * 0.19
	var high_peak: float = pow(maxf(0.0, sin(x * 0.064 + phase * 1.31)), 3.0) * 0.38
	return base_y + rise + roughness * (long_wave + medium_wave + rough_wave + high_peak)


func _build_ridge(name: String, z: float, base_y: float, rise: float, roughness: float, phase: float, is_far: bool) -> void:
	# A continuous jagged silhouette with faceted rock and irregular snow coverage.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_a := Color(0.28, 0.38, 0.53) if is_far else Color(0.23, 0.34, 0.49)
	var rock_b := Color(0.33, 0.44, 0.60) if is_far else Color(0.30, 0.41, 0.57)
	var rock_c := Color(0.24, 0.34, 0.49) if is_far else Color(0.20, 0.30, 0.45)
	var snow_a := Color(0.70, 0.79, 0.91) if is_far else Color(0.71, 0.81, 0.93)
	var snow_b := Color(0.59, 0.72, 0.86) if is_far else Color(0.62, 0.74, 0.89)
	var steps: int = 72
	var x_min: float = -180.0
	var step: float = 5.0
	for i in range(steps):
		var x0: float = x_min + float(i) * step
		var x1: float = x0 + step
		var y0: float = _ridge_top(x0, base_y, rise, roughness, phase)
		var y1: float = _ridge_top(x1, base_y, rise, roughness, phase)
		# Gentle changes in depth create a faceted, layered shape.
		var top0 := Vector3(x0, y0, z + sin(x0 * 0.027 + phase) * 2.2)
		var top1 := Vector3(x1, y1, z + sin(x1 * 0.027 + phase) * 2.2)
		var snow0: float = 0.77 + sin(x0 * 0.065 + phase) * 0.105
		var snow1: float = 0.77 + sin(x1 * 0.065 + phase) * 0.105
		var mid0 := Vector3(x0, lerpf(base_y, y0, snow0), z - 1.5)
		var mid1 := Vector3(x1, lerpf(base_y, y1, snow1), z - 1.5)
		var low0 := Vector3(x0, base_y, z - 5.0)
		var low1 := Vector3(x1, base_y, z - 5.0)
		# Broken color facets (no horizontal snow stripe across every peak).
		_scenery_triangle(tool, low0, mid0, mid1, rock_a if i % 3 == 0 else rock_b)
		_scenery_triangle(tool, low0, mid1, low1, rock_c if i % 4 == 0 else rock_a)
		_scenery_triangle(tool, mid0, top0, top1, snow_a if i % 3 != 1 else snow_b)
		_scenery_triangle(tool, mid0, top1, mid1, snow_b if i % 4 == 2 else snow_a)
	var ridge := MeshInstance3D.new()
	ridge.name = name
	ridge.mesh = tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	ridge.material_override = material
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(ridge)


func _valley_height(x: float, z: float) -> float:
	return -19.0 + 1.9 * sin(x * 0.043 + z * 0.021) + 1.3 * cos(x * 0.087 - z * 0.035)


func _build_valley() -> void:
	# Terrain far below the cliff makes the view read as an actual valley.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(12):
		var z0: float = 25.0 + float(row) * 12.0
		var z1: float = z0 + 12.0
		for col in range(20):
			var x0: float = -150.0 + float(col) * 15.0
			var x1: float = x0 + 15.0
			var a := Vector3(x0, _valley_height(x0, z0), z0)
			var b := Vector3(x1, _valley_height(x1, z0), z0)
			var c := Vector3(x0, _valley_height(x0, z1), z1)
			var d := Vector3(x1, _valley_height(x1, z1), z1)
			var tint := Color(0.24, 0.34, 0.46) if (col + row) % 3 == 0 else Color(0.28, 0.39, 0.51)
			_scenery_triangle(tool, a, b, d, tint)
			_scenery_triangle(tool, a, d, c, Color(0.31, 0.42, 0.54) if (col + row) % 4 == 0 else tint)
	var land := MeshInstance3D.new()
	land.name = "FarBelowCliffValley"
	land.mesh = tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	land.material_override = material
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(land)


func _cloud(label: String, at: Vector3, size: Vector3) -> void:
	# Low, flattened translucent shapes rather than a chain of opaque spheres.
	var root := Node3D.new()
	root.name = label
	root.position = at
	terrain.add_child(root)
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(0.84, 0.90, 0.97, 0.22)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloud_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for i in range(3):
		var puff := MeshInstance3D.new()
		puff.name = "ThinCloudPart%02d" % i
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 10
		mesh.rings = 4
		puff.mesh = mesh
		puff.material_override = cloud_mat
		puff.position = Vector3((float(i) - 1.0) * size.x * 0.50, 0.19 * sin(float(i) * 1.9), float(i % 2) * 0.55)
		puff.scale = Vector3(size.x * (0.50 + float(i % 2) * 0.14), size.y, size.z)
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puff)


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


func _edge_pine(label: String, at: Vector3, size: float, yaw_degrees: float = 0.0) -> void:
	var pine := SNOW_PINE.instantiate() as Node3D
	pine.name = label
	pine.position = at
	pine.scale = Vector3.ONE * size
	pine.rotation_degrees.y = yaw_degrees
	terrain.add_child(pine)


func _build_edge_forest_screen() -> void:
	# Dense perimeter pines and snow masses hide the square platform feeling.
	# They stay outside the main route so the player can still climb clearly.
	var idx: int = 0
	# West and east sides.
	for side in [-1, 1]:
		var sx: float = float(side)
		for i in range(11):
			var z: float = 17.0 - float(i) * 5.1
			var x_outer: float = sx * (17.0 + float(i % 2) * 1.4)
			var x_inner: float = sx * (14.6 + float((i + 1) % 2) * 0.9)
			var y_outer: float = _terrain_snow_height(x_outer, z) - 0.10
			var y_inner: float = _terrain_snow_height(x_inner, z) - 0.10
			_edge_pine("EdgePine_%02d" % idx, Vector3(x_outer, y_outer, z), 1.95 + float(i % 3) * 0.22, 10.0 * sx)
			idx += 1
			if z < 13.5 and z > -34.0:
				_edge_pine("EdgePine_%02d" % idx, Vector3(x_inner, y_inner, z - 1.2), 1.55 + float((i + 1) % 3) * 0.18, -6.0 * sx)
				idx += 1
	# Northern rim near the tree top, with a central opening so the spiral remains readable.
	for i in range(9):
		var x: float = -17.0 + float(i) * 4.2
		if absf(x) < 5.2:
			continue
		var z_north: float = -36.8 - float(i % 2) * 1.0
		_edge_pine("NorthEdgePine_%02d" % i, Vector3(x, _terrain_snow_height(x, z_north) - 0.10, z_north), 1.85 + float(i % 3) * 0.16, 0.0)
	# Southern edge around the gate, leaving the doorway visible but framing it with trees.
	for i in range(8):
		var side: float = -1.0 if i < 4 else 1.0
		var local: int = i if i < 4 else i - 4
		var x_south: float = side * (8.8 + float(local) * 2.35)
		var z_south: float = 18.2 + float(local % 2) * 0.9
		_edge_pine("SouthEdgePine_%02d" % i, Vector3(x_south, _terrain_snow_height(x_south, z_south) - 0.10, z_south), 1.75 + float(local % 3) * 0.17, -8.0 * side)
	# Snow cover masses just beyond the visible rim soften the remaining hard silhouettes.
	for i in range(10):
		var x_bank: float = -18.8 + float(i) * 4.2
		_snow_patch("EdgeSnowBankNorth_%02d" % i,
			Vector3(x_bank, _terrain_snow_height(clampf(x_bank, -18.0, 18.0), -37.6) + 0.38, -38.4 - float(i % 2) * 0.7),
			Vector3(2.2 + float(i % 3) * 0.35, 0.58, 1.7), Color(0.88, 0.94, 1.0))
	for i in range(8):
		var z_bank: float = 13.5 - float(i) * 7.0
		for side in [-1, 1]:
			var x_side: float = float(side) * (18.7 + float(i % 2) * 0.6)
			_snow_patch("EdgeSnowBankSide_%02d_%d" % [i, side],
				Vector3(x_side, _terrain_snow_height(float(side) * 18.0, z_bank) + 0.42, z_bank),
				Vector3(1.55, 0.62, 2.4 + float(i % 3) * 0.40), Color(0.86, 0.93, 0.99))

# Rounded-off terrain around the playable slope. The three original floor boxes
# remain as reliable collision supports, but their hard rectangular meshes are hidden.
# This mesh forms the continuous snow surface, with naturally irregular cliffs.
func _terrain_snow_height(x: float, z: float) -> float:
	var side: float = clampf((absf(x) - 10.0) / 11.0, 0.0, 1.0)
	var edge: float = maxf(clampf((-z - 37.0) / 8.0, 0.0, 1.0), clampf((z - 16.0) / 8.0, 0.0, 1.0))
	var side_rise: float = side * side * (3.2 + 0.48 * sin(z * 0.19 + x * 0.13))
	return _snow_height(z) + 0.085 + side_rise + edge * edge * 1.75


func _snow_edge_point(col: int, row: int, cols: int, rows: int) -> Vector3:
	var fraction_x: float = float(col) / float(cols)
	var fraction_z: float = float(row) / float(rows)
	var nominal_z: float = lerpf(-45.0, 24.0, fraction_z)
	var half_width: float = 22.0 + 1.15 * sin(nominal_z * 0.115) + 0.57 * cos(nominal_z * 0.23)
	var x: float = lerpf(-half_width, half_width, fraction_x)
	var north: float = -45.0 + 1.4 * sin(x * 0.11) + 0.6 * cos(x * 0.29)
	var south: float = 24.0 + 1.5 * sin(x * 0.13 + 1.0) + 0.5 * cos(x * 0.27)
	var z: float = lerpf(north, south, fraction_z)
	return Vector3(x, _terrain_snow_height(x, z), z)


func _build_integrated_snowfield() -> void:
	# One slightly uneven surface hides the box outlines seen from the tree top.
	var rows: int = 34
	var cols: int = 30
	var grid: Array = []
	for row in range(rows + 1):
		var points: Array[Vector3] = []
		for col in range(cols + 1):
			points.append(_snow_edge_point(col, row, cols, rows))
		grid.append(points)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pale := Color(0.83, 0.90, 0.97)
	var bright := Color(0.88, 0.94, 1.0)
	for row in range(rows):
		for col in range(cols):
			var a: Vector3 = grid[row][col]
			var b: Vector3 = grid[row + 1][col]
			var c: Vector3 = grid[row][col + 1]
			var d: Vector3 = grid[row + 1][col + 1]
			var shade: Color = pale if (row + col) % 4 == 0 else bright
			_scenery_triangle(surface, a, b, c, shade)
			_scenery_triangle(surface, c, b, d, shade)
	surface.generate_normals()
	var mesh: ArrayMesh = surface.commit()
	if mesh == null:
		return
	var snow_body := StaticBody3D.new()
	snow_body.name = "ContinuousSnowyGround"
	terrain.add_child(snow_body)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.name = "UnevenSnowSurface"
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.98
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	visual.material_override = mat
	snow_body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.name = "SnowyGroundCollision"
	collision.shape = mesh.create_trimesh_shape()
	snow_body.add_child(collision)

	# Dark sloping rock below the irregular snow border: no straight floating square.
	var cliff := SurfaceTool.new()
	cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_a := Color(0.22, 0.31, 0.43)
	var rock_b := Color(0.30, 0.40, 0.53)
	for side in [-1, 1]:
		var col: int = 0 if side == -1 else cols
		for row in range(rows):
			var top0: Vector3 = grid[row][col]
			var top1: Vector3 = grid[row + 1][col]
			var low0 := Vector3(top0.x + float(side) * 3.5, -16.0 + 0.55 * sin(float(row)), top0.z)
			var low1 := Vector3(top1.x + float(side) * 3.5, -16.0 + 0.55 * sin(float(row + 1)), top1.z)
			_scenery_triangle(cliff, top0, low1, low0, rock_a if row % 2 == 0 else rock_b)
			_scenery_triangle(cliff, top0, top1, low1, rock_b if row % 2 == 0 else rock_a)
	for row in [0, rows]:
		for col in range(cols):
			var top0: Vector3 = grid[row][col]
			var top1: Vector3 = grid[row][col + 1]
			var low0 := Vector3(top0.x, -16.0, top0.z + (-4.0 if row == 0 else 4.0))
			var low1 := Vector3(top1.x, -16.0, top1.z + (-4.0 if row == 0 else 4.0))
			_scenery_triangle(cliff, top0, low1, low0, rock_a)
			_scenery_triangle(cliff, top0, top1, low1, rock_b)
	var edge_visual := MeshInstance3D.new()
	edge_visual.name = "IrregularRockSides"
	edge_visual.mesh = cliff.commit()
	var edge_mat := StandardMaterial3D.new()
	edge_mat.vertex_color_use_as_albedo = true
	edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge_mat.roughness = 0.98
	edge_visual.material_override = edge_mat
	terrain.add_child(edge_visual)


func _collision_wall(label: String, center: Vector3, dimensions: Vector3) -> void:
	# Invisible backup collider paired with visible rocks or the natural raised snow.
	var wall := StaticBody3D.new()
	wall.name = label
	wall.position = center
	terrain.add_child(wall)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	wall.add_child(collision)


func _gate_rock_wing(side: int) -> void:
	# Snow-topped mountain wall grows directly out of both sides of the doorway.
	# It visually covers the full physical block so the gate cannot be walked around.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_dark := Color(0.25, 0.34, 0.45)
	var rock_light := Color(0.36, 0.44, 0.56)
	var frost := Color(0.79, 0.87, 0.96)
	var steps: int = 16
	for i in range(steps):
		var u0: float = float(i) / float(steps)
		var u1: float = float(i + 1) / float(steps)
		var x0: float = float(side) * lerpf(2.65, 24.0, u0)
		var x1: float = float(side) * lerpf(2.65, 24.0, u1)
		var y0: float = 4.3 + 0.6 * sin(float(i) * 1.23 + float(side)) + u0 * 1.0
		var y1: float = 4.3 + 0.6 * sin(float(i + 1) * 1.23 + float(side)) + u1 * 1.0
		var near0 := Vector3(x0, 0.0, 10.15)
		var near1 := Vector3(x1, 0.0, 10.15)
		var top0 := Vector3(x0, y0, 10.8 + 0.25 * sin(float(i) * 0.93))
		var top1 := Vector3(x1, y1, 10.8 + 0.25 * sin(float(i + 1) * 0.93))
		var back0 := Vector3(x0, y0 - 0.45, 14.8)
		var back1 := Vector3(x1, y1 - 0.45, 14.8)
		_scenery_triangle(tool, near0, top0, top1, rock_dark)
		_scenery_triangle(tool, near0, top1, near1, rock_light)
		_scenery_triangle(tool, top0, back0, back1, frost)
		_scenery_triangle(tool, top0, back1, top1, frost)
	var visual := MeshInstance3D.new()
	visual.name = "WestGateCliff" if side < 0 else "EastGateCliff"
	visual.mesh = tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.98
	visual.material_override = material
	terrain.add_child(visual)
	var outer_x: float = float(side) * 13.5
	_collision_wall("GateSideBlockWest" if side < 0 else "GateSideBlockEast", Vector3(outer_x, 7.0, 11.6), Vector3(22.3, 18.0, 2.6))


func _build_world_guards() -> void:
	# A continuous four-sided safety ring: the corners overlap, so there is no
	# diagonal gap to slip through when the player runs or jumps at the edge.
	_collision_wall("WestWorldLimit", Vector3(-23.0, 10.0, -10.0), Vector3(2.0, 80.0, 84.0))
	_collision_wall("EastWorldLimit", Vector3(23.0, 10.0, -10.0), Vector3(2.0, 80.0, 84.0))
	_collision_wall("NorthWorldLimit", Vector3(0.0, 10.0, -46.0), Vector3(50.0, 80.0, 2.0))
	_collision_wall("SouthWorldLimit", Vector3(0.0, 10.0, 25.0), Vector3(50.0, 80.0, 2.0))
	# Hidden catch floor underneath the whole map. The player is reset before
	# reaching it during normal play; it prevents an endless fall if anything
	# bypasses the perimeter colliders during a physics hiccup.
	var catch_floor := StaticBody3D.new()
	catch_floor.name = "InvisibleFallCatchFloor"
	catch_floor.position = Vector3(0.0, -3.0, -10.0)
	terrain.add_child(catch_floor)
	var catch_collision := CollisionShape3D.new()
	var catch_shape := BoxShape3D.new()
	catch_shape.size = Vector3(120.0, 1.0, 150.0)
	catch_collision.shape = catch_shape
	catch_floor.add_child(catch_collision)
	# The rock side-wings only block the gate when entering from Level 3.
	# The reverse journey with the villain still needs its open exit.
	if GameState.phase == GameState.Phase.ASCENT:
		_gate_rock_wing(-1)
		_gate_rock_wing(1)


func _ensure_safe_ground() -> void:
	if not is_instance_valid(player) or cinematic:
		return
	var p: Vector3 = player.global_position
	var outside_perimeter: bool = absf(p.x) > 24.0 or p.z < -47.0 or p.z > 26.0
	# Snow is at y=0 or higher. Reset shortly after the feet leave the platform,
	# not after several seconds of falling into the void.
	if p.y < -0.55 or outside_perimeter:
		player.velocity = Vector3.ZERO
		player.global_position = _last_safe_ground + Vector3.UP * 0.22
		return
	# Save a nearby checkpoint across the full snowy platform, not only the
	# narrow central path. If the player slips off any side, return to solid snow.
	if player.is_on_floor() and p.y > -0.15 and p.y < 4.0 and absf(p.x) < 21.5 and p.z > -44.0 and p.z < 23.0:
		_last_safe_ground = p


func _build_landscape() -> void:
	# The old rectangular high ledge and its sheer wall are deliberately gone.
	var snow_base := _box("SnowAtBase", Vector3(0, -0.75, 13.35), Vector3(27, 1.5, 21.7), Color(0.79, 0.87, 0.96))
	(snow_base.get_node("VisualMesh") as MeshInstance3D).hide()
	var run: float = SLOPE_START_Z - SLOPE_END_Z
	var rise: float = SUMMIT_HEIGHT
	var hillside := _box("LongSnowyHillside", Vector3(0, rise * 0.5 - 0.75, (SLOPE_START_Z + SLOPE_END_Z) * 0.5),
		Vector3(27, 1.5, sqrt(run * run + rise * rise)), Color(0.86, 0.92, 0.99))
	hillside.rotation.x = atan2(rise, run)
	(hillside.get_node("VisualMesh") as MeshInstance3D).hide()
	var snow_summit := _box("SummitSnowfield", Vector3(0, SUMMIT_HEIGHT - 0.75, -27.50),
		Vector3(27, 1.5, 19.0), Color(0.86, 0.93, 0.99))
	(snow_summit.get_node("VisualMesh") as MeshInstance3D).hide()
	_build_integrated_snowfield()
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
	# The distant valley/ridges used to be standalone vertical sheets. From the top of
	# the tree those sheets looked like floating walls and exposed hard edges. The
	# 360° panorama now provides the entire far landscape without geometric seams.
	# Keep the real nearby perimeter pines, snow and collision walls unchanged.
	# Regular nearby pines still frame the climb without obstructing the Christmas tree.
	for i in range(10):
		var xx: float = -11.7 if i % 2 == 0 else 11.8
		var zz: float = -23.0 + float(i / 2) * 5.2
		var pine := SNOW_PINE.instantiate() as Node3D
		pine.name = "DistantPine_%02d" % i
		pine.position = Vector3(xx, _snow_height(zz) - 0.06, zz)
		pine.scale = Vector3.ONE * (1.55 + float(i % 3) * 0.23)
		terrain.add_child(pine)
	_build_edge_forest_screen()

# Same wooden portcullis and torches as the end of Level 3.
# The player emerges on the snowy mountain side: the arch is BEHIND the spawn,
# while the continuous hillside and giant tree are ahead.
func _passage_piece(parent: Node3D, label: String, center: Vector3, size: Vector3, color: Color) -> void:
	var piece := MeshInstance3D.new()
	piece.name = label
	var shape := BoxMesh.new()
	shape.size = size
	piece.mesh = shape
	piece.material_override = _material(color)
	piece.position = center
	parent.add_child(piece)

func _build_passage_from_level03() -> void:
	if GameState.phase != GameState.Phase.ASCENT:
		return
	var origin := Node3D.new()
	origin.name = "Level03GateArrival"
	origin.position = Vector3(0, 0, 11.6)
	# This arch is 3.1m behind the arrival point, just as in level 3.
	# Both levels keep the path centered and pointing toward negative Z.
	terrain.add_child(origin)
	var dark_wood := Color(0.23, 0.14, 0.11)
	var pine := Color(0.38, 0.22, 0.15)
	var iron := Color(0.10, 0.11, 0.12)
	var frost := Color(0.86, 0.94, 1.0)
	for side in [-1, 1]:
		var x := float(side) * 2.69
		_box("ExitGatePost", Vector3(x, 1.63, 0), Vector3(0.46, 3.24, 0.7), dark_wood, true, origin)
		_passage_piece(origin, "LiftGuide", Vector3(float(side) * 2.44, 2.93, -0.31), Vector3(0.12, 5.85, 0.19), iron)
		var torch := ENTRY_TORCH.new()
		torch.name = "GateTorch"
		torch.position = Vector3(x, 3.18, -0.40)
		origin.add_child(torch)
	_passage_piece(origin, "GateLintel", Vector3(0, 3.20, 0), Vector3(5.8, 0.30, 0.75), dark_wood)
	_passage_piece(origin, "FrostedLintel", Vector3(0, 3.23, -0.42), Vector3(2.4, 0.10, 0.17), frost)
	# Reinforced vertical slab, closed because it has just slammed down behind us.
	arrival_gate = StaticBody3D.new()
	arrival_gate.name = "Level03ClosedPortcullis"
	arrival_gate.position = Vector3(0, arrival_gate_closed_y, 0)
	origin.add_child(arrival_gate)
	var collision := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(5.25, 2.52, 0.45)
	collision.shape = box_shape
	arrival_gate.add_child(collision)
	# A full wooden backing panel sits behind the slats, so tiny seams cannot
	# reveal the sky or the scenery through the closed gate.
	_passage_piece(arrival_gate, "SolidWoodBacking", Vector3(0, 0, -0.22), Vector3(5.18, 2.44, 0.10), dark_wood)
	for i in range(8):
		var tint := pine if i % 2 == 0 else dark_wood
		# Slightly overlap neighboring planks; the continuous backing hides any
		# remaining seam while preserving the alternating timber appearance.
		_passage_piece(arrival_gate, "FrozenPlank%02d" % i, Vector3(-2.29 + float(i) * 0.655, 0, 0), Vector3(0.67, 2.48, 0.30), tint)
	for y in [-0.73, 0.69]:
		_passage_piece(arrival_gate, "Crossbar", Vector3(0, y, -0.18), Vector3(5.15, 0.19, 0.41), dark_wood)
	for y in [-0.78, 0.78]:
		_passage_piece(arrival_gate, "IronBand", Vector3(0, y, -0.24), Vector3(5.15, 0.12, 0.48), iron)
	_passage_piece(arrival_gate, "SnowCap", Vector3(0, 1.32, 0), Vector3(5.24, 0.17, 0.50), frost)
	# A short snowy approach behind the arch matches the trail you just left.
	# The main snow field starts near z=2.5 and reaches behind the gate.
	for side in [-1, 1]:
		var side_x := float(side) * 2.92
		var wall := _box("PassageRockWall", Vector3(side_x, 1.05, 12.35), Vector3(0.55, 2.1, 5.3), Color(0.29, 0.34, 0.42), true)
		(wall.get_node("VisualMesh") as MeshInstance3D).hide()
	# Continue the same passage into Level 4; keep the central route walkable.
	for side in [-1, 1]:
		var sign: float = float(side)
		for z in [8.0, 5.4, 2.0]:
			_snow_patch("PassageSnowDrift", Vector3(sign * 3.5, 0.05, z), Vector3(1.7, 0.65, 1.85), Color(0.76, 0.84, 0.94))
		var passage_pine := SNOW_PINE.instantiate() as Node3D
		passage_pine.name = "PassagePine"
		passage_pine.position = Vector3(sign * 6.3, _snow_height(4.0) - 0.2, 4.0)
		passage_pine.scale = Vector3.ONE * 1.3
		terrain.add_child(passage_pine)
		var ridge := _box("PassageRidge", Vector3(sign * 6.0, 0.8, 6.8), Vector3(2.1, 1.8, 7.6), Color(0.28, 0.35, 0.44), true)
		(ridge.get_node("VisualMesh") as MeshInstance3D).hide()
	# Rocky, snowy entrance keeps the arch from appearing as a freestanding prop.
	for side in [-1, 1]:
		var flank_x := float(side) * 5.2
		var face := _box("PassageRockFace", Vector3(flank_x, 1.15, 12.9), Vector3(5.3, 3.2, 8.1), Color(0.24, 0.30, 0.39), true)
		(face.get_node("VisualMesh") as MeshInstance3D).hide()
		_snow_patch("PassageSnowCap", Vector3(flank_x, 2.75, 12.0), Vector3(2.9, 0.36, 3.7), Color(0.84, 0.91, 0.98))
	# Natural snow banks wrap the entrance instead of leaving the wooden gate
	# exposed between bare blue rock walls. These are visual only: the doorway
	# and the central walking lane stay completely clear.
	for side in [-1, 1]:
		var sign: float = float(side)
		var side_name: String = "West" if side < 0 else "East"
		# A low drift grows out of the ground beside each gate post.
		_snow_patch("GateSnowFoot" + side_name,
			Vector3(sign * 3.82, 0.24, 11.8), Vector3(1.58, 0.48, 2.55), Color(0.84, 0.91, 0.98))
		# A second, taller drift climbs the rock flank and blends into its cap.
		_snow_patch("GateSnowShoulder" + side_name,
			Vector3(sign * 4.68, 1.02, 12.25), Vector3(2.20, 0.98, 3.25), Color(0.88, 0.94, 1.0))
		_snow_patch("GateSnowUpperBank" + side_name,
			Vector3(sign * 5.38, 2.12, 12.55), Vector3(2.78, 0.76, 3.65), Color(0.91, 0.96, 1.0))
	# Snow rests on the lintel too, visually joining both side banks into one
	# snow-covered entrance frame without covering the gate opening.
	_snow_patch("GateSnowLintelDrift", Vector3(0.0, 3.34, 11.62),
		Vector3(3.08, 0.34, 0.92), Color(0.93, 0.97, 1.0))

func _tree_position() -> Vector3:
	return Vector3(CHRISTMAS_TREE_X, _snow_height(CHRISTMAS_TREE_Z) - 0.04, CHRISTMAS_TREE_Z)

func _build_tree() -> void:
	var pine := PUNCH_TREE.new()
	pine.name = "SummitChristmasTree"
	pine.object_id = &"summit_pine"
	pine.style = PUNCH_TREE.DestructionStyle.FALL
	pine.duration = 1.8
	pine.punches_required = 7
	pine.collapse_controller = self
	pine.requires_empty_hands = true
	pine.position = _tree_position()
	var visual := Node3D.new()
	visual.name = "Visual"
	pine.add_child(visual)
	var original := SNOW_PINE.instantiate() as Node3D
	original.name = "GiantSnowCoveredChristmasTree"
	original.scale = Vector3.ONE * CHRISTMAS_TREE_SCALE
	visual.add_child(original)
	tree_trunk_mesh = original.get_node_or_null("Trunk") as MeshInstance3D
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.00
	shape.height = 5.5
	collider.shape = shape
	collider.position.y = 2.75
	pine.add_child(collider)
	# The trunk has a permanent low-poly mesh; punch damage is animated on
	# the GPU, so the first impact does not rebuild geometry or materials.
	# No glowing gold topper beside the sack: it obstructed the close-up
	# at the tree tip and looked like a huge yellow object on the bag.
	terrain.add_child(pine)
	tree = pine
	# Prepare the trunk mesh, material and bark chips ONCE at level startup.
	# Punches only update two shader uniforms; no CPU mesh rebuild / shader
	# compilation / material allocation in the middle of combat.
	_prepare_tree_trunk_mesh()
	_prepare_bark_chip_pool()
	if bool(GameState.destroyed_objects.get(&"summit_pine", false)):
		# Revisiting a felled tree must also show the worn-out trunk.
		_redraw_tree_trunk(7)
	# Snow heaped up around the trunk, large enough to communicate its scale.
	for i in range(9):
		var ang: float = TAU * float(i) / 9.0
		_snow_patch("SnowBelowGiantTree%02d" % i,
			pine.position + Vector3(cos(ang) * 1.7, 0.0, sin(ang) * 1.7),
			Vector3(1.0, 0.17, 0.85), Color(0.96, 0.98, 1.0))

func update_tree_wear(hits: int, from_player: Node3D) -> void:
	# The elf punches the actual bark. Keep the notch on the side being struck,
	# and make it progressively wider and deeper instead of drawing thin lines.
	if hits == 1 and is_instance_valid(from_player):
		var impact: Vector3 = tree.to_local(from_player.global_position)
		tree_damage_facing_angle = atan2(impact.z, impact.x)
	_redraw_tree_trunk(hits)
	_spawn_bark_chips(hits)

func _trunk_polygon_radius(angle: float, radius: float) -> float:
	# Preserve the seven flat faces of the original low-poly trunk.
	var sector: float = TAU / 7.0
	var within: float = fposmod(angle, sector)
	return radius * cos(sector * 0.5) / cos(within - sector * 0.5)

func _trunk_base_vertex(height: float, angle: float) -> Vector3:
	# Generated exactly once, in the same local coordinates as SnowPine/Trunk.
	var radius: float = lerpf(0.14, 0.085, clampf(height / 1.55, 0.0, 1.0))
	radius = _trunk_polygon_radius(angle, radius)
	return Vector3(cos(angle) * radius, height - 0.775, sin(angle) * radius)

func _add_cached_trunk_vertex(tool: SurfaceTool, height: float, angle: float, normal: Vector3) -> void:
	tool.set_normal(normal)
	tool.add_vertex(_trunk_base_vertex(height, angle))

func _prepare_tree_trunk_mesh() -> void:
	if not is_instance_valid(tree_trunk_mesh):
		return
	# Dense rings around the cut, but created only ONCE during level loading.
	# Keeping the original seven-sided outline prevents the rounded-trunk pop.
	var rings: Array[float] = [0.0, 0.05, 0.09, 0.12, 0.15, 0.18, 0.20, 0.22,
		0.24, 0.26, 0.29, 0.33, 0.40, 0.55, 0.80, 1.10, 1.55]
	var sides: int = 56
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(rings.size() - 1):
		var y0: float = rings[j]
		var y1: float = rings[j + 1]
		for k in range(sides):
			var a0: float = TAU * float(k) / float(sides)
			var a1: float = TAU * float(k + 1) / float(sides)
			var face: int = floori(float(k) / 8.0)
			var middle: float = (float(face) + 0.5) * TAU / 7.0
			var normal := Vector3(cos(middle), 0.0, sin(middle))
			_add_cached_trunk_vertex(tool, y0, a0, normal)
			_add_cached_trunk_vertex(tool, y1, a1, normal)
			_add_cached_trunk_vertex(tool, y1, a0, normal)
			_add_cached_trunk_vertex(tool, y0, a0, normal)
			_add_cached_trunk_vertex(tool, y0, a1, normal)
			_add_cached_trunk_vertex(tool, y1, a1, normal)
	# Close both ends so the tree remains solid-looking during the collapse.
	for k in range(sides):
		var a0: float = TAU * float(k) / float(sides)
		var a1: float = TAU * float(k + 1) / float(sides)
		tool.set_normal(Vector3.DOWN)
		tool.add_vertex(Vector3(0.0, -0.775, 0.0))
		_add_cached_trunk_vertex(tool, 0.0, a1, Vector3.DOWN)
		_add_cached_trunk_vertex(tool, 0.0, a0, Vector3.DOWN)
		tool.set_normal(Vector3.UP)
		tool.add_vertex(Vector3(0.0, 0.775, 0.0))
		_add_cached_trunk_vertex(tool, 1.55, a0, Vector3.UP)
		_add_cached_trunk_vertex(tool, 1.55, a1, Vector3.UP)
	var prepared_mesh := tool.commit()
	if prepared_mesh == null:
		return
	tree_trunk_wear_material = ShaderMaterial.new()
	tree_trunk_wear_material.shader = TRUNK_WEAR_SHADER
	tree_trunk_wear_material.set_shader_parameter("wear", 0.0)
	tree_trunk_wear_material.set_shader_parameter("impact_angle", 0.0)
	tree_trunk_mesh.mesh = prepared_mesh
	tree_trunk_mesh.material_override = tree_trunk_wear_material
	# Remove the old x-ray silhouette: it masks the notch and does not deform.
	var outline := tree_trunk_mesh.get_node_or_null("DestructionXRay") as MeshInstance3D
	if is_instance_valid(outline):
		outline.hide()

func _redraw_tree_trunk(hits: int) -> void:
	# Kept for the existing damage/collapse flow, but now O(1): no rebuilding.
	if not is_instance_valid(tree_trunk_wear_material):
		return
	tree_trunk_wear_material.set_shader_parameter("impact_angle", tree_damage_facing_angle)
	tree_trunk_wear_material.set_shader_parameter("wear", clampf(float(hits) / 7.0, 0.0, 1.0))

func _prepare_bark_chip_pool() -> void:
	# Allocate fragments ahead of time; not four new MeshInstances on hit #1.
	var visual := tree.get_node_or_null("Visual") as Node3D
	if not is_instance_valid(visual):
		return
	var small_mesh := BoxMesh.new()
	small_mesh.size = Vector3(0.10, 0.15, 0.08)
	var wide_mesh := BoxMesh.new()
	wide_mesh.size = Vector3(0.16, 0.15, 0.08)
	var chip_material := _material(Color(0.58, 0.33, 0.16))
	for index in range(28):
		var chip := MeshInstance3D.new()
		chip.name = "BarkChip_%02d" % index
		chip.mesh = small_mesh if index % 2 == 0 else wide_mesh
		chip.material_override = chip_material
		chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.add_child(chip)
		chip.hide()
		bark_chip_pool.append(chip)

func _spawn_bark_chips(hits: int) -> void:
	var direction := Vector3(cos(tree_damage_facing_angle), 0.0, sin(tree_damage_facing_angle))
	var sideways := Vector3(-direction.z, 0.0, direction.x)
	for i in range(4):
		var index: int = (hits - 1) * 4 + i
		if index < 0 or index >= bark_chip_pool.size():
			continue
		var chip := bark_chip_pool[index]
		chip.position = direction * (0.90 + float(i) * 0.07) + Vector3(0, 1.30 + float(i % 2) * 0.16, 0)
		chip.rotation = Vector3.ZERO
		chip.scale = Vector3.ONE
		chip.show()
		var destination := chip.position + direction * (0.45 + float(i) * 0.16) + sideways * (float(i) - 1.5) * 0.25 - Vector3.UP * (0.75 + 0.10 * float(i))
		var tween := create_tween().set_parallel(true)
		tween.tween_property(chip, "position", destination, 0.50).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(chip, "rotation:z", 2.0 + float(i), 0.50)
		tween.tween_property(chip, "scale", Vector3.ZERO, 0.50)
		tween.finished.connect(chip.hide)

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
	# The presents are ALREADY arranged naturally beneath the lower boughs.
	# They are festive decorations, not required pickups or puzzle platforms.
	var specs: Array = [
		[1.20, 1.00, Color(0.85, 0.21, 0.23)],
		[1.18, 0.97, Color(0.27, 0.46, 0.72)],
		[1.08, 0.89, Color(0.29, 0.66, 0.45)],
		[1.13, 0.82, Color(0.84, 0.42, 0.22)],
		[1.11, 0.90, Color(0.63, 0.30, 0.76)],
		[0.98, 0.80, Color(0.30, 0.58, 0.67)]
	]
	var places: Array[Vector2] = [
		Vector2(-2.3, -9.3), Vector2(-0.75, -9.1),
		Vector2(1.05, -9.55), Vector2(2.4, -11.0),
		Vector2(-2.20, -12.40), Vector2(0.80, -13.50)
	]
	for i in range(specs.size()):
		var spec: Array = specs[i]
		var at: Vector2 = places[i]
		var gift := GIFT.new()
		gift.name = "Gift_%02d" % (i + 1)
		gift.item_id = StringName("summit_gift_%02d" % (i + 1))
		gift.box_width = float(spec[0])
		gift.box_depth = gift.box_width
		gift.box_height = float(spec[1])
		gift.paper_color = Color(spec[2])
		gift.position = Vector3(at.x, _snow_height(at.y) + gift.box_height * 0.5 + 0.005, at.y)
		gifts_parent.add_child(gift)
		gift.available = false # No pickup on the ascent; still breakable on the descent.
		gifts.append(gift)

func _canopy_radius_at(relative_height: float, angle: float) -> float:
	# Follow the REAL silhouette of the six snow/foliage cones. The old
	# hardcoded 6.10 -> 1.22 radius made baubles float far from the tree.
	var model := tree.get_node_or_null("Visual/GiantSnowCoveredChristmasTree") as Node3D
	if model == null:
		return 0.0
	var outer_radius: float = 0.0
	for part in model.get_children():
		var branch := part as MeshInstance3D
		if branch == null:
			continue
		var label: String = String(branch.name)
		if not label.begins_with("Foliage") and not label.begins_with("SnowCap"):
			continue
		var cone := branch.mesh as CylinderMesh
		if cone == null:
			continue
		var low: float = (branch.position.y - cone.height * 0.5) * CHRISTMAS_TREE_SCALE
		var high: float = (branch.position.y + cone.height * 0.5) * CHRISTMAS_TREE_SCALE
		if relative_height < low or relative_height > high:
			continue
		var level: float = (relative_height - low) / (high - low)
		var cone_radius: float = lerpf(cone.bottom_radius, cone.top_radius, level) * CHRISTMAS_TREE_SCALE
		# The mesh is seven-sided; account for its polygonal contour as well.
		var sector: float = TAU / float(cone.radial_segments)
		var on_face: float = fposmod(angle + branch.rotation.y, sector)
		var polygon_factor: float = cos(sector * 0.5) / cos(on_face - sector * 0.5)
		outer_radius = maxf(outer_radius, cone_radius * polygon_factor)
	return outer_radius

func _ornament_overlaps_light_route(location: Vector3, ball_radius: float) -> bool:
	# Keep the entire walkable strip free of floating decorations, including
	# the space occupied by a player's head above the spiral.
	var clearance: float = 1.42 + ball_radius
	for point in light_path_centers:
		var height_diff: float = location.y - point.y
		if height_diff < -0.60 or height_diff > 1.90:
			continue
		var dx: float = location.x - point.x
		var dz: float = location.z - point.z
		if dx * dx + dz * dz < clearance * clearance:
			return true
	return false

func _spawn_decorations() -> void:
	# Finished Christmas tree: small baubles are attached to the OUTER
	# boughs, not scattered at an unrelated radius around its empty air.
	# No bauble is placed in the player's illuminated spiral walkway.
	var ornaments_root := Node3D.new()
	ornaments_root.name = "DecoratedOrnaments"
	terrain.add_child(ornaments_root)
	var base: Vector3 = _tree_position()
	var colors: Array[Color] = [
		Color(0.97, 0.25, 0.23), Color(0.26, 0.73, 1.0),
		Color(0.96, 0.80, 0.29), Color(0.88, 0.36, 0.91),
		Color(0.25, 0.88, 0.60)
	]
	var glass_materials: Array[StandardMaterial3D] = []
	for tint in colors:
		var glass := _material(tint, true)
		glass.metallic = 0.46
		glass.roughness = 0.20
		glass_materials.append(glass)
	var gold: StandardMaterial3D = _material(Color(0.90, 0.76, 0.37))
	var thread: StandardMaterial3D = _material(Color(0.76, 0.77, 0.65))
	# Height (metres from the root) / number of ornaments in each tier.
	var tiers: Array[Vector2] = [
		Vector2(4.65, 7), Vector2(6.10, 7), Vector2(7.55, 6),
		Vector2(9.00, 6), Vector2(10.45, 6), Vector2(11.90, 5),
		Vector2(13.35, 5), Vector2(14.80, 4), Vector2(16.25, 4),
		Vector2(17.70, 3), Vector2(18.65, 2)
	]
	var occupied: Array[Vector3] = []
	var occupied_sizes: Array[float] = []
	var ornament_index: int = 0
	for ring in range(tiers.size()):
		var height: float = tiers[ring].x
		var count: int = int(tiers[ring].y)
		var size: float = lerpf(0.29, 0.18, height / TREE_HEIGHT)
		for slot in range(count):
			var found: bool = false
			var chosen_angle: float = 0.0
			var chosen_position: Vector3 = Vector3.ZERO
			# Rotate around the bough if the light walkway crosses this spot.
			for attempt in range(18):
				var turn: float = float((attempt + 1) / 2) * 0.23
				if attempt % 2 == 0:
					turn = -turn
				var angle: float = TAU * float(slot) / float(count) + float(ring) * 0.37 + turn
				var branch_radius: float = _canopy_radius_at(height, angle)
				if branch_radius < 0.30:
					continue
				# Sink the back of the ornament slightly into the foliage.
				var radius: float = branch_radius + size * 0.22
				var at: Vector3 = base + Vector3(cos(angle) * radius, height, sin(angle) * radius)
				if _ornament_overlaps_light_route(at, size):
					continue
				var too_close: bool = false
				for idx in range(occupied.size()):
					var separation: float = size + occupied_sizes[idx] + 0.18
					if at.distance_squared_to(occupied[idx]) < separation * separation:
						too_close = true
						break
				if too_close:
					continue
				chosen_angle = angle
				chosen_position = at
				found = true
				break
			if not found:
				continue
			occupied.append(chosen_position)
			occupied_sizes.append(size)
			var bauble := Node3D.new()
			bauble.name = "ChristmasBauble_%02d" % ornament_index
			bauble.position = chosen_position
			ornaments_root.add_child(bauble)
			var ball := MeshInstance3D.new()
			ball.name = "GlassBauble"
			var sphere := SphereMesh.new()
			sphere.radius = size
			sphere.height = size * 2.0
			sphere.radial_segments = 10
			sphere.rings = 6
			ball.mesh = sphere
			ball.material_override = glass_materials[ornament_index % glass_materials.size()]
			bauble.add_child(ball)
			var cap := MeshInstance3D.new()
			cap.name = "GoldenOrnamentCap"
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = size * 0.22
			cap_mesh.bottom_radius = size * 0.28
			cap_mesh.height = 0.09
			cap_mesh.radial_segments = 7
			cap.mesh = cap_mesh
			cap.material_override = gold
			cap.position.y = size + 0.045
			bauble.add_child(cap)
			# Small inward/upward thread visually fastens the bauble to a branch.
			var bottom: Vector3 = Vector3(0, size + 0.08, 0)
			var top: Vector3 = Vector3(-cos(chosen_angle) * 0.22,
				size + 0.29, -sin(chosen_angle) * 0.22)
			var thread_mesh := CylinderMesh.new()
			thread_mesh.top_radius = 0.011
			thread_mesh.bottom_radius = 0.011
			thread_mesh.height = top.distance_to(bottom)
			thread_mesh.radial_segments = 6
			var hanger := MeshInstance3D.new()
			hanger.name = "OrnamentHanger"
			hanger.mesh = thread_mesh
			hanger.material_override = thread
			hanger.position = (bottom + top) * 0.5
			hanger.quaternion = Quaternion(Vector3.UP, (top - bottom).normalized())
			bauble.add_child(hanger)
			ornament_index += 1

func _build_climb_route() -> void:
	# One continuous, already-lit, walkable spiral starts ON THE SNOW and
	# wraps CLOCKWISE around the OUTSIDE of the entire decorated tree.
	# There are no switches, missing steps, collectible decorations or puzzles.
	climb_root = Node3D.new()
	climb_root.name = "ReadyChristmasLightSpiral"
	terrain.add_child(climb_root)
	var base: Vector3 = _tree_position()
	var start_angle: float = PI * 0.5
	var start_radius: float = 7.25
	var first_z: float = base.z + start_radius
	var spiral_start := Vector3(base.x, _snow_height(first_z) + 0.16, first_z)
	# A low approach ramp points the player toward the beginning of the coil.
	var approach_z: float = first_z + 0.85
	var entry := Vector3(base.x - 1.85, _snow_height(approach_z) + 0.09, approach_z)
	var path: Array[Vector3] = [entry, spiral_start]
	climb_segments.append(_walkable_light_bridge("LightsEntranceFromSnow", entry, spiral_start, 0))
	var previous: Vector3 = spiral_start
	var count: int = 176
	for i in range(count):
		var progress: float = float(i + 1) / float(count)
		var angle: float = start_angle - progress * TAU * 3.65
		var radius: float = lerpf(start_radius, 1.53, progress)
		var elevation: float = lerpf(spiral_start.y, base.y + TREE_HEIGHT - 0.24, progress)
		var point := base + Vector3(cos(angle) * radius, elevation - base.y, sin(angle) * radius)
		climb_segments.append(_walkable_light_bridge("ReadyGlowingLight%03d" % i, previous, point, i + 1))
		path.append(point)
		previous = point
	var top := base + Vector3(0.0, TREE_HEIGHT - 0.24, 0.0)
	climb_segments.append(_walkable_light_bridge("LightsToSack", previous, top, count + 1))
	path.append(top)
	light_path_centers = path.duplicate()
	_build_walkable_light_surface(path)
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
	# It is fully functional from frame one, including during scene transitions.
	_set_route_enabled(true)

func _build_walkable_light_surface(centers: Array[Vector3]) -> void:
	# Physical ramp: each short section is a CLOSED SOLID convex prism, not a
	# zero-thickness ConcavePolygonShape3D skin. Characters could pass through
	# that old skin while landing on or walking over the Christmas lights.
	# All sections belong to ONE StaticBody3D and overlap slightly at the seams.
	# The visible light cable stays independent and NEVER owns collisions.
	if centers.size() < 2:
		return
	var left_edge := PackedVector3Array()
	var right_edge := PackedVector3Array()
	var half_width: float = 0.88
	for i in range(centers.size()):
		var before: Vector3 = centers[maxi(0, i - 1)]
		var after: Vector3 = centers[mini(centers.size() - 1, i + 1)]
		var tangent: Vector3 = after - before
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.FORWARD
		else:
			tangent = tangent.normalized()
		var sideways: Vector3 = Vector3(tangent.z, 0.0, -tangent.x) * half_width
		# Centre the walkable top just above the glowing visible ribbon.
		var center: Vector3 = centers[i] + Vector3.UP * 0.13
		left_edge.append(center - sideways)
		right_edge.append(center + sideways)

	route_surface_collision = StaticBody3D.new()
	route_surface_collision.name = "SolidWalkableLightBridge"
	route_surface_collision.collision_layer = 0
	route_surface_collision.collision_mask = 0
	climb_root.add_child(route_surface_collision)
	for i in range(centers.size() - 1):
		var travel: Vector3 = centers[i + 1] - centers[i]
		var ground_direction := Vector3(travel.x, 0.0, travel.z)
		var horizontal: float = ground_direction.length()
		if horizontal < 0.05:
			continue
		ground_direction /= horizontal
		# Overlap by 10 cm at both ends to eliminate gaps at curved joints.
		# The y component follows the segment slope, preventing raised seams.
		var extension := ground_direction * 0.10 + Vector3.UP * (travel.y / horizontal * 0.10)
		var a: Vector3 = left_edge[i] - extension
		var b: Vector3 = right_edge[i] - extension
		var c: Vector3 = left_edge[i + 1] + extension
		var d: Vector3 = right_edge[i + 1] + extension
		var bottom := Vector3.DOWN * 0.42
		var volume := ConvexPolygonShape3D.new()
		volume.points = PackedVector3Array([
			a, b, c, d,
			a + bottom, b + bottom, c + bottom, d + bottom
		])
		var solid := CollisionShape3D.new()
		solid.name = "SolidLightSection%03d" % i
		solid.shape = volume
		route_surface_collision.add_child(solid)

func _walkable_light_bridge(label: String, first: Vector3, last: Vector3, index: int) -> StaticBody3D:
	var bridge := StaticBody3D.new()
	bridge.name = label
	var displacement: Vector3 = last - first
	bridge.position = (first + last) * 0.5
	bridge.basis = Basis.looking_at(displacement.normalized(), Vector3.UP)
	var length: float = displacement.length() + 0.17
	# The continuous mesh in _build_walkable_light_surface() owns physics.
	# Individual decorative boxes have no collisions (no blocking seams).
	bridge.collision_layer = 0
	bridge.collision_mask = 0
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
	if is_instance_valid(route_surface_collision):
		route_surface_collision.collision_layer = 1 if enabled else 0
		route_surface_collision.collision_mask = 1 if enabled else 0
	for body in climb_segments:
		body.visible = enabled
		# The last snowy landing keeps its ordinary platform collision.
		var is_landing: bool = enabled and body.name == "SnowyLandingAtSack"
		body.collision_layer = 1 if is_landing else 0
		body.collision_mask = 1 if is_landing else 0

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

# This is a local music player: it follows the level when it is parked or unloaded.
# The peaceful theme belongs ONLY to the hero's ascent, not the villain's descent.
func _start_summit_music() -> void:
	if GameState.phase != GameState.Phase.ASCENT:
		return
	if is_instance_valid(summit_music) and summit_music.playing:
		return
	if not is_instance_valid(summit_music):
		summit_music = AudioStreamPlayer.new()
		summit_music.name = "SummitPeacefulChristmas"
		var melody: AudioStreamOggVorbis = CALM_CHRISTMAS_TRACK.duplicate() as AudioStreamOggVorbis
		melody.loop = true
		melody.loop_offset = 0.0
		summit_music.stream = melody
		add_child(summit_music)

	var cfg := ConfigFile.new()
	var user_music: float = 0.8
	if cfg.load(AUDIO_SETTINGS_PATH) == OK:
		user_music = clampf(float(cfg.get_value("menu", "music", 0.8)), 0.0, 1.0)

	var music_bus: int = AudioServer.get_bus_index("Music")
	var target_db: float = -6.0
	if music_bus >= 0:
		summit_music.bus = &"Music"
		# Respect the Music slider when testing this scene directly with F6.
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(user_music, 0.0001)))
	else:
		summit_music.bus = &"Master"
		target_db += linear_to_db(maxf(user_music, 0.0001))
	if user_music <= 0.0:
		target_db = -80.0

	if is_instance_valid(summit_music_fade):
		summit_music_fade.kill()
	summit_music.volume_db = -80.0
	summit_music.play()
	if user_music > 0.0:
		summit_music_fade = create_tween()
		summit_music_fade.tween_property(summit_music, "volume_db", target_db, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _stop_summit_music(immediate: bool = false) -> void:
	if is_instance_valid(summit_music_fade):
		summit_music_fade.kill()
	if not is_instance_valid(summit_music) or not summit_music.playing:
		return
	if immediate:
		summit_music.stop()
		return
	# Short, deliberate fade as the player is handed over to the killer elf.
	summit_music_fade = create_tween()
	summit_music_fade.tween_property(summit_music, "volume_db", -80.0, 0.55).set_trans(Tween.TRANS_SINE)
	summit_music_fade.tween_callback(summit_music.stop)


func _physics_process(_delta: float) -> void:
	if leaving_for_slope or LevelManager.travel_busy or cinematic or not is_instance_valid(player):
		return
	_ensure_safe_ground()
	if GameState.phase != GameState.Phase.ASCENT:
		if clear_complete and player.global_position.z >= 11.0 and absf(player.global_position.x) < 4.0:
			leaving_for_slope = true
			LevelManager.travel_between.call_deferred(3, LEVEL_03)

func _set_hint(message: String) -> void:
	if hint.text != message:
		hint.text = message

# Same Christmas thought panel as Level 1: evergreen, antique-gold trim,
# warm white lettering and a restrained crimson accent. No plain HUD dialogue.
func _build_opening_dialogue_panel() -> void:
	opening_dialogue_panel = preload("res://scripts/ui/dialogue_style.gd").build($Overlay, "SummitElfDialogue", "ELF")
	opening_dialogue_label = opening_dialogue_panel.get_node("Content/Line") as Label
	opening_dialogue_speaker = opening_dialogue_panel.get_node("Content/Speaker") as Label


func _show_opening_dialogue(line: String, villain: bool = false) -> void:
	if not is_instance_valid(opening_dialogue_panel):
		return
	if is_instance_valid(opening_dialogue_tween):
		opening_dialogue_tween.kill()
	opening_dialogue_speaker.text = "???" if villain else "ELF"
	opening_dialogue_label.text = line
	opening_dialogue_panel.modulate.a = 0.0
	opening_dialogue_panel.show()
	opening_dialogue_tween = create_tween()
	opening_dialogue_tween.tween_property(opening_dialogue_panel, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)

func _hide_opening_dialogue() -> void:
	if is_instance_valid(opening_dialogue_tween):
		opening_dialogue_tween.kill()
	if is_instance_valid(opening_dialogue_panel):
		opening_dialogue_panel.hide()

func _show_intro_dialogue() -> void:
	opening_dialogue_active = true
	_show_opening_dialogue("What a beautiful tree! The sack of presents must be at the top. I have to go get them!")
	opening_dialogue_tween.tween_interval(4.5)
	opening_dialogue_tween.tween_property(opening_dialogue_panel, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	opening_dialogue_tween.tween_callback(opening_dialogue_panel.hide)
	opening_dialogue_tween.tween_callback(func(): opening_dialogue_active = false)

func show_elf_encounter_dialogue() -> void:
	opening_dialogue_active = true
	await _play_encounter_line("IT WAS YOU", 0.9)
	await _play_encounter_line("You should have stayed away.", 1.8, true)
	await _play_encounter_line("Christmas is over.", 1.4, true)
	opening_dialogue_active = false

func _play_encounter_line(line: String, duration: float, villain: bool = false) -> void:
	_show_opening_dialogue(line, villain)
	await opening_dialogue_tween.finished
	await get_tree().create_timer(duration, false).timeout
	opening_dialogue_tween = create_tween()
	opening_dialogue_tween.tween_property(opening_dialogue_panel, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	await opening_dialogue_tween.finished
	opening_dialogue_panel.hide()

# Pantalla del nuevo elfo: la ilustración aportada por el usuario, sin recrear
# el logotipo mediante texto ni introducir un objetivo fijo en el HUD.
func _build_villain_title_card() -> void:
	villain_title_backdrop = ColorRect.new()
	villain_title_backdrop.name = "VillainTitleDarken"
	villain_title_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	villain_title_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	villain_title_backdrop.color = Color(0.01, 0.015, 0.025, 0.0)
	villain_title_backdrop.hide()
	$Overlay.add_child(villain_title_backdrop)

	villain_title = TextureRect.new()
	villain_title.name = "MakeShitChristmasTitle"
	villain_title.texture = VILLAIN_TITLE_IMAGE
	villain_title.anchor_left = 0.10
	villain_title.anchor_top = 0.12
	villain_title.anchor_right = 0.90
	villain_title.anchor_bottom = 0.88
	villain_title.offset_left = 0.0
	villain_title.offset_top = 0.0
	villain_title.offset_right = 0.0
	villain_title.offset_bottom = 0.0
	villain_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	villain_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	villain_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	villain_title.modulate.a = 0.0
	villain_title.hide()
	$Overlay.add_child(villain_title)


func _show_villain_title() -> void:
	if not is_instance_valid(villain_title) or not is_instance_valid(villain_title_backdrop):
		return
	villain_title.show()
	villain_title_backdrop.show()
	villain_title.modulate.a = 0.0
	villain_title_backdrop.color.a = 0.0
	# Risa del elfo villano sincronizada con la aparición de MAKE SHIT CHRISTMAS.
	var title_laugh := AudioStreamPlayer.new()
	title_laugh.name = "VillainTitleLaugh"
	title_laugh.stream = VILLAIN_TITLE_LAUGH
	title_laugh.volume_db = -2.0
	if AudioServer.get_bus_index("SFX") >= 0:
		title_laugh.bus = &"SFX"
	add_child(title_laugh)
	title_laugh.play()
	var title_in: Tween = create_tween().set_parallel(true)
	title_in.tween_property(villain_title, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
	title_in.tween_property(villain_title_backdrop, "color:a", 0.75, 0.40).set_trans(Tween.TRANS_SINE)
	await title_in.finished
	await get_tree().create_timer(1.7, false).timeout
	var title_out: Tween = create_tween().set_parallel(true)
	title_out.tween_property(villain_title, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	title_out.tween_property(villain_title_backdrop, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	title_out.tween_property(title_laugh, "volume_db", -38.0, 0.55).set_trans(Tween.TRANS_SINE)
	await title_out.finished
	villain_title.hide()
	villain_title_backdrop.hide()
	title_laugh.stop()
	title_laugh.queue_free()


func begin_revelation() -> void:
	if cinematic or reveal_done or GameState.phase != GameState.Phase.ASCENT:
		return
	cinematic = true
	opening_dialogue_active = false
	_hide_opening_dialogue()
	player.set_controls_enabled(false)
	_set_hint("")
	# La música tranquila se corta antes del empujón y deja la caída en silencio.
	_stop_summit_music(true)
	# The player reaches the sack, then the pursuer appears behind him.
	# No half-burning face or split skull: the truth is a SECOND elf.
	_release_hero_item_before_takeover()
	await get_tree().create_timer(0.32, false).timeout
	fade.color = Color(0, 0, 0, 0)
	fade.show()
	var black := create_tween()
	black.tween_property(fade, "color:a", 1.0, 0.27)
	await black.finished
	# Show the killer throwing the hero all the way OFF the tree.
	# The camera hand-off happens AFTER the fatal landing in the snow.
	var swap: Node = TAKEOVER.new()
	add_child(swap)
	await swap.play(self, player, camera, fade)
	# The character swap has actually happened inside takeover.play().
	swap.queue_free()
	GameState.current_level = 4
	reveal_done = true
	_set_descent_ui()
	await get_tree().create_timer(0.25, false).timeout
	var fadein := create_tween()
	fadein.tween_property(fade, "color:a", 0.0, 0.95).set_trans(Tween.TRANS_SINE)
	await fadein.finished
	fade.hide()

	# El saco se lanza en plano externo, siguiendo su trayectoria; luego se
	# presenta el nuevo título con la música de la fase destructiva.
	player.set_controls_enabled(false)
	if is_instance_valid(sack) and not sack.thrown:
		await sack.throw_for_cinematic(player)
	GameState.start_villain_music()
	await _show_villain_title()
	player.set_controls_enabled(true)
	cinematic = false

func _release_hero_item_before_takeover() -> void:
	var item := player.held_item as Node3D
	if not is_instance_valid(item):
		return
	# Keep all gifts in the world so the villain can still destroy them later.
	item.reparent(gifts_parent, true)
	var at := Vector3(_tree_position().x + 5.3, _snow_height(_tree_position().z + 4.0), _tree_position().z + 4.0)
	var height: float = 0.8 if item is GIFT else 0.65
	item.global_position = at + Vector3.UP * height * 0.5
	if item.has_method("set_placed"):
		item.call("set_placed")
	if item is GIFT:
		(item as GIFT).available = true
	player.held_item = null
	player.pickup_parent = null
	player.held_item_changed.emit(null)

func _bind_tree_decorations() -> void:
	# The ornaments and illuminated route must fall with the trunk when chopped.
	var visual := tree.get_node("Visual") as Node3D
	var fallen_rotation: Vector3 = visual.rotation
	visual.rotation = Vector3.ZERO
	tree_decorations = Node3D.new()
	tree_decorations.name = "FallingBranchesOrnamentsAndLights"
	visual.add_child(tree_decorations)
	for child in terrain.get_children():
		if child.name == "DecoratedOrnaments":
			child.reparent(tree_decorations, true)
	if is_instance_valid(climb_root):
		climb_root.reparent(tree_decorations, true)
	visual.rotation = fallen_rotation
	if bool(GameState.destroyed_objects.get(&"summit_pine", false)):
		begin_tree_collapse()
		_set_route_enabled(false)

func begin_tree_collapse() -> void:
	# Called at the seventh punch: the full decorated tree falls as a unit.
	if tree_collapse_started:
		return
	tree_collapse_started = true
	if is_instance_valid(route_surface_collision):
		route_surface_collision.collision_layer = 0
		route_surface_collision.collision_mask = 0
	for body in climb_segments:
		body.collision_layer = 0
		body.collision_mask = 0

func _set_descent_ui() -> void:
	# El título aparece únicamente en la cinemática; no en una esquina del HUD.
	objective.text = ""
	_set_hint("")
	# The fully decorated presents remain breakable during the descent.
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

func _settle_floating_gifts() -> void:
	# If supporting gifts are destroyed, upper gifts settle instead of levitating.
	var space := get_world_3d().direct_space_state
	for gift in gifts:
		if bool(gift.get("is_destroyed")) or gift == player.get("held_item"):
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
