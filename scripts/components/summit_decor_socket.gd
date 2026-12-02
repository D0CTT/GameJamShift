extends StaticBody3D
## Physical staircase sockets and the tangled-light switch on the giant tree.
var controller: Node
var kind: StringName = &"ornament"
var index: int = 0
var filled: bool = false
var indicator: MeshInstance3D
var time: float = 0.0

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	var shape_node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.50
	shape_node.shape = shape
	add_child(shape_node)
	indicator = MeshInstance3D.new()
	indicator.name = "EmptySocketGlow"
	var mesh := SphereMesh.new()
	mesh.radius = 0.36
	mesh.height = 0.72
	mesh.radial_segments = 8
	mesh.rings = 4
	indicator.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.90, 1.0, 0.78) if kind == &"lights_knot" else (Color(0.48, 1.0, 0.65, 0.75) if kind == &"ornament" else Color(1.0, 0.84, 0.32, 0.75))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 1.6
	indicator.material_override = mat
	indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(indicator)

func _process(delta: float) -> void:
	time += delta
	if not filled and is_instance_valid(indicator):
		indicator.scale = Vector3.ONE * (0.90 + sin(time * 3.0 + index * 0.75) * 0.12)

func interact_with_player(player: Node) -> void:
	if filled or GameState.phase != GameState.Phase.ASCENT:
		return
	if is_instance_valid(controller):
		controller.call("try_install_decoration", self, player)

func set_filled() -> void:
	filled = true
	collision_layer = 0
	collision_mask = 0
	indicator.hide()
