extends Node
## Autoload "EyeInput": la única fuente de entrada del juego.
##
## Lee los paquetes UDP que manda tracker.py y los expone como cabeza y manos.
## No hay teclado ni mouse: si no hay cámara, no hay entrada. El resto del juego
## nunca sabe de dónde viene el dato, solo lee [member head], [member hand],
## [member left_hand] y escucha [signal grab].
##
## Cada mano tiene un trabajo y no se mezclan: la derecha agarra los remedios,
## la izquierda abre y cierra la puerta y, con la palma abierta, empuja a Kaiser
## hacia adelante o hacia atrás según la acerque o la aleje de la cámara.
##
## El parpadeo y el estado "ojos cerrados" son cosas distintas a propósito:
## [member blink] es el párpado (visual, dura un instante) y
## [member eyes_closed_time] es la mecánica (mirar con los ojos cerrados un rato).
## Un parpadeo normal no llega a penalizar nada.

signal grab

const PORT := 4242
## Segundos sin paquetes antes de dar la lectura por perdida.
const STALE_AFTER := 1.0
## Qué tan rápido alcanza la pose su valor nuevo (más alto, más seco). Se sumaba
## al suavizado de GazeCamera y la cabeza quedaba atrás; con 16 la respuesta es
## más directa sin copiar el temblor del tracker.
const HEAD_SMOOTHING := 16.0
## Lo mismo para los párpados: más rápido, porque un parpadeo dura poco.
const BLINK_SMOOTHING := 25.0
## Por encima de esto un ojo cuenta como cerrado.
const EYES_CLOSED := 0.6
## Segundos sin cara antes de dar la lectura por perdida. Un poco de gracia para
## no parpadear entre "sigue" y "se perdió" cuando la cara se sale un instante.
const TRACKING_GRACE := 0.4

const PALM_HOLD := 0.15
const FIST_HOLD := 0.05
const GRAB_COOLDOWN := 0.5
## Locomoción: la palma izquierda abierta funciona como un joystick de
## profundidad. El tamaño de la mano en la imagen dice qué tan cerca está.
const MOVE_GESTURE := "Open_Palm"## La mano tiene que quedarse quieta este tiempo para tomar el neutro.
const MOVE_CALIBRATION_TIME := 0.5
## Variación relativa máxima del tamaño durante la calibración. Si se mueve más,
## se vuelve a empezar: así se aprende la distancia cómoda y no un gesto de paso.
const MOVE_CALIBRATION_TOLERANCE := 0.20
## Segundos sin la mano antes de olvidar el neutro. Al volver a levantarla,
## se calibra de nuevo en la distancia donde la dejaste.
const MOVE_RESET_AFTER := 1.0
## Zona muerta alrededor del neutro, como fracción del tamaño de la mano.
const MOVE_DEAD_ZONE := 0.12
## Cuánto hay que acercar la mano para llegar a velocidad máxima (relativo).
## Es corto a propósito: no hace falta tapar la cámara para avanzar.
const MOVE_FORWARD_RANGE := 0.30
## Cuánto hay que alejarla. Simétrico para que el gesto se sienta parejo.
const MOVE_BACK_RANGE := 0.30
## Si la mano desaparece un instante (se sale del cuadro, la tapa un reflejo),
## se sostiene el último eje este tiempo antes de frenar.
const MOVE_LOST_GRACE := 0.12
## Suavizados: el tamaño de la mano tiembla y el eje no puede copiarlo.
const MOVE_DEPTH_SMOOTHING := 14.0
const MOVE_AXIS_SMOOTHING := 16.0
## Debajo de este eje se considera quieto.
const MOVE_AXIS_EPSILON := 0.02

