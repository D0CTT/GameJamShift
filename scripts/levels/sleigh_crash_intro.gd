extends Node3D
## Opening shot: Santa and reindeer crash in the original clearing, then cut to the elf's wake-up.
## This node exists only for the opening; gameplay's crashed sleigh and fire are permanent.
const SLEIGH_ART = preload("res://scenes/art/level_01/sleigh_visual.tscn")
const SANTA_ART = preload("res://scenes/art/characters/santa_seated.tscn")
const ELF_ART = preload("res://scenes/art/characters/fallen_elf.tscn")
const DEER_ART = preload("res://scenes/art/characters/reindeer.tscn")
const SNOW_PUFF = preload("res://scripts/components/snow_puff.gd")
const IMPACT_SOUND = preload("res://assets/audio/ambience/sleigh_crash_impact.wav")

var clearing: Node3D
var shade: ColorRect
var player_camera: Camera3D
var wreck: Node3D
var fire: Node3D
var blood: Node3D
var christmas_lights: Node3D
var intro_props: Node3D
var fallen_team: Array[Node3D] = []
var flight: Node3D
var follow_camera: Camera3D
var flight_body: Node3D
var deer: Array[Node3D] = []
var crash_animating: bool = false
var crash_progress: float = 0.0

func play() -> void:
    if not is_instance_valid(clearing) or not is_instance_valid(shade) or not is_instance_valid(player_camera):
        return
    wreck = clearing.get_node_or_null("Sleigh") as Node3D
    blood = clearing.get_node_or_null("BloodOnSnow") as Node3D
    christmas_lights = clearing.get_node_or_null("SantaLights") as Node3D
    if not is_instance_valid(wreck):
        return
    fire = clearing.get_node_or_null("CrashFire") as Node3D
    # The wreck, blood and static lights do not pop into existence before impact.
    wreck.hide()
    if is_instance_valid(blood):
        blood.hide()
    if is_instance_valid(christmas_lights):
        christmas_lights.hide()
    if is_instance_valid(fire):
        fire.hide()
        fire.call("set_burning", false)
    # Fallen elves, Rudolph and the escaped reindeer are revealed only at impact.
    if is_instance_valid(intro_props):
        for child in intro_props.get_children():
            if child is Node3D and (String(child.name).begins_with("FallenElf") or String(child.name).begins_with("EscapingReindeer") or child.name == "Rudolph"):
                var actor := child as Node3D
                fallen_team.append(actor)
                actor.hide()
    _build_flight()
    _build_camera()
    follow_camera.make_current()
    shade.color = Color(0, 0, 0, 1)
    await get_tree().create_timer(0.30, false).timeout
    var reveal := create_tween()
    reveal.tween_property(shade, "color:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE)
    await reveal.finished
    # Three flight beats: distant approach, loss of control, catastrophic descent.
    await _animate_flight(0.0, 0.43, 1.30)
    await _animate_flight(0.43, 0.78, 0.90)
    await _animate_flight(0.78, 1.0, 0.60)
    _land()
    # Bright impact, snow spray, camera kick, and persistent orange fire.
    shade.color = Color(1.0, 0.63, 0.33, 0.65)
    var flash := create_tween()
    flash.tween_property(shade, "color:a", 0.0, 0.43)
    var cam_origin: Vector3 = follow_camera.position
    var kick := create_tween()
    kick.tween_property(follow_camera, "position", cam_origin + Vector3(0.28, 0.14, 0.18), 0.08)
    kick.tween_property(follow_camera, "position", cam_origin + Vector3(-0.15, -0.07, 0), 0.12)
    kick.tween_property(follow_camera, "position", cam_origin, 0.28)
    await flash.finished
    shade.color = Color(0, 0, 0, 0.0)
    await get_tree().create_timer(0.95, false).timeout
    var black := create_tween()
    black.tween_property(shade, "color:a", 1.0, 0.78).set_trans(Tween.TRANS_SINE)
    await black.finished
    # Resume the original elf waking shot, not a second or duplicated intro.
    player_camera.make_current()
    shade.color = Color(0, 0, 0, 1)

func _animate_flight(from_progress: float, to_progress: float, duration: float) -> void:
    var tween := create_tween()
    tween.tween_method(_place_flight, from_progress, to_progress, duration).set_trans(Tween.TRANS_SINE)
    await tween.finished

func _place_flight(progress: float) -> void:
    crash_progress = progress
    var start := Vector3(12.0, 13.5, -17.5)
    var middle := Vector3(1.15, 8.3, -6.8)
    var touchdown := wreck.global_position + Vector3(0.1, 0.55, -0.14)
    var location: Vector3
    if progress < 0.63:
        location = start.lerp(middle, smoothstep(0.0, 0.63, progress))
    else:
        var d: float = (progress - 0.63) / 0.37
        location = middle.lerp(touchdown, d * d)
    flight.global_position = location
    flight.rotation_degrees = Vector3(9.0 + 34.0 * progress, 185.0 + 65.0 * progress, 7.0 + 83.0 * progress * progress)
    flight_body.rotation.z = 0.12 * sin(progress * 21.0) * (0.25 + progress)
    flight_body.rotation.x = 0.10 * sin(progress * 18.0)
    for i in range(deer.size()):
        deer[i].rotation.x = 0.14 * sin(progress * 55.0 + float(i))
    # Tracking camera follows the fall, but leaves the impact position centered.
    var vantage := Vector3(7.5, 6.7, 11.6).lerp(Vector3(6.7, 5.45, 10.1), progress)
    follow_camera.global_position = vantage
    var focus := Vector3(-0.3, 5.3, -4.1).lerp(wreck.global_position + Vector3.UP * 1.1, progress)
    follow_camera.look_at(focus, Vector3.UP)

func _land() -> void:
    flight.hide()
    wreck.show()
    if is_instance_valid(blood):
        blood.show()
    if is_instance_valid(christmas_lights):
        christmas_lights.show()
    if is_instance_valid(fire):
        fire.show()
        fire.call("ignite")
    for actor in fallen_team:
        if is_instance_valid(actor):
            actor.show()
    fallen_team.clear()
    var impact: Vector3 = wreck.global_position + Vector3(0, 0.2, 0.5)
    SNOW_PUFF.spawn(clearing, clearing.to_local(impact), 125)
    var source := AudioStreamPlayer3D.new()
    source.name = "SleighCrashImpact"
    source.stream = IMPACT_SOUND
    source.unit_size = 3.0
    source.max_distance = 55.0
    source.volume_db = 3.0
    if AudioServer.get_bus_index("SFX") != -1:
        source.bus = &"SFX"
    add_child(source)
    source.global_position = impact
    source.play()
    source.finished.connect(source.queue_free)

func _add_model(scene: PackedScene, parent: Node3D, at: Vector3, label: String) -> Node3D:
    var model := scene.instantiate() as Node3D
    model.name = label
    parent.add_child(model)
    model.position = at
    return model

func _build_flight() -> void:
    flight = Node3D.new()
    flight.name = "DoomedFlyingSleigh"
    add_child(flight)
    flight_body = Node3D.new()
    flight_body.name = "FlyingCarriage"
    flight.add_child(flight_body)
    var sleigh := _add_model(SLEIGH_ART, flight_body, Vector3.ZERO, "IntactSleigh")
    sleigh.rotation.y = PI
    # The old mesh is deliberately cracked. Copy its remaining runner during the flight.
    for child in sleigh.get_children():
        if String(child.name).begins_with("Shard") or String(child.name).begins_with("Snow"):
            (child as Node3D).hide()
    var left := sleigh.get_node_or_null("Left") as Node3D
    var right := sleigh.get_node_or_null("Right") as Node3D
    if is_instance_valid(left) and is_instance_valid(right):
        for piece in right.get_children():
            (piece as Node3D).hide()
        for piece in left.get_children():
            var visual := piece as MeshInstance3D
            if visual == null:
                continue
            var copy := visual.duplicate() as MeshInstance3D
            right.add_child(copy)
            copy.position.x = -visual.position.x
            copy.rotation_degrees.y = -visual.rotation_degrees.y
            copy.rotation_degrees.z = -visual.rotation_degrees.z
    var santa := _add_model(SANTA_ART, sleigh, Vector3(0, 0.52, -0.57), "AwakeSanta")
    var santa_head := santa.get_node_or_null("SlumpedHead") as Node3D
    if is_instance_valid(santa_head):
        santa_head.rotation_degrees.x = -4.0
        for i in range(2):
            var shut := santa_head.get_node_or_null("ClosedEye%d" % i) as Node3D
            if is_instance_valid(shut):
                shut.hide()
    for i in range(3):
        var pos: Vector3 = [Vector3(-0.4, 0.20, 0.30), Vector3(0.39, 0.20, 0.35), Vector3(0, 0.20, 0.88)][i]
        var elf := _add_model(ELF_ART, sleigh, pos, "FlyingElf%d" % i)
        elf.scale = Vector3.ONE * 0.84
    var sack := Node3D.new()
    sack.name = "ChristmasSack"
    sleigh.add_child(sack)
    sack.position = Vector3(0, 0.54, -1.6)
    var bag_mesh := SphereMesh.new()
    bag_mesh.radius = 0.50
    bag_mesh.height = 0.92
    bag_mesh.radial_segments = 8
    bag_mesh.rings = 5
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.55, 0.03, 0.05)
    bag_mesh.material = material
    var sack_visual := MeshInstance3D.new()
    sack_visual.mesh = bag_mesh
    sack.add_child(sack_visual)
    for row in range(2):
        for side in range(2):
            var i: int = row * 2 + side
            var x: float = -0.65 if side == 0 else 0.65
            var animal := _add_model(DEER_ART, flight, Vector3(x, -0.16, -3.1 - row * 2.45), "FlyingReindeer%d" % i)
            deer.append(animal)
            if i == 3:
                var old_nose := animal.get_node_or_null("Nose") as Node3D
                var red_nose := animal.get_node_or_null("RedNose") as Node3D
                if is_instance_valid(old_nose):
                    old_nose.hide()
                if is_instance_valid(red_nose):
                    red_nose.show()

func _build_camera() -> void:
    follow_camera = Camera3D.new()
    follow_camera.name = "CrashTrackingCamera"
    follow_camera.fov = 63.0
    follow_camera.far = 260.0
    add_child(follow_camera)
    _place_flight(0.0)
