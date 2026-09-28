extends Node3D
## Un ejercicio: el campo, las aeronaves del escenario, el lanzador y la
## evaluacion. Lo crea principal.gd con preparar() y avisa con `terminado`
## cuando acaba (todas las aeronaves fuera y ningun misil en el aire, tiempo
## maximo, o Esc).

signal terminado(resumen: Dictionary)

const Terreno := preload("res://scripts/terreno.gd")
const Sonidos := preload("res://scripts/sonidos.gd")
const Evaluacion := preload("res://scripts/evaluacion.gd")
const Vista := preload("res://scripts/vista.gd")
const Reticula := preload("res://scripts/reticula.gd")
const Hud := preload("res://scripts/hud.gd")
const Lanzador := preload("res://scripts/lanzador.gd")
const Blanco := preload("res://scripts/blanco.gd")

var escenario: Dictionary = {}
var operador := ""
var tiempo := 0.0
var finalizado := false

var terreno
var sonidos
var evaluacion
var vista
var reticula
var hud
var lanzador
var blancos: Array = []
var bengalas: Array = []
var misiles: Array = []
var destellos: Array = []

var _t_calma := -1.0


func preparar(esc: Dictionary, op: String) -> void:
	escenario = esc
	operador = op


func _ready() -> void:
	_ambiente()
	terreno = Terreno.new(int(escenario.get("semilla", 11)))
	terreno.construir()
	add_child(terreno)
	terreno.poblar_arboles(self)

	sonidos = Sonidos.new()
	add_child(sonidos)
	evaluacion = Evaluacion.new()
	evaluacion.mundo = self
	add_child(evaluacion)

	var capa := CanvasLayer.new()
	add_child(capa)
	reticula = Reticula.new()
	reticula.mundo = self
	capa.add_child(reticula)
	hud = Hud.new()
	hud.mundo = self
	capa.add_child(hud)

	vista = Vista.new()
	add_child(vista)
	vista.iniciar(self)
	lanzador = Lanzador.new()
	add_child(lanzador)
	lanzador.iniciar(self)

	var i := 0
	for d in escenario.get("blancos", []):
		var b := Blanco.new()
		b.configurar(d, self, i)
		add_child(b)
		b.termino.connect(_blanco_termino)
		blancos.append(b)
		i += 1
	evaluacion.registrar("inicio", str(escenario.get("nombre", "")), {"operador": operador})
	if bool(escenario.get("calibrar", false)):
		_calibrar_cuando_haya_imu()


func _physics_process(_dt: float) -> void:
	if finalizado:
		return
	tiempo += _dt
	misiles = misiles.filter(func(m): return is_instance_valid(m) and not m.terminado)
	bengalas = bengalas.filter(func(g): return is_instance_valid(g) and not g.terminado)
	destellos = destellos.filter(func(e): return tiempo - float(e["t"]) < 1.0)
	if bool(escenario.get("calibrar", false)):
		return
	var ocupado: bool = not misiles.is_empty() or blancos.any(func(b): return not b.terminado)
	if ocupado:
		_t_calma = -1.0
	elif _t_calma < 0.0:
		_t_calma = tiempo
	elif tiempo - _t_calma > 3.0:
		terminar(false)
		return
	if tiempo > float(escenario.get("duracion_max_s", 300.0)):
		evaluacion.registrar("tiempo_agotado", "")
		terminar(false)


## La sesion de calibracion espera a que el facsimil mande datos; asi se
## puede entrar antes de enchufarlo.
func _calibrar_cuando_haya_imu() -> void:
	while not Entrada.imu_activa():
		hud.aviso("Calibracion: esperando datos de la IMU del facsimil...", "info", 1.0)
		await get_tree().create_timer(1.0).timeout
		if finalizado:
			return
	vista.empezar_calibracion()
	await vista.calibracion_terminada
	await get_tree().create_timer(2.0).timeout
	terminar(false)


func fuentes_calor() -> Array:
	var f := []
	for b in blancos:
		if b.activo and not b.terminado:
			f.append(b)
	for g in bengalas:
		if is_instance_valid(g) and not g.terminado:
			f.append(g)
	return f


func agregar_misil(m) -> void:
	add_child(m)
	misiles.append(m)
	m.fin.connect(_misil_fin)


