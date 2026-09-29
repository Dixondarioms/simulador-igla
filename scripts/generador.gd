extends Control
## Generador de escenarios de la consola del instructor.
##
## A la izquierda los datos del escenario (nombre, misiles, clima, hora,
## ambiente) y sus aeronaves (modelo, amiga o enemiga, cuando aparece,
## bengalas). En el centro el mapa (mapa_rutas.gd) donde se dibuja la ruta
## de la aeronave elegida con el raton, o se genera con una ruta tipo
## (perfiles.gd) y despues se retoca. Debajo, lo que el instructor necesita
## saber de esa ruta: cuanto dura, cuanto tiempo pasa dentro del alcance
## del misil y a que distancia pasa del puesto.
##
## "Guardar" lo escribe en user://escenarios/ (aparece en la lista del
## menu); "Probar ahora" lo lanza sin guardar.

signal guardado(archivo: String)
signal probar(esc: Dictionary)
signal volver

const Perfiles := preload("res://scripts/perfiles.gd")
const Mapa := preload("res://scripts/mapa_rutas.gd")
const Cielo := preload("res://scripts/cielo.gd")
const Blanco := preload("res://scripts/blanco.gd")

var esc: Dictionary = {}

var _mapa
var _cargando := false
var _rng := RandomNumberGenerator.new()

var _nombre: LineEdit
var _descripcion: TextEdit
var _misiles: SpinBox
var _duracion: SpinBox
var _op_clima: OptionButton
var _op_hora: OptionButton
var _op_ambiente: OptionButton
var _op_tipo: OptionButton
var _lista: ItemList
var _a_nombre: LineEdit
var _a_modelo: OptionButton
var _a_amigo: CheckBox
var _a_retardo: SpinBox
var _a_bengalas: SpinBox
var _ficha: Label
var _perfil: OptionButton
var _rumbo: SpinBox
var _dist: SpinBox
var _paso: SpinBox
var _alt: SpinBox
var _sentido: OptionButton
var _p_titulo: Label
var _p_alt: SpinBox
var _info: Label
var _estado: Label


