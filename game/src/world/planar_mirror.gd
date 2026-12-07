class_name PlanarMirror
extends Node3D
## Espejo plano del baño.
##
## En vez de aproximar con un cubemap, se renderiza la escena desde una cámara
## reflejada en el plano del espejo. Esa imagen se aplica a un quad que cubre el
## vidrio y se muestrea con la coordenada de pantalla, así el reflejo coincide
## con lo que se ve a través del espejo.
##
## El espejo real está en el baño del GLB (Mirror.001). El otro "Mirror" está en
## una copia lejana del cuarto y se ignora: se elige el más cercano a la cámara.
##
## Para que rinda, el SubViewport se renderiza a una fracción de la pantalla y
## solo mientras el espejo está dentro del cono de la cámara.

const MIRROR_LAYER := 1 << 1
## Capa del muñeco de Kaiser: la ve el espejo, no la cámara principal.
const KAISER_LAYER := 1 << 3
## Fracción de la resolución de la ventana que usa el reflejo.
@export_range(0.25, 1.0, 0.05) var render_scale := 0.6
## Margen del vidrio respecto del marco, para no taparlo entero.
@export_range(0.5, 1.0, 0.01) var surface_margin := 0.88
## Tinte frío de vidrio. Blanco puro se ve demasiado brillante en el baño.
@export var tint := Color(0.82, 0.88, 0.95)

const MIRROR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D reflection_tex : filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(0.82, 0.88, 0.95, 1.0);
uniform bool flip_x = false;

