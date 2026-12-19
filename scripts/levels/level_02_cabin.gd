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
const GAMEPAD := preload("res://scripts/input/gamepad_controls.gd")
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
var puzzle_items: Array[StaticBody3D] = []
var hearth_fire: Node3D
var hearth_coal: Node3D
var hearth_embers: Node3D
var rear_snow: Node3D
var dialogue_panel: PanelContainer
var dialogue_label: Label
var dialogue_tween: Tween
var dialogue_queue: Array[String] = []
var dialogue_is_playing := false
var dialogue_recent: Dictionary = {}
var rain_started := false
var stocking_control_hint: PanelContainer
var stocking_hint_text: Label
var stocking_hint_key: Label
var nutcracker_scare_active: bool = false
# A statue-like enemy: motion is allowed only while it is out of the player's sight.
var stalking_nutcracker: Node3D
var nutcracker_cooldown: float = 0.0
var nutcracker_unseen_time: float = 0.0
# Entrando por la puerta principal y mirando al interior: rincón izquierdo.
const NUTCRACKER_HOME := Vector3(-2.55, 0.02, -5.95)
# Movimiento deliberadamente lento; no reacciona al instante al dejar de mirarlo.
const NUTCRACKER_SPEED: float = 0.52
const NUTCRACKER_UNSEEN_DELAY: float = 1.05
const PICKUP_SCRIPT = preload("res://scripts/components/pickup.gd")
const ACTION_SCRIPT = preload("res://scripts/components/cabin_action.gd")

func _ready() -> void:
	GameState.current_level = 2
	# Create a scene-local environment so exterior fog does not mutate other levels.
	exterior_environment = cabin_world.environment.duplicate() as Environment
	cabin_world.environment = exterior_environment
	add_child(RETRO.instantiate())
	_build_rear_mountain_view()
	_build_front_dark_forest()
	_prepare_window_zombie()
	_setup_hearth()
	# The old full-width Hint label is superseded by the Level 1 subtitle card.
	hint.hide()
	_build_dialogue_ui()
	_build_stocking_controls()
	progress.hide()
	objective.hide()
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
	_update_stocking_controls()
	if last_phase != GameState.phase:
		last_phase = GameState.phase
		if GameState.phase == GameState.Phase.DESCENT:
			_prepare_descent()
		_update_hud()
	if leaving or LevelManager.travel_busy:
		return
	if GameState.phase == GameState.Phase.ASCENT:
		if not rain_started and not _flag("front_open") and player.global_position.z < -1.6:
			_start_rain()
		_update_nutcracker_stalker(_delta)
		# The first scare happens as soon as the front door opens.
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
		_tip("Those decorations... I feel an urge to tear them apart.")
		return
	match action:
		&"hearth":
			if not _try_hang_near_fireplace():
				_use_hearth()
		&"loose_match":
			_combine_match()
		&"pine":
			_place_lights()
		&"wreath_hook":
			_place_wreath()
		&"front_door":
			_open_front_door()
		&"inside_door":
			if not _flag("melted"):
				_tip("Snow is wedged under this door... strange, this close to the fireplace.")
			else:
				_open_inner_door()
		&"rear_door":
			if not _flag("evidence"):
				_tip("I can't leave without knowing what happened back there.")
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
		_tip("The tree is inside. I should find my way in.")
		return
	if _held_id() != &"powered_lights":
		_tip("The tree in there could use the lights I found.")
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
		_tip("Much better. It almost feels like Christmas.")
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
	_tip("Was that a key?")

func _place_wreath() -> void:
	if _flag("wreath_placed"):
		_tip("The wreath is already hanging.")
		return
	if _held_id() != &"cabin_wreath":
		_tip("A wreath belongs on a door, not the ground.")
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
		_knock_three()
		_update_hud()

func _open_front_door() -> void:
	if _flag("front_open"):
		_tip("The cabin door is already open.")
		return
	if not _flag("wreath_placed"):
		_tip("The door looks strangely bare without that wreath.")
		return
	if _held_id() != &"cabin_key":
		_tip("Wasn't there a key near the wreath?")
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
		GameState.skin_color = &"green"
		art.rain.emitting = false
		art.front_door.open_door()
		_play(BELL)
		_update_hud()
		# Door finishes swinging open while the Nutcracker appears behind it.
		if not _flag("nutcracker_seen"):
			_trigger_giant_nutcracker()


# A contextual assist, not an objective list: E hangs a carried stocking
# when the elf is near and facing the mantel, even if the ray hits stone.
func try_cabin_context_interact(p: Node, carrying_priority: bool = false) -> bool:
	if p != player or leaving or LevelManager.travel_busy or GameState.phase != GameState.Phase.ASCENT:
		return false
	if carrying_priority:
		return _try_hang_near_fireplace()
	if is_instance_valid(player.held_item):
		return false
	var camera: Camera3D = player.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null:
		return false
	var view: Vector3 = -camera.global_transform.basis.z
	for stocking in art.stockings:
		if not is_instance_valid(stocking) or not stocking.visible:
			continue
		if bool(stocking.get("available")) == false:
			continue
		var to_boot: Vector3 = stocking.global_position - camera.global_position
		if to_boot.length() > 1.65 or to_boot.length() < 0.01:
			continue
		if view.dot(to_boot.normalized()) < 0.30:
			continue
		return player.try_pickup(stocking)
	return false


