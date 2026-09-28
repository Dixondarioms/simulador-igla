extends Node3D
## Una aeronave del escenario. Sigue su ruta y le dice al buscador cuanto
## calor muestra segun desde donde se la mire: por la cola (tobera a la vista)
## mucho, de frente poco. Eso obliga al operador a elegir el modo del selector
## y el momento del disparo.
##
## La ruta del escenario va en metros: [este, norte, altura sobre el suelo].
## El puesto de tiro esta en el origen mirando al norte (-Z en Godot).

signal termino(blanco: Node3D, motivo: String)

const Estela := preload("res://scripts/estela.gd")
const Bengala := preload("res://scripts/bengala.gd")
const Efectos := preload("res://scripts/efectos.gd")
const Modelos := preload("res://scripts/modelos.gd")

var mundo
var nombre := ""
var tipo := "helicoptero"
var amigo := false
var velocidad_mps := 60.0
var retardo_s := 0.0
var firma_base := 0.7
var aspecto_frente := 0.5
var longitud := 17.0
var envergadura := 12.0
var modelo := ""               # id en datos/modelos.json ("" = hecho con piezas)
var bengalas_restantes := 0

var velocidad := Vector3.ZERO
var activo := false          # ya aparecio
var vivo := true             # no lo han derribado
var terminado := false       # ya no cuenta: escapo o cayo a tierra
var motivo := ""
var t_aparicion := -1.0
var t_deteccion := -1.0
var interrogado := false
var respuesta_iff := ""
var es_bengala := false
var amenazado := false       # hay un misil en camino

var _curva := Curve3D.new()
var _recorrido := 0.0
var _t_amenaza := 0.0
var _proxima_bengala := 0.0
var _rotores: Array = []     # [nodo, eje, rad/s]
var _caida := Vector3.ZERO
var _giro_caida := Vector3.ZERO
var _humo = null
var _cuerpo: Node3D
var _luces: Array = []       # [nodo, fase] de las luces de navegacion


func configurar(d: Dictionary, m, indice: int) -> void:
	mundo = m
	tipo = str(d.get("tipo", "helicoptero"))
	nombre = str(d.get("nombre", "%s %d" % [tipo.capitalize(), indice + 1]))
	amigo = bool(d.get("amigo", false))
	velocidad_mps = float(d.get("velocidad_mps", 220.0 if tipo == "avion" else 60.0))
	retardo_s = float(d.get("retardo_s", 0.0))
	firma_base = float(d.get("firma", Config.valor("blancos.firma." + tipo, 0.7)))
	aspecto_frente = Config.num("blancos.aspecto_frente." + tipo, 0.5)
	longitud = Config.num("blancos.longitud_m." + tipo, 17.0)
	bengalas_restantes = int(d.get("bengalas", 0))
	var puntos: Array[Vector3] = []
	for p in d.get("ruta", []):
		var x := float(p[0])
		var z := -float(p[1])
		puntos.append(Vector3(x, m.terreno.altura(x, z) + float(p[2]), z))
	for i in puntos.size():
		var antes := puntos[maxi(i - 1, 0)]
		var despues := puntos[mini(i + 1, puntos.size() - 1)]
		var tangente := (despues - antes) * 0.2
		_curva.add_point(puntos[i], -tangente, tangente)
	_curva.bake_interval = 5.0
	visible = false
	_construir_modelo(str(d.get("modelo", "")))
	_luces_navegacion()
	if not puntos.is_empty():
		position = puntos[0]


func _physics_process(dt: float) -> void:
	if terminado:
		return
	if not activo:
		if mundo.tiempo >= retardo_s:
			_aparecer()
		return
	if vivo:
		_volar(dt)
	else:
		_caer(dt)


## Cuanto calor ve el buscador desde `punto`.
func firma_hacia(punto: Vector3) -> float:
	if not activo or terminado:
		return 0.0
	var hacia := (punto - global_position).normalized()
	var cola := global_transform.basis.z.dot(hacia)   # +1: se le ve la tobera
	var k := lerpf(aspecto_frente, 1.0, (cola + 1.0) * 0.5)
	if not vivo:
		k *= 0.8
	return firma_base * k


## 0 = viene de frente hacia el tirador, 180 = se aleja de cola.
func aspecto_deg(punto: Vector3) -> float:
	var hacia := (punto - global_position).normalized()
	return rad_to_deg((-global_transform.basis.z).angle_to(hacia))


func impactado() -> void:
	if not vivo:
		return
	vivo = false
	amenazado = false
	motivo = "derribado"
	_caida = velocidad
	_giro_caida = Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1))
	_humo = Estela.new()
	_humo.color = Color(0.08, 0.08, 0.08, 0.85)
	_humo.vida = 14.0
	_humo.ancho0 = 3.0
	_humo.ancho1 = 22.0
	mundo.add_child.call_deferred(_humo)
	var k := longitud / 17.0
	Efectos.fuego_adherido(self, k)
	Efectos.restos(mundo, global_position, velocidad, 12, mundo.terreno.altura)
	termino.emit(self, "derribado")


