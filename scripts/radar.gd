extends Control
## Pantalla de radar (PPI) como la de un radar de vigilancia de defensa
## antiaerea de corto alcance: el norte arriba, el puesto de tiro en el
## centro y un haz que gira. Cada vez que el haz pasa por una aeronave, su
## eco se refresca y queda brillando en el fosforo, que se apaga hasta la
## vuelta siguiente; detras quedan los ecos de las vueltas anteriores (la
## estela que muestra hacia donde va).
##
## Encima, lo que sirve al instructor:
##  - numero de traza, clase (amigo / hostil), altura, velocidad y rumbo;
##  - la linea de la direccion del tubo, el campo del buscador y el sector
##    que abarca la proyeccion;
##  - los misiles en vuelo.
##
## Los helicopteros muy bajos y lejos se pierden en el terreno (como en un
## radar real): aparecen cuando suben o se acercan.

const COLOR_FONDO := Color(0.02, 0.07, 0.04)
const COLOR_FOSFORO := Color(0.5, 1.7, 0.65)      # HDR: brilla con el glow de la consola
const Tema := preload("res://scripts/tema.gd")
const COLOR_REJILLA := Color(0.2, 0.55, 0.28, 0.55)
const COLOR_AMIGO := Color(0.35, 0.75, 1.0)
const COLOR_HOSTIL := Color(1.0, 0.35, 0.3)
const COLOR_TUBO := Color(1.0, 0.62, 0.15)

var mundo = null
var alcance_m := 12000.0
var periodo_s := 2.0              # una vuelta del haz
var mostrar_clase := true         # el instructor ve la verdad; el operador no

var _azimut := 0.0                # del haz, radianes desde el norte, horario
var _trazas := {}                 # id de instancia -> datos de la traza
var _siguiente := 1


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(360, 360)


func reiniciar() -> void:
	_trazas.clear()
	_siguiente = 1


func _process(dt: float) -> void:
	if mundo == null or not is_instance_valid(mundo):
		queue_redraw()
		return
	if not get_tree().paused:
		var antes := _azimut
		_azimut = fmod(_azimut + TAU * dt / periodo_s, TAU)
		_barrer(antes, _azimut)
	queue_redraw()


## Los ecos que el haz acaba de cruzar se refrescan.
func _barrer(desde: float, hasta: float) -> void:
	var origen: Vector3 = mundo.vista.origen()
	for b in mundo.blancos:
		if not b.activo or b.terminado:
			continue
		var v: Vector3 = b.global_position - origen
		var az := fmod(atan2(v.x, -v.z) + TAU, TAU)
		var cruzado := (az > desde and az <= hasta) if hasta >= desde else (az > desde or az <= hasta)
		if not cruzado:
			continue
		var dist := Vector2(v.x, v.z).length()
		var agl: float = b.global_position.y - mundo.terreno.altura(b.global_position.x, b.global_position.z)
		# Cada aeronave se ve hasta su propio alcance (un furtivo, muy cerca), y
		# las que vuelan a ras del suelo se pierden entre los ecos del terreno.
		if dist > alcance_m * 1.05 or dist > b.radar_m or (agl < 60.0 and dist > 6000.0):
			continue
		var id: int = b.get_instance_id()
		if not _trazas.has(id):
			_trazas[id] = {"n": _siguiente, "ecos": []}
			_siguiente += 1
			if mundo.sonidos != null:
				mundo.sonidos.reproducir("radar_nuevo", 0.0, -10.0)
		var t: Dictionary = _trazas[id]
		t["blanco"] = b
		t["ecos"].append([Vector2(v.x, v.z), mundo.tiempo])
		if t["ecos"].size() > 8:
			t["ecos"].pop_front()
		t["alt"] = b.global_position.y - origen.y
		t["vel"] = Vector2(b.velocidad.x, b.velocidad.z)
		t["vivo"] = b.vivo


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 22.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.015))
	draw_circle(c, r, COLOR_FONDO)
	var fuente: Font = Tema.mono if Tema.mono != null else ThemeDB.fallback_font

	# Anillos y rumbos.
	for i in range(1, 5):
		var rr := r * i / 4.0
		draw_arc(c, rr, 0.0, TAU, 96, COLOR_REJILLA, 1.0, true)
		var km := alcance_m * i / 4.0 / 1000.0
		draw_string(fuente, c + Vector2(4, -rr + 12), "%s km" % str(snappedf(km, 0.1)).trim_suffix(".0"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_REJILLA)
	for g in range(0, 360, 10):
		var a := deg_to_rad(g)
		var d := Vector2(sin(a), -cos(a))
		var largo := 10.0 if g % 30 == 0 else 5.0
		draw_line(c + d * r, c + d * (r - largo), COLOR_REJILLA, 1.0)
		if g % 30 == 0:
			var txt := "N" if g == 0 else "%03d" % g
			var ancho := fuente.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(fuente, c + d * (r + 12) - Vector2(ancho * 0.5, -4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_REJILLA.lightened(0.3))
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(COLOR_REJILLA, 0.25), 1.0)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(COLOR_REJILLA, 0.25), 1.0)

	if mundo == null or not is_instance_valid(mundo) or mundo.vista == null:
		draw_string(fuente, c + Vector2(-40, 4), "SIN DATOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, COLOR_REJILLA)
		return

	# Haz con su cola de fosforo.
	for k in 24:
		var a := _azimut - k * 0.018
		var d := Vector2(sin(a), -cos(a))
		draw_line(c, c + d * r, Color(COLOR_FOSFORO, 0.35 * pow(1.0 - k / 24.0, 2.0)), 2.0)

	var escala := r / alcance_m
	_dibujar_tubo(c, r)

	# Ecos y trazas.
	var ahora: float = mundo.tiempo
	for id in _trazas.keys():
		var t: Dictionary = _trazas[id]
		var ecos: Array = t["ecos"]
		if ecos.is_empty():
			continue
		var b = t.get("blanco")
		if ahora - float(ecos[-1][1]) > periodo_s * 3.0:
			# Tres vueltas sin eco: traza perdida.
			if b == null or not is_instance_valid(b) or b.terminado:
				_trazas.erase(id)
			continue
		for e in ecos:
			var edad := ahora - float(e[1])
			var p: Vector2 = c + (e[0] as Vector2) * escala
			var brillo := exp(-edad / (periodo_s * 1.3))
			draw_circle(p, 2.2, Color(COLOR_FOSFORO, 0.15 + 0.85 * brillo))
		var ult: Vector2 = c + (ecos[-1][0] as Vector2) * escala
		var amigo: bool = b != null and is_instance_valid(b) and b.amigo
		var col := COLOR_FOSFORO
		if mostrar_clase:
			col = COLOR_AMIGO if amigo else COLOR_HOSTIL
		if not bool(t.get("vivo", true)):
			col = Color(0.6, 0.6, 0.6)
		_simbolo(ult, amigo, col)
		var vel: Vector2 = t.get("vel", Vector2.ZERO)
		if vel.length() > 1.0:
			draw_line(ult, ult + vel * 30.0 * escala, Color(col, 0.7), 1.0)   # donde estara en 30 s
		var rumbo := int(round(fmod(rad_to_deg(atan2(vel.x, -vel.y)) + 360.0, 360.0)))
		var etiqueta := "T%02d %s" % [t["n"], ("AMIGO" if amigo else "HOSTIL") if mostrar_clase else ""]
		if mostrar_clase and b != null and is_instance_valid(b):
			etiqueta += " " + str(b.modelo)
		var linea2 := "%.1f km  %d m" % [(ecos[-1][0] as Vector2).length() / 1000.0, int(t.get("alt", 0.0))]
		var linea3 := "%d m/s  %03d" % [int(vel.length()), rumbo]
		draw_string(fuente, ult + Vector2(9, -6), etiqueta, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		draw_string(fuente, ult + Vector2(9, 7), linea2, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col, 0.8))
		draw_string(fuente, ult + Vector2(9, 19), linea3, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col, 0.8))

	# Misiles: se ven siempre (el instructor los sigue en vivo).
	var origen: Vector3 = mundo.vista.origen()
	for m in mundo.misiles:
		if not is_instance_valid(m) or m.terminado:
			continue
		var v: Vector3 = m.global_position - origen
		draw_circle(c + Vector2(v.x, v.z) * escala, 2.5, Color.WHITE)

	# Lo que el buscador tiene enganchado, rodeado.
	var cap = mundo.lanzador.buscador.capturado if mundo.lanzador != null else null
	if cap != null and is_instance_valid(cap):
		var v: Vector3 = cap.global_position - origen
		draw_arc(c + Vector2(v.x, v.z) * escala, 11.0, 0.0, TAU, 24, Color(0.3, 1.0, 0.4), 2.0)

	draw_circle(c, 3.0, COLOR_TUBO)
	draw_string(fuente, Vector2(8, 16), "RADAR  %d km  barrido %.1f s" % [int(alcance_m / 1000.0), periodo_s],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_REJILLA.lightened(0.4))