## base: el escenario a editar ({} = uno nuevo). Si viene de res:// se
## guarda como copia en user://escenarios.
func abrir(base: Dictionary) -> void:
	_rng.randomize()
	if base.is_empty():
		esc = {
			"nombre": "Escenario nuevo", "descripcion": "", "hora": "mediodia", "clima": "despejado",
			"ambiente": "campo", "misiles": 2, "duracion_max_s": 0,
			"blancos": [{"nombre": "Enemigo 1", "tipo": "helicoptero", "modelo": "mi24", "amigo": false,
					"retardo_s": 3, "ruta": Perfiles.generar("aproximacion", 0.0, 7000.0, 1500.0, 120.0)}],
		}
	else:
		esc = base.duplicate(true)
		if str(esc.get("_carpeta", "")) != "user":
			esc["nombre"] = str(esc.get("nombre", "")) + " (copia)"
			esc["archivo"] = ""
	if not (esc.get("hora") is String):
		esc["hora"] = Cielo.hora_de_numero(float(esc.get("hora", 12.0)))
	for b in esc.get("blancos", []):
		for i in b.get("ruta", []).size():
			var q: Array = b["ruta"][i]
			b["ruta"][i] = [int(q[0]), int(q[1]), int(q[2])]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fondo := ColorRect.new()
	fondo.color = Color(0.07, 0.09, 0.08)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 14)
	add_child(margen)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 14)
	margen.add_child(fila)

	# ---- izquierda: escenario y aeronaves
	var desliza := ScrollContainer.new()
	desliza.custom_minimum_size = Vector2(430, 0)
	desliza.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fila.add_child(desliza)
	var izq := VBoxContainer.new()
	izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	izq.add_theme_constant_override("separation", 6)
	desliza.add_child(izq)
	var t := Label.new()
	t.text = "Generador de escenarios"
	t.add_theme_font_size_override("font_size", 24)
	izq.add_child(t)

	# Tipo: el escenario completo de un tipo, listo para retocar.
	var gt := _grilla(izq)
	var tipos := []
	for k in Config.TIPOS:
		tipos.append([k, Config.TIPOS[k]])
	_op_tipo = _opcion(gt, "Tipo", tipos)
	_op_tipo.item_selected.connect(func(_i): esc["tipo"] = _valor(_op_tipo))
	var bt := HBoxContainer.new()
	izq.add_child(bt)
	bt.add_child(_boton("Armar escenario de este tipo", _armar_tipo))

	var g := _grilla(izq)
	_nombre = LineEdit.new()
	_fila(g, "Nombre", _nombre)
	_nombre.text_changed.connect(func(x): esc["nombre"] = x)
	_descripcion = TextEdit.new()
	_descripcion.custom_minimum_size = Vector2(0, 54)
	_descripcion.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_fila(g, "Descripcion", _descripcion)
	_descripcion.text_changed.connect(func(): esc["descripcion"] = _descripcion.text)
	_misiles = _spin(1, 8, 1, "")
	_fila(g, "Misiles", _misiles)
	_misiles.value_changed.connect(func(v): esc["misiles"] = int(v))
	_duracion = _spin(0, 900, 10, " s")
	_duracion.tooltip_text = "0 = se calcula sola con las rutas"
	_fila(g, "Duracion max.", _duracion)
	_duracion.value_changed.connect(_cambiar_duracion)
	_op_clima = _opcion(g, "Clima", Cielo.opciones_clima())
	_op_clima.item_selected.connect(func(_i): esc["clima"] = _valor(_op_clima))
	_op_hora = _opcion(g, "Hora", Cielo.opciones_hora())
	_op_hora.item_selected.connect(func(_i): esc["hora"] = _valor(_op_hora))
	_op_ambiente = _opcion(g, "Ambiente", Config.ambientes_disponibles())
	_op_ambiente.item_selected.connect(func(_i): esc["ambiente"] = _valor(_op_ambiente))

	izq.add_child(_seccion("Aeronaves"))
	_lista = ItemList.new()
	_lista.custom_minimum_size = Vector2(0, 110)
	_lista.item_selected.connect(_elegir)
	izq.add_child(_lista)
	var botones := HBoxContainer.new()
	izq.add_child(botones)
	botones.add_child(_boton("+ Enemigo", func(): _agregar(false)))
	botones.add_child(_boton("+ Amigo", func(): _agregar(true)))
	botones.add_child(_boton("Duplicar", _duplicar))
	botones.add_child(_boton("Quitar", _quitar))

	var ga := _grilla(izq)
	_a_nombre = LineEdit.new()
	_fila(ga, "Nombre", _a_nombre)
	_a_nombre.text_changed.connect(_cambiar_nombre)
	var modelos := []
	for m in Config.modelos_disponibles():
		modelos.append([m[0], "%s (%s)" % [m[1], m[2]]])
	_a_modelo = _opcion(ga, "Aeronave", modelos)
	_a_modelo.item_selected.connect(func(_i): _cambiar_modelo())
	_a_amigo = CheckBox.new()
	_a_amigo.text = "Amiga (responde al IFF)"
	_fila(ga, "", _a_amigo)
	_a_amigo.toggled.connect(_cambiar_amigo)
	_a_retardo = _spin(0, 600, 1, " s")
	_fila(ga, "Aparece a los", _a_retardo)
	_a_retardo.value_changed.connect(_cambiar_retardo)
	_a_bengalas = _spin(-1, 60, 1, "")
	_a_bengalas.tooltip_text = "-1 = las que trae la aeronave"
	_fila(ga, "Bengalas (-1 = propias)", _a_bengalas)
	_a_bengalas.value_changed.connect(func(v): _dato_bengalas(int(v)))
	_ficha = Label.new()
	_ficha.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ficha.add_theme_font_size_override("font_size", 12)
	_ficha.add_theme_color_override("font_color", Color(0.7, 0.76, 0.7))
	izq.add_child(_ficha)

	izq.add_child(_seccion("Ruta tipo (despues se puede retocar en el mapa)"))
	var gp := _grilla(izq)
	var perfiles := []
	for k in Perfiles.PERFILES:
		perfiles.append([k, Perfiles.PERFILES[k]])
	_perfil = _opcion(gp, "Perfil", perfiles)
	_rumbo = _spin(0, 359, 5, " grados")
	_fila(gp, "Viene desde el rumbo", _rumbo)
	_dist = _spin(1, 30, 0.5, " km")
	_dist.value = 8.0
	_fila(gp, "Aparece a", _dist)
	_paso = _spin(0, 10, 0.1, " km")
	_paso.value = 1.5
	_fila(gp, "Pasa a (o radio)", _paso)
	_alt = _spin(10, 5000, 10, " m")
	_alt.value = 150
	_fila(gp, "Altura", _alt)
	_sentido = _opcion(gp, "Sentido", [["d", "Hacia la derecha"], ["i", "Hacia la izquierda"]])
	var bp := HBoxContainer.new()
	izq.add_child(bp)
	bp.add_child(_boton("Generar ruta", _generar))
	bp.add_child(_boton("Ruta al azar", _azar))

	# ---- centro: mapa, punto elegido, tiempos, botones
	var centro := VBoxContainer.new()
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centro.add_theme_constant_override("separation", 6)
	fila.add_child(centro)
	_mapa = Mapa.new()
	_mapa.aeronaves = esc["blancos"]
	_mapa.semilla = int(esc.get("semilla", 11))
	_mapa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mapa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mapa.cambiado.connect(_ruta_cambiada)
	_mapa.punto_elegido.connect(_punto_elegido)
	centro.add_child(_mapa)
	var ayuda := Label.new()
	ayuda.text = "Clic: agregar punto al final.  Arrastrar: mover.  Clic derecho: borrar.  Mayus+clic sobre un tramo: insertar.  Rueda: escala."
	ayuda.add_theme_font_size_override("font_size", 12)
	ayuda.add_theme_color_override("font_color", Color(0.6, 0.7, 0.6))
	centro.add_child(ayuda)
	var fp := HBoxContainer.new()
	fp.add_theme_constant_override("separation", 8)
	centro.add_child(fp)
	_p_titulo = Label.new()
	_p_titulo.custom_minimum_size = Vector2(150, 0)
	fp.add_child(_p_titulo)
	_p_alt = _spin(5, 5000, 5, " m sobre el suelo")
	_p_alt.custom_minimum_size = Vector2(230, 0)
	fp.add_child(_p_alt)
	_p_alt.value_changed.connect(_cambiar_altura_punto)
	fp.add_child(_boton("Misma altura a toda la ruta", _altura_a_todos))
	fp.add_child(_boton("Borrar ruta", _borrar_ruta))
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	centro.add_child(_info)
	var fb := HBoxContainer.new()
	fb.add_theme_constant_override("separation", 10)
	centro.add_child(fb)
	fb.add_child(_boton("Guardar", _guardar))
	fb.add_child(_boton("Probar ahora", _probar))
	fb.add_child(_boton("Volver al menu", func(): volver.emit()))
	_estado = Label.new()
	_estado.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
	fb.add_child(_estado)

	# Cargar los datos.
	_cargando = true
	_nombre.text = str(esc.get("nombre", ""))
	_descripcion.text = str(esc.get("descripcion", ""))
	_misiles.value = int(esc.get("misiles", 2))
	_duracion.value = int(esc.get("duracion_max_s", 0))
	_seleccionar(_op_clima, str(esc.get("clima", "despejado")))
	_seleccionar(_op_hora, str(esc.get("hora", "mediodia")))
	_seleccionar(_op_ambiente, str(esc.get("ambiente", "campo")))
	_seleccionar(_op_tipo, Config.tipo_de(esc))
	_cargando = false
	_refrescar_lista()
	if _lista.item_count > 0:
		_lista.select(0)
		_elegir(0)


