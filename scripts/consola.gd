extends Window
## La consola del instructor: una ventana aparte, pensada para el segundo
## monitor (la proyeccion va en el otro). Tiene tres paginas:
##
##  menu        operador, escenario, clima, hora, cielo, ambiente y en que
##              monitor va cada cosa
##  ejercicio   estado del lanzador (tapa, fuente, buscador, captura, IFF,
##              misil), el radar, una camara telescopio sobre el blanco, el
##              espejo de la proyeccion (o la camara del misil cuando vuela),
##              el registro de eventos y un lanzador virtual para probar sin
##              el facsimil
##  resultados  el puntaje y los errores
##
## Las teclas que se aprietan con la consola en primer plano se reenvian al
## lanzador (T, B, F, Espacio...) y al instructor (P, M, C, X, Esc).

signal iniciar(escenario: Dictionary, opciones: Dictionary, operador: String, demostracion: bool)
signal calibrar(opciones: Dictionary)
signal pantallas_cambiadas(proyeccion: int, consola: int, completa: bool)
signal repetir
signal salir
signal escenarios_cambiados(archivo: String)
signal vista_previa(escenario: Dictionary, opciones: Dictionary)
signal cerrar_vista_previa

const Radar := preload("res://scripts/radar.gd")
const Blanco := preload("res://scripts/blanco.gd")
const Generador := preload("res://scripts/generador.gd")
const Mapa := preload("res://scripts/mapa_rutas.gd")
const Perfiles := preload("res://scripts/perfiles.gd")
const Tema := preload("res://scripts/tema.gd")
const Cielo := preload("res://scripts/cielo.gd")

const VERDE := Color(0.25, 0.85, 0.35)
const AMBAR := Color(1.0, 0.7, 0.15)
const ROJO := Color(1.0, 0.3, 0.25)
const APAGADO := Color(0.22, 0.25, 0.24)

var mundo = null
var pagina := ""

var _raiz: Control
var _escenarios: Array = []
var _opciones_previas: Dictionary = {}
var _operador := ""
var _puesto: Dictionary = {}

# Menu.
var _lista: ItemList
var _descripcion: Label
var _nombre: LineEdit
var _op_clima: OptionButton
var _op_hora: OptionButton
var _op_cielo: OptionButton
var _op_ambiente: OptionButton
var _op_proy: OptionButton
var _op_cons: OptionButton
var _chk_completa: CheckBox
var _estado_facsimil: Label
var _caja_aeronaves: VBoxContainer
var _eleccion := {}              # indice del blanco -> id de aeronave elegida
var _desde_generador: Dictionary = {}   # escenario que se esta probando desde el generador
var generador = null                    # la pagina del generador, si esta abierta
var _op_tipo: OptionButton
var _visibles: Array = []               # indices de _escenarios que muestra la lista
var _elegido := -1                      # indice en _escenarios
var _mapa_previa
var _ficha_previa: Label
var _btn_previa: Button
var _cont_previa: SubViewportContainer
var _cam_previa: Camera3D
var _previa = null                      # el mundo de la vista previa 3D, si esta abierta

# Ejercicio.
var _titulo: Label
var _condiciones: Label
var _lamparas := {}
var _captura: Label
var _captura_caja: StyleBoxFlat
var _bcu: ProgressBar
var _bcu_txt: Label
var _senal: ProgressBar
var _senal_txt: Label
var _misil_txt: Label
var _lcd_misiles: Label
var _lcd_bcu: Label
var _registro: RichTextLabel
var _radar
var _cam_tele: Camera3D
var _tele_txt: Label
var _cam_2: Camera3D                 # vista del operador (centro)
var _cam2_txt: Label
var _cam_misil: Camera3D             # recuadro detras del misil
var _cam_misil_txt: Label
var _cont_misil: SubViewportContainer
var _virtuales := {}
var _refresco := 0.0
var _ultimo_punto := Vector3.ZERO    # donde cayo la ultima aeronave
var _t_ultimo := -100.0
var _nombre_ultimo := ""

# Resultados: repaso cronologico.
var _repaso_eventos: Array = []
var _repaso_indice := 0
var _repaso_lista: ItemList
var _repaso_paso: Label
var _repaso_detalle: RichTextLabel


func _init() -> void:
	title = "Simulador Igla - Consola del instructor"
	min_size = Vector2i(1100, 680)
	size = Vector2i(1400, 820)
	close_requested.connect(func(): salir.emit())


func _ready() -> void:
	# Brillo de fosforo: la ventana dibuja en HDR y un entorno propio con
	# fondo "canvas" le aplica glow a lo que pase de 1 (los colores HDR del
	# tema). Mundo 3D propio para que ese entorno no toque la escena; las
	# camaras de la consola apuntan al mundo del ejercicio a mano.
	use_hdr_2d = true
	own_world_3d = true
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 0.7)
	env.set_glow_level(3, 0.4)
	we.environment = env
	add_child(we)
	_raiz = Control.new()
	_raiz.theme = Tema.crear()
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_raiz)
	window_input.connect(_reenviar)


func _process(dt: float) -> void:
	if pagina == "menu" and _estado_facsimil != null:
		_estado_facsimil.text = _texto_facsimil()
		if _previa != null and is_instance_valid(_previa) and _previa.vista != null and _previa.vista.camara != null:
			_cam_previa.global_transform = _previa.vista.camara.global_transform
			_cam_previa.fov = _previa.vista.camara.fov
	elif pagina == "ejercicio" and mundo != null and is_instance_valid(mundo):
		_refresco -= dt
		if _refresco <= 0.0:
			_refresco = 0.1
			_actualizar_estado()
		_mover_camaras()


# ------------------------------------------------------------------ menu ---

