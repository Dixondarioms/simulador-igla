extends RefCounted
## Tema tactico de la consola del instructor.
##
## Cuatro estilos de texto (variaciones de tipo de Label):
##   Telemetria   numeros que cambian cada fotograma (azimut, altura, tiempos):
##                fuente monoespaciada + digitos tabulares ("tnum"), asi cada
##                cifra ocupa lo mismo y el texto no tiembla de costado.
##   Encabezado   titulos de paneles: fuente tecnica (Rajdhani).
##   Advertencia  "BLANCO ENGANCHADO" y avisos: Rajdhani grande, ambar.
##   LCD          contadores (misiles, segundos de la fuente): 7 segmentos.
##   Seccion      rotulos chicos de seccion.
##
## Las fuentes van en fuentes/ (ver README): ShareTechMono-Regular.ttf,
## Rajdhani-SemiBold.ttf (o -Bold / -Medium), DSEG7Classic-Bold.ttf. Si no
## estan, se usan fuentes del sistema parecidas (Consolas, Bahnschrift).
##
## El brillo de fosforo sale de colores HDR (componentes > 1) en el texto y
## del glow del entorno 2D de la ventana (consola.gd: use_hdr_2d + un
## WorldEnvironment con fondo "canvas").

const VERDE := Color(0.45, 1.75, 0.6)          # HDR: > 1 brilla con el glow
const VERDE_TENUE := Color(0.45, 0.95, 0.55)
const AMBAR := Color(1.9, 1.15, 0.25)
const ROJO := Color(1.9, 0.45, 0.35)
const BLANCO := Color(0.92, 0.96, 0.92)

static var _tema: Theme
static var mono: Font
static var tecnica: Font
static var tecnica_negrita: Font
static var lcd: Font


static func crear() -> Theme:
	if _tema != null:
		return _tema
	mono = _fuente(["res://fuentes/ShareTechMono-Regular.ttf"], ["Share Tech Mono", "Consolas", "Cascadia Mono", "Courier New", "monospace"], 0)
	tecnica = _fuente(["res://fuentes/Rajdhani-Medium.ttf", "res://fuentes/Rajdhani-SemiBold.ttf", "res://fuentes/Rajdhani-Regular.ttf"],
			["Rajdhani", "Bahnschrift", "Segoe UI", "Arial"], 500)
	tecnica_negrita = _fuente(["res://fuentes/Rajdhani-Bold.ttf", "res://fuentes/Rajdhani-SemiBold.ttf"],
			["Rajdhani", "Bahnschrift SemiBold", "Segoe UI Semibold", "Arial"], 700)
	lcd = _fuente(["res://fuentes/DSEG7Classic-Bold.ttf", "res://fuentes/DSEG7Classic-Regular.ttf"],
			["DSEG7 Classic", "Consolas", "Courier New"], 700)

	var t := Theme.new()
	t.default_font = tecnica
	t.default_font_size = 16

	_variacion(t, "Telemetria", mono, 15, VERDE_TENUE, 3)
	_variacion(t, "Encabezado", tecnica_negrita, 21, BLANCO, 2)
	_variacion(t, "Advertencia", tecnica_negrita, 28, AMBAR, 4)
	_variacion(t, "LCD", lcd, 20, AMBAR, 0)
	_variacion(t, "Seccion", tecnica_negrita, 14, VERDE, 2)
	# Botones y listas con la fuente tecnica.
	for tipo in ["Button", "OptionButton", "ItemList", "LineEdit", "CheckBox", "RichTextLabel", "SpinBox", "TextEdit", "PopupMenu"]:
		t.set_font("font", tipo, tecnica)
	t.set_font("normal_font", "RichTextLabel", tecnica)
	t.set_font("bold_font", "RichTextLabel", tecnica_negrita)
	t.set_font("mono_font", "RichTextLabel", mono)
	_tema = t
	return t


static func _variacion(t: Theme, nombre: String, fuente: Font, tam: int, color: Color, contorno: int) -> void:
	t.set_type_variation(nombre, "Label")
	t.set_font("font", nombre, fuente)
	t.set_font_size("font_size", nombre, tam)
	t.set_color("font_color", nombre, color)
	# Contorno oscuro: se lee sobre el radar y sobre las camaras.
	t.set_constant("outline_size", nombre, contorno)
	t.set_color("font_outline_color", nombre, Color(0, 0, 0, 0.85))


## La primera fuente de archivo que exista; si no, una del sistema. Siempre
## envuelta en una FontVariation con digitos tabulares ("tnum": todos los
## numeros del mismo ancho) y sin ligaduras.
static func _fuente(archivos: Array, sistema: Array, peso: int) -> Font:
	var base: Font = null
	for a in archivos:
		var ruta := str(a)
		if ResourceLoader.exists(ruta):
			base = load(ruta) as Font
		elif FileAccess.file_exists(ProjectSettings.globalize_path(ruta)):
			var f := FontFile.new()
			if f.load_dynamic_font(ProjectSettings.globalize_path(ruta)) == OK:
				base = f
		if base != null:
			break
	if base == null:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(sistema)
		if peso > 0:
			s.font_weight = peso
		base = s
	var v := FontVariation.new()
	v.base_font = base
	var ts := TextServerManager.get_primary_interface()
	v.opentype_features = {ts.name_to_tag("tnum"): 1, ts.name_to_tag("liga"): 0}
	return v


## Si las fuentes del README estan en fuentes/ (para avisar en la consola).
static func fuentes_propias() -> bool:
	return FileAccess.file_exists(ProjectSettings.globalize_path("res://fuentes/ShareTechMono-Regular.ttf"))
