extends Node
## Que ve el operador en la pantalla y hacia donde apunta el tubo.
##
## Modo pantalla (el de siempre en proyector): la imagen queda quieta y la
## reticula se dibuja donde el tubo apunta en la pared. Si la reticula se
## acerca al borde, la camara gira hacia ese lado; asi se puede seguir un
## avion que cruza todo el campo sin salirse de la pantalla.
##
## Modo mira (tecla M): la camara sigue al tubo y la reticula queda en el
## centro, como mirando por el colimador.
##
## Para que apuntar a algo en la pared sea apuntarle en el mundo, la camara
## debe abarcar el mismo angulo que la pantalla vista desde el operador. Eso
## lo mide la calibracion (tecla C): apuntar al centro y a dos marcas.
## Con el tiempo la IMU deriva; X "recentra" apuntando al centro.

signal calibracion_terminada

const RUTA_CAL := "user://calibracion.json"
## Donde van las marcas de calibracion, en fraccion de pantalla.
const MARCAS := [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.9)]
const TEXTO_MARCAS := ["el CENTRO", "la marca de ARRIBA a la IZQUIERDA", "la marca de ABAJO a la DERECHA"]

var mundo
var camara: Camera3D
var modo_mira := false
var cam_yaw := 0.0            # grados, + a la derecha
var cam_pitch := 3.0          # grados, + arriba
var fuente := "raton"         # "raton" o "imu"
var local := Vector3(0, 0, -1)    # el tubo, relativo a la camara
var apunte_forzado = null     # Vector3 en el mundo (piloto automatico)
var calibrando := false
var paso_cal := 0
var cal := {"yaw0": 0.0, "pitch0": 0.0, "tan_v": 0.0, "valida": false}

var _aim := Vector3(0, 0, -1)
var _local_suave := Vector3(0, 0, -1)
var _mira_yaw := 0.0
var _mira_pitch := 3.0
var _medidas: Array[Vector3] = []
var _sacudida := 0.0
var _ojo := Vector3.ZERO


func iniciar(m) -> void:
	mundo = m
	_ojo = Vector3(0, m.terreno.altura(0, 0) + Config.num("vista.altura_ojos_m", 1.7), 0)
	camara = Camera3D.new()
	camara.near = 0.5
	camara.far = 30000.0
	m.add_child(camara)
	camara.current = true
	var v: Dictionary = m.escenario.get("vista_inicial", {})
	cam_yaw = float(v.get("yaw", 0.0))
	cam_pitch = float(v.get("pitch", 3.0))
	_mira_yaw = cam_yaw
	_mira_pitch = cam_pitch
	_cargar_cal()
	Entrada.boton.connect(_boton)
	_actualizar(0.0)


func _exit_tree() -> void:
	if Entrada.boton.is_connected(_boton):
		Entrada.boton.disconnect(_boton)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func origen() -> Vector3:
	return _ojo


## Hacia donde apunta el tubo, en el mundo.
func direccion() -> Vector3:
	return _aim


func sacudir() -> void:
	_sacudida = 1.0


func base_camara() -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(cam_pitch), deg_to_rad(-cam_yaw), 0.0))


func _process(dt: float) -> void:
	if camara != null:
		_actualizar(dt)


func _actualizar(dt: float) -> void:
	fuente = "imu" if Entrada.imu_activa() else "raton"
	camara.fov = rad_to_deg(2.0 * atan(_tan_v()))
	if mundo.vista_previa:
		# La camara barre despacio el sector de donde vienen las aeronaves.
		var centro := float(mundo.escenario.get("vista_inicial", {}).get("yaw", 0.0))
		cam_yaw = centro + sin(Time.get_ticks_msec() / 1000.0 * 0.12) * 40.0
		cam_pitch = 4.0
		local = Vector3(0, 0, -1)
		_aim = base_camara() * local
		camara.global_transform = Transform3D(base_camara(), _ojo)
		return
	var b: Basis
	if modo_mira and apunte_forzado == null:
		if fuente == "imu":
			var d := base_camara() * _local_imu(dt)
			_mira_yaw = rad_to_deg(atan2(d.x, -d.z))
			_mira_pitch = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
		_mira_pitch = clampf(_mira_pitch, Config.num("vista.pitch_min", -5.0), Config.num("vista.pitch_max", 75.0))
		b = Basis.from_euler(Vector3(deg_to_rad(_mira_pitch), deg_to_rad(-_mira_yaw), 0.0))
		local = Vector3(0, 0, -1)
		_aim = -b.z
	else:
		if apunte_forzado != null:
			local = (base_camara().inverse() * (apunte_forzado as Vector3).normalized()).normalized()
		elif fuente == "imu":
			local = _local_imu(dt)
		else:
			# Con el raton fuera de la ventana no se gira: si no, la camara
			# daria vueltas sola mientras el instructor usa otro monitor.
			var vp := camara.get_viewport()
			var rect := vp.get_visible_rect()
			var pos := vp.get_mouse_position()
			local = camara.project_local_ray_normal(pos.clamp(rect.position, rect.end - Vector2.ONE))
			if not rect.has_point(pos):
				dt = 0.0
		_panear(local, dt)
		b = base_camara()
		_aim = (b * local).normalized()
	_sacudida = move_toward(_sacudida, 0.0, dt * 2.5)
	if _sacudida > 0.0:
		b = b * Basis.from_euler(Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _sacudida * 0.004)
	camara.global_transform = Transform3D(b, _ojo)