func mostrar_menu(escenarios: Array, previas: Dictionary, operador: String, puesto: Dictionary) -> void:
	pagina = "menu"
	_desde_generador = {}
	mundo = null
	_escenarios = escenarios
	_opciones_previas = previas
	_operador = operador
	_puesto = puesto
	var vb := _pagina("Simulador Igla - entrenamiento del operador")

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 28)
	fila.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(fila)

	var izq := VBoxContainer.new()
	izq.custom_minimum_size = Vector2(520, 0)
	fila.add_child(izq)
	izq.add_child(_etiqueta("Operador"))
	_nombre = LineEdit.new()
	_nombre.text = operador
	_nombre.placeholder_text = "Nombre y grado"
	izq.add_child(_nombre)
	var ft := HBoxContainer.new()
	ft.add_theme_constant_override("separation", 8)
	izq.add_child(ft)
	ft.add_child(_etiqueta("Escenario   tipo:"))
	var tipos := [["_todos", "Todos"]]
	for k in Config.TIPOS:
		tipos.append([k, Config.TIPOS[k]])
	tipos.append(["_propios", "Propios (del generador)"])
	_op_tipo = OptionButton.new()
	_op_tipo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids_tipo := []
	for t in tipos:
		_op_tipo.add_item(str(t[1]))
		ids_tipo.append(str(t[0]))
	_op_tipo.set_meta("ids", ids_tipo)
	_op_tipo.select(maxi(ids_tipo.find(str(previas.get("_tipo", "_todos"))), 0))
	_op_tipo.item_selected.connect(func(_i): _llenar_lista())
	ft.add_child(_op_tipo)
	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(0, 150)
	_lista.item_selected.connect(func(i): _al_elegir(_visibles[i]))
	_lista.item_activated.connect(func(_i): _empezar(false))
	izq.add_child(_lista)
	_descripcion = Label.new()
	_descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_descripcion.custom_minimum_size = Vector2(0, 50)
	izq.add_child(_descripcion)
	izq.add_child(_seccion("Aeronaves del escenario (cada una con su rendimiento)"))
	var desliza := ScrollContainer.new()
	desliza.custom_minimum_size = Vector2(0, 230)
	desliza.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	izq.add_child(desliza)
	_caja_aeronaves = VBoxContainer.new()
	_caja_aeronaves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caja_aeronaves.add_theme_constant_override("separation", 6)
	desliza.add_child(_caja_aeronaves)

	var previa := VBoxContainer.new()
	previa.custom_minimum_size = Vector2(430, 0)
	previa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	previa.size_flags_stretch_ratio = 1.4
	previa.add_theme_constant_override("separation", 6)
	fila.add_child(previa)
	previa.add_child(_seccion("Vista previa"))
	_mapa_previa = Mapa.new()
	_mapa_previa.editable = false
	_mapa_previa.custom_minimum_size = Vector2(380, 340)
	_mapa_previa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	previa.add_child(_mapa_previa)
	_ficha_previa = Label.new()
	_ficha_previa.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ficha_previa.add_theme_font_size_override("font_size", 13)
	previa.add_child(_ficha_previa)
	_btn_previa = _boton("Vista previa 3D en la proyeccion", _alternar_previa)
	previa.add_child(_btn_previa)
	_cont_previa = SubViewportContainer.new()
	_cont_previa.stretch = true
	_cont_previa.custom_minimum_size = Vector2(430, 242)
	_cont_previa.visible = false
	previa.add_child(_cont_previa)
	var sv := SubViewport.new()
	sv.size = Vector2i(430, 242)
	sv.world_3d = get_tree().root.world_3d
	_cont_previa.add_child(sv)
	_cam_previa = Camera3D.new()
	_cam_previa.far = 30000.0
	sv.add_child(_cam_previa)

	var der := VBoxContainer.new()
	der.custom_minimum_size = Vector2(420, 0)
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	der.add_theme_constant_override("separation", 8)
	fila.add_child(der)
	der.add_child(_seccion("Condiciones"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	der.add_child(g)
	_op_clima = _opcion(g, "Clima", Cielo.opciones_clima(), str(previas.get("clima", "")), "Como el escenario")
	_op_hora = _opcion(g, "Hora", Cielo.opciones_hora(), str(previas.get("hora", "")), "Como el escenario")
	var pans := [["", "Procedural (nubes animadas)"]]
	for p in Cielo.panoramas():
		pans.append([p, "Panorama: " + str(p).get_basename()])
	_op_cielo = _opcion(g, "Cielo", pans, str(previas.get("panorama", "")), "")
	_op_ambiente = _opcion(g, "Ambiente", Config.ambientes_disponibles(), str(previas.get("ambiente", "")), "Como el escenario")

	der.add_child(_seccion("Pantallas"))
	var g2 := GridContainer.new()
	g2.columns = 2
	g2.add_theme_constant_override("h_separation", 12)
	der.add_child(g2)
	var pantallas := []
	for i in DisplayServer.get_screen_count():
		var t := DisplayServer.screen_get_size(i)
		pantallas.append([str(i), "Monitor %d (%dx%d)%s" % [i + 1, t.x, t.y, " principal" if i == DisplayServer.get_primary_screen() else ""]])
	_op_proy = _opcion(g2, "Proyeccion", pantallas, str(puesto.get("proyeccion", 0)), "")
	_op_cons = _opcion(g2, "Consola", pantallas, str(puesto.get("consola", 0)), "")
	_chk_completa = CheckBox.new()
	_chk_completa.text = "Proyeccion a pantalla completa"
	_chk_completa.button_pressed = bool(puesto.get("completa", true))
	der.add_child(_chk_completa)
	der.add_child(_boton("Aplicar pantallas", func():
		pantallas_cambiadas.emit(int(_valor(_op_proy)), int(_valor(_op_cons)), _chk_completa.button_pressed)))

	der.add_child(_seccion("Catalogo de aeronaves"))
	var catalogo := RichTextLabel.new()
	catalogo.bbcode_enabled = true
	catalogo.custom_minimum_size = Vector2(0, 260)
	catalogo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	catalogo.add_theme_font_size_override("normal_font_size", 12)
	catalogo.add_theme_font_size_override("bold_font_size", 13)
	var lineas := PackedStringArray()
	for mdl in Config.modelos_disponibles():
		lineas.append("[b]%s[/b]  [color=#aab8aa]%s[/color]" % [mdl[1], Blanco.ficha(Config.modelo_para("", mdl[0]))])
	catalogo.text = "
".join(lineas)
	der.add_child(catalogo)
	der.add_child(_seccion("Sin facsimil"))
	var ayuda := Label.new()
	ayuda.text = "Raton sobre la proyeccion: apuntar.  T tapa, B fuente, F IFF, N selector,\nderecho/Espacio gatillo 1a, izquierdo/Intro disparo.\nO los botones del lanzador virtual de esta consola."
	ayuda.add_theme_color_override("font_color", Color(0.72, 0.78, 0.72))
	ayuda.add_theme_font_size_override("font_size", 13)
	der.add_child(ayuda)

	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 10)
	vb.add_child(botones)
	botones.add_child(_boton("Iniciar", func(): _empezar(false)))
	botones.add_child(_boton("Demostracion (piloto automatico)", func(): _empezar(true)))
	botones.add_child(_boton("Calibrar facsimil", func(): calibrar.emit(_opciones())))
	botones.add_child(_boton("Nuevo escenario", func(): mostrar_generador({})))
	botones.add_child(_boton("Editar escenario", _editar_elegido))
	botones.add_child(_boton("Borrar escenario", _borrar_elegido))
	botones.add_child(_boton("Salir", func(): salir.emit()))
	_estado_facsimil = _etiqueta(_texto_facsimil())
	vb.add_child(_estado_facsimil)

	_elegido = -1
	for k in escenarios.size():
		if escenarios[k].get("archivo") == previas.get("_escenario", ""):
			_elegido = k
	_llenar_lista()
	if _previa != null:
		previa_abierta(_previa)


## La lista segun el tipo elegido (Todos, Helicopteros, ..., Propios).
func _llenar_lista() -> void:
	var filtro := _valor(_op_tipo)
	_lista.clear()
	_visibles.clear()
	for k in _escenarios.size():
		var e: Dictionary = _escenarios[k]
		var tipo := Config.tipo_de(e)
		var propio: bool = e.get("_carpeta", "") == "user"
		if filtro == "_propios" and not propio:
			continue
		if filtro != "_todos" and filtro != "_propios" and tipo != filtro:
			continue
		_visibles.append(k)
		_lista.add_item("%s   (%s)%s" % [str(e.get("nombre", e["archivo"])), Config.TIPOS.get(tipo, tipo), "  [propio]" if propio else ""])
	if _visibles.is_empty():
		_descripcion.text = "No hay escenarios de este tipo. Arme uno con 'Nuevo escenario'."
		_mapa_previa.aeronaves = []
		_mapa_previa.queue_redraw()
		_ficha_previa.text = ""
		return
	var i := maxi(_visibles.find(_elegido), 0)
	_lista.select(i)
	_al_elegir(_visibles[i])


func _escenario_elegido() -> Dictionary:
	return _escenarios[_elegido] if _elegido >= 0 and _elegido < _escenarios.size() else {}


## Mapa de rutas y ficha del escenario elegido (con las aeronaves que se
## hayan cambiado en los desplegables).
func _actualizar_previa() -> void:
	var esc := _escenario_elegido()
	if esc.is_empty() or _mapa_previa == null:
		return
	var blancos: Array = (esc.get("blancos", []) as Array).duplicate(true)
	var lineas := PackedStringArray()
	var alcance := Config.num("alcance.max_m", 5200.0)
	for i in blancos.size():
		var b: Dictionary = blancos[i]
		var id := str(_eleccion.get(str(i), ""))
		var md := Config.modelo_para(str(b.get("tipo", "helicoptero")), id if id != "" else str(b.get("modelo", "")))
		var v := float(md.get("rendimiento", {}).get("velocidad_mps", 60.0))
		if b.has("velocidad_mps") and id == "":
			v = float(b["velocidad_mps"])
		var ruta: Array = b.get("ruta", [])
		lineas.append("%s  %s (%s): aparece a los %d s, %d s dentro del alcance, pasa a %.1f km" % [
				"AMIGO" if b.get("amigo", false) else "ENEMIGO", str(b.get("nombre", "")), str(md.get("nombre", "")),
				int(b.get("retardo_s", 0)), int(Perfiles.largo_dentro(ruta, alcance) / maxf(v, 1.0)), Perfiles.paso_minimo(ruta) / 1000.0])
	_mapa_previa.aeronaves = blancos
	_mapa_previa.semilla = int(esc.get("semilla", 11))
	_mapa_previa.queue_redraw()
	var o := _opciones()
	var hora: Variant = o.get("hora", esc.get("hora", 12.0))
	var clave_hora: String = hora if hora is String else Cielo.hora_de_numero(float(hora))
	var hora_txt := str(Cielo.HORAS.get(clave_hora, {}).get("nombre", clave_hora))
	var clima := str(o.get("clima", esc.get("clima", "despejado")))
	var amb := str(o.get("ambiente", esc.get("ambiente", "campo")))
	_ficha_previa.text = "Tipo: %s.  %s, %s.  Ambiente: %s.  Misiles: %d.  Duracion maxima: %d s.\n%s" % [
			Config.TIPOS.get(Config.tipo_de(esc), ""), str(Cielo.CLIMAS.get(clima, {}).get("nombre", clima)), hora_txt.to_lower(),
			str(Config.ambientes.get(amb, {}).get("nombre", amb)), int(esc.get("misiles", 1)), int(esc.get("duracion_max_s", 300)),
			"\n".join(lineas)]


func _alternar_previa() -> void:
	if _previa != null:
		cerrar_vista_previa.emit()
		return
	var esc := _escenario_elegido()
	if esc.is_empty():
		return
	var o := _opciones()
	o["aeronaves"] = _eleccion.duplicate()
	vista_previa.emit(esc, o)


## Llamadas desde principal.gd cuando la vista previa 3D se abre o se cierra.
func previa_abierta(m) -> void:
	_previa = m
	if _cont_previa != null and is_instance_valid(_cont_previa):
		_cont_previa.visible = true
		_btn_previa.text = "Cerrar vista previa"


func previa_cerrada() -> void:
	_previa = null
	if _cont_previa != null and is_instance_valid(_cont_previa):
		_cont_previa.visible = false
		_btn_previa.text = "Vista previa 3D en la proyeccion"


## Solo los escenarios propios (los del generador, en user://escenarios);
## los que vienen con el simulador no se borran.
func _borrar_elegido() -> void:
	var sel := _lista.get_selected_items()
	if sel.is_empty():
		return
	var e := _escenario_elegido()
	if e.get("_carpeta", "") != "user":
		_descripcion.text = "Los escenarios que vienen con el simulador no se pueden borrar. Use 'Editar escenario' para hacer una copia propia."
		return
	var dialogo := ConfirmationDialog.new()
	dialogo.title = "Borrar escenario"
	dialogo.dialog_text = "Borrar el escenario \"%s\"?
No se puede deshacer." % str(e.get("nombre", ""))
	dialogo.ok_button_text = "Borrar"
	dialogo.cancel_button_text = "Cancelar"
	add_child(dialogo)
	dialogo.confirmed.connect(func():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://escenarios/" + str(e["archivo"])))
		escenarios_cambiados.emit(""))
	dialogo.visibility_changed.connect(func():
		if not dialogo.visible:
			dialogo.queue_free())
	dialogo.popup_centered()


func _editar_elegido() -> void:
	var sel := _lista.get_selected_items()
	if not sel.is_empty() and not _escenario_elegido().is_empty():
		mostrar_generador(_escenario_elegido())


# ------------------------------------------------------------- generador ---

## El generador de escenarios (generador.gd). base = {} para uno nuevo.
func mostrar_generador(base: Dictionary) -> void:
	pagina = "generador"
	mundo = null
	for k in _raiz.get_children():
		k.queue_free()
	_estado_facsimil = null
	var g := Generador.new()
	g.abrir(base)
	_raiz.add_child(g)
	generador = g
	g.volver.connect(func(): mostrar_menu(_escenarios, _opciones_previas, _operador, _puesto))
	g.guardado.connect(func(archivo): escenarios_cambiados.emit(archivo))
	g.probar.connect(func(e):
		_desde_generador = g.esc.duplicate(true)
		iniciar.emit(e, {"_escenario": e.get("archivo", "")}, _operador, false))


func actualizar_escenarios(escenarios: Array) -> void:
	_escenarios = escenarios


func _al_elegir(i: int) -> void:
	if _previa != null and i != _elegido:
		cerrar_vista_previa.emit()
	_elegido = i
	var esc: Dictionary = _escenarios[i]
	_descripcion.text = str(esc.get("descripcion", ""))
	# Si se vuelve al mismo escenario, se recuerda lo elegido la vez anterior.
	_eleccion = {}
	if _opciones_previas.get("_escenario", "") == esc.get("archivo"):
		_eleccion = (_opciones_previas.get("aeronaves", {}) as Dictionary).duplicate()
	for k in _caja_aeronaves.get_children():
		k.queue_free()
	var disponibles := Config.modelos_disponibles()
	var n := 0
	for d in esc.get("blancos", []):
		var indice := n
		n += 1
		var por_defecto := Config.modelo_para(str(d.get("tipo", "helicoptero")), str(d.get("modelo", "")))
		var fila := VBoxContainer.new()
		var arriba := HBoxContainer.new()
		arriba.add_theme_constant_override("separation", 8)
		fila.add_child(arriba)
		var titulo := _etiqueta("%s (%s)" % [str(d.get("nombre", "Aeronave %d" % n)), "amigo" if d.get("amigo", false) else "enemigo"])
		titulo.custom_minimum_size = Vector2(190, 0)
		titulo.add_theme_color_override("font_color", Color(0.45, 0.75, 1.0) if d.get("amigo", false) else Color(1.0, 0.55, 0.5))
		arriba.add_child(titulo)
		var o := OptionButton.new()
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ids := [""]
		o.add_item("Del escenario: " + str(por_defecto.get("nombre", "")))
		var clase_ant := ""
		for m in disponibles:
			if m[2] != clase_ant:
				clase_ant = m[2]
				o.add_separator("Helicopteros" if clase_ant == "helicoptero" else "Aviones")
				ids.append("")
			o.add_item(str(m[1]))
			ids.append(str(m[0]))
		o.set_meta("ids", ids)
		var actual := str(_eleccion.get(str(indice), ""))
		o.select(maxi(ids.find(actual), 0) if actual != "" else 0)
		arriba.add_child(o)
		var ficha := Label.new()
		ficha.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ficha.add_theme_font_size_override("font_size", 12)
		ficha.add_theme_color_override("font_color", Color(0.7, 0.76, 0.7))
		fila.add_child(ficha)
		var mostrar := func(sel: int) -> void:
			var id: String = ids[sel] if sel >= 0 and sel < ids.size() else ""
			if id == "":
				_eleccion.erase(str(indice))
				ficha.text = Blanco.ficha(por_defecto)
			else:
				_eleccion[str(indice)] = id
				ficha.text = Blanco.ficha(Config.modelo_para("", id))
		o.item_selected.connect(mostrar)
		o.item_selected.connect(func(_s): _actualizar_previa())
		mostrar.call(o.selected)
		_caja_aeronaves.add_child(fila)
	_actualizar_previa()


func _opciones() -> Dictionary:
	var o := {}
	for par in [["clima", _op_clima], ["hora", _op_hora], ["panorama", _op_cielo], ["ambiente", _op_ambiente]]:
		var v := _valor(par[1])
		if v != "":
			o[par[0]] = v
	return o


func _empezar(demostracion: bool) -> void:
	var sel := _lista.get_selected_items()
	if sel.is_empty():
		return
	var esc := _escenario_elegido()
	if esc.is_empty():
		return
	var o := _opciones()
	o["_escenario"] = esc["archivo"]
	o["_tipo"] = _valor(_op_tipo)
	o["aeronaves"] = _eleccion.duplicate()
	iniciar.emit(esc, o, _nombre.text.strip_edges(), demostracion)


func _texto_facsimil() -> String:
	if Entrada.imu_activa():
		return "Facsimil conectado: IMU a %.0f Hz" % Entrada.frecuencia_imu
	if Entrada.hardware_conectado():
		return "Facsimil conectado, pero sin datos de la IMU"
	return "Facsimil no detectado: se usan raton, teclado y el lanzador virtual de la consola"


# ------------------------------------------------------------- ejercicio ---

func mostrar_ejercicio(m) -> void:
	pagina = "ejercicio"
	mundo = m
	_lamparas.clear()
	_virtuales.clear()
	for k in _raiz.get_children():
		k.queue_free()
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.08, 0.07)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.add_child(fondo)
	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 10)
	_raiz.add_child(margen)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	margen.add_child(fila)

	# --- Izquierda: estado del lanzador y controles.
	var izq := VBoxContainer.new()
	izq.custom_minimum_size = Vector2(380, 0)
	izq.add_theme_constant_override("separation", 6)
	fila.add_child(izq)
	_titulo = _etiqueta("")
	_titulo.theme_type_variation = "Encabezado"
	izq.add_child(_titulo)
	_condiciones = _etiqueta("")
	_condiciones.add_theme_color_override("font_color", Color(0.7, 0.76, 0.7))
	_condiciones.add_theme_font_size_override("font_size", 13)
	_condiciones.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	izq.add_child(_condiciones)

	izq.add_child(_seccion("LANZADOR"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	izq.add_child(g)
	for n in ["TUBO", "TAPA", "FUENTE", "BUSCADOR", "SELECTOR", "IFF", "MISILES", "FACSIMIL"]:
		_lamparas[n] = _lampara(g)
	# Contadores de 7 segmentos.
	var lcds := HBoxContainer.new()
	lcds.add_theme_constant_override("separation", 12)
	izq.add_child(lcds)
	_lcd_misiles = _lcd(lcds, "MISILES")
	_lcd_bcu = _lcd(lcds, "BCU s")

	_bcu_txt = _etiqueta("Fuente (BCU)")
	_bcu_txt.theme_type_variation = "Telemetria"
	izq.add_child(_bcu_txt)
	_bcu = ProgressBar.new()
	_bcu.max_value = Config.num("bcu.vida_s", 45.0)
	_bcu.show_percentage = false
	_bcu.custom_minimum_size = Vector2(0, 14)
	izq.add_child(_bcu)

	var caja := PanelContainer.new()
	_captura_caja = StyleBoxFlat.new()
	_captura_caja.set_corner_radius_all(6)
	_captura_caja.set_content_margin_all(10)
	caja.add_theme_stylebox_override("panel", _captura_caja)
	_captura = Label.new()
	_captura.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_captura.theme_type_variation = "Advertencia"
	caja.add_child(_captura)
	izq.add_child(caja)

	_senal_txt = _etiqueta("Senal IR")
	_senal_txt.theme_type_variation = "Telemetria"
	izq.add_child(_senal_txt)
	_senal = ProgressBar.new()
	_senal.max_value = 2.0
	_senal.show_percentage = false
	_senal.custom_minimum_size = Vector2(0, 14)
	izq.add_child(_senal)
	_misil_txt = _etiqueta("")
	_misil_txt.theme_type_variation = "Telemetria"
	_misil_txt.add_theme_color_override("font_color", Tema.AMBAR)
	izq.add_child(_misil_txt)

	izq.add_child(_seccion("LANZADOR VIRTUAL (sin facsimil)"))
	var gv := GridContainer.new()
	gv.columns = 3
	gv.add_theme_constant_override("h_separation", 6)
	gv.add_theme_constant_override("v_separation", 6)
	izq.add_child(gv)
	_virtual(gv, "tapa", "TAPA\nretirar", true)
	_virtual(gv, "bcu", "FUENTE\nactivar", false)
	_virtual(gv, "iff", "IFF\ninterrogar", false)
	_virtual(gv, "g1", "GATILLO 1a\nbuscador", true)
	_virtual(gv, "g2", "DISPARO\n2a etapa", false)
	_virtual(gv, "modo", "SELECTOR\nencuentro", true)

	izq.add_child(_seccion("INSTRUCTOR"))
	var gi := GridContainer.new()
	gi.columns = 3
	gi.add_theme_constant_override("h_separation", 6)
	gi.add_theme_constant_override("v_separation", 6)
	izq.add_child(gi)
	for par in [["Pausa (P)", KEY_P], ["Vista (M)", KEY_M], ["Calibrar (C)", KEY_C], ["Recentrar (X)", KEY_X], ["Terminar (Esc)", KEY_ESCAPE]]:
		var b := _boton(par[0], func(): mundo.tecla(par[1]))
		b.focus_mode = Control.FOCUS_NONE
		gi.add_child(b)

	# --- Centro: lo que ve el operador, en grande, con su mira. Si hay un
	# misil en vuelo, su camara aparece en un recuadro en la esquina.
	var centro := VBoxContainer.new()
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(centro)
	var r2 := _camara(centro, true)
	_cam_2 = r2[0]
	_cam2_txt = r2[1]
	var vista_op: SubViewportContainer = r2[2]
	var mira := MiraConsola.new()
	mira.consola = self
	vista_op.add_child(mira)
	var r3 := _camara(vista_op)
	_cam_misil = r3[0]
	_cam_misil_txt = r3[1]
	_cont_misil = r3[2]
	_cont_misil.custom_minimum_size = Vector2(320, 180)
	_cont_misil.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cont_misil.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cont_misil.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cont_misil.position -= Vector2(10, 10)
	_cont_misil.visible = false

	# --- Derecha: telescopio, radar y registro.
	var der := VBoxContainer.new()
	der.custom_minimum_size = Vector2(400, 0)
	der.add_theme_constant_override("separation", 4)
	fila.add_child(der)
	var r1 := _camara(der)
	_cam_tele = r1[0]
	_cam_tele.cull_mask = 0xFFFFF & ~2   # sin estelas (capa 2)
	# Recorta lo cercano: una rama delante del puesto no tapa el blanco.
	_cam_tele.near = 30.0
	if m.cielo.es_noche:
		_cam_tele.environment = _vision_nocturna(m.cielo.entorno)
	_tele_txt = r1[1]
	_radar = Radar.new()
	_radar.mundo = m
	_radar.custom_minimum_size = Vector2(400, 400)
	der.add_child(_radar)
	var nota := _etiqueta("Rueda del raton sobre el radar: alcance 6 / 12 / 20 km")
	nota.add_theme_font_size_override("font_size", 12)
	nota.add_theme_color_override("font_color", Color(0.5, 0.6, 0.5))
	der.add_child(nota)
	der.add_child(_seccion("REGISTRO"))
	_registro = RichTextLabel.new()
	_registro.bbcode_enabled = true
	_registro.scroll_following = true
	_registro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_registro.custom_minimum_size = Vector2(0, 120)
	_registro.add_theme_font_size_override("normal_font_size", 13)
	_registro.focus_mode = Control.FOCUS_NONE
	der.add_child(_registro)
	m.evaluacion.evento.connect(_al_evento)
	_actualizar_estado()


## De noche el telescopio es un intensificador de imagen: todo verde y
## mucho mas claro.
func _vision_nocturna(base: Environment) -> Environment:
	var env := base.duplicate() as Environment
	env.ambient_light_energy = 5.0
	env.background_energy_multiplier = 4.0
	env.tonemap_exposure = 5.0
	env.fog_enabled = false
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.0
	env.adjustment_contrast = 1.25
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.0, 0.03, 0.0), Color(0.55, 1.0, 0.5)])
	var t := GradientTexture1D.new()
	t.gradient = g
	env.adjustment_color_correction = t
	return env


