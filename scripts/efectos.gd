extends RefCounted
## Efectos fabricados en codigo, sin archivos de imagen: la textura suave de
## las estelas y las explosiones en el aire o en tierra.

static var _banda: Texture2D


## Una franja blanca con los bordes difuminados: pegada a lo ancho de una
## cinta hace que parezca humo y no una tira de papel.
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


## Bola de fuego, fogonazo de luz y nube de humo que se deshace.
static func explosion(padre: Node, pos: Vector3, radio: float) -> void:
	var raiz := Node3D.new()
	padre.add_child(raiz)
	raiz.global_position = pos

	var esfera := SphereMesh.new()
	esfera.radius = 1.0
	esfera.height = 2.0
	esfera.radial_segments = 16
	esfera.rings = 8

	var fuego := StandardMaterial3D.new()
	fuego.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fuego.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fuego.albedo_color = Color(1.0, 0.62, 0.22, 1.0)
	var bola := MeshInstance3D.new()
	bola.mesh = esfera
	bola.material_override = fuego
	bola.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bola.scale = Vector3.ONE * 0.1
	raiz.add_child(bola)

	var gris := StandardMaterial3D.new()
	gris.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gris.albedo_color = Color(0.18, 0.17, 0.16, 0.85)
	gris.roughness = 1.0
	var humo := MeshInstance3D.new()
	humo.mesh = esfera
	humo.material_override = gris
	humo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	humo.scale = Vector3.ONE * 0.1
	raiz.add_child(humo)

	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.7, 0.35)
	luz.omni_range = radio * 12.0
	luz.light_energy = 10.0
	raiz.add_child(luz)

	var tw := raiz.create_tween().set_parallel(true)
	tw.tween_property(bola, "scale", Vector3.ONE * radio, 0.25)
	tw.tween_property(fuego, "albedo_color:a", 0.0, 0.5).set_delay(0.2)
	tw.tween_property(luz, "light_energy", 0.0, 0.5)
	tw.tween_property(humo, "scale", Vector3.ONE * radio * 2.5, 5.0).set_delay(0.1)
	tw.tween_property(humo, "position", Vector3(0, radio * 1.5, 0), 6.0)
	tw.tween_property(gris, "albedo_color:a", 0.0, 5.0).set_delay(1.0)
	tw.chain().tween_callback(raiz.queue_free)
