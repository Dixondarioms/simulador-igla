extends Node3D
## Arboles, arbustos y pasto por todo el terreno, hechos con las plantas de
## los ambientes descargados (datos/vegetacion.json).
##
## De cada prototipo (un pino del modelo del bosque, un abeto del macizo...)
## se saca la malla, se endereza y se normaliza: base en y = 0 y altura 1.
## Despues se reparten miles de copias con MultiMesh:
##  - arboles en bosquecillos (manchas de ruido) y sueltos, hasta 8 km;
##  - arbustos hasta 2,5 km;
##  - pasto alrededor del operador.
## Todo va en bloques de 1 km que dejan de dibujarse lejos (visibility
## range), asi la placa de video no dibuja pasto a 5 km.
##
## Los prototipos se cargan una vez por sesion (cache estatico): el segundo
## ejercicio no vuelve a leer los GLB.

const Modelos := preload("res://scripts/modelos.gd")
const Terreno := preload("res://scripts/terreno.gd")

static var _cache := {}          # "archivo|nodo" -> [[ArrayMesh, altura_ref], ...] o []

var _rng := RandomNumberGenerator.new()
var _manchas := FastNoiseLite.new()


## Devuelve false si no hubo ningun prototipo (y entonces se usan conos).
func poblar(terreno, semilla: int = 3) -> bool:
	var datos := Config.leer_json("res://datos/vegetacion.json")
	if datos.is_empty():
		return false
	_rng.seed = semilla
	_manchas.seed = semilla + 17
	_manchas.frequency = 0.0011
	_manchas.fractal_octaves = 3
	var por_clase := {"arbol": [], "arbusto": [], "pasto": []}
	for p in datos.get("prototipos", []):
		var partes := _prototipo(str(p["archivo"]), str(p["nodo"]))
		if partes.is_empty():
			push_warning("vegetacion: no encontre el prototipo %s (%s)" % [p.get("id", ""), p["nodo"]])
			continue
		var clase := str(p.get("clase", "arbol"))
		if por_clase.has(clase):
			por_clase[clase].append({"partes": partes, "peso": float(p.get("peso", 1.0)),
					"alto": p.get("altura_m", [10, 20])})
	if por_clase["arbol"].is_empty():
		return false
	var viento: Dictionary = datos.get("viento", {})
	var celda := float(datos.get("celda_m", 1000.0))
	var claro := float(datos.get("claro_m", 90.0))

	# Arboles: tres de cada cuatro en bosquecillos, el resto sueltos.
	_repartir(terreno, por_clase["arbol"], int(datos.get("arboles", 9000)), claro,
			float(datos.get("radio_arboles_m", 8000.0)), float(datos.get("agrupado", 0.85)), celda, float(viento.get("arbol", 0.015)),
			float(datos.get("radio_arboles_m", 8000.0)) + 1000.0, 1500.0)
	if not por_clase["arbusto"].is_empty():
		_repartir(terreno, por_clase["arbusto"], int(datos.get("arbustos", 5000)), claro * 0.4,
				float(datos.get("radio_arbustos_m", 2500.0)), 0.5, celda, float(viento.get("arbusto", 0.05)),
				float(datos.get("radio_arbustos_m", 2500.0)) + 300.0, 300.0)
	if not por_clase["pasto"].is_empty():
		# Bloques chicos: la distancia de dibujo se mide desde el centro de
		# cada bloque.
		_repartir(terreno, por_clase["pasto"], int(datos.get("pasto", 16000)), 2.5,
				float(datos.get("radio_pasto_m", 160.0)), 0.0, 100.0, float(viento.get("pasto", 0.12)),
				float(datos.get("radio_pasto_m", 160.0)) + 100.0, 0.0, Vector2(0.55, 0.8))
	return true