## Un visor de 7 segmentos con su rotulo.
func _lcd(padre: Control, rotulo: String) -> Label:
	var caja := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.035, 0.03)
	s.set_border_width_all(1)
	s.border_color = Color(0.25, 0.3, 0.25)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(6)
	caja.add_theme_stylebox_override("panel", s)
	padre.add_child(caja)
	var v := VBoxContainer.new()
	caja.add_child(v)
	var r := Label.new()
	r.text = rotulo
	r.theme_type_variation = "Seccion"
	r.add_theme_font_size_override("font_size", 11)
	v.add_child(r)
	var l := Label.new()
	l.theme_type_variation = "LCD"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(110, 0)
	v.add_child(l)
	return l


func _lampara(padre: Control) -> Array:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(4)
	s.set_content_margin_all(6)
	s.bg_color = APAGADO
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(182, 0)
	var l := Label.new()
	l.theme_type_variation = "Telemetria"
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Tema.BLANCO)
	p.add_child(l)
	padre.add_child(p)
	return [s, l]


func _encender(nombre: String, texto: String, color: Color) -> void:
	var l: Array = _lamparas[nombre]
	(l[0] as StyleBoxFlat).bg_color = color.darkened(0.45) if color != APAGADO else APAGADO
	(l[1] as Label).text = nombre + ": " + texto


