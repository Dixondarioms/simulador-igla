extends Node
## Los numeros del simulador salen de datos/parametros.json y los escenarios
## de datos/escenarios/*.json: el instructor los cambia sin tocar codigo.
##
## Si existe user://parametros.json, sus claves pisan a las del proyecto; asi
## cada puesto guarda sus ajustes (p. ej. como va montada la IMU) sin editar
## el original. Lo mismo con user://escenarios/: los escenarios propios del
## instructor se suman a los que trae el proyecto.

const RUTA_PARAMETROS := "res://datos/parametros.json"
const RUTA_PROPIA := "user://parametros.json"
const CARPETAS_ESCENARIOS := ["res://datos/escenarios", "user://escenarios"]

var p: Dictionary = {}
var modelos: Dictionary = {}      # datos/modelos.json: aeronaves
var ambientes: Dictionary = {}    # datos/ambientes.json: puestos de tiro


func _ready() -> void:
	p = leer_json(RUTA_PARAMETROS)
	if FileAccess.file_exists(RUTA_PROPIA):
		_mezclar(p, leer_json(RUTA_PROPIA))
	modelos = leer_json("res://datos/modelos.json")
	ambientes = leer_json("res://datos/ambientes.json")


## Los ambientes cuyo modelo esta en disco (y el campo abierto, que no
## necesita ninguno): [[id, nombre], ...].
func ambientes_disponibles() -> Array:
	var r := []
	for id in ambientes:
		if str(id).begins_with("_"):
			continue
		var a: Dictionary = ambientes[id]
		var archivo := str(a.get("archivo", ""))
		if archivo == "" or ResourceLoader.exists(archivo) or FileAccess.file_exists(ProjectSettings.globalize_path(archivo)):
			r.append([id, str(a.get("nombre", id))])
	return r


## Un valor por su ruta con puntos: valor("buscador.campo_deg", 1.5).
func valor(ruta: String, defecto: Variant = null) -> Variant:
	var nodo: Variant = p
	for clave in ruta.split("."):
		if typeof(nodo) != TYPE_DICTIONARY or not (nodo as Dictionary).has(clave):
			return defecto
		nodo = nodo[clave]
	return nodo


func num(ruta: String, defecto: float = 0.0) -> float:
	return float(valor(ruta, defecto))


func si(ruta: String, defecto: bool = false) -> bool:
	return bool(valor(ruta, defecto))


## El modelo de una aeronave: el que pide el escenario (o la consola), si no
## el de su clase por defecto, y si tampoco esta el hecho con piezas. Lleva
## ademas "_id" con su clave.
func modelo_para(tipo: String, pedido: String) -> Dictionary:
	for id in [pedido, str(modelos.get("_por_defecto", {}).get(tipo, "")), tipo + "_simple",
			"avion_simple" if tipo == "avion" else "helicoptero_simple"]:
		if _modelo_disponible(id):
			var m: Dictionary = modelos[id].duplicate()
			m["_id"] = id
			return m
	return {"_id": "", "clase": tipo, "nombre": tipo.capitalize(), "archivo": "", "rendimiento": {}}


## Las aeronaves que se pueden usar: [[id, nombre, clase], ...], primero los
## helicopteros y despues los aviones.
func modelos_disponibles() -> Array:
	var r := []
	for clase in ["helicoptero", "avion"]:
		for id in modelos:
			if _modelo_disponible(str(id)) and str(modelos[id].get("clase", "")) == clase:
				r.append([id, str(modelos[id].get("nombre", id)), clase])
	return r


func _modelo_disponible(id: String) -> bool:
	if id == "" or id.begins_with("_") or not modelos.has(id):
		return false
	var archivo := str(modelos[id].get("archivo", ""))
	return archivo == "" or ResourceLoader.exists(archivo) or FileAccess.file_exists(ProjectSettings.globalize_path(archivo))


## Tipos de escenario, para filtrar la lista y para las plantillas del
## generador.
const TIPOS := {
	"helicopteros": "Helicopteros",
	"aviones": "Aviones",
	"mixto": "Mixto (helicopteros y aviones)",
	"iff": "Amigo y enemigo (IFF)",
	"nocturno": "Nocturno",
	"saturacion": "Saturacion (varias amenazas)",
}