func _aparecer() -> void:
	activo = true
	visible = true
	t_aparicion = mundo.tiempo
	var adelante := _punto(minf(30.0, _curva.get_baked_length()))
	if adelante.distance_to(position) > 0.1:
		basis = Basis.looking_at((adelante - position).normalized(), Vector3.UP)
	mundo.evaluacion.registrar("aparicion", nombre, {"tipo": tipo, "amigo": amigo})


func _volar(dt: float) -> void:
	var largo := _curva.get_baked_length()
	_recorrido += velocidad_mps * dt
	if _recorrido >= largo:
		_terminar("escapado")
		return
	var antes := position
	var pos := _punto(_recorrido)
	var adelante := _punto(minf(_recorrido + 40.0, largo))
	position = pos
	velocidad = (pos - antes) / dt
	var dir := adelante - pos
	if dir.length() > 0.5:
		var nueva := Basis.looking_at(dir.normalized(), Vector3.UP)
		basis = basis.orthonormalized().slerp(nueva, minf(1.0, dt * 3.0))
	for r in _rotores:
		(r[0] as Node3D).rotate_object_local(r[1], r[2] * dt)
	_parpadear()
	if amenazado and bengalas_restantes > 0:
		_t_amenaza += dt
		if _t_amenaza >= Config.num("blancos.reaccion_bengalas_s", 1.5) and mundo.tiempo >= _proxima_bengala:
			_proxima_bengala = mundo.tiempo + Config.num("blancos.intervalo_bengalas_s", 0.6)
			for lado in [-1.0, 1.0]:
				if bengalas_restantes <= 0:
					break
				bengalas_restantes -= 1
				var v: Vector3 = velocidad * 0.6 + global_transform.basis.x * lado * 25.0 + Vector3.DOWN * 10.0
				mundo.agregar_bengala(Bengala.new(), global_position + Vector3.DOWN * 1.5, v)
			if bengalas_restantes <= 0 or _t_amenaza > 1.0:
				mundo.evaluacion.registrar("bengalas", nombre)


func _caer(dt: float) -> void:
	_caida.y -= 9.8 * dt
	_caida *= 1.0 - 0.3 * dt
	position += _caida * dt
	if _giro_caida.length() > 0.01:
		rotate(_giro_caida.normalized(), _giro_caida.length() * dt)
	if _humo != null and is_instance_valid(_humo):
		_humo.agregar(global_position)
	if position.y <= mundo.terreno.altura(position.x, position.z):
		position.y = mundo.terreno.altura(position.x, position.z)
		Efectos.explosion_tierra(mundo, global_position, longitud / 15.0)
		mundo.sonar_explosion(global_position)
		if _humo != null and is_instance_valid(_humo):
			_humo.emitiendo = false
		terminado = true
		_cuerpo.visible = false
		for n in get_children():
			if n is GPUParticles3D:
				(n as GPUParticles3D).emitting = false
			elif n is OmniLight3D:
				n.queue_free()
		for l in _luces:
			(l[0] as Node3D).visible = false


func _terminar(por: String) -> void:
	terminado = true
	visible = false
	motivo = por
	termino.emit(self, por)


func _punto(s: float) -> Vector3:
	var p := _curva.sample_baked(s, true)
	p.y = maxf(p.y, mundo.terreno.altura(p.x, p.z) + Config.num("blancos.altura_minima_m", 20.0))
	return p


# --------------------------------------------------------------- modelo ---
# Si hay un modelos/<tipo>.glb se usa ese (mirando a -Z, en metros). Si no,
# se arma uno con piezas simples: a 2 km lo que importa es la silueta.

func _construir_modelo(pedido: String) -> void:
	var cuerpo: Node3D = null
	var m := Config.modelo_para(tipo, pedido)
	if not m.is_empty():
		cuerpo = Modelos.aeronave(str(m["archivo"]), float(m.get("giro_deg", 0.0)), float(m.get("longitud_m", longitud)))
		if cuerpo != null:
			longitud = float(m.get("longitud_m", longitud))
			envergadura = float(cuerpo.get_meta("envergadura", longitud * 0.7))
			modelo = str(m.get("nombre", pedido))
	if cuerpo == null:
		cuerpo = _avion() if tipo == "avion" else _helicoptero()
		envergadura = 13.0 if tipo == "avion" else 15.0
	_cuerpo = cuerpo
	add_child(cuerpo)