func _virtual(padre: Control, nombre: String, texto: String, alterna: bool) -> void:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118, 46)
	b.add_theme_font_size_override("font_size", 13)
	if alterna:
		b.toggle_mode = true
		b.toggled.connect(func(v): Entrada.virtual(nombre, v))
	else:
		b.button_down.connect(func(): Entrada.virtual(nombre, true))
		b.button_up.connect(func(): Entrada.virtual(nombre, false))
	padre.add_child(b)
	_virtuales[nombre] = b


## Una camara 3D dentro de la consola: [camara, rotulo, contenedor].
## grande: ocupa todo el lugar que haya (la vista del operador del centro).
func _camara(padre: Control, grande: bool = false) -> Array:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(400, 225)
	if grande:
		cont.custom_minimum_size = Vector2(480, 270)
		cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cont.size_flags_vertical = Control.SIZE_EXPAND_FILL
	padre.add_child(cont)
	var sv := SubViewport.new()
	sv.size = Vector2i(400, 225)
	sv.msaa_3d = Viewport.MSAA_2X
	sv.world_3d = get_tree().root.world_3d
	cont.add_child(sv)
	var cam := Camera3D.new()
	cam.near = 0.5
	cam.far = 30000.0
	sv.add_child(cam)
	var t := Label.new()
	t.theme_type_variation = "Telemetria"
	t.add_theme_font_size_override("font_size", 13)
	t.add_theme_constant_override("outline_size", 4)
	t.position = Vector2(6, 4)
	cont.add_child(t)
	return [cam, t, cont]