## Reparte `cantidad` plantas entre `libre` y `radio` metros del puesto.
## agrupado: fraccion que va en bosquecillos. sombra_hasta: los bloques mas
## cerca que eso proyectan sombra.
func _repartir(terreno, protos: Array, cantidad: int, libre: float, radio: float, agrupado: float,
		celda: float, viento: float, visible_hasta: float, sombra_hasta: float,
		tonos: Vector2 = Vector2(0.82, 1.12)) -> void:
	var peso_total := 0.0
	for p in protos:
		peso_total += p["peso"]
	# bloques[clave][indice de prototipo] = [transforms, colores]
	var bloques := {}
	var puestos := 0
	var intentos := 0
	while puestos < cantidad and intentos < cantidad * 30:
		intentos += 1
		var r := lerpf(libre, radio, sqrt(_rng.randf()))
		var ang := _rng.randf() * TAU
		var x := cos(ang) * r
		var z := sin(ang) * r
		# Bosques: donde la mancha de ruido es alta; el resto, sueltos.
		if _rng.randf() < agrupado and _manchas.get_noise_2d(x, z) < 0.22:
			continue
		if terreno.ambiente != null and (terreno.ambiente.rect as Rect2).grow(6.0).has_point(Vector2(x, z)):
			continue
		if terreno.ambiente == null and Vector2(x, z).distance_to(Terreno.LAGO_CENTRO) < Terreno.LAGO_RADIO_M + 15.0:
			continue
		# Prototipo al azar segun su peso.
		var elegido := 0
		var tiro := _rng.randf() * peso_total
		for i in protos.size():
			tiro -= protos[i]["peso"]
			if tiro <= 0.0:
				elegido = i
				break
		var alto: Array = protos[elegido]["alto"]
		var h := _rng.randf_range(float(alto[0]), float(alto[1]))
		var base := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3(1, 0, 0), _rng.randf_range(-0.04, 0.04))
		var y: float = terreno.altura(x, z) - h * 0.02
		var clave := Vector2i(int(floor(x / celda)), int(floor(z / celda)))
		if not bloques.has(clave):
			bloques[clave] = {}
		if not bloques[clave].has(elegido):
			bloques[clave][elegido] = [[], []]
		var centro := Vector3((clave.x + 0.5) * celda, 0.0, (clave.y + 0.5) * celda)
		bloques[clave][elegido][0].append(Transform3D(base.scaled(Vector3(h, h, h)), Vector3(x, y, z) - centro))
		var tono := _rng.randf_range(tonos.x, tonos.y)
		bloques[clave][elegido][1].append(Color(tono * _rng.randf_range(0.95, 1.05), tono, tono * _rng.randf_range(0.9, 1.0)))
		puestos += 1

	for clave in bloques:
		var centro := Vector3((clave.x + 0.5) * celda, 0.0, (clave.y + 0.5) * celda)
		var sombra := Vector2(centro.x, centro.z).length() < sombra_hasta + celda
		for i in bloques[clave]:
			var datos: Array = bloques[clave][i]
			for parte in protos[i]["partes"]:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = parte
				mm.instance_count = datos[0].size()
				for k in datos[0].size():
					mm.set_instance_transform(k, datos[0][k])
					mm.set_instance_color(k, datos[1][k])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.position = centro
				mmi.visibility_range_end = visible_hasta
				mmi.visibility_range_end_margin = celda * 0.2
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_ajustar_viento(parte, viento)
				add_child(mmi)


func _ajustar_viento(malla: Mesh, viento: float) -> void:
	for s in malla.get_surface_count():
		var m := malla.surface_get_material(s) as ShaderMaterial
		if m != null:
			m.set_shader_parameter("viento", viento)


# -------------------------------------------------------------- prototipos ---

## Las mallas de un prototipo, enderezadas y normalizadas (base en 0, altura
## 1, centradas), con el material pasado al shader de vegetacion.
static func _prototipo(archivo: String, nodo: String) -> Array:
	var clave := archivo + "|" + nodo
	if _cache.has(clave):
		return _cache[clave]
	var resultado := []
	var modelo := Modelos.cargar(archivo)
	if modelo != null:
		var raiz: Node3D = null
		for n in modelo.find_children(nodo + "*", "", true, false):
			if n is Node3D:
				raiz = n
				break
		if raiz != null:
			resultado = _extraer(raiz, modelo)
		modelo.free()
	_cache[clave] = resultado
	return resultado


static func _extraer(raiz: Node3D, modelo: Node3D) -> Array:
	var origen := Modelos.transform_hasta(raiz, modelo).origin
	var mallas := []
	if raiz is MeshInstance3D:
		mallas.append(raiz)
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		mallas.append(n)
	# Juntar vertices ya enderezados (en el sistema del modelo, sin la
	# posicion del prototipo) para medir la caja.
	var superficies := []      # [arrays, material]
	var mn := Vector3(INF, INF, INF)
	var mx := -mn
	for mi in mallas:
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := Modelos.transform_hasta(m, modelo)
		t.origin -= origen
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm: Variant = arr[Mesh.ARRAY_NORMAL]
			for k in v.size():
				v[k] = t * v[k]
				mn = mn.min(v[k])
				mx = mx.max(v[k])
			arr[Mesh.ARRAY_VERTEX] = v
			if nrm is PackedVector3Array:
				var nn: PackedVector3Array = nrm
				for k in nn.size():
					nn[k] = (t.basis * nn[k]).normalized()
				arr[Mesh.ARRAY_NORMAL] = nn
			# Sin tangentes, huesos ni canales custom: no hacen falta y su
			# formato (a veces empaquetado en bytes) puede no coincidir mas
			# tras mover los vertices.
			arr[Mesh.ARRAY_TANGENT] = null
			arr[Mesh.ARRAY_BONES] = null
			arr[Mesh.ARRAY_WEIGHTS] = null
			arr[Mesh.ARRAY_CUSTOM0] = null
			arr[Mesh.ARRAY_CUSTOM1] = null
			arr[Mesh.ARRAY_CUSTOM2] = null
			arr[Mesh.ARRAY_CUSTOM3] = null
			superficies.append([arr, m.get_active_material(s)])
	var alto := mx.y - mn.y
	if superficies.is_empty() or alto <= 0.0:
		return []
	var centro := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
	var malla := ArrayMesh.new()
	for par in superficies:
		var arr: Array = par[0]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = (v[k] - centro) / alto
		arr[Mesh.ARRAY_VERTEX] = v
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		malla.surface_set_material(malla.get_surface_count() - 1, _material(par[1]))
	return [malla]


static var _blanco: Texture2D

static func _material(original: Material) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vegetacion.gdshader")
	var tex: Texture2D = null
	var color := Color.WHITE
	if original is BaseMaterial3D:
		tex = (original as BaseMaterial3D).albedo_texture
		color = (original as BaseMaterial3D).albedo_color
	if tex == null:
		if _blanco == null:
			var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			_blanco = ImageTexture.create_from_image(img)
		tex = _blanco
	m.set_shader_parameter("textura", tex)
	m.set_shader_parameter("tinte", color)
	return m