func _nearest_free_stocking_hook() -> int:
	var best_index: int = -1
	var best_distance: float = 100.0
	var view_direction: Vector3 = -player.global_transform.basis.z
	view_direction.y = 0.0
	view_direction = view_direction.normalized()
	for index in range(3):
		if _flag("stocking_%d" % index):
			continue
		var hook_position: Vector3 = art.hooks[index].global_position
		var delta: Vector3 = hook_position - player.global_position
		delta.y = 0.0
		var distance: float = delta.length()
		if distance > 2.85 or distance < 0.12:
			continue
		if view_direction.dot(delta.normalized()) < 0.05:
			continue
		if distance < best_distance:
			best_index = index
			best_distance = distance
	return best_index


func _try_hang_near_fireplace() -> bool:
	if not String(_held_id()).begins_with("cabin_stocking_"):
		return false
	var index: int = _nearest_free_stocking_hook()
	if index == -1:
		return false
	_place_stocking(index)
	return true


func _build_stocking_controls() -> void:
	stocking_control_hint = PanelContainer.new()
	stocking_control_hint.name = "StockingControlHint"
	stocking_control_hint.anchor_left = 0.40
	stocking_control_hint.anchor_right = 0.60
	stocking_control_hint.anchor_top = 0.755
	stocking_control_hint.anchor_bottom = 0.797
	stocking_control_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.11, 0.09, 0.87)
	style.border_color = Color(0.77, 0.61, 0.30, 0.84)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	stocking_control_hint.add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	stocking_control_hint.add_child(row)
	stocking_hint_key = Label.new()
	stocking_hint_key.text = " E "
	stocking_hint_key.add_theme_color_override("font_color", Color(0.98, 0.80, 0.46))
	stocking_hint_key.add_theme_font_size_override("font_size", 24)
	row.add_child(stocking_hint_key)
	stocking_hint_text = Label.new()
	stocking_hint_text.text = "HANG STOCKING"
	stocking_hint_text.add_theme_color_override("font_color", Color(0.99, 0.94, 0.82))
	stocking_hint_text.add_theme_font_size_override("font_size", 20)
	row.add_child(stocking_hint_text)
	$Overlay.add_child(stocking_control_hint)
	stocking_control_hint.hide()


func _update_stocking_controls() -> void:
	if not is_instance_valid(stocking_control_hint) or not is_instance_valid(art):
		return
	# Update every frame so keyboard/mouse ↔ controller changes are immediate.
	if is_instance_valid(stocking_hint_key):
		stocking_hint_key.text = " %s " % (GAMEPAD.confirm_name() if GAMEPAD.using_gamepad() else "E")
		stocking_hint_key.add_theme_font_size_override("font_size", 18 if GAMEPAD.using_gamepad() and GAMEPAD.is_playstation() else 24)
	var is_carrying: bool = String(_held_id()).begins_with("cabin_stocking_")
	var showing: bool = is_carrying and _flag("lights") and GameState.phase == GameState.Phase.ASCENT
	for i in range(3):
		var hook_visual: MeshInstance3D = art.hooks[i].get_node_or_null("HookTip") as MeshInstance3D
		if is_instance_valid(hook_visual):
			hook_visual.visible = showing and not _flag("stocking_%d" % i)
	stocking_control_hint.visible = showing and _nearest_free_stocking_hook() >= 0


func _place_stocking(index: int) -> void:
	if index < 0 or index >= 3:
		return
	var key := "stocking_%d" % index
	if _flag(key):
		_tip("This stocking is already hanging.")
		return
	if not _flag("lights"):
		_tip("It is too dark to see the hooks clearly...")
		return
	var item_id := _held_id()
	if not String(item_id).begins_with("cabin_stocking_"):
		_tip("One of these stockings would look nice by the fireplace.")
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
		# First hung stocking gives coal, second the box, third the loose match.
		# Store the association so reconstruction never changes the reward.
		GameState.cabin_flags["reward_slot_%d" % index] = _placed_stockings() - 1
		art.hooks[index].set_deferred("collision_layer", 0)
		var appearance_index := int(String(item_id).trim_prefix("cabin_stocking_"))
		art.make_mounted_stocking(index, art.hooks[index].global_position, appearance_index)
		_play(BELL)
		# Each stocking reveals ONE different object immediately.
		# Nothing is awarded from a common pile at the third stocking.
		_reveal_stocking_reward(index, true)
		match _placed_stockings():
			1:
				_tip("Coal? Someone left this inside a Christmas stocking.")
			2:
				pass # The new item on the floor is enough feedback.
			3:
				_play(SUCCESS)
				_tip("Just one match... maybe that old box wasn't so useless.")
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
	_tip("That room... I have a bad feeling about it.")
	_update_hud()

func _inspect_evidence() -> void:
	if not _flag("inside_open"):
		return
	if _flag("evidence"):
		_tip("They are all dead... I need to get out of here.")
		return
	_set_flag("evidence")
	_play(KNOCK)
	_tip("No... the other elves. What happened here?")
	_update_hud()

func _open_rear_door() -> void:
	if back_door_open:
		return
	back_door_open = true
	_set_flag("rear_open")
	_swing_door(art.back_door, 1.58)
	_unblock_rear_exit()
	_play(BELL)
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
		# The scene may be reconstructed after travel; don't lose the stalker.
		if _flag("nutcracker_seen") and GameState.phase == GameState.Phase.ASCENT:
			# Si ya alcanzó al elfo, solo queda como figura inmóvil.
			_spawn_nutcracker_stalker()
	if _flag("lights"):
		art.bulbs.show()
		art.set_cabin_lighting(true)
	else:
		art.set_cabin_lighting(false)
	for i in range(3):
		if _flag("stocking_%d" % i):
			art.stockings[i].hide()
			art.stockings[i].collision_layer = 0
			art.hooks[i].collision_layer = 0
			art.make_mounted_stocking(i, art.hooks[i].global_position)
	for index in range(3):
		if _flag("stocking_%d" % index):
			_reveal_stocking_reward(index, false)
	if _flag("fire"):
		hearth_fire.show()
		rear_snow.hide()
		_set_flag("melted")
	_update_hearth_coal_visual()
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
		_tip("A cabin... Maybe there's still a little Christmas left in there.")
	# Other hints appear only when the player interacts with the relevant puzzle.

