class_name FirstPersonHands
extends Node2D
## Las manos de Kaiser en primera persona.
##
## Son sprites 2D sobre el HUD: la mano izquierda abajo a la izquierda y la
## derecha abajo a la derecha. Cada mano tiene cinco etapas de transformación
## (los PNG de `assets/ui/hands`); el contagio elige la etapa, igual que en el
## muñeco del espejo. La mano derecha muestra el puño al agarrar y la izquierda
## al cerrar la puerta.
##
## No van al espejo: el reflejo muestra el `KaiserDoll` 3D.

const HAND_DIR := "res://assets/ui/hands/"
const STAGES := 5
const HAND_SCALE := 0.48
const SCREEN_MARGIN := Vector2(10.0, 8.0)
## Cuánto se levanta la mano cuando está activa.
const RAISE_PIXELS := 42.0

var _left: Sprite2D
var _right: Sprite2D
var _open_textures: Array[Texture2D] = []
var _closed_textures: Array[Texture2D] = []
var _left_rest_y := 0.0
var _right_rest_y := 0.0
var _left_stage := -1
var _right_stage := -1
var _left_closed := false
var _right_closed := false
var _time := 0.0


func _ready() -> void:
	_load_textures()
	_left = _make_hand(true)
	_right = _make_hand(false)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _load_textures() -> void:
	for i in range(1, STAGES + 1):
		var open_path := HAND_DIR + "open_%d.png" % i
		var closed_path := HAND_DIR + "closed_%d.png" % i
		if ResourceLoader.exists(open_path):
			_open_textures.append(load(open_path))
		if ResourceLoader.exists(closed_path):
			_closed_textures.append(load(closed_path))


func _make_hand(is_left: bool) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.scale = Vector2.ONE * HAND_SCALE
	# La imagen está dibujada para la mano izquierda; la derecha va espejada.
	sprite.flip_h = not is_left
	if not _open_textures.is_empty():
		sprite.texture = _open_textures[0]
	add_child(sprite)
	return sprite


func _layout() -> void:
	if _left == null or _right == null or _open_textures.is_empty():
		return
	var screen := get_viewport().get_visible_rect().size
	var hand_size := _open_textures[0].get_size() * HAND_SCALE
	var bottom := screen.y - hand_size.y + SCREEN_MARGIN.y
	_left.position = Vector2(SCREEN_MARGIN.x, bottom)
	_right.position = Vector2(
		screen.x - hand_size.x - SCREEN_MARGIN.x, bottom)
	_left_rest_y = _left.position.y
	_right_rest_y = _right.position.y


## [param left_move] es el eje -1..1 del avance, para levantar la mano izquierda.
func apply(delta: float, contagion: float,
		right_visible: bool, right_fist: bool,
		left_visible: bool, left_fist: bool,
		left_move: float) -> void:
	_time += delta
	if _open_textures.is_empty():
		return

	var stage := clampi(int(round(clampf(contagion, 0.0, 1.0) * 4.0)), 0, STAGES - 1)
	_set_hand(_left, stage, left_fist, true)
	_set_hand(_right, stage, right_fist, false)

	var moving := absf(left_move) > 0.1
	var left_active := left_visible or left_fist or moving
	var right_active := right_visible or right_fist
	var left_lift := RAISE_PIXELS if left_active else 0.0
	if moving:
		left_lift += sin(_time * 9.0) * 6.0 * absf(left_move)
	var right_lift := RAISE_PIXELS if right_active else 0.0

	var rate := 1.0 - exp(-10.0 * delta)
	_left.position.y = lerpf(_left.position.y, _left_rest_y - left_lift, rate)
	_right.position.y = lerpf(_right.position.y, _right_rest_y - right_lift, rate)


func _set_hand(sprite: Sprite2D, stage: int, closed: bool, is_left: bool) -> void:
	var old_stage := _left_stage if is_left else _right_stage
	var old_closed := _left_closed if is_left else _right_closed
	if old_stage == stage and old_closed == closed:
		return

	var textures := _closed_textures if closed else _open_textures
	if stage < textures.size():
		sprite.texture = textures[stage]
	if is_left:
		_left_stage = stage
		_left_closed = closed
	else:
		_right_stage = stage
		_right_closed = closed
