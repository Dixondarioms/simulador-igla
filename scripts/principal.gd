extends Node
## Menu -> ejercicio -> resultados.
##
## Linea de ordenes (despues de "--"):
##   --escenario=01            empieza directo el escenario cuyo archivo
##                             empieza asi (o se llama asi)
##   --operador=Nombre
##   --autoprueba              el piloto automatico hace la secuencia
##   --salir-al-terminar       cierra al acabar e imprime el resumen
##   --captura=ruta.png --captura-t=8   guarda una imagen a los 8 s
##   --pantalla=1 --completa   monitor (proyector) y pantalla completa
##   --calibrar                empieza directo la calibracion del facsimil

const MundoEscena := preload("res://escenas/mundo.tscn")
const Piloto := preload("res://scripts/piloto.gd")

var _args := {}
var _escenarios: Array = []
var _mundo = null
var _ultimo: Dictionary = {}
var _operador := ""
var _capa: CanvasLayer
var _ui: Control
var _lista: ItemList
var _nombre: LineEdit
var _descripcion: Label
var _estado: Label


func _ready() -> void:
	_leer_args()
	_escenarios = Config.escenarios()
	_capa = CanvasLayer.new()
	_capa.layer = 10
	add_child(_capa)
	if _args.has("pantalla"):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED
		w.current_screen = int(_args["pantalla"])
	if _args.has("completa"):
		get_window().mode = Window.MODE_FULLSCREEN
	_operador = str(_args.get("operador", ""))
	if _args.has("calibrar"):
		_calibrar()
	elif _args.has("escenario"):
		var esc := _buscar(str(_args["escenario"]))
		if esc.is_empty():
			printerr("no hay escenario '%s'" % _args["escenario"])
			get_tree().quit(2)
			return
		_iniciar(esc)
	else:
		_menu()
		if _args.has("captura"):
			_capturar(str(_args["captura"]), float(_args.get("captura-t", "2")))


func _process(_dt: float) -> void:
	if _estado != null and is_instance_valid(_estado):
		if Entrada.imu_activa():
			_estado.text = "Facsimil conectado: IMU a %.0f Hz" % Entrada.frecuencia_imu
		elif Entrada.hardware_conectado():
			_estado.text = "Facsimil conectado, pero sin datos de la IMU"
		else:
			_estado.text = "Facsimil no detectado: se usan raton y teclado"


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


# --------------------------------------------------------------- ejercicio ---

func _iniciar(esc: Dictionary) -> void:
	_limpiar_ui()
	_ultimo = esc
	_mundo = MundoEscena.instantiate()
	_mundo.preparar(esc, _operador)
	_mundo.terminado.connect(_al_terminar)
	add_child(_mundo)
	if _args.has("autoprueba"):
		var p := Piloto.new()
		p.mundo = _mundo
		_mundo.add_child(p)
	if _args.has("captura"):
		_capturar(str(_args["captura"]), float(_args.get("captura-t", "8")))


func _capturar(ruta: String, t: float) -> void:
	await get_tree().create_timer(t).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(ruta)
		print("captura guardada en ", ruta)


func _al_terminar(r: Dictionary) -> void:
	if _mundo != null:
		_mundo.queue_free()
		_mundo = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
	_resultados(r)


# ---------------------------------------------------------------------- ui ---

func _limpiar_ui() -> void:
	if _ui != null and is_instance_valid(_ui):
		_ui.queue_free()
	_ui = null
	_estado = null


func _marco(titulo: String) -> VBoxContainer:
	_limpiar_ui()
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capa.add_child(_ui)
	var fondo := ColorRect.new()
	fondo.color = Color(0.07, 0.09, 0.08)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(fondo)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(centro)
	var panel := PanelContainer.new()
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0.13, 0.16, 0.14)
	caja.set_content_margin_all(24)
	caja.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", caja)
	centro.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var t := Label.new()
	t.text = titulo
	t.add_theme_font_size_override("font_size", 30)
	vb.add_child(t)
	return vb


