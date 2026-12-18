extends Node3D
## Scene references only. The geometry is now made from EDITABLE .tscn scenes:
## scenes/art/level_02/cabin_environment.tscn and its seven child scenes.
## Do not procedurally rebuild the level in _ready(): that hides the art
## in Godot's 3D editor and causes problems when adjusting models.

const DESTRUCTIBLE := preload("res://scripts/components/destructible.gd")
const CABIN_PINE := preload("res://scripts/components/cabin_pine.gd")
const CABIN_DOOR := preload("res://scripts/components/cabin_door.gd")

@onready var pine: CABIN_PINE = $IndoorTree
@onready var front_door: CABIN_DOOR = $Shell/FrontDoor
@onready var inside_door: StaticBody3D = $Shell/EvidenceDoor
@onready var back_door: StaticBody3D = $Shell/RearDoor
@onready var lights_mount: Marker3D = $IndoorTree/Visual/LightsMount
@onready var bulbs: Node3D = $IndoorTree/Visual/PlacedBulbs
@onready var window_shadow: Node3D = $Shell/WindowShadow
@onready var key_item: StaticBody3D = $Entrance/KeyPickup
@onready var wreath_hook: StaticBody3D = $Entrance/WreathHook
@onready var mounted_wreath: Node3D = $Shell/FrontDoor/Visual/MountedWreath
@onready var rain: GPUParticles3D = $Forest/ExteriorRain
@onready var inside_light: OmniLight3D = $MainRoom/RoomCeilingLight
@onready var evidence_light: OmniLight3D = $EvidenceRoom/EvidenceCeilingLight

var stockings: Array[StaticBody3D] = []
var hooks: Array[StaticBody3D] = []
var mounted_stockings: Array[DESTRUCTIBLE] = []
var destructibles: Array[DESTRUCTIBLE] = []
var front_lanterns: Array[OmniLight3D] = []
var ambient_sconces: Array[OmniLight3D] = []

func _ready() -> void:
	for index in range(3):
		stockings.append(get_node("MainRoom/StockingPickup%d" % index) as StaticBody3D)
		hooks.append(get_node("MainRoom/StockingHook%d" % index) as StaticBody3D)
		var target := get_node("MainRoom/StockingTarget%d" % index) as DESTRUCTIBLE
		mounted_stockings.append(target)
		destructibles.append(target)
	destructibles.append($DescentProps/MilkGlass as DESTRUCTIBLE)
	destructibles.append($DescentProps/Cookies as DESTRUCTIBLE)
	front_lanterns.append($Shell/FrontLantern0 as OmniLight3D)
	front_lanterns.append($Shell/FrontLantern1 as OmniLight3D)
	ambient_sconces.append($InteriorMakeover/WarmSconceLeft as OmniLight3D)
	ambient_sconces.append($InteriorMakeover/WarmSconceRight as OmniLight3D)

func make_mounted_stocking(index: int, _world_position: Vector3, _appearance_index: int = -1) -> DESTRUCTIBLE:
	# Reuse the pre-authored, editable model instead of generating another one.
	var target: DESTRUCTIBLE = mounted_stockings[index]
	if not target.is_destroyed:
		target.show()
		if GameState.phase == GameState.Phase.DESCENT:
			target.set_deferred("collision_layer", 1)
			target.set_deferred("collision_mask", 1)
	return target

func set_cabin_lighting(active: bool) -> void:
	inside_light.light_energy = 1.3 if active else 0.11
	evidence_light.light_energy = 1.15 if active else 0.12
	for sconce in ambient_sconces:
		if is_instance_valid(sconce):
			sconce.light_energy = 0.72 if active else 0.035
	for lamp in front_lanterns:
		if is_instance_valid(lamp):
			lamp.light_energy = 1.0 if active else 0.75

func show_mounted_wreath() -> void:
	mounted_wreath.show()
	wreath_hook.set_deferred("collision_layer", 0)
	wreath_hook.set_deferred("collision_mask", 0)
