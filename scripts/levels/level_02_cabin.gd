extends Node3D
## MAKE/SHIFT CHRISTMAS · Level 02 · The Cabin
## Ascend: use the wreath and key to enter, decorate the indoor tree with the
## transferred lights, hang three stockings, discover the dead elves and leave
## through the rear door.
## Descend: preserve the scene and destroy the Christmas targets with fists.

const LEVEL_01 := "res://scenes/levels/level_01/level_01_intro.tscn"
const LEVEL_03 := "res://scenes/levels/level_03/level_03_chase.tscn"
const ART := preload("res://scripts/levels/level_02_art.gd")
const REAR_PINE := preload("res://scenes/art/level_01/snow_pine.tscn")
const REAR_ROCK := preload("res://scenes/art/level_01/snow_rock.tscn")
const FRONT_FOREST_SHADE := preload("res://shaders/cabin_forest_transition.gdshader")
const RETRO := preload("res://scenes/components/retro_effects.tscn")
const BELL := preload("res://assets/audio/placement_bell.wav")
const SUCCESS := preload("res://assets/audio/christmas_complete.wav")
const KNOCK := preload("res://assets/audio/ambience/branch_snap_02.wav")
const WIND := preload("res://assets/audio/ambience/winter_wind.wav")
const ZOMBIE_REINDEER := preload("res://scripts/components/zombie_reindeer_scare.gd")
const ZOMBIE_THUNDER := preload("res://assets/audio/ambience/zombie_reindeer_thunder.wav")
const DESTRUCTION_IDS: Array[StringName] = [
	&"cabin_milk", &"cabin_cookies", &"cabin_stocking_destroy_0",
	&"cabin_stocking_destroy_1", &"cabin_stocking_destroy_2",
	&"cabin_front_door", &"cabin_pine",
]

@export var debug_start_with_lights: bool = false  # Only test scenes auto-grant lights.
@export var debug_allow_descent: bool = false
@onready var player: CharacterBody3D = $Player
@onready var items: Node3D = $WorldItems
@onready var art: ART = $CabinArt
@onready var hint: Label = $Overlay/Hint
@onready var progress: Label = $Overlay/Progress
@onready var objective: Label = $Player/HUD/Objective
@onready var audio: AudioStreamPlayer = $AmbientWind
@onready var cabin_world: WorldEnvironment = $WorldEnvironment
@onready var cabin_moon: DirectionalLight3D = $Moon

var leaving := false
var descent_ready := false
var inside_door_open := false
var back_door_open := false
var last_phase: int = -1
var tip: String = ""
var front_forest_materials: Dictionary = {}
var exterior_environment: Environment
var reindeer_scare_started := false
var window_zombie: Node3D

func _ready() -> void:
	GameState.current_level = 2
	# Create a scene-local environment so exterior fog does not mutate other levels.
	exterior_environment = cabin_world.environment.duplicate() as Environment
	cabin_world.environment = exterior_environment
	add_child(RETRO.instantiate())
	_build_rear_mountain_view()
	_build_front_dark_forest()
	_prepare_window_zombie()
	audio.stream = WIND
	audio.volume_db = -20.0
	audio.play()
	player.held_item_changed.connect(_on_held_item_changed)
	for target in art.destructibles:
		target.destroyed.connect(_on_target_destroyed)
	art.pine.destroyed.connect(_on_target_destroyed)
	art.front_door.destroyed.connect(_on_target_destroyed)
	LanguageManager.language_changed.connect(_on_language_changed)
	var ray := player.get_node("Head/Camera3D/InteractionRay") as RayCast3D
	ray.target_position = Vector3(0, 0, -2.45)
	# The corpse inspection collider uses layer 2: ray sees it, player walks through.
	ray.collision_mask = ray.collision_mask | 2
	if not LevelManager.travel_busy and debug_start_with_lights and not GameState.level_01_completed and GameState.phase == GameState.Phase.ASCENT and not GameState.carried_item_pending:
		GameState.prepare_item_transfer(&"powered_lights")
	if not LevelManager.travel_busy:
		if not LevelManager.restore_carried_item(player, items):
			push_warning("Cabin test: could not restore lights; start from level 1 instead")
	prepare_travel_arrival()

