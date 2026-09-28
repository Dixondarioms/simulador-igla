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
static func aeronave(ruta: String, giro_deg: float, longitud_m: float) -> Node3D:
	var modelo := cargar(ruta)
	if modelo == null:
		return null
	var pivote := Node3D.new()
	var giro := Node3D.new()
	giro.rotation_degrees.y = giro_deg
	pivote.add_child(giro)
	giro.add_child(modelo)
	var caja := caja_de(pivote)
	if caja.size.z > 0.01:
		var escala := longitud_m / caja.size.z
		giro.scale = Vector3.ONE * escala
		giro.position = -caja.get_center() * escala
	pivote.set_meta("envergadura", caja.size.x * (longitud_m / maxf(caja.size.z, 0.01)))
	return pivote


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
