extends "res://scripts/components/destructible.gd"
## Interactable door before the revelation; destructible door on return.
var is_open: bool = false

func interact_with_player(player: Node) -> void:
	if GameState.phase != GameState.Phase.ASCENT or is_destroyed:
		return
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor.has_method("handle_cabin_action"):
			ancestor.call("handle_cabin_action", &"front_door", player)
			return
		ancestor = ancestor.get_parent()

func open_door() -> void:
	if is_open or is_destroyed:
		return
	is_open = true
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	create_tween().tween_property(visual, "rotation:y", -1.72, 0.75).set_trans(Tween.TRANS_SINE)

func prepare_for_descent() -> void:
	if is_destroyed:
		return
	is_open = false
	visual.rotation.y = 0.0
	set_deferred("collision_layer", 1)
	set_deferred("collision_mask", 1)