func get_travel_player() -> Node3D:
	return player

func get_travel_items() -> Node3D:
	return items

func prepare_travel_arrival() -> void:
	leaving = false
	if GameState.phase == GameState.Phase.DESCENT:
		player.global_position = Vector3(0.0, 0.06, -17.35)
		player.rotation.y = PI
		_prepare_descent()
	else:
		# Aparece a la misma distancia de la puerta que al salir del bosque
		# del nivel 1. La puerta real está en z=-3.75.
		player.global_position = Vector3(0.0, 0.06, -0.70)
		player.rotation.y = 0.0
		_apply_ascent_progress()
	var head := player.get_node("Head") as Node3D
	head.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	_update_hud()

func travel_failed() -> void:
	leaving = false

func _physics_process(_delta: float) -> void:
	_update_dark_forest_atmosphere()
	if last_phase != GameState.phase:
		last_phase = GameState.phase
		if GameState.phase == GameState.Phase.DESCENT:
			_prepare_descent()
		_update_hud()
	if leaving or LevelManager.travel_busy:
		return
	if GameState.phase == GameState.Phase.ASCENT:
		# Susto al entrar por primera vez en la cabaña; nunca durante el regreso.
		if not reindeer_scare_started and _flag("front_open") and player.global_position.z < -3.95:
			_trigger_zombie_scare()
		# Entering the back room registers the discovery, even if E is not pressed.
		if _flag("inside_open") and not _flag("evidence") and player.global_position.z < -12.65:
			_inspect_evidence()
		# Do not teleport on E: walk through the *open* rear doorway first.
		# The rear door is at z=-16.2; Level 3 reproduces it at z=+3.8.
		# z=-18.2 here therefore maps to z=+1.8 in the next scene.
		if back_door_open and _flag("evidence") and player.global_position.z <= -18.2 and absf(player.global_position.x) < 1.65:
			leaving = true
			LevelManager.travel_between.call_deferred(3, LEVEL_03)
			return
	if GameState.phase == GameState.Phase.DESCENT:
		# Regreso: cruzar el mismo punto de llegada, no caminar por un
		# bosque desconectado hasta el borde viejo de z=8.35.
		if player.global_position.z > -0.70 and _remaining_destruction() == 0:
			leaving = true
			LevelManager.travel_between.call_deferred(1, LEVEL_01)

func _unhandled_input(event: InputEvent) -> void:
	if not debug_allow_descent or GameState.phase != GameState.Phase.ASCENT or LevelManager.travel_busy:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_force_debug_progress()
		GameState.begin_descent()
		_prepare_descent()
		prepare_travel_arrival()
		get_viewport().set_input_as_handled()

func _flag(key: String) -> bool:
	return GameState.cabin_flags.get(key, false) == true

func _set_flag(key: String) -> void:
	GameState.cabin_flags[key] = true

func handle_cabin_action(action: StringName, p: Node) -> void:
	if p != player or leaving or LevelManager.travel_busy:
		return
	if GameState.phase != GameState.Phase.ASCENT:
		_tip("Smash the glowing Christmas decorations · Left click")
		return
	match action:
		&"pine":
			_place_lights()
		&"wreath_hook":
			_place_wreath()
		&"front_door":
			_open_front_door()
		&"inside_door":
			if _placed_stockings() < 3:
				_tip("Find and hang the three stockings first.")
			else:
				_open_inner_door()
		&"rear_door":
			if not _flag("evidence"):
				_tip("Look around the back room before leaving.")
			else:
				_open_rear_door()
		&"inspect_clothes":
			_inspect_evidence()
		_:
			var action_text := String(action)
			if action_text.begins_with("hook_"):
				var index := int(action_text.trim_prefix("hook_"))
				_place_stocking(index)

