extends RefCounted
## Efectos hechos en codigo, sin archivos de imagen: humo, fuego, destellos
## y explosiones con particulas.
##
##   explosion_aire(padre, pos, escala)    la cabeza de guerra al lado del
##                                         avion, o la autodestruccion
##   fuego_adherido(nodo, escala)          fuego y humo negro pegados a la
##                                         aeronave alcanzada mientras cae
##   restos(padre, pos, vel, cantidad)     pedazos que se desprenden humeando
##   explosion_tierra(padre, pos, escala)  el choque contra el suelo
##
## A varios km una bola de fuego de 10 m ocupa un par de pixeles; lo que se
## ve de lejos es el fogonazo y, sobre todo, la nube de humo que queda.

const Estela := preload("res://scripts/estela.gd")

static var _banda: Texture2D
static var _humo: Texture2D
static var _fuego: Texture2D
static var _chispa: Texture2D


# ------------------------------------------------------------ texturas ---

## Una franja blanca con los bordes difuminados (para las estelas).
static func textura_banda() -> Texture2D:
	if _banda != null:
		return _banda
	var img := Image.create(64, 4, false, Image.FORMAT_RGBA8)
	for x in 64:
		var u := (x + 0.5) / 64.0 * 2.0 - 1.0
		var a := pow(1.0 - u * u, 1.5)
		for y in 4:
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_banda = ImageTexture.create_from_image(img)
	return _banda


## Una bocanada: ruido fractal recortado en circulo, con borde deshilachado.
static func textura_humo() -> Texture2D:
	if _humo == null:
		_humo = _bocanada(7, 1.6, 0.55)
	return _humo


static func textura_fuego() -> Texture2D:
	if _fuego == null:
		_fuego = _bocanada(11, 1.2, 0.35)
	return _fuego


static func textura_chispa() -> Texture2D:
	if _chispa != null:
		return _chispa
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - r, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_chispa = ImageTexture.create_from_image(img)
	return _chispa


