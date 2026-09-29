extends Node
## El lanzador en manos del operador: la secuencia que se entrena.
##
##   1. Retirar la tapa del tubo.
##   2. Activar la fuente (BCU): da energia al buscador durante vida_s y
##      tarda preparacion_s en estar lista. Si se agota sin disparar, hay
##      que cambiarla (y cuenta como error).
##   3. Detectar el blanco a la vista y encararlo.
##   4. Interrogar con el IFF: amigo responde con tres pitidos; sin respuesta,
##      un tono grave.
##   5. Gatillo a la primera etapa: se enciende el buscador. Si capta el
##      blanco suena el tono de captura (y la luz).
##   6. Gatillo a fondo (segunda etapa): con captura, sale el misil; sin
##      captura el disparo se bloquea (y cuenta como error).
##
## Cada paso y cada error van a la evaluacion con su tiempo.

const Buscador := preload("res://scripts/buscador.gd")
const Misil := preload("res://scripts/misil.gd")

var mundo
var buscador := Buscador.new()
var tubo_cargado := true
var tapa_abierta := false
var bcu_activa := false
var bcu_lista := false
var bcu_restante := 0.0
var bcus_usadas := 0
var misiles_restantes := 1
var lanzados := 0
var ultimo_iff := {}

var _iff_ocupado := false
var _t_recarga := -1.0


func iniciar(m) -> void:
	mundo = m
	buscador.terreno = m.terreno
	misiles_restantes = int(m.escenario.get("misiles", 1))
	tubo_cargado = misiles_restantes > 0
	buscador.modo_encuentro = Entrada.apretado("modo")
	_tubo_nuevo()
	Entrada.boton.connect(_boton)


func _exit_tree() -> void:
	if Entrada.boton.is_connected(_boton):
		Entrada.boton.disconnect(_boton)
	Entrada.enviar_retorno({"tono": 0, "luz": 0, "vib": 0})


func _physics_process(dt: float) -> void:
	if mundo == null or mundo.finalizado:
		return
	if bcu_activa:
		bcu_restante -= dt
		if not bcu_lista and Config.num("bcu.vida_s", 45.0) - bcu_restante >= Config.num("bcu.preparacion_s", 5.0):
			bcu_lista = true
			_registrar("bcu_lista", "")
			mundo.sonidos.reproducir("listo")
		if bcu_restante <= 0.0:
			bcu_activa = false
			bcu_lista = false
			bcu_restante = 0.0
			mundo.sonidos.reproducir("agotada")
			mundo.evaluacion.error("bcu_agotada", "La fuente se agoto sin disparar: hay que cambiarla", "media")

	# El buscador esta encendido mientras el gatillo este en la primera
	# etapa y el lanzador preparado. Apretar antes de que la fuente este
	# lista no es error: se enciende en cuanto lo este.
	var debe: bool = Entrada.apretado("g1") and tubo_cargado and tapa_abierta and bcu_lista \
			and not mundo.vista.calibrando
	if debe and not buscador.activo:
		buscador.encender()
		_registrar("buscador", "encendido")
	elif not debe and buscador.activo:
		buscador.apagar()
		_registrar("buscador", "apagado")

	if buscador.activo:
		var origen: Vector3 = mundo.vista.origen()
		var ev: String = buscador.actualizar(dt, origen, mundo.vista.direccion(), mundo.fuentes_calor())
		if ev == "captura":
			var c = buscador.capturado
			var datos := {"distancia_m": roundf(origen.distance_to(c.global_position))}
			if not c.es_bengala:
				datos["aspecto_deg"] = roundf(c.aspecto_deg(origen))
			_registrar("captura", c.nombre, datos)
		elif ev == "perdida":
			_registrar("captura_perdida", "")

	if _t_recarga >= 0.0 and mundo.tiempo >= _t_recarga:
		_recargar()
	_tonos()


func _boton(nombre: String, v: bool) -> void:
	if mundo == null or mundo.finalizado or mundo.vista.calibrando or mundo.vista_previa:
		return
	match nombre:
		"tapa":
			_tapa(v)
		"bcu":
			if v:
				_activar_bcu()
		"iff":
			if v:
				_interrogar()
		"g1":
			if v:
				_revisar_gatillo()
		"g2":
			if v:
				_gatillo_a_fondo()
		"modo":
			buscador.modo_encuentro = v
			_registrar("modo", "encuentro" if v else "persecucion")