## Hay una cara en cámara: hay lectura de cabeza confiable.
var tracking := false
var _raw_tracking := false
var _tracking_missing := 0.0
## Pose de la cabeza en grados: X = giro (+ a su izquierda), Y = cabeceo (+ arriba).
var head := Vector2.ZERO
## Párpados por separado, 0 = abierto y 1 = cerrado.
var blink_l := 0.0
var blink_r := 0.0
## El párpado promedio: 0 = abierto y 1 = cerrado. Es solo el efecto visual.
var blink := 0.0
## Segundos seguidos con LOS DOS ojos cerrados. Solo esto es mecánica.
var eyes_closed_time := 0.0
## Baseline de parpadeo calibrado: ojos abiertos del usuario.
var _blink_baseline_l := 0.0
var _blink_baseline_r := 0.0
var _blink_calibrated := false

## Mano derecha a la vista: agarra y entrega los remedios.
var hand := false
var gesture := "None"
## Mano izquierda a la vista: abre y cierra la puerta.
var left_hand := false
var left_gesture := "None"
## Movimiento pedido por la mano izquierda: -1 = atrás, 0 = quieto, +1 = adelante.
var left_move_axis := 0.0
## Hay un eje distinto de cero (para el HUD y la pata).
var left_move := false
## La mano ya tiene un neutro calibrado: sin esto no se mueve.
var left_move_ready := false
## Profundidad suavizada de la mano izquierda y el neutro aprendido.
var left_depth := 0.0
var left_move_neutral := 0.0
## Tamaño de la mano izquierda en la imagen: proxy de distancia a la cámara.
## 0 = lejos/pequeña, 1 = cerca/grande. Es el eje de la locomoción.
var hand_depth := 0.0
## La palma derecha lleva abierta el tiempo suficiente como para elegir.
var palm_ready := false

var _udp := UdpTracker.new()
var _time := 0.0
var _last_frame_at := 0.0
var _palm_time := 0.0
var _palm_missing := 0.0
var _fist_time := 0.0
var _cooldown := 0.0
var _armed := true
var _depth_ready := false
var _hand_missing := 0.0
var _calib_time := 0.0
var _calib_sum := 0.0
var _calib_count := 0
var _calib_min := 0.0
var _calib_max := 0.0
var _axis := 0.0
var _last_move_ok := false


func _ready() -> void:
	# Leer la entrada antes que nadie: el juego decide con datos frescos.
	process_priority = -100
	if _udp.open(PORT) != OK:
		push_warning("EyeInput: no pude escuchar el puerto %d." % PORT)


func _process(delta: float) -> void:
	_time += delta

	var frame := _udp.poll()
	if not frame.is_empty():
		_last_frame_at = _time
		_ingest(frame, delta)
	else:
		_watch_for_stall(delta)

	_update_grab(delta)
	_update_move(delta)


## Con una mano abierta delante de la cara la lectura de mirada se ensucia.
func hand_obstructs() -> bool:
	return hand and gesture != "Closed_Fist"


## Calibra el parpadeo con los ojos abiertos del usuario. La llama el juego solo,
## al arrancar, después de tener unos segundos de lectura estable.
func calibrate_blink() -> void:
	# Solo calibrar si los ojos parecen abiertos (blink < 0.3).
	if blink_l < 0.3 and blink_r < 0.3:
		_blink_baseline_l = blink_l
		_blink_baseline_r = blink_r
		_blink_calibrated = true
		print("[EyeInput] parpadeo calibrado: %.2f / %.2f" % [blink_l, blink_r])


