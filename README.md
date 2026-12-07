# CHILI — TP Final TMM4

Documentación de trabajo del proyecto. Está escrita para el equipo: qué se
cambió respecto del repositorio original, cómo está armado el código y qué queda
pendiente. El detalle exhaustivo, commit por commit, está en
[CAMBIOS.md](CAMBIOS.md).

Repo original: [`SofiaDiaz-dm/TP-Final---TMM4`](https://github.com/SofiaDiaz-dm/TP-Final---TMM4),
commit `207f9dd`.

---

## 1. El juego y su enfoque

Kaiser está casi paralizado en el baño: solo puede mover la cabeza y empujar el
piso con la mano izquierda. CHILI, el bicho, se está muriendo del otro lado de la
puerta: hay que mirarlo de cerca, juntar tres remedios y entregárselos. Pero
mirarlo fascina, y fascinarse contagia.

El juego es un terror en primera persona con un solo movimiento: **la cámara es
el cuerpo del jugador** y la mano izquierda lo empuja hacia adelante o hacia
atrás. De ahí salen las cinco decisiones de diseño que explican todo el código:

1. **Un solo canal de entrada.** Todo se hace con la cabeza, las manos y los
   ojos. No hay teclado ni mouse, ni siquiera como respaldo: si el tracker no
   manda datos, no hay juego. Cada mano tiene un trabajo: la derecha agarra los
   remedios, la izquierda abre y cierra la puerta y regula el avance con la
   distancia de la palma a la cámara.
2. **Mirar es información y es costo.** Mirar a CHILI permite ver su estado y
   habilitar la entrega, pero sube el contagio. Cerrar los ojos lo espanta y
   acelera la infección. Nunca hay una acción gratis.
3. **La salida fácil es la trampa.** Cerrar la puerta corta el contagio, pero
   consume energía; cuando se agota, se apaga la luz y CHILI entra. La única
   salida buena es curarlo, no encerrarse.
4. **Sin tutorial.** El HUD no explica: la lista de la esquina son los remedios
   que faltan y el brillo de cada objeto dice si ya se puede agarrar.
5. **Moverse cuesta un gesto.** La palma izquierda abierta es un joystick de
   profundidad: acercarla a la cámara avanza y alejarla retrocede. Al principio
   se calibra sola, con la mano quieta a media distancia; alrededor de ese
   neutro hay una zona muerta para que no tiemble. No hay strafe: para ir de
   costado se gira la cabeza y se avanza. La cápsula choca con el baño, así que
   el movimiento no sirve para atravesar paredes ni la puerta cerrada.

El resultado son cuatro finales, y solo uno es bueno: `ayuda` (los tres
remedios), `pérdida` (CHILI se apaga solo), `contemplación` (contagio al máximo)
y `oscuridad` (apagón).

---

## 2. Qué cambió respecto del repo original

El repo original tenía el juego repartido en tres versiones mezcladas y varios
problemas que impedían usarlo. Esto es lo que se resolvió, en orden de impacto:

| Problema en `207f9dd` | Qué se hizo |
| --- | --- |
| `project.godot` apuntaba a `node_2d.tscn`, una escena de prueba vacía: F5 no abría el juego | La escena principal es `game/main.tscn` |
| Tres versiones del mismo juego (`juego.gd` 2D, `juego3d.gd` 3D, escenas de prueba) | Se conserva solo el 3D; se borran la versión 2D y las escenas sueltas |
| `juego3d.gd` de 665 líneas hacía geometría, reglas, estados y HUD | Se partió por responsabilidad en `game/src/` (ver sección 3) |
| `ojos.py` tenía un salto de línea entre cada línea y todo en el ámbito global | `tracker/tracker.py` con clase y argumentos de línea de comandos |
| La mirada salía de blendshapes: confundía "mirar de reojo" con "girar la cabeza" | Pose por landmarks en grados, con signo independiente del espejado |
| Los ojos pequeños se leían como cerrados | Parpadeo por EAR (apertura real del ojo) en vez de blendshapes |
| MediaPipe devolvía `"None"` en todos los gestos de mano | Fallback por geometría de los dedos y derecha/izquierda por posición en la imagen |
| "Sin cara" contaba como "ojos cerrados" y penalizaba | Son estados distintos; la mecánica se apaga cuando no hay lectura |
| No había calibración: la cámara nacía mirando al piso | Cero de cabeza y baseline de párpados calibrados solos |
| El cuarto era de primitivas y los remedios flotaban en el aire | Baño GLB y remedios GLB apoyados sobre la repisa |
| El final de los tres remedios quedó inalcanzable tras los primeros arreglos | Restaurado, y un solo final por partida |
| El apagón terminaba en negro sin mostrar nada | Vuelve la luz, CHILI aparece adelante y recién después cae el cartel |
| No había README, ni pruebas, ni forma de abrir el juego | README, prueba de humo y sondas de desarrollo |

**Mecánica nueva: locomoción con la mano izquierda.** El original no permitía
mover al jugador. Ahora la palma izquierda abierta funciona como un joystick de
profundidad: acercarla a la cámara hace avanzar y alejarla hace retroceder, en
la dirección de la mirada. La primera vez se calibra sola con la mano quieta a
media distancia (y se vuelve a calibrar si la bajás un rato). El puño sigue
cerrando la puerta y no mueve, así que las dos acciones no se pisan. La cámara
no se desplaza de costado: solo adelante y atrás.

**Asistencia de agarre.** Cuando un remedio cae cerca de la mira, la cámara se
asoma unos grados (hasta 7° horizontal y 4° vertical) para centrarlo. Además, el
gesto de agarre acepta el remedio más cercano dentro de un cono más amplio, así
que no hace falta clavarlo en el centro de la pantalla.

**Espejo funcional.** El espejo del lavabo ya no es una textura muerta: renderiza
la escena desde una cámara reflejada en su plano. Se actualiza solo cuando está a
la vista y a media resolución, para no castigar el rendimiento. La pared que
queda detrás del vidrio se excluye del render del espejo para que no tape el
baño.

**Manos y muñeco.** Las manos en primera persona son los PNG de Kaiser (abierta
y cerrada, cinco etapas de contagio). El cuerpo que aparece en el espejo usa las
**cinco imágenes nuevas renderizadas en 3D** en un billboard cruzado: dos planos
con la misma imagen a 90°, y el conjunto gira con la mirada. Se recortó el fondo
negro a alfa. El contagio elige la etapa. Como los planos son de doble cara, el
muñeco se **funde cuando no mirás el espejo**, para que la cara no aparezca desde
atrás. La cámara principal no lo ve; solo lo refleja el espejo. La cinemática es
el video real, no el cartel de “cinemática”: el MP4 se convirtió a OGG Theora
porque Godot no reproduce MP4 de forma nativa.

En el medio del desarrollo se agregó un modo con mouse y tecla `E` para poder
probar sin cámara. **Ese modo ya no existe**: se sacó entero (mouse_input,
free-look, `E`, `WASD`, `P`, `C`, `Esc`, `F1`, `F2`, `Enter`, `--mouse`). Los
valores que se eligieron con esas teclas (spawns, altura de la repisa) quedaron
fijos en el código.

---

## 3. Cómo está organizado el código

```
game/                  Proyecto Godot 4.6 (esta es la carpeta que se abre)
  main.tscn            Escena de entrada
  src/
    input/
      eye_input.gd     Autoload. Única fuente de entrada del juego
      udp_tracker.gd   Abre el puerto 4242 y entrega paquetes
    game/
      main.gd          Orquestador: reglas, estados, finales y HUD
      gaze_camera.gd   La cabeza de Kaiser: mirada y giro de 360°
      player_mover.gd  La cápsula: avance, freno y colisión con el baño
      planar_mirror.gd El espejo del lavabo: cámara reflejada y vidrio
    world/
      room.gd          El baño, la puerta del GLB, las luces
      chili.gd         CHILI: deterioro, respiración, posición
      door.gd          Estado de la puerta
      pickup.gd        Un remedio: modelo, apoyo, brillo, entrega
      kaiser_doll.gd   El muñeco del espejo: billboard cruzado con los renders 3D
    core/
      shapes.gd        Fábrica de mallas, materiales y luces
      cli.gd           Banderas de línea de comandos
    ui/
      first_person_hands.gd Las manos 2D de Kaiser (5 etapas)
      hud.gd           Viñeta, párpados, lista, objetivo, finales
  assets/
    bathroom/          El baño (GLB de itch.io, licencia sin confirmar)
    remedies/          Botiquín, frasco y paño (GLB CC0 de Grab3D)
    ui/hands/          Manos abiertas/cerradas por etapa de contagio
    ui/kaiser/         Renders 3D del muñeco, una etapa por imagen
    video/intro.ogv    Cinemática (convertida del MP4 original)
  dev/                 Herramientas de verificación (sección 7)
tracker/
  tracker.py           Cámara -> UDP: cabeza, parpadeo y gestos
  pose.py              Geometría pura: landmarks -> grados. Sin MediaPipe
  hands.py             Geometría pura: gestos de la mano. Sin MediaPipe
  test_pose.py         Pruebas de esa geometría, sin cámara
  test_hands.py        Pruebas de los gestos de mano, sin cámara
  probe.py             Prueba en vivo con ventana guía
  models/              Modelos .task de MediaPipe
```

**Regla de dependencia:** `main.gd` decide, los actores dibujan o leen. Ningún
nodo del mundo consulta el estado del juego ni a `EyeInput`; recibe valores ya
calculados en su `apply()`. Si un actor necesita saber algo, se le pasa por
parámetro: no se agrega un singleton.

Un archivo nuevo tiene que caer en una de esas carpetas. Si hace dos cosas, son
dos archivos.

---

## 4. Contratos entre módulos

Estos son los puntos donde se toca el código de otro. Cambiarlos rompe cosas.

### `EyeInput` (autoload)

```gdscript
var tracking: bool          # hay cara confiable
var head: Vector2           # pose en grados: X = giro (+ izquierda), Y = cabeceo (+ arriba)
var blink_l: float          # 0 = abierto, 1 = cerrado
var blink_r: float
var blink: float            # promedio, solo efecto visual
var eyes_closed_time: float # segundos con los dos ojos cerrados (mecánica)
var hand: bool              # mano derecha a la vista (agarra)
var gesture: String         # "None", "Open_Palm", "Closed_Fist", ...
var left_hand: bool         # mano izquierda a la vista (puerta y locomoción)
var left_gesture: String
var left_move_axis: float   # -1 = retroceder, 0 = quieto, +1 = avanzar
var left_move: bool         # hay un eje distinto de cero
var left_move_ready: bool   # la mano ya tiene un neutro calibrado
var left_depth: float       # tamaño suavizado de la mano (profundidad)
var left_move_neutral: float
var hand_depth: float       # tamaño crudo que manda el tracker
var palm_ready: bool        # la palma lleva abierta el tiempo mínimo

const MOVE_GESTURE := "Open_Palm"   # postura de locomoción
signal grab                 # palma -> puño
func hand_obstructs() -> bool
func calibrate_blink() -> void
```

`_ingest(frame, delta)`, `_update_grab(delta)` y `_update_move(delta)` son
internos, pero son la puerta de entrada de las pruebas: `dev/smoke` los usa para
inyectar paquetes sin cámara.

### `PlayerMover`

```gdscript
func setup(room: Node) -> void                                       # colisión del baño
func advance(camera: Camera3D, axis: float, delta: float) -> void     # -1..+1
var move_speed: float                                                 # firmada
```

`advance()` es la **única** fuente de desplazamiento. La cápsula se ubica debajo
de la cámara, choca contra las mallas del baño y devuelve la posición horizontal
a la cámara; la altura de los ojos nunca cambia. La puerta del GLB también tiene
colisión, así que cerrada bloquea y abierta libera el hueco. El eje llega ya
decidido desde `main.gd`: positivo avanza (más rápido) y negativo retrocede (más
lento, `back_speed`).

### `PlanarMirror`

```gdscript
func setup(room: Node, viewer: Camera3D) -> void
func save_debug_image(path: String) -> void   # solo para dev/mirror_shot
```

`setup()` busca el espejo más cercano a la cámara (en el baño jugable es
`Mirror_001`), mide su AABB para ubicar el vidrio y crea un `SubViewport` con una
cámara reflejada. El vidrio es un quad que muestrea ese render con `SCREEN_UV`.
La pared y el marco que quedan entre la cámara reflejada y el vidrio se sacan del
render del espejo (capa 2), así no tapan el baño; la cámara principal los sigue
viendo. El reflejo se actualiza solo cuando el espejo entra en el cono de la
cámara y se renderiza a `render_scale` de la ventana.

### Detección de la cabeza

`pose.py` proyecta la nariz sobre el eje real de los ojos: el componente a lo
largo de la línea entre las esquinas es el giro y el perpendicular es el
cabeceo. Así inclinar la cabeza de costado (roll) no se lee como girar.
`tracker.py` descarta un salto de más de 25° entre dos cuadros (salvo que se
repita tres veces), y el juego calibra el cero promediando la pose durante el
arranque en vez de copiar un solo cuadro.

### Asignación de manos

Con dos manos, la de la izquierda de la imagen (ya espejada) es la izquierda del
jugador. Con una sola mano eso no alcanza: una izquierda levantada cerca del
centro se confundía con la derecha. Ahora se usa la posición respecto de la cara
y, si está centrada, la etiqueta de MediaPipe (`Left`/`Right`). `--mirror-hands`
sigue existiendo para invertir todo si la cámara o los modelos vienen al revés.

### `GazeCamera`

```gdscript
func follow(head: Vector2, can_look: bool, can_turn: bool, delta: float) -> void
func set_assist(yaw_delta: float, pitch_delta: float, delta: float) -> void
func set_zoom(held: bool, fascination: float, delta: float) -> void   # held siempre false: zoom apagado
func recenter(to_heading := 0.0) -> void
func heading_degrees() -> int
func base_heading_degrees() -> float
func base_pitch_degrees() -> float
```

`follow()` es la **única** fuente de rotación de la cabeza: pisa
`rotation_degrees` en cada frame. El giro horizontal y el cabeceo tienen
ganancias separadas (`gain` para X, `pitch_gain` para Y): se mira más a los
costados y menos arriba/abajo, para que el eje vertical sea más fino. Para una
toma fija hay que usar una `Camera3D` aparte, como hacen las escenas de `dev/`.

`set_assist()` agrega el pequeño giro hacia el remedio objetivo **después** de
`follow()`, calculado contra la orientación base de la cabeza. No es una segunda
fuente de rotación: es un offset limitado (±7° / ±4°) que se suelta solo cuando
no hay objetivo.

### `Pickup`

```gdscript
func setup(display_name: String, model: PackedScene, at: Vector3, yaw: float, size := 1.0)
func is_available() -> bool
func set_highlight(energy: float)          # brillo de "esto se puede agarrar"
func attach_to(hand: Node3D)
func detach_to(parent: Node)
func deliver()
```

`setup()` mide el modelo con su AABB y lo apoya solo: los GLB tienen el pivote en
la base, así que `at.y` es la altura de la superficie. El brillo se pinta sobre
los materiales del propio modelo.

### `Room`, `Chili`, `KaiserDoll`, `FirstPersonHands`, `Hud`

```gdscript
room.build(clear_zones)          # construye el baño y busca la puerta del GLB
room.set_door_closed(closed)
chili.apply(delta, bait, flash)
kaiser.apply(delta, contagion, camera, floor_y)   # muñeco del espejo
hands.apply(delta, contagion, right_visible, right_fist,
	left_visible, left_fist, left_move)
hud.set_pending(names, visible); hud.set_target(text); hud.set_status(text)
```

`kaiser` es el muñeco del espejo: un billboard cruzado (dos planos a 90°) detrás
del jugador, con las cinco imágenes renderizadas en 3D, que gira con la mirada.
El contagio elige la etapa. Se funde cuando el jugador deja de mirar el espejo,
así el cruce de doble cara no muestra la cara desde atrás. `hands` son las dos
manos 2D del HUD, con sus cinco etapas PNG. La mano derecha se cierra al agarrar
y la izquierda al cerrar la puerta; el avance levanta la izquierda.

---

## 5. Dónde se toca cada cosa

| Quiero cambiar... | Archivo |
| --- | --- |
| Qué remedios hay, dónde y de qué tamaño | `game/src/game/main.gd` (`REMEDIES`, `DECK_Y`) |
| Posición inicial del jugador o de CHILI | `DEFAULT_PLAYER_POS` / `DEFAULT_CHILI_POS` en `main.gd` |
| Velocidad del contagio, curación, apagón | exports de `main.gd` (`contagion_rate`, `cure_per_delivery`, `door_energy_drain`, `blackout_*`) |
| Velocidad, aceleración y colisión del avance | exports de `player_mover.gd` (`speed`, `back_speed`, `acceleration`, `braking`, `body_*`) |
| Cómo se siente el giro de la cabeza | exports de `gaze_camera.gd` (`gain`, `pitch_gain`, `dead_zone`, `pitch_bias`, `max_pitch_*`, `edge_*`) |
| Cuánto se asoma la cámara a un remedio | `assist_*` en `gaze_camera.gd` y `GRAB_FALLBACK_ANGLE` en `main.gd` |
| Resolución y margen del espejo | `render_scale`, `surface_margin` y `tint` en el nodo `Mirror` |
| Etapas de las manos | `assets/ui/hands/`; el contagio elige 1–5 |
| Etapas del muñeco del espejo | `assets/ui/kaiser/`; el contagio elige 1–5 |
| La cinemática | `CINEMATIC_PATH` en `game_flow.gd` y `assets/video/intro.ogv` |
| Qué cuenta como "estar mirando" | `focus_angle`, `remedy_angle` y el cono de lock-on en `main.gd` |
| El texto de los finales | `ENDINGS` en `main.gd` |
| La geometría o la decoración del baño | `room.gd` |
| El HUD (colores, posición, viñeta) | `hud.gd` |
| Qué hace un gesto | `eye_input.gd` (detección) y `main.gd` (consecuencia) |
| Ángulos de la cabeza, EAR, manos | `tracker/pose.py` y `tracker/tracker.py` |

---

## 6. Correr el proyecto

Requisitos:

1. **Godot 4.6** (versión estándar, no hace falta la de C#).
2. **Python 3.10–3.12** con las dependencias del tracker:

```bash
python -m venv .venv
.venv\Scripts\pip install -r tracker/requirements.txt
```

En Linux o macOS: `python3 -m venv .venv` y `.venv/bin/pip install -r ...`.

El juego necesita el tracker para tener entrada, y el orden importa:

```bash
python tracker/tracker.py     # primero el tracker
godot --path game             # después el juego
```

En Windows, `run-game.bat` hace las dos cosas y avisa si falta Python,
`mediapipe` o Godot. `open-editor.bat` abre solo el editor.

Sin los atajos, el proyecto se abre desde el gestor de Godot con **Import** →
`game/project.godot`, o con `godot --path game`. El doble click sobre
`project.godot` funciona solo si Godot se instaló con el instalador.

Para no instalar Godot, dejá el ejecutable portable `Godot_v*_win64.exe` en la
carpeta `tools/` del repo (está en `.gitignore`): `run-game.bat` y
`open-editor.bat` lo buscan ahí antes de rendirse.

### Banderas

```bash
godot --path game -- --auto                 # arranca sin esperar la calibración
python tracker/tracker.py --no-preview      # sin ventana de cámara
python tracker/tracker.py --fake            # datos sintéticos, sin cámara
python tracker/tracker.py --mirror-hands    # invierte izquierda/derecha
python tracker/tracker.py --help
```

En Windows, `run-game.bat --mirror-hands` pasa esa bandera al tracker.

### Cinemática

La cinemática vive en `game/assets/video/intro.ogv` y reemplaza al cartel de
texto. Godot no reproduce MP4 de forma nativa; si la cambiás, convertí el MP4
con ffmpeg:

```bash
ffmpeg -i nueva.mp4 -vf scale=1280:720 -c:v libtheora -q:v 8 \
    -c:a libvorbis -q:a 5 game/assets/video/intro.ogv
```

`--fake` es la forma de trabajar en el código sin webcam: manda datos sintéticos
por el mismo protocolo, así el juego se comporta igual que con cámara.

---

## 7. El protocolo tracker ↔ juego

Un JSON por paquete UDP a `127.0.0.1:4242`:

```json
{
  "face": true,
  "head_yaw": 12.4,
  "head_pitch": -3.1,
  "blink_l": 0.02,
  "blink_r": 0.05,
  "hand": true,
  "gesture": "Closed_Fist",
  "left_hand": true,
  "left_gesture": "Open_Palm",
  "hand_depth": 0.031
}
```

- `head_yaw` / `head_pitch` en **grados**. Positivo = izquierda del jugador /
  mentón arriba. Los saca `pose.py` de la geometría de la cara, ya compensados
  para que inclinar la cabeza de costado no los altere.
- `blink_l` / `blink_r`: 0 = abierto, 1 = cerrado, por ojo (EAR).
- `gesture` / `left_gesture`: `"None"`, `"Open_Palm"`, `"Closed_Fist"`, etc.
  `gesture` es la mano derecha (agarra) y `left_gesture` la izquierda:
  `"Open_Palm"` (o `"None"`, cuando MediaPipe no la clasifica) habilita la
  locomoción, `"Closed_Fist"` cierra la puerta y, mirando la puerta cerrada, la
  palma la abre.
- `hand_depth`: tamaño de la mano izquierda en la imagen (0 = lejos, grande =
  cerca). Es la profundidad que usa el juego: acercarla avanza y alejarla
  retrocede. Sin este campo la locomoción no funciona.
- `face: false` significa "sin lectura", no "ojos cerrados". Los campos de la
  cara no vienen en ese caso.

**Si se agrega un campo hay que tocar los dos lados**: `tracker/tracker.py` para
mandarlo y `eye_input.gd` para leerlo. El payload es el contrato; el juego no
sabe nada de Python.

---

## 8. Pruebas y herramientas

Todo corre sin ventana y sin cámara.

```bash
godot --headless --path game res://dev/smoke.tscn        # SMOKE: OK
godot --headless --path game res://dev/probe_surface.tscn # REMEDIOS: OK
python tracker/test_pose.py                               # POSE: OK
python tracker/test_hands.py                              # MANOS: OK
```

- **`dev/smoke.tscn`** levanta la escena real e inyecta paquetes en `EyeInput`.
  Prueba los gestos de verdad: palma + puño agarra, un puño sostenido no repite,
  soltar devuelve el remedio, mano abierta mirando a CHILI entrega, el HUD
  enseña el gesto, la puerta abre y cierra con la mano izquierda (y la derecha,
  mirando la puerta, no la toca), la cámara se asoma al remedio cercano, la
  palma de la mano izquierda se calibra, acercarla avanza, alejarla retrocede y
  la cápsula frena contra una pared, el arranque automático, el final de los
  tres remedios y el apagón.
- **`dev/probe_surface.tscn`** mide la repisa con raycasts y avisa si un remedio
  quedó `FLOJA`, `HUNDIDA` o haciendo `PUENTE` sobre el hueco del lavabo.
- **`dev/probe_deck.tscn`** mapea la mesada: qué tramos son planos. Se usó para
  elegir los tres lugares.
- **`dev/remedy_shot.tscn`**, **`blackout_shot.tscn`**, **`door_shot.tscn`**
  renderizan una toma fija de cada cosa para revisarla sin jugar.
- **`dev/mirror_shot.tscn`** arma el baño con esferas de prueba y guarda en
  `user://` la vista principal y el render interno del espejo.
- **`tracker/probe.py`** prueba la detección en vivo: abre la cámara, guía por
  seis posiciones y guarda un JSON con lecturas y un PNG por fase. Sirve para
  separar "no detecta la cara" de "los ángulos no se mueven".
- **`tracker/test_pose.py`** verifica el signo de los ángulos y el EAR con caras
  sintéticas, sin MediaPipe.
- **`tracker/test_hands.py`** verifica el respaldo geométrico de los gestos y la
  asignación izquierda/derecha con una o dos manos.
- **Consola del tracker:** imprime `[manos] cara=...` cada vez que cambia la
  asignación (etiqueta de MediaPipe, posición en X y lado elegido). Si la
  izquierda y la derecha salen invertidas, se arregla con `--mirror-hands`.

Antes de abrir el editor después de tocar código conviene correr las cuatro
primeras: son las que avisan si se rompió una regla.

---

## 9. Ramas

| Rama | Qué tiene |
| --- | --- |
| `main` | El juego actual: solo cámara, baño GLB, remedios con modelos, refactor en módulos. |
| `legacy/original-camara` | El juego original de `207f9dd` tal cual, con el tracker nuevo y un adaptador en `Godot/eye_input.gd`. Sirve para comparar. |
| `original` | `207f9dd` intacto, sin tocar. |

`upstream` apunta al repo de Sofia. `origin` es este repo.

---

## 10. Estado y pendientes

Lo que funciona hoy está verificado con las pruebas de la sección 8 y con el
tracker `--fake` de punta a punta.

Lo que falta o está flojo, ordenado por prioridad:

- **El zoom está apagado.** La mano izquierda ahora abre y cierra la puerta y
  regula el avance/retroceso con la profundidad de la palma;
  `GazeCamera.set_zoom()` queda en el código pero se llama con `held = false`.
  Hay que arreglar el bug que tenía antes de volver a atarlo a un gesto.
- **La locomoción está calibrada a ojo.** `speed`, `back_speed`, `acceleration`
  y `braking` en `player_mover.gd`; `MOVE_DEAD_ZONE`, `MOVE_FORWARD_RANGE` y
  `MOVE_BACK_RANGE` en `eye_input.gd`. La sensación depende del tamaño de la
  mano y de la cámara, así que puede necesitar ajuste. La cápsula mide 1,10 m y
  el centro está 0,54 m debajo de los ojos: si el jugador es mucho más alto o
  más bajo, conviene tocar `eye_to_center`. La colisión se genera de las mallas
  del GLB al arrancar (unos 60 ms), así que no hay que hornearla en el editor.
- **La asistencia de agarre está a ojo.** `assist_max_yaw` / `assist_max_pitch`
  en `gaze_camera.gd` y `GRAB_FALLBACK_ANGLE` en `main.gd`. Si marea, bajarlos;
  si sigue costando agarrar, subir el cono (`remedy_angle`) o el fallback.
- **La cabeza está más estable pero falta probarla con más caras.**
  `pose.py` compensa el roll, `tracker.py` descarta saltos de más de 25° y la
  calibración promedia 1,2 s. Si con otra cámara o con anteojos salta, los
  números a tocar son `MAX_ANGLE_JUMP`, `HEAD_SMOOTHING` y `GazeCamera.smoothing`.
  Las ganancias separadas (`gain` / `pitch_gain`) se ajustan en el inspector del
  nodo `Camera`.
- **El desorden procedural está apagado** (`CLUTTER_COUNT = 0` en `room.gd`): el
  baño quedó limpio. Si se quiere más caos, hay que revisar que no tape los
  remedios ni la puerta.
- **No hay tests de UI ni de la escena completa**: `smoke` cubre las reglas, no
  el dibujo.
- **La sensibilidad del gesto está calibrada a ojo.** `PALM_HOLD`, `FIST_HOLD` y
  `GRAB_COOLDOWN` en `eye_input.gd` pueden necesitar ajuste con otras cámaras.
- **El espejo del lavabo es el único reflectante.** El otro `Mirror` del GLB
  está en una copia lejana del cuarto y queda sin reflejo. El render del espejo
  usa una pared menos (`Wall_Dam1...` y las del pasillo) para que la cámara
  reflejada no quede tapada; si se cambia el baño, revisar `_exclude_blockers_behind`.
- **Las manos y el muñeco tienen cinco etapas fijas.** No son animaciones: el
  contagio elige la imagen 1–5. Las manos usan `assets/ui/hands` y el muñeco usa
  los renders 3D de `assets/ui/kaiser` en un billboard cruzado de dos planos que
  gira con la mirada y se funde cuando no mirás el espejo. Para volumen real
  habría que pasar a un GLB o a un relieve con mapa de profundidad; las imágenes
  nuevas ya tienen el sombreado 3D pintado y el cruce les da algo de volumen al
  girar.
- **La cinemática pesa ~9 MB.** Está en OGG Theora (1280×720) porque Godot no
  reproduce MP4; el comando de conversión está en la sección 6.
- **Los spawns están fijos.** Se eligen editando `main.gd` o
  `user://positions.cfg`.

