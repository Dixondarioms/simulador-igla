extends SceneTree
## Prueba de las rutas tipo del generador (scripts/perfiles.gd): que cada
## perfil pase a la distancia pedida, venga del rumbo pedido y que las
## cuentas (largo, tiempo dentro del alcance) tengan sentido.
##   Godot --headless --path . -s pruebas/prueba_perfiles.gd

const Perfiles := preload("res://scripts/perfiles.gd")

var _fallas := 0

func _initialize() -> void:
	for rumbo in [0.0, 45.0, 270.0]:
		for perfil in Perfiles.PERFILES:
			var ruta := Perfiles.generar(perfil, rumbo, 8000.0, 2000.0, 150.0, true)
			var paso := Perfiles.paso_minimo(ruta)
			var largo := Perfiles.largo(ruta)
			var dentro := Perfiles.largo_dentro(ruta, 5200.0)
			var inicio := Vector2(float(ruta[0][0]), float(ruta[0][1]))
			var rumbo_ini := fposmod(rad_to_deg(atan2(inicio.x, inicio.y)), 360.0)
			match perfil:
				"cruce", "pasada":
					_comprobar(absf(paso - 2000.0) < 50.0, "%s %d: pasa a %.0f m (se pidio 2000)" % [perfil, rumbo, paso])
				"aproximacion":
					_comprobar(paso < 2000.0 and paso > 500.0, "%s %d: pasa a %.0f m" % [perfil, rumbo, paso])
					_comprobar(absf(angle_difference(deg_to_rad(rumbo_ini), deg_to_rad(rumbo))) < 0.01, "%s %d: empieza en el rumbo %.1f" % [perfil, rumbo, rumbo_ini])
				"orbita":
					_comprobar(absf(paso - 6000.0) < 150.0, "%s %d: la orbita (radio 2 km a 8 km) pasa a %.0f m" % [perfil, rumbo, paso])
			_comprobar(largo > 0.0 and dentro <= largo, "%s %d: dentro %.0f <= largo %.0f" % [perfil, rumbo, dentro, largo])
			for q in ruta:
				_comprobar(q.size() == 3 and q[2] >= 10, "%s %d: punto %s" % [perfil, rumbo, str(q)])
	# Cuentas con una ruta a mano: 16 km recto que pasa a 1 km.
	var r := [[-8000, 1000, 100], [8000, 1000, 100]]
	_comprobar(absf(Perfiles.largo(r) - 16000.0) < 1.0, "largo recto")
	_comprobar(absf(Perfiles.paso_minimo(r) - 1000.0) < 1.0, "paso recto")
	var esperado := 2.0 * sqrt(5200.0 * 5200.0 - 1000.0 * 1000.0)
	_comprobar(absf(Perfiles.largo_dentro(r, 5200.0) - esperado) < 120.0, "dentro del alcance %.0f (esperado %.0f)" % [Perfiles.largo_dentro(r, 5200.0), esperado])
	_comprobar(absf(Perfiles.rumbo_de_vista(r) - 0.0) < 0.5, "rumbo de vista %.1f" % Perfiles.rumbo_de_vista(r))
	print("perfiles: %s" % ("OK" if _fallas == 0 else "%d FALLAS" % _fallas))
	quit(0 if _fallas == 0 else 1)

func _comprobar(ok: bool, texto: String) -> void:
	if not ok:
		_fallas += 1
		print("FALLA: ", texto)
