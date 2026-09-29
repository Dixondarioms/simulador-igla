extends Node3D
## Una aeronave del escenario. Sigue su ruta y le dice al buscador cuanto
## calor muestra segun desde donde se la mire: por la cola (tobera a la vista)
## mucho, de frente poco. Eso obliga al operador a elegir el modo del selector
## y el momento del disparo.
##
## Cada modelo (datos/modelos.json) trae su rendimiento: velocidad, g de
## maniobra, firma infrarroja, bengalas, si tiene alerta de lanzamiento de
## misil y cuanto tarda en reaccionar, altura minima y a que distancia la ve
## el radar. Cuando le disparan, pasado su tiempo de reaccion:
##  - suelta bengalas (si le quedan);
##  - deja la ruta y gira de traves al misil con todas sus g, bajando a ras
##    del suelo: un caza a 9 g le saca el cuerpo al misil mucho mejor que un
##    helicoptero de transporte a 2 g;
##  - si sale con vida, se retira y abandona la zona.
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
var id_modelo := ""
var modelo := ""               # nombre para mostrar ("Mi-24 Hind")
var rol := ""
var bengalas_restantes := 0

# Rendimiento (datos/modelos.json).
var velocidad_max_mps := 80.0
var g_max := 3.0
var alerta_misil := false
var reaccion_s := 2.0
var altura_min_m := 20.0
var radar_m := 12000.0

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
var evadiendo := false       # dejo la ruta: maniobra evasiva o retirada

var _curva := Curve3D.new()
var _recorrido := 0.0
var _t_amenaza := 0.0
var _proxima_bengala := 0.0
var _pares_salva := 0        # pares de bengalas que quedan en la salva actual
var _misil_visto = null      # el misil al que ya se le solto la salva
var _vel_ev := Vector3.ZERO
var _t_ev := 0.0
var _alabeo := 0.0
var _rotores: Array = []     # [nodo, eje en el sistema del padre, rad/s]
var _caida := Vector3.ZERO
var _giro_caida := Vector3.ZERO
var _humo = null
var _cuerpo: Node3D
var _luces: Array = []       # [nodo, fase] de las luces de navegacion
var _motor: AudioStreamPlayer


## d: el blanco del escenario. Si trae "_consola": true, el instructor eligio
## otra aeronave en la consola y manda el rendimiento de esa (velocidad,
## bengalas) aunque el escenario diga otra cosa.
func configurar(d: Dictionary, m, indice: int) -> void:
	mundo = m
	var de_consola := bool(d.get("_consola", false))
	var md := Config.modelo_para(str(d.get("tipo", "helicoptero")), str(d.get("modelo", "")))
	var r: Dictionary = md.get("rendimiento", {})
	id_modelo = str(md.get("_id", ""))
	tipo = str(md.get("clase", d.get("tipo", "helicoptero")))
	modelo = str(md.get("nombre", tipo.capitalize()))
	rol = str(md.get("rol", ""))
	nombre = str(d.get("nombre", "%s %d" % [modelo, indice + 1]))
	amigo = bool(d.get("amigo", false))
	retardo_s = float(d.get("retardo_s", 0.0))
	velocidad_mps = float(r.get("velocidad_mps", 220.0 if tipo == "avion" else 60.0))
	if d.has("velocidad_mps") and not de_consola:
		velocidad_mps = float(d["velocidad_mps"])
	velocidad_max_mps = maxf(float(r.get("velocidad_max_mps", velocidad_mps * 1.2)), velocidad_mps)
	g_max = float(r.get("g_max", 3.0))
	firma_base = float(d.get("firma", r.get("firma", 0.7)))
	aspecto_frente = float(r.get("aspecto_frente", 0.5))
	alerta_misil = bool(r.get("alerta_misil", false))
	reaccion_s = float(r.get("reaccion_s", 2.0))
	altura_min_m = float(r.get("altura_min_m", 20.0))
	radar_m = float(r.get("radar_km", 12.0)) * 1000.0
	bengalas_restantes = int(r.get("bengalas", 0))
	if d.has("bengalas") and not de_consola:
		bengalas_restantes = int(d["bengalas"])
	longitud = float(md.get("longitud_m", 17.0 if tipo == "helicoptero" else 15.0))
	var puntos: Array[Vector3] = []
	for p in d.get("ruta", []):
		var x := float(p[0])
		var z := -float(p[1])
		puntos.append(Vector3(x, m.terreno.altura(x, z) + maxf(float(p[2]), altura_min_m), z))
	for i in puntos.size():
		var antes := puntos[maxi(i - 1, 0)]
		var despues := puntos[mini(i + 1, puntos.size() - 1)]
		var tangente := (despues - antes) * 0.2
		_curva.add_point(puntos[i], -tangente, tangente)
	_curva.bake_interval = 5.0
	visible = false
	_construir_modelo(md)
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
		for r in _rotores:
			(r[0] as Node3D).rotate(r[1], r[2] * dt)
		_parpadear()
		if evadiendo:
			_evadir(dt)
		else:
			_volar(dt)
		_actualizar_motor()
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