func _actualizar_estado() -> void:
	var l = mundo.lanzador
	var b = l.buscador
	_titulo.text = "%s   t = %.0f s" % [str(mundo.escenario.get("nombre", "")), mundo.tiempo]
	if get_tree().paused:
		_titulo.text += "   [PAUSA]"
	_condiciones.text = "%s. Visibilidad ~%.1f km. Operador: %s" % [mundo.descripcion_condiciones(),
			minf(mundo.cielo.visibilidad_m(), 99000.0) / 1000.0, mundo.operador if mundo.operador != "" else "-"]

	_encender("TUBO", "cargado" if l.tubo_cargado else "vacio / recargando", VERDE if l.tubo_cargado else AMBAR)
	_encender("TAPA", "retirada" if l.tapa_abierta else "puesta", VERDE if l.tapa_abierta else APAGADO)
	if l.bcu_activa:
		_encender("FUENTE", "lista" if l.bcu_lista else "preparando", VERDE if l.bcu_lista else AMBAR)
	else:
		_encender("FUENTE", "apagada", APAGADO)
	_encender("BUSCADOR", "encendido" if b.activo else "apagado", AMBAR if b.activo else APAGADO)
	_encender("SELECTOR", "encuentro" if b.modo_encuentro else "persecucion", Color(0.4, 0.55, 0.9))
	var iff: Dictionary = l.ultimo_iff
	if iff.is_empty():
		_encender("IFF", "sin interrogar", APAGADO)
	else:
		var amigo: bool = iff.get("respuesta") == "amigo"
		_encender("IFF", "AMIGO" if amigo else "sin respuesta", Color(0.35, 0.7, 1.0) if amigo else ROJO)
	_encender("MISILES", "%d (lanzados %d)" % [l.misiles_restantes, l.lanzados], VERDE if l.misiles_restantes > 0 else ROJO)
	if Entrada.imu_activa():
		_encender("FACSIMIL", "IMU %.0f Hz" % Entrada.frecuencia_imu, VERDE)
	else:
		_encender("FACSIMIL", "virtual", APAGADO)

	_bcu.value = l.bcu_restante if l.bcu_activa else 0.0
	# Ancho fijo: el visor no salta cuando cambia la cantidad de cifras.
	_lcd_misiles.text = "%2d" % l.misiles_restantes
	_lcd_bcu.text = "%04.1f" % (l.bcu_restante if l.bcu_activa else 0.0)
	_bcu_txt.text = "Fuente (BCU): %.1f s   usadas %d/%d" % [l.bcu_restante if l.bcu_activa else 0.0, l.bcus_usadas, int(Config.num("bcu.por_ejercicio", 4))]

	var cap = b.capturado
	if b.activo and cap != null and is_instance_valid(cap):
		_captura.text = "BLANCO ENGANCHADO\n%s  %.1f km" % [cap.nombre, mundo.vista.origen().distance_to(cap.global_position) / 1000.0]
		_captura_caja.bg_color = Color(0.1, 0.45, 0.15)
	elif b.activo:
		_captura.text = "BUSCANDO  %d%%" % int(b.progreso() * 100.0)
		_captura_caja.bg_color = Color(0.45, 0.32, 0.05)
	else:
		_captura.text = "SIN CAPTURA"
		_captura_caja.bg_color = Color(0.16, 0.18, 0.17)
	_senal.value = b.senal if b.activo else 0.0
	_senal_txt.text = "Senal IR: %.2f x umbral" % (b.senal if b.activo else 0.0)

	var vuelo := ""
	for m in mundo.misiles:
		if is_instance_valid(m) and not m.terminado:
			var obj = m.objetivo
			var d := "-"
			if obj != null and is_instance_valid(obj):
				d = "%.0f m" % m.global_position.distance_to(obj.global_position)
			vuelo = "MISIL EN VUELO  %.1f s  a %s del blanco%s" % [m.t, d, "  (siguiendo bengala)" if m.enganado else ""]
	_misil_txt.text = vuelo

	for n in ["tapa", "g1", "modo"]:
		if _virtuales.has(n):
			(_virtuales[n] as Button).set_pressed_no_signal(Entrada.estado_virtual(n))


