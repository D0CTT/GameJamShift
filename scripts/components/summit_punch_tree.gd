extends "res://scripts/components/destructible.gd"
## The Christmas tree must be felled by repeated punches during MAKE SHIT.
@export_range(2, 20, 1) var punches_required: int = 7
var punches: int = 0
var collapse_controller: Node

func punch_with_player(player: Node3D) -> void:
	if GameState.phase != GameState.Phase.DESCENT or destroying or is_destroyed:
		return
	if requires_empty_hands and is_instance_valid(player.get("held_item")):
		return
	punches += 1
	if is_instance_valid(collapse_controller) and collapse_controller.has_method("update_tree_wear"):
		collapse_controller.call("update_tree_wear", punches, player)
	if punches >= punches_required:
		if is_instance_valid(collapse_controller) and collapse_controller.has_method("begin_tree_collapse"):
			collapse_controller.call("begin_tree_collapse")
		get_tree().call_group("makeshift_retro_fx", "pulse", 1.2, false)
		destroy()
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = HIT_SOUND
	sound.volume_db = -4.0
	sound.unit_size = 3.5
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
	get_tree().call_group("makeshift_retro_fx", "pulse", 0.30, false)
	# Each punch visibly shakes the trunk, then releases it.
	var sway := create_tween()
	sway.tween_property(visual, "rotation:z", 0.028 * float(1 if punches % 2 == 0 else -1), 0.09)
	sway.tween_property(visual, "rotation:z", 0.0, 0.19).set_trans(Tween.TRANS_ELASTIC)