func _ingest(frame: Dictionary, delta: float) -> void:
	_raw_tracking = frame.get("face", false)
	hand = frame.get("hand", false)
	gesture = frame.get("gesture", "None")
	left_hand = frame.get("left_hand", false)
	left_gesture = frame.get("left_gesture", "None")
	hand_depth = clampf(frame.get("hand_depth", 0.0), 0.0, 1.0)

	if _raw_tracking:
		_tracking_missing = 0.0
		tracking = true
		var target := Vector2(frame.get("head_yaw", 0.0), frame.get("head_pitch", 0.0))
		head = head.lerp(target, _approach(HEAD_SMOOTHING, delta))

		var left := clampf(frame.get("blink_l", 0.0), 0.0, 1.0)
		var right := clampf(frame.get("blink_r", 0.0), 0.0, 1.0)
		var rate := _approach(BLINK_SMOOTHING, delta)
		blink_l = lerpf(blink_l, left, rate)
		blink_r = lerpf(blink_r, right, rate)
		# Promedio: un guiño entorna la pantalla a medias, no la tapa entera.
		blink = (blink_l + blink_r) * 0.5
		# Calibracion: ajusta al baseline del usuario para no leer ojos pequenos
		# como cerrados.
		if _blink_calibrated:
			var denom_l := 1.0 - _blink_baseline_l
			var denom_r := 1.0 - _blink_baseline_r
			if denom_l > 0.01:
				blink_l = clampf((blink_l - _blink_baseline_l) / denom_l, 0.0, 1.0)
			if denom_r > 0.01:
				blink_r = clampf((blink_r - _blink_baseline_r) / denom_r, 0.0, 1.0)
			blink = (blink_l + blink_r) * 0.5
		# Los dos ojos tienen que estar cerrados: un guiño o un parpadeo no
		# es quedarse mirando a oscuras.
		if minf(blink_l, blink_r) > EYES_CLOSED:
			eyes_closed_time += delta
		else:
			eyes_closed_time = 0.0
	else:
		# Sin cara no es "ojos cerrados": es que no hay lectura. Se apagan los
		# párpados y la mecánica, sin castigar al jugador por una cámara caída.
		# Un poco de gracia para no parpadear entre "sigue" y "se perdió".
		_tracking_missing += delta
		if _tracking_missing > TRACKING_GRACE:
			tracking = false
		_release_eyes(delta)


