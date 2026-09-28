extends Node3D
## Un puesto de tiro hecho con un modelo descargado (una cumbre rocosa, un
## claro de bosque, la ladera de un macizo). Los modelos de Sketchfab son
## dioramas de unos cientos de metros: se ponen alrededor del operador y el
## terreno procedural sigue desde sus bordes hasta el horizonte, donde vuelan
## las aeronaves.
##
## Al cargarlo:
##  - se escala a tamano real (datos/ambientes.json: los pinos ~20 m);
##  - se separan las mallas de suelo (grandes) de las de arboles y matas;
##  - el suelo se "rasteriza" en una grilla de alturas: con eso el misil sabe
##    si dio en tierra y las aeronaves no se meten en la loma;
##  - se elige el lugar del operador: alto, parejo y sin arboles encima, o el
##    que diga el json ("puesto": [u, v] en fraccion del modelo);
##  - se corre todo para que ese lugar quede en el origen y el pie del
##    modelo a la altura del terreno de alrededor.

const Modelos := preload("res://scripts/modelos.gd")
const N := 160

var nombre := ""
var radio := 0.0              # media diagonal: hasta ahi el terreno procedural queda llano
var rect := Rect2()           # huella del modelo en el mundo (x, z)
var altura_puesto := 0.0      # altura del suelo donde esta el operador

var _alt := PackedFloat32Array()
var _x0 := 0.0
var _z0 := 0.0
var _paso := 1.0
var _tam := Vector2.ONE        # tamano del modelo (x, z), para el puesto [u, v]


func construir(d: Dictionary) -> bool:
	nombre = str(d.get("nombre", ""))
	var modelo := Modelos.cargar(str(d.get("archivo", "")))
	if modelo == null:
		return false
	for prefijo in d.get("excluir", []):
		for n in modelo.find_children(str(prefijo) + "*", "", true, false):
			n.get_parent().remove_child(n)
			n.queue_free()
	var cont := Node3D.new()
	cont.scale = Vector3.ONE * float(d.get("escala", 1.0))
	cont.rotation_degrees.y = float(d.get("giro_deg", 0.0))
	add_child(cont)
	cont.add_child(modelo)

	# Suelo y arboles.
	var total := Modelos.caja_de(self)
	var huella_total := maxf(total.size.x * total.size.z, 0.001)
	var suelo := []
	var arboles := PackedVector2Array()
	var copas := PackedFloat32Array()    # altura de la copa de cada arbol
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var t := Modelos.transform_hasta(mi, self)
		var c := t * mi.mesh.get_aabb()
		var caras := mi.mesh.get_faces()
		if c.size.x * c.size.z >= 0.03 * huella_total and caras.size() >= 120:
			suelo.append([caras, t])
		else:
			arboles.append(Vector2(c.get_center().x, c.get_center().z))
			copas.append(c.end.y)
	if suelo.is_empty():
		push_warning("ambiente %s: no encontre el suelo" % nombre)
		return false

	_rasterizar(suelo, total)
	var base := _percentil(0.1)
	var puesto := _elegir_puesto(d.get("puesto", "auto"), arboles, copas, str(d.get("preferir", "alto")))
	altura_puesto = puesto.y - base
	# Correr: el puesto al origen y el pie del modelo a la altura 0.
	position = Vector3(-puesto.x, -base, -puesto.z)
	_x0 -= puesto.x
	_z0 -= puesto.z
	for i in _alt.size():
		if not is_nan(_alt[i]):
			_alt[i] -= base
	rect = Rect2(total.position.x - puesto.x, total.position.z - puesto.z, total.size.x, total.size.z)
	radio = maxf(maxf(absf(rect.position.x), absf(rect.end.x)), maxf(absf(rect.position.y), absf(rect.end.y))) * 1.42
	return true


