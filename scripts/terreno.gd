extends MeshInstance3D
## El suelo: llano alrededor del puesto de tiro y lomas hacia el horizonte.
## altura() la usan tambien las aeronaves (para no meterse en una loma) y el
## misil (para saber si dio en tierra).
##
## La malla es mas densa en el centro que en los bordes: cerca se ve el
## detalle y a 20 km nadie distingue una celda de 700 m.

const TAMANO := 50000.0
const CELDAS := 200
const ALTURA_MAX := 220.0
## Un pequeno lago en el campo abierto (sin ambiente descargado): da una
## referencia visual y rompe la monotonia del llano.
const LAGO_CENTRO := Vector2(480.0, -640.0)
const LAGO_RADIO_M := 90.0

var ambiente = null            # puesto de tiro descargado (ambiente.gd), si hay
var radio_llano := 300.0       # hasta ahi el terreno es llano (lo agranda el ambiente)

var _ruido := FastNoiseLite.new()
var _manchas := FastNoiseLite.new()
var _nivel_lago := 0.0


func _init(semilla: int = 11) -> void:
	_ruido.seed = semilla
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.frequency = 0.00022
	_ruido.fractal_octaves = 4
	_manchas.seed = semilla + 1
	_manchas.frequency = 0.002


## La altura del suelo: la del ambiente donde lo hay, si no la procedural.
func altura(x: float, z: float) -> float:
	if ambiente != null:
		var h: float = ambiente.altura(x, z)
		if not is_nan(h):
			return h
	return _altura_procedural(x, z)


## Si entre a y b no se interpone el terreno (una loma tapa a un helicoptero
## que vuela bajo: el buscador no lo puede captar ni el misil seguirlo).
func linea_libre(a: Vector3, b: Vector3, margen: float = 2.0) -> bool:
	var d := a.distance_to(b)
	var n := int(ceil(d / 60.0))
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if altura(p.x, p.z) + margen > p.y:
			return false
	return true


func _altura_procedural(x: float, z: float) -> float:
	var h := _altura_base(x, z)
	# El lago hunde el terreno en su radio, con un borde suave (la orilla).
	if ambiente == null:
		var d := Vector2(x, z).distance_to(LAGO_CENTRO)
		if d < LAGO_RADIO_M + 65.0:
			h = lerpf(_nivel_lago - 2.0, h, smoothstep(LAGO_RADIO_M, LAGO_RADIO_M + 65.0, d))
	return h


