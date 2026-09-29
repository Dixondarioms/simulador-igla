extends Node
## Arranque del simulador: dos ventanas.
##
##  - Esta ventana es la PROYECCION: la escena 3D que ve el operador, sin
##    nada del instructor encima. Entre ejercicios muestra "en espera".
##  - La CONSOLA del instructor (consola.gd) es otra ventana del sistema, en
##    otro monitor: menu, estado del lanzador, radar, camaras y resultados.
##
## En que monitor va cada una se elige en el menu de la consola y se guarda
## en user://puesto.json. Con un solo monitor, la consola queda como ventana
## encima de la proyeccion.
##
## Linea de ordenes (despues de "--"):
##   --escenario=01            empieza directo el escenario cuyo archivo
##                             empieza asi (o se llama asi)
##   --operador=Nombre
##   --clima=nublado --hora=atardecer --ambiente=cumbre --panorama=x.jpg
##   --aeronaves=0:f22,1:ch47  aeronave de cada blanco (indice:modelo)
##   --autoprueba              el piloto automatico hace la secuencia
##   --salir-al-terminar       cierra al acabar e imprime el resumen
##   --captura=ruta.png --captura-t=8   guarda la proyeccion a los 8 s
##   --captura-consola=ruta.png         y la consola
##   --pantalla=1 --completa   monitor de la proyeccion y pantalla completa
##   --calibrar                empieza directo la calibracion del facsimil
##   --generador[=01]          abre el generador de escenarios (vacio o con uno)
##   --previa=01               abre el menu con la vista previa 3D de ese escenario

const MundoEscena := preload("res://escenas/mundo.tscn")
const Piloto := preload("res://scripts/piloto.gd")
const Consola := preload("res://scripts/consola.gd")
const RUTA_PUESTO := "user://puesto.json"

var _args := {}
var _escenarios: Array = []
var _mundo = null
var _consola
var _espera: CanvasLayer
var _puesto := {}
var _ultimo_esc: Dictionary = {}
var _ultimas_opc: Dictionary = {}
var _operador := ""
var _demostracion := false


func _ready() -> void:
	_leer_args()
	_escenarios = Config.escenarios()
	_puesto = _cargar_puesto()
	_espera = _pantalla_espera()
	_consola = Consola.new()
	add_child(_consola)
	_consola.iniciar.connect(_iniciar)
	_consola.calibrar.connect(_calibrar)
	_consola.pantallas_cambiadas.connect(_cambiar_pantallas)
	_consola.repetir.connect(func(): _iniciar(_ultimo_esc, _ultimas_opc, _operador, _demostracion))
	_consola.salir.connect(func(): get_tree().quit())
	_consola.escenarios_cambiados.connect(_escenarios_cambiados)
	_consola.vista_previa.connect(_abrir_previa)
	_consola.cerrar_vista_previa.connect(_cerrar_previa)
	_colocar_ventanas()

	_operador = str(_args.get("operador", ""))
	for k in ["clima", "hora", "ambiente", "panorama"]:
		if _args.has(k):
			_ultimas_opc[k] = _args[k]
	if _args.has("aeronaves"):
		# --aeronaves=0:f22,1:ch47  (indice del blanco en el escenario : modelo)
		var el := {}
		for par in str(_args["aeronaves"]).split(",", false):
			var kv := par.split(":")
			if kv.size() == 2:
				el[kv[0]] = kv[1]
		_ultimas_opc["aeronaves"] = el
	if _args.has("calibrar"):
		_calibrar(_ultimas_opc)
	elif _args.has("escenario"):
		var esc := _buscar(str(_args["escenario"]))
		if esc.is_empty():
			printerr("no hay escenario '%s'" % _args["escenario"])
			get_tree().quit(2)
			return
		_iniciar(esc, _ultimas_opc, _operador, _args.has("autoprueba"))
	else:
		_menu()
		if _args.has("generador"):
			var base := _buscar(str(_args["generador"])) if str(_args["generador"]) != "1" else {}
			_consola.mostrar_generador(base)
		if _args.has("prueba-generador"):
			_probar_generador()
		if _args.has("previa"):
			_ultimas_opc["_escenario"] = str(_buscar(str(_args["previa"])).get("archivo", ""))
			_menu()
			_abrir_previa(_buscar(str(_args["previa"])), _ultimas_opc)
	if _args.has("captura"):
		_capturar(get_viewport(), str(_args["captura"]), float(_args.get("captura-t", "8")))
	if _args.has("captura-consola"):
		_capturar(_consola, str(_args["captura-consola"]), float(_args.get("captura-t", "8")))
	if _args.has("captura-serie"):
		# --captura-serie=carpeta/base --captura-tiempos=78.5,80,84
		for t in str(_args.get("captura-tiempos", "")).split(",", false):
			var base := str(_args["captura-serie"])
			_capturar(get_viewport(), "%s_%s_proy.png" % [base, t], float(t))
			_capturar(_consola, "%s_%s_cons.png" % [base, t], float(t))


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventKey and evento.pressed and not evento.echo \
			and (evento as InputEventKey).physical_keycode == KEY_F11:
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _leer_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var partes := a.substr(2).split("=", true, 1)
			_args[partes[0]] = partes[1] if partes.size() > 1 else "1"


