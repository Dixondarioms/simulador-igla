extends SceneTree
## Hoja de control de las aeronaves de datos/modelos.json: cada una cargada
## como en el simulador (giro, escala, rotores), con una bola roja al frente
## (-Z) y una azul a la derecha (+X). La nariz tiene que apuntar a la roja.
##
##   Godot --path . --resolution 400x300 -s pruebas/ver_aeronaves.gd -- carpeta_salida
## Deja <id>_planta.png y <id>_tres_cuartos.png en la carpeta.

const Modelos := preload("res://scripts/modelos.gd")

var _ids := []
var _datos := {}
var _paso := 0
var _actual: Node3D
var _cam: Camera3D
var _salida := "."

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_salida = args[0]
	_datos = JSON.parse_string(FileAccess.get_file_as_string("res://datos/modelos.json"))
	for k in _datos:
		if not str(k).begins_with("_") and str(_datos[k].get("archivo", "")) != "":
			if args.size() < 2 or str(k) in args.slice(1):
				_ids.append(k)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.75)
	root.add_child.call_deferred(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-55, 35, 0)
	root.add_child.call_deferred(sol)
	_cam = Camera3D.new()
	_cam.fov = 40
	root.add_child.call_deferred(_cam)

func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 3:
		return false
	var fase := (_paso - 3) % 6
	if fase == 0:
		if _actual != null:
			_actual.queue_free()
		if _ids.is_empty():
			quit()
			return false
		var id: String = _ids.pop_front()
		var d: Dictionary = _datos[id]
		_actual = Node3D.new()
		_actual.name = id
		root.add_child(_actual)
		var L := float(d.get("longitud_m", 15.0))
		var av := Modelos.aeronave(str(d["archivo"]), float(d.get("giro_deg", 0.0)), L, d.get("excluir", []), d.get("rotores", []))
		if av != null:
			_actual.add_child(av)
		for par in [[Vector3(0, 0, -L * 0.8), Color(1, 0, 0)], [Vector3(L * 0.6, 0, 0), Color(0, 0.3, 1)]]:
			var b := MeshInstance3D.new()
			var e := SphereMesh.new()
			e.radius = L * 0.06
			e.height = L * 0.12
			b.mesh = e
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = par[1]
			b.material_override = m
			b.position = par[0]
			_actual.add_child(b)
		_actual.set_meta("L", L)
		_cam.current = true
		_cam.near = L * 0.01
		_cam.far = L * 100.0
		_cam.global_position = Vector3(0, L * 2.2, 0)
		_cam.look_at(Vector3.ZERO, Vector3.FORWARD)
	elif fase == 2:
		root.get_texture().get_image().save_png(_salida.path_join(str(_actual.name) + "_planta.png"))
		var L: float = _actual.get_meta("L")
		_cam.global_position = Vector3(-L * 1.2, L * 0.7, -L * 1.4)
		_cam.look_at(Vector3.ZERO, Vector3.UP)
	elif fase == 4:
		root.get_texture().get_image().save_png(_salida.path_join(str(_actual.name) + "_tres_cuartos.png"))
	return false