func agregar_bengala(g, pos: Vector3, vel: Vector3) -> void:
	g.mundo = self
	g.velocidad = vel
	add_child(g)
	g.global_position = pos
	bengalas.append(g)


func destello(pos: Vector3) -> void:
	destellos.append({"pos": pos, "t": tiempo})


## El estampido llega tarde y mas flojo cuanto mas lejos.
func sonar_explosion(pos: Vector3) -> void:
	var d: float = pos.distance_to(vista.origen())
	sonidos.reproducir("explosion", d / 340.0, -4.0 - d / 400.0)


func terminar(abortado: bool) -> void:
	if finalizado:
		return
	finalizado = true
	sonidos.callar()
	Entrada.enviar_retorno({"tono": 0, "luz": 0, "vib": 0})
	get_tree().paused = false
	var r: Dictionary
	if bool(escenario.get("calibrar", false)):
		r = {"calibracion": true}
	else:
		if abortado:
			evaluacion.registrar("abortado", "")
		r = evaluacion.resumen(abortado)
		r["archivo_resultado"] = evaluacion.guardar(r)
	terminado.emit(r)


func _misil_fin(m, resultado: String, blanco) -> void:
	# Si no queda otro misil detras de la misma aeronave, deja de soltar
	# bengalas y se puede volver a atacar.
	var o = m.blanco_original
	if o != null and is_instance_valid(o) and not o.es_bengala:
		o.amenazado = misiles.any(func(x): return x != m and is_instance_valid(x) and not x.terminado and x.blanco_original == o)
	evaluacion.registrar("misil", resultado, {
		"blanco": blanco.nombre if blanco != null else "",
		"distancia_minima_m": snappedf(m.distancia_minima, 0.1) if m.distancia_minima < INF else null,
		"vuelo_s": snappedf(m.t, 0.1),
	})
	var textos := {"impacto": "Impacto", "autodestruccion": "Autodestruccion: blanco no alcanzado",
			"tierra": "El misil dio en tierra", "enganado": "El misil siguio una bengala"}
	hud.aviso(textos.get(resultado, resultado), "info")


func _blanco_termino(b, motivo: String) -> void:
	evaluacion.registrar(motivo, b.nombre)
	if motivo == "derribado" and b.amigo and not evaluacion.tiene_error("fratricidio", b.nombre):
		evaluacion.error("fratricidio", "Aeronave AMIGA derribada (%s)" % b.nombre, "grave", b.nombre)


## Las teclas del instructor. Las recibe el HUD, que sigue vivo en pausa.
func tecla(codigo: Key) -> bool:
	if finalizado:
		return false
	match codigo:
		KEY_ESCAPE:
			terminar(true)
		KEY_F1:
			hud.alternar()
		KEY_M:
			vista.alternar_modo()
		KEY_C:
			vista.empezar_calibracion()
		KEY_X:
			vista.recentrar()
		KEY_P:
			get_tree().paused = not get_tree().paused
		_:
			return false
	return true


func _ambiente() -> void:
	var nublado := str(escenario.get("clima", "despejado")) == "nublado"
	var cielo_mat := ProceduralSkyMaterial.new()
	var horizonte := Color(0.70, 0.74, 0.78) if nublado else Color(0.66, 0.75, 0.86)
	cielo_mat.sky_top_color = Color(0.45, 0.5, 0.56) if nublado else Color(0.22, 0.42, 0.74)
	cielo_mat.sky_horizon_color = horizonte
	cielo_mat.ground_horizon_color = horizonte
	cielo_mat.ground_bottom_color = Color(0.2, 0.22, 0.18)
	var cielo := Sky.new()
	cielo.sky_material = cielo_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = cielo
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = horizonte
	env.fog_density = 0.00016 if nublado else 0.00008
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var hora := float(escenario.get("hora", 11.0))
	var elev := clampf(sin((hora - 6.0) / 12.0 * PI), 0.05, 1.0) * 65.0
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-elev, 180.0 - (hora - 12.0) * 15.0, 0.0)
	sol.light_energy = lerpf(0.5, 1.15, elev / 65.0) * (0.6 if nublado else 1.0)
	sol.light_color = Color(1.0, 0.82, 0.65).lerp(Color(1.0, 0.98, 0.94), elev / 65.0)
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 400.0
	add_child(sol)
