extends RefCounted
## Rutas tipo para el generador de escenarios, y las cuentas que el
## instructor quiere ver de una ruta (cuanto dura, cuanto pasa dentro del
## alcance del misil, a que distancia pasa del puesto).
##
## Las rutas usan las coordenadas de los escenarios: [este, norte, altura
## sobre el suelo] en metros, con el puesto de tiro en el origen.
##
## Parametros de todas:
##   rumbo_deg    de donde viene la aeronave (0 = norte, 90 = este)
##   distancia_m  a que distancia aparece
##   paso_m       a que distancia pasa del puesto (o radio de la orbita)
##   altura_m     altura de vuelo sobre el suelo
##   derecha      sentido del cruce o del viraje, visto desde el puesto

const PERFILES := {
	"aproximacion": "Aproximacion y viraje (ataque al puesto)",
	"cruce": "Cruce de costado",
	"pasada": "Pasada sobre el puesto",
	"emergente": "Emergente (helicoptero que salta sobre la loma)",
	"alejamiento": "Alejamiento (tiro de cola)",
	"orbita": "Orbita / patrulla",
}


static func generar(perfil: String, rumbo_deg: float, distancia_m: float, paso_m: float,
		altura_m: float, derecha: bool = true) -> Array:
	var az := deg_to_rad(rumbo_deg)
	var u := Vector2(sin(az), cos(az))            # del puesto hacia la aeronave
	var lat := Vector2(u.y, -u.x)                  # a la derecha, mirando hacia u
	var lado := lat if derecha else -lat
	var D := maxf(distancia_m, 1000.0)
	var P := clampf(paso_m, 0.0, D * 0.9)
	var H := maxf(altura_m, 10.0)
	var pts := []          # [Vector2(este, norte), altura]
	match perfil:
		"cruce":
			var c := u * maxf(P, 300.0)
			for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				pts.append([c + lado * D * k, H])
		"pasada":
			for k in [1.0, 0.5, 0.0, -0.5, -1.0]:
				pts.append([u * D * k + lado * P, H])
		"emergente":
			var bajo := minf(H, 20.0)
			pts.append([u * D, bajo])
			pts.append([u * (P + 2500.0), bajo])
			pts.append([u * (P + 800.0), H * 0.5])
			pts.append([u * P, H])
			pts.append([u * P * 0.9 + lado * 1500.0, H * 0.6])
			pts.append([u * (P + 2000.0) + lado * 4000.0, bajo])
		"alejamiento":
			pts.append([-u * 1500.0 + lado * P, H])
			pts.append([lado * P, H])
			pts.append([u * D * 0.5 + lado * P, H])
			pts.append([u * D + lado * P, H])
		"orbita":
			var R := clampf(P, 800.0, 3000.0)
			var centro := u * D
			for k in 25:
				var a := TAU * k / 12.0
				pts.append([centro + Vector2(cos(a), sin(a)) * R * (1.0 if derecha else -1.0), H])
		_:
			# aproximacion y viraje
			var p := maxf(P, 800.0)
			pts.append([u * D, H])
			pts.append([u * lerpf(D, p, 0.5), H])
			pts.append([u * p, H])
			pts.append([u * p * 0.7 + lado * p * 0.9, H])
			pts.append([u * p + lado * (p + 2500.0), H])
			pts.append([u * (p + 1500.0) + lado * (p + 6000.0), H * 1.5])
	var ruta := []
	for q in pts:
		var v: Vector2 = q[0]
		ruta.append([int(round(v.x)), int(round(v.y)), int(round(float(q[1])))])
	return ruta


## Una ruta al azar para practica rapida.
static func aleatoria(rng: RandomNumberGenerator, clase: String) -> Dictionary:
	var perfiles := ["aproximacion", "cruce", "pasada", "alejamiento"]
	if clase == "helicoptero":
		perfiles.append("emergente")
	var perfil: String = perfiles[rng.randi() % perfiles.size()]
	var avion := clase == "avion"
	return {
		"perfil": perfil,
		# La mayoria desde el frente (norte +-80), alguna por detras.
		"rumbo_deg": fposmod(float(rng.randi_range(-80, 80)), 360.0) if rng.randf() < 0.8 else float(rng.randi_range(0, 359)),
		"distancia_m": rng.randf_range(9000.0, 13000.0) if avion else rng.randf_range(6000.0, 9000.0),
		"paso_m": rng.randf_range(800.0, 3500.0),
		"altura_m": rng.randf_range(150.0, 600.0) if avion else rng.randf_range(40.0, 200.0),
		"derecha": rng.randf() < 0.5,
	}


# ---------------------------------------------------------------- cuentas ---

static func _p3(q) -> Vector3:
	return Vector3(float(q[0]), float(q[2]), float(q[1]))


## Largo del recorrido en metros.
static func largo(ruta: Array) -> float:
	var s := 0.0
	for i in range(1, ruta.size()):
		s += _p3(ruta[i - 1]).distance_to(_p3(ruta[i]))
	return s


## Distancia horizontal minima al puesto.
static func paso_minimo(ruta: Array) -> float:
	var m := INF
	for i in range(1, ruta.size()):
		var a := Vector2(float(ruta[i - 1][0]), float(ruta[i - 1][1]))
		var b := Vector2(float(ruta[i][0]), float(ruta[i][1]))
		m = minf(m, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length())
	if ruta.size() == 1:
		m = Vector2(float(ruta[0][0]), float(ruta[0][1])).length()
	return m


## Metros de la ruta que quedan dentro de un radio (el alcance del misil).
static func largo_dentro(ruta: Array, radio: float) -> float:
	var s := 0.0
	for i in range(1, ruta.size()):
		var a := _p3(ruta[i - 1])
		var b := _p3(ruta[i])
		var n := maxi(int(a.distance_to(b) / 50.0), 1)
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			if Vector2(p.x, p.z).length() <= radio:
				s += a.distance_to(b) / n
	return s


## Hacia donde mirar al empezar: el punto del recorrido mas cercano al puesto.
static func rumbo_de_vista(ruta: Array) -> float:
	var mejor := Vector2(0, 1)
	var dmin := INF
	for i in range(maxi(ruta.size() - 1, 1)):
		var a := Vector2(float(ruta[i][0]), float(ruta[i][1]))
		var b := Vector2(float(ruta[mini(i + 1, ruta.size() - 1)][0]), float(ruta[mini(i + 1, ruta.size() - 1)][1]))
		var c := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b)
		if c.length() < dmin and c.length() > 1.0:
			dmin = c.length()
			mejor = c
	return rad_to_deg(atan2(mejor.x, mejor.y))