## Altura del suelo del modelo en (x, z) del mundo; NAN si ahi no hay modelo.
func altura(x: float, z: float) -> float:
	var fx := (x - _x0) / _paso
	var fz := (z - _z0) / _paso
	if fx < 0.0 or fz < 0.0 or fx > N - 1 or fz > N - 1:
		return NAN
	var i := int(fx)
	var j := int(fz)
	var i1 := mini(i + 1, N - 1)
	var j1 := mini(j + 1, N - 1)
	var a := _alt[j * N + i]
	var b := _alt[j * N + i1]
	var c := _alt[j1 * N + i]
	var e := _alt[j1 * N + i1]
	if is_nan(a) or is_nan(b) or is_nan(c) or is_nan(e):
		# En el borde del modelo: la celda valida mas cercana.
		for v in [a, b, c, e]:
			if not is_nan(v):
				return v
		return NAN
	var u := fx - i
	var w := fz - j
	return lerpf(lerpf(a, b, u), lerpf(c, e, u), w)


func _rasterizar(suelo: Array, total: AABB) -> void:
	_paso = maxf(total.size.x, total.size.z) / float(N - 1)
	_tam = Vector2(total.size.x, total.size.z)
	_x0 = total.position.x
	_z0 = total.position.z
	_alt.resize(N * N)
	_alt.fill(NAN)
	for par in suelo:
		var caras: PackedVector3Array = par[0]
		var t: Transform3D = par[1]
		for k in range(0, caras.size() - 2, 3):
			_triangulo(t * caras[k], t * caras[k + 1], t * caras[k + 2])


func _triangulo(a: Vector3, b: Vector3, c: Vector3) -> void:
	var i0 := maxi(int(floor((minf(a.x, minf(b.x, c.x)) - _x0) / _paso)), 0)
	var i1 := mini(int(ceil((maxf(a.x, maxf(b.x, c.x)) - _x0) / _paso)), N - 1)
	var j0 := maxi(int(floor((minf(a.z, minf(b.z, c.z)) - _z0) / _paso)), 0)
	var j1 := mini(int(ceil((maxf(a.z, maxf(b.z, c.z)) - _z0) / _paso)), N - 1)
	var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(det) < 1e-9:
		return
	for j in range(j0, j1 + 1):
		var z := _z0 + j * _paso
		for i in range(i0, i1 + 1):
			var x := _x0 + i * _paso
			var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
			var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
			var l3 := 1.0 - l1 - l2
			if l1 < -0.01 or l2 < -0.01 or l3 < -0.01:
				continue
			var h := l1 * a.y + l2 * b.y + l3 * c.y
			var idx := j * N + i
			if is_nan(_alt[idx]) or h > _alt[idx]:
				_alt[idx] = h


func _percentil(p: float) -> float:
	var v := []
	for h in _alt:
		if not is_nan(h):
			v.append(h)
	if v.is_empty():
		return 0.0
	v.sort()
	return v[int(p * (v.size() - 1))]


## El lugar del operador, en coordenadas del modelo ya escalado.
func _elegir_puesto(pedido: Variant, arboles: PackedVector2Array, copas: PackedFloat32Array, preferir: String) -> Vector3:
	if pedido is Array and (pedido as Array).size() == 2:
		var x := _x0 + float(pedido[0]) * _tam.x
		var z := _z0 + float(pedido[1]) * _tam.y
		var h := _mas_cercana(x, z)
		return Vector3(x, h, z)
	var hmin := _percentil(0.02)
	var hmax := _percentil(0.98)
	var mejor := Vector3(_x0 + N * _paso * 0.5, 0.0, _z0 + N * _paso * 0.5)
	mejor.y = _mas_cercana(mejor.x, mejor.z)
	var puntaje := -INF
	var candidatos := []
	# En un bosque cerrado puede no haber lugar con 9 m libres de arboles y
	# suelo parejo: se va aflojando la exigencia hasta encontrar alguno.
	for exigencia in [[9.0, 22.0], [6.0, 28.0], [4.0, 35.0], [2.5, 45.0]]:
		candidatos = _candidatos(arboles, preferir, hmin, hmax, exigencia[0], exigencia[1])
		if candidatos.size() >= 5:
			break
	if candidatos.is_empty():
		return mejor
	# De los mejores, el de horizonte mas libre: para defensa aerea lo que
	# importa es ver el cielo cerca del horizonte en todas las direcciones.
	candidatos.sort_custom(func(a, b): return a[0] > b[0])
	var libre_elegido := 0.0
	for c in candidatos.slice(0, 300):
		var abierto := _horizonte_libre(c[1], arboles, copas)
		var s: float = c[0] + abierto * 4.0
		if s > puntaje:
			puntaje = s
			mejor = c[1]
			libre_elegido = abierto
	print("ambiente %s: horizonte libre %d%% (de %d candidatos)" % [nombre, int(libre_elegido * 100), mini(candidatos.size(), 300)])
	return mejor


