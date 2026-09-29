# Tema táctico de la consola

`scripts/tema.gd` arma el `Theme` de la consola del instructor (`consola.gd`,
`radar.gd`, `mapa_rutas.gd`). Busca el aspecto de un equipo militar de los
años 80: fósforo verde, ámbar de aviso y números que no tiemblan.

## Cinco estilos de texto

Son variaciones de tipo (`theme_type_variation`) sobre `Label`:

| Variación | Uso | Fuente | Tamaño | Color | Contorno |
|---|---|---|---|---|---|
| `Telemetria` | números que cambian cada fotograma (azimut, altura, tiempos) | monoespaciada, dígitos tabulares | 15 | verde tenue | 3 |
| `Encabezado` | títulos de paneles | técnica (Rajdhani) | 21 | blanco | 2 |
| `Advertencia` | "BLANCO ENGANCHADO" y avisos | técnica negrita, grande | 28 | ámbar | 4 |
| `LCD` | contadores (misiles, segundos de la fuente) | 7 segmentos | 20 | ámbar | 0 |
| `Seccion` | rótulos chicos de sección | técnica negrita | 14 | verde | 2 |

El contorno oscuro (`font_outline_color`, negro al 85 %) es necesario porque
estos textos van encima del radar y de las cámaras, no de un fondo plano.

Para usar una variación en código: `label.theme_type_variation = "Telemetria"`.
Botones, listas, campos de texto y menús (`Button`, `OptionButton`,
`ItemList`, `LineEdit`, `CheckBox`, `RichTextLabel`, `SpinBox`, `TextEdit`,
`PopupMenu`) llevan la fuente técnica por defecto, sin variación.

## Dígitos tabulares

Toda fuente que reparte `tema.gd` (`mono`, `tecnica`, `tecnica_negrita`,
`lcd`) es una `FontVariation` con la característica OpenType `tnum` activada
y `liga` (ligaduras) desactivada. Con `tnum` cada cifra ocupa el mismo ancho,
así un contador que cambia de "9" a "10" no corre el resto del texto ni
tiembla de costado. Sin esto, la telemetría (que se redibuja cada 100 ms)
se ve nerviosa.

## Brillo de fósforo (glow)

Los colores de `tema.gd` son HDR: sus componentes pasan de 1.0 (por ejemplo
`AMBAR := Color(1.9, 1.15, 0.25)`). Para que ese exceso brille hace falta,
en la ventana de la consola (`consola.gd _ready()`):

- `use_hdr_2d = true` en la `Window`, para que dibuje en HDR;
- un `WorldEnvironment` propio (`own_world_3d = true`, para no afectar la
  escena 3D del ejercicio) con `background_mode = BG_CANVAS` y
  `glow_enabled = true`.

Sin este entorno los colores HDR se ven planos (recortados a blanco o a su
tono normal), sin el resplandor característico de una pantalla de fósforo.

## Fuentes propias (opcional)

Si no hay archivos de fuente, `tema.gd` usa fuentes del sistema parecidas
(Consolas, Bahnschrift, Segoe UI) y el simulador funciona igual. Para el
aspecto real, copiar en `fuentes/` (no están en git, cada una tiene su
licencia):

| Archivo | Uso |
|---|---|
| `ShareTechMono-Regular.ttf` | `Telemetria` (monoespaciada) |
| `Rajdhani-Medium.ttf`, `-SemiBold.ttf` o `-Regular.ttf` | `Encabezado`, botones, listas |
| `Rajdhani-Bold.ttf` (o `-SemiBold.ttf`) | `Advertencia`, `Seccion`, negrita de `RichTextLabel` |
| `DSEG7Classic-Bold.ttf` (o `-Regular.ttf`) | `LCD` (7 segmentos) |

`Tema.fuentes_propias()` dice si `ShareTechMono-Regular.ttf` está presente;
sirve para avisar en la consola si se quiere mostrar ese estado (todavía no
está conectado a ninguna pantalla).

## Verificarlo

```bat
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s pruebas/prueba_tipografia.gd
```

Comprueba que `Tema.crear()` sea un singleton, que cada variación tenga la
fuente, el tamaño, el color y el contorno de la tabla de arriba, que los
tipos de control por defecto usen la fuente técnica y que las fuentes
tengan los dígitos tabulares activados.

Para verlo andar, correr un ejercicio y mirar la consola: los rótulos verdes
de sección, el "SIN CAPTURA" / "BLANCO ENGANCHADO" ámbar y los contadores de
misiles y de la fuente (BCU) muestran las cinco variaciones.
