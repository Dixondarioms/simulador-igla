extends Node
## El registro del ejercicio: cada paso y cada error con su tiempo, y al
## final un resumen con puntaje que se guarda en user://resultados/.
##
## Gravedad de los errores (penalizacion en parametros.json):
##   leve  - orden incorrecto que no compromete el tiro
##   media - disparo sin captura, sin IFF, fuera de alcance, fuente agotada
##   grave - disparo contra una aeronave amiga: puntaje 0

signal evento(e: Dictionary)

var mundo
var eventos: Array = []
var errores: Array = []


func _physics_process(_dt: float) -> void:
	if mundo == null or mundo.finalizado or mundo.vista == null:
		return
	# Deteccion: la primera vez que el operador encara una aeronave.
	var cono := Config.num("evaluacion.cono_deteccion_deg", 5.0)
	var origen: Vector3 = mundo.vista.origen()
	var dir: Vector3 = mundo.vista.direccion()
	for b in mundo.blancos:
		if b.activo and not b.terminado and b.t_deteccion < 0.0:
			var v: Vector3 = b.global_position - origen
			if rad_to_deg(v.angle_to(dir)) <= cono:
				b.t_deteccion = mundo.tiempo
				registrar("deteccion", b.nombre, {"distancia_m": roundf(v.length()),
						"tras_s": snappedf(mundo.tiempo - b.t_aparicion, 0.1)})


func registrar(tipo: String, detalle: String = "", datos: Dictionary = {}) -> void:
	var e := {"t": snappedf(mundo.tiempo, 0.01), "tipo": tipo, "detalle": detalle}
	e.merge(datos)
	eventos.append(e)
	evento.emit(e)
	print("[%7.2f] %-18s %s %s" % [mundo.tiempo, tipo, detalle, JSON.stringify(datos) if not datos.is_empty() else ""])


func error(codigo: String, texto: String, gravedad: String = "media", blanco: String = "") -> void:
	errores.append({"t": snappedf(mundo.tiempo, 0.01), "codigo": codigo, "texto": texto,
			"gravedad": gravedad, "blanco": blanco})
	registrar("error", texto, {"codigo": codigo, "gravedad": gravedad})
	if mundo.hud != null:
		mundo.hud.aviso(texto, "error")


func tiene_error(codigo: String, blanco: String) -> bool:
	for e in errores:
		if e["codigo"] == codigo and e["blanco"] == blanco:
			return true
	return false


func resumen(abortado: bool) -> Dictionary:
	var pen: Dictionary = Config.valor("evaluacion.penalizacion", {})
	var puntaje := 100.0
	var grave := false
	for e in errores:
		puntaje -= float(pen.get(e["gravedad"], 15))
		grave = grave or e["gravedad"] == "grave"
	var blancos := []
	var primera_enemiga := -1.0
	var sin_derribar := PackedStringArray()   # enemigos que escaparon o seguian en vuelo
	for b in mundo.blancos:
		var resultado: String = b.motivo if b.motivo != "" else ("sin aparecer" if not b.activo else "en vuelo")
		if not b.amigo and resultado != "derribado":
			puntaje -= float(pen.get("escapado", 30))
			sin_derribar.append(str(b.nombre))
		if not b.amigo and b.t_aparicion >= 0.0 and (primera_enemiga < 0.0 or b.t_aparicion < primera_enemiga):
			primera_enemiga = b.t_aparicion
		blancos.append({
			"nombre": b.nombre, "tipo": b.tipo, "modelo": b.modelo, "amigo": b.amigo, "resultado": resultado,
			"aparicion_s": snappedf(b.t_aparicion, 0.1),
			"deteccion_s": snappedf(b.t_deteccion - b.t_aparicion, 0.1) if b.t_deteccion >= 0.0 else null,
			"iff": b.respuesta_iff if b.interrogado else "sin interrogar",
		})
	var primer_lanzamiento := -1.0
	var impactos := 0
	for e in eventos:
		if e["tipo"] == "lanzamiento" and primer_lanzamiento < 0.0:
			primer_lanzamiento = e["t"]
		if e["tipo"] == "misil" and e["detalle"] == "impacto":
			impactos += 1
	if grave:
		puntaje = 0.0
	puntaje = clampf(puntaje, 0.0, 100.0)
	# Por que no aprueba (vacio = aprobado). Un enemigo sin derribar reprueba
	# siempre, aunque el puntaje alcance: la mision es que no pase.
	var motivos := PackedStringArray()
	if abortado:
		motivos.append("ejercicio terminado antes de tiempo")
	if grave:
		motivos.append("error grave (disparo contra aeronave amiga)")
	if not sin_derribar.is_empty() and Config.si("evaluacion.reprobar_si_escapa", true):
		motivos.append("enemigo sin derribar: " + ", ".join(sin_derribar))
	if puntaje < Config.num("evaluacion.aprobado", 70.0):
		motivos.append("puntaje menor a %d" % int(Config.num("evaluacion.aprobado", 70.0)))
	return {
		"operador": mundo.operador,
		"escenario": str(mundo.escenario.get("nombre", "")),
		"escenario_archivo": str(mundo.escenario.get("archivo", "")),
		"fecha": Time.get_datetime_string_from_system(false, true),
		"duracion_s": snappedf(mundo.tiempo, 0.1),
		"abortado": abortado,
		"puntaje": int(round(puntaje)),
		"aprobado": motivos.is_empty(),
		"motivo_no_aprobado": "; ".join(motivos),
		"lanzamientos": mundo.lanzador.lanzados,
		"impactos": impactos,
		"fuentes_usadas": mundo.lanzador.bcus_usadas,
		"tiempo_reaccion_s": snappedf(primer_lanzamiento - primera_enemiga, 0.1) if primer_lanzamiento >= 0.0 and primera_enemiga >= 0.0 else null,
		"blancos": blancos,
		"errores": errores,
		"eventos": eventos,
	}


func guardar(r: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute("user://resultados")
	var fecha := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var base := str(r.get("escenario_archivo", "ejercicio")).get_basename()
	var ruta := "user://resultados/%s_%s.json" % [fecha, base]
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	if f == null:
		push_warning("no se pudo guardar " + ruta)
		return ""
	f.store_string(JSON.stringify(r, "  "))
	return ProjectSettings.globalize_path(ruta)
