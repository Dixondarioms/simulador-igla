extends Control
## Lo que se dibuja encima de la imagen 3D:
##  - la mira colimadora donde apunta el tubo; su circulo es el campo del
##    buscador, asi el operador sabe cuanto margen tiene;
##  - la luz de captura junto a la mira (si vista.mostrar_luz);
##  - un punto para las aeronaves tan lejanas que ocuparian menos de un par
##    de pixeles: en la pantalla desaparecerian, y el ojo si las veria;
##  - los fogonazos de las explosiones lejanas;
##  - las marcas y las instrucciones de la calibracion.

const COLOR_MIRA := Color(1.0, 0.42, 0.12, 0.95)

var mundo


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Sobre la proyeccion el cursor del raton no se ve (la reticula hace de
	# cursor). No se puede ocultar con Input.mouse_mode: eso lo esconderia
	# tambien en la consola. Se usa un cursor transparente para la forma
	# "cruz", que solo usa esta capa.
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	Input.set_custom_mouse_cursor(ImageTexture.create_from_image(img), Input.CURSOR_CROSS)


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if mundo == null or mundo.vista == null or mundo.vista.camara == null:
		return
	_lejanos()
	_destellos()
	if mundo.vista.calibrando:
		_calibracion()
		return
	if mundo.vista_previa:
		var fuente := ThemeDB.fallback_font
		draw_string(fuente, Vector2(24, 40), "VISTA PREVIA - " + str(mundo.escenario.get("nombre", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.85))
		return
	_mira()


func _mira() -> void:
	var c: Vector2 = mundo.vista.punto_reticula()
	var rect := Rect2(Vector2.ZERO, size)
	if not rect.has_point(c):
		# Fuera de la pantalla: una flecha en el borde hacia donde apunta.
		var centro := size * 0.5
		var borde := Vector2(clampf(c.x, 20.0, size.x - 20.0), clampf(c.y, 20.0, size.y - 20.0))
		var dir := (c - centro).normalized()
		var lado := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([borde + dir * 14.0, borde - dir * 10.0 + lado * 10.0,
				borde - dir * 10.0 - lado * 10.0]), COLOR_MIRA)
		return
	var r: float = maxf(mundo.vista.radio_px(Config.num("buscador.campo_deg", 1.5)), 6.0)
	draw_arc(c, r, 0.0, TAU, 48, COLOR_MIRA, 2.0, true)
	for i in 4:
		var d := Vector2.from_angle(i * PI * 0.5)
		draw_line(c + d * (r + 6.0), c + d * (r + 22.0), COLOR_MIRA, 2.0, true)
	# Sin punto central: a 3 km el blanco ocupa pocos pixeles y lo taparia.
	var b = mundo.lanzador.buscador
	if Config.si("vista.mostrar_luz", true) and b.activo:
		var luz := c + Vector2(r + 26.0, r + 26.0) * 0.72
		if b.capturado != null:
			draw_circle(luz, 6.0, Color(0.25, 1.0, 0.35))
		elif b.progreso() > 0.0:
			draw_arc(luz, 6.0, -PI * 0.5, -PI * 0.5 + TAU * b.progreso(), 16, Color(0.25, 1.0, 0.35, 0.8), 2.0)


func _lejanos() -> void:
	var cam: Camera3D = mundo.vista.camara
	var minimo := Config.num("vista.tamano_minimo_px", 3.0)
	if mundo.cielo != null and mundo.cielo.es_noche:
		# De noche solo se ven las luces de navegacion y el escape.
		for b in mundo.blancos:
			if not b.activo or b.terminado:
				continue
			for l in b.luces_visibles():
				if not cam.is_position_behind(l[0]):
					draw_circle(cam.unproject_position(l[0]), 1.7, l[1])
		return
	for b in mundo.blancos:
		if not b.activo or b.terminado:
			continue
		var p: Vector3 = b.global_position
		if cam.is_position_behind(p):
			continue
		var d := cam.global_position.distance_to(p)
		# Lo que cuenta para verla es el grosor (fuselaje, cabina), no el largo:
		# de costado un avion de 17 m a 3 km es una raya de medio pixel.
		var px: float = mundo.vista.radio_px(rad_to_deg(atan(b.longitud * 0.3 / maxf(d, 1.0))))
		if px >= minimo:
			continue
		var a := clampf(1.0 - px / minimo, 0.3, 1.0) * clampf(1.3 - d / 15000.0, 0.35, 1.0)
		draw_circle(cam.unproject_position(p), minimo * 0.5, Color(0.12, 0.13, 0.12, 0.85 * a))
	for g in mundo.bengalas:
		if not is_instance_valid(g) or g.terminado or cam.is_position_behind(g.global_position):
			continue
		draw_circle(cam.unproject_position(g.global_position), 1.6, Color(1.0, 0.95, 0.8))


func _destellos() -> void:
	var cam: Camera3D = mundo.vista.camara
	for e in mundo.destellos:
		var edad: float = mundo.tiempo - float(e["t"])
		if edad > 0.35 or cam.is_position_behind(e["pos"]):
			continue
		var s := cam.unproject_position(e["pos"])
		var k := 1.0 - edad / 0.35
		draw_circle(s, 3.0 + 5.0 * k, Color(1.0, 0.85, 0.5, k))


func _calibracion() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	var v = mundo.vista
	for i in v.MARCAS.size():
		var p: Vector2 = v.MARCAS[i] * size
		var activa: bool = i == v.paso_cal
		var col := Color(1.0, 0.9, 0.2) if activa else Color(1, 1, 1, 0.35)
		var t := 40.0 if activa else 22.0
		draw_line(p - Vector2(t, 0), p + Vector2(t, 0), col, 3.0)
		draw_line(p - Vector2(0, t), p + Vector2(0, t), col, 3.0)
		draw_arc(p, t * 0.5, 0.0, TAU, 32, col, 2.0)
	var fuente := ThemeDB.fallback_font
	var texto: String = v.texto_calibracion()
	var ancho := fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(fuente, Vector2((size.x - ancho) * 0.5, size.y * 0.5 + 90.0), texto,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
