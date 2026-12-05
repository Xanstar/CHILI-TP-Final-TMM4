"""Prueba del respaldo geométrico de las manos. Sin cámara ni MediaPipe.

    python tracker/test_hands.py
"""

import sys
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).parent))
import hands  # noqa: E402

_failures = 0


def landmark(x: float, y: float) -> SimpleNamespace:
    return SimpleNamespace(x=x, y=y)


def hand(extended: list[int], thumb: bool) -> list:
    """Arma 21 landmarks con los dedos pedidos estirados."""
    points = [landmark(0.50, 0.80)] * 21
    xs = {0: 0.45, 1: 0.50, 2: 0.55, 3: 0.60}
    for i, (tip, pip) in enumerate(hands.FINGERS):
        points[pip] = landmark(xs[i], 0.45)
        points[tip] = landmark(xs[i], 0.30 if i in extended else 0.55)
    points[hands.THUMB_TIP] = landmark(0.35 if thumb else 0.47, 0.55)
    points[hands.THUMB_IP] = landmark(0.45, 0.55)
    return points


def expect(condition: bool, description: str, value: object = "") -> None:
    global _failures
    if not condition:
        _failures += 1
        print(f"MAL  {description}: {value}")


def main() -> int:
    expect(hands.classify_hand(hand([0, 1, 2, 3], True)) == "Open_Palm",
           "los cuatro dedos y el pulgar son palma abierta")
    expect(hands.classify_hand(hand([0, 1, 2, 3], False)) == "Open_Palm",
           "los cuatro dedos sin pulgar también son palma abierta")
    expect(hands.classify_hand(hand([], False)) == "Closed_Fist",
           "sin dedos estirados es puño")
    expect(hands.classify_hand(hand([], True)) == "Closed_Fist",
           "el pulgar suelto no arruina el puño")
    expect(hands.classify_hand(hand([0], False)) == "Pointing_Up",
           "solo el índice estirado es el gesto de avanzar")
    expect(hands.classify_hand(hand([0], True)) != "Pointing_Up",
           "índice y pulgar ya no son el gesto de avanzar")
    expect(hands.classify_hand(hand([0, 1], False)) == "None",
           "dos dedos no disparan ninguna acción")

    # Asignación de izquierda/derecha.
    expect(hands.assign_hand_sides([0.30, 0.70]) == [False, True],
           "con dos manos, la de la izquierda de la imagen es la izquierda")
    expect(hands.assign_hand_sides([0.30, 0.70], mirror=True) == [True, False],
           "--mirror-hands invierte las dos manos")
    expect(hands.single_hand_is_right(0.50, 0.50, "Left", 0.9) is False,
           "una mano centrada con etiqueta Left es la izquierda")
    expect(hands.single_hand_is_right(0.50, 0.50, "Right", 0.9) is True,
           "una mano centrada con etiqueta Right es la derecha")
    expect(hands.single_hand_is_right(0.30, 0.50, "Right", 0.9) is False,
           "si está claramente a la izquierda de la cara gana la posición")
    expect(hands.single_hand_is_right(0.70, 0.50, "Left", 0.9) is True,
           "si está claramente a la derecha de la cara gana la posición")
    expect(hands.single_hand_is_right(0.45, 0.50, "Left", 0.9) is False,
           "cerca del centro manda la etiqueta Left")
    expect(hands.single_hand_is_right(0.55, 0.50, "Right", 0.9) is True,
           "cerca del centro manda la etiqueta Right")
    expect(hands.single_hand_is_right(0.62, 0.50, "Left", 0.9) is False,
           "un poco a la derecha de la cara todavía manda la etiqueta Left")

    if _failures == 0:
        print("MANOS: OK")
    return 0 if _failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