static func _bocanada(semilla: int, dureza: float, ruido_peso: float) -> Texture2D:
	var n := 128
	var ruido := FastNoiseLite.new()
	ruido.seed = semilla
	ruido.frequency = 0.045
	ruido.fractal_octaves = 4
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var v := ruido.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - r) * dureza - (1.0 - v) * ruido_peso, 0.0, 1.0)
			var claro := 0.75 + 0.25 * v
			img.set_pixel(x, y, Color(claro, claro, claro, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------- piezas ---

static func _gradiente(puntos: Array) -> GradientTexture1D:
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for p in puntos:
		offs.append(float(p[0]))
		cols.append(p[1])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curva(a: float, b: float, c: float) -> CurveTexture:
	var cu := Curve.new()
	cu.add_point(Vector2(0.0, a))
	cu.add_point(Vector2(0.3, b))
	cu.add_point(Vector2(1.0, c))
	var t := CurveTexture.new()
	t.curve = cu
	return t


## Un emisor de particulas billboard con los datos que cambian de un efecto a
## otro.
static func _emisor(p: Dictionary) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = float(p.get("radio", 1.0))
	pm.direction = p.get("direccion", Vector3.UP)
	pm.spread = float(p.get("abanico", 180.0))
	pm.initial_velocity_min = float(p.get("vel_min", 0.0))
	pm.initial_velocity_max = float(p.get("vel_max", 5.0))
	pm.gravity = p.get("gravedad", Vector3.ZERO)
	pm.inherit_velocity_ratio = float(p.get("heredar", 0.0))
	pm.damping_min = float(p.get("frenado", 0.0)) * 0.7
	pm.damping_max = float(p.get("frenado", 0.0))
	pm.scale_min = float(p.get("escala_min", 0.7))
	pm.scale_max = float(p.get("escala_max", 1.3))
	pm.scale_curve = p.get("curva", _curva(0.3, 0.8, 1.0))
	pm.color_ramp = p.get("colores")
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -30.0
	pm.angular_velocity_max = 30.0

	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if p.get("aditivo", false):
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = p.get("textura", textura_humo())
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	var tam := float(p.get("tam", 4.0))
	quad.size = Vector2(tam, tam)
	quad.material = m

	var e := GPUParticles3D.new()
	e.process_material = pm
	e.draw_pass_1 = quad
	e.amount = int(p.get("cantidad", 16))
	e.lifetime = float(p.get("vida", 2.0))
	e.one_shot = bool(p.get("una_vez", true))
	e.explosiveness = float(p.get("explosividad", 0.95))
	e.randomness = 0.4
	e.local_coords = false
	# Con el emisor volando a 200 m/s, sin interpolar las particulas salen
	# en racimos separados; interpolando quedan repartidas en el tramo.
	e.fixed_fps = 0
	e.interpolate = true
	var r := float(p.get("alcance", 200.0))
	e.visibility_aabb = AABB(Vector3.ONE * -r, Vector3.ONE * r * 2.0)
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.emitting = true
	return e


static func _fogonazo(raiz: Node3D, tam: float, energia: float, alcance: float, dur: float) -> void:
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.72, 0.4)
	luz.omni_range = alcance
	luz.light_energy = energia
	luz.shadow_enabled = false
	raiz.add_child(luz)
	var sp := Sprite3D.new()
	sp.texture = textura_chispa()
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.no_depth_test = false
	sp.modulate = Color(1.0, 0.9, 0.7, 1.0)
	sp.pixel_size = tam / 32.0
	raiz.add_child(sp)
	var tw := raiz.create_tween().set_parallel(true)
	tw.tween_property(luz, "light_energy", 0.0, dur * 2.5)
	tw.tween_property(sp, "modulate:a", 0.0, dur)
	tw.tween_property(sp, "pixel_size", sp.pixel_size * 1.8, dur)


static func _raiz(padre: Node, pos: Vector3, vida: float) -> Node3D:
	var raiz := Node3D.new()
	padre.add_child(raiz)
	raiz.global_position = pos
	raiz.get_tree().create_timer(vida, false).timeout.connect(raiz.queue_free)
	return raiz


static func _colores_fuego() -> GradientTexture1D:
	return _gradiente([
		[0.0, Color(1.6, 1.4, 0.9, 1.0)],
		[0.12, Color(1.5, 0.95, 0.3, 1.0)],
		[0.35, Color(1.3, 0.45, 0.08, 0.95)],
		[0.65, Color(0.35, 0.12, 0.05, 0.7)],
		[1.0, Color(0.08, 0.06, 0.05, 0.0)],
	])


static func _colores_humo(oscuro: float, alfa: float) -> GradientTexture1D:
	var c := Color(oscuro, oscuro * 0.97, oscuro * 0.94)
	var c2 := c.lightened(0.25)
	return _gradiente([
		[0.0, Color(c, 0.0)],
		[0.06, Color(c, alfa)],
		[0.5, Color(c2, alfa * 0.7)],
		[1.0, Color(c2, 0.0)],
	])


# ---------------------------------------------------------- explosiones ---

## La cabeza de guerra revienta al lado de la aeronave (o el misil se
## autodestruye): fogonazo, bola de fuego, esquirlas y la nube de humo.
static func explosion_aire(padre: Node, pos: Vector3, escala: float = 1.0, viento: Vector3 = Vector3(3, 0, 1)) -> void:
	var raiz := _raiz(padre, pos, 14.0)
	_fogonazo(raiz, 22.0 * escala, 16.0, 90.0 * escala, 0.18)
	raiz.add_child(_emisor({
		"cantidad": 28, "vida": 0.9, "textura": textura_fuego(), "tam": 6.0 * escala,
		"radio": 1.5 * escala, "vel_min": 6.0 * escala, "vel_max": 26.0 * escala, "frenado": 30.0,
		"curva": _curva(0.4, 1.3, 1.8), "colores": _colores_fuego(),
	}))
	raiz.add_child(_emisor({
		"cantidad": 70, "vida": 1.3, "textura": textura_chispa(), "aditivo": true, "tam": 0.9 * escala,
		"radio": 0.5, "vel_min": 70.0, "vel_max": 170.0, "frenado": 25.0, "gravedad": Vector3(0, -9.8, 0),
		"curva": _curva(1.0, 0.8, 0.2), "escala_min": 0.5, "escala_max": 1.2,
		"colores": _gradiente([[0.0, Color(1, 0.95, 0.7, 1)], [0.6, Color(1, 0.5, 0.15, 0.8)], [1.0, Color(0.6, 0.2, 0.05, 0)]]),
	}))
	raiz.add_child(_emisor({
		"cantidad": 30, "vida": 9.0, "tam": 8.0 * escala, "radio": 3.0 * escala, "vel_min": 2.0, "vel_max": 9.0 * escala,
		"frenado": 2.5, "gravedad": viento * 0.3 + Vector3(0, 0.8, 0), "curva": _curva(0.35, 1.3, 2.6),
		"colores": _colores_humo(0.16, 0.85), "explosividad": 0.9,
	}))


## Fuego y humo negro pegados a la aeronave alcanzada: siguen emitiendo
## mientras cae (las particulas quedan en el aire, no viajan con ella).
static func fuego_adherido(nodo: Node3D, escala: float = 1.0) -> void:
	var fuego := _emisor({
		"cantidad": 260, "vida": 0.45, "textura": textura_fuego(), "tam": 5.0 * escala, "heredar": 0.8,
		"radio": 2.0 * escala, "vel_min": 1.0, "vel_max": 6.0, "frenado": 4.0, "una_vez": false,
		"explosividad": 0.0, "curva": _curva(0.6, 1.0, 0.4), "colores": _colores_fuego(), "alcance": 2000.0,
	})
	fuego.name = "Fuego"
	nodo.add_child(fuego)
	var humo := _emisor({
		"cantidad": 700, "vida": 7.0, "tam": 7.0 * escala, "radio": 2.0 * escala, "vel_min": 0.5, "vel_max": 3.0,
		"frenado": 1.0, "gravedad": Vector3(0.6, 1.2, 0.3), "una_vez": false, "explosividad": 0.0,
		"curva": _curva(0.4, 1.4, 2.6), "colores": _colores_humo(0.08, 0.9), "alcance": 3000.0,
	})
	humo.name = "HumoNegro"
	nodo.add_child(humo)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.55, 0.2)
	luz.light_energy = 3.0
	luz.omni_range = 40.0 * escala
	nodo.add_child(luz)