## Resumen del rendimiento para la consola.
static func ficha(md: Dictionary) -> String:
	var r: Dictionary = md.get("rendimiento", {})
	var f := float(r.get("firma", 0.7))
	var ir := "IR baja" if f < 0.6 else ("IR media" if f < 0.95 else "IR alta")
	var alerta := "alerta de misil (reacciona en %.1f s)" % float(r.get("reaccion_s", 0)) if bool(r.get("alerta_misil", false)) \
			else "sin alerta de misil (reacciona en %.1f s)" % float(r.get("reaccion_s", 0))
	return "%s, %s. %d m/s (max %d), %.1f g, %s, %d bengalas, %s, radar %d km" % [
		str(md.get("clase", "")), str(md.get("rol", "")), int(r.get("velocidad_mps", 0)),
		int(r.get("velocidad_max_mps", 0)), float(r.get("g_max", 0)), ir, int(r.get("bengalas", 0)),
		alerta, int(r.get("radar_km", 0))]


func impactado() -> void:
	if not vivo:
		return
	vivo = false
	amenazado = false
	motivo = "derribado"
	_detener_motor()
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
	mundo.evaluacion.registrar("aparicion", nombre, {"tipo": tipo, "modelo": modelo, "amigo": amigo})
	_iniciar_motor()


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
	if amenazado:
		_t_amenaza += dt
		if _t_amenaza >= reaccion_s:
			_empezar_evasion()


## Pasado el tiempo de reaccion: deja la ruta y maniobra.
func _empezar_evasion() -> void:
	evadiendo = true
	_vel_ev = velocidad if velocidad.length() > 1.0 else -basis.z * velocidad_mps
	_t_ev = 0.0
	mundo.evaluacion.registrar("evasion", nombre, {"modelo": modelo, "g": g_max,
			"con_alerta": alerta_misil, "bengalas": bengalas_restantes})


func _misil_amenaza():
	for mi in mundo.misiles:
		if is_instance_valid(mi) and not mi.terminado and mi.blanco_original == self:
			return mi
	return null


## Con el misil en el aire: de traves a el (le obliga a girar lo mas
## posible) y hacia el suelo. Sin misil: se retira, alejandose del puesto.
func _evadir(dt: float) -> void:
	_t_ev += dt
	var pos := global_position
	var agl: float = pos.y - mundo.terreno.altura(pos.x, pos.z)
	var v := _vel_ev.length()
	var misil = _misil_amenaza()
	var deseo: Vector3
	if misil != null:
		var los: Vector3 = pos - misil.global_position
		los.y = 0.0
		var lateral := Vector3(-los.z, 0.0, los.x).normalized()
		if lateral.dot(_vel_ev) < 0.0:
			lateral = -lateral
		deseo = lateral
		deseo.y = clampf((altura_min_m + 5.0 - agl) / 150.0, -0.6, 0.25)
		# Una salva de unos pocos pares por cada misil, como un dispensador.
		if misil != _misil_visto:
			_misil_visto = misil
			_pares_salva = int(Config.num("blancos.pares_por_salva", 3))
		_soltar_bengalas()
	else:
		amenazado = false
		var fuera := Vector3(pos.x, 0.0, pos.z).normalized()
		deseo = fuera
		var crucero := altura_min_m * 4.0
		deseo.y = clampf((crucero - agl) / 300.0, -0.3, 0.3)
		if Vector2(pos.x, pos.z).length() > 14000.0 or _t_ev > 120.0:
			_terminar("escapado")
			return
	deseo = deseo.normalized()
	# Giro limitado por las g: w = g * 9.8 / v.
	var w_max := g_max * 9.8 / maxf(v, 10.0)
	var dir := _vel_ev.normalized()
	var ang := dir.angle_to(deseo)
	var nuevo := dir
	if ang > 0.0001:
		nuevo = dir.slerp(deseo, minf(1.0, w_max * dt / ang))
	var giro := nuevo.cross(dir).y   # signo del giro horizontal
	v = move_toward(v, velocidad_max_mps, 8.0 * dt)
	_vel_ev = nuevo * v
	var antes := position
	position += _vel_ev * dt
	var suelo: float = mundo.terreno.altura(position.x, position.z) + altura_min_m * 0.6
	if position.y < suelo:
		position.y = suelo
		_vel_ev.y = maxf(_vel_ev.y, 0.0)
	velocidad = (position - antes) / dt
	# Alabeo en el giro: un caza se pone casi de canto, un helicoptero poco.
	var tasa := minf(ang, w_max * dt) / dt
	var alabeo_max := deg_to_rad(80.0 if tipo == "avion" else 35.0)
	var objetivo := clampf(atan(tasa * v / 9.8), 0.0, alabeo_max) * signf(giro)
	_alabeo = lerpf(_alabeo, objetivo, minf(1.0, dt * 3.0))
	if _vel_ev.length() > 1.0:
		var arriba := Vector3.UP if absf(nuevo.y) < 0.98 else Vector3.FORWARD
		basis = Basis.looking_at(nuevo, arriba) * Basis(Vector3.FORWARD, _alabeo)


