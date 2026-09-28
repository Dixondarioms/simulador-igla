extends Node3D
## El misil en vuelo: sale del tubo a poca velocidad, enciende el motor,
## acelera y se guia solo hacia la fuente de calor que tenia capturada
## (navegacion proporcional). Revienta por espoleta de proximidad al pasar
## cerca de una aeronave, o se autodestruye al acabarse el tiempo.
##
## Si el blanco suelta bengalas y alguna cae dentro del campo del buscador,
## puede irse detras de ella (prob_engano_bengala).

signal fin(misil: Node3D, resultado: String, blanco: Variant)

const Estela := preload("res://scripts/estela.gd")
const Efectos := preload("res://scripts/efectos.gd")

var mundo
var objetivo = null          # la fuente de calor que persigue
var blanco_original = null
var velocidad := Vector3.ZERO
var origen := Vector3.ZERO
var t := 0.0
var perdido := false
var enganado := false
var terminado := false
var distancia_minima := INF

var _p: Dictionary = {}
var _vistas := {}
var _rng := RandomNumberGenerator.new()
var _estela
var _cuerpo: Node3D
var _llama: MeshInstance3D
var _luz: OmniLight3D


func lanzar(m, pos: Vector3, dir: Vector3, obj) -> void:
	mundo = m
	objetivo = obj
	blanco_original = obj
	origen = pos
	_p = Config.valor("misil", {})
	_rng.randomize()
	position = pos + dir * 1.2
	velocidad = dir * _n("velocidad_eyeccion_mps", 28.0)


func _ready() -> void:
	_cuerpo = Node3D.new()
	add_child(_cuerpo)
	var tubo := CylinderMesh.new()
	tubo.top_radius = 0.036
	tubo.bottom_radius = 0.036
	tubo.height = 1.6
	tubo.radial_segments = 8
	var verde := StandardMaterial3D.new()
	verde.albedo_color = Color(0.25, 0.3, 0.22)
	var cuerpo := MeshInstance3D.new()
	cuerpo.mesh = tubo
	cuerpo.material_override = verde
	cuerpo.rotation_degrees.x = 90.0
	_cuerpo.add_child(cuerpo)

	var bola := SphereMesh.new()
	bola.radius = 0.25
	bola.height = 0.5
	var fuego := StandardMaterial3D.new()
	fuego.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fuego.albedo_color = Color(1.0, 0.8, 0.45)
	_llama = MeshInstance3D.new()
	_llama.mesh = bola
	_llama.material_override = fuego
	_llama.position = Vector3(0, 0, 1.0)
	_llama.scale = Vector3(1, 1, 2.5)
	_llama.visible = false
	add_child(_llama)

	_luz = OmniLight3D.new()
	_luz.light_color = Color(1.0, 0.7, 0.4)
	_luz.omni_range = 30.0
	_luz.light_energy = 4.0
	_luz.position = Vector3(0, 0, 1.2)
	_luz.visible = false
	add_child(_luz)

	_estela = Estela.new()
	_estela.vida = 7.0
	_estela.ancho0 = 0.3
	_estela.ancho1 = 5.0
	mundo.add_child.call_deferred(_estela)
	_orientar()


func _physics_process(dt: float) -> void:
	if terminado:
		return
	t += dt
	var te := _n("encendido_s", 0.3)
	var tm := _n("motor_s", 2.0)
	var ts := _n("sustentador_s", 6.0)
	var v0 := _n("velocidad_eyeccion_mps", 28.0)
	var vmax := _n("velocidad_max_mps", 570.0)
	var rapidez: float
	if t < te:
		rapidez = v0
	elif t < te + tm:
		rapidez = lerpf(v0, vmax, ease((t - te) / tm, 0.6))
	elif t < te + ts:
		rapidez = vmax
	else:
		rapidez = maxf(_n("velocidad_min_mps", 220.0), vmax * exp(-(t - te - ts) / _n("decaimiento_s", 25.0)))
	var motor := t >= te and t < te + ts
	_llama.visible = motor
	_luz.visible = motor

	# En la eyeccion no se deja caer: sale a metro y medio del suelo y, con
	# el motor aun apagado, cualquier caida lo mete en tierra. Despues la
	# gravedad actua y el guiado la compensa.
	var acel := Vector3.ZERO
	if t >= te:
		acel.y -= 9.8
		_revisar_bengalas()
		acel += _guiado()

	if _espoleta(dt):
		return

	velocidad += acel * dt
	velocidad = velocidad.normalized() * rapidez
	position += velocidad * dt
	_orientar()
	if (motor or t < te) and (global_position - origen).length() > 8.0:
		_estela.agregar(global_position - velocidad.normalized() * 0.9)

	if position.y <= mundo.terreno.altura(position.x, position.z):
		_terminar("tierra", null)
	elif t >= _n("autodestruccion_s", 16.0):
		_terminar("autodestruccion", null)


