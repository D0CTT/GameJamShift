extends Node3D
## MAKE/SHIFT CHRISTMAS · Level 02 · The Cabin
## Ascend: use the wreath and key to enter, decorate the indoor tree with the
## transferred lights, hang three stockings, discover the dead elves and leave
## through the rear door.
## Descend: preserve the scene and destroy the Christmas targets with fists.

const LEVEL_01 := "res://scenes/levels/level_01/level_01_intro.tscn"
const LEVEL_03 := "res://scenes/levels/level_03/level_03_chase.tscn"
# La transición ocurre al CRUZAR la puerta trasera (z=-16.2),
# no dos metros después, donde antes se veía un corte del escenario.
const REAR_EXIT_CROSS_Z := -17.05
const REAR_EXIT_HALF_WIDTH := 1.30
const ART := preload("res://scripts/levels/level_02_art.gd")
const REAR_PINE := preload("res://scenes/art/level_01/snow_pine.tscn")
const REAR_TRACK_PREVIEW := preload("res://scripts/levels/level_03_track.gd")
const LEVEL01_ART := preload("res://scenes/art/level_01/level_01_art.tscn")
const REAR_ROCK := preload("res://scenes/art/level_01/snow_rock.tscn")
const FRONT_FOREST_SHADE := preload("res://shaders/cabin_forest_transition.gdshader")
const CABIN_SEAM := preload("res://scripts/components/cabin_mountain_seam.gd")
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
		# La puerta trasera está en z=-16.2. Al caminar 0.85 m más
		# cruzamos la escena (no al pulsar E). En el nivel 3 el mismo
		# punto es z=+2.95, pues su cabaña está desplazada +20 m.
		if back_door_open and _flag("rear_open") and _flag("evidence") and player.global_position.z <= REAR_EXIT_CROSS_Z and absf(player.global_position.x) <= REAR_EXIT_HALF_WIDTH:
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

# La llave NO aparece al recoger la corona. Se desprende al colgarla.
func _reveal_key() -> void:
	if not _flag("wreath_placed") or _flag("wreath_taken"):
		return
	var key := art.key_item
	if not is_instance_valid(key):
		return
	_set_flag("wreath_taken")
	# Desactivar la interacción durante la caída: el jugador no puede cogerla
	# del aire ni hacer que el objeto bloquee el camino.
	key.collision_layer = 0
	key.collision_mask = 0
	key.position = Vector3(0.38, 1.53, -3.10)
	key.rotation_degrees = Vector3(-12.0, 0.0, -32.0)
	key.show()
	_animate_key_drop(key)