# ------------------------------------------------------------- aeronaves ---

func _blanco() -> Dictionary:
	var i: int = _mapa.seleccion if _mapa != null else -1
	var bl: Array = esc["blancos"]
	return bl[i] if i >= 0 and i < bl.size() else {}


func _dato(clave: String, valor: Variant) -> void:
	if _cargando:
		return
	var b := _blanco()
	if not b.is_empty():
		b[clave] = valor


func _cambiar_duracion(v: float) -> void:
	esc["duracion_max_s"] = int(v)
	_actualizar_info()


func _cambiar_nombre(x: String) -> void:
	_dato("nombre", x)
	_refrescar_lista()


func _cambiar_amigo(v: bool) -> void:
	_dato("amigo", v)
	_refrescar_lista()
	_mapa.queue_redraw()


func _cambiar_retardo(v: float) -> void:
	_dato("retardo_s", int(v))
	_actualizar_info()


func _ruta_cambiada() -> void:
	_refrescar_lista()
	_actualizar_info()


func _dato_bengalas(v: int) -> void:
	if _cargando:
		return
	var b := _blanco()
	if v < 0:
		b.erase("bengalas")
	else:
		b["bengalas"] = v


func _refrescar_lista() -> void:
	var sel: int = _mapa.seleccion if _mapa != null else 0
	_lista.clear()
	for b in esc["blancos"]:
		var md := Config.modelo_para(str(b.get("tipo", "helicoptero")), str(b.get("modelo", "")))
		_lista.add_item("%s  [%s]  %s, %d puntos" % [str(b.get("nombre", "")), str(md.get("nombre", "")),
				"amiga" if b.get("amigo", false) else "enemiga", b.get("ruta", []).size()])
		_lista.set_item_custom_fg_color(_lista.item_count - 1, Color(0.5, 0.8, 1.0) if b.get("amigo", false) else Color(1.0, 0.6, 0.55))
	if sel >= 0 and sel < _lista.item_count:
		_lista.select(sel)


