extends StaticBody3D
## Sack at the summit; reveal on ascent, throw off the cliff on descent.
signal destroyed(object_id: StringName)
const XRAY_SHADER = preload("res://shaders/destruction_xray.gdshader")
var controller: Node
var reveal_started: bool = false
var thrown: bool = false
var bag_model: Node3D
var marker: MeshInstance3D

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.position.y = 0.56
	var shape := SphereShape3D.new()
	shape.radius = 0.67
	collider.shape = shape
	add_child(collider)
	bag_model = Node3D.new()
	add_child(bag_model)
	var bag := SphereMesh.new()
	bag.radius = 0.57
	bag.height = 1.04
	bag.radial_segments = 8
	bag.rings = 5
	_model("SantaSack", bag, Vector3(0, 0.55, 0), Color(0.58, 0.09, 0.11))
	var neck := CylinderMesh.new()
	neck.bottom_radius = 0.23
	neck.top_radius = 0.14
	neck.height = 0.38
	neck.radial_segments = 7
	_model("SackNeck", neck, Vector3(0, 1.12, 0), Color(0.70, 0.15, 0.16))
	var tie := CylinderMesh.new()
	tie.bottom_radius = 0.22
	tie.top_radius = 0.22
	tie.height = 0.075
	tie.radial_segments = 8
	_model("GoldTie", tie, Vector3(0, 1.04, 0), Color(0.98, 0.78, 0.34))
	var ornament := SphereMesh.new()
	ornament.radius = 0.14
	ornament.height = 0.28
	ornament.radial_segments = 12
	ornament.rings = 7
	var orb := _model("SilverOrnament", ornament, Vector3(0.35, 0.88, 0.31), Color(0.82, 0.89, 0.99))
	var metallic := orb.material_override as StandardMaterial3D
	metallic.metallic = 1.0
	metallic.roughness = 0.09
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.74, 0.37)
	glow.light_energy = 0.8
	glow.omni_range = 2.6
	glow.position = Vector3(0, 1.4, 0)
	add_child(glow)
	marker = MeshInstance3D.new()
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.62
	marker_mesh.height = 1.15
	marker.mesh = marker_mesh
	marker.position.y = 0.55
	var xray_mat := ShaderMaterial.new()
	xray_mat.shader = XRAY_SHADER
	xray_mat.render_priority = 100
	marker.material_override = xray_mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	if bool(GameState.destroyed_objects.get(&"summit_sack", false)):
		thrown = true
		hide()
		collision_layer = 0
		collision_mask = 0

func _model(label: String, mesh: Mesh, point: Vector3, tint: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.position = point
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.73
	instance.material_override = material
	bag_model.add_child(instance)
	return instance

func _process(_delta: float) -> void:
	if is_instance_valid(marker):
		marker.visible = GameState.phase == GameState.Phase.DESCENT and not thrown

func interact_with_player(_player: Node) -> void:
	if thrown or not is_instance_valid(controller):
		return
	if GameState.phase == GameState.Phase.ASCENT and not reveal_started:
		reveal_started = true
		controller.call_deferred("begin_revelation")
	elif GameState.phase == GameState.Phase.DESCENT:
		_throw_into_void()

func _throw_into_void() -> void:
	if thrown:
		return
	thrown = true
	collision_layer = 0
	collision_mask = 0
	var start: Vector3 = global_position
	var final_position := start + Vector3(-5.0, -11.0, 13.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "global_position", final_position, 1.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(bag_model, "rotation:z", 8.0, 1.35)
	await tween.finished
	GameState.destroyed_objects[&"summit_sack"] = true
	destroyed.emit(&"summit_sack")
	hide()
	set_process(false)