## Telescopio: desde el puesto, con mucho zoom, sobre el blanco capturado o
## el mas cercano. Segunda camara: detras del misil si hay uno en vuelo; si
## no, lo mismo que ve el operador en la proyeccion.
func _mover_camaras() -> void:
	var origen: Vector3 = mundo.vista.origen()
	var obj = mundo.lanzador.buscador.capturado
	if obj == null or not is_instance_valid(obj) or obj.es_bengala:
		obj = null
		var dmin := INF
		for bl in mundo.blancos:
			if bl.activo and not bl.terminado:
				var d: float = origen.distance_to(bl.global_position)
				if d < dmin:
					dmin = d
					obj = bl
	if obj == null and mundo.tiempo - _t_ultimo < 20.0:
		# Sin aeronaves en el aire: sigue mirando donde cayo la ultima.
		var dist := origen.distance_to(_ultimo_punto)
		_cam_tele.global_position = origen
		if dist > 1.0:
			_cam_tele.look_at(_ultimo_punto + Vector3.UP * 110.0, Vector3.UP)
		_cam_tele.fov = clampf(rad_to_deg(2.0 * atan(160.0 / maxf(dist, 1.0))), 1.0, 50.0)
		_tele_txt.text = "TELESCOPIO  %s  (lugar del impacto, %.1f km)" % [_nombre_ultimo, dist / 1000.0]
	elif obj != null:
		var p: Vector3 = obj.global_position
		_ultimo_punto = p
		_t_ultimo = mundo.tiempo
		_nombre_ultimo = obj.nombre
		var d: float = origen.distance_to(p)
		_cam_tele.global_position = origen
		if d > 1.0:
			_cam_tele.look_at(p, Vector3.UP)
		_cam_tele.fov = clampf(rad_to_deg(2.0 * atan(obj.longitud * 2.2 / maxf(d, 1.0))), 1.0, 50.0)
		_tele_txt.text = "TELESCOPIO%s  %s (%s)  %.1f km  alt %d m%s" % [" (vision nocturna)" if mundo.cielo.es_noche else "",
				obj.nombre, obj.modelo, d / 1000.0, int(p.y - origen.y), "  EVADIENDO" if obj.evadiendo and obj.vivo else ""]
	else:
		_cam_tele.global_transform = mundo.vista.camara.global_transform
		_tele_txt.text = "TELESCOPIO  sin blancos"

	# Centro: siempre lo mismo que ve el operador en la proyeccion.
	var c: Camera3D = mundo.vista.camara
	_cam_2.global_transform = c.global_transform
	_cam_2.fov = c.fov
	_cam2_txt.text = "VISTA DEL OPERADOR"

	# Recuadro: detras del misil mientras vuela.
	var misil = null
	for m in mundo.misiles:
		if is_instance_valid(m) and not m.terminado:
			misil = m
	_cont_misil.visible = misil != null
	if misil != null:
		var v: Vector3 = misil.velocidad
		var dir := v.normalized() if v.length() > 1.0 else Vector3.FORWARD
		_cam_misil.global_position = misil.global_position - dir * 22.0 + Vector3.UP * 3.0
		_cam_misil.look_at(misil.global_position + dir * 60.0, Vector3.UP)
		_cam_misil.fov = 45.0
		_cam_misil_txt.text = "CAMARA DEL MISIL  %.1f s" % misil.t