## Pedazos que se desprenden: cajas oscuras que giran, caen y humean.
static func restos(padre: Node, pos: Vector3, vel: Vector3, cantidad: int, suelo: Callable) -> void:
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.18, 0.18, 0.17)
	gris.roughness = 0.9
	for i in cantidad:
		var r := Resto.new()
		r.suelo = suelo
		var caja := BoxMesh.new()
		caja.size = Vector3(randf_range(0.4, 2.2), randf_range(0.1, 0.5), randf_range(0.4, 1.6))
		r.mesh = caja
		r.material_override = gris
		r.velocidad = vel * randf_range(0.2, 0.7) + Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized() * randf_range(15.0, 55.0)
		r.giro = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * randf_range(3.0, 12.0)
		r.humea = i < cantidad / 2
		padre.add_child(r)
		r.global_position = pos


## El choque contra el suelo: bola de fuego grande, anillo de polvo, tierra
## que salta y una columna de humo negro que sube y se ladea con el viento.
static func explosion_tierra(padre: Node, pos: Vector3, escala: float = 1.0, viento: Vector3 = Vector3(3, 0, 1)) -> void:
	var raiz := _raiz(padre, pos, 34.0)
	_fogonazo(raiz, 60.0 * escala, 24.0, 220.0 * escala, 0.35)
	# Bola de fuego que sube y se abre en hongo.
	raiz.add_child(_emisor({
		"cantidad": 70, "vida": 1.9, "textura": textura_fuego(), "tam": 18.0 * escala,
		"radio": 5.0 * escala, "direccion": Vector3.UP, "abanico": 60.0, "vel_min": 10.0 * escala, "vel_max": 38.0 * escala,
		"frenado": 14.0, "gravedad": Vector3(0, 8, 0), "curva": _curva(0.5, 1.6, 2.3), "colores": _colores_fuego(),
		"explosividad": 0.9, "alcance": 400.0,
	}))
	# Anillo de polvo que corre por el suelo.
	raiz.add_child(_emisor({
		"cantidad": 48, "vida": 3.5, "tam": 12.0 * escala, "radio": 3.0 * escala, "direccion": Vector3(1, 0.08, 0),
		"abanico": 180.0, "vel_min": 25.0 * escala, "vel_max": 50.0 * escala, "frenado": 10.0, "gravedad": Vector3(0, -2, 0),
		"curva": _curva(0.4, 1.2, 2.2),
		"colores": _gradiente([[0.0, Color(0.45, 0.37, 0.27, 0.0)], [0.08, Color(0.45, 0.37, 0.27, 0.8)], [1.0, Color(0.52, 0.46, 0.38, 0.0)]]),
		"alcance": 400.0,
	}))
	# Tierra y pedazos que saltan.
	raiz.add_child(_emisor({
		"cantidad": 80, "vida": 2.6, "textura": textura_chispa(), "tam": 1.8, "radio": 3.0, "direccion": Vector3.UP,
		"abanico": 55.0, "vel_min": 30.0, "vel_max": 80.0, "gravedad": Vector3(0, -9.8, 0), "curva": _curva(1, 1, 1),
		"colores": _gradiente([[0.0, Color(0.15, 0.12, 0.1, 1)], [1.0, Color(0.15, 0.12, 0.1, 0.8)]]), "alcance": 400.0,
	}))
	# Los restos siguen ardiendo un rato.
	var brasas := _emisor({
		"cantidad": 90, "vida": 0.8, "textura": textura_fuego(), "tam": 7.0 * escala, "radio": 6.0 * escala,
		"direccion": Vector3.UP, "abanico": 20.0, "vel_min": 3.0, "vel_max": 9.0, "gravedad": Vector3(0, 3, 0),
		"curva": _curva(0.6, 1.0, 0.5), "colores": _colores_fuego(), "una_vez": false, "explosividad": 0.0,
	})
	raiz.add_child(brasas)
	# Columna de humo negro: continua, sube y se ladea con el viento.
	var columna := _emisor({
		"cantidad": 220, "vida": 14.0, "tam": 16.0 * escala, "radio": 5.0 * escala, "direccion": Vector3.UP, "abanico": 12.0,
		"vel_min": 9.0, "vel_max": 18.0, "frenado": 0.4, "gravedad": viento * 0.3 + Vector3(0, 0.5, 0),
		"curva": _curva(0.45, 1.5, 3.0), "colores": _colores_humo(0.06, 0.92), "una_vez": false, "explosividad": 0.0,
		"alcance": 800.0,
	})
	raiz.add_child(columna)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.5, 0.2)
	luz.light_energy = 4.0
	luz.omni_range = 60.0 * escala
	luz.position = Vector3.UP * 4.0
	raiz.add_child(luz)
	var t := raiz.get_tree()
	t.create_timer(9.0, false).timeout.connect(func():
		if is_instance_valid(brasas):
			brasas.emitting = false
		if is_instance_valid(luz):
			luz.queue_free())
	t.create_timer(14.0, false).timeout.connect(func():
		if is_instance_valid(columna):
			columna.emitting = false)


