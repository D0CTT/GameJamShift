extends Node3D
## Generación semiprocedural: puntos despejados, sin duplicar objetos ni alterar la historia.
@export var generation_seed: int = -1 # -1: aleatoria; >= 0: reproducible
const CARROT_PUZZLE = preload("res://scripts/levels/carrot_puzzle.gd")
var active_seed: int
var generated := false

func _ready() -> void:
	if generated:
		return
	generated = true
	var rng := RandomNumberGenerator.new()
	if generation_seed < 0:
		rng.randomize()
	else:
		rng.seed = generation_seed
	active_seed = rng.seed
	# Distribute the five loose props across five distinct areas of the clearing.
	# A small jitter keeps every playthrough different without stacking items.
	# The sectors avoid the snowman, crash site, tree trunks and forest entry.
	var points: Array[Vector2] = [
		Vector2(-2.55, 4.25),  # front left
		Vector2(2.50, 4.50),   # front right
		Vector2(-1.85, 7.45),  # rear left, inside the tree line
		Vector2(1.85, 7.85),   # rear right, inside the tree line
		Vector2(0.0, 10.15),  # far center
	]
	for i in range(points.size()):
		points[i] += Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.33, 0.33))
	_shuffle(points, rng)
	var items: Array[Node3D] = [$LargeSnowball, $MediumSnowball, $SnowmanHead, $OptionalInteractions/SpilledGift, $OptionalInteractions/LooseBell]
	for i in range(items.size()):
		var item := items[i]
		var ground_point := points[i]
		# Conservar altura y orientación originales (los objetos no flotan).
		item.position.x = ground_point.x
		item.position.z = ground_point.y
	# Dos ramas de cuatro árboles. Los objetos permanecen hijos del claro,
	# para que Q, recogida y montaje conserven el contrato existente.
	var trees: Array[Node] = $BranchTrees.get_children()
	_shuffle_nodes(trees, rng)
	var branches: Array[Node3D] = [$Branch1, $Branch2]
	for i in range(branches.size()):
		var marker := trees[i].get_node("BranchPoint") as Marker3D
		branches[i].global_transform = marker.global_transform
	# La zanahoria es un puzle fijo, no forma parte del sorteo.
	var puzzle := CARROT_PUZZLE.new()
	puzzle.name = "CarrotPuzzle"
	add_child(puzzle)
	print("Level 1 clearing seed: ", active_seed)

func _shuffle(points: Array[Vector2], rng: RandomNumberGenerator) -> void:
	for i in range(points.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var previous := points[i]
		points[i] = points[j]
		points[j] = previous

func _shuffle_nodes(nodes: Array[Node], rng: RandomNumberGenerator) -> void:
	for i in range(nodes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var previous := nodes[i]
		nodes[i] = nodes[j]
		nodes[j] = previous
