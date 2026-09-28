extends RefCounted
## El buscador infrarrojo antes del lanzamiento. Con el gatillo en la
## primera etapa mira a lo largo del tubo, dentro de un campo estrecho
## (campo_deg): la fuente de calor mas fuerte que se mantenga ahi el tiempo de
## captura queda enganchada y suena el tono. Una vez capturada la sigue
## aunque el tubo se desvie un poco (campo_seguimiento_deg); si se sale de
## ahi o la senal cae, se pierde.
##
## La senal baja con el cuadrado de la distancia y depende del aspecto del
## blanco (firma_hacia). El selector en "encuentro" sube la sensibilidad para
## poder capturar blancos que vienen de frente.

var activo := false
var capturado = null
var candidato = null
var senal := 0.0              # la mejor senal en el campo, en multiplos del umbral
var modo_encuentro := false
var terreno = null            # para ver si una loma tapa al blanco
var _permanencia := 0.0


func encender() -> void:
	activo = true
	_limpiar()


func apagar() -> void:
	activo = false
	_limpiar()


func progreso() -> float:
	return clampf(_permanencia / Config.num("buscador.tiempo_captura_s", 0.8), 0.0, 1.0)


func senal_de(f, origen: Vector3) -> float:
	var d: float = maxf(origen.distance_to(f.global_position), 1.0)
	var ref := Config.num("buscador.distancia_referencia_m", 3000.0)
	var sens := Config.num("buscador.sensibilidad_encuentro", 1.6) if modo_encuentro else 1.0
	var firma: float = f.firma_hacia(origen)
	return firma * sens * pow(ref / d, 2.0)


## Devuelve "captura", "perdida" o "".
func actualizar(dt: float, origen: Vector3, dir: Vector3, fuentes: Array) -> String:
	if not activo:
		return ""
	var umbral := Config.num("buscador.umbral", 0.3)
	if candidato != null and not is_instance_valid(candidato):
		candidato = null
		_permanencia = 0.0
	if capturado != null:
		var sigue: bool = is_instance_valid(capturado) and not capturado.terminado
		if sigue:
			var v: Vector3 = capturado.global_position - origen
			var s := senal_de(capturado, origen)
			sigue = rad_to_deg(v.angle_to(dir)) <= Config.num("buscador.campo_seguimiento_deg", 6.0) \
					and s >= umbral * 0.7 and _a_la_vista(origen, capturado)
			if sigue:
				senal = s / umbral
				return ""
		_limpiar()
		return "perdida"
	var campo := Config.num("buscador.campo_deg", 1.5)
	var mejor = null
	var mejor_s := 0.0
	for f in fuentes:
		var v: Vector3 = f.global_position - origen
		if rad_to_deg(v.angle_to(dir)) > campo:
			continue
		var s := senal_de(f, origen)
		if s > mejor_s and _a_la_vista(origen, f):
			mejor_s = s
			mejor = f
	senal = mejor_s / umbral
	if mejor != null and mejor_s >= umbral:
		if mejor == candidato:
			_permanencia += dt
		else:
			candidato = mejor
			_permanencia = dt
		if _permanencia >= Config.num("buscador.tiempo_captura_s", 0.8):
			capturado = mejor
			return "captura"
	else:
		candidato = null
		_permanencia = 0.0
	return ""


## Si una loma no tapa la fuente de calor.
func _a_la_vista(origen: Vector3, f) -> bool:
	return terreno == null or terreno.linea_libre(origen, f.global_position)


func _limpiar() -> void:
	capturado = null
	candidato = null
	_permanencia = 0.0
	senal = 0.0