func _animate_key_drop(key: StaticBody3D) -> void:
	# La llave sale de la corona, cae frente a la puerta y rebota suavemente.
	var fall := create_tween().set_parallel(true)
	fall.tween_property(key, "position", Vector3(0.36, 0.12, -2.82), 0.56).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(key, "rotation_degrees", Vector3(0.0, 0.0, 22.0), 0.56)
	await fall.finished
	if not is_instance_valid(key) or GameState.phase != GameState.Phase.ASCENT:
		return
	_play(KNOCK)
	var bounce := create_tween()
	bounce.tween_property(key, "position:y", 0.23, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bounce.tween_property(key, "position:y", 0.12, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await bounce.finished
	if not is_instance_valid(key):
		return
	key.rotation_degrees = Vector3.ZERO
	# La llave vuelve a ser un objeto normal, recogible con E.
	key.set_deferred("collision_layer", 1)
	key.set_deferred("collision_mask", 1)
	_tip("The key fell from the wreath. Pick it up and unlock the door.")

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
		_reveal_key()
		_tip("The wreath is in place. Something fell from it...")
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
	_unblock_rear_exit()
	_play(BELL)
	_tip("Head through the rear door.")
	_update_hud()
	# La escena cambia al cruzar el umbral, no al pulsar E.


func _unblock_rear_exit() -> void:
	# El bosque original tenía un muro invisible 4 m detrás de la puerta.
	# No debe interceptar el camino abierto hacia la montaña.
	var barrier := art.get_node_or_null("Forest/InvisibleRearBarrier") as StaticBody3D
	if barrier != null:
		barrier.set_deferred("collision_layer", 0)
		barrier.set_deferred("collision_mask", 0)

# Level 2 previously ended in fog beyond its rear forest boundary. Give the
# open doorway a snowy road and mountain silhouettes consistent with Level 3.
# These are distant visuals; the actual seam is traversed before the barrier.
func _build_rear_mountain_view() -> void:
	# El bosque anterior de nivel 2 terminaba en una fila de 12 pinos
	# (RearTree) que NO existían al entrar al nivel 3. Algunos incluso
	# atravesaban el eje del sendero. Esconderlos, junto con la fila de
	# ForestTree de esta salida, evita el salto de geometría.
	var forest := art.get_node_or_null("Forest") as Node3D
	if forest != null:
		var old_back_path := forest.get_node_or_null("BackPath") as Node3D
		if old_back_path != null:
			old_back_path.hide() # La montaña dibuja ahora el suelo idéntico.
		for child in forest.get_children():
			if not (child is Node3D):
				continue
			var piece := child as Node3D
			var label := String(piece.name)
			if label.begins_with("RearTree"):
				piece.hide()
			elif label.begins_with("ForestTree_") and piece.position.z < -13.5:
				piece.hide()
			elif label.begins_with("SnowRock") and piece.position.z < -13.5:
				piece.hide()

	# No recreamos la montaña con cajas sueltas: reutilizamos EXACTAMENTE
	# el terreno, los bordes, los pinos, las rocas y las antorchas reales
	# del nivel 3, desplazados 20 m en Z. Es SOLO una vista previa: su
	# colisión queda apagada para no alterar las misiones del nivel 2.
	var preview := REAR_TRACK_PREVIEW.new() as Node3D
	preview.name = "RearLevel03View"
	preview.position.z = -20.0
	add_child(preview)
	for node in preview.find_children("*", "CollisionObject3D", true, false):
		var collider := node as CollisionObject3D
		if collider != null:
			collider.collision_layer = 0
			collider.collision_mask = 0
			if String(collider.name).begins_with("Snowman"):
				collider.set_process(false)


# Mantener la salida de la cabaña fiel al FINAL real del nivel 1.
# Los dos exteriores usan el mismo origen, con desplazamiento +31.30 en Z.
# No se deben sumar los pinos propios del bosque original de nivel 2:
# provocaban árboles que desaparecían al volver al nivel 1.
func _build_front_dark_forest() -> void:
	var forest := art.get_node_or_null("Forest") as Node3D
	if forest == null or forest.has_node("Level01MatchingForest"):
		return

	# Ocultar toda la vegetación AJENA al nivel 1 en la zona delantera.
	# EntranceTree no se ocultaba antes, aunque se veía al salir por la puerta.
	for child in forest.get_children():
		if not (child is Node3D):
			continue
		var obj := child as Node3D
		var tree_name := String(obj.name)
		if tree_name.begins_with("EntranceTree") or tree_name.begins_with("PathPine_"):
			obj.hide()
		elif tree_name.begins_with("ForestTree_") and obj.position.z > -3.75:
			obj.hide()
		elif tree_name.begins_with("SnowRock") and obj.position.z > -3.75:
			obj.hide()

	var corridor := Node3D.new()
	corridor.name = "Level01MatchingForest"
	forest.add_child(corridor)

	# El suelo del bosque de nivel 1 va de z=-40 a -6.
	# En las coordenadas del nivel 2 equivale a -8.70 .. +25.30.
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.63, 0.73, 0.82)
	snow.roughness = 1.0
	var ground := MeshInstance3D.new()
	ground.name = "ForestSnowExtension"
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(12.0, 0.18, 34.0)
	ground.mesh = ground_mesh
	ground.material_override = snow
	ground.position = Vector3(0.0, -0.085, 8.30)
	corridor.add_child(ground)

	# Copia exacta del orden de llamadas aleatorias del nivel 1.
	# Los árboles exteriores están medio metro detrás de los interiores.
	var rng := RandomNumberGenerator.new()
	rng.seed = 518
	for i in range(13):
		for side in [-1, 1]:
			var side_x: float = float(side)
			var inner_x: float = side_x * rng.randf_range(2.15, 3.0)
			var inner_height: float = rng.randf_range(2.4, 3.4)
			_add_matching_front_pine(corridor, Vector3(inner_x, 0.0, 23.80 - float(i) * 1.7), inner_height)
			var outer_x: float = side_x * rng.randf_range(4.0, 5.2)
			var outer_height: float = rng.randf_range(2.8, 4.0)
			_add_matching_front_pine(corridor, Vector3(outer_x, 0.0, 23.30 - float(i) * 1.7), outer_height)

	# Además el nivel 1 tiene pinos grandes de fondo EDITABLES en Level01Art.
	# Reutilizar sus nodos originales (posición, escala y rotación idénticas)
	# evita inventar una segunda fila de pinos junto a la cabaña.
	var original_art := LEVEL01_ART.instantiate() as Node3D
	if original_art != null:
		var pines := original_art.get_node_or_null("Pines") as Node3D
		if pines != null:
			original_art.remove_child(pines)
			corridor.add_child(pines)
			pines.position = pines.position + Vector3(0.0, 0.0, 31.30)
			for pine in pines.get_children():
				if pine is Node3D and (pine as Node3D).position.z > -6.0:
					pine.queue_free()
		original_art.free()

	# En Level01Intro.tscn el brillo del bosque vale 0.10.
	# Aplicar el mismo a los materiales propios del acceso de la cabaña.
	_shade_front_forest(forest)


func _add_matching_front_pine(parent: Node3D, at: Vector3, height: float) -> void:
	var tree := REAR_PINE.instantiate() as Node3D
	tree.position = at
	tree.scale = Vector3.ONE * (height / 3.0)
	parent.add_child(tree)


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
					material.set_shader_parameter("deep_brightness", 0.10)
					front_forest_materials[color] = material
				visual.material_override = front_forest_materials[color] as ShaderMaterial
	for child in root.get_children():
		_shade_front_forest(child)

# Depth changes only while the player is outside, toward the level-1 forest.
# Inside the cabin (negative Z), original lighting and fog are restored.
func _update_dark_forest_atmosphere() -> void:
	if exterior_environment == null:
		return
	var front: float = smoothstep(0.0, 1.0, clampf((player.global_position.z + 3.7) / 3.4, 0.0, 1.0))
	# Gradual lighting change as the player walks through the rear doorway.
	# At z=-17.05 the values match the level-3 environment exactly.
	var rear: float = 0.0
	if back_door_open or GameState.phase == GameState.Phase.DESCENT:
		rear = smoothstep(0.0, 1.0, clampf((-player.global_position.z - 16.0) / 1.05, 0.0, 1.0))
	var ambient: float = lerpf(0.27, 0.065, front)
	var moon_energy: float = lerpf(0.29, 0.035, front)
	var fog_density: float = lerpf(0.014, 0.055, front)
	var fog_color: Color = Color(0.08, 0.13, 0.19).lerp(Color(0.008, 0.013, 0.025), front)
	var backdrop: Color = Color(0.035, 0.057, 0.085).lerp(Color(0.012, 0.020, 0.034), front)
	exterior_environment.ambient_light_energy = lerpf(ambient, 0.54, rear)
	exterior_environment.fog_density = lerpf(fog_density, 0.022, rear)
	exterior_environment.fog_light_color = fog_color.lerp(Color(0.17, 0.24, 0.34), rear)
	exterior_environment.background_color = backdrop.lerp(Color(0.055, 0.083, 0.132), rear)
	exterior_environment.ambient_light_color = Color(0.48, 0.60, 0.79).lerp(Color(0.54, 0.67, 0.89), rear)
	cabin_moon.light_energy = lerpf(moon_energy, 0.8, rear)
	cabin_moon.light_color = Color(0.65, 0.77, 1.0).lerp(Color(0.71, 0.81, 1.0), rear)
	cabin_moon.rotation_degrees = Vector3(-46.0, -26.0, 0.0).lerp(Vector3(-42.0, -38.0, 0.0), rear)

func _on_held_item_changed(_item: Node3D) -> void:
	# Colocar la corona es el único evento que revela la llave.
	pass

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
		_unblock_rear_exit()
	if _flag("wreath_placed") and _flag("wreath_taken") and not _flag("front_open"):
		# En un regreso, la llave queda en el suelo donde cayó, no suspendida.
		art.key_item.position = Vector3(0.36, 0.12, -2.82)
		art.key_item.rotation_degrees = Vector3.ZERO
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
