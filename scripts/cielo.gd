extends Node
## El cielo, el sol (o la luna) y la niebla, segun el clima y la hora que
## elige el instructor en la consola.
##
## El cielo es procedural (shaders/cielo.gdshader): nubes que se mueven,
## disco solar, atardecer, estrellas. Tambien puede ser un panorama
## (imagen equirrectangular .jpg/.png/.hdr) puesto en la carpeta cielos/.
##
## La niebla importa para el entrenamiento: con neblina un avion a 4 km
## apenas se distingue, y hay que detectarlo antes con el radar.

const CLIMAS := {
	"despejado":   {"nombre": "Despejado",   "cobertura": 0.08, "opacidad": 0.8,  "niebla": 0.00005, "luz": 1.0,  "gris": 0.0},
	"poco_nuboso": {"nombre": "Poco nuboso", "cobertura": 0.34, "opacidad": 0.95, "niebla": 0.00007, "luz": 0.95, "gris": 0.05},
	"nublado":     {"nombre": "Nublado",     "cobertura": 0.6,  "opacidad": 1.0,  "niebla": 0.0001,  "luz": 0.7,  "gris": 0.35},
	"cubierto":    {"nombre": "Cubierto",    "cobertura": 0.97, "opacidad": 1.0,  "niebla": 0.00016, "luz": 0.42, "gris": 0.8},
	"neblina":     {"nombre": "Neblina",     "cobertura": 0.45, "opacidad": 0.8,  "niebla": 0.00055, "luz": 0.6,  "gris": 0.55},
}
const HORAS := {
	"manana":    {"nombre": "Manana (08:00)",    "hora": 8.0},
	"mediodia":  {"nombre": "Mediodia (12:30)",  "hora": 12.5},
	"tarde":     {"nombre": "Tarde (16:00)",     "hora": 16.0},
	"atardecer": {"nombre": "Atardecer (18:20)", "hora": 18.33},
	"noche":     {"nombre": "Noche (luna)",      "hora": 22.0},
}
const CARPETA_PANORAMAS := "res://cielos"

var clima := "despejado"
var hora := "mediodia"
var panorama := ""
var es_noche := false
var luz: DirectionalLight3D
var entorno: Environment
var _material: ShaderMaterial


## Lo que el menu de la consola ofrece.
static func opciones_clima() -> Array:
	var r := []
	for k in CLIMAS:
		r.append([k, CLIMAS[k]["nombre"]])
	return r


static func opciones_hora() -> Array:
	var r := []
	for k in HORAS:
		r.append([k, HORAS[k]["nombre"]])
	return r


static func panoramas() -> Array:
	var r := []
	var dir := DirAccess.open(CARPETA_PANORAMAS)
	if dir == null:
		return r
	for a in dir.get_files():
		var ext := a.get_extension().to_lower()
		if ext in ["jpg", "jpeg", "png", "hdr", "webp"]:
			r.append(a)
	r.sort()
	return r


## Si el escenario trae "hora": 18.3 (numero), se toma la mas cercana.
static func hora_de_numero(h: float) -> String:
	var mejor := "mediodia"
	var dif := INF
	for k in HORAS:
		var d := absf(float(HORAS[k]["hora"]) - h)
		if d < dif:
			dif = d
			mejor = k
	return mejor