func _prepare_descent() -> void:
	if descent_ready:
		return
	descent_ready = true
	_remove_nutcracker_stalker()
	dialogue_queue.clear()
	hearth_fire.show()
	_update_hearth_coal_visual()
	rear_snow.hide()
	for item in puzzle_items:
		if is_instance_valid(item):
			item.hide()
			item.collision_layer = 0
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
	_tip("All this Christmas cheer... I want it gone.")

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
		_tip("Nothing left here. Back through the forest...")

# Level 2 uses the exact palette, card position and typography from the
# Level 1 elf dialogue: warm ivory text, gold speaker, evergreen card, red trim.
# Runtime creation avoids changing the cabin scene or its gameplay nodes.
func _on_language_changed(_locale: String) -> void:
	_update_hud()
	if is_instance_valid(dialogue_label) and not tip.is_empty():
		dialogue_label.text = tr(tip)

func _update_hud() -> void:
	# Preserve the original gameplay state, but no objective/progress checklist.
	var descent := GameState.phase == GameState.Phase.DESCENT
	objective.text = "MAKE SHIT CHRISTMAS" if descent else "MAKE/SHIFT CHRISTMAS"
	objective.add_theme_color_override("font_color", Color(1.0, 0.26, 0.31) if descent else Color.WHITE)
	if descent:
		progress.text = "DESTROYED  %d / %d" % [DESTRUCTION_IDS.size() - _remaining_destruction(), DESTRUCTION_IDS.size()]
		return
	if not _flag("front_open"):
		progress.text = "THE CABIN"
	elif not _flag("lights"):
		progress.text = "THE TREE"
	elif not _flag("melted"):
		progress.text = "THE FIREPLACE"
	elif not _flag("evidence"):
		progress.text = "THE BACK ROOM"
	else:
		progress.text = "THE WAY OUT"

# Enqueue elf thoughts so arrival/rain/knocks never interrupt each other.
# Gameplay is never blocked; repeated prompts are softly deduplicated.
func _tip(value: String) -> void:
	if value.is_empty() or not is_instance_valid(dialogue_panel):
		return
	if dialogue_is_playing and tip == value:
		return
	if dialogue_queue.has(value):
		return
	var now := Time.get_ticks_msec()
	if dialogue_recent.has(value) and now - int(dialogue_recent[value]) < 15000:
		return
	if dialogue_queue.size() >= 2:
		dialogue_queue.pop_front()
	dialogue_queue.append(value)
	if not dialogue_is_playing:
		_play_dialogue_queue()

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
		old_part.hide()
		old_part.queue_free()
	window_zombie = _make_nutcracker(false)
	window_zombie.name = "NutcrackerAtWindow"
	art.window_shadow.add_child(window_zombie)
	window_zombie.position = Vector3(0.0, -0.70, -0.10)
	window_zombie.rotation.y = PI
	window_zombie.scale = Vector3.ONE * 0.42
	art.window_shadow.hide()


