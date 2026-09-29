# Simulador Igla

Simulador en Godot 4 para entrenar al operador del lanzador portátil Igla con un **facsímil** del lanzador. El facsímil lleva una IMU en el tubo y los controles reales. Se practica la secuencia de **detección y disparo**, y el instructor la sigue desde una **consola aparte**, con radar, estado del lanzador y cámaras. Al final recibe una evaluación con tiempos y errores.

Los valores tácticos (vida de la fuente, campo del buscador, alcance, velocidad del misil…) son **parámetros genéricos de entrenamiento** en `datos/parametros.json`; no son datos técnicos del sistema real.

## Qué se entrena

1. Retirar la **tapa** del tubo.
2. Activar la **fuente (BCU)**. Tarda unos segundos en estar lista y dura un tiempo limitado; si se agota sin disparar hay que cambiarla.
3. **Detectar** la aeronave a simple vista y encararla. De noche solo se ven sus luces de navegación.
4. **Interrogar con el IFF**: un amigo responde con tres pitidos; "sin respuesta" da un tono grave.
5. **Gatillo a la primera etapa**: el buscador se enciende y, si capta el blanco, suena el **tono de captura**.
6. **Gatillo a fondo**: con captura sale el misil; sin captura el disparo se bloquea.

La firma térmica depende del aspecto del blanco: de cola se ve mucho y de frente poco. El selector **persecución / encuentro** cambia la sensibilidad del buscador. El misil sale con una leve sobreelevación y se guía por navegación proporcional. Explota por espoleta de proximidad y puede irse detrás de una bengala.

Al terminar se ven el puntaje y los errores de procedimiento. Todo se guarda en `%APPDATA%\SimuladorIgla\resultados\*.json`. Los errores se clasifican así:

| Gravedad | Casos |
|---|---|
| Leve | Orden incorrecto |
| Media | Disparo sin captura, sin IFF, fuera de alcance, fuente agotada |
| Grave | Disparo contra aeronave amiga: puntaje 0 |

Para aprobar hacen falta tres cosas:

- **Todos los enemigos derribados.** Si uno escapa o sigue en vuelo al acabarse el tiempo, el ejercicio reprueba siempre, aunque el puntaje alcance (`evaluacion.reprobar_si_escapa`).
- **Ningún error grave.**
- **Al menos 70 puntos.**

La pantalla de resultados dice el motivo cuando no se aprueba.

## Dos pantallas: proyección y consola

- **Proyección** (monitor del proyector): solo la escena que ve el operador y la mira colimadora. No muestra nada del instructor. Entre ejercicios dice "en espera".
- **Consola del instructor** (otro monitor):
  - **Menú:** operador, escenario (con un filtro por tipo y una vista previa: mapa de rutas y, con el botón, la escena en 3D en la proyección, sin lanzador), condiciones (clima, hora, cielo, ambiente) y en qué monitor va cada ventana. La configuración de monitores se guarda en `%APPDATA%\SimuladorIgla\puesto.json`.
  - **Ejercicio:**
    - Lámparas de estado: tubo, tapa, fuente (con su tiempo), buscador, selector, última respuesta del IFF, misiles y facsímil.
    - Contadores de 7 segmentos de misiles y segundos de la fuente (BCU).
    - Indicador grande: **BLANCO ENGANCHADO** / BUSCANDO / SIN CAPTURA.
    - Barra de señal IR y el misil en vuelo (tiempo y distancia al blanco).
    - **Radar PPI**:
      - norte arriba, haz de 2 s con fósforo que se apaga;
      - trazas numeradas con clase (amigo ○ / hostil ◇), distancia, altura, velocidad y rumbo;
      - la dirección del tubo y el campo del buscador;
      - el sector que abarca la proyección y los misiles.
      - Los helicópteros muy bajos y lejanos se pierden en el terreno.
      - La rueda del ratón cambia el alcance: 6, 12 o 20 km.
    - **Telescopio**: el blanco capturado o el más cercano, con zoom. De noche, con visión nocturna. Después de un derribo sigue mirando el lugar del impacto.
    - **Cámara del misil** mientras vuela; si no, el espejo de la proyección.
    - Registro de eventos con colores.
    - **Lanzador virtual**: botones de tapa, fuente, IFF, gatillo 1ª, disparo y selector, para probar sin facsímil.
  - **Resultados**: puntaje, aeronaves, errores, y un **repaso** con todo lo que pasó en orden (lista y detalle, con Anterior/Siguiente) para revisarlo paso a paso con el operador. Botones para repetir o volver al menú.