## La mira colimadora sobre la vista del operador de la consola: el
## instructor ve donde apunta el tubo, con el circulo del campo del buscador
## y la luz de captura, igual que en la proyeccion.
class MiraConsola extends Control:
	var consola

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var m = consola.mundo
		if m == null or not is_instance_valid(m) or m.vista == null or consola._cam_2 == null:
			return
		var cam: Camera3D = consola._cam_2
		var origen: Vector3 = m.vista.origen()
		var direccion: Vector3 = m.vista.direccion()
		var punto: Vector3 = origen + direccion * 1000.0
		if cam.is_position_behind(punto):
			return
		var c := cam.unproject_position(punto)
		# Radio del campo del buscador en pixeles de esta vista.
		var borde: Vector3 = origen + direccion.rotated(cam.global_transform.basis.y.normalized(),
				deg_to_rad(Config.num("buscador.campo_deg", 1.5))) * 1000.0
		var r := maxf(cam.unproject_position(borde).distance_to(c), 6.0)
		var col := Color(1.6, 0.7, 0.2)
		draw_arc(c, r, 0.0, TAU, 40, col, 2.0, true)
		for i in 4:
			var d := Vector2.from_angle(i * PI * 0.5)
			draw_line(c + d * (r + 5.0), c + d * (r + 18.0), col, 2.0, true)
		var b = m.lanzador.buscador
		if b.activo and b.capturado != null:
			draw_circle(c + Vector2(r + 20.0, r + 20.0) * 0.72, 6.0, Color(0.4, 1.8, 0.5))


func _al_evento(e: Dictionary) -> void:
	var tipo: String = e["tipo"]
	if tipo in ["deteccion", "buscador", "bcu_lista"]:
		return
	var datos := ""
	if e.has("distancia_m"):
		datos = "  %.1f km" % (float(e["distancia_m"]) / 1000.0)
	_registro.append_text("[color=%s][%6.1f] %s %s%s[/color]\n" % [_color_evento(tipo), float(e["t"]), tipo.replace("_", " ").to_upper(), str(e.get("detalle", "")), datos])


## El mismo color para un tipo de evento en el registro en vivo y en el
## repaso de resultados.
func _color_evento(tipo: String) -> String:
	match tipo:
		"error":
			return "#ff6b5e"
		"captura", "derribado", "iff_respuesta":
			return "#6fe07f"
		"lanzamiento", "misil", "misil_enganado", "bengalas", "evasion":
			return "#ffb347"
		"aparicion":
			return "#8fc8ff"
	return "#b8c8b8"


# ------------------------------------------------------------ resultados ---

func mostrar_resultados(r: Dictionary) -> void:
	pagina = "resultados"
	mundo = null
	var vb := _pagina("Resultado")
	var texto := RichTextLabel.new()
	texto.bbcode_enabled = true
	texto.fit_content = true
	texto.custom_minimum_size = Vector2(900, 0)
	texto.text = _texto_resultado(r)
	vb.add_child(texto)
	vb.add_child(_seccion("Repaso del ejercicio"))
	_construir_repaso(vb, r.get("eventos", []))
	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 10)
	vb.add_child(botones)
	botones.add_child(_boton("Repetir", func(): repetir.emit()))
	if not _desde_generador.is_empty():
		var base := _desde_generador
		botones.add_child(_boton("Volver al generador", func(): mostrar_generador(base)))
	botones.add_child(_boton("Menu", func(): mostrar_menu(_escenarios, _opciones_previas, _operador, _puesto)))
	botones.add_child(_boton("Salir", func(): salir.emit()))