## Direccion del tubo (linea), campo del buscador (abanico estrecho) y el
## sector que abarca la imagen proyectada.
func _dibujar_tubo(c: Vector2, r: float) -> void:
	var dir: Vector3 = mundo.vista.direccion()
	var az := atan2(dir.x, -dir.z)
	var d := Vector2(sin(az), -cos(az))
	draw_line(c, c + d * r, Color(COLOR_TUBO, 0.85), 1.5)
	var campo := deg_to_rad(Config.num("buscador.campo_deg", 1.5)) * 3.0
	var puntos := PackedVector2Array([c])
	for k in 9:
		var a := az - campo + 2.0 * campo * k / 8.0
		puntos.append(c + Vector2(sin(a), -cos(a)) * r)
	draw_colored_polygon(puntos, Color(COLOR_TUBO, 0.12))
	var cam: Camera3D = mundo.vista.camara
	if cam != null:
		var f := -cam.global_transform.basis.z
		var azc := atan2(f.x, -f.z)
		var tam := cam.get_viewport().get_visible_rect().size
		var mitad := atan(tan(deg_to_rad(cam.fov * 0.5)) * tam.x / maxf(tam.y, 1.0))
		for s in [-1.0, 1.0]:
			var a: float = azc + s * mitad
			draw_line(c, c + Vector2(sin(a), -cos(a)) * r, Color(1, 1, 1, 0.18), 1.0)
		draw_arc(c, r - 3.0, azc - mitad - PI * 0.5, azc + mitad - PI * 0.5, 32, Color(1, 1, 1, 0.3), 3.0)


func _simbolo(p: Vector2, amigo: bool, col: Color) -> void:
	if amigo:
		draw_arc(p, 6.0, 0.0, TAU, 20, col, 2.0)   # amigo: circulo
	else:
		var s := 6.5                              # hostil: rombo
		draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)]), col, 2.0)


func _gui_input(evento: InputEvent) -> void:
	# Rueda del raton: cambia el alcance.
	if evento is InputEventMouseButton and evento.pressed:
		var pasos := [6000.0, 12000.0, 20000.0]
		var i := pasos.find(alcance_m)
		if evento.button_index == MOUSE_BUTTON_WHEEL_UP:
			alcance_m = pasos[maxi(i - 1, 0)]
		elif evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			alcance_m = pasos[mini(i + 1, pasos.size() - 1)]
