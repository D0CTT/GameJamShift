extends RefCounted
## Geometry identical on both sides of the Level 2 -> Level 3 transition.
## Level 2: offset_z=-20 (rear door z=-16.2).
## Level 3: offset_z=0   (same rear door z=+3.8).
## Only visuals are added; the original collision and mission logic are untouched.

const PINE = preload("res://scenes/art/level_01/snow_pine.tscn")
const ROCK = preload("res://scenes/art/level_01/snow_rock.tscn")
const TORCH = preload("res://scripts/components/level03_torch.gd")

static func attach(parent: Node3D, offset_z: float) -> void:
    var seam := Node3D.new()
    seam.name = "CabinMountainSeam"
    seam.position.z = offset_z
    parent.add_child(seam)

    # La misma superficie de transición en ambas escenas. El suelo ancho
    # coincide con el claro nevado de la cabaña y se estrecha en el sendero
    # inclinado del nivel 3. La elevación de 8 cm evita z-fighting con el
    # suelo original, sin alterar ninguna colisión del personaje.
    _add_matching_exit_ground(seam)

    # These are the same fixed coordinates in both levels. The door and the
    # first 10 metres of the trail can be compared from either scene.
    var pine_spots: Array[Vector3] = [
        Vector3(-3.85, 0.0, 0.0), Vector3(4.05, 0.0, -0.5),
        Vector3(-4.45, 0.14, -3.35), Vector3(4.15, 0.14, -3.85),
        Vector3(-4.65, 0.42, -6.45), Vector3(4.7, 0.42, -6.95),
    ]
    for i in range(pine_spots.size()):
        var tree := PINE.instantiate() as Node3D
        tree.name = "SeamPine%02d" % i
        tree.position = pine_spots[i] + Vector3.DOWN * 0.16
        tree.scale = Vector3.ONE * (1.20 + float(i % 3) * 0.13)
        tree.rotation.y = float(i) * 1.17
        seam.add_child(tree)

    var stone_spots: Array[Vector3] = [
        Vector3(-5.65, -0.77, -1.6), Vector3(5.55, -0.73, -2.35),
        Vector3(-5.95, -0.53, -6.4), Vector3(6.05, -0.53, -6.8),
    ]
    for i in range(stone_spots.size()):
        var boulder := ROCK.instantiate() as Node3D
        boulder.name = "SeamRock%02d" % i
        boulder.position = stone_spots[i]
        boulder.scale = Vector3(2.4 + float(i % 2) * 0.35, 2.7, 2.6)
        seam.add_child(boulder)

    # Matching first torch: replaces the old level 3 lone torch at z=0.
    var post := MeshInstance3D.new()
    post.name = "FirstMountainTorchPost"
    var stem := BoxMesh.new()
    stem.size = Vector3(0.13, 1.05, 0.13)
    post.mesh = stem
    var timber := StandardMaterial3D.new()
    timber.albedo_color = Color(0.28, 0.18, 0.13)
    post.material_override = timber
    post.position = Vector3(-2.1, 0.525, 0.0)
    seam.add_child(post)
    var flame := TORCH.new() as Node3D
    flame.name = "MatchingFirstMountainTorch"
    flame.position = Vector3(-2.1, 1.02, 0.0)
    seam.add_child(flame)

static func _add_matching_exit_ground(seam: Node3D) -> void:
    var snow := StandardMaterial3D.new()
    snow.albedo_color = Color(0.74, 0.83, 0.93)
    snow.roughness = 1.0
    var apron_snow := StandardMaterial3D.new()
    apron_snow.albedo_color = Color(0.73, 0.83, 0.91)
    apron_snow.roughness = 0.86

    # Antes del estrechamiento hay suelo nevado a ambos lados de la puerta.
    # En el nivel 2 ya existe, en el 3 faltaba; esta capa lo iguala.
    var apron := MeshInstance3D.new()
    apron.name = "MatchingCabinSnowApron"
    var apron_mesh := BoxMesh.new()
    apron_mesh.size = Vector3(22.0, 0.08, 5.53)
    apron.mesh = apron_mesh
    apron.material_override = apron_snow
    apron.position = Vector3(0.0, -0.02, 0.865)
    seam.add_child(apron)

    # Empieza justo por FUERA del portón trasero (z=+3.8).
    # El camino es compartido, no hay una pieza blanca en un nivel y
    # otra azul en el siguiente.
    var flat := MeshInstance3D.new()
    flat.name = "MatchingRearDoorTrail"
    var flat_mesh := BoxMesh.new()
    flat_mesh.size = Vector3(5.6, 0.12, 6.68)
    flat.mesh = flat_mesh
    flat.material_override = snow
    flat.position = Vector3(0.0, 0.02, 0.34)
    seam.add_child(flat)

    var incline := MeshInstance3D.new()
    incline.name = "MatchingFirstMountainSlope"
    var incline_mesh := BoxMesh.new()
    var rise: float = 0.8 # Igual a Track.trail_height(-13) - trail_height(-3).
    var run: float = 10.0
    incline_mesh.size = Vector3(5.6, 0.12, Vector2(run, rise).length())
    incline.mesh = incline_mesh
    incline.material_override = snow
    incline.position = Vector3(0.0, 0.42, -8.0)
    incline.rotation.x = atan2(rise, run)
    seam.add_child(incline)
