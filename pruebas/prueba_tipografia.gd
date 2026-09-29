extends SceneTree
## Prueba del tema tactico de la consola (scripts/tema.gd): que cargue una
## sola vez, que cada variacion de texto (Telemetria, Encabezado, Advertencia,
## LCD, Seccion) tenga la fuente, el tamano, el color y el contorno que pide
## el diseno, y que los numeros queden con digitos tabulares (para que no
## tiemblen de costado al cambiar de cifra).
##   Godot --headless --path . -s pruebas/prueba_tipografia.gd

const Tema := preload("res://scripts/tema.gd")

var _fallas := 0

func _initialize() -> void:
	var t := Tema.crear()
	_comprobar(t is Theme, "Tema.crear() devuelve un Theme")
	_comprobar(Tema.crear() == t, "Tema.crear() es un singleton (misma instancia)")

	for f in [Tema.mono, Tema.tecnica, Tema.tecnica_negrita, Tema.lcd]:
		_comprobar(f is Font, "fuente cargada")
		_comprobar(_tabular(f), "digitos tabulares activados en " + str(f))

	_variacion(t, "Telemetria", Tema.mono, 15, Tema.VERDE_TENUE, 3)
	_variacion(t, "Encabezado", Tema.tecnica_negrita, 21, Tema.BLANCO, 2)
	_variacion(t, "Advertencia", Tema.tecnica_negrita, 28, Tema.AMBAR, 4)
	_variacion(t, "LCD", Tema.lcd, 20, Tema.AMBAR, 0)
	_variacion(t, "Seccion", Tema.tecnica_negrita, 14, Tema.VERDE, 2)

	for tipo in ["Button", "OptionButton", "ItemList", "LineEdit", "CheckBox", "RichTextLabel", "SpinBox", "TextEdit", "PopupMenu"]:
		_comprobar(t.get_font("font", tipo) == Tema.tecnica, "%s usa la fuente tecnica" % tipo)
	_comprobar(t.get_font("normal_font", "RichTextLabel") == Tema.tecnica, "RichTextLabel normal usa tecnica")
	_comprobar(t.get_font("bold_font", "RichTextLabel") == Tema.tecnica_negrita, "RichTextLabel negrita usa tecnica_negrita")
	_comprobar(t.get_font("mono_font", "RichTextLabel") == Tema.mono, "RichTextLabel monoespaciado usa mono")

	var hay_archivo := FileAccess.file_exists(ProjectSettings.globalize_path("res://fuentes/ShareTechMono-Regular.ttf"))
	_comprobar(Tema.fuentes_propias() == hay_archivo, "fuentes_propias() coincide con si esta el archivo")

	print("tipografia: %s" % ("OK" if _fallas == 0 else "%d FALLAS" % _fallas))
	quit(0 if _fallas == 0 else 1)


func _variacion(t: Theme, nombre: String, fuente: Font, tam: int, color: Color, contorno: int) -> void:
	_comprobar(t.get_type_list().has(nombre), "existe la variacion %s" % nombre)
	_comprobar(t.get_font("font", nombre) == fuente, "%s: fuente correcta" % nombre)
	_comprobar(t.get_font_size("font_size", nombre) == tam, "%s: tamano %d" % [nombre, tam])
	_comprobar(t.get_color("font_color", nombre) == color, "%s: color" % nombre)
	_comprobar(t.get_constant("outline_size", nombre) == contorno, "%s: contorno %d" % [nombre, contorno])
	_comprobar(t.get_color("font_outline_color", nombre) == Color(0, 0, 0, 0.85), "%s: color del contorno" % nombre)


## Digitos tabulares ("tnum") activados y ligaduras ("liga") desactivadas.
func _tabular(f: Font) -> bool:
	if not (f is FontVariation):
		return false
	var carac: Dictionary = (f as FontVariation).opentype_features
	var ts := TextServerManager.get_primary_interface()
	return carac.get(ts.name_to_tag("tnum"), 0) == 1 and carac.get(ts.name_to_tag("liga"), -1) == 0


func _comprobar(ok: bool, texto: String) -> void:
	if not ok:
		_fallas += 1
		print("FALLA: ", texto)