## El tubo segun la IMU, relativo al centro de la pantalla y suavizado
## para que el temblor del sensor no haga bailar la reticula.
func _local_imu(dt: float) -> Vector3:
	var d := Entrada.direccion_imu()
	var b0 := Basis.from_euler(Vector3(deg_to_rad(cal.pitch0), deg_to_rad(-cal.yaw0), 0.0))
	var objetivo := (b0.inverse() * d).normalized()
	var k := 1.0 - exp(-dt / maxf(Config.num("vista.suavizado_s", 0.06), 0.001))
	if dt <= 0.0:
		k = 1.0
	_local_suave = _local_suave.slerp(objetivo, k).normalized()
	return _local_suave


func _panear(l: Vector3, dt: float) -> void:
	var u := a_pantalla(l)
	var borde := Config.num("vista.borde_paneo", 0.12)
	var vel := Config.num("vista.paneo_deg_s", 50.0)
	cam_yaw = wrapf(cam_yaw + _exceso(u.x, borde) * vel * dt, -180.0, 180.0)
	cam_pitch = clampf(cam_pitch + _exceso(u.y, borde) * vel * dt,
			Config.num("vista.pitch_min", -5.0), Config.num("vista.pitch_max", 75.0))


func _exceso(v: float, borde: float) -> float:
	var a := absf(v) - (1.0 - borde)
	if a <= 0.0:
		return 0.0
	return signf(v) * minf(a / borde, 2.0)


## Direccion relativa a la camara -> coordenadas de pantalla en -1..1
## (x a la derecha, y hacia arriba). Detras de la camara da +-3.
func a_pantalla(l: Vector3) -> Vector2:
	if l.z > -0.01:
		return Vector2(signf(l.x) * 3.0, signf(l.y) * 3.0)
	var tv := _tan_v()
	return Vector2((l.x / -l.z) / (tv * _aspecto()), (l.y / -l.z) / tv)


## Donde dibujar la reticula, en pixeles.
func punto_reticula() -> Vector2:
	var tam := camara.get_viewport().get_visible_rect().size
	var u := a_pantalla(local)
	return tam * 0.5 + Vector2(u.x, -u.y) * tam * 0.5


## Cuantos pixeles ocupa un angulo visto desde el centro.
func radio_px(grados: float) -> float:
	var tam := camara.get_viewport().get_visible_rect().size
	return tan(deg_to_rad(grados)) / _tan_v() * tam.y * 0.5


func alternar_modo() -> void:
	modo_mira = not modo_mira
	if modo_mira:
		_mira_yaw = rad_to_deg(atan2(_aim.x, -_aim.z))
		_mira_pitch = rad_to_deg(asin(clampf(_aim.y, -1.0, 1.0)))
		if fuente == "raton":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		cam_yaw = _mira_yaw
		cam_pitch = _mira_pitch
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if fuente == "raton":
			camara.get_viewport().warp_mouse(camara.get_viewport().get_visible_rect().size * 0.5)
	mundo.hud.aviso("Vista: " + ("mira (la camara sigue al tubo)" if modo_mira else "pantalla"), "info")


func _unhandled_input(evento: InputEvent) -> void:
	if modo_mira and fuente == "raton" and evento is InputEventMouseMotion:
		var s := Config.num("vista.sensibilidad_raton", 0.08)
		var r := (evento as InputEventMouseMotion).relative
		_mira_yaw = wrapf(_mira_yaw + r.x * s, -180.0, 180.0)
		_mira_pitch -= r.y * s


