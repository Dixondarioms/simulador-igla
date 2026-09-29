extends RefCounted
## Carga de los modelos GLB descargados (aeronaves y ambientes).
##
## Si Godot ya importo el archivo (lanzar_igla.bat corre la importacion la
## primera vez), se usa la escena importada: carga en un momento y con las
## texturas comprimidas. Si no, se lee el GLB en el momento con GLTFDocument:
## tarda mas, pero funciona igual.
##
## Ojo: GLTFDocument.generate_scene deja las mallas como
## ImporterMeshInstance3D, que NO se dibujan; hay que pasarlas a
## MeshInstance3D (_convertir).


static func cargar(ruta: String) -> Node3D:
	if ResourceLoader.exists(ruta):
		var escena: Variant = ResourceLoader.load(ruta)
		if escena is PackedScene:
			return (escena as PackedScene).instantiate() as Node3D
	var absoluta := ProjectSettings.globalize_path(ruta)
	if not FileAccess.file_exists(absoluta):
		return null
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	if doc.append_from_file(absoluta, estado) != OK:
		push_warning("no se pudo leer " + ruta)
		return null
	var raiz := doc.generate_scene(estado) as Node3D
	if raiz != null:
		_convertir(raiz)
	return raiz


## Una aeronave lista para colgar de un blanco: mirando a -Z, centrada en su
## caja y escalada a su largo real (el de los modelos de Sketchfab es
## cualquiera). Devuelve null si el archivo no esta.
##   excluir: prefijos de nodos a quitar (fondos, pisos que trae el modelo)
##   rotores: [[nodo, "arriba" | "lado", rad/s], ...] para hacerlos girar
## En la meta "rotores" del pivote quedan [bisagra, eje, rad/s].
static func aeronave(ruta: String, giro_deg: float, longitud_m: float,
		excluir: Array = [], rotores: Array = []) -> Node3D:
	var modelo := cargar(ruta)
	if modelo == null:
		return null
	for prefijo in excluir:
		for n in modelo.find_children(str(prefijo) + "*", "", true, false):
			if is_instance_valid(n) and n.get_parent() != null:
				n.get_parent().remove_child(n)
				n.free()
	var pivote := Node3D.new()
	var giro := Node3D.new()
	giro.rotation_degrees.y = giro_deg
	pivote.add_child(giro)
	giro.add_child(modelo)
	var caja := caja_de(pivote)
	var escala := 1.0
	if caja.size.z > 0.000001:
		escala = longitud_m / caja.size.z
		giro.scale = Vector3.ONE * escala
		giro.position = -caja.get_center() * escala
	pivote.set_meta("envergadura", caja.size.x * escala)
	pivote.set_meta("alto", caja.size.y * escala)
	var lista := []
	for r in rotores:
		var n := modelo.find_child(str(r[0]), true, false) as Node3D
		if n == null:
			push_warning("%s: no hay rotor '%s'" % [ruta.get_file(), r[0]])
			continue
		var eje_avion := Vector3.RIGHT if str(r[1]) == "lado" else Vector3.UP
		lista.append(_bisagra(n, pivote, eje_avion) + [float(r[2])])
	pivote.set_meta("rotores", lista)
	return pivote


## Cuelga el rotor de un nodo nuevo puesto en el centro de sus palas: el
## origen de estos nodos suele estar en cualquier parte (el del modelo), y
## girarlo ahi lo haria dar vueltas alrededor del fuselaje. Devuelve
## [bisagra, eje de giro en el sistema del padre].
static func _bisagra(n: Node3D, pivote: Node3D, eje_avion: Vector3) -> Array:
	var padre := n.get_parent() as Node3D
	var caja := caja_de(n)
	var centro := n.transform * caja.get_center()
	var bisagra := Node3D.new()
	bisagra.name = str(n.name) + "_eje"
	bisagra.position = centro
	var i := n.get_index()
	padre.remove_child(n)
	# Sin esto, Godot avisa que el owner (el nodo raiz del GLB importado)
	# queda inconsistente: aca no se guarda escena, el owner no hace falta.
	n.owner = null
	padre.add_child(bisagra)
	padre.move_child(bisagra, i)
	bisagra.add_child(n)
	n.transform = Transform3D(Basis(), -centro) * n.transform
	var a_pivote := transform_hasta(padre, pivote)
	var eje := (a_pivote.basis.inverse() * eje_avion).normalized()
	return [bisagra, eje]


## La caja de todas las mallas bajo `raiz`, en el sistema de `raiz`. Sirve
## tambien fuera del arbol de escena (no usa global_transform).
static func caja_de(raiz: Node3D) -> AABB:
	var caja := AABB()
	var primera := true
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := transform_hasta(mi, raiz)
		var c := t * mi.mesh.get_aabb()
		caja = c if primera else caja.merge(c)
		primera = false
	return caja


static func transform_hasta(n: Node3D, raiz: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != raiz and p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	if p == raiz:
		return t
	return t


static func _convertir(n: Node) -> void:
	for h in n.get_children():
		_convertir(h)
	if n.get_class() != "ImporterMeshInstance3D":
		return
	var mi := MeshInstance3D.new()
	mi.name = n.name
	mi.transform = n.get("transform")
	var im: Variant = n.get("mesh")
	if im != null:
		mi.mesh = im.get_mesh()
	var skin: Variant = n.get("skin")
	if skin != null:
		mi.skin = skin
	var padre := n.get_parent()
	var i := n.get_index()
	padre.remove_child(n)
	padre.add_child(mi)
	padre.move_child(mi, i)
	for h in n.get_children():
		n.remove_child(h)
		mi.add_child(h)
	n.free()