func _tapa(abierta: bool) -> void:
	if not tubo_cargado:
		return
	if abierta and not tapa_abierta:
		tapa_abierta = true
		_registrar("tapa", "retirada")
		mundo.sonidos.reproducir("clic")
	elif not abierta and tapa_abierta:
		tapa_abierta = false
		_registrar("tapa", "colocada")


func _activar_bcu() -> void:
	if bcu_activa:
		return
	if not tubo_cargado:
		mundo.evaluacion.error("orden", "Fuente activada sin tubo cargado", "leve")
		mundo.sonidos.reproducir("error")
		return
	if bcus_usadas >= int(Config.num("bcu.por_ejercicio", 4)):
		mundo.evaluacion.error("sin_bcu", "No quedan fuentes de repuesto", "media")
		mundo.sonidos.reproducir("error")
		return
	bcus_usadas += 1
	bcu_activa = true
	bcu_lista = false
	bcu_restante = Config.num("bcu.vida_s", 45.0)
	_registrar("bcu", "activada (%d)" % bcus_usadas)
	mundo.sonidos.reproducir("bcu")
	if not tapa_abierta:
		mundo.evaluacion.error("orden", "Fuente activada con la tapa puesta: se gasta bateria", "leve")


## Apretar el gatillo con el lanzador sin preparar: no pasa nada en el
## arma, pero el instructor lo quiere saber.
func _revisar_gatillo() -> void:
	var falta := PackedStringArray()
	if not tubo_cargado:
		falta.append("sin tubo cargado")
	elif not tapa_abierta:
		falta.append("tapa puesta")
	if not bcu_activa:
		falta.append("fuente sin activar")
	if not falta.is_empty():
		mundo.evaluacion.error("orden", "Gatillo sin preparar el lanzador: " + ", ".join(falta), "leve")
		mundo.sonidos.reproducir("error")


func _gatillo_a_fondo() -> void:
	if not Entrada.apretado("g1") or not buscador.activo:
		return
	var c = buscador.capturado
	if c == null or not is_instance_valid(c):
		mundo.evaluacion.error("sin_captura", "Disparo sin captura: el lanzamiento se bloquea", "media")
		mundo.sonidos.reproducir("error")
		return
	_lanzar(c)


func _lanzar(obj) -> void:
	var origen: Vector3 = mundo.vista.origen()
	var dir: Vector3 = mundo.vista.direccion()
	var d: float = origen.distance_to(obj.global_position)
	var datos := {"distancia_m": roundf(d), "modo": "encuentro" if buscador.modo_encuentro else "persecucion"}
	if not obj.es_bengala:
		datos["aspecto_deg"] = roundf(obj.aspecto_deg(origen))
	_registrar("lanzamiento", obj.nombre, datos)
	if not obj.es_bengala:
		if obj.amigo:
			mundo.evaluacion.error("fratricidio", "Disparo contra aeronave AMIGA (%s)" % obj.nombre, "grave", obj.nombre)
		elif not obj.interrogado and Config.si("evaluacion.exigir_iff", true):
			mundo.evaluacion.error("sin_iff", "Disparo sin interrogar con el IFF", "media", obj.nombre)
		obj.amenazado = true
	if d > Config.num("alcance.max_m", 5200.0):
		mundo.evaluacion.error("fuera_alcance", "Disparo fuera de alcance (%.1f km)" % (d / 1000.0), "media")
	elif d < Config.num("alcance.min_m", 500.0):
		mundo.evaluacion.error("demasiado_cerca", "Disparo demasiado cerca (%d m)" % int(d), "media")

	# Sobreelevacion: el misil sale un poco por encima de la linea de mira,
	# como indican las marcas de la mira real, para no caer en la eyeccion
	# ni rozar una loma cercana. El guiado lo corrige despues.
	var elev := deg_to_rad(Config.num("misil.sobreelevacion_deg", 2.0))
	var eje := dir.cross(Vector3.UP).normalized()
	var salida := dir.rotated(eje, -elev) if eje.length() > 0.5 else dir
	if salida.y < dir.y:
		salida = dir.rotated(eje, elev)
	var m := Misil.new()
	m.lanzar(mundo, origen + dir * 0.5 + Vector3(0, -0.15, 0), salida, obj)
	mundo.agregar_misil(m)
	lanzados += 1
	misiles_restantes -= 1
	tubo_cargado = false
	tapa_abierta = false
	bcu_activa = false
	bcu_lista = false
	buscador.apagar()
	mundo.sonidos.reproducir("lanzamiento")
	mundo.vista.sacudir()
	if misiles_restantes > 0:
		_t_recarga = mundo.tiempo + Config.num("recarga_s", 8.0)