func _boton(texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(170, 40)
	b.pressed.connect(accion)
	return b


func _menu() -> void:
	var vb := _marco("Simulador Igla - entrenamiento del operador")
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 24)
	vb.add_child(fila)

	var izq := VBoxContainer.new()
	fila.add_child(izq)
	izq.add_child(_etiqueta("Operador"))
	_nombre = LineEdit.new()
	_nombre.text = _operador
	_nombre.placeholder_text = "Nombre y grado"
	izq.add_child(_nombre)
	izq.add_child(_etiqueta("Escenario"))
	_lista = ItemList.new()
	_lista.custom_minimum_size = Vector2(460, 220)
	for e in _escenarios:
		_lista.add_item(str(e.get("nombre", e["archivo"])))
	_lista.item_selected.connect(_al_elegir)
	_lista.item_activated.connect(func(_i): _empezar())
	izq.add_child(_lista)
	_descripcion = Label.new()
	_descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_descripcion.custom_minimum_size = Vector2(460, 70)
	izq.add_child(_descripcion)

	var der := Label.new()
	der.text = "Secuencia\n 1. Retirar la tapa\n 2. Activar la fuente (BCU)\n 3. Detectar y encarar\n 4. Interrogar IFF\n 5. Gatillo 1a etapa: captura\n 6. Gatillo a fondo: disparo\n\nSin facsimil\n raton   apuntar\n T  tapa     B  fuente\n F  IFF      N  selector\n der./Espacio  gatillo 1a\n izq./Intro    gatillo 2a\n\nInstructor\n F1 panel  M vista  P pausa\n C calibrar  X recentrar\n Esc terminar  F11 pantalla"
	der.add_theme_color_override("font_color", Color(0.75, 0.8, 0.75))
	fila.add_child(der)

	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 10)
	vb.add_child(botones)
	botones.add_child(_boton("Iniciar", _empezar))
	botones.add_child(_boton("Calibrar facsimil", _calibrar))
	botones.add_child(_boton("Pantalla completa", func():
		get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN))
	botones.add_child(_boton("Salir", get_tree().quit))
	_estado = _etiqueta("")
	vb.add_child(_estado)
	if not _escenarios.is_empty():
		var i := maxi(_escenarios.find(_ultimo), 0)
		_lista.select(i)
		_al_elegir(i)


func _etiqueta(texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	return l


func _al_elegir(i: int) -> void:
	_descripcion.text = str(_escenarios[i].get("descripcion", ""))


func _empezar() -> void:
	if _lista == null or not is_instance_valid(_lista):
		return
	var sel := _lista.get_selected_items()
	if sel.is_empty():
		return
	_operador = _nombre.text.strip_edges()
	_iniciar(_escenarios[sel[0]])


func _calibrar() -> void:
	if _nombre != null and is_instance_valid(_nombre):
		_operador = _nombre.text.strip_edges()
	_iniciar({"nombre": "Calibracion", "archivo": "calibracion", "calibrar": true, "blancos": []})


func _resultados(r: Dictionary) -> void:
	var vb := _marco("Resultado")
	var texto := RichTextLabel.new()
	texto.bbcode_enabled = true
	texto.fit_content = true
	texto.custom_minimum_size = Vector2(760, 0)
	texto.text = _texto_resultado(r)
	vb.add_child(texto)
	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 10)
	vb.add_child(botones)
	botones.add_child(_boton("Repetir", func(): _iniciar(_ultimo)))
	botones.add_child(_boton("Menu", _menu))
	botones.add_child(_boton("Salir", get_tree().quit))


func _texto_resultado(r: Dictionary) -> String:
	var s := PackedStringArray()
	var color := "#6f6" if r["aprobado"] else "#f66"
	s.append("[b]%s[/b]   operador: %s" % [r["escenario"], r["operador"] if r["operador"] != "" else "-"])
	s.append("[font_size=26][color=%s]%d / 100  %s[/color][/font_size]%s" % [color, r["puntaje"],
			"APROBADO" if r["aprobado"] else "NO APROBADO", "  (terminado antes de tiempo)" if r["abortado"] else ""])
	s.append("Lanzamientos %d - impactos %d - fuentes usadas %d - duracion %.0f s%s" % [r["lanzamientos"], r["impactos"],
			r["fuentes_usadas"], r["duracion_s"],
			"" if r["tiempo_reaccion_s"] == null else " - reaccion %.1f s" % r["tiempo_reaccion_s"]])
	s.append("")
	s.append("[b]Aeronaves[/b]")
	for b in r["blancos"]:
		var det := "no detectada" if b["deteccion_s"] == null else "detectada a los %.1f s" % b["deteccion_s"]
		var res: String = "salio del area" if b["amigo"] and b["resultado"] == "escapado" else b["resultado"]
		s.append("  - %s (%s): [b]%s[/b], %s, IFF %s" % [b["nombre"], "amigo" if b["amigo"] else "enemigo",
				res, det, str(b["iff"]).replace("_", " ")])
	s.append("")
	if r["errores"].is_empty():
		s.append("[color=#6f6]Sin errores de procedimiento[/color]")
	else:
		s.append("[b]Errores[/b]")
		for e in r["errores"]:
			s.append("  - [%s] %s  (t = %.1f s)" % [e["gravedad"], e["texto"], e["t"]])
	if str(r.get("archivo_resultado", "")) != "":
		s.append("")
		s.append("[color=#999]Guardado en %s[/color]" % r["archivo_resultado"])
	return "\n".join(s)