func _texto_resultado(r: Dictionary) -> String:
	var s := PackedStringArray()
	var color := "#6f6" if r["aprobado"] else "#f66"
	s.append("[b]%s[/b]   operador: %s" % [r["escenario"], r["operador"] if r["operador"] != "" else "-"])
	if r.has("condiciones"):
		s.append("[color=#aaa]%s[/color]" % r["condiciones"])
	s.append("[font_size=28][color=%s]%d / 100  %s[/color][/font_size]" % [color, r["puntaje"],
			"APROBADO" if r["aprobado"] else "NO APROBADO"])
	if str(r.get("motivo_no_aprobado", "")) != "":
		s.append("[color=#f99]Motivo: %s[/color]" % r["motivo_no_aprobado"])
	s.append("Lanzamientos %d - impactos %d - fuentes usadas %d - duracion %.0f s%s" % [r["lanzamientos"], r["impactos"],
			r["fuentes_usadas"], r["duracion_s"],
			"" if r["tiempo_reaccion_s"] == null else " - reaccion %.1f s" % r["tiempo_reaccion_s"]])
	s.append("")
	s.append("[b]Aeronaves[/b]")
	for b in r["blancos"]:
		var det := "no detectada" if b["deteccion_s"] == null else "detectada a los %.1f s" % b["deteccion_s"]
		var res: String = "salio del area" if b["amigo"] and b["resultado"] == "escapado" else b["resultado"]
		s.append("  - %s [%s] (%s): [b]%s[/b], %s, IFF %s" % [b["nombre"], str(b.get("modelo", "")), "amigo" if b["amigo"] else "enemigo",
				res, det, str(b["iff"]).replace("_", " ")])
	s.append("")
	if r["errores"].is_empty():
		s.append("[color=#6f6]Sin errores de procedimiento[/color]")
	else:
		s.append("[b]Errores[/b]")
		for e in r["errores"]:
			s.append("  - [%s] %s  (t = %.1f s)" % [e["gravedad"], e["texto"], e["t"]])
	if str(r.get("archivo_resultado", "")) != "":
		s.append("")
		s.append("[color=#999]Guardado en %s[/color]" % r["archivo_resultado"])
	return "\n".join(s)


## Lista de todo lo que paso, en orden, para recorrer paso a paso: sirve para
## el repaso del instructor con el operador despues del ejercicio.
func _construir_repaso(padre: Control, eventos: Array) -> void:
	_repaso_eventos = eventos
	_repaso_indice = 0
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 14)
	fila.custom_minimum_size = Vector2(0, 260)
	padre.add_child(fila)

	_repaso_lista = ItemList.new()
	_repaso_lista.custom_minimum_size = Vector2(380, 0)
	_repaso_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_repaso_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for e in _repaso_eventos:
		_repaso_lista.add_item("[%6.1f]  %s  %s" % [float(e["t"]), str(e["tipo"]).replace("_", " ").to_upper(), str(e.get("detalle", ""))])
	_repaso_lista.item_selected.connect(_ir_a_paso)
	fila.add_child(_repaso_lista)

	var der := VBoxContainer.new()
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	der.add_theme_constant_override("separation", 8)
	fila.add_child(der)
	_repaso_paso = _seccion("")
	der.add_child(_repaso_paso)
	_repaso_detalle = RichTextLabel.new()
	_repaso_detalle.bbcode_enabled = true
	_repaso_detalle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	der.add_child(_repaso_detalle)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	der.add_child(nav)
	nav.add_child(_boton("< Anterior", func(): _mover_paso(-1)))
	nav.add_child(_boton("Siguiente >", func(): _mover_paso(1)))

	if _repaso_eventos.is_empty():
		_repaso_paso.text = "Sin eventos registrados."
		return
	_repaso_lista.select(0)
	_ir_a_paso(0)


func _mover_paso(delta: int) -> void:
	if _repaso_eventos.is_empty():
		return
	_ir_a_paso(clampi(_repaso_indice + delta, 0, _repaso_eventos.size() - 1))


func _ir_a_paso(i: int) -> void:
	_repaso_indice = i
	_repaso_lista.select(i)
	_repaso_lista.ensure_current_is_visible()
	var e: Dictionary = _repaso_eventos[i]
	var tipo: String = e["tipo"]
	_repaso_paso.text = "Paso %d / %d" % [i + 1, _repaso_eventos.size()]
	var extras := PackedStringArray()
	for k in e.keys():
		if k in ["t", "tipo", "detalle"]:
			continue
		extras.append("%s: %s" % [k, str(e[k])])
	var texto := "[font_size=22][color=%s][%.1f s] %s[/color][/font_size]" % [_color_evento(tipo), float(e["t"]), tipo.replace("_", " ").to_upper()]
	if str(e.get("detalle", "")) != "":
		texto += "\n%s" % str(e["detalle"])
	if not extras.is_empty():
		texto += "\n[color=#999]%s[/color]" % ", ".join(extras)
	_repaso_detalle.text = texto


# --------------------------------------------------------------- piezas ---

func _pagina(titulo: String) -> VBoxContainer:
	for k in _raiz.get_children():
		k.queue_free()
	_estado_facsimil = null
	var fondo := ColorRect.new()
	fondo.color = Color(0.07, 0.09, 0.08)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.add_child(fondo)
	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 24)
	_raiz.add_child(margen)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margen.add_child(vb)
	var t := Label.new()
	t.text = titulo
	t.theme_type_variation = "Encabezado"
	t.add_theme_font_size_override("font_size", 30)
	vb.add_child(t)
	return vb


func _etiqueta(texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	return l


func _seccion(texto: String) -> Label:
	var l := _etiqueta(texto)
	l.theme_type_variation = "Seccion"
	return l


func _boton(texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(120, 38)
	b.pressed.connect(accion)
	return b


func _opcion(padre: Control, titulo: String, items: Array, actual: String, primera: String) -> OptionButton:
	padre.add_child(_etiqueta(titulo))
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(280, 0)
	var ids := []
	if primera != "":
		o.add_item(primera)
		ids.append("")
	for it in items:
		o.add_item(str(it[1]))
		ids.append(str(it[0]))
	o.set_meta("ids", ids)
	var i: int = ids.find(actual)
	o.select(maxi(i, 0))
	padre.add_child(o)
	return o


func _valor(o: OptionButton) -> String:
	var ids: Array = o.get_meta("ids")
	return str(ids[o.selected]) if o.selected >= 0 and o.selected < ids.size() else ""


## Las teclas que llegan con la consola en primer plano.
func _reenviar(evento: InputEvent) -> void:
	if not (evento is InputEventKey):
		return
	var k := evento as InputEventKey
	if k.pressed and not k.echo and k.physical_keycode == KEY_F11:
		mode = Window.MODE_WINDOWED if mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	if pagina != "ejercicio" or mundo == null or not is_instance_valid(mundo):
		return
	if Entrada.procesar(k):
		set_input_as_handled()
	elif k.pressed and not k.echo and mundo.tecla(k.physical_keycode):
		set_input_as_handled()