func _elegir(i: int) -> void:
	_mapa.seleccion = i
	_mapa.punto_sel = -1
	var b := _blanco()
	_cargando = true
	_a_nombre.text = str(b.get("nombre", ""))
	var md := Config.modelo_para(str(b.get("tipo", "helicoptero")), str(b.get("modelo", "")))
	_seleccionar(_a_modelo, str(md.get("_id", "")))
	_a_amigo.button_pressed = bool(b.get("amigo", false))
	_a_retardo.value = float(b.get("retardo_s", 0))
	_a_bengalas.value = int(b.get("bengalas", -1))
	_cargando = false
	_ficha.text = Blanco.ficha(md)
	var ruta: Array = b.get("ruta", [])
	if not ruta.is_empty():
		_alt.value = float(ruta[0][2])
		_mapa.altura_nueva = float(ruta[-1][2])
	else:
		_mapa.altura_nueva = 150.0 if md.get("clase", "") == "helicoptero" else 400.0
	_punto_elegido(-1)
	_actualizar_info()
	_mapa.queue_redraw()


func _cambiar_modelo() -> void:
	if _cargando:
		return
	var id := _valor(_a_modelo)
	var md := Config.modelo_para("", id)
	var b := _blanco()
	b["modelo"] = id
	b["tipo"] = str(md.get("clase", "helicoptero"))
	b.erase("velocidad_mps")    # la velocidad es la de la aeronave
	_ficha.text = Blanco.ficha(md)
	_refrescar_lista()
	_actualizar_info()


func _agregar(amigo: bool) -> void:
	var bl: Array = esc["blancos"]
	var n := 1
	for b in bl:
		if bool(b.get("amigo", false)) == amigo:
			n += 1
	var nuevo := {"nombre": ("Amigo %d" if amigo else "Enemigo %d") % n, "tipo": "helicoptero", "modelo": "mi24" if not amigo else "ah64",
			"amigo": amigo, "retardo_s": 5 * bl.size(), "ruta": []}
	nuevo["ruta"] = Perfiles.generar("cruce", _rng.randf_range(-60.0, 60.0), 7000.0, 2500.0, 150.0, _rng.randf() < 0.5)
	bl.append(nuevo)
	_refrescar_lista()
	_lista.select(bl.size() - 1)
	_elegir(bl.size() - 1)


func _duplicar() -> void:
	var b := _blanco()
	if b.is_empty():
		return
	var c: Dictionary = b.duplicate(true)
	c["nombre"] = str(b.get("nombre", "")) + " bis"
	c["retardo_s"] = int(b.get("retardo_s", 0)) + 10
	esc["blancos"].append(c)
	_refrescar_lista()
	_lista.select(esc["blancos"].size() - 1)
	_elegir(esc["blancos"].size() - 1)


func _quitar() -> void:
	var i: int = _mapa.seleccion
	if i < 0 or i >= esc["blancos"].size():
		return
	esc["blancos"].remove_at(i)
	var j := mini(i, esc["blancos"].size() - 1)
	_mapa.seleccion = j
	_refrescar_lista()
	if j >= 0:
		_lista.select(j)
		_elegir(j)
	_actualizar_info()
	_mapa.queue_redraw()