func _held_id() -> StringName:
	var held := player.held_item as Node3D
	return StringName(held.get("item_id")) if is_instance_valid(held) else &""

func _place_lights() -> void:
	if _flag("lights"):
		_tip("The indoor Christmas tree is already decorated.")
		return
	if not _flag("front_open"):
		_tip("You need to get inside the cabin first.")
		return
	if _held_id() != &"powered_lights":
		_tip("Bring the Christmas lights to the tree inside the cabin.")
		return
	if player.try_place(&"powered_lights", art.lights_mount):
		var lights := art.lights_mount.get_child(0) as Node3D
		if is_instance_valid(lights):
			lights.hide()
			lights.set_deferred("collision_layer", 0)
			lights.set_deferred("collision_mask", 0)
		art.bulbs.show()
		art.set_cabin_lighting(true)
		_set_flag("lights")
		_play(SUCCESS)
		_tip("The cabin lights came on. Now find and hang the three stockings.")
		_update_hud()

func _reveal_key() -> void:
	if _flag("wreath_taken"):
		return
	_set_flag("wreath_taken")
	art.key_item.show()
	art.key_item.set_deferred("collision_layer", 1)
	art.key_item.set_deferred("collision_mask", 1)
	_tip("A key was hidden under the wreath.")

func _place_wreath() -> void:
	if _flag("wreath_placed"):
		_tip("The wreath is already hanging.")
		return
	if _held_id() != &"cabin_wreath":
		_tip("Pick up the wreath from the doormat.")
		return
	var mount := Marker3D.new()
	mount.name = "WreathMount"
	mount.position = Vector3(0.85, 1.56, 0.12)
	art.front_door.get_node("Visual").add_child(mount)
	if player.try_place(&"cabin_wreath", mount):
		var used := mount.get_child(0) as Node3D
		if is_instance_valid(used):
			used.hide()
			used.set_deferred("collision_layer", 0)
			used.set_deferred("collision_mask", 0)
		art.show_mounted_wreath()
		_set_flag("wreath_placed")
		_play(BELL)
		_play(KNOCK)
		_tip("The wreath fits. Now use the key to open the front door.")
		_update_hud()

func _open_front_door() -> void:
	if _flag("front_open"):
		_tip("The cabin door is already open.")
		return
	if not _flag("wreath_placed"):
		_tip("Place the wreath on the door first.")
		return
	if _held_id() != &"cabin_key":
		_tip("Use the key hidden beneath the wreath.")
		return
	var mount := Marker3D.new()
	mount.name = "UsedKey"
	art.front_door.add_child(mount)
	if player.try_place(&"cabin_key", mount):
		var used := mount.get_child(0) as Node3D
		if is_instance_valid(used):
			used.hide()
			used.set_deferred("collision_layer", 0)
			used.set_deferred("collision_mask", 0)
		_set_flag("front_open")
		art.front_door.open_door()
		_play(BELL)
		_tip("Inside, decorate the Christmas tree to light the cabin.")
		_update_hud()

func _place_stocking(index: int) -> void:
	if index < 0 or index >= 3:
		return
	var key := "stocking_%d" % index
	if _flag(key):
		_tip("This stocking is already hanging.")
		return
	if not _flag("lights"):
		_tip("Decorate the Christmas tree first so you can see the room clearly.")
		return
	var item_id := _held_id()
	if not String(item_id).begins_with("cabin_stocking_"):
		_tip("Pick up a stocking and hang it on any empty hook.")
		return
	var holder := Marker3D.new()
	holder.name = "StockingSlot%d" % index
	art.add_child(holder)
	holder.global_position = art.hooks[index].global_position
	if player.try_place(item_id, holder):
		var used := holder.get_child(0) as Node3D
		if is_instance_valid(used):
			used.hide()
			used.set_deferred("collision_layer", 0)
			used.set_deferred("collision_mask", 0)
		_set_flag(key)
		art.hooks[index].set_deferred("collision_layer", 0)
		var appearance_index := int(String(item_id).trim_prefix("cabin_stocking_"))
		art.make_mounted_stocking(index, art.hooks[index].global_position, appearance_index)
		_play(BELL)
		if _placed_stockings() == 3:
			_play(SUCCESS)
			_open_inner_door()
		else:
			_tip("Stockings hung: %d/3" % _placed_stockings())
		_update_hud()