## El tipo de un escenario: el que declara ("tipo") o el que se deduce de
## sus aeronaves y su hora.
func tipo_de(esc: Dictionary) -> String:
	var t := str(esc.get("tipo", ""))
	if TIPOS.has(t):
		return t
	var hora: Variant = esc.get("hora", 12.0)
	if (hora is String and hora == "noche") or (not (hora is String) and (float(hora) < 5.5 or float(hora) > 19.5)):
		return "nocturno"
	var enemigos := 0
	var clases := {}
	for b in esc.get("blancos", []):
		if b.get("amigo", false):
			return "iff"
		enemigos += 1
		clases[str(modelo_para(str(b.get("tipo", "helicoptero")), str(b.get("modelo", ""))).get("clase", b.get("tipo", "")))] = true
	if enemigos >= 3:
		return "saturacion"
	if clases.size() == 1:
		return "helicopteros" if clases.has("helicoptero") else "aviones"
	return "mixto"


## Todos los escenarios, ordenados por nombre de archivo. Cada uno lleva
## ademas la clave "archivo" para poder elegirlo desde la linea de ordenes.
func escenarios() -> Array:
	var lista := []
	for carpeta in CARPETAS_ESCENARIOS:
		var dir := DirAccess.open(carpeta)
		if dir == null:
			continue
		var archivos := Array(dir.get_files())
		archivos.sort()
		for a in archivos:
			if not str(a).ends_with(".json"):
				continue
			var d := leer_json(str(carpeta).path_join(a))
			if d.is_empty():
				continue
			d["archivo"] = a
			d["_carpeta"] = "user" if str(carpeta).begins_with("user://") else "res"
			lista.append(d)
	return lista


## Guarda un escenario del generador en user://escenarios/ y devuelve el
## nombre del archivo ("" si no se pudo). Si ya era de ahi, lo reescribe.
func guardar_escenario(esc: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute("user://escenarios")
	var archivo := str(esc.get("archivo", ""))
	if archivo == "" or str(esc.get("_carpeta", "")) != "user":
		var base := str(esc.get("nombre", "escenario")).to_lower()
		var limpio := ""
		for ch in base:
			limpio += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
		while "__" in limpio:
			limpio = limpio.replace("__", "_")
		archivo = "g_%s.json" % limpio.strip_edges().trim_prefix("_").trim_suffix("_")
		var n := 2
		while FileAccess.file_exists("user://escenarios/" + archivo):
			archivo = "g_%s_%d.json" % [limpio.trim_prefix("_").trim_suffix("_"), n]
			n += 1
	var limpio_esc := esc.duplicate(true)
	for k in ["archivo", "_carpeta", "_escenario"]:
		limpio_esc.erase(k)
	var f := FileAccess.open("user://escenarios/" + archivo, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(limpio_esc, "  "))
	return archivo


## La primera textura que exista de la lista: importada por Godot, o leida
## del disco en el momento. Guarda las ya cargadas.
var _texturas := {}

func textura(rutas: Array) -> Texture2D:
	for r in rutas:
		var ruta := str(r)
		if _texturas.has(ruta):
			return _texturas[ruta]
		var t: Texture2D = null
		if ResourceLoader.exists(ruta):
			t = load(ruta) as Texture2D
		elif FileAccess.file_exists(ProjectSettings.globalize_path(ruta)):
			var img := Image.load_from_file(ProjectSettings.globalize_path(ruta))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				t = ImageTexture.create_from_image(img)
		if t != null:
			_texturas[ruta] = t
			return t
	return null


static func leer_json(ruta: String) -> Dictionary:
	var texto := FileAccess.get_file_as_string(ruta)
	if texto == "":
		push_warning("no se pudo leer " + ruta)
		return {}
	var dato: Variant = JSON.parse_string(texto)
	if typeof(dato) != TYPE_DICTIONARY:
		push_error("JSON invalido: " + ruta)
		return {}
	return dato


func _mezclar(base: Dictionary, encima: Dictionary) -> void:
	for k in encima:
		if typeof(base.get(k)) == TYPE_DICTIONARY and typeof(encima[k]) == TYPE_DICTIONARY:
			_mezclar(base[k], encima[k])
		else:
			base[k] = encima[k]