# ------------------------------------------------------------------ tipos ---

## Arma un escenario completo del tipo elegido: aeronaves de la clase que
## corresponde (al azar entre las disponibles), rutas acordes, condiciones.
## Cada vez sale distinto; despues se retoca a mano.
func _armar_tipo() -> void:
	var tipo := _valor(_op_tipo)
	var helis := []
	var aviones := []
	for m in Config.modelos_disponibles():
		if str(Config.modelos[m[0]].get("archivo", "")) == "":
			continue
		(helis if m[2] == "helicoptero" else aviones).append(m[0])
	if helis.is_empty():
		helis = ["helicoptero_simple"]
	if aviones.is_empty():
		aviones = ["avion_simple"]
	var bl := []
	var hora := "mediodia"
	var clima: String = ["despejado", "poco_nuboso", "nublado"][_rng.randi() % 3]
	var ambiente := "campo"
	var misiles := 2
	match tipo:
		"helicopteros":
			bl.append(_aeronave(helis, false, "emergente", 3))
			if _rng.randf() < 0.6:
				bl.append(_aeronave(helis, false, "aproximacion", 30))
		"aviones":
			bl.append(_aeronave(aviones, false, ["cruce", "pasada", "aproximacion"][_rng.randi() % 3], 5))
			if _rng.randf() < 0.5:
				bl.append(_aeronave(aviones, false, "cruce", 40))
		"mixto":
			bl.append(_aeronave(helis, false, "emergente", 3))
			bl.append(_aeronave(aviones, false, "cruce", 35))
		"iff":
			var amigo_heli := _rng.randf() < 0.5
			bl.append(_aeronave(helis if amigo_heli else aviones, true, "cruce", 3))
			bl.append(_aeronave(aviones if amigo_heli else helis, false, "aproximacion", 25))
			if _rng.randf() < 0.4:
				bl.append(_aeronave(helis, true, "pasada", 50))
		"nocturno":
			hora = "noche"
			clima = ["despejado", "poco_nuboso"][_rng.randi() % 2]
			if Config.ambientes.has("bosque"):
				ambiente = "bosque"
			bl.append(_aeronave(helis, false, ["cruce", "aproximacion"][_rng.randi() % 2], 3))
		"saturacion":
			misiles = 4
			bl.append(_aeronave(helis, false, "emergente", 3))
			bl.append(_aeronave(aviones, false, "cruce", 20))
			bl.append(_aeronave(helis, false, "aproximacion", 35))
			bl.append(_aeronave(aviones, false, "pasada", 55))
	# Nombres ordenados: Enemigo 1, 2... Amigo 1...
	var n_e := 0
	var n_a := 0
	for b in bl:
		if b["amigo"]:
			n_a += 1
			b["nombre"] = "Amigo %d" % n_a
		else:
			n_e += 1
			b["nombre"] = "Enemigo %d" % n_e
	esc["blancos"] = bl
	esc["tipo"] = tipo
	esc["hora"] = hora
	esc["clima"] = clima
	esc["ambiente"] = ambiente
	esc["misiles"] = misiles
	esc["duracion_max_s"] = 0
	esc["nombre"] = "%s (generado)" % Config.TIPOS[tipo]
	esc["descripcion"] = "Escenario de tipo %s armado por el generador." % Config.TIPOS[tipo].to_lower()
	_mapa.aeronaves = esc["blancos"]
	_cargando = true
	_nombre.text = esc["nombre"]
	_descripcion.text = esc["descripcion"]
	_misiles.value = misiles
	_duracion.value = 0
	_seleccionar(_op_clima, clima)
	_seleccionar(_op_hora, hora)
	_seleccionar(_op_ambiente, ambiente)
	_cargando = false
	_mapa.seleccion = 0
	_refrescar_lista()
	_lista.select(0)
	_elegir(0)
	_estado.text = "Escenario de tipo %s armado: retoque lo que quiera y guarde." % Config.TIPOS[tipo].to_lower()


