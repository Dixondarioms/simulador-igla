extends Node
## Piloto automatico para probar el simulador sin operador (--autoprueba).
## Hace la secuencia de manual con cada aeronave que aparece: tapa, fuente,
## esperar que este lista, encarar, IFF, gatillo a la primera etapa hasta
## capturar y gatillo a fondo. Si el IFF contesta "amigo", la deja pasar.
##
## Aprieta los controles por Entrada.simular(), el mismo camino que el
## teclado, asi que prueba la secuencia de verdad y no un atajo.

var mundo
var _siguiendo = null
var _descartados: Array = []


func _ready() -> void:
	_correr()


func _process(_dt: float) -> void:
	if mundo == null or mundo.finalizado:
		return
	if _siguiendo != null and is_instance_valid(_siguiendo) and not _siguiendo.terminado:
		mundo.vista.apunte_forzado = _siguiendo.global_position - mundo.vista.origen()
	else:
		mundo.vista.apunte_forzado = null


func _esperar(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _pulsar(b: String, dur: float = 0.15) -> void:
	Entrada.simular(b, true)
	await _esperar(dur)
	Entrada.simular(b, false)


func _correr() -> void:
	await _esperar(0.5)
	while not mundo.finalizado:
		var l = mundo.lanzador
		var b = _elegir()
		if not l.tubo_cargado or b == null:
			await _esperar(0.3)
			continue
		_siguiendo = b
		# Preparar el lanzador mientras la aeronave se acerca.
		if not l.tapa_abierta:
			Entrada.simular("tapa", false)
			await _esperar(0.1)
			Entrada.simular("tapa", true)
			await _esperar(0.3)
		var alcance := Config.num("alcance.max_m", 5200.0) * 0.85
		while not mundo.finalizado and _vale(b) and mundo.vista.origen().distance_to(b.global_position) > alcance + minf(b.velocidad_mps * 25.0, 5000.0):
			await _esperar(0.2)
		if not l.bcu_activa:
			await _pulsar("bcu")
		while not mundo.finalizado and _vale(b) and not l.bcu_lista:
			await _esperar(0.2)
		while not mundo.finalizado and _vale(b) and mundo.vista.origen().distance_to(b.global_position) > alcance:
			await _esperar(0.2)
		if not _vale(b):
			continue
		await _pulsar("iff")
		await _esperar(Config.num("iff.respuesta_s", 1.2) + 0.3)
		if not _vale(b):
			continue
		if l.ultimo_iff.get("blanco") == b and l.ultimo_iff.get("respuesta") == "amigo":
			_descartados.append(b)
			continue
		# La fuente pudo agotarse mientras se esperaba (o se descarto un amigo).
		if not l.bcu_activa:
			await _pulsar("bcu")
		while not mundo.finalizado and _vale(b) and not l.bcu_lista:
			await _esperar(0.2)
		Entrada.simular("g1", true)
		var limite: float = mundo.tiempo + 8.0
		while not mundo.finalizado and _vale(b) and l.buscador.capturado == null and mundo.tiempo < limite:
			await get_tree().physics_frame
		if l.buscador.capturado != null:
			await _esperar(0.3)
			await _pulsar("g2")
		Entrada.simular("g1", false)
		await _esperar(1.0)
	Entrada.simular("g1", false)


func _vale(b) -> bool:
	return is_instance_valid(b) and b.activo and b.vivo and not b.terminado


func _elegir():
	var mejor = null
	var dmin := INF
	for b in mundo.blancos:
		if not _vale(b) or b.amenazado or _descartados.has(b):
			continue
		var d: float = mundo.vista.origen().distance_to(b.global_position)
		if d < dmin:
			dmin = d
			mejor = b
	return mejor