func _buscar(clave: String) -> Dictionary:
	for e in _escenarios:
		if str(e["archivo"]).begins_with(clave) or str(e.get("nombre", "")) == clave:
			return e
	return {}


# ------------------------------------------------------------- pantallas ---

## Por defecto, con dos o mas monitores: la consola en el principal y la
## proyeccion en el primero que no lo sea (suele ser el proyector).
func _cargar_puesto() -> Dictionary:
	var n := maxi(DisplayServer.get_screen_count(), 1)
	var principal := DisplayServer.get_primary_screen()
	var otro := principal
	for i in n:
		if i != principal:
			otro = i
			break
	var p := {"proyeccion": otro, "consola": principal, "completa": n > 1}
	if FileAccess.file_exists(RUTA_PUESTO):
		var guardado := Config.leer_json(RUTA_PUESTO)
		for k in guardado:
			p[k] = guardado[k]
	return p


func _cambiar_pantallas(proyeccion: int, consola: int, completa: bool) -> void:
	_puesto = {"proyeccion": proyeccion, "consola": consola, "completa": completa}
	var f := FileAccess.open(RUTA_PUESTO, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_puesto, "  "))
	_colocar_ventanas()


func _colocar_ventanas() -> void:
	var n := maxi(DisplayServer.get_screen_count(), 1)
	var pp := clampi(int(_puesto.get("proyeccion", 0)), 0, n - 1)
	var pc := clampi(int(_puesto.get("consola", 0)), 0, n - 1)
	if _args.has("pantalla"):
		pp = clampi(int(_args["pantalla"]), 0, n - 1)
	var w := get_window()
	w.mode = Window.MODE_WINDOWED
	w.current_screen = pp
	if (bool(_puesto.get("completa", false)) and pp != pc) or _args.has("completa"):
		w.mode = Window.MODE_FULLSCREEN
	_consola.mode = Window.MODE_WINDOWED
	_consola.current_screen = pc
	if pc != pp:
		_consola.mode = Window.MODE_MAXIMIZED
	else:
		# Un solo monitor: la consola como ventana, corrida para que se vea
		# tambien la proyeccion.
		var area := DisplayServer.screen_get_usable_rect(pc)
		_consola.size = Vector2i(mini(1400, area.size.x - 60), mini(820, area.size.y - 60))
		_consola.position = area.position + Vector2i(40, 40)
	print("proyeccion en el monitor %d, consola en el %d (de %d)" % [pp + 1, pc + 1, n])


## Lo que muestra la proyeccion cuando no hay ejercicio.
func _pantalla_espera() -> CanvasLayer:
	var capa := CanvasLayer.new()
	capa.layer = 20
	add_child(capa)
	var fondo := ColorRect.new()
	fondo.color = Color(0.03, 0.04, 0.035)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capa.add_child(fondo)
	var t := Label.new()
	t.text = "SIMULADOR IGLA\n\nEn espera: el instructor prepara el ejercicio en la consola"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Color(0.45, 0.6, 0.48))
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capa.add_child(t)
	return capa


# ------------------------------------------------------------- ejercicio ---