## Lugares parejos, sin arboles a menos de `libre` metros, con su puntaje
## por altura (alto o bajo segun `preferir`) y cercania al centro.
func _candidatos(arboles: PackedVector2Array, preferir: String, hmin: float, hmax: float,
		libre: float, pendiente_deg: float) -> Array:
	var r := []
	var pendiente := tan(deg_to_rad(pendiente_deg)) * _paso
	for j in range(int(N * 0.15), int(N * 0.85), 2):
		for i in range(int(N * 0.15), int(N * 0.85), 2):
			var h := _alt[j * N + i]
			if is_nan(h):
				continue
			var parejo := true
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var v := _alt[(j + d.y) * N + i + d.x]
				if is_nan(v) or absf(v - h) > pendiente:
					parejo = false
					break
			if not parejo:
				continue
			var x := _x0 + i * _paso
			var z := _z0 + j * _paso
			var p2 := Vector2(x, z)
			var tapado := false
			for a in arboles:
				if a.distance_to(p2) < libre:
					tapado = true
					break
			if tapado:
				continue
			var alto := (h - hmin) / maxf(hmax - hmin, 0.01)
			var centro := Vector2(float(i) / N - 0.5, float(j) / N - 0.5).length()
			r.append([(alto if preferir == "alto" else (1.0 - alto)) * 0.7 - centro * 0.6, Vector3(x, h, z)])
	return r


## Fraccion de 16 rumbos en los que nada (suelo ni copas) tapa mas de 1
## grado sobre el horizonte, visto desde los ojos del operador: un blanco
## bajo y lejano se ve (y se le puede tirar) casi a ras del horizonte.
## Pesa mas el frente (+-100 grados del norte): por ahi vienen las amenazas
## en los escenarios.
func _horizonte_libre(p: Vector3, arboles: PackedVector2Array, copas: PackedFloat32Array) -> float:
	var ojo := p.y + Config.num("vista.altura_ojos_m", 1.7)
	var tope := tan(deg_to_rad(1.0))
	var libres := 0.0
	var total := 0.0
	for k in 16:
		var ang := TAU * k / 16.0
		var dir := Vector2(sin(ang), -cos(ang))
		var tapado := false
		var dist := _paso * 2.0
		while dist < N * _paso and not tapado:
			var q := Vector2(p.x, p.z) + dir * dist
			var i := int((q.x - _x0) / _paso)
			var j := int((q.y - _z0) / _paso)
			if i < 0 or j < 0 or i >= N or j >= N:
				break
			var h := _alt[j * N + i]
			if not is_nan(h) and (h - ojo) / dist > tope:
				tapado = true
			dist += _paso
		if not tapado:
			for a in arboles.size():
				var v := arboles[a] - Vector2(p.x, p.z)
				var dd := v.length()
				if dd > 1.0 and v.normalized().dot(dir) > 0.985 and (copas[a] - ojo) / dd > tope:
					tapado = true
					break
		var peso := 1.0 if absf(wrapf(rad_to_deg(ang), -180.0, 180.0)) <= 100.0 else 0.3
		total += peso
		if not tapado:
			libres += peso
	return libres / total


func _mas_cercana(x: float, z: float) -> float:
	var i := clampi(int(round((x - _x0) / _paso)), 0, N - 1)
	var j := clampi(int(round((z - _z0) / _paso)), 0, N - 1)
	for r in 20:
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				var ii := clampi(i + di, 0, N - 1)
				var jj := clampi(j + dj, 0, N - 1)
				if not is_nan(_alt[jj * N + ii]):
					return _alt[jj * N + ii]
	return 0.0
