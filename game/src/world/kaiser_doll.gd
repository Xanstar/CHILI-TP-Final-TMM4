class_name KaiserDoll
extends Node3D
## El cuerpo de Kaiser que se ve en el espejo.
##
## Usa las cinco imágenes renderizadas en 3D de `assets/ui/kaiser`. Para que el
## reflejo no sea un cartón que siempre mira de frente, la imagen se monta en dos
## planos cruzados a 90° y el conjunto gira con la mirada del jugador. Es el
## truco clásico de billboard cruzado: desde el frente se ve un plano y, cuando
## girás, aparece el otro, así el muñeco parece rotar sin necesitar más posturas.
##
## La cámara principal no lo ve: vive en `PlanarMirror.KAISER_LAYER` y solo lo
## incluye la cámara del espejo.

const TEXTURE_PATHS := [
	"res://assets/ui/kaiser/kaiser_1.png",
	"res://assets/ui/kaiser/kaiser_2.png",
	"res://assets/ui/kaiser/kaiser_3.png",
	"res://assets/ui/kaiser/kaiser_4.png",
	"res://assets/ui/kaiser/kaiser_5.png",
]
## Altura del muñeco en el mundo y distancia detrás de la cámara.
const SPRITE_HEIGHT := 1.8
const BACK_OFFSET := 0.55
## Cuánto tiene que mirar el jugador hacia el espejo para que se vea el reflejo.
## El cruce es de doble cara; sin este fundido la cara aparece aun mirando lejos.
const FADE_NEAR := 0.86
const FADE_FAR := 0.70

var _pivot: Node3D
var _quads: Array[MeshInstance3D] = []
var _materials: Array[StandardMaterial3D] = []
var _textures: Array[Texture2D] = []
var _stage := -1
var _time := 0.0


func build() -> void:
	for path in TEXTURE_PATHS:
		if ResourceLoader.exists(path):
			_textures.append(load(path))
	if _textures.is_empty():
		push_warning("KaiserDoll: no encontré las texturas.")
		return

	_pivot = Node3D.new()
	_pivot.name = "Body"
	add_child(_pivot)

	var texture := _textures[0]
	var quad := QuadMesh.new()
	# La textura es cuadrada; el perro queda centrado dentro del cuadrado.
	var aspect := float(texture.get_width()) / float(texture.get_height())
	quad.size = Vector2(SPRITE_HEIGHT * aspect, SPRITE_HEIGHT)

	# Dos planos a 90°: el de frente y el de perfil.
	for yaw in [0.0, 90.0]:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture = texture
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var mesh := MeshInstance3D.new()
		mesh.name = "Card"
		mesh.mesh = quad
		mesh.material_override = mat
		mesh.rotation_degrees.y = yaw
		mesh.layers = PlanarMirror.KAISER_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(mesh)
		_quads.append(mesh)
		_materials.append(mat)
	_stage = 0


func apply(delta: float, contagion: float, camera: Camera3D, floor_y: float,
		mirror_point: Vector3) -> void:
	if _pivot == null:
		return
	_time += delta

	# Atrás de los ojos, sobre el piso. El cruce gira con el rumbo de la cabeza.
	var back := camera.global_transform.basis.z
	back.y = 0.0
	if back.length_squared() < 0.0001:
		back = Vector3.BACK
	back = back.normalized()
	global_position = Vector3(
		camera.global_position.x + back.x * BACK_OFFSET,
		floor_y + SPRITE_HEIGHT * 0.5,
		camera.global_position.z + back.z * BACK_OFFSET)
	# +PI para que la cara del plano mire hacia donde mira la cabeza.
	_pivot.rotation.y = camera.global_rotation.y + PI
	_pivot.position.y = sin(_time * 1.2) * 0.008

	# Si el jugador no está mirando el espejo, el cruce de doble cara mostraría
	# su frente igual. Se funde para que el reflejo no cobre vida propia.
	var to_mirror := mirror_point - camera.global_position
	var facing := 0.0
	if to_mirror.length_squared() > 0.0001:
		facing = (-camera.global_transform.basis.z).dot(to_mirror.normalized())
	var alpha := clampf((facing - FADE_FAR) / (FADE_NEAR - FADE_FAR), 0.0, 1.0)
	for mat in _materials:
		mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)

	var stage := clampi(int(round(clampf(contagion, 0.0, 1.0) * 4.0)), 0, 4)
	if stage != _stage and stage < _textures.size():
		_stage = stage
		for mat in _materials:
			mat.albedo_texture = _textures[stage]