## El generador guardo un escenario: se relee la lista y se vuelve al menu
## con ese elegido.
func _escenarios_cambiados(archivo: String) -> void:
	_escenarios = Config.escenarios()
	_consola.actualizar_escenarios(_escenarios)
	_ultimas_opc = {"_escenario": archivo}
	_menu()


## --prueba-generador: arma un escenario con el generador (como lo haria el
## instructor), lo guarda, lo busca en la lista y lo juega con el piloto
## automatico. Para la prueba de punta a punta.
func _probar_generador() -> void:
	_consola.mostrar_generador({})
	await get_tree().process_frame
	var g = _consola.generador
	g._nombre.text = "Prueba del generador"
	g.esc["nombre"] = "Prueba del generador"
	var tipo := str(_args.get("prueba-generador", "1"))
	if Config.TIPOS.has(tipo):
		g._seleccionar(g._op_tipo, tipo)
		g._armar_tipo()
		g.esc["nombre"] = "Prueba del generador"
	g._agregar(false)
	g._seleccionar(g._a_modelo, "f16")
	g._cambiar_modelo()
	g._azar()
	g._agregar(true)
	g._seleccionar(g._a_modelo, "ch47")
	g._cambiar_modelo()
	print("generador: ", g._info.text.replace("
", " | "))
	g._guardar()
	await get_tree().process_frame
	var archivo := str(_ultimas_opc.get("_escenario", ""))
	var esc := _buscar(archivo)
	print("generador: guardado '%s', en la lista: %s, aeronaves %d" % [archivo, not esc.is_empty(), esc.get("blancos", []).size()])
	if not esc.is_empty():
		_args["autoprueba"] = "1"
		_args["salir-al-terminar"] = "1"
		_iniciar(esc, {}, "prueba", false)


func _menu() -> void:
	_consola.mostrar_menu(_escenarios, _ultimas_opc, _operador, _puesto)


func _iniciar(esc: Dictionary, opciones: Dictionary, operador: String, demostracion: bool) -> void:
	if _mundo != null and _mundo.vista_previa:
		_cerrar_previa()
	if _mundo != null:
		return
	_ultimo_esc = esc
	_ultimas_opc = opciones
	_operador = operador
	_demostracion = demostracion
	_espera.visible = false
	_mundo = MundoEscena.instantiate()
	_mundo.preparar(esc, operador, opciones)
	_mundo.terminado.connect(_al_terminar)
	add_child(_mundo)
	if demostracion or _args.has("autoprueba"):
		var p := Piloto.new()
		p.mundo = _mundo
		_mundo.add_child(p)
	_consola.mostrar_ejercicio(_mundo)


## Vista previa 3D: el escenario en la proyeccion, sin ejercicio.
func _abrir_previa(esc: Dictionary, opciones: Dictionary) -> void:
	if _mundo != null:
		if _mundo.vista_previa:
			_cerrar_previa()
		else:
			return
	var o := opciones.duplicate()
	o["_vista_previa"] = true
	_espera.visible = false
	_mundo = MundoEscena.instantiate()
	_mundo.preparar(esc, "", o)
	_mundo.terminado.connect(_al_terminar)
	add_child(_mundo)
	_consola.previa_abierta(_mundo)


func _cerrar_previa() -> void:
	if _mundo != null and _mundo.vista_previa:
		_mundo.terminar(true)


func _calibrar(opciones: Dictionary) -> void:
	_iniciar({"nombre": "Calibracion", "archivo": "calibracion", "calibrar": true, "blancos": []},
			opciones, _operador, false)


func _al_terminar(r: Dictionary) -> void:
	if _mundo != null:
		_mundo.queue_free()
		_mundo = null
	_espera.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if r.get("vista_previa", false):
		_consola.previa_cerrada()
		return
	if r.get("calibracion", false):
		_menu()
		return
	var copia := r.duplicate()
	copia.erase("eventos")
	print("RESUMEN ", JSON.stringify(copia))
	if _args.has("salir-al-terminar"):
		# Unos fotogramas para que el mundo se libere y el audio suelte sus
		# reproductores antes de cerrar.
		for i in 3:
			await get_tree().process_frame
		get_tree().quit(0)
		return
	_consola.mostrar_resultados(r)


func _capturar(vp: Viewport, ruta: String, t: float) -> void:
	await get_tree().create_timer(t).timeout
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(ruta)
		print("captura guardada en ", ruta)
