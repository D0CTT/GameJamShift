extends StaticBody3D

signal pushed(player: Node3D)

func interact_with_player(player: Node3D) -> void:
	pushed.emit(player)