func _placed_stockings() -> int:
	var count := 0
	for i in range(3):
		if _flag("stocking_%d" % i):
			count += 1
	return count

func _swing_door(door: StaticBody3D, open_to: float) -> void:
	door.set_deferred("collision_layer", 0)
	door.set_deferred("collision_mask", 0)
	var pivot := door.get_node("Visual") as Node3D
	pivot.rotation.y = open_to

func _open_inner_door() -> void:
	if inside_door_open:
		return
	inside_door_open = true
	_set_flag("inside_open")
	_swing_door(art.inside_door, -1.60)
	_play(KNOCK)
	_tip("The back room is open now. See what happened to the elves.")
	_update_hud()

func _inspect_evidence() -> void:
	if not _flag("inside_open"):
		return
	if _flag("evidence"):
		_tip("The dead elves... Get out through the rear door.")
		return
	_set_flag("evidence")
	_play(KNOCK)
	_tip("Your companions are dead. The rear door leads out to the mountain.")
	_update_hud()

func _open_rear_door() -> void:
	if back_door_open:
		return
	back_door_open = true
	_set_flag("rear_open")
	_swing_door(art.back_door, 1.58)
	_play(BELL)
	_tip("Head through the rear door.")
	_update_hud()
	# The level changes only after physically crossing the doorway.

# Level 2 previously ended in fog beyond its rear forest boundary. Give the
# open doorway a snowy road and mountain silhouettes consistent with Level 3.
# These are distant visuals; the actual seam is traversed before the barrier.
func _build_rear_mountain_view() -> void:
	var group := Node3D.new()
	group.name = "RearMountainContinuation"
	add_child(group)
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.74, 0.83, 0.93)
	ice.roughness = 0.9
	var path := MeshInstance3D.new()
	path.name = "SnowyTrailBeyondCabin"
	var slab := BoxMesh.new()
	slab.size = Vector3(5.6, 0.24, 10.0)
	path.mesh = slab
	path.material_override = ice
	path.position = Vector3(0, 0.12, -26.0)
	path.rotation.x = 0.048
	group.add_child(path)
	for side in [-1, 1]:
		for i in range(4):
			var side_sign: float = float(side)
			var distance: float = float(i)
			var pine_node := REAR_PINE.instantiate() as Node3D
			pine_node.name = "RearMountainPine"
			pine_node.position = Vector3(side_sign * (4.1 + 0.5 * float(i % 2)), 0.15 + distance * 0.09, -23.2 - distance * 2.7)
			pine_node.scale = Vector3.ONE * (1.1 + distance * 0.17)
			group.add_child(pine_node)
			var rock_node := REAR_ROCK.instantiate() as Node3D
			rock_node.name = "RearMountainRock"
			rock_node.position = Vector3(side_sign * (6.2 + 0.8 * float(i % 2)), -0.65, -23.4 - distance * 2.7)
			rock_node.scale = Vector3(3.1, 3.0 + distance * 0.3, 3.5)
			group.add_child(rock_node)