## Una aeronave con una ruta del perfil pedido, con rumbo, distancia y
## altura al azar dentro de lo razonable para su clase.
func _aeronave(ids: Array, amigo: bool, perfil: String, retardo: int) -> Dictionary:
	var id: String = ids[_rng.randi() % ids.size()]
	var md := Config.modelo_para("", id)
	var avion := str(md.get("clase", "")) == "avion"
	var rumbo := fposmod(float(_rng.randi_range(-70, 70)), 360.0)
	var dist := _rng.randf_range(10000.0, 13000.0) if avion else _rng.randf_range(6500.0, 9000.0)
	var paso := _rng.randf_range(1200.0, 3500.0) if perfil != "pasada" else _rng.randf_range(200.0, 1200.0)
	var alt := _rng.randf_range(200.0, 600.0) if avion else _rng.randf_range(40.0, 180.0)
	return {"nombre": "", "tipo": str(md.get("clase", "helicoptero")), "modelo": id, "amigo": amigo,
			"retardo_s": retardo, "ruta": Perfiles.generar(perfil, rumbo, dist, paso, alt, _rng.randf() < 0.5)}


# ------------------------------------------------------------------ rutas ---

func _generar() -> void:
	var b := _blanco()
	if b.is_empty():
		return
	b["ruta"] = Perfiles.generar(_valor(_perfil), _rumbo.value, _dist.value * 1000.0, _paso.value * 1000.0,
			_alt.value, _valor(_sentido) == "d")
	_mapa.punto_sel = -1
	_mapa.altura_nueva = _alt.value
	_refrescar_lista()
	_actualizar_info()
	_mapa.queue_redraw()


func _azar() -> void:
	var b := _blanco()
	if b.is_empty():
		return
	var a := Perfiles.aleatoria(_rng, str(b.get("tipo", "helicoptero")))
	_seleccionar(_perfil, a["perfil"])
	_rumbo.value = snappedf(a["rumbo_deg"], 5.0)
	_dist.value = snappedf(a["distancia_m"] / 1000.0, 0.5)
	_paso.value = snappedf(a["paso_m"] / 1000.0, 0.1)
	_alt.value = snappedf(a["altura_m"], 10.0)
	_seleccionar(_sentido, "d" if a["derecha"] else "i")
	_generar()


func _punto_elegido(k: int) -> void:
	var ruta: Array = _blanco().get("ruta", [])
	_cargando = true
	if k >= 0 and k < ruta.size():
		_p_titulo.text = "Punto %d de %d" % [k + 1, ruta.size()]
		_p_alt.editable = true
		_p_alt.value = float(ruta[k][2])
	else:
		_p_titulo.text = "Ningun punto elegido"
		_p_alt.editable = false
	_cargando = false


func _cambiar_altura_punto(v: float) -> void:
	if _cargando:
		return
	var ruta: Array = _blanco().get("ruta", [])
	var k: int = _mapa.punto_sel
	if k >= 0 and k < ruta.size():
		ruta[k][2] = int(v)
		_mapa.altura_nueva = v
		_mapa.queue_redraw()
		_actualizar_info()


func _altura_a_todos() -> void:
	var ruta: Array = _blanco().get("ruta", [])
	for q in ruta:
		q[2] = int(_p_alt.value if _p_alt.editable else _alt.value)
	_mapa.queue_redraw()
	_actualizar_info()


func _borrar_ruta() -> void:
	var b := _blanco()
	if not b.is_empty():
		b["ruta"] = []
		_mapa.punto_sel = -1
		_punto_elegido(-1)
		_refrescar_lista()
		_actualizar_info()
		_mapa.queue_redraw()


## Los tiempos de la ruta elegida y la duracion del ejercicio.
func _actualizar_info() -> void:
	if _info == null:
		return
	var b := _blanco()
	var ruta: Array = b.get("ruta", [])
	var lineas := PackedStringArray()
	if ruta.size() >= 2:
		var v := _velocidad(b)
		var largo := Perfiles.largo(ruta)
		var dentro := Perfiles.largo_dentro(ruta, Config.num("alcance.max_m", 5200.0))
		lineas.append("%s: recorrido %.1f km a %d m/s = %d s. Dentro del alcance del misil: %d s. Pasa a %.1f km del puesto." % [
				str(b.get("nombre", "")), largo / 1000.0, int(v), int(largo / v), int(dentro / v), Perfiles.paso_minimo(ruta) / 1000.0])
		if dentro <= 0.0:
			lineas.append("Ojo: esta ruta nunca entra en el alcance del misil.")
	elif not b.is_empty():
		lineas.append("%s: la ruta necesita al menos 2 puntos (clic en el mapa o 'Generar ruta')." % str(b.get("nombre", "")))
	lineas.append("Duracion del ejercicio: %d s%s." % [_duracion_total(), " (calculada)" if int(esc.get("duracion_max_s", 0)) <= 0 else ""])
	_info.text = "\n".join(lineas)


