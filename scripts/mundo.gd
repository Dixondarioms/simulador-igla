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
const Cielo := preload("res://scripts/cielo.gd")
const Ambiente := preload("res://scripts/ambiente.gd")
const Vegetacion := preload("res://scripts/vegetacion.gd")

var escenario: Dictionary = {}
var operador := ""
## Lo que el instructor elige en la consola y pisa al escenario:
## {"clima", "hora", "ambiente", "panorama"}.
var opciones: Dictionary = {}
var tiempo := 0.0
var finalizado := false
## Vista previa del menu: se ve el escenario en la proyeccion (cielo, hora,
## ambiente, aeronaves volando) sin lanzador ni evaluacion, y la camara
## recorre sola el sector.
var vista_previa := false

var terreno
var cielo
var ambiente = null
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


func preparar(esc: Dictionary, op: String, opc: Dictionary = {}) -> void:
	escenario = esc
	operador = op
	opciones = opc
	vista_previa = bool(opc.get("_vista_previa", false))


func _ready() -> void:
	cielo = Cielo.new()
	add_child(cielo)
	var hora_esc: Variant = escenario.get("hora", 12.0)
	var hora := str(opciones.get("hora", ""))
	if hora == "":
		hora = str(hora_esc) if hora_esc is String else Cielo.hora_de_numero(float(hora_esc))
	var clima := str(opciones.get("clima", escenario.get("clima", "despejado")))
	cielo.construir(self, clima, hora, str(opciones.get("panorama", "")))

	terreno = Terreno.new(int(escenario.get("semilla", 11)))
	var id_amb := str(opciones.get("ambiente", escenario.get("ambiente", "campo")))
	var datos_amb: Dictionary = Config.ambientes.get(id_amb, {})
	if str(datos_amb.get("archivo", "")) != "":
		var t0 := Time.get_ticks_msec()
		var a := Ambiente.new()
		if a.construir(datos_amb):
			ambiente = a
			add_child(a)
			terreno.ambiente = a
			terreno.radio_llano = maxf(300.0, a.radio + 150.0)
			print("ambiente %s: %.0f x %.0f m, operador a %.0f m, cargado en %d ms" % [id_amb,
					a.rect.size.x, a.rect.size.y, a.altura_puesto, Time.get_ticks_msec() - t0])
		else:
			a.free()
	terreno.construir()
	add_child(terreno)
	# Arboles, arbustos y pasto de los ambientes descargados; si no estan,
	# conos.
	var t_veg := Time.get_ticks_msec()
	var veg := Vegetacion.new()
	add_child(veg)
	if veg.poblar(terreno, int(escenario.get("semilla", 11)) + 3):
		print("vegetacion: %d bloques en %d ms" % [veg.get_child_count(), Time.get_ticks_msec() - t_veg])
	else:
		veg.queue_free()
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

	# La aeronave que eligio el instructor en la consola pisa la del escenario
	# (y trae su propio rendimiento).
	var elegidas: Dictionary = opciones.get("aeronaves", {})
	var i := 0
	for d in escenario.get("blancos", []):
		var dd: Dictionary = (d as Dictionary).duplicate()
		var id := str(elegidas.get(str(i), ""))
		if id != "":
			dd["modelo"] = id
			dd["_consola"] = true
		var b := Blanco.new()
		b.configurar(dd, self, i)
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
	if bool(escenario.get("calibrar", false)) or vista_previa:
		return
	var ocupado: bool = not misiles.is_empty() or blancos.any(func(b): return not b.terminado)
	if ocupado:
		_t_calma = -1.0
	elif _t_calma < 0.0:
		_t_calma = tiempo
	elif tiempo - _t_calma > 6.0:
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
	sonidos.explosion(pos.distance_to(vista.origen()))


## Hacia donde se lleva el viento el humo (m/s).
func viento() -> Vector3:
	return Vector3(3.0, 0.0, 1.2)


func descripcion_condiciones() -> String:
	var t: String = cielo.descripcion()
	if ambiente != null:
		t += " - " + str(ambiente.nombre)
	return t


func terminar(abortado: bool) -> void:
	if finalizado:
		return
	finalizado = true
	sonidos.callar()
	Entrada.enviar_retorno({"tono": 0, "luz": 0, "vib": 0})
	get_tree().paused = false
	var r: Dictionary
	if vista_previa:
		r = {"vista_previa": true}
	elif bool(escenario.get("calibrar", false)):
		r = {"calibracion": true}
	else:
		if abortado:
			evaluacion.registrar("abortado", "")
		r = evaluacion.resumen(abortado)
		r["condiciones"] = descripcion_condiciones()
		r["opciones"] = opciones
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