func _altura_base(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var k := smoothstep(radio_llano, radio_llano + 3200.0, r)
	return (_ruido.get_noise_2d(x, z) * 0.5 + 0.5) * ALTURA_MAX * k


## Bajo el ambiente el terreno procedural se hunde un poco, para que no
## asome entre las rocas o el pasto del modelo.
func _altura_malla(x: float, z: float) -> float:
	var h := _altura_procedural(x, z)
	if ambiente != null and (ambiente.rect as Rect2).grow(-2.0).has_point(Vector2(x, z)):
		h -= 4.0
	return h


func construir() -> void:
	if ambiente == null:
		_nivel_lago = _altura_base(LAGO_CENTRO.x, LAGO_CENTRO.y)
		_agregar_lago()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := CELDAS + 1
	for j in n:
		for i in n:
			var x := _eje(float(i) / CELDAS * 2.0 - 1.0)
			var z := _eje(float(j) / CELDAS * 2.0 - 1.0)
			var h := _altura_malla(x, z)
			st.set_color(_color(x, z, h))
			st.set_normal(_normal(x, z))
			st.set_uv(Vector2(x, z) * 0.11)
			st.add_vertex(Vector3(x, h, z))
	for j in CELDAS:
		for i in CELDAS:
			var a := j * n + i
			var c := a + n
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(c)
			st.add_index(a + 1)
			st.add_index(c + 1)
			st.add_index(c)
	st.generate_tangents()
	mesh = st.commit()
	var sm := _material_con_texturas()
	if sm != null:
		material_override = sm
		return
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Detalle: un ruido suave que se repite cada ~60 m, para que el pasto no
	# sea un color liso.
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.03
	ruido.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = ruido
	var rampa := Gradient.new()
	rampa.colors = PackedColorArray([Color(0.72, 0.72, 0.72), Color(1.1, 1.1, 1.1)])
	tex.color_ramp = rampa
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * (1.0 / 60.0)
	material_override = m


## El suelo con texturas reales (shaders/terreno.gdshader, datos/terreno.json);
## null si no hay texturas de pasto.
func _material_con_texturas() -> ShaderMaterial:
	var d := Config.leer_json("res://datos/terreno.json")
	var pasto := Config.textura(d.get("pasto", []))
	if pasto == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terreno.gdshader")
	m.set_shader_parameter("pasto", pasto)
	m.set_shader_parameter("musgo", Config.textura(d.get("musgo", [])) if Config.textura(d.get("musgo", [])) else pasto)
	m.set_shader_parameter("roca", Config.textura(d.get("roca", [])) if Config.textura(d.get("roca", [])) else pasto)
	var nrm := Config.textura(d.get("pasto_normal", []))
	if nrm != null:
		m.set_shader_parameter("pasto_normal", nrm)
	m.set_shader_parameter("escala_pasto", float(d.get("escala_pasto", 0.11)))
	m.set_shader_parameter("escala_roca", float(d.get("escala_roca", 0.05)))
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.02
	ruido.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = ruido
	m.set_shader_parameter("ruido", tex)
	return m


## La superficie del lago (shaders/agua.gdshader): un disco chato, sin
## textura real, con oleaje chico generado con ruido animado.
func _agregar_lago() -> void:
	var disco := CylinderMesh.new()
	disco.top_radius = LAGO_RADIO_M
	disco.bottom_radius = LAGO_RADIO_M
	disco.height = 0.06
	disco.radial_segments = 40
	disco.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = disco
	mi.position = Vector3(LAGO_CENTRO.x, _nivel_lago - 1.0, LAGO_CENTRO.y)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/agua.gdshader")
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.06
	ruido.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = ruido
	m.set_shader_parameter("ruido", tex)
	mi.material_override = m
	add_child(mi)


## Arboles sueltos y bosquecillos: sin ellos el llano no da idea de
## distancia y un helicoptero a 3 km parece estar a 500 m.
func poblar_arboles(padre: Node3D, cantidad: int = 2500, semilla: int = 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	var cono := CylinderMesh.new()
	cono.top_radius = 0.0
	cono.bottom_radius = 2.2
	cono.height = 8.0
	cono.radial_segments = 6
	cono.rings = 1
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	cono.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cono
	var puestos: Array[Transform3D] = []
	var colores: Array[Color] = []
	var intentos := 0
	while puestos.size() < cantidad and intentos < cantidad * 30:
		intentos += 1
		var ang := rng.randf() * TAU
		var r := lerpf(maxf(120.0, radio_llano * 0.5), 8000.0, pow(rng.randf(), 0.8))
		var x := cos(ang) * r
		var z := sin(ang) * r
		if _manchas.get_noise_2d(x * 0.5, z * 0.5) < 0.15:
			continue
		if ambiente != null and (ambiente.rect as Rect2).grow(10.0).has_point(Vector2(x, z)):
			continue
		var s := rng.randf_range(0.7, 1.6)
		var alto := s * rng.randf_range(0.9, 1.4)
		var base := Basis().scaled(Vector3(s, alto, s))
		puestos.append(Transform3D(base, Vector3(x, altura(x, z) + 4.0 * alto, z)))
		colores.append(Color(0.13, 0.24, 0.11).lightened(rng.randf_range(0.0, 0.15)))
	mm.instance_count = puestos.size()
	for i in puestos.size():
		mm.set_instance_transform(i, puestos[i])
		mm.set_instance_color(i, colores[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	padre.add_child(mmi)


func _eje(u: float) -> float:
	return TAMANO * 0.5 * (0.25 * u + 0.75 * u * u * u)


func _normal(x: float, z: float) -> Vector3:
	var e := 5.0
	return Vector3(altura(x - e, z) - altura(x + e, z), 2.0 * e,
			altura(x, z - e) - altura(x, z + e)).normalized()


func _color(x: float, z: float, h: float) -> Color:
	var campo := _manchas.get_noise_2d(x, z) * 0.5 + 0.5
	var pasto := Color(0.30, 0.40, 0.18).lerp(Color(0.46, 0.45, 0.26), campo)
	var monte := Color(0.20, 0.29, 0.14)
	return pasto.lerp(monte, clampf(h / ALTURA_MAX, 0.0, 1.0) * 0.8)
