extends StaticBody3D
## A movable summit gift: solid support for climbing, never a RigidBody3D.
signal destroyed(object_id: StringName)

const XRAY_SHADER = preload("res://shaders/destruction_xray.gdshader")
const BREAK_SOUND = preload("res://assets/audio/destruction_hit.wav")

var item_id: StringName = &"summit_gift"
var box_width: float = 1.0
var box_height: float = 0.75
var box_depth: float = 1.0
var paper_color: Color = Color(0.65, 0.2, 0.25)
var ribbon_color: Color = Color(0.96, 0.79, 0.41)
var available: bool = true
var is_destroyed: bool = false
var breaking: bool = false
var xray: MeshInstance3D
var visuals: Node3D

func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	_build()
	if bool(GameState.destroyed_objects.get(item_id, false)):
		is_destroyed = true
		visible = false
		collision_layer = 0
		collision_mask = 0
	_refresh_marker()

func _build() -> void:
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(box_width, box_height, box_depth)
	collider.shape = shape
	add_child(collider)
	visuals = Node3D.new()
	visuals.name = "Visual"
	add_child(visuals)
	_piece("Paper", Vector3(box_width, box_height, box_depth), Vector3.ZERO, paper_color)
	_piece("RibbonAcross", Vector3(box_width + 0.018, 0.035, box_depth * 0.16), Vector3(0, box_height * 0.5 + 0.015, 0), ribbon_color)
	_piece("RibbonLengthwise", Vector3(box_width * 0.16, 0.038, box_depth + 0.018), Vector3(0, box_height * 0.5 + 0.020, 0), ribbon_color)
	_piece("FrontRibbon", Vector3(box_width * 0.16, box_height + 0.01, 0.023), Vector3(0, 0, box_depth * 0.5 + 0.012), ribbon_color)
	_piece("SideRibbon", Vector3(0.023, box_height + 0.01, box_depth * 0.16), Vector3(box_width * 0.5 + 0.012, 0, 0), ribbon_color)
	for sign in [-1, 1]:
		var bow := _piece("GiftBow", Vector3(box_width * 0.23, 0.09, 0.12), Vector3(sign * box_width * 0.13, box_height * 0.5 + 0.075, 0), ribbon_color)
		bow.rotation_degrees.z = float(sign) * 28.0
	var mark_mesh := BoxMesh.new()
	mark_mesh.size = Vector3(box_width + 0.034, box_height + 0.034, box_depth + 0.034)
	xray = MeshInstance3D.new()
	xray.mesh = mark_mesh
	var marker_material := ShaderMaterial.new()
	marker_material.shader = XRAY_SHADER
	marker_material.render_priority = 100
	xray.material_override = marker_material
	xray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	xray.ignore_occlusion_culling = true
	add_child(xray)

func _piece(label: String, dimensions: Vector3, offset: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.85
	part.material_override = material
	part.position = offset
	visuals.add_child(part)
	return part

func _process(_delta: float) -> void:
	_refresh_marker()

func _refresh_marker() -> void:
	if is_instance_valid(xray):
		xray.visible = GameState.phase == GameState.Phase.DESCENT and not is_destroyed and not breaking

func interact_with_player(player: Node) -> void:
	if GameState.phase != GameState.Phase.ASCENT or not available or is_destroyed:
		return
	if player.has_method("try_pickup"):
		player.call("try_pickup", self)


# Only summit gifts use the above-head carry pose. Baubles, lights,
# snowman parts and other pickups keep their normal placement.
func uses_overhead_carry() -> bool:
	return true

func set_carried() -> void:
	available = false
	collision_layer = 0
	collision_mask = 0

func set_placed() -> void:
	available = true  # Reposition the staircase freely.
	collision_layer = 1
	collision_mask = 1

func set_returned() -> void:
	set_placed()

func punch_with_player(_player: Node3D) -> void:
	if GameState.phase != GameState.Phase.DESCENT or breaking or is_destroyed:
		return
	breaking = true
	collision_layer = 0
	collision_mask = 0
	_refresh_marker()
	var audio := AudioStreamPlayer3D.new()
	audio.stream = BREAK_SOUND
	audio.unit_size = 3.0
	add_child(audio)
	audio.play()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visuals, "scale", Vector3(0.03, 0.03, 0.03), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(visuals, "rotation:z", 0.55, 0.30)
	await tween.finished
	is_destroyed = true
	GameState.destroyed_objects[item_id] = true
	visible = false
	destroyed.emit(item_id)
	set_process(false)