func _velocidad(b: Dictionary) -> float:
	if b.has("velocidad_mps"):
		return float(b["velocidad_mps"])
	var md := Config.modelo_para(str(b.get("tipo", "helicoptero")), str(b.get("modelo", "")))
	return maxf(float(md.get("rendimiento", {}).get("velocidad_mps", 60.0)), 1.0)


func _duracion_total() -> int:
	if int(esc.get("duracion_max_s", 0)) > 0:
		return int(esc["duracion_max_s"])
	var t := 60.0
	for b in esc["blancos"]:
		var ruta: Array = b.get("ruta", [])
		if ruta.size() >= 2:
			t = maxf(t, float(b.get("retardo_s", 0)) + Perfiles.largo(ruta) / _velocidad(b) + 40.0)
	return int(ceil(t / 10.0) * 10.0)


# ---------------------------------------------------------- guardar/probar ---

## El escenario listo para usar (o "" si falta algo, con el motivo en pantalla).
func _armar() -> Dictionary:
	var e: Dictionary = esc.duplicate(true)
	if str(e.get("nombre", "")).strip_edges() == "":
		_estado.text = "Falta el nombre del escenario."
		return {}
	var blancos := []
	for b in e["blancos"]:
		if b.get("ruta", []).size() >= 2:
			blancos.append(b)
	if blancos.is_empty():
		_estado.text = "Hace falta al menos una aeronave con una ruta de 2 puntos o mas."
		return {}
	e["blancos"] = blancos
	e["duracion_max_s"] = _duracion_total()
	# Mirar al empezar hacia donde pasa la primera aeronave enemiga.
	var guia: Dictionary = blancos[0]
	for b in blancos:
		if not b.get("amigo", false):
			guia = b
			break
	e["vista_inicial"] = {"yaw": wrapf(Perfiles.rumbo_de_vista(guia["ruta"]), -180.0, 180.0), "pitch": 3}
	return e


func _guardar() -> void:
	var e := _armar()
	if e.is_empty():
		return
	var archivo := Config.guardar_escenario(e)
	if archivo == "":
		_estado.text = "No se pudo guardar."
		return
	esc["archivo"] = archivo
	esc["_carpeta"] = "user"
	_estado.text = "Guardado como %s" % archivo
	guardado.emit(archivo)


func _probar() -> void:
	var e := _armar()
	if e.is_empty():
		return
	if str(e.get("archivo", "")) == "":
		e["archivo"] = "generado.json"
	probar.emit(e)


# ----------------------------------------------------------------- piezas ---

func _grilla(padre: Control) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 4)
	padre.add_child(g)
	return g


func _fila(g: GridContainer, titulo: String, control: Control) -> void:
	var l := Label.new()
	l.text = titulo
	g.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(control)


func _spin(minimo: float, maximo: float, paso: float, sufijo: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.suffix = sufijo
	return s


func _opcion(g: GridContainer, titulo: String, items: Array) -> OptionButton:
	var o := OptionButton.new()
	var ids := []
	for it in items:
		o.add_item(str(it[1]))
		ids.append(str(it[0]))
	o.set_meta("ids", ids)
	_fila(g, titulo, o)
	return o


func _valor(o: OptionButton) -> String:
	var ids: Array = o.get_meta("ids")
	return str(ids[o.selected]) if o.selected >= 0 and o.selected < ids.size() else ""


func _seleccionar(o: OptionButton, id: String) -> void:
	var ids: Array = o.get_meta("ids")
	var i := ids.find(id)
	if i >= 0:
		o.select(i)


func _seccion(texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_color_override("font_color", Color(0.55, 0.85, 0.6))
	l.add_theme_font_size_override("font_size", 13)
	return l


func _boton(texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, 32)
	b.pressed.connect(accion)
	return b