func _recargar() -> void:
	_t_recarga = -1.0
	tubo_cargado = true
	_tubo_nuevo()
	_registrar("recarga", "tubo nuevo")


## Un tubo nuevo viene con la tapa puesta. Si el interruptor del facsimil
## ya esta en "retirada" hay que ponerla y quitarla otra vez.
func _tubo_nuevo() -> void:
	tapa_abierta = false
	Entrada.reiniciar_tecla("tapa")
	if not tubo_cargado:
		return
	if Entrada.apretado("tapa"):
		mundo.hud.aviso("Tubo nuevo: coloque la tapa y vuelva a retirarla", "info")
	elif lanzados > 0:
		mundo.hud.aviso("Tubo nuevo: retire la tapa y active una fuente", "info")


func _interrogar() -> void:
	if _iff_ocupado:
		return
	_iff_ocupado = true
	var origen: Vector3 = mundo.vista.origen()
	var dir: Vector3 = mundo.vista.direccion()
	var cono := deg_to_rad(Config.num("iff.cono_deg", 4.0))
	var alcance := Config.num("iff.alcance_m", 8000.0)
	var elegido = null
	var mejor := cono
	for b in mundo.blancos:
		if not b.activo or b.terminado or not b.vivo:
			continue
		var v: Vector3 = b.global_position - origen
		if v.length() > alcance:
			continue
		var ang := v.angle_to(dir)
		if ang <= mejor:
			mejor = ang
			elegido = b
	mundo.sonidos.reproducir("iff_interroga")
	_registrar("iff", "interrogacion", {"blanco": elegido.nombre if elegido != null else ""})
	await get_tree().create_timer(Config.num("iff.respuesta_s", 1.2), false).timeout
	_iff_ocupado = false
	if mundo == null or mundo.finalizado:
		return
	var respuesta := "sin_respuesta"
	var nombre := ""
	if elegido != null and is_instance_valid(elegido):
		nombre = elegido.nombre
		if elegido.amigo:
			respuesta = "amigo"
		elegido.interrogado = true
		elegido.respuesta_iff = respuesta
	ultimo_iff = {"blanco": elegido, "respuesta": respuesta, "t": mundo.tiempo}
	mundo.sonidos.reproducir("iff_amigo" if respuesta == "amigo" else "iff_sin")
	_registrar("iff_respuesta", respuesta, {"blanco": nombre})


## Lo que suena en el auricular (y lo que se manda al zumbador y a la luz
## del facsimil).
func _tonos() -> void:
	var s = mundo.sonidos
	var tono := false
	if buscador.activo and buscador.capturado != null:
		s.frecuencia = 1250.0
		s.volumen = 0.35
		s.pulsos = 0.0
		s.ruido = 0.02
		tono = true
	elif buscador.activo and buscador.senal > 0.5:
		s.frecuencia = 600.0 + 300.0 * minf(buscador.senal, 1.5)
		s.volumen = 0.25 * clampf(buscador.senal, 0.0, 1.0)
		s.pulsos = 6.0
		s.ruido = 0.03
		tono = true
	elif buscador.activo:
		s.volumen = 0.0
		s.ruido = 0.03
	elif bcu_activa and not bcu_lista:
		var k := (Config.num("bcu.vida_s", 45.0) - bcu_restante) / maxf(Config.num("bcu.preparacion_s", 5.0), 0.1)
		s.frecuencia = lerpf(150.0, 420.0, clampf(k, 0.0, 1.0))
		s.volumen = 0.05
		s.pulsos = 0.0
		s.ruido = 0.01
	else:
		s.volumen = 0.0
		s.ruido = 0.0
	Entrada.enviar_retorno({"tono": int(tono), "luz": int(buscador.capturado != null), "vib": 0})


func estado_texto() -> String:
	var partes := PackedStringArray()
	partes.append("tubo " + ("cargado" if tubo_cargado else ("recargando" if _t_recarga >= 0.0 else "vacio")))
	partes.append("tapa " + ("retirada" if tapa_abierta else "puesta"))
	if bcu_activa:
		partes.append("BCU %.1f s%s" % [bcu_restante, "" if bcu_lista else " (preparando)"])
	else:
		partes.append("BCU apagada")
	partes.append("modo " + ("encuentro" if buscador.modo_encuentro else "persecucion"))
	return " | ".join(partes)


func _registrar(tipo: String, detalle: String, datos: Dictionary = {}) -> void:
	mundo.evaluacion.registrar(tipo, detalle, datos)
