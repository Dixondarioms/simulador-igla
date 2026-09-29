extends Control
## El mapa del generador de escenarios: el puesto de tiro en el centro, el
## norte arriba, anillos cada 2 km, el alcance del misil y el relieve del
## terreno. Encima, la ruta de cada aeronave (azul amiga, roja enemiga; la
## elegida mas gruesa y con sus puntos numerados).
##
##   clic izquierdo           agrega un punto al final de la ruta elegida
##   arrastrar un punto       lo mueve
##   clic derecho en un punto lo borra
##   Mayus + clic en un tramo inserta un punto ahi
##   rueda                    cambia la escala (6 / 12 / 20 / 30 km)

signal cambiado
signal punto_elegido(indice: int)

const Terreno := preload("res://scripts/terreno.gd")
const ESCALAS := [6000.0, 12000.0, 20000.0, 30000.0]
const Tema := preload("res://scripts/tema.gd")

var aeronaves: Array = []      # los blancos del escenario (diccionarios con "ruta")
var seleccion := 0             # que aeronave se edita
var punto_sel := -1
var alcance_m := 12000.0
var altura_nueva := 150.0      # altura de los puntos que se agregan
var semilla := 11
var editable := true           # false: vista previa del menu (solo mirar y cambiar escala)

var _arrastrando := false
var _raton := Vector2(-1, -1)
var _fondo: ImageTexture
var _fondo_alcance := -1.0
var _fondo_semilla := -1


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(420, 420)
	focus_mode = Control.FOCUS_CLICK


func _centro() -> Vector2:
	return size * 0.5


func _escala() -> float:
	return (minf(size.x, size.y) * 0.5 - 18.0) / alcance_m


func a_pantalla(este: float, norte: float) -> Vector2:
	return _centro() + Vector2(este, -norte) * _escala()


func a_mundo(p: Vector2) -> Vector2:
	var v := (p - _centro()) / _escala()
	return Vector2(v.x, -v.y)


func _ruta() -> Array:
	if seleccion < 0 or seleccion >= aeronaves.size():
		return []
	if not aeronaves[seleccion].has("ruta"):
		aeronaves[seleccion]["ruta"] = []
	return aeronaves[seleccion]["ruta"]


# ---------------------------------------------------------------- dibujo ---

## Relieve del terreno procedural (el mismo del ejercicio): mas claro lo alto.
func _actualizar_fondo() -> void:
	if _fondo_alcance == alcance_m and _fondo_semilla == semilla:
		return
	_fondo_alcance = alcance_m
	_fondo_semilla = semilla
	var t := Terreno.new(semilla)
	var n := 160
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var paso := alcance_m * 2.0 / n
	for j in n:
		for i in n:
			var x := -alcance_m + (i + 0.5) * paso
			var z := -alcance_m + (j + 0.5) * paso
			var h := t.altura(x, z)
			var dx := t.altura(x + paso, z) - h
			var sombra := clampf(0.5 - dx / paso * 1.5, 0.2, 0.8)
			var k := clampf(h / Terreno.ALTURA_MAX, 0.0, 1.0)
			var c := Color(0.12, 0.2, 0.12).lerp(Color(0.32, 0.34, 0.24), k) * (0.7 + sombra * 0.6)
			img.set_pixel(i, j, c)
	t.free()
	_fondo = ImageTexture.create_from_image(img)