void fragment() {
	vec2 uv = SCREEN_UV;
	if (flip_x) {
		uv.x = 1.0 - uv.x;
	}
	vec3 reflected = texture(reflection_tex, uv).rgb;
	ALBEDO = reflected * tint.rgb;
}
"""

var _viewport: SubViewport
var _camera: Camera3D
var _quad: MeshInstance3D
var _material: ShaderMaterial
var _source_mesh: MeshInstance3D
## Punto y normal del plano reflectante, en coordenadas del mundo.
var _plane_point := Vector3.ZERO
var _normal := Vector3.FORWARD
var _quad_size := Vector2.ONE
var _plane_u := Vector3.RIGHT
var _plane_v := Vector3.UP
var _configured := false
var _room: Node


func _ready() -> void:
	# Después del Main: la cámara ya se movió y el HUD no influye.
	process_priority = 20


## Busca el espejo más cercano a la cámara, arma la superficie y el viewport.
## Punto del plano reflectante, para que el muñeco sepa hacia dónde mirar.
func plane_point() -> Vector3:
	return _plane_point


func setup(room: Node, viewer: Camera3D) -> void:
	_room = room
	_source_mesh = _find_closest_mirror(room, viewer.global_position)
	if _source_mesh == null:
		push_warning("PlanarMirror: no encontré una malla de espejo.")
		return

	_build_plane(viewer)
	_build_viewport()
	_build_surface()
	_configured = true

	if not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _process(_delta: float) -> void:
	if not _configured:
		return

	var main_camera := get_viewport().get_camera_3d()
	if main_camera == null:
		return

	var to_mirror := _plane_point - main_camera.global_position
	var dist := (main_camera.global_position - _plane_point).dot(_normal)
	var facing := to_mirror.dot(-main_camera.global_transform.basis.z) > 0.0
	var visible := dist > 0.02 and facing \
		and main_camera.is_position_in_frustum(_plane_point)

	if not visible:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return

	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_update_reflection_camera(main_camera, dist)


func _build_plane(viewer: Camera3D) -> void:
	var aabb := _source_mesh.mesh.get_aabb()
	var local_camera := _source_mesh.global_transform.affine_inverse() * viewer.global_position
	var center := aabb.get_center()

	# El eje más fino del AABB es la normal del espejo.
	var thin := 0
	if aabb.size.y < aabb.size[thin]:
		thin = 1
	if aabb.size.z < aabb.size[thin]:
		thin = 2
	var side := -1.0 if local_camera[thin] < center[thin] else 1.0
	var normal_local := Vector3.ZERO
	normal_local[thin] = side

	var front_local := center
	front_local[thin] = aabb.position[thin] if side < 0.0 else aabb.end[thin]

	var basis := _source_mesh.global_transform.basis
	_normal = (basis * normal_local).normalized()
	_plane_point = _source_mesh.global_transform * front_local \
		+ _normal * 0.003

	# Los dos ejes del plano, en coordenadas locales del mesh.
	var axes: Array[int] = [0, 1, 2]
	axes.erase(thin)
	var columns: Array[Vector3] = [basis.x, basis.y, basis.z]
	_plane_u = columns[axes[0]].normalized()
	_plane_v = columns[axes[1]].normalized()
	# La malla puede tener escala: el tamaño del quad va en unidades del mundo.
	var size_u: float = aabb.size[axes[0]] * columns[axes[0]].length()
	var size_v: float = aabb.size[axes[1]] * columns[axes[1]].length()
	_quad_size = Vector2(size_u, size_v) * surface_margin


func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "MirrorViewport"
	_viewport.own_world_3d = false
	_viewport.world_3d = get_viewport().world_3d
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	_camera = Camera3D.new()
	_camera.name = "MirrorCamera"
	_camera.current = true
	_viewport.add_child(_camera)

	var shader := Shader.new()
	shader.code = MIRROR_SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("tint", tint)
	_material.set_shader_parameter("flip_x", false)
	_material.set_shader_parameter("reflection_tex", _viewport.get_texture())


func _build_surface() -> void:
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = _quad_size

	_quad = MeshInstance3D.new()
	_quad.name = "MirrorGlass"
	_quad.mesh = quad_mesh
	_quad.material_override = _material
	_quad.layers = MIRROR_LAYER
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)

	# El quad mira hacia el cuarto: el eje local Z es la normal.
	var up := _plane_v
	var right := up.cross(_normal).normalized()
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	var basis := Basis(right, up, _normal)
	_quad.global_transform = Transform3D(basis, _plane_point)

	# El marco original no se ve desde el espejo (evita que se tape a sí mismo).
	_source_mesh.layers = MIRROR_LAYER
	_exclude_blockers_behind()


## La cámara reflejada queda detrás de la pared del espejo. Las paredes y el
## marco del pasillo que quedan entre esa cámara y el vidrio taparían el baño,
## así que se sacan del render del espejo. La cámara principal las sigue viendo.
## Se lanzan varios rayos detrás del vidrio, en una grilla que cubre su área.
func _exclude_blockers_behind() -> void:
	var behind := 3.0
	var excluded: Dictionary = {}
	for ix in [-0.42, 0.0, 0.42]:
		for iy in [-0.28, 0.0, 0.28]:
			var target: Vector3 = _plane_point + _plane_u * float(ix) \
				+ _plane_v * float(iy)
			var origin: Vector3 = target - _normal * behind
			var direction: Vector3 = (target - origin).normalized()
			var distance: float = origin.distance_to(target)
			_collect_blockers(_room, origin, direction, distance, excluded)
	for mesh in excluded:
		mesh.layers = MIRROR_LAYER
		print("[Mirror] fuera del reflejo: ", mesh.name)


func _collect_blockers(node: Node, origin: Vector3, direction: Vector3,
		max_distance: float, excluded: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		if mesh != _source_mesh and mesh != _quad and mesh.mesh != null:
			var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
			var hit: Variant = box.intersects_ray(origin, direction)
			if hit != null:
				var distance := origin.distance_to(hit as Vector3)
				if distance > 0.02 and distance < max_distance - 0.02:
					excluded[mesh] = true
	for child in node.get_children():
		_collect_blockers(child, origin, direction, max_distance, excluded)


func _update_reflection_camera(main_camera: Camera3D, dist: float) -> void:
	var reflected_position := main_camera.global_position - 2.0 * dist * _normal
	var forward := -main_camera.global_transform.basis.z
	var reflected_forward := forward - 2.0 * forward.dot(_normal) * _normal
	var up := main_camera.global_transform.basis.y
	var reflected_up := up - 2.0 * up.dot(_normal) * _normal
	if reflected_forward.length_squared() < 0.0001 \
			or reflected_up.length_squared() < 0.0001:
		return

	var basis := Basis.looking_at(reflected_forward.normalized(),
		reflected_up.normalized())
	_camera.global_transform = Transform3D(basis, reflected_position)

	_camera.fov = main_camera.fov
	_camera.near = main_camera.near
	_camera.far = main_camera.far
	_camera.projection = main_camera.projection
	_camera.keep_aspect = main_camera.keep_aspect
	_camera.frustum_offset = main_camera.frustum_offset
	_camera.h_offset = main_camera.h_offset
	_camera.v_offset = main_camera.v_offset
	_camera.cull_mask = (main_camera.cull_mask | KAISER_LAYER) & ~MIRROR_LAYER

	# Si la cámara reflejada quedó con el eje derecho invertido, el reflejo
	# aparece espejado: se corrige en el shader.
	var reflected_right := main_camera.global_transform.basis.x \
		- 2.0 * main_camera.global_transform.basis.x.dot(_normal) * _normal
	_material.set_shader_parameter("flip_x",
		basis.x.dot(reflected_right) < 0.0)


func _on_viewport_resized() -> void:
	if _viewport == null:
		return
	var screen := get_viewport().get_visible_rect().size
	var size := Vector2i(
		maxi(320, int(screen.x * render_scale)),
		maxi(180, int(screen.y * render_scale)))
	if _viewport.size != size:
		_viewport.size = size


## TEMPORAL: guarda el render interno del espejo para depurarlo.
func save_debug_image(path: String) -> void:
	if _viewport != null:
		_viewport.get_texture().get_image().save_png(path)


func _find_closest_mirror(node: Node, origin: Vector3) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var best_distance := INF
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mesh := current as MeshInstance3D
			if mesh.mesh != null and "mirror" in mesh.name.to_lower():
				var distance := mesh.global_position.distance_to(origin)
				if distance < best_distance:
					best_distance = distance
					best = mesh
		for child in current.get_children():
			stack.append(child)
	return best