## Suavizado exponencial que no depende del framerate.
func _approach(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


## Vuelve los párpados a abiertos cuando no hay datos que leer.
func _release_eyes(delta: float) -> void:
	blink_l = move_toward(blink_l, 0.0, 4.0 * delta)
	blink_r = move_toward(blink_r, 0.0, 4.0 * delta)
	blink = (blink_l + blink_r) * 0.5
	eyes_closed_time = 0.0


func _watch_for_stall(delta: float) -> void:
	var silent := _time - _last_frame_at
	if silent > STALE_AFTER:
		# Se cortó el paquete: no nos quedamos con la última pose congelada.
		_raw_tracking = false
		_tracking_missing += delta
		if _tracking_missing > TRACKING_GRACE:
			tracking = false
		hand = false
		gesture = "None"
		left_hand = false
		left_gesture = "None"
		hand_depth = 0.0
		_reset_move()
		_release_eyes(delta)


func _update_grab(delta: float) -> void:
	if hand and gesture == "Open_Palm":
		_palm_time += delta
		_palm_missing = 0.0
	else:
		_palm_missing += delta
		# Pasó demasiado tiempo sin palma: hay que volver a abrir la mano.
		if _palm_missing > 1.0:
			_palm_time = 0.0

	if hand and gesture == "Closed_Fist":
		_fist_time += delta
	else:
		_fist_time = 0.0
		_armed = true

	_cooldown = maxf(_cooldown - delta, 0.0)
	palm_ready = hand and _palm_time >= PALM_HOLD

	# Palma abierta y después puño. El puño tiene que soltarse antes del
	# siguiente agarre, si no un solo gesto dispararía varias veces.
	if _armed and palm_ready and _fist_time >= FIST_HOLD and _cooldown <= 0.0:
		_armed = false
		_palm_time = 0.0
		_fist_time = 0.0
		_cooldown = GRAB_COOLDOWN
		grab.emit()


## Locomoción con la palma izquierda abierta. El tamaño de la mano en la imagen
## hace de profundidad: más grande = más cerca de la cámara = avanzar; más
## chica = retroceder. Antes de mover hay que calibrar el neutro.
func _update_move(delta: float) -> void:
	var move_hand := left_hand and _gesture_allows_move(left_gesture)

	if left_hand:
		_hand_missing = 0.0
		_last_move_ok = move_hand
		if not _depth_ready:
			left_depth = hand_depth
			_depth_ready = true
		else:
			left_depth = lerpf(left_depth, hand_depth,
				_approach(MOVE_DEPTH_SMOOTHING, delta))
	else:
		_hand_missing += delta
		if _hand_missing >= MOVE_RESET_AFTER:
			_reset_move()

	# Al perder la mano por un instante se sigue con el último eje; así un
	# cuadro que no la detecta no frena el camino de golpe.
	var holding := move_hand or (_hand_missing > 0.0
		and _hand_missing <= MOVE_LOST_GRACE and _last_move_ok)

	var target := 0.0
	if holding and _depth_ready:
		if not left_move_ready:
			_calibrate_depth(delta)
		if left_move_ready:
			target = _axis_from_depth(left_depth)

	_axis = lerpf(_axis, target, _approach(MOVE_AXIS_SMOOTHING, delta))
	if absf(_axis) < MOVE_AXIS_EPSILON:
		_axis = 0.0
	left_move_axis = _axis
	left_move = absf(_axis) >= MOVE_AXIS_EPSILON


## El tracker a veces devuelve "None" con la mano abierta (no la clasifica),
## así que también se acepta. El puño queda para la puerta y el índice no se
## usa para caminar: con esas dos posturas el eje se apaga.
func _gesture_allows_move(gesture: String) -> bool:
	return gesture == MOVE_GESTURE or gesture == "None"


## Aprende el tamaño de la mano en la posición neutra. Exige que la palma esté
## quieta: si se mueve más que la tolerancia, se descarta y empieza de nuevo.
func _calibrate_depth(delta: float) -> void:
	if _calib_count == 0:
		_calib_min = left_depth
		_calib_max = left_depth
	_calib_min = minf(_calib_min, left_depth)
	_calib_max = maxf(_calib_max, left_depth)

	var mean := left_depth
	if _calib_count > 0:
		mean = _calib_sum / float(_calib_count)
	var tolerance := maxf(mean * MOVE_CALIBRATION_TOLERANCE, 0.0015)
	if _calib_count > 0 and (_calib_max - _calib_min) > tolerance:
		_clear_calibration_samples()
		return

	_calib_sum += left_depth
	_calib_count += 1
	_calib_time += delta
	if _calib_time >= MOVE_CALIBRATION_TIME:
		left_move_neutral = _calib_sum / float(_calib_count)
		left_move_ready = true
		_clear_calibration_samples()
		print("[EyeInput] mano izquierda calibrada: %.3f" % left_move_neutral)


## Convierte la diferencia de tamaño respecto del neutro en un eje [-1, 1].
func _axis_from_depth(depth: float) -> float:
	if left_move_neutral <= 0.0001:
		return 0.0
	var diff := depth - left_move_neutral
	var dead := left_move_neutral * MOVE_DEAD_ZONE
	if diff > dead:
		var t := clampf((diff - dead) / (left_move_neutral * MOVE_FORWARD_RANGE), 0.0, 1.0)
		return pow(t, 0.8)
	if diff < -dead:
		var t := clampf((-diff - dead) / (left_move_neutral * MOVE_BACK_RANGE), 0.0, 1.0)
		return -pow(t, 0.8)
	return 0.0


func _clear_calibration_samples() -> void:
	_calib_time = 0.0
	_calib_sum = 0.0
	_calib_count = 0
	_calib_min = 0.0
	_calib_max = 0.0


func _reset_move() -> void:
	left_move_ready = false
	left_move_axis = 0.0
	left_move = false
	left_depth = 0.0
	left_move_neutral = 0.0
	_axis = 0.0
	_depth_ready = false
	_hand_missing = 0.0
	_last_move_ok = false
	_clear_calibration_samples()