func _soltar_bengalas() -> void:
	if bengalas_restantes <= 0 or _pares_salva <= 0 or mundo.tiempo < _proxima_bengala:
		return
	_pares_salva -= 1
	_proxima_bengala = mundo.tiempo + Config.num("blancos.intervalo_bengalas_s", 0.6)
	for lado in [-1.0, 1.0]:
		if bengalas_restantes <= 0:
			break
		bengalas_restantes -= 1
		var v: Vector3 = velocidad * 0.6 + global_transform.basis.x * lado * 25.0 + Vector3.DOWN * 10.0
		mundo.agregar_bengala(Bengala.new(), global_position + Vector3.DOWN * 1.5, v)
	mundo.evaluacion.registrar("bengalas", nombre, {"quedan": bengalas_restantes})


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
	_detener_motor()
	termino.emit(self, por)


## Motor o rotor en vuelo: un sonido en loop cuyo volumen baja con la
## distancia al operador (sin retardo: no es un evento puntual como la
## explosion, esta siempre sonando mientras vuela).
func _iniciar_motor() -> void:
	_motor = AudioStreamPlayer.new()
	_motor.stream = mundo.sonidos.stream("motor_avion" if tipo == "avion" else "motor_helicoptero")
	_motor.volume_db = -60.0
	add_child(_motor)
	_motor.play()


func _actualizar_motor() -> void:
	if _motor == null:
		return
	var d := global_position.distance_to(mundo.vista.origen())
	var referencia := 300.0 if tipo == "avion" else 150.0
	var db := -20.0 * log(maxf(d, referencia) / referencia) / log(10.0) - 8.0
	_motor.volume_db = clampf(db, -60.0, -2.0)


func _detener_motor() -> void:
	if _motor != null and is_instance_valid(_motor):
		_motor.stop()
		_motor.queue_free()
	_motor = null


func _punto(s: float) -> Vector3:
	var p := _curva.sample_baked(s, true)
	p.y = maxf(p.y, mundo.terreno.altura(p.x, p.z) + altura_min_m)
	return p


# --------------------------------------------------------------- modelo ---
# El modelo descargado (datos/modelos.json) mirando a -Z y a su largo real;
# si el archivo no esta, uno hecho con piezas simples: a 2 km lo que importa
# es la silueta.

func _construir_modelo(md: Dictionary) -> void:
	var cuerpo: Node3D = null
	var archivo := str(md.get("archivo", ""))
	if archivo != "":
		cuerpo = Modelos.aeronave(archivo, float(md.get("giro_deg", 0.0)), longitud,
				md.get("excluir", []), md.get("rotores", []))
		if cuerpo != null:
			envergadura = float(cuerpo.get_meta("envergadura", longitud * 0.7))
			for r in cuerpo.get_meta("rotores", []):
				_rotores.append(r)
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