## Luz roja en la punta del ala izquierda, verde en la derecha y un destello
## blanco en la cola. De dia no se ven; de noche es lo unico que se ve (la
## reticula las dibuja como puntos cuando estan lejos).
func _luces_navegacion() -> void:
	var puntos := [
		[Vector3(-envergadura * 0.5, 0.0, 0.0), Color(1.0, 0.1, 0.1), 0.0, false],
		[Vector3(envergadura * 0.5, 0.0, 0.0), Color(0.1, 1.0, 0.2), 0.0, false],
		[Vector3(0.0, 1.0, longitud * 0.5), Color(1.0, 1.0, 1.0), randf(), true],
	]
	var esfera := SphereMesh.new()
	esfera.radius = 0.35
	esfera.height = 0.7
	for p in puntos:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = p[1]
		var mi := MeshInstance3D.new()
		mi.mesh = esfera
		mi.material_override = mat
		mi.position = p[0]
		mi.set_meta("color", p[1])
		mi.set_meta("destello", p[3])
		add_child(mi)
		_luces.append([mi, p[2]])


func _parpadear() -> void:
	for l in _luces:
		var mi := l[0] as MeshInstance3D
		if mi.get_meta("destello"):
			mi.visible = fmod(mundo.tiempo + float(l[1]), 1.2) < 0.08


## Las luces que se ven desde lejos, para dibujarlas en la reticula de noche.
func luces_visibles() -> Array:
	var r := []
	if not vivo or terminado:
		return r
	for l in _luces:
		var mi := l[0] as MeshInstance3D
		if mi.visible:
			r.append([mi.global_position, mi.get_meta("color")])
	return r


func _material(c: Color, brillo: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	if brillo:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 3.0
	return m


func _pieza(padre: Node3D, malla: Mesh, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	padre.add_child(mi)
	return mi


func _caja(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _cilindro(r_arriba: float, r_abajo: float, alto: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_arriba
	c.bottom_radius = r_abajo
	c.height = alto
	c.radial_segments = 12
	c.rings = 1
	return c


func _avion() -> Node3D:
	var n := Node3D.new()
	var gris := _material(Color(0.42, 0.45, 0.46))
	var vidrio := _material(Color(0.08, 0.1, 0.12))
	_pieza(n, _cilindro(0.7, 0.9, 15.0), Vector3(0, 0, 0), Vector3(90, 0, 0), gris)
	_pieza(n, _cilindro(0.9, 0.0, 3.0), Vector3(0, 0, -9.0), Vector3(90, 0, 0), gris)
	_pieza(n, _caja(13.0, 0.3, 3.5), Vector3(0, -0.2, 1.0), Vector3.ZERO, gris)
	_pieza(n, _caja(5.5, 0.2, 1.8), Vector3(0, 0.3, 6.8), Vector3.ZERO, gris)
	_pieza(n, _caja(0.2, 3.2, 2.2), Vector3(0, 1.8, 6.5), Vector3.ZERO, gris)
	var cabina := SphereMesh.new()
	cabina.radius = 0.6
	cabina.height = 1.2
	var c := _pieza(n, cabina, Vector3(0, 0.75, -5.0), Vector3.ZERO, vidrio)
	c.scale = Vector3(1.0, 0.8, 2.2)
	var tobera := SphereMesh.new()
	tobera.radius = 0.55
	tobera.height = 1.1
	_pieza(n, tobera, Vector3(0, 0, 7.6), Vector3.ZERO, _material(Color(1.0, 0.5, 0.2), true))
	return n


func _helicoptero() -> Node3D:
	var n := Node3D.new()
	var oliva := _material(Color(0.33, 0.36, 0.28))
	var oscuro := _material(Color(0.1, 0.1, 0.1))
	var cuerpo := CapsuleMesh.new()
	cuerpo.radius = 1.3
	cuerpo.height = 7.0
	_pieza(n, cuerpo, Vector3.ZERO, Vector3(90, 0, 0), oliva)
	_pieza(n, _cilindro(0.2, 0.45, 8.0), Vector3(0, 0.5, 6.5), Vector3(90, 0, 0), oliva)
	_pieza(n, _caja(0.15, 2.2, 1.2), Vector3(0, 1.5, 10.2), Vector3.ZERO, oliva)
	_pieza(n, _caja(4.0, 0.15, 1.0), Vector3(0, -0.3, 0.5), Vector3.ZERO, oliva)
	_pieza(n, _cilindro(0.15, 0.15, 0.8), Vector3(0, 1.5, 0), Vector3.ZERO, oscuro)
	var rotor := Node3D.new()
	rotor.position = Vector3(0, 1.95, 0)
	n.add_child(rotor)
	_pieza(rotor, _caja(0.5, 0.06, 15.0), Vector3.ZERO, Vector3.ZERO, oscuro)
	_pieza(rotor, _caja(15.0, 0.06, 0.5), Vector3.ZERO, Vector3.ZERO, oscuro)
	_rotores.append([rotor, Vector3.UP, 28.0])
	var cola := Node3D.new()
	cola.position = Vector3(0.35, 1.3, 10.3)
	n.add_child(cola)
	_pieza(cola, _caja(0.05, 2.6, 0.25), Vector3.ZERO, Vector3.ZERO, oscuro)
	_rotores.append([cola, Vector3.RIGHT, 60.0])
	return n