## Navegacion proporcional: acelera de costado en proporcion a lo que gira
## la linea de vista, y asi sale al encuentro en vez de ir detras.
func _guiado() -> Vector3:
	if objetivo == null or perdido:
		return Vector3.ZERO
	if not is_instance_valid(objetivo) or objetivo.terminado or objetivo.firma_hacia(global_position) <= 0.01:
		_perder()
		return Vector3.ZERO
	var r: Vector3 = objetivo.global_position - global_position
	# Fuera del campo de su buscador, o tapado por una loma: lo pierde.
	var tapado: bool = r.length() > 100.0 and not mundo.terreno.linea_libre(global_position, objetivo.global_position)
	if rad_to_deg(r.angle_to(velocidad)) > _n("angulo_buscador_deg", 40.0) or tapado:
		_perder()
		return Vector3.ZERO
	var vrel: Vector3 = objetivo.velocidad - velocidad
	var omega := r.cross(vrel) / maxf(r.length_squared(), 1.0)
	var a := omega.cross(velocidad) * _n("navegacion_n", 4.0)
	a += Vector3.UP * 9.8
	var amax := _n("g_max", 18.0) * 9.8
	if a.length() > amax:
		a = a.normalized() * amax
	return a


## La espoleta de proximidad mira todas las aeronaves (tambien las propias)
## y el paso mas cercano dentro del ultimo tramo: a 570 m/s el misil avanza
## casi 10 m por fotograma y un control de punto se lo saltaria.
func _espoleta(dt: float) -> bool:
	if (global_position - origen).length() < _n("distancia_armado_m", 250.0):
		return false
	var radio := _n("radio_espoleta_m", 5.0)
	for b in mundo.blancos:
		if not b.activo or not b.vivo or b.terminado:
			continue
		var p0: Vector3 = global_position - b.global_position
		var d: Vector3 = (velocidad - b.velocidad) * dt
		var k := clampf(-p0.dot(d) / maxf(d.length_squared(), 1e-6), 0.0, 1.0)
		var dist := (p0 + d * k).length()
		if b == blanco_original:
			distancia_minima = minf(distancia_minima, dist)
		if dist <= radio:
			position += velocidad * dt * k
			_terminar("impacto", b)
			return true
	return false


func _revisar_bengalas() -> void:
	if objetivo == null or perdido or not is_instance_valid(objetivo) or objetivo.es_bengala:
		return
	var hacia_blanco: Vector3 = objetivo.global_position - global_position
	for g in mundo.bengalas:
		if not is_instance_valid(g) or g.terminado:
			continue
		var id: int = g.get_instance_id()
		if _vistas.has(id):
			continue
		var hacia: Vector3 = g.global_position - global_position
		if rad_to_deg(hacia.angle_to(hacia_blanco)) > 6.0:
			continue
		_vistas[id] = true
		if _rng.randf() < _n("prob_engano_bengala", 0.35):
			objetivo = g
			enganado = true
			mundo.evaluacion.registrar("misil_enganado", "el misil siguio una bengala")
			return


func _perder() -> void:
	if not perdido:
		perdido = true
		mundo.evaluacion.registrar("misil_perdio_blanco", "")


func _terminar(resultado: String, blanco) -> void:
	terminado = true
	_cuerpo.visible = false
	_llama.visible = false
	_luz.visible = false
	_estela.emitiendo = false
	if resultado != "impacto" and enganado:
		resultado = "enganado"
	Efectos.explosion_aire(mundo, global_position, 1.0 if resultado == "impacto" else 0.7, mundo.viento())
	mundo.destello(global_position)
	mundo.sonar_explosion(global_position)
	if resultado == "impacto" and blanco != null:
		blanco.impactado()
	fin.emit(self, resultado, blanco)
	get_tree().create_timer(1.0).timeout.connect(queue_free)


func _orientar() -> void:
	if velocidad.length() > 0.1:
		basis = Basis.looking_at(velocidad.normalized(), Vector3.UP if absf(velocidad.normalized().y) < 0.99 else Vector3.FORWARD)


func _n(clave: String, defecto: float) -> float:
	return float(_p.get(clave, defecto))
