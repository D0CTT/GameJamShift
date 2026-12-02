extends Node3D
## Both hands carry ordinary items near the chest; summit gifts are lifted above
## the elf's head so they do not obscure the first-person view.
const HAND = preload("res://scenes/art/player/elf_hand.tscn")

var player: CharacterBody3D
var hands: Array[Node3D] = []
var lift: float = 0.0
var clock: float = 0.0

# Parent of CarryHands is the camera's HoldPoint, which also holds the pickup.
var hold_point: Node3D
var original_hold_position: Vector3
var overhead_lift: float = 0.0


func _ready() -> void:
	hold_point = get_parent() as Node3D
	if is_instance_valid(hold_point):
		original_hold_position = hold_point.position
	for i in range(2):
		var hand := HAND.instantiate() as Node3D
		add_child(hand)
		hand.call("configure", i == 1, GameState.skin_color, 0.68)
		hands.append(hand)
	hide()


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		hide()
		return
	var item := player.get("held_item") as Node3D
	var carrying: bool = is_instance_valid(item) and GameState.phase != GameState.Phase.COMBAT and bool(player.get("controls_enabled"))
	var overhead: bool = carrying and item.has_method("uses_overhead_carry") and bool(item.call("uses_overhead_carry"))
	# A short lift animation on pickup; reversing it when the box is put down.
	overhead_lift = move_toward(overhead_lift, 1.0 if overhead else 0.0, delta * 2.6)
	var smooth_lift: float = overhead_lift * overhead_lift * (3.0 - 2.0 * overhead_lift)
	var gift_width: float = float(item.get("box_width")) if overhead else 1.0
	var gift_height: float = float(item.get("box_height")) if overhead else 0.9
	var gift_depth: float = float(item.get("box_depth")) if overhead else 1.0
	if is_instance_valid(hold_point) and (overhead or overhead_lift > 0.0):
		# The entire box is raised above the camera, with only its lower edge
		# near the top of the screen and the center reticle completely clear.
		var overhead_position := Vector3(0.0, 1.07 + maxf(0.0, gift_height - 0.9) * 0.40, -0.88)
		hold_point.position = original_hold_position.lerp(overhead_position, smooth_lift)
	elif is_instance_valid(hold_point) and hold_point.position != original_hold_position and GameState.phase != GameState.Phase.COMBAT:
		# Restore only our own offset; never continuously override the combat weapon.
		hold_point.position = original_hold_position

	lift = move_toward(lift, 1.0 if carrying else 0.0, delta * 7.0)
	visible = lift > 0.01 and carrying
	if not visible:
		return
	clock += delta * (3.5 + Vector2(player.velocity.x, player.velocity.z).length() * 2.0)
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		# Regular hand position stays unchanged for ornaments and other objects.
		var normal_position := Vector3(side * 0.145, -0.105 - (1.0 - lift) * 0.24 + sin(clock) * 0.008, 0.12)
		# Gift support: one palm beneath each lower corner, wrists pointing up.
		var raised_position := Vector3(side * gift_width * 0.38, -gift_height * 0.5 - 0.035, gift_depth * 0.05)
		var normal_rotation := Vector3(-0.30, side * 0.28, side * -0.14)
		var raised_rotation := Vector3(0.27, side * 0.08, side * -0.13)
		hands[i].position = normal_position.lerp(raised_position, smooth_lift)
		hands[i].rotation = normal_rotation.lerp(raised_rotation, smooth_lift)
		hands[i].call("set_skin", GameState.skin_color)