## Compatibilidad: explosion() a secas es la del aire.
static func explosion(padre: Node, pos: Vector3, radio: float) -> void:
	explosion_aire(padre, pos, radio / 4.0)


## Un pedazo de la aeronave: vuela, gira, cae y (algunos) humean.
class Resto extends MeshInstance3D:
	const Estela := preload("res://scripts/estela.gd")
	var velocidad := Vector3.ZERO
	var giro := Vector3.ZERO
	var humea := false
	var suelo: Callable
	var _estela = null
	var _t := 0.0

	func _ready() -> void:
		if humea:
			_estela = Estela.new()
			_estela.color = Color(0.1, 0.1, 0.1, 0.7)
			_estela.vida = 4.0
			_estela.ancho0 = 0.5
			_estela.ancho1 = 5.0
			_estela.paso = 2.0
			get_parent().add_child.call_deferred(_estela)

	func _physics_process(dt: float) -> void:
		_t += dt
		velocidad.y -= 9.8 * dt
		velocidad *= 1.0 - 0.25 * dt
		position += velocidad * dt
		if giro.length() > 0.01:
			rotate(giro.normalized(), giro.length() * dt)
		if _estela != null and is_instance_valid(_estela):
			_estela.agregar(global_position)
		var h: float = suelo.call(global_position.x, global_position.z) if suelo.is_valid() else -INF
		if global_position.y <= h or _t > 25.0:
			if _estela != null and is_instance_valid(_estela):
				_estela.emitiendo = false
			queue_free()