# Short door jumpscare, then the SAME model stays in the room and stalks
# only while the player isn't watching. No face close-up or forced tilt.
func _trigger_giant_nutcracker() -> void:
	if reindeer_scare_started or LevelManager.travel_busy or _flag("nutcracker_seen"):
		return
	reindeer_scare_started = true
	nutcracker_scare_active = true
	_set_flag("nutcracker_seen")
	dialogue_queue.clear()
	if is_instance_valid(dialogue_panel):
		dialogue_panel.hide()
	player.set_controls_enabled(false)
	# A short opening beat is enough to get the door out of the camera's way.
	await get_tree().create_timer(0.19, false).timeout
	if not is_inside_tree() or not is_instance_valid(player) or GameState.phase != GameState.Phase.ASCENT:
		return

	var giant: Node3D = _new_stalker_visual()
	giant.name = "GiantNutcrackerDoorScreamer"
	add_child(giant)
	var door_origin: Vector3 = art.front_door.global_position
	giant.global_position = door_origin + Vector3(0.0, 0.02, -3.48)
	giant.scale = Vector3.ONE * 1.29
	_face_nutcracker_at(giant, door_origin)

	var original_camera: Camera3D = player.get_node_or_null("Head/Camera3D") as Camera3D
	var scare_camera := Camera3D.new()
	scare_camera.name = "NutcrackerDoorCamera"
	scare_camera.fov = 90.0
	scare_camera.near = 0.05
	add_child(scare_camera)
	scare_camera.global_position = door_origin + Vector3(0.0, 1.48, -0.50)
	scare_camera.look_at(giant.global_position + Vector3.UP * 1.42, Vector3.UP)
	scare_camera.make_current()
	_play_nutcracker_sting()
	var flash: ColorRect = _nutcracker_flash()

	# The entire silhouette rushes the camera, with no separate face shot.
	await get_tree().create_timer(0.16, false).timeout
	if is_instance_valid(giant):
		var lunge := create_tween().set_parallel(true)
		lunge.tween_property(giant, "global_position:z", door_origin.z - 2.20, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		lunge.tween_property(giant, "scale", Vector3.ONE * 1.39, 0.20)
		await lunge.finished
	if not is_inside_tree():
		return
	if is_instance_valid(original_camera):
		original_camera.make_current()
	if is_instance_valid(scare_camera):
		scare_camera.queue_free()
	if is_instance_valid(flash):
		flash.queue_free()
	# Keep the visual alive: it becomes a statue that can approach from behind.
	if is_instance_valid(giant) and GameState.phase == GameState.Phase.ASCENT:
		stalking_nutcracker = giant
		stalking_nutcracker.name = "NutcrackerStalker"
		stalking_nutcracker.global_position = NUTCRACKER_HOME
		stalking_nutcracker.scale = Vector3.ONE * 1.25
		_face_nutcracker_at(stalking_nutcracker, door_origin)
		nutcracker_unseen_time = 0.0
		nutcracker_cooldown = 2.3
	elif is_instance_valid(giant):
		giant.queue_free()
	player.set_controls_enabled(true)
	nutcracker_scare_active = false
	_tip("It's so dark inside... That tree looks familiar.")


func _new_stalker_visual() -> Node3D:
	var original: Node3D = art.get_node_or_null("References/Nutcracker") as Node3D
	var giant: Node3D
	if is_instance_valid(original):
		giant = original.duplicate() as Node3D
		original.hide() # Only the stalking version should remain after the reveal.
	else:
		giant = _make_nutcracker(true)
	# The decorative original is left untouched.
	for part in giant.get_children():
		if part is MeshInstance3D and String(part.name).begins_with("Eye"):
			(part as MeshInstance3D).material_override = _make_material(Color(0.96, 0.10, 0.07), true)
	return giant


func _face_nutcracker_at(nutcracker: Node3D, target: Vector3) -> void:
	var on_level: Vector3 = Vector3(target.x, nutcracker.global_position.y, target.z)
	if nutcracker.global_position.distance_squared_to(on_level) > 0.05:
		# Godot's look_at orthonormalizes the basis; preserve the giant scale.
		var retained_scale: Vector3 = nutcracker.scale
		nutcracker.look_at(on_level, Vector3.UP, true)
		nutcracker.scale = retained_scale


func _spawn_nutcracker_stalker() -> void:
	if is_instance_valid(stalking_nutcracker) or GameState.phase != GameState.Phase.ASCENT:
		return
	stalking_nutcracker = _new_stalker_visual()
	stalking_nutcracker.name = "NutcrackerStalker"
	add_child(stalking_nutcracker)
	stalking_nutcracker.global_position = NUTCRACKER_HOME
	stalking_nutcracker.scale = Vector3.ONE * 1.25
	_face_nutcracker_at(stalking_nutcracker, art.front_door.global_position)
	nutcracker_unseen_time = 0.0
	nutcracker_cooldown = 2.3


func _remove_nutcracker_stalker() -> void:
	if is_instance_valid(stalking_nutcracker):
		stalking_nutcracker.queue_free()
	stalking_nutcracker = null
	nutcracker_unseen_time = 0.0
	var original: Node3D = art.get_node_or_null("References/Nutcracker") as Node3D
	if is_instance_valid(original):
		original.show()


# La figura se congela incluso si el jugador mira su torso (no solo la cabeza).
func _nutcracker_is_watched() -> bool:
	var camera: Camera3D = player.get_node_or_null("Head/Camera3D") as Camera3D
	if camera == null or not is_instance_valid(stalking_nutcracker):
		return false
	var eye_position: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	for height in [1.15, 1.95]:
		var sample: Vector3 = stalking_nutcracker.global_position + Vector3.UP * float(height)
		var offset: Vector3 = sample - eye_position
		if offset.length_squared() < 0.01:
			return true
		if forward.dot(offset.normalized()) < 0.57 or not camera.is_position_in_frustum(sample):
			continue
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye_position, sample, 1, [player.get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return true
	return false


func _update_nutcracker_stalker(delta: float) -> void:
	# Tras el primer susto por la espalda, queda para siempre inmóvil.
	if _flag("nutcracker_finished") or not is_instance_valid(stalking_nutcracker) or nutcracker_scare_active:
		return
	if _flag("evidence") or not _flag("front_open") or not bool(player.get("controls_enabled")):
		return
	# No sale de la sala principal ni interrumpe el recorrido de los puzles.
	var player_pos: Vector3 = player.global_position
	if player_pos.z > -4.55 or player_pos.z < -11.55 or absf(player_pos.x) > 3.00:
		nutcracker_unseen_time = 0.0
		return
	if _nutcracker_is_watched():
		nutcracker_unseen_time = 0.0
		return
	nutcracker_cooldown = maxf(0.0, nutcracker_cooldown - delta)
	nutcracker_unseen_time += delta
	if nutcracker_cooldown > 0.0 or nutcracker_unseen_time < NUTCRACKER_UNSEEN_DELAY:
		return

	# Se aproxima despacio hacia la espalda del elfo sin teletransportarse.
	var behind: Vector3 = player_pos + player.global_transform.basis.z * 0.82
	behind.x = clampf(behind.x, -2.35, 2.35)
	behind.z = clampf(behind.z, -10.90, -4.75)
	behind.y = NUTCRACKER_HOME.y
	var step: Vector3 = behind - stalking_nutcracker.global_position
	step.y = 0.0
	if step.length_squared() > 0.0001:
		stalking_nutcracker.global_position += step.normalized() * minf(step.length(), NUTCRACKER_SPEED * delta)
		_face_nutcracker_at(stalking_nutcracker, player_pos)

	var to_enemy: Vector3 = stalking_nutcracker.global_position - player_pos
	to_enemy.y = 0.0
	var back_direction: Vector3 = player.global_transform.basis.z
	back_direction.y = 0.0
	if to_enemy.length() < 1.12 and to_enemy.length_squared() > 0.0001 and back_direction.normalized().dot(to_enemy.normalized()) > 0.22:
		_trigger_nutcracker_back_scare()


func _play_nutcracker_sting() -> void:
	var sting := AudioStreamPlayer.new()
	sting.name = "NutcrackerSting"
	sting.stream = ZOMBIE_THUNDER
	sting.volume_db = -2.0
	if AudioServer.get_bus_index(&"SFX") >= 0:
		sting.bus = &"SFX"
	add_child(sting)
	sting.finished.connect(sting.queue_free)
	sting.play()


func _nutcracker_flash() -> ColorRect:
	var flash := ColorRect.new()
	flash.name = "NutcrackerFlash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Overlay.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(0.92, 0.11, 0.10, 0.29)
	create_tween().tween_property(flash, "color:a", 0.0, 0.16)
	return flash


func _trigger_nutcracker_back_scare() -> void:
	if nutcracker_scare_active or _flag("nutcracker_finished") or not is_instance_valid(stalking_nutcracker):
		return
	# Se marca ANTES del await, así tampoco se repite al recargar la escena.
	_set_flag("nutcracker_finished")
	nutcracker_scare_active = true
	player.set_controls_enabled(false)
	dialogue_queue.clear()
	if is_instance_valid(dialogue_panel):
		dialogue_panel.hide()
	var original_camera: Camera3D = player.get_node_or_null("Head/Camera3D") as Camera3D
	var scare_camera := Camera3D.new()
	scare_camera.name = "NutcrackerBehindCamera"
	scare_camera.fov = 96.0
	scare_camera.near = 0.05
	add_child(scare_camera)
	var away: Vector3 = player.global_position - stalking_nutcracker.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	scare_camera.global_position = stalking_nutcracker.global_position + away.normalized() * 2.35 + Vector3.UP * 1.45
	scare_camera.look_at(stalking_nutcracker.global_position + Vector3.UP * 1.45, Vector3.UP)
	scare_camera.make_current()
	_play_nutcracker_sting()
	var flash: ColorRect = _nutcracker_flash()
	await get_tree().create_timer(0.52, false).timeout
	if not is_inside_tree():
		return
	if is_instance_valid(original_camera):
		original_camera.make_current()
	if is_instance_valid(scare_camera):
		scare_camera.queue_free()
	if is_instance_valid(flash):
		flash.queue_free()
	if GameState.phase == GameState.Phase.ASCENT and is_instance_valid(stalking_nutcracker):
		# Se retira a la esquina de entrada y no vuelve a moverse ni atacar.
		stalking_nutcracker.global_position = NUTCRACKER_HOME
		_face_nutcracker_at(stalking_nutcracker, art.front_door.global_position)
		nutcracker_unseen_time = 0.0
		nutcracker_cooldown = 0.0
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	nutcracker_scare_active = false


func _make_nutcracker(scary: bool) -> Node3D:
	var root := Node3D.new()
	var coat_color := Color(0.67, 0.08, 0.11)
	var gold_color := Color(0.86, 0.70, 0.25)
	var skin_color := Color(0.86, 0.71, 0.56)
	var dark_color := Color(0.08, 0.08, 0.09)
	var white_color := Color(0.93, 0.93, 0.90)
	var eye_color := Color(0.92, 0.12, 0.12) if scary else Color(0.08, 0.08, 0.09)
	var eye_energy := 2.3 if scary else 1.0

	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.0, 0.16, 0.0), Vector3(0.24, 0.32, 0.22), "Stand")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(-0.12, 0.46, 0.0), Vector3(0.11, 0.28, 0.11), "BootL")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.12, 0.46, 0.0), Vector3(0.11, 0.28, 0.11), "BootR")
	_add_mesh(root, BoxMesh.new(), _make_material(white_color), Vector3(-0.12, 0.69, 0.0), Vector3(0.09, 0.20, 0.09), "LegL")
	_add_mesh(root, BoxMesh.new(), _make_material(white_color), Vector3(0.12, 0.69, 0.0), Vector3(0.09, 0.20, 0.09), "LegR")
	_add_mesh(root, BoxMesh.new(), _make_material(coat_color), Vector3(0.0, 1.00, 0.0), Vector3(0.42, 0.50, 0.28), "Torso")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.0, 1.00, 0.15), Vector3(0.05, 0.38, 0.03), "Belt")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(-0.29, 1.07, 0.0), Vector3(0.09, 0.30, 0.09), "ArmL")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.29, 1.07, 0.0), Vector3(0.09, 0.30, 0.09), "ArmR")
	_add_mesh(root, SphereMesh.new(), _make_material(skin_color), Vector3(-0.29, 0.86, 0.0), Vector3(0.08, 0.08, 0.08), "HandL")
	_add_mesh(root, SphereMesh.new(), _make_material(skin_color), Vector3(0.29, 0.86, 0.0), Vector3(0.08, 0.08, 0.08), "HandR")
	_add_mesh(root, BoxMesh.new(), _make_material(skin_color), Vector3(0.0, 1.46, 0.0), Vector3(0.31, 0.30, 0.28), "Head")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.0, 1.82, 0.0), Vector3(0.30, 0.30, 0.30), "HatTop")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.0, 1.67, 0.0), Vector3(0.42, 0.04, 0.42), "HatBrim")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.0, 1.79, 0.16), Vector3(0.18, 0.07, 0.03), "HatBadge")
	_add_mesh(root, SphereMesh.new(), _make_material(eye_color, scary), Vector3(-0.08, 1.48, 0.15), Vector3(0.04, 0.04, 0.04), "EyeL", eye_energy)
	_add_mesh(root, SphereMesh.new(), _make_material(eye_color, scary), Vector3(0.08, 1.48, 0.15), Vector3(0.04, 0.04, 0.04), "EyeR", eye_energy)
	_add_mesh(root, BoxMesh.new(), _make_material(coat_color), Vector3(0.0, 0.83, 0.16), Vector3(0.18, 0.08, 0.03), "Buckle")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.0, 1.34, 0.16), Vector3(0.08, 0.08, 0.03), "Button0")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.0, 1.08, 0.16), Vector3(0.08, 0.08, 0.03), "Button1")
	_add_mesh(root, BoxMesh.new(), _make_material(gold_color), Vector3(0.0, 0.82, 0.16), Vector3(0.08, 0.08, 0.03), "Button2")
	_add_mesh(root, BoxMesh.new(), _make_material(skin_color), Vector3(0.0, 1.38, 0.19), Vector3(0.05, 0.05, 0.10), "Nose")
	_add_mesh(root, BoxMesh.new(), _make_material(white_color), Vector3(0.0, 1.21, 0.17), Vector3(0.18, 0.06, 0.03), "Teeth")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.0, 1.29, 0.18), Vector3(0.18, 0.025, 0.02), "Mouth")
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(-0.13, 1.30, 0.16), Vector3(0.09, 0.03, 0.03), "MustacheL", 1.0, Vector3(0.0, 0.0, -0.35))
	_add_mesh(root, BoxMesh.new(), _make_material(dark_color), Vector3(0.13, 1.30, 0.16), Vector3(0.09, 0.03, 0.03), "MustacheR", 1.0, Vector3(0.0, 0.0, 0.35))
	return root


