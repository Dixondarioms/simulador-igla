# Edificio de la DIDA y alrededores (Maracay, 10.2430 N, 67.6534 O)

Modelo 3D hecho a partir de 14 fotos y una vista aerea. Medidas estimadas (no de plano):
bloque principal 24 x 12 x ~8 m; habitacion anexa SEPARADA 11,5 x 6,5 m, al oeste (a ~2,5 m del edificio);
marquesina 9 x 3,8 m; calle de 12 m a ~14 m de la fachada, con paso peatonal alineado con el camino de entrada.

- `dida_edificio.glb`: formato portable (Unreal, Godot, Unity, Blender). Metros, Y arriba, PBR con texturas embebidas.
- `dida_edificio.fbx` + `texturas/`: alternativa FBX.
- `dida_edificio.blend`: fuente editable.
- `renders/`: 13 tomas (frente, esquinas, posterior, habitacion, entrada hacia afuera, aereas).
- `generar/`: `python generar/texturas.py texturas` y
  `blender -b --python generar/modelo_dida.py -- <carpeta> [prefijo de vista...]`.

Nodos: `DIDA_Edificio` (edificio, habitacion, equipos), `DIDA_Entorno` (pasto, calle, hangares, palmas, postes,
montanas, edificio de ladrillo; borrar si se pone en otro escenario), `DIDA_Decoracion` (postes rayados y guirnalda).
Interior macizo (no se entra). Escudos del letrero estilizados, no el emblema oficial.

## Texturas y modelos de terceros (Poly Haven, CC0, sin atribucion obligatoria)
Descargados a `descargas/` (no hace falta para usar el GLB; solo para regenerar):
worn_plaster_wall, leafy_grass, withered_grass, worn_asphalt, concrete_pavement (texturas 2k) e island_tree_01/02 (1k,
reducidos a ~40 mil triangulos). Ladrillo: brick_wall_001 del proyecto. `python generar/texturas2.py` las compone.
Palmas altas, arboles (saman/mango), edificios y vehiculos siguen siendo modelado propio de baja resolucion.

## Vegetacion de Fab (licencia "Standard License" de Fab, NO es CC0)
- **Alexandra Palm** (Quixel Megascans, glTF "mid", variantes A-D en LOD1): 12 macizos de jardin. Texturas reducidas a 1024 px.
- **Banana tree** (Romain Albenque, GLB): 5 bananos junto a la entrada y la habitacion.
Fuente: https://www.fab.com/listings/de222652-2e7f-45e0-9710-0bbed55a753e y https://www.fab.com/listings/2f4022b4-5356-4636-b45f-9a3b7f6aa58b
Originales en `descargas/fab_palma` y `descargas/fab_banano` (ignorados por git). Esta licencia permite usar los assets dentro de
un juego o proyecto, pero no redistribuirlos sueltos: el `dida_edificio.glb` los lleva incrustados, asi que no lo publiques en un
repositorio publico sin revisar los terminos.

## Letrero y escudos
`referencias/` guarda los escudos reales entregados por el usuario (DIDA y Aviacion Militar Bolivariana).
`python generar/texturas4.py` compone con ellos la textura del letrero (`texturas/letrero_albedo.png`) y la baldosa del porche.
Detalles tomados de las fotos: letras DIDA blancas, placa vino tinto, guirnalda con bolas, parabola grande sobre la marquesina,
macetas con palmitas, techo verde oscuro con vigas a la vista en la habitacion, puerta negra y borde de piedra pulida.
