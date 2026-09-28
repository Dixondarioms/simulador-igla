extends Control
## Lo que ve el instructor (F1) y los avisos.
##
## El operador real no tiene HUD: solo el tono, la luz y la mira. Por eso el
## panel empieza oculto. Los avisos de error se muestran siempre si
## hud.avisos_siempre; los informativos, solo con el panel visible.
##
## Mientras un misil vuela, un recuadro abajo a la derecha lo sigue desde
## atras (hud.pip_misil): al instructor le sirve para ver por que fallo.

var mundo
var visible_instructor := false

var _panel: PanelContainer
var _texto: Label
var _avisos: Label
var _lista: Array = []          # [texto, t_fin]
var _pip: SubViewportContainer
var _pip_cam: Camera3D
var _pip_hasta := -1.0
var _siguiendo = null
var _refresco := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible_instructor = Config.si("hud.visible_al_inicio")

	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	_panel = PanelContainer.new()
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0, 0, 0, 0.6)
	caja.set_content_margin_all(10)
	caja.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", caja)
	_panel.position = Vector2(12, 12)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_texto = Label.new()
	_texto.add_theme_font_override("font", mono)
	_texto.add_theme_font_size_override("font_size", 15)
	_panel.add_child(_texto)

	_avisos = Label.new()
	_avisos.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_avisos.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_avisos.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_avisos.position.y -= 40
	_avisos.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avisos.add_theme_font_size_override("font_size", 22)
	_avisos.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_avisos.add_theme_color_override("font_outline_color", Color.BLACK)
	_avisos.add_theme_constant_override("outline_size", 6)
	add_child(_avisos)

	_pip = SubViewportContainer.new()
	_pip.stretch = true
	_pip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pip.size = Vector2(384, 216)
	_pip.position = -Vector2(384 + 12, 216 + 12)
	_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pip.visible = false
	add_child(_pip)
	var sv := SubViewport.new()
	sv.size = Vector2i(384, 216)
	_pip.add_child(sv)
	_pip_cam = Camera3D.new()
	_pip_cam.near = 0.3
	_pip_cam.far = 30000.0
	_pip_cam.fov = 40.0
	sv.add_child(_pip_cam)


func _unhandled_input(evento: InputEvent) -> void:
	if mundo == null or not (evento is InputEventKey) or not evento.pressed or evento.echo:
		return
	if mundo.tecla((evento as InputEventKey).physical_keycode):
		get_viewport().set_input_as_handled()


func alternar() -> void:
	visible_instructor = not visible_instructor


## tipo: "error" (se ve siempre si hud.avisos_siempre) o "info".
func aviso(texto: String, tipo: String = "info", segundos: float = 5.0) -> void:
	if tipo == "info" and not visible_instructor and not (mundo != null and mundo.vista != null and mundo.vista.calibrando):
		print("aviso: ", texto)
		return
	if tipo == "error" and not visible_instructor and not Config.si("hud.avisos_siempre", true):
		return
	_lista.append([texto, Time.get_ticks_msec() / 1000.0 + segundos])
	if _lista.size() > 4:
		_lista.pop_front()


func _process(dt: float) -> void:
	var ahora := Time.get_ticks_msec() / 1000.0
	_lista = _lista.filter(func(a): return a[1] > ahora)
	var lineas := PackedStringArray()
	for a in _lista:
		lineas.append(a[0])
	if get_tree().paused:
		lineas.append("PAUSA (P)")
	_avisos.text = "\n".join(lineas)
	_panel.visible = visible_instructor
	_refresco -= dt
	if visible_instructor and _refresco <= 0.0:
		_refresco = 0.1
		_texto.text = _estado()
	_seguir_misil()


func _seguir_misil() -> void:
	if mundo == null or not Config.si("hud.pip_misil", true):
		_pip.visible = false
		return
	for m in mundo.misiles:
		if is_instance_valid(m) and not m.terminado:
			_siguiendo = m
			_pip_hasta = mundo.tiempo + 2.5
	if _siguiendo != null and is_instance_valid(_siguiendo) and mundo.tiempo < _pip_hasta:
		var p: Vector3 = _siguiendo.global_position
		var v: Vector3 = _siguiendo.velocidad
		var dir := v.normalized() if v.length() > 1.0 else Vector3.FORWARD
		var objetivo: Vector3 = p + dir * 60.0
		if not _siguiendo.terminado:
			_pip_cam.global_position = p - dir * 22.0 + Vector3.UP * 3.0
			if _pip_cam.global_position.distance_to(objetivo) > 1.0:
				_pip_cam.look_at(objetivo, Vector3.UP)
		_pip.visible = true
	else:
		_pip.visible = false
		_siguiendo = null


func _estado() -> String:
	var l = mundo.lanzador
	var b = l.buscador
	var v = mundo.vista
	var s := PackedStringArray()
	s.append("t = %.1f s   %s" % [mundo.tiempo, str(mundo.escenario.get("nombre", ""))])
	s.append(l.estado_texto())
	var busc := "apagado"
	if b.activo:
		if b.capturado != null and is_instance_valid(b.capturado):
			busc = "CAPTURADO: %s" % b.capturado.nombre
		else:
			busc = "buscando  senal %.2f  captura %d%%" % [b.senal, int(b.progreso() * 100)]
	s.append("buscador: " + busc)
	s.append("misiles: %d   lanzados: %d   fuentes usadas: %d" % [l.misiles_restantes, l.lanzados, l.bcus_usadas])
	var fac := "raton y teclado"
	if Entrada.imu_activa():
		fac = "IMU %.0f Hz%s" % [Entrada.frecuencia_imu, "" if v.cal.valida else " (SIN CALIBRAR: tecla C)"]
		if not Entrada.calibracion_imu.is_empty():
			fac += "  cal BNO %s" % str(Entrada.calibracion_imu)
	elif Entrada.hardware_conectado():
		fac = "facsimil sin IMU"
	s.append("facsimil: %s   vista: %s" % [fac, "mira" if v.modo_mira else "pantalla"])
	s.append("")
	var o: Vector3 = v.origen()
	for bl in mundo.blancos:
		var estado: String = "espera %.0f s" % (bl.retardo_s - mundo.tiempo) if not bl.activo else (bl.motivo if bl.motivo != "" else "en vuelo")
		var linea := "%-20s %-7s" % [bl.nombre.left(20), "AMIGO" if bl.amigo else "enemigo"]
		if bl.activo and not bl.terminado:
			var d: float = o.distance_to(bl.global_position)
			linea += " %5.1f km  alt %4d m  asp %3d  %-13s" % [d / 1000.0, int(bl.global_position.y), int(bl.aspecto_deg(o)),
					"IFF " + (bl.respuesta_iff if bl.interrogado else "-")]
		linea += " " + estado
		s.append(linea)
	s.append("")
	s.append("F1 panel  M vista  C calibrar  X recentrar  P pausa  Esc terminar")
	return "\n".join(s)