func _make_material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.8
	return material


func _add_mesh(parent: Node3D, mesh: PrimitiveMesh, material: Material, pos: Vector3, scl: Vector3, node_name: String, emission_energy: float = 1.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = pos
	instance.scale = scl
	instance.rotation = rot
	if material is StandardMaterial3D and emission_energy != 1.0:
		(material as StandardMaterial3D).emission_energy_multiplier = emission_energy
	parent.add_child(instance)
	return instance

func _build_dialogue_ui() -> void:
	var overlay := $Overlay as CanvasLayer
	dialogue_panel = preload("res://scripts/ui/dialogue_style.gd").build(overlay, "CabinDialogue", "ELF")
	dialogue_label = dialogue_panel.get_node("Content/Line") as Label


func _play_dialogue_queue() -> void:
	if dialogue_is_playing:
		return
	dialogue_is_playing = true
	while not dialogue_queue.is_empty() and is_inside_tree() and is_instance_valid(dialogue_panel):
		tip = dialogue_queue.pop_front()
		dialogue_recent[tip] = Time.get_ticks_msec()
		dialogue_label.text = tr(tip)
		var speaker := dialogue_label.get_parent().get_node("Speaker") as Label
		speaker.text = "???" if GameState.phase == GameState.Phase.DESCENT and GameState.controlled_elf == &"villain" else "ELF"
		dialogue_panel.modulate.a = 0.0
		dialogue_panel.show()
		dialogue_tween = create_tween()
		dialogue_tween.tween_property(dialogue_panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)
		await dialogue_tween.finished
		# Brief but legible; the level does not wait for narration to continue.
		var read_time: float = clampf(float(dialogue_label.text.length()) / 25.0 + 0.60, 1.90, 3.30)
		await get_tree().create_timer(read_time, false).timeout
		if not is_inside_tree() or not is_instance_valid(dialogue_panel):
			break
		dialogue_tween = create_tween()
		dialogue_tween.tween_property(dialogue_panel, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
		await dialogue_tween.finished
		dialogue_panel.hide()
		if not dialogue_queue.is_empty():
			await get_tree().create_timer(0.12, false).timeout
	dialogue_is_playing = false

func _start_rain() -> void:
	rain_started = true
	art.rain.emitting = true
	art.window_shadow.show()
	await get_tree().create_timer(1.5, false).timeout
	if not is_inside_tree() or not is_instance_valid(art):
		return
	art.window_shadow.hide()
	if not _flag("front_open"):
		GameState.skin_color = &"green"

func _knock_three() -> void:
	for i in range(3):
		_play(KNOCK)
		await get_tree().create_timer(0.32, false).timeout

func _box_visual(parent: Node3D, size: Vector3, color: Color, pos: Vector3, glow: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = glow
	mat.emission = color
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = mat
	parent.add_child(visual)
	visual.position = pos
	return visual

func _puzzle_item(id: StringName, pos: Vector3, color: Color, size: Vector3, action: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_script(ACTION_SCRIPT if action else PICKUP_SCRIPT)
	body.set("action_id" if action else "item_id", id)
	body.collision_layer = 2
	body.collision_mask = 0
	items.add_child(body)
	puzzle_items.append(body)
	body.global_position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.33, 0.30, 0.33)
	shape.shape = box
	body.add_child(shape)
	if id == &"cabin_coal":
		# Three uneven black lumps read better than one featureless cube.
		_box_visual(body, Vector3(0.18, 0.15, 0.17), color, Vector3(-0.04, -0.035, 0))
		_box_visual(body, Vector3(0.13, 0.13, 0.16), Color(0.21, 0.21, 0.23), Vector3(0.07, -0.055, -0.025))
		_box_visual(body, Vector3(0.10, 0.09, 0.09), Color(0.10, 0.11, 0.13), Vector3(0, 0.065, 0.01))
	elif id == &"cabin_matchbox":
		_box_visual(body, Vector3(0.25, 0.085, 0.16), Color(0.52, 0.15, 0.10), Vector3.ZERO)
		_box_visual(body, Vector3(0.18, 0.090, 0.16), Color(0.86, 0.69, 0.44), Vector3(0.01, 0.01, 0.0))
		_box_visual(body, Vector3(0.11, 0.009, 0.17), Color(0.30, 0.15, 0.11), Vector3(-0.09, 0.054, 0))
	elif id == &"loose_match" or id == &"cabin_lit_match":
		_box_visual(body, Vector3(0.035, 0.035, 0.24), Color(0.73, 0.56, 0.32), Vector3.ZERO)
		_box_visual(body, Vector3(0.059, 0.060, 0.05), Color(0.53, 0.13, 0.09), Vector3(0, 0, -0.115))
	else:
		_box_visual(body, size, color, Vector3.ZERO)
	return body

func _setup_hearth() -> void:
	var base := art.get_node("MainRoom/FireplaceBase") as StaticBody3D
	base.set_script(ACTION_SCRIPT)
	base.set("action_id", &"hearth")
	hearth_fire = Node3D.new()
	art.add_child(hearth_fire)
	hearth_fire.global_position = Vector3(-2.46, 0.24, -9.25)
	for i in range(7):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.095 if i % 2 == 0 else 0.072
		cone.height = 0.26 + 0.075 * float(i % 3)
		cone.radial_segments = 5
		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = Color(1.0, 0.43 + 0.055 * float(i % 3), 0.07, 1.0)
		glow_mat.emission_enabled = true
		glow_mat.emission = glow_mat.albedo_color
		glow_mat.emission_energy_multiplier = 1.65
		cone.material = glow_mat
		var flame := MeshInstance3D.new()
		flame.mesh = cone
		hearth_fire.add_child(flame)
		flame.position = Vector3(0.02 + 0.06 * float(i % 2), cone.height * 0.48, (float(i) - 3.0) * 0.20)
		flame.rotation.z = 0.10 * float(i - 3)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.53, 0.19)
	light.light_energy = 2.2
	light.omni_range = 6.0
	hearth_fire.add_child(light)
	hearth_fire.hide()
	rear_snow = Node3D.new()
	art.add_child(rear_snow)
	# The snow blocks the INNER doorway beside the fireplace, not the rear exit.
	# The inner door's collider prevents passage until the melting event finishes.
	rear_snow.name = "SnowAtFireplaceDoor"
	rear_snow.global_position = Vector3(0.0, 0.0, -10.97)
	for i in range(7):
		var drift := SphereMesh.new()
		drift.radius = 0.25 + 0.045 * float((i + 1) % 3)
		drift.height = drift.radius * 2.0
		drift.radial_segments = 8
		drift.rings = 4
		var snow_mat := StandardMaterial3D.new()
		snow_mat.albedo_color = Color(0.76, 0.85 + 0.018 * float(i % 2), 0.94, 1.0)
		snow_mat.roughness = 1.0
		drift.material = snow_mat
		var lump := MeshInstance3D.new()
		lump.mesh = drift
		rear_snow.add_child(lump)
		lump.position = Vector3((float(i) - 3.0) * 0.235, drift.radius * 0.76, 0.04 * float((i % 3) - 1))
		lump.scale.y = 0.85

	# Visible low-poly charcoal, placed on the firebox floor behind the iron grate.
	# It does not become an extra pickup and cannot block the player.
	hearth_coal = Node3D.new()
	hearth_coal.name = "PlacedCharcoal"
	art.add_child(hearth_coal)
	hearth_coal.global_position = Vector3(-2.61, 0.23, -9.25)
	var charcoal_colors: Array[Color] = [Color(0.055, 0.059, 0.063), Color(0.12, 0.13, 0.14), Color(0.19, 0.19, 0.20)]
	for i in range(15):
		var chunk := SphereMesh.new()
		chunk.radius = 0.13 + float(i % 3) * 0.025
		chunk.height = chunk.radius * 1.45
		chunk.radial_segments = 5
		chunk.rings = 3
		var charcoal := MeshInstance3D.new()
		charcoal.name = "CoalChunk%d" % i
		charcoal.mesh = chunk
		var charcoal_mat := StandardMaterial3D.new()
		charcoal_mat.albedo_color = charcoal_colors[i % charcoal_colors.size()]
		charcoal_mat.roughness = 1.0
		charcoal.material_override = charcoal_mat
		charcoal.position = Vector3(float(i % 3 - 1) * 0.16, 0.025 + (float(i) / 6.0) * 0.055, float(i % 5 - 2) * 0.235)
		charcoal.rotation = Vector3(float(i % 3) * 0.25, float(i) * 0.52, float(i % 4) * 0.29)
		hearth_coal.add_child(charcoal)
	# Small glowing embers become visible only after lighting the fire.
	hearth_embers = Node3D.new()
	hearth_embers.name = "PlacedCharcoalEmbers"
	hearth_coal.add_child(hearth_embers)
	for i in range(5):
		var ember_mesh := SphereMesh.new()
		ember_mesh.radius = 0.055
		ember_mesh.height = 0.055
		ember_mesh.radial_segments = 6
		ember_mesh.rings = 3
		var ember := MeshInstance3D.new()
		ember.mesh = ember_mesh
		var ember_material := StandardMaterial3D.new()
		ember_material.albedo_color = Color(1.0, 0.28 + 0.07 * float(i % 3), 0.06)
		ember_material.emission_enabled = true
		ember_material.emission = ember_material.albedo_color
		ember_material.emission_energy_multiplier = 1.75
		ember.material_override = ember_material
		ember.position = Vector3(0.07, 0.08, float(i - 2) * 0.23)
		hearth_embers.add_child(ember)
	_update_hearth_coal_visual()


func _update_hearth_coal_visual() -> void:
	if not is_instance_valid(hearth_coal):
		return
	var is_lit: bool = _flag("fire") or GameState.phase == GameState.Phase.DESCENT
	hearth_coal.visible = _flag("coal") or is_lit
	if is_instance_valid(hearth_embers):
		hearth_embers.visible = is_lit


# Each hanging stocking immediately reveals ONE object in sequence.
# First -> coal, second -> empty matchbox, third -> loose match.
# The match combines in the player's hands with the empty matchbox.

func _reveal_stocking_reward(index: int, animate: bool) -> void:
	if index < 0 or index >= 3 or _flag("fire"):
		return
	var reward_step := int(GameState.cabin_flags.get("reward_slot_%d" % index, index))
	if reward_step == 0 and _flag("coal"):
		return
	if (reward_step == 1 or reward_step == 2) and _flag("match_used"):
		if reward_step == 2 and not _flag("fire"):
			_spawn_lit_match_if_needed()
		return
	var reward_id: StringName = &"cabin_coal"
	if reward_step == 1:
		reward_id = &"cabin_matchbox"
	elif reward_step == 2:
		reward_id = &"loose_match"
	if _reward_exists(reward_id) or _held_id() == reward_id:
		return
	var hook_position := art.hooks[index].global_position
	var landing := Vector3(-1.68, 0.19, hook_position.z)
	var reward: StaticBody3D
	match reward_step:
		0:
			reward = _puzzle_item(reward_id, landing, Color(0.13, 0.14, 0.17), Vector3(0.22, 0.18, 0.19))
		1:
			reward = _puzzle_item(reward_id, landing, Color(0.77, 0.24, 0.15), Vector3(0.20, 0.09, 0.14))
		2:
			reward = _puzzle_item(reward_id, landing, Color(0.90, 0.74, 0.42), Vector3(0.045, 0.045, 0.23), true)
	if animate and is_instance_valid(reward):
		reward.global_position = hook_position + Vector3(0.31, -0.28, 0.0)
		reward.collision_layer = 0
		var falling := create_tween()
		falling.tween_property(reward, "global_position", landing, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		falling.tween_callback(func() -> void:
			if is_instance_valid(reward):
				reward.collision_layer = 2
		)

func _reward_exists(reward_id: StringName) -> bool:
	for item in puzzle_items:
		if not is_instance_valid(item):
			continue
		if item.get_script() == ACTION_SCRIPT:
			if item.get("action_id") == reward_id:
				return true
		elif item.get("item_id") == reward_id:
			return true
	return false

func _spawn_lit_match_if_needed() -> void:
	if _flag("fire") or _reward_exists(&"cabin_lit_match") or _held_id() == &"cabin_lit_match":
		return
	var lit := _puzzle_item(&"cabin_lit_match", Vector3(-1.68, 0.19, -8.25), Color(0.95, 0.64, 0.24), Vector3(0.035, 0.035, 0.20))
	_box_visual(lit, Vector3(0.07, 0.10, 0.07), Color(1.0, 0.45, 0.08), Vector3(0, 0.05, -0.08), true)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.omni_range = 1.5
	lit.add_child(light)

func _consume_held() -> void:
	var held := player.held_item as Node3D
	player.held_item = null
	player.pickup_parent = null
	if is_instance_valid(held):
		held.queue_free()
	player.held_item_changed.emit(null)

func _combine_match() -> void:
	if _held_id() != &"cabin_matchbox":
		_tip("A single match... but how could I strike it?")
		return
	_consume_held()
	_set_flag("match_used")
	for item in puzzle_items:
		if is_instance_valid(item) and item.get_script() == ACTION_SCRIPT and item.get("action_id") == &"loose_match":
			item.hide()
			item.collision_layer = 0
	_spawn_lit_match_if_needed()
	for item in puzzle_items:
		if is_instance_valid(item) and item.get_script() == PICKUP_SCRIPT and item.get("item_id") == &"cabin_lit_match":
			player.try_pickup(item)
			break
	_tip("One little spark...")

func _use_hearth() -> void:
	if _flag("fire"):
		return
	if _held_id() == &"cabin_coal" and not _flag("coal"):
		_consume_held()
		_set_flag("coal")
		_update_hearth_coal_visual()
		_play(BELL)
		_tip("Now all it needs is a spark.")
	elif _held_id() == &"cabin_lit_match" and _flag("coal"):
		_consume_held()
		_set_flag("fire")
		_update_hearth_coal_visual()
		hearth_fire.show()
		_play(SUCCESS)
		var melt := create_tween()
		melt.tween_property(rear_snow, "scale", Vector3(1.0, 0.01, 0.35), 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await melt.finished
		rear_snow.hide()
		_set_flag("melted")
		_play(BELL)
		_tip("The snow by the fireplace door is gone... What's beyond it?")
	else:
		_tip("A fire would make this place feel less cold.")
