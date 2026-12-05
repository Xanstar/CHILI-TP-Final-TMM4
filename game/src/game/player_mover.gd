class_name PlayerMover
extends CharacterBody3D
## El cuerpo de Kaiser, reducido a una cápsula que sigue a la cámara.
##
## Kaiser no camina solo: la mano izquierda lo empuja. Este nodo se encarga de
## dos cosas que no son de nadie más:
##
## 1. Convertir el gesto de avance en velocidad, con arranque y freno suaves.
## 2. Chocar contra el baño. Para eso le genera colisión a las mallas del GLB
##    una sola vez, al arrancar. La puerta también la tiene: cerrada bloquea el
##    paso y abierta libera el hueco.
##
## La cámara sigue siendo la cabeza: la cápsula se ubica debajo de ella y,
## después de moverse, devuelve la posición horizontal a la cámara. La altura
## de los ojos no cambia nunca.

@export_group("Avance")
## Metros por segundo a los que empuja la mano izquierda hacia adelante.
@export var speed := 1.0
## Metros por segundo al retroceder. Más lento que avanzar a propósito.
@export var back_speed := 0.7
## Cuánto tarda en alcanzar la velocidad máxima (m/s por segundo).
@export var acceleration := 2.4
## Cuánto tarda en frenar al soltar el gesto. Más alto = se clava antes.
@export var braking := 6.0

@export_group("Cuerpo")
## Radio de la cápsula, en metros. Tiene que entrar por los huecos del baño.
@export var body_radius := 0.22
## Altura total de la cápsula. El centro queda a esta distancia / 2 del piso.
@export var body_height := 1.10
## Distancia entre los ojos (la cámara) y el centro de la cápsula.
@export var eye_to_center := 0.54

## Velocidad horizontal actual. Positiva = adelante, negativa = atrás. Se expone
## para el HUD de depuración.
var move_speed := 0.0

var _shape: CollisionShape3D


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = body_radius
	capsule.height = body_height
	_shape.shape = capsule
	add_child(_shape)


## Le da colisión a todo lo que se pueda chocar del baño. Se llama una vez,
## después de que Room.build() haya instanciado el GLB.
func setup(room: Node) -> void:
	var started := Time.get_ticks_msec()
	var meshes := _build_room_collision(room)
	print("[Mover] colisión del baño: %d mallas en %d ms" % [
		meshes, Time.get_ticks_msec() - started])


## Avanza, retrocede o frena y deja la cámara en la posición nueva.
##
## [param camera] es la cabeza del jugador; [param axis] llega desde main.gd ya
## decidido: -1 = retroceder, 0 = quieto, +1 = avanzar. [param delta] es el
## tiempo del cuadro.
func advance(camera: Camera3D, axis: float, delta: float) -> void:
	if camera == null or not is_inside_tree():
		return

	axis = clampf(axis, -1.0, 1.0)
	var target := axis * (speed if axis >= 0.0 else back_speed)
	var rate := acceleration if absf(target) > absf(move_speed) else braking
	move_speed = move_toward(move_speed, target, rate * delta)

	# La cápsula siempre nace debajo de los ojos, aunque la cámara haya sido
	# recolocada (spawn, reinicio de escena, apagón).
	var eye := camera.global_position
	global_position = eye + Vector3(0.0, -eye_to_center, 0.0)

	if absf(move_speed) <= 0.001:
		return

	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return
	forward = forward.normalized()

	var motion := forward * move_speed * delta
	var collision := move_and_collide(motion)
	if collision != null:
		# No quedarse clavado contra una pared en diagonal: se intenta el resto
		# del movimiento pegado a la superficie. De frente, el resto es cero.
		var slide := motion.slide(collision.get_normal())
		if slide.length_squared() > 0.000001:
			move_and_collide(slide)
		move_speed *= 0.35

	camera.global_position = Vector3(global_position.x, eye.y, global_position.z)


func _build_room_collision(root: Node) -> int:
	var count := 0
	for child in root.get_children():
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null and _has_collision(mesh_instance):
			mesh_instance.create_trimesh_collision()
			mesh_instance.set_meta("player_collision", true)
			count += 1
		count += _build_room_collision(child)
	return count


## Solo las mallas visibles, con geometría y con un tamaño que valga la pena.
## Los adornos diminutos no bloquean a nadie y suman trabajo al motor.
func _has_collision(mesh_instance: MeshInstance3D) -> bool:
	if not mesh_instance.visible or mesh_instance.mesh == null:
		return false
	if mesh_instance.has_meta("player_collision"):
		return false
	if mesh_instance.mesh.get_surface_count() == 0:
		return false
	var box: AABB = mesh_instance.global_transform * mesh_instance.mesh.get_aabb()
	return box.size.length() >= 0.08