# El exterior de la cabaña es el extremo opuesto del mismo bosque oscuro
# del nivel 1. Antes el suelo y los pinos eran demasiado claros al regresar.
# Los objetos extra son decorativos: no alteran las colisiones ni el trigger.
# Continuity fix: level 1 has a narrow, dark pine corridor. The old level 2
# 'continuation' started beyond the z=9.3 barrier, so the player could not see
# the actual transition. Make it visible already from the cabin porch at z=7.3.
# These pines, stones and ground are VISUAL ONLY: no new collisions or triggers.
func _build_front_dark_forest() -> void:
	var forest := art.get_node_or_null("Forest") as Node3D
	if forest == null or forest.has_node("DarkForestContinuation"):
		return
	var corridor := Node3D.new()
	corridor.name = "DarkForestContinuation"
	forest.add_child(corridor)

	# Overlap the original level-2 ground and go beyond its visible end. The
	# route stays centered at x=0, just like the level-1 forest passage.
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.59, 0.69, 0.80)
	snow.roughness = 1.0
	var ground := MeshInstance3D.new()
	ground.name = "DeepForestSnow"
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(8.8, 0.16, 25.0)
	ground.mesh = ground_mesh
	ground.material_override = snow
	ground.position = Vector3(0.0, -0.085, 19.0)
	corridor.add_child(ground)

	var trail := MeshInstance3D.new()
	trail.name = "ContinuousDarkTrail"
	var trail_mesh := BoxMesh.new()
	trail_mesh.size = Vector3(2.7, 0.024, 24.0)
	trail.mesh = trail_mesh
	trail.material_override = snow
	trail.position = Vector3(0.0, 0.018, 18.1)
	corridor.add_child(trail)

	# Two rows on each side, matching the tight tunnel of level 1. The first
	# trees are BEFORE z=9.3 (visible in the exact screenshot the user sent).
	var rng := RandomNumberGenerator.new()
	rng.seed = 71103
	for i in range(13):
		var distance: float = float(i)
		var zz: float = 4.3 + distance * 1.75
		for side in [-1, 1]:
			var sign: float = float(side)
			var inner := REAR_PINE.instantiate() as Node3D
			inner.name = "DarkPassageInnerPine"
			inner.position = Vector3(sign * rng.randf_range(2.42, 2.85), 0.0, zz)
			inner.scale = Vector3.ONE * rng.randf_range(1.06, 1.34)
			corridor.add_child(inner)
			var outer := REAR_PINE.instantiate() as Node3D
			outer.name = "DarkPassageOuterPine"
			outer.position = Vector3(sign * rng.randf_range(4.10, 4.90), 0.0, zz + 0.85)
			outer.scale = Vector3.ONE * rng.randf_range(1.36, 1.78)
			corridor.add_child(outer)
			if i >= 3 and i % 3 == 0:
				var rock := REAR_ROCK.instantiate() as Node3D
				rock.name = "DarkPassageSideRock"
				rock.position = Vector3(sign * 5.25, -0.27, zz)
				rock.scale = Vector3.ONE * rng.randf_range(1.15, 1.7)
				corridor.add_child(rock)

	# Shader affects original forest, front path, ground and the added trees.
	# Cabin shell, indoor room and its lamps are deliberately left untouched.
	_shade_front_forest(forest)

func _shade_front_forest(root: Node) -> void:
	if root is MeshInstance3D:
		var visual := root as MeshInstance3D
		if visual.mesh != null and visual.mesh.get_surface_count() == 1:
			var original := visual.get_active_material(0) as StandardMaterial3D
			if original != null:
				var color: Color = original.albedo_color
				if not front_forest_materials.has(color):
					var material := ShaderMaterial.new()
					material.shader = FRONT_FOREST_SHADE
					material.set_shader_parameter("base_color", color)
					front_forest_materials[color] = material
				visual.material_override = front_forest_materials[color] as ShaderMaterial
	for child in root.get_children():
		_shade_front_forest(child)