func construir(padre: Node3D, clima_: String, hora_: String, panorama_: String = "") -> void:
	clima = clima_ if CLIMAS.has(clima_) else "despejado"
	hora = hora_ if HORAS.has(hora_) else "mediodia"
	panorama = panorama_
	var c: Dictionary = CLIMAS[clima]
	var h := float(HORAS[hora]["hora"])
	es_noche = h < 5.5 or h > 19.5

	# --- el sol o la luna
	var elev: float
	var azimut: float
	if es_noche:
		elev = 38.0
		azimut = 140.0
	else:
		elev = clampf(sin((h - 6.0) / 12.0 * PI), 0.0, 1.0) * 68.0
		elev = maxf(elev, 3.0)
		azimut = 90.0 + (h - 6.0) / 12.0 * 180.0      # sale por el este, se pone por el oeste
	luz = DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-elev, 180.0 - azimut, 0.0)
	luz.shadow_enabled = true
	luz.directional_shadow_max_distance = 500.0
	luz.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# Penumbra suave: el sol real no es un punto, tiene medio grado de ancho.
	luz.light_angular_distance = 0.5

	# Colores segun la altura del sol: dia, sol bajo, ocaso, noche.
	var k_bajo := 1.0 - smoothstep(6.0, 28.0, elev)
	var k_ocaso := 1.0 - smoothstep(1.0, 9.0, elev)
	var cenit := Color(0.20, 0.40, 0.75).lerp(Color(0.22, 0.34, 0.60), k_bajo).lerp(Color(0.16, 0.22, 0.42), k_ocaso)
	var horiz := Color(0.66, 0.76, 0.88).lerp(Color(0.84, 0.76, 0.66), k_bajo).lerp(Color(0.95, 0.62, 0.38), k_ocaso)
	var color_sol := Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.82, 0.62), k_bajo).lerp(Color(1.0, 0.56, 0.3), k_ocaso)
	var energia := lerpf(1.25, 0.7, k_bajo) * lerpf(1.0, 0.7, k_ocaso)
	var resplandor := 0.35 * k_bajo + 0.65 * k_ocaso
	var ambiente := 1.0
	if es_noche:
		cenit = Color(0.01, 0.015, 0.04)
		horiz = Color(0.05, 0.07, 0.11)
		color_sol = Color(0.6, 0.7, 0.95)
		energia = 0.1
		resplandor = 0.0
		ambiente = 0.25
	# Las nubes grises apagan el color del cielo y la luz.
	var gris := Color(0.56, 0.59, 0.63) * (0.25 if es_noche else 1.0)
	cenit = cenit.lerp(gris, float(c["gris"]))
	horiz = horiz.lerp(gris.lightened(0.1), float(c["gris"]) * 0.8)
	luz.light_color = color_sol
	luz.light_energy = energia * float(c["luz"])
	luz.shadow_opacity = clampf(float(c["luz"]), 0.3, 1.0)
	padre.add_child(luz)

	# --- el cielo
	var cielo := Sky.new()
	if panorama != "" and _cargar_panorama(cielo):
		pass
	else:
		panorama = ""
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/cielo.gdshader")
		_material.set_shader_parameter("cenit", cenit)
		_material.set_shader_parameter("horizonte", horiz)
		_material.set_shader_parameter("suelo", Color(0.22, 0.24, 0.2) * (0.2 if es_noche else 1.0))
		_material.set_shader_parameter("resplandor", Color(1.0, 0.5, 0.22))
		_material.set_shader_parameter("fuerza_resplandor", resplandor * (1.0 - float(c["gris"])))
		_material.set_shader_parameter("cobertura", float(c["cobertura"]))
		_material.set_shader_parameter("opacidad", float(c["opacidad"]))
		var luz_nube := Color(1, 1, 1).lerp(color_sol, 0.5 * k_bajo)
		if es_noche:
			luz_nube = Color(0.12, 0.13, 0.17)
		_material.set_shader_parameter("nube_luz", luz_nube.lerp(gris.lightened(0.2), float(c["gris"]) * 0.6))
		_material.set_shader_parameter("nube_sombra", Color(0.5, 0.54, 0.6).lerp(Color(0.32, 0.34, 0.38), float(c["gris"])) * (0.2 if es_noche else 1.0))
		_material.set_shader_parameter("brillo_sol", (0.25 if es_noche else 1.0) * (1.0 - float(c["gris"]) * 0.85))
		_material.set_shader_parameter("tamano_sol", 1.2 if es_noche else 1.0)
		_material.set_shader_parameter("estrellas", (1.0 - float(c["cobertura"])) if es_noche else 0.0)
		_material.set_shader_parameter("ruido", _textura_ruido())
		_material.set_shader_parameter("cirros", 0.0 if es_noche else (0.45 if clima in ["despejado", "poco_nuboso"] else 0.2))
		cielo.sky_material = _material

	# --- el entorno: luz ambiente del cielo, niebla con el color del horizonte
	entorno = Environment.new()
	entorno.background_mode = Environment.BG_SKY
	entorno.sky = cielo
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	entorno.ambient_light_energy = ambiente
	entorno.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX: el paso de luces a sombras mas parecido a una foto (no quema el cielo).
	entorno.tonemap_mode = Environment.TONE_MAPPER_AGX
	entorno.tonemap_exposure = 1.05
	# Oclusion ambiental: pie de los arboles y las matas mas oscuro.
	entorno.ssao_enabled = true
	entorno.ssao_radius = 1.5
	entorno.ssao_intensity = 1.6
	entorno.ssao_power = 1.4
	# Reflejos en pantalla: el lago y el vidrio de las cabinas reflejan el
	# cielo y el terreno de verdad, no solo el color liso del ambiente.
	entorno.ssr_enabled = true
	entorno.ssr_max_steps = 56
	entorno.adjustment_enabled = true
	entorno.adjustment_saturation = 0.92
	entorno.adjustment_contrast = 1.04
	entorno.fog_enabled = true
	entorno.fog_light_color = horiz
	entorno.fog_light_energy = 0.3 if es_noche else 1.0
	entorno.fog_density = float(c["niebla"])
	entorno.fog_aerial_perspective = 0.6
	entorno.fog_sky_affect = 0.15 if clima == "neblina" else 0.0
	entorno.glow_enabled = true
	entorno.glow_intensity = 0.9
	entorno.glow_bloom = 0.05
	entorno.glow_hdr_threshold = 1.2
	# Iluminacion global: el suelo rebota luz sobre la panza de las aeronaves
	# y la vegetacion, en vez de que la sombra quede negra lisa. El area util
	# (unos 300 m) alcanza de sobra: el operador no se mueve del origen.
	entorno.sdfgi_enabled = true
	entorno.sdfgi_use_occlusion = true
	entorno.sdfgi_read_sky_light = true
	entorno.sdfgi_energy = 1.0
	entorno.sdfgi_bounce_feedback = 0.5
	var we := WorldEnvironment.new()
	we.environment = entorno
	padre.add_child(we)


