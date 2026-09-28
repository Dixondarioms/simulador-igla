extends Node
## Lo que hace el operador con el facsimil, venga de donde venga.
##
## El facsimil (ESP32 + IMU + botones) manda por USB serial; el puente
## (hardware/puente_serial.py) lo reenvia por UDP a este puerto:
##   {"q":[w,x,y,z]}                           orientacion de la IMU, ~100 Hz
##   {"b":{"tapa":1,"bcu":0,"iff":0,"g1":0,"g2":0,"modo":0}}   los controles
##   {"cal":[sis,giro,acel,mag]}               calibracion interna del BNO
## Y de vuelta, al puerto + 1: {"tono":1,"luz":1,"vib":0}.
##
## Sin facsimil, raton y teclado hacen de lanzador, para practicar y
## desarrollar sin hardware:
##   T tapa - B fuente (BCU) - F IFF - N selector de modo
##   boton derecho o Espacio = gatillo 1a etapa; izquierdo o Intro = 2a etapa
## Y en la consola del instructor hay botones que hacen de lanzador
## (virtual()). Todas las fuentes se suman: la tecla sirve de respaldo
## aunque el facsimil este conectado.

signal boton(nombre: String, apretado: bool)

const PUERTO := 47900
const BOTONES := ["tapa", "bcu", "iff", "g1", "g2", "modo"]

var frecuencia_imu := 0.0
var calibracion_imu: Array = []

var _udp := PacketPeerUDP.new()
var _retorno := PacketPeerUDP.new()
var _hw := {}
var _teclado := {}
var _raton := {}
var _virtual := {}
var _estado := {}
var _q := Quaternion.IDENTITY
var _t_paquete := -100000
var _t_imu := -100000
var _paquetes_imu := 0
var _t_medida := 0
var _ultimo_retorno := ""
var _t_retorno := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BOTONES:
		_hw[b] = false
		_teclado[b] = false
		_raton[b] = false
		_virtual[b] = false
		_estado[b] = false
	var puerto := PUERTO
	var texto := OS.get_environment("IGLA_PUERTO")
	if texto.is_valid_int():
		puerto = int(texto)
	if _udp.bind(puerto, "127.0.0.1") != OK:
		push_warning("Entrada: no se pudo abrir el puerto UDP %d; solo raton y teclado" % puerto)
	_retorno.set_dest_address("127.0.0.1", puerto + 1)


func _process(_delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		_leer(_udp.get_packet().get_string_from_utf8())
	var ahora := Time.get_ticks_msec()
	if ahora - _t_medida >= 1000:
		frecuencia_imu = _paquetes_imu * 1000.0 / float(ahora - _t_medida)
		_paquetes_imu = 0
		_t_medida = ahora
	# Sin latido del facsimil, sus botones se sueltan: un cable que se
	# desenchufa con el gatillo apretado no debe dejarlo apretado para siempre.
	if not hardware_conectado():
		for b in BOTONES:
			_hw[b] = false
	_combinar()


func _leer(texto: String) -> void:
	var dato: Variant = JSON.parse_string(texto)
	if typeof(dato) != TYPE_DICTIONARY:
		return
	_t_paquete = Time.get_ticks_msec()
	var q: Variant = dato.get("q")
	if q is Array and q.size() == 4:
		var nueva := Quaternion(float(q[1]), float(q[2]), float(q[3]), float(q[0]))
		if nueva.length() > 0.5:
			_q = nueva.normalized()
			_t_imu = _t_paquete
			_paquetes_imu += 1
	var b: Variant = dato.get("b")
	if b is Dictionary:
		for k in b:
			if _hw.has(k):
				_hw[k] = float(b[k]) != 0.0
	var cal: Variant = dato.get("cal")
	if cal is Array:
		calibracion_imu = cal


func hardware_conectado() -> bool:
	return Time.get_ticks_msec() - _t_paquete < 1500


func imu_activa() -> bool:
	return Time.get_ticks_msec() - _t_imu < 500


func apretado(nombre: String) -> bool:
	return bool(_estado.get(nombre, false))


## Hacia donde apunta el tubo, en ejes de Godot (y arriba, -z al frente).
## El BNO da su orientacion con z hacia arriba; eje_tubo dice que eje del
## sensor va a lo largo del tubo, hacia la boca.
func direccion_imu() -> Vector3:
	var e: Variant = Config.valor("imu.eje_tubo", [1, 0, 0])
	var eje := Vector3(float(e[0]), float(e[1]), float(e[2])).normalized()
	var d := _q * eje
	var g := Vector3(d.x, d.z, -d.y)
	if Config.si("imu.invertir_yaw"):
		g.x = -g.x
	if Config.si("imu.invertir_pitch"):
		g.y = -g.y
	return g.normalized()


## Para el piloto automatico y las pruebas: aprieta o suelta como si fuera
## el teclado.
func simular(nombre: String, valor: bool) -> void:
	_teclado[nombre] = valor
	_combinar()


## Un tubo nuevo viene con la tapa puesta: la tecla T vuelve a "puesta".
func reiniciar_tecla(nombre: String) -> void:
	_teclado[nombre] = false
	_virtual[nombre] = false
	_combinar()


func enviar_retorno(d: Dictionary) -> void:
	var texto := JSON.stringify(d)
	var ahora := Time.get_ticks_msec()
	if texto == _ultimo_retorno and ahora - _t_retorno < 500:
		return
	_ultimo_retorno = texto
	_t_retorno = ahora
	_retorno.put_packet(texto.to_utf8_buffer())


## Los botones del lanzador virtual de la consola.
func virtual(nombre: String, valor: bool) -> void:
	_virtual[nombre] = valor
	_combinar()


func estado_virtual(nombre: String) -> bool:
	return bool(_virtual.get(nombre, false))


func _unhandled_input(evento: InputEvent) -> void:
	procesar(evento)


## Una tecla o boton del raton, venga de la ventana que venga (la consola
## reenvia aqui sus teclas). Devuelve true si era un control del lanzador.
func procesar(evento: InputEvent) -> bool:
	if evento is InputEventKey:
		var k := evento as InputEventKey
		if k.echo:
			return false
		match k.physical_keycode:
			KEY_T:
				if k.pressed:
					_teclado["tapa"] = not _teclado["tapa"]
			KEY_B:
				_teclado["bcu"] = k.pressed
			KEY_F:
				_teclado["iff"] = k.pressed
			KEY_N:
				if k.pressed:
					_teclado["modo"] = not _teclado["modo"]
			KEY_SPACE:
				_teclado["g1"] = k.pressed
			KEY_ENTER, KEY_KP_ENTER:
				_teclado["g2"] = k.pressed
			_:
				return false
	elif evento is InputEventMouseButton:
		var m := evento as InputEventMouseButton
		match m.button_index:
			MOUSE_BUTTON_RIGHT:
				_raton["g1"] = m.pressed
			MOUSE_BUTTON_LEFT:
				_raton["g2"] = m.pressed
			_:
				return false
	else:
		return false
	_combinar()
	return true


func _combinar() -> void:
	for b in BOTONES:
		var v: bool = _hw[b] or _teclado[b] or _raton[b] or _virtual[b]
		if v != _estado[b]:
			_estado[b] = v
			boton.emit(b, v)
