# Simulador Igla

Simulador en Godot 4 para entrenar al operador del lanzador portátil Igla con un **facsímil** del lanzador. El facsímil lleva una IMU en el tubo y los controles reales. Se practica la secuencia de **detección y disparo** y el instructor recibe una evaluación con tiempos y errores.

Los valores tácticos (vida de la fuente, campo del buscador, alcance, velocidad del misil…) son **parámetros genéricos de entrenamiento** en `datos/parametros.json`; no son datos técnicos del sistema real.

## Qué se entrena

1. Retirar la **tapa** del tubo.
2. Activar la **fuente (BCU)**. Tarda unos segundos en estar lista y dura un tiempo limitado; si se agota sin disparar hay que cambiarla.
3. **Detectar** la aeronave a simple vista y encararla.
4. **Interrogar con el IFF**: un amigo responde con tres pitidos; "sin respuesta" da un tono grave.
5. Llevar el **gatillo a la primera etapa**. El buscador se enciende y, si capta el blanco, suena el **tono de captura** y se enciende la luz.
6. Llevar el **gatillo a fondo**. Con captura sale el misil; sin captura el disparo se bloquea.

La firma térmica depende del aspecto del blanco: de cola se ve mucho y de frente poco. El selector **persecución / encuentro** cambia la sensibilidad del buscador. El misil se guía por navegación proporcional, explota por espoleta de proximidad y puede irse detrás de una bengala.

Al terminar se muestran el puntaje y los errores de procedimiento. Todo se guarda en `%APPDATA%\SimuladorIgla\resultados\*.json`. Los errores se clasifican así:

| Gravedad | Casos |
|---|---|
| Leve | Orden incorrecto |
| Media | Disparo sin captura, sin IFF, fuera de alcance, fuente agotada |
| Grave | Disparo contra aeronave amiga: puntaje 0 |

## Puesta en marcha

```bat
lanzar_igla.bat
```

`lanzar_igla.bat` busca Godot 4.4 o posterior en este orden:

1. la variable `GODOT`;
2. `herramientas\godot\` de este repo;
3. `..\simulador\herramientas\godot\` (el del simulador de tiro).

También arranca el puente serial del facsímil si está instalado `pyserial`:

```bat
py -m pip install -r hardware\requirements.txt
```

Para usar el proyector a pantalla completa:

```bat
lanzar_igla.bat --completa --pantalla=1
```

### Sin facsímil (ratón y teclado)

| Control | Tecla |
|---|---|
| Apuntar | ratón |
| Tapa | T |
| Fuente (BCU) | B |
| IFF | F |
| Selector de modo | N |
| Gatillo 1ª etapa | botón derecho o Espacio (mantener) |
| Gatillo 2ª etapa | botón izquierdo o Intro |

### Teclas del instructor

| Tecla | Acción |
|---|---|
| F1 | panel de estado (aeronaves, distancias, IFF, BCU, captura) |
| M | vista pantalla / vista mira |
| C | calibrar facsímil |
| X | recentrar la IMU |
| P | pausa |
| Esc | terminar |
| F11 | pantalla completa |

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

En el menú, **Calibrar facsímil** (o **C** durante un ejercicio). Apunte el tubo al centro y después a las dos marcas de las esquinas, y en cada una apriete el gatillo a la primera etapa.

El simulador mide cuántos grados abarca la pantalla vista desde el operador y ajusta la cámara a ese campo. Así, apuntar a algo en la pared es apuntarle en el mundo. La calibración se guarda en `%APPDATA%\SimuladorIgla\calibracion.json`. Con el tiempo la IMU deriva: **X** recentra apuntando al centro.

En **modo pantalla** la imagen queda quieta y la retícula va donde apunta el tubo. Al acercarla al borde, la cámara gira para seguir un blanco que cruza. En **modo mira** (M) la cámara sigue al tubo.

### Probar sin hardware

`hardware/imu_falsa.py` manda por UDP lo mismo que el facsímil:

```bat
py hardware\imu_falsa.py                                    rem barrido de lado a lado
py hardware\imu_falsa.py --guion                            rem además hace la secuencia
py hardware\imu_falsa.py --calibrar 30 --yaw 7 --pitch 4    rem calibra una pantalla de 30°
```

## Escenarios

Están en `datos/escenarios/*.json`. El instructor puede añadir los suyos en `%APPDATA%\SimuladorIgla\escenarios\`. Las rutas van en metros, `[este, norte, altura sobre el suelo]`, con el puesto de tiro en el origen mirando al norte.

```json
{
  "nombre": "Helicoptero en aproximacion",
  "descripcion": "...",
  "hora": 10.5, "clima": "despejado", "misiles": 2, "duracion_max_s": 240,
  "vista_inicial": { "yaw": 0, "pitch": 3 },
  "blancos": [
    { "nombre": "Helicoptero 1", "tipo": "helicoptero", "amigo": false,
      "velocidad_mps": 60, "retardo_s": 4, "bengalas": 0,
      "ruta": [[-800, 7500, 150], [-300, 3500, 120], [200, 1500, 100]] }
  ]
}
```

`tipo` es `avion` o `helicoptero`. Si existe `modelos/<tipo>.glb` se usa ese modelo (mirando a -Z, en metros); si no, uno hecho con piezas simples.

Los ajustes propios de cada puesto van en `%APPDATA%\SimuladorIgla\parametros.json`. Solo hace falta poner las claves que cambian; pisan a las de `datos/parametros.json`.

## Pruebas

```bat
py -m unittest discover -s tests
```

Prueba automática del simulador completo, sin ventana y a toda velocidad. Un piloto automático hace la secuencia e imprime el resumen:

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -- --escenario=03 --autoprueba --salir-al-terminar
```

## Estructura

```
project.godot, escenas/        principal (menú/resultados) y mundo (ejercicio)
scripts/
  config.gd       parámetros y escenarios (autoload)
  entrada.gd      facsímil por UDP + respaldo de ratón y teclado (autoload)
  lanzador.gd     la secuencia del operador y sus errores
  buscador.gd     buscador IR antes del lanzamiento: campo, firma, captura
  misil.gd        vuelo, navegación proporcional, espoleta, bengalas
  blanco.gd       aeronaves sobre su ruta; firma según aspecto; bengalas
  vista.gd        cámara, calibración IMU → pantalla, paneo, modo mira
  reticula.gd     mira colimadora, luz de captura, puntos lejanos
  hud.gd          panel del instructor, avisos, recuadro del misil
  evaluacion.gd   registro de eventos, puntaje, resultados en JSON
  sonidos.gd      tonos generados en código (sin archivos de audio)
  terreno.gd, estela.gd, efectos.gd, bengala.gd, piloto.gd
datos/            parametros.json y escenarios/
hardware/         firmware ESP32, puente serial, IMU falsa
tests/            pruebas de Python
```