## Distancia a la que la niebla se come la mitad del contraste: para el
## panel del instructor.
func visibilidad_m() -> float:
	if entorno == null or entorno.fog_density <= 0.0:
		return 99999.0
	return log(2.0) / entorno.fog_density


func descripcion() -> String:
	var t: String = CLIMAS[clima]["nombre"] + ", " + str(HORAS[hora]["nombre"]).to_lower()
	if panorama != "":
		t += " (panorama " + panorama.get_basename() + ")"
	return t


func _cargar_panorama(cielo: Sky) -> bool:
	var ruta := CARPETA_PANORAMAS.path_join(panorama)
	var tex: Texture2D = null
	if ResourceLoader.exists(ruta):
		tex = load(ruta) as Texture2D
	if tex == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(ruta))
		if img == null or img.is_empty():
			push_warning("no se pudo leer el panorama " + ruta)
			return false
		tex = ImageTexture.create_from_image(img)
	var m := PanoramaSkyMaterial.new()
	m.panorama = tex
	m.energy_multiplier = 0.35 if es_noche else 1.0
	cielo.sky_material = m
	return true


static var _ruido_tex: NoiseTexture2D

static func _textura_ruido() -> NoiseTexture2D:
	if _ruido_tex != null:
		return _ruido_tex
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.seed = 5
	_ruido_tex = NoiseTexture2D.new()
	_ruido_tex.width = 512
	_ruido_tex.height = 512
	_ruido_tex.seamless = true
	_ruido_tex.generate_mipmaps = true
	_ruido_tex.normalize = true
	_ruido_tex.noise = n
	return _ruido_tex
