"""Geometría de las manos a partir de landmarks.

Solo geometría: no importa MediaPipe ni OpenCV, así que se puede probar sin
cámara (ver test_hands.py).

Se usa como respaldo cuando el reconocedor de gestos de MediaPipe devuelve
"None": la posición de las puntas respecto de las articulaciones alcanza para
distinguir una palma abierta, un puño y un índice apuntando.

Los landmarks llegan con la imagen ya espejada, así que "arriba" en la imagen
sigue siendo "arriba" para el jugador.
"""

from __future__ import annotations

# Índices de MediaPipe: (punta, articulación PIP) de índice, medio, anular y meñique.
FINGERS = ((8, 6), (12, 10), (16, 14), (20, 18))
# Para el pulgar se compara la punta con su articulación, en horizontal.
THUMB_TIP = 4
THUMB_IP = 3
# A partir de esta distancia respecto de la cara, la posición física de una mano
# sola es más confiable que la etiqueta del modelo.
HAND_SIDE_MARGIN = 0.15


def _extended_fingers(landmarks) -> tuple[list[int], bool]:
    """Devuelve qué dedos están estirados y si el pulgar también lo está.

    Un dedo está estirado cuando su punta queda por encima de la articulación
    PIP en la imagen. Sirve para manos más o menos verticales, que es como se
    levantan frente a la cámara en este juego.
    """
    extended: list[int] = []
    for i, (tip, pip) in enumerate(FINGERS):
        if landmarks[tip].y < landmarks[pip].y:
            extended.append(i)
    # El pulgar se estira hacia el costado, no hacia arriba.
    thumb = abs(landmarks[THUMB_TIP].x - landmarks[THUMB_IP].x) > 0.04
    return extended, thumb


def classify_hand(landmarks) -> str:
    """Clasifica la mano por la geometría de los dedos.

    Devuelve uno de los gestos que usa el juego:

    - ``Open_Palm``: los cuatro dedos estirados (o tres más el pulgar).
    - ``Closed_Fist``: ningún dedo estirado (a lo sumo el pulgar suelto).
    - ``Pointing_Up``: solo el índice estirado; es el gesto de avanzar.
    - ``None``: cualquier otra combinación (no se arriesga una acción).
    """
    extended, thumb = _extended_fingers(landmarks)
    if len(extended) >= 4 or (len(extended) == 3 and thumb):
        return "Open_Palm"
    # Un puño con el pulgar suelto sigue siendo un puño: el pulgar no agarra.
    if not extended:
        return "Closed_Fist"
    if extended == [0] and not thumb:
        return "Pointing_Up"
    return "None"


def single_hand_is_right(
    center_x: float,
    face_center_x: float | None = None,
    handedness: str = "",
    confidence: float = 0.0,
) -> bool:
    """Decide si una mano sola es la derecha del jugador.

    La posición respecto de la cara es lo más confiable cuando la mano está
    claramente a un lado. Si está centrada (por ejemplo, levantada delante del
    pecho), se usa la etiqueta de MediaPipe, que después de espejar la imagen
    corresponde a la mano real. Si tampoco hay etiqueta, se cae al centro de
    la pantalla.
    """
    if face_center_x is not None:
        offset = center_x - face_center_x
        if abs(offset) > HAND_SIDE_MARGIN:
            return offset > 0.0
    if confidence >= 0.5 and handedness in ("Left", "Right"):
        return handedness == "Right"
    reference = face_center_x if face_center_x is not None else 0.5
    return center_x > reference


def assign_hand_sides(
    centers: list[float],
    handedness: list[str] | None = None,
    confidences: list[float] | None = None,
    face_center_x: float | None = None,
    mirror: bool = False,
) -> list[bool]:
    """Devuelve, por mano, si es la derecha del jugador.

    Con dos manos alcanza con ordenarlas por X: la de la izquierda de la imagen
    (ya espejada) es la izquierda del jugador. Con una sola se usa la posición
    respecto de la cara y, si está centrada, la etiqueta de MediaPipe. Esto
    evita que una mano izquierda levantada sola y cerca del centro se confunda
    con la derecha.
    """
    count = len(centers)
    if count == 0:
        return []

    sides = [False] * count
    if count >= 2:
        order = sorted(range(count), key=lambda index: centers[index])
        for position, index in enumerate(order):
            # La primera es la izquierda; el resto, la derecha.
            sides[index] = position > 0
    else:
        label = handedness[0] if handedness else ""
        confidence = confidences[0] if confidences else 0.0
        sides[0] = single_hand_is_right(
            centers[0], face_center_x, label, confidence)

    if mirror:
        sides = [not side for side in sides]
    return sides