func _draw() -> void:
	var c := _centro()
	var r := alcance_m * _escala()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.05))
	_actualizar_fondo()
	if _fondo != null:
		draw_texture_rect(_fondo, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)
	var fuente: Font = Tema.mono if Tema.mono != null else ThemeDB.fallback_font
	var rejilla := Color(0.6, 0.8, 0.6, 0.35)
	var paso := 2000.0 if alcance_m <= 12000.0 else 5000.0
	var d := paso
	while d <= alcance_m + 1.0:
		draw_arc(c, d * _escala(), 0.0, TAU, 96, rejilla, 1.0, true)
		draw_string(fuente, c + Vector2(4, -d * _escala() + 12), "%d km" % int(d / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, rejilla)
		d += paso
	for g in range(0, 360, 30):
		var a := deg_to_rad(g)
		var v := Vector2(sin(a), -cos(a))
		draw_line(c + v * r * 0.03, c + v * r, Color(rejilla, 0.2), 1.0)
		var txt := "N" if g == 0 else str(g)
		draw_string(fuente, c + v * (r + 10) - Vector2(8, -4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, rejilla)
	# Alcance maximo y minimo del misil.
	var amax := Config.num("alcance.max_m", 5200.0) * _escala()
	var amin := Config.num("alcance.min_m", 500.0) * _escala()
	_circulo_punteado(c, amax, Color(1.0, 0.6, 0.15, 0.8))
	draw_string(fuente, c + Vector2(4, amax - 4), "alcance %.1f km" % (Config.num("alcance.max_m", 5200.0) / 1000.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.6, 0.15, 0.9))
	draw_arc(c, amin, 0.0, TAU, 32, Color(1.0, 0.6, 0.15, 0.4), 1.0)
	draw_circle(c, 4.0, Color(1.0, 0.7, 0.2))

	# Rutas: primero las otras, la elegida arriba.
	for i in aeronaves.size():
		if i != seleccion:
			_dibujar_ruta(i, false)
	if editable and seleccion >= 0 and seleccion < aeronaves.size():
		_dibujar_ruta(seleccion, true)
	elif not editable:
		for i in aeronaves.size():
			_dibujar_ruta(i, true, false)

	# Coordenadas bajo el raton.
	if _raton.x >= 0.0:
		var m := a_mundo(_raton)
		var az := fposmod(rad_to_deg(atan2(m.x, m.y)), 360.0)
		draw_string(fuente, Vector2(8, size.y - 8), "rumbo %03d  distancia %.2f km   (este %d, norte %d)" % [int(az), m.length() / 1000.0, int(m.x), int(m.y)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.95, 0.85))
	draw_string(fuente, Vector2(8, 16), "Escala %d km (rueda)" % int(alcance_m / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.95, 0.85))


func _dibujar_ruta(i: int, elegida: bool, numeros: bool = true) -> void:
	var a: Dictionary = aeronaves[i]
	var ruta: Array = a.get("ruta", [])
	var col := Color(0.4, 0.75, 1.0) if a.get("amigo", false) else Color(1.0, 0.4, 0.35)
	if not elegida:
		col.a = 0.55
	var fuente: Font = Tema.mono if Tema.mono != null else ThemeDB.fallback_font
	var pts := PackedVector2Array()
	for q in ruta:
		pts.append(a_pantalla(float(q[0]), float(q[1])))
	if pts.size() >= 2:
		draw_polyline(pts, col, 3.0 if elegida else 1.5, true)
		# Flecha al final: hacia donde se va.
		var fin := pts[-1]
		var dir := (pts[-1] - pts[-2]).normalized()
		var lat := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([fin + dir * 9.0, fin - dir * 5.0 + lat * 6.0, fin - dir * 5.0 - lat * 6.0]), col)
	for k in pts.size():
		var sel := elegida and k == punto_sel
		if elegida:
			draw_circle(pts[k], 7.0 if sel else (5.0 if numeros else 3.0), Color.WHITE if sel else col)
			if numeros:
				draw_string(fuente, pts[k] + Vector2(7, -7), "%d (%d m)" % [k + 1, int(ruta[k][2])], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.3))
		else:
			draw_circle(pts[k], 2.5, col)
	if not pts.is_empty():
		draw_string(fuente, pts[0] + Vector2(-10, 18), str(a.get("nombre", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


func _circulo_punteado(c: Vector2, r: float, col: Color) -> void:
	var n := 72
	for k in range(0, n, 2):
		draw_arc(c, r, TAU * k / n, TAU * (k + 1) / n, 4, col, 1.5, true)


# --------------------------------------------------------------- edicion ---

func _gui_input(evento: InputEvent) -> void:
	if evento is InputEventMouseMotion:
		_raton = (evento as InputEventMouseMotion).position
		if editable and _arrastrando and punto_sel >= 0 and punto_sel < _ruta().size():
			var m := a_mundo(_raton)
			_ruta()[punto_sel][0] = int(round(m.x))
			_ruta()[punto_sel][1] = int(round(m.y))
			cambiado.emit()
		queue_redraw()
	elif evento is InputEventMouseButton:
		var b := evento as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			alcance_m = ESCALAS[maxi(ESCALAS.find(alcance_m) - 1, 0)]
			queue_redraw()
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			alcance_m = ESCALAS[mini(ESCALAS.find(alcance_m) + 1, ESCALAS.size() - 1)]
			queue_redraw()
		elif not editable:
			pass
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_clic(b.position, b.shift_pressed)
			else:
				_arrastrando = false
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed:
			var k := _punto_cerca(b.position)
			if k >= 0:
				_ruta().remove_at(k)
				punto_sel = mini(k, _ruta().size() - 1)
				punto_elegido.emit(punto_sel)
				cambiado.emit()
				queue_redraw()
		accept_event()


func _clic(p: Vector2, insertar: bool) -> void:
	if seleccion < 0 or seleccion >= aeronaves.size():
		return
	var ruta := _ruta()
	var k := _punto_cerca(p)
	if k >= 0:
		punto_sel = k
		_arrastrando = true
		punto_elegido.emit(k)
		queue_redraw()
		return
	var m := a_mundo(p)
	var alt := altura_nueva
	if insertar:
		var t := _tramo_cerca(p)
		if t >= 0:
			alt = (float(ruta[t][2]) + float(ruta[t + 1][2])) * 0.5
			ruta.insert(t + 1, [int(round(m.x)), int(round(m.y)), int(round(alt))])
			punto_sel = t + 1
			punto_elegido.emit(punto_sel)
			cambiado.emit()
			queue_redraw()
			return
	if not ruta.is_empty():
		alt = float(ruta[-1][2])
	ruta.append([int(round(m.x)), int(round(m.y)), int(round(alt))])
	punto_sel = ruta.size() - 1
	_arrastrando = true
	punto_elegido.emit(punto_sel)
	cambiado.emit()
	queue_redraw()


func _punto_cerca(p: Vector2) -> int:
	var ruta := _ruta()
	for k in range(ruta.size() - 1, -1, -1):
		if a_pantalla(float(ruta[k][0]), float(ruta[k][1])).distance_to(p) <= 9.0:
			return k
	return -1


func _tramo_cerca(p: Vector2) -> int:
	var ruta := _ruta()
	var mejor := -1
	var dmin := 10.0
	for k in range(ruta.size() - 1):
		var a := a_pantalla(float(ruta[k][0]), float(ruta[k][1]))
		var b := a_pantalla(float(ruta[k + 1][0]), float(ruta[k + 1][1]))
		var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
		if d < dmin:
			dmin = d
			mejor = k
	return mejor


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_raton = Vector2(-1, -1)
		queue_redraw()