# Depth changes only while the player is outside, toward the level-1 forest.
# Inside the cabin (negative Z), original lighting and fog are restored.
func _update_dark_forest_atmosphere() -> void:
	if exterior_environment == null:
		return
	# La iluminación en el punto de transición (-0.70) coincide con
	# la oscuridad del final del nivel 1, con el porche iluminado al acercarse.
	var depth: float = smoothstep(0.0, 1.0, clampf((player.global_position.z + 3.7) / 3.4, 0.0, 1.0))
	exterior_environment.ambient_light_energy = lerpf(0.27, 0.065, depth)
	exterior_environment.fog_density = lerpf(0.014, 0.055, depth)
	exterior_environment.fog_light_color = Color(0.08, 0.13, 0.19).lerp(Color(0.008, 0.013, 0.025), depth)
	cabin_moon.light_energy = lerpf(0.29, 0.035, depth)

func _on_held_item_changed(_item: Node3D) -> void:
	if _held_id() == &"cabin_wreath":
		_reveal_key()

func _apply_ascent_progress() -> void:
	if _flag("wreath_placed"):
		art.show_mounted_wreath()
	if _flag("front_open"):
		art.front_door.open_door()
	if _flag("lights"):
		art.bulbs.show()
		art.set_cabin_lighting(true)
	else:
		art.set_cabin_lighting(false)
	if _flag("inside_open"):
		_open_inner_door()
	if _flag("evidence"):
		# Evidence room should remain visible and lit after discovery.
		art.set_cabin_lighting(true)
	if _flag("rear_open"):
		back_door_open = true
		_swing_door(art.back_door, 1.58)
	if _flag("wreath_taken") and not _flag("front_open"):
		art.key_item.show()
		art.key_item.set_deferred("collision_layer", 1)
		art.key_item.set_deferred("collision_mask", 1)
	if not _flag("front_open"):
		_tip("Place the wreath on the door and use the hidden key to enter.")
	elif not _flag("lights"):
		_tip("The tree inside needs the Christmas lights.")
	elif not _flag("inside_open"):
		_tip("Find and hang the three stockings.")
	elif not _flag("evidence"):
		_tip("Inspect the back room.")
	else:
		_tip("Use the rear door to continue.")

func _prepare_descent() -> void:
	if descent_ready:
		return
	descent_ready = true
	GameState.skin_color = &"villain" if GameState.controlled_elf == &"villain" else &"green"
	art.rain.emitting = false
	art.window_shadow.hide()
	art.bulbs.visible = not bool(GameState.destroyed_objects.get(&"cabin_pine", false))
	art.set_cabin_lighting(true)
	art.show_mounted_wreath()
	art.front_door.prepare_for_descent()
	_swing_door(art.inside_door, -1.60)
	_swing_door(art.back_door, 1.58)
	for i in range(3):
		var key := "stocking_%d" % i
		if not _flag(key):
			_set_flag(key)
		art.stockings[i].hide()
		art.stockings[i].set_deferred("collision_layer", 0)
		art.hooks[i].set_deferred("collision_layer", 0)
		art.make_mounted_stocking(i, art.hooks[i].global_position)
	_update_hud()
	_tip("Destroy every glowing decoration. Left click to punch.")

func _force_debug_progress() -> void:
	for key in ["wreath_taken", "wreath_placed", "front_open", "lights", "stocking_0", "stocking_1", "stocking_2", "inside_open", "evidence", "rear_open"]:
		_set_flag(key)
	var held := player.held_item as Node3D
	if is_instance_valid(held):
		player.held_item = null
		player.pickup_parent = null
		held.queue_free()
		player.held_item_changed.emit(null)

func _remaining_destruction() -> int:
	var remaining := 0
	for id in DESTRUCTION_IDS:
		if not bool(GameState.destroyed_objects.get(id, false)):
			remaining += 1
	return remaining

func _on_target_destroyed(id: StringName) -> void:
	if id == &"cabin_pine":
		art.bulbs.hide()
	_update_hud()
	if _remaining_destruction() == 0:
		_tip("The Christmas decorations are gone. Return through the forest.")
	else:
		_tip("Keep breaking the glowing decorations · %d remaining." % _remaining_destruction())

