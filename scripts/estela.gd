extends MeshInstance3D
## Estela de humo: una cinta que siempre da la cara a la camara, fina donde
## esta el emisor y cada vez mas ancha y transparente hacia atras.
##
## Con particulas, un misil a 570 m/s deja un pompon cada 10 m y la estela
## sale punteada; la cinta queda continua a cualquier velocidad.
##
## Vive fuera del emisor (se cuelga del mundo): cuando el misil explota o la
## bengala se apaga, el humo sigue ahi hasta disiparse y luego se borra solo.

var vida := 6.0
var ancho0 := 0.4
var ancho1 := 5.0
var color := Color(0.92, 0.92, 0.9, 0.55)
var paso := 4.0
var emitiendo := true

var _puntos: Array[Vector3] = []
var _tiempos: Array[float] = []
var _cabeza := Vector3.ZERO
var _hay_cabeza := false
var _t := 0.0
var _im := ImmediateMesh.new()

const Efectos := preload("res://scripts/efectos.gd")


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = Efectos.textura_banda()
	material_override = m


func agregar(p: Vector3) -> void:
	if not emitiendo:
		return
	_cabeza = p
	_hay_cabeza = true
	if _puntos.is_empty() or _puntos[-1].distance_to(p) >= paso:
		_puntos.append(p)
		_tiempos.append(_t)


func _process(delta: float) -> void:
	_t += delta
	while not _tiempos.is_empty() and _t - _tiempos[0] > vida:
		_puntos.remove_at(0)
		_tiempos.remove_at(0)
	if not emitiendo:
		_hay_cabeza = false
		if _puntos.is_empty():
			queue_free()
			return
	_dibujar()


func _dibujar() -> void:
	_im.clear_surfaces()
	var pos: Array[Vector3] = _puntos.duplicate()
	var edad: Array[float] = []
	for t0 in _tiempos:
		edad.append(_t - t0)
	if _hay_cabeza and (pos.is_empty() or pos[-1].distance_to(_cabeza) > 0.05):
		pos.append(_cabeza)
		edad.append(0.0)
	if pos.size() < 2:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ojo := cam.global_position
	# Cerca de la camara la cinta no puede ser mas ancha que un par de grados:
	# el humo del disparo, a un metro del operador, taparia media pantalla.
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pos.size():
		var a := pos[maxi(i - 1, 0)]
		var b := pos[mini(i + 1, pos.size() - 1)]
		var tangente := (b - a).normalized()
		var lado := tangente.cross(ojo - pos[i]).normalized()
		var k := clampf(edad[i] / vida, 0.0, 1.0)
		var w := minf(lerpf(ancho0, ancho1, sqrt(k)), ojo.distance_to(pos[i]) * 0.03)
		var c := color
		c.a *= pow(1.0 - k, 1.5)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(0, 0))
		_im.surface_add_vertex(pos[i] - lado * w)
		_im.surface_set_color(c)
		_im.surface_set_uv(Vector2(1, 0))
		_im.surface_add_vertex(pos[i] + lado * w)
	_im.surface_end()