Con un solo monitor, la consola se abre como ventana encima de la proyección.

La consola tiene un **tema táctico** (fósforo verde, ámbar de aviso, contadores de 7 segmentos y números que no tiemblan): ver [`docs/tema_tactico.md`](docs/tema_tactico.md).

## Puesta en marcha

```bat
lanzar_igla.bat
```

`lanzar_igla.bat` busca Godot 4.4 o posterior en este orden:

1. la variable `GODOT`;
2. `herramientas\godot\` de este repo;
3. `..\simulador\herramientas\godot\` (el del simulador de tiro).

La primera vez importa los modelos (tarda cerca de un minuto). Si hay `pyserial`, también arranca el puente serial del facsímil:

```bat
py -m pip install -r hardware\requirements.txt
```

### Probar sin facsímil

No hace falta el lanzador ni ninguna cámara:

- **Ratón sobre la proyección**: apuntar.
- **Teclado** (en cualquiera de las dos ventanas):

  | Control | Tecla |
  |---|---|
  | Tapa | T |
  | Fuente | B |
  | IFF | F |
  | Selector | N |
  | Gatillo 1ª etapa | botón derecho o Espacio (mantener) |
  | Disparo | botón izquierdo o Intro |

- **Lanzador virtual** de la consola: los mismos controles con botones.
- **Demostración** (menú de la consola): un piloto automático hace la secuencia completa.

### Teclas del instructor

| Tecla | Acción |
|---|---|
| P | pausa |
| M | vista pantalla / mira |
| C | calibrar facsímil |
| X | recentrar la IMU |
| Esc | terminar |
| F11 | pantalla completa de la ventana activa |
| F1 | panel de estado sobre la proyección (para usar con un solo monitor) |

## Condiciones: clima, hora, cielo y ambiente

- **Clima**: despejado, poco nuboso, nublado, cubierto o neblina.
  - Las nubes son procedurales, se mueven con el viento y cambian la luz; de día despejado o poco nuboso se les suma un velo alto de cirros.
  - La niebla reduce la visibilidad; la consola indica cuántos km se ve.
  - El revelado usa el tonemap AgX (no quema el cielo), con oclusión ambiental (SSAO), iluminación global (SDFGI: el suelo rebota luz sobre la panza de las aeronaves y la vegetación) y reflejos en pantalla (SSR, para el lago y las cabinas).
- **Hora**: mañana, mediodía, tarde, atardecer o noche.
  - El sol sale por el este.
  - Al atardecer el horizonte se enciende.
  - De noche hay estrellas, luz de luna y las aeronaves llevan luces de navegación.
- **Cielo**: procedural, o un **panorama** (imagen equirrectangular `.jpg`, `.png` o `.hdr`) puesto en `cielos\`. Incluye `atardecer_montanas.jpg`, sacado del modelo del macizo.
- **Ambiente**: el puesto de tiro.

  | Ambiente | Modelo | Puesto del operador |
  |---|---|---|
  | Campo abierto | ninguno (procedural) | en el llano |
  | Cumbre rocosa con pinos | `the_landscape_is_a_forest_in_the_mountains.glb` | automático, en lo alto |
  | Borde del bosque | `a_forest_3_with_a_road_at_night_for_game.glb` | a mano, en el borde norte, mirando al campo |
  | Pradera al pie del macizo | `landscape_forest__mountains.glb` | automático; los cerros tapan parte del cielo |

  Los modelos descargados son dioramas de unos cientos de metros. Se escalan a tamaño real y se ponen alrededor del operador; el terreno procedural sigue desde sus bordes hasta el horizonte. El puesto automático busca un lugar parejo, sin árboles encima y con el horizonte libre hacia el frente.

  El terreno procedural se puede texturar (pasto, musgo y roca según la altura y la pendiente; `datos/terreno.json`) con texturas puestas a mano en `texturas\` o, si no hay, con las que ya traen los ambientes descargados; sin ninguna de las dos queda con el color procedural de siempre. Encima se reparten árboles, arbustos y pasto sacados de esos mismos ambientes más los que se agreguen en `vegetacion\` (`datos/vegetacion.json`, `scripts/vegetacion.gd`); si no hay ningún ambiente descargado, se usan los conos de siempre.

  En el campo abierto (sin ambiente descargado) hay además un pequeño **lago** con oleaje animado (`shaders/agua.gdshader`), a unos 800 m del puesto.

Cada escenario trae su clima, hora y ambiente por defecto. La consola puede cambiarlos.

## Aeronaves y su rendimiento

En el menú de la consola, debajo de la descripción del escenario, cada aeronave tiene un desplegable para cambiarla por cualquiera de las disponibles. Al lado se muestra su ficha de rendimiento, y a la derecha está el **catálogo** para compararlas. Al elegir otra aeronave, el ejercicio usa su rendimiento, no el que decía el escenario.

| Aeronave | Clase | Velocidad (m/s) | g | Firma IR | Bengalas | Alerta de misil | Radar |
|---|---|---|---|---|---|---|---|
| AH-64 Apache (2 modelos) | helicóptero de ataque | 75 | 3,5 | baja (supresores) | 16 | sí, 1,0 s | 10 km |
| AH-1W SuperCobra | helicóptero de ataque | 70 | 3,0 | baja | 12 | sí, 1,5 s | 9 km |
| Mi-24 Hind (2 modelos) | ataque y transporte | 75 | 2,5 | media | 24 | no, 3,0 s | 12 km |
| Mi-17 | transporte | 60 | 2,0 | media | 12 | no, 3,5 s | 12 km |
| AW101 Merlin | transporte | 70 | 2,5 | media | 16 | sí, 1,2 s | 12 km |
| CH-47 Chinook | transporte pesado | 70 | 2,0 | alta | 12 | sí, 1,5 s | 14 km |
| Su-33 | caza | 240 | 8 | alta | 24 | sí, 1,8 s | 20 km |
| F-16 | caza | 250 | 9 | media | 30 | sí, 1,2 s | 18 km |
| F/A-18F Super Hornet | caza de ataque | 230 | 7,5 | alta | 30 | sí, 1,0 s | 20 km |
| F-22 Raptor | caza furtivo | 280 | 9 | media | 12 | sí, 0,8 s | **4 km** |

Son valores públicos aproximados de referencia, no datos técnicos exactos. Se ajustan en `datos/modelos.json`.

**Cómo influye el rendimiento:**

- **Firma IR:** a qué distancia lo capta el buscador. Un Apache, con supresores de escape, hay que tenerlo más cerca que un Chinook.
- **Velocidad:** cuánto tiempo hay para la secuencia antes de que salga de alcance.
- **Reacción:** al dispararle, y pasado su tiempo de reacción, la aeronave:
  - suelta una salva de bengalas (`blancos.pares_por_salva`);
  - deja la ruta y **gira de través al misil con todas sus g**, bajando a ras del suelo;
  - si sobrevive, se retira.

  Las que tienen alerta de lanzamiento reaccionan antes.
- **Maniobra:** un caza a 9 g complica mucho más al misil que un helicóptero de transporte a 2 g.
- **Altura mínima:** hasta dónde baja. A ras del suelo puede quedar **detrás de una loma**. El buscador no capta ni sigue un blanco tapado por el terreno, y el misil lo pierde.
- **Radar:** el alcance al que lo detecta. El F-22 aparece recién a 4 km.

La probabilidad de que cada bengala engañe al misil está en `misil.prob_engano_bengala` (6% por bengala).

Los rotores del Apache, el Mi-24 Hind y el Merlin giran. Los demás modelos traen el rotor fundido con el fuselaje.

## Modelos, ambientes y sonidos descargados

No están en git (pesan y cada uno tiene su licencia); se copian a mano:

| Carpeta | Qué va | Configuración |
|---|---|---|
| `modelos\` | aeronaves `.glb` | `datos/modelos.json`: archivo, giro para que la nariz mire al frente, largo real |
| `ambientes\` | puestos de tiro `.glb` | `datos/ambientes.json`: escala, puesto (`"auto"` o `[u, v]`), qué nodos quitar |
| `vegetacion\` | plantas sueltas `.glb` (además de las que ya traen los ambientes) | `datos/vegetacion.json`: archivo, nodo, clase (árbol/arbusto/pasto), altura real |
| `cielos\` | panoramas | aparecen solos en el menú |
| `sonidos\` | `explosion_cercana`, `explosion_lejana`, `lanzamiento`, `motor_helicoptero`, `motor_avion` (`.ogg`, `.wav` o `.mp3`) | reemplazan a los sonidos generados; los dos motores se ponen en loop solos |
| `texturas\` | pasto, musgo y roca del terreno (`.jpg` o `.png`, por ejemplo de Poly Haven) | `datos/terreno.json`: qué archivo es cada una y su escala |
| `fuentes\` | fuentes del tema táctico de la consola | ver [`docs/tema_tactico.md`](docs/tema_tactico.md) |

Cada modelo se escala solo a su largo real y se orienta con `giro_deg`. En un escenario se elige con `"modelo": "f16"`. Los ids son `su33`, `f16`, `fa18`, `f22`, `ah64`, `ah64b`, `ah1w`, `mi24`, `mi24b`, `mi17`, `merlin` y `ch47`. Para comprobar la orientación de un modelo nuevo:

```bat
Godot_v4.7.2-stable_win64_console.exe --path . --resolution 400x300 -s pruebas/ver_aeronaves.gd -- carpeta_salida
```

Esto deja una planta y una vista de tres cuartos de cada modelo: la nariz tiene que apuntar a la bola roja. `pruebas/ver_rotores.gd` comprueba que los rotores giren sobre su eje.

Después de agregar modelos, correr `importar_modelos.bat` para que carguen rápido. Sin importar también funcionan, pero tardan más en cargar.

### Recomendado descargar (opcional)

- **Más aeronaves** en `.glb` (Sketchfab, descarga gratuita). Se agregan en `datos/modelos.json` con su rendimiento y se verifican con `pruebas/ver_aeronaves.gd`.
- **Sonidos reales de explosión**, por ejemplo de Pixabay o Freesound buscando "distant explosion" y "explosion". Guardarlos como `sonidos\explosion_lejana.ogg` y `sonidos\explosion_cercana.ogg`.
- **Cielos HDRI** de Poly Haven (gratuitos), por ejemplo buscando "puresky", en `.hdr` 4K. Van en `cielos\`.

### El sonido de la explosión

Se genera en código con cuatro capas: chasquido, golpe grave, cuerpo y retumbo que rueda. Hay una versión cercana y otra lejana, con el volumen según la distancia. Llega con el **retardo real del sonido**: a 3 km se oye unos 9 s después del fogonazo. Para que suene al instante, poner `"sonido": {"retardo_realista": false}` en los parámetros.

### El sonido de las aeronaves

Cada aeronave en vuelo lleva su motor: rotor y turbina para los helicópteros, silbido de turbina para los aviones, generados en código igual que el resto de los sonidos. Es un sonido continuo (en loop) cuyo volumen baja con la distancia al operador; se corta al ser derribada o al terminar el vuelo.

## El facsímil

La electrónica es un **ESP32 con un BNO055** y los controles a masa (`INPUT_PULLUP`). El firmware está en `hardware/firmware_facsimil/`; los pines se indican al principio del `.ino`. Monte el eje X del sensor a lo largo del tubo, hacia la boca. Si se monta de otra forma, cambie `imu.eje_tubo` en los parámetros.

| Función | Pin |
|---|---|
| Tapa (cerrado = retirada) | 25 |
| BCU | 26 |
| IFF | 27 |
| Gatillo 1ª etapa | 32 |
| Gatillo 2ª etapa | 33 |
| Selector (cerrado = encuentro) | 14 |
| Zumbador | 18 |
| LED de captura | 19 |
| Vibrador | 23 |

Protocolo: el ESP32 manda líneas JSON por USB serial a 115200 baudios. `hardware/puente_serial.py` las reenvía por UDP a `127.0.0.1:47900`:

```
{"q":[w,x,y,z]}                                          orientación, ~100 Hz
{"b":{"tapa":1,"bcu":0,"iff":0,"g1":0,"g2":0,"modo":0}}  controles
{"cal":[sis,giro,acel,mag]}                              calibración interna del BNO
```

De vuelta, el simulador manda `{"tono":1,"luz":1,"vib":0}` al puerto 47901, y el puente lo escribe al serial para el zumbador, el LED y el vibrador.

### Calibración con el proyector

En la consola, **Calibrar facsímil** (o **C** durante un ejercicio). Apunte el tubo al centro y después a las dos marcas de las esquinas, y en cada una apriete el gatillo a la primera etapa.

El simulador mide cuántos grados abarca la pantalla vista desde el operador y ajusta la cámara a ese campo. Así, apuntar a algo en la pared es apuntarle en el mundo. La calibración se guarda en `%APPDATA%\SimuladorIgla\calibracion.json`. Con el tiempo la IMU deriva: **X** recentra apuntando al centro.

En **modo pantalla** la imagen queda quieta y la retícula va donde apunta el tubo. Al acercarla al borde, la cámara gira para seguir un blanco que cruza. En **modo mira** (M) la cámara sigue al tubo.

### IMU simulada

`hardware/imu_falsa.py` manda por UDP lo mismo que el facsímil:

```bat
py hardware\imu_falsa.py                                    rem barrido de lado a lado
py hardware\imu_falsa.py --guion                            rem además hace la secuencia
py hardware\imu_falsa.py --calibrar 30 --yaw 7 --pitch 4    rem calibra una pantalla de 30°
```

## Generador de escenarios

En el menú de la consola, **Nuevo escenario** abre el generador y **Editar escenario** abre el elegido. Si es uno de los que vienen con el simulador, se guarda como copia.

- **Tipo:** helicópteros, aviones, mixto, amigo y enemigo (IFF), nocturno o saturación (varias amenazas). El botón **Armar escenario de este tipo** sortea aeronaves, rutas y condiciones acordes (distinto cada vez) para retocar a mano y guardar. Si el escenario no trae `"tipo"`, se deduce solo de sus aeronaves y su hora (`Config.tipo_de`); sirve también para el filtro del menú.
- **Escenario:** nombre, descripción, misiles, duración (0 = se calcula sola), clima, hora y ambiente.
- **Aeronaves:** se agregan enemigas o amigas, se duplican o se quitan. Para cada una se eligen el modelo (con su ficha de rendimiento), si es amiga, a los cuántos segundos aparece y las bengalas (-1 = las que trae la aeronave).
- **Mapa de rutas:** el puesto al centro, el norte arriba, anillos de distancia, el alcance del misil y el relieve del terreno.

  | Acción | Resultado |
  |---|---|
  | Clic | agrega un punto al final de la ruta |
  | Arrastrar un punto | lo mueve |
  | Clic derecho sobre un punto | lo borra |
  | Mayús + clic sobre un tramo | inserta un punto |
  | Rueda | cambia la escala (6, 12, 20 o 30 km) |

  La altura de cada punto (sobre el suelo) se ajusta debajo del mapa.
- **Rutas tipo:** se generan con un rumbo de llegada, la distancia a la que aparece, la distancia a la que pasa, la altura y el sentido, y después se retocan en el mapa. **Ruta al azar** sirve para práctica rápida.

  | Ruta tipo | Qué hace |
  |---|---|
  | Aproximación y viraje | ataque al puesto |
  | Cruce de costado | pasa de lado |
  | Pasada sobre el puesto | vuela por encima |
  | Emergente | helicóptero que se acerca a ras del suelo y salta sobre la loma |
  | Alejamiento | tiro de cola |
  | Órbita / patrulla | da vueltas a una distancia |

- **Tiempos de la ruta:** recorrido, cuánto tiempo pasa **dentro del alcance del misil** y a qué distancia pasa del puesto. Avisa si la ruta nunca entra en alcance.
- **Guardar:** lo escribe en `%APPDATA%\SimuladorIgla\escenarios\` y aparece en la lista marcado **[propio]**. Los propios se pueden borrar desde el menú.
- **Probar ahora:** lo juega sin guardar. Al terminar hay un botón para volver al generador.

## Escenarios

Están en `datos/escenarios/*.json`. El instructor puede añadir los suyos en `%APPDATA%\SimuladorIgla\escenarios\`. Las rutas van en metros, `[este, norte, altura sobre el suelo]`, con el puesto de tiro en el origen mirando al norte.

```json
{
  "nombre": "Cazas: F-16 propio y Su-33 enemigo",
  "descripcion": "...",
  "hora": "tarde", "clima": "poco_nuboso", "ambiente": "cumbre",
  "misiles": 2, "duracion_max_s": 200,
  "vista_inicial": { "yaw": -10, "pitch": 4 },
  "blancos": [
    { "nombre": "Su-33", "tipo": "avion", "modelo": "su33", "amigo": false,
      "velocidad_mps": 210, "retardo_s": 30, "bengalas": 4,
      "ruta": [[-9000, 8000, 350], [-3500, 3500, 220], [3000, 1600, 250]] }
  ]
}
```

- `tipo` (de cada blanco): `avion` o `helicoptero`.
- `hora`: `manana`, `mediodia`, `tarde`, `atardecer`, `noche`, o un número.
- `clima`: `despejado`, `poco_nuboso`, `nublado`, `cubierto` o `neblina`.
- `ambiente`: `campo`, `cumbre`, `bosque` o `macizo`.
- `tipo` (del escenario, opcional): `helicopteros`, `aviones`, `mixto`, `iff`, `nocturno` o `saturacion`. Si falta, se deduce de los blancos y la hora.

Los ajustes propios de cada puesto van en `%APPDATA%\SimuladorIgla\parametros.json`. Solo hace falta poner las claves que cambian; pisan a las de `datos/parametros.json`.

## Pruebas

```bat
py -m unittest discover -s tests
```

Rutas tipo del generador:

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s pruebas/prueba_perfiles.gd
```

Tema táctico de la consola (fuentes, tamaños, colores y contorno de cada variación):

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s pruebas/prueba_tipografia.gd
```

Generador de punta a punta (arma un escenario, lo guarda y lo juega con el piloto automático):

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -- --prueba-generador
```

Prueba automática del simulador completo, sin ventana y a toda velocidad. Un piloto automático hace la secuencia e imprime el resumen:

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -- --escenario=03 --autoprueba --salir-al-terminar
```

Con ventana se pueden guardar capturas de la proyección y de la consola:

```
--aeronaves=0:f22,1:ch47      (aeronave de cada blanco, por índice)
--captura=proy.png --captura-consola=cons.png --captura-t=70
--captura-serie=carpeta/base --captura-tiempos=56,58,62
```

## Estructura

```
project.godot, escenas/        principal y mundo
scripts/
  principal.gd    las dos ventanas, menú -> ejercicio -> resultados
  consola.gd      consola del instructor: menú, estado, radar, cámaras, registro
  radar.gd        pantalla PPI
  generador.gd    generador de escenarios (pagina de la consola)
  mapa_rutas.gd   mapa donde se dibujan las rutas
  perfiles.gd     rutas tipo y sus cuentas (largo, tiempo en alcance)
  config.gd       parámetros, escenarios, modelos y ambientes (autoload)
  entrada.gd      facsímil por UDP + ratón, teclado y lanzador virtual (autoload)
  lanzador.gd     la secuencia del operador y sus errores
  buscador.gd     buscador IR antes del lanzamiento: campo, firma, captura
  misil.gd        vuelo, navegación proporcional, espoleta, bengalas
  blanco.gd       aeronaves: ruta, firma según aspecto, bengalas, luces, derribo
  cielo.gd        clima, hora, sol/luna, niebla, panoramas
  ambiente.gd     puesto de tiro con modelo descargado: escala, alturas, puesto
  modelos.gd      carga de GLB (importados o en el momento)
  terreno.gd      terreno procedural hasta el horizonte, con o sin texturas
  vegetacion.gd   árboles, arbustos y pasto sacados de los ambientes descargados
  efectos.gd      explosiones, fuego, humo y restos con partículas
  estela.gd       estelas de humo (cinta orientada en la GPU)
  vista.gd        cámara, calibración IMU -> pantalla, paneo, modo mira
  reticula.gd     mira colimadora, luz de captura, puntos lejanos, luces de noche
  hud.gd          panel y avisos sobre la proyección (un solo monitor)
  evaluacion.gd   registro de eventos, puntaje, resultados en JSON
  sonidos.gd      tonos y explosiones generados en código
  tema.gd         tema táctico de la consola: fuentes, colores, glow (ver docs/tema_tactico.md)
  bengala.gd, piloto.gd
shaders/          cielo (nubes, sol, estrellas), terreno, vegetación, agua y estela
datos/            parametros.json, modelos.json, ambientes.json, terreno.json, vegetacion.json, escenarios/
docs/             tema_tactico.md
modelos/ ambientes/ vegetacion/ cielos/ sonidos/ texturas/ fuentes/   descargados (no están en git)
hardware/         firmware ESP32, puente serial, IMU falsa
tests/            pruebas de Python
pruebas/          pruebas en GDScript (tema, aeronaves, rutas)
```
