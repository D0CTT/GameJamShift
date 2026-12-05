extends StaticBody3D
## Interactions in Level 02 are delegated to its scene controller.
@export var action_id: StringName = &""

func interact_with_player(player: Node) -> void:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor.has_method("handle_cabin_action"):
			ancestor.call("handle_cabin_action", action_id, player)
			return
		ancestor = ancestor.get_parent()
