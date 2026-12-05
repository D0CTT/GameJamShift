extends "res://scripts/components/destructible.gd"
## Same pine is decorated during ascent and knocked down on descent.

func interact_with_player(player: Node) -> void:
	if GameState.phase != GameState.Phase.ASCENT or is_destroyed:
		return
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor.has_method("handle_cabin_action"):
			ancestor.call("handle_cabin_action", &"pine", player)
			return
		ancestor = ancestor.get_parent()