func _on_language_changed(_locale: String) -> void:
	_update_hud()
	hint.text = tr(tip)

func _update_hud() -> void:
	var descent := GameState.phase == GameState.Phase.DESCENT
	objective.text = "MAKE SHIT CHRISTMAS" if descent else "MAKE/SHIFT CHRISTMAS"
	objective.add_theme_color_override("font_color", Color(1.0, 0.26, 0.31) if descent else Color.WHITE)
	if descent:
		progress.text = "DESTROYED  %d / %d" % [DESTRUCTION_IDS.size() - _remaining_destruction(), DESTRUCTION_IDS.size()]
		return
	if not _flag("front_open"):
		progress.text = "ENTER THE CABIN"
	elif not _flag("lights"):
		progress.text = "DECORATE THE TREE"
	elif not _flag("inside_open"):
		progress.text = "STOCKINGS  %d / 3" % _placed_stockings()
	elif not _flag("evidence"):
		progress.text = "INSPECT THE BACK ROOM"
	else:
		progress.text = "REAR DOOR"

func _tip(value: String) -> void:
	tip = value
	hint.text = tr(value)

func _play(stream: AudioStream) -> void:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.volume_db = -8.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		sound.bus = &"SFX"
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


# Sustituye la silueta de bloques antigua de la ventana por un reno real.
func _prepare_window_zombie() -> void:
	for old_part in art.window_shadow.get_children():
		if old_part is MeshInstance3D:
			(old_part as MeshInstance3D).hide()
	window_zombie = ZOMBIE_REINDEER.new() as Node3D
	window_zombie.name = "ZombieReindeerAtWindow"
	art.window_shadow.add_child(window_zombie)
	window_zombie.position = Vector3(0.0, -0.65, -0.16)
	window_zombie.rotation.y = PI
	window_zombie.scale = Vector3.ONE * 0.43
	art.window_shadow.hide()


func _trigger_zombie_scare() -> void:
	if reindeer_scare_started or LevelManager.travel_busy:
		return
	reindeer_scare_started = true
	art.window_shadow.show()
	# El sonido golpea a la vez que el reno aparece.
	var sound := AudioStreamPlayer.new()
	sound.name = "ZombieThunder"
	sound.stream = ZOMBIE_THUNDER
	sound.volume_db = -3.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		sound.bus = &"SFX"
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()

	# Cruza rápidamente de lado, en lugar de agrandarse delante de la cámara.
	# El script del reno anima patas, cuello, cabeza y cuerpo durante el cruce.
	var camera := player.get_node_or_null("Head/Camera3D") as Camera3D
	var closeup: Node3D
	if camera != null:
		closeup = ZOMBIE_REINDEER.new() as Node3D
		closeup.name = "ZombieReindeerCloseup"
		camera.add_child(closeup)
		closeup.position = Vector3(-1.45, -0.7, -2.35)
		closeup.rotation.y = PI * 0.5
		closeup.scale = Vector3.ONE * 0.48
		var pass_tween := create_tween().set_parallel(true)
		pass_tween.tween_property(closeup, "position:x", 1.52, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		pass_tween.tween_property(closeup, "position:z", -2.05, 0.32)

	var screen_flash := ColorRect.new()
	screen_flash.name = "ZombieLightningFlash"
	screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Overlay.add_child(screen_flash)
	screen_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_flash.color = Color(0.80, 0.89, 1.0, 0.58)
	var flash_anim := create_tween()
	flash_anim.tween_property(screen_flash, "color:a", 0.0, 0.12)
	await get_tree().create_timer(0.36, false).timeout
	if is_instance_valid(closeup):
		closeup.queue_free()
	if is_instance_valid(art) and is_instance_valid(art.window_shadow):
		art.window_shadow.hide()
	if is_instance_valid(screen_flash):
		screen_flash.queue_free()