# ----------------------------------------------------------- calibracion ---

func empezar_calibracion() -> void:
	if fuente != "imu":
		mundo.hud.aviso("Calibracion: no llegan datos de la IMU (conecte el facsimil)", "error")
		return
	calibrando = true
	paso_cal = 0
	_medidas.clear()
	mundo.hud.aviso("Calibracion: apunte a " + TEXTO_MARCAS[0] + " y apriete el gatillo", "info")


func texto_calibracion() -> String:
	if not calibrando:
		return ""
	return "CALIBRACION %d/3: apunte el tubo a %s y apriete el gatillo (1a etapa)" % [paso_cal + 1, TEXTO_MARCAS[paso_cal]]


func _boton(nombre: String, v: bool) -> void:
	if not calibrando or not v or nombre != "g1":
		return
	_medidas.append(Entrada.direccion_imu())
	paso_cal += 1
	mundo.sonidos.reproducir("clic")
	if paso_cal >= MARCAS.size():
		_terminar_calibracion()


func _terminar_calibracion() -> void:
	calibrando = false
	var c := _medidas[0]
	var yaw0 := rad_to_deg(atan2(c.x, -c.z))
	var pitch0 := rad_to_deg(asin(clampf(c.y, -1.0, 1.0)))
	var b0 := Basis.from_euler(Vector3(deg_to_rad(pitch0), deg_to_rad(-yaw0), 0.0))
	var tl := b0.inverse() * _medidas[1]
	var br := b0.inverse() * _medidas[2]
	if tl.z > -0.05 or br.z > -0.05:
		mundo.hud.aviso("Calibracion rechazada: las marcas quedan demasiado lejos del centro", "error")
		return
	# Las marcas estan a +-0.8 del centro en coordenadas de pantalla.
	var tan_h := (br.x / -br.z - tl.x / -tl.z) / 1.6
	var tan_v := (tl.y / -tl.z - br.y / -br.z) / 1.6
	if tan_h <= 0.02 or tan_v <= 0.02:
		var pista := ""
		if tan_h <= 0.0:
			pista += " Pruebe imu.invertir_yaw."
		if tan_v <= 0.0:
			pista += " Pruebe imu.invertir_pitch."
		mundo.hud.aviso("Calibracion rechazada: la IMU no se movio como se esperaba." + pista, "error")
		return
	var tv := (tan_v + tan_h / _aspecto()) * 0.5
	cal = {"yaw0": yaw0, "pitch0": pitch0, "tan_v": tv, "valida": true}
	_guardar_cal()
	_local_suave = Vector3(0, 0, -1)
	mundo.hud.aviso("Calibracion lista: la pantalla abarca %.1f grados de alto" % rad_to_deg(2.0 * atan(tv)), "info")
	calibracion_terminada.emit()


## Solo el centro: corrige la deriva de la IMU sin volver a medir el campo.
func recentrar() -> void:
	if fuente != "imu":
		return
	var c := Entrada.direccion_imu()
	cal.yaw0 = rad_to_deg(atan2(c.x, -c.z))
	cal.pitch0 = rad_to_deg(asin(clampf(c.y, -1.0, 1.0)))
	_guardar_cal()
	_local_suave = Vector3(0, 0, -1)
	mundo.hud.aviso("Mira recentrada", "info")


func _tan_v() -> float:
	if fuente == "imu" and bool(cal.valida) and float(cal.tan_v) > 0.0:
		return float(cal.tan_v)
	return tan(deg_to_rad(Config.num("vista.fov_defecto_deg", 45.0) * 0.5))


func _aspecto() -> float:
	var s := camara.get_viewport().get_visible_rect().size if camara != null else Vector2.ZERO
	if s.y <= 0.0:
		return 16.0 / 9.0
	return s.x / s.y


func _cargar_cal() -> void:
	if not FileAccess.file_exists(RUTA_CAL):
		return
	var d := Config.leer_json(RUTA_CAL)
	if d.has("tan_v"):
		cal = {"yaw0": float(d.get("yaw0", 0.0)), "pitch0": float(d.get("pitch0", 0.0)),
				"tan_v": float(d["tan_v"]), "valida": true}


func _guardar_cal() -> void:
	var f := FileAccess.open(RUTA_CAL, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cal, "  "))
