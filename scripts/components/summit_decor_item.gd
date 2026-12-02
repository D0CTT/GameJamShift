extends StaticBody3D
## A carryable ornament or a spool of fairy lights for the level-4 tree.

const XRAY_SHADER = preload("res://shaders/destruction_xray.gdshader")
var item_id: StringName = &"summit_ornament"
var kind: StringName = &"ornament" # or &"lights"
var ornament_color: Color = Color(0.90, 0.29, 0.36)
var available: bool = true
var installed: bool = false
var is_destroyed: bool = false
var model: Node3D
var marker: MeshInstance3D
var tick: float = 0.0

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.34
	collider.shape = sphere
	add_child(collider)
	model = Node3D.new()
	model.name = "Visual"
	add_child(model)
	if kind == &"ornament":
		var sphere_mesh := SphereMesh.new()
		sphere_mesh.radius = 0.30
		sphere_mesh.height = 0.60
		sphere_mesh.radial_segments = 10
		sphere_mesh.rings = 5
		_mesh("ChristmasBauble", sphere_mesh, Vector3.ZERO, ornament_color, true)
		var cap := CylinderMesh.new()
		cap.bottom_radius = 0.095
		cap.top_radius = 0.08
		cap.height = 0.115
		cap.radial_segments = 8
		_mesh("GoldenCap", cap, Vector3.UP * 0.34, Color(0.95, 0.77, 0.34), true)
	else:
		var spool := CylinderMesh.new()
		spool.top_radius = 0.24
		spool.bottom_radius = 0.24
		spool.height = 0.20
		spool.radial_segments = 12
		_mesh("LightsSpool", spool, Vector3.ZERO, Color(0.45, 0.37, 0.23))
		for i in range(10):
			var angle := TAU * float(i) / 10.0
			var bead := SphereMesh.new()
			bead.radius = 0.08
			bead.height = 0.16
			bead.radial_segments = 7
			bead.rings = 4
			_mesh("FairyLight%02d" % i, bead, Vector3(cos(angle) * 0.26, 0.12, sin(angle) * 0.26),
				Color(1.0, 0.78, 0.29) if i % 2 == 0 else Color(0.43, 0.81, 1.0), true)
	marker = MeshInstance3D.new()
	marker.name = "RedDestructionMarker"
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.37
	marker_mesh.height = 0.74
	marker.mesh = marker_mesh
	var xray_material := ShaderMaterial.new()
	xray_material.shader = XRAY_SHADER
	xray_material.render_priority = 100
	marker.material_override = xray_material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(marker)
	marker.hide()

func _mesh(label: String, mesh: Mesh, position_in_model: Vector3, color: Color, glow: bool = false) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.position = position_in_model
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.42 if glow else 0.78
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.3
	part.material_override = material
	model.add_child(part)

func _process(delta: float) -> void:
	tick += delta
	if installed:
		model.position.y = 0.0  # Keep the platform steady under the elf.
	elif available:
		model.position.y = 0.06 * sin(tick * 2.6)
	if is_instance_valid(marker):
		marker.visible = GameState.phase == GameState.Phase.DESCENT and not is_destroyed and not installed

func interact_with_player(player: Node) -> void:
	if GameState.phase != GameState.Phase.ASCENT or not available or installed or is_destroyed:
		return
	if player.has_method("try_pickup"):
		player.call("try_pickup", self)

func set_carried() -> void:
	available = false
	collision_layer = 0
	collision_mask = 0

func set_placed() -> void:
	available = true
	collision_layer = 1
	collision_mask = 1

func set_returned() -> void:
	set_placed()

func set_installed() -> void:
	installed = true
	available = false
	if kind == &"ornament":
		# Giant solid bauble: the player can jump onto it as a staircase step.
		collision_layer = 1
		collision_mask = 1
		model.scale = Vector3.ONE * 2.45
		var collider := get_node("CollisionShape3D") as CollisionShape3D
		var sphere := SphereShape3D.new()
		sphere.radius = 0.75
		collider.shape = sphere
		var step := CollisionShape3D.new()
		var cap := BoxShape3D.new()
		cap.size = Vector3(1.38, 0.13, 1.38)
		step.shape = cap
		step.position.y = 0.70
		add_child(step)
		var frost := MeshInstance3D.new()
		var frost_mesh := BoxMesh.new()
		frost_mesh.size = Vector3(1.38, 0.05, 1.38)
		frost.mesh = frost_mesh
		frost.position.y = 0.76
		var frost_mat := StandardMaterial3D.new()
		frost_mat.albedo_color = Color(0.94, 0.97, 1.0)
		frost.material_override = frost_mat
		add_child(frost)
		model.show()
	else:
		collision_layer = 0
		collision_mask = 0
		model.hide()
	if is_instance_valid(marker):
		marker.hide()

func punch_with_player(_player: Node3D) -> void:
	if GameState.phase != GameState.Phase.DESCENT or is_destroyed:
		return
	is_destroyed = true
	collision_layer = 0
	collision_mask = 0
	hide()
