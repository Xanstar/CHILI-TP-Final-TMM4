extends Node3D

func _ready() -> void:
	# El autoload GameFlow muestra el título y pausa la escena: para la toma,
	# entrar directo al estado de juego.
	if GameFlow.state != GameFlow.State.JUEGO:
		GameFlow.call("_set_state", GameFlow.State.JUEGO)

	var room := Room.new()
	add_child(room)
	room.build([])

	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0.2, 0.8, -1.45)
	cam.look_at(Vector3(1.108, 0.985, 0.77), Vector3.UP)

	_add_test_sphere(Vector3(1.10, 1.15, 0.15), Color(0.95, 0.1, 0.1))
	_add_test_sphere(Vector3(0.70, 0.95, 0.35), Color(0.1, 0.4, 1.0))

	var mirror := PlanarMirror.new()
	mirror.name = "Mirror"
	add_child(mirror)
	mirror.setup(room, cam)

	for i in 8:
		await get_tree().process_frame
	mirror.save_debug_image("user://mirror_viewport.png")
	var image := get_viewport().get_texture().get_image()
	image.save_png("user://mirror_shot.png")
	print("[MIRROR SHOT] guardado")
	get_tree().quit()


func _add_test_sphere(at: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)
	mesh.global_position = at
