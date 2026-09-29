extends Node
## Los sonidos del lanzador, fabricados aqui mismo con ondas: el tono del
## buscador (lo que el operador escucha para saber que tiene el blanco), la
## respuesta del IFF, el arranque de la fuente, el lanzamiento, las
## explosiones lejanas y el motor de las aeronaves en vuelo. No hace falta
## ningun archivo de audio.
##
## El tono continuo se pide cambiando frecuencia/volumen/pulsos/ruido; los
## sonidos sueltos se piden por nombre con reproducir().

const MUESTREO := 22050.0

var frecuencia := 800.0
var volumen := 0.0
var pulsos := 0.0         # Hz de la modulacion; 0 = tono continuo
var ruido := 0.0          # soplido de fondo del buscador encendido

var _tono: AudioStreamPlayer
var _gen: AudioStreamGeneratorPlayback
var _fase := 0.0
var _fase_mod := 0.0
var _vol := 0.0
var _ruido_f := 0.0
var _rng := RandomNumberGenerator.new()
# Se fabrican una sola vez por sesion: las explosiones son varios segundos de
# muestras calculadas en GDScript.
static var _sonidos := {}
var _reproductores: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MUESTREO
	gen.buffer_length = 0.08
	_tono = AudioStreamPlayer.new()
	_tono.stream = gen
	add_child(_tono)
	_tono.play()
	_gen = _tono.get_stream_playback() as AudioStreamGeneratorPlayback
	for i in 6:
		var r := AudioStreamPlayer.new()
		add_child(r)
		_reproductores.append(r)
	if _sonidos.is_empty():
		_fabricar()


func _process(_delta: float) -> void:
	if _gen == null:
		return
	var n := _gen.get_frames_available()
	var paso := TAU * frecuencia / MUESTREO
	var paso_mod := TAU * pulsos / MUESTREO
	for i in n:
		_vol = lerpf(_vol, volumen, 0.003)
		_fase = fmod(_fase + paso, TAU)
		var s := sin(_fase)
		if pulsos > 0.0:
			_fase_mod = fmod(_fase_mod + paso_mod, TAU)
			s *= clampf(sin(_fase_mod) * 4.0 + 0.5, 0.0, 1.0)
		_ruido_f += 0.15 * (_rng.randf_range(-1.0, 1.0) - _ruido_f)
		var m := s * _vol + _ruido_f * ruido
		_gen.push_frame(Vector2(m, m))


func callar() -> void:
	volumen = 0.0
	ruido = 0.0


## retardo: para las explosiones lejanas, que se oyen distancia/340 s tarde.
func reproducir(nombre: String, retardo: float = 0.0, volumen_db: float = 0.0) -> void:
	if retardo > 0.0:
		get_tree().create_timer(retardo).timeout.connect(reproducir.bind(nombre, 0.0, volumen_db))
		return
	var s: AudioStream = _sonidos.get(nombre)
	if s == null:
		return
	var libre := _reproductores[0]
	for r in _reproductores:
		if not r.playing:
			libre = r
			break
	libre.stream = s
	libre.volume_db = volumen_db
	libre.play()


func _fabricar() -> void:
	var clic := _ruido_env(0.025, 0.001, 0.02, 0.6, 0.5)
	_sonidos["clic"] = _wav(clic)
	_sonidos["bcu"] = _wav(_mezcla(_mezcla(clic, _barrido(180.0, 900.0, 1.6, 0.18)),
			_ruido_env(1.4, 0.05, 1.3, 0.3, 0.12)))
	_sonidos["listo"] = _wav(_pitidos(950.0, 0.09, 0.07, 2, 0.25))
	_sonidos["iff_interroga"] = _wav(_pitidos(1000.0, 0.07, 0.0, 1, 0.25))
	_sonidos["iff_amigo"] = _wav(_pitidos(1500.0, 0.12, 0.08, 3, 0.4))
	_sonidos["iff_sin"] = _wav(_pitidos(420.0, 0.45, 0.0, 1, 0.3))
	_sonidos["error"] = _wav(_cuadrada(180.0, 0.35, 0.25))
	_sonidos["agotada"] = _wav(_barrido(900.0, 180.0, 1.0, 0.2))
	_sonidos["radar_nuevo"] = _wav(_pitidos(1800.0, 0.05, 0.05, 2, 0.18))
	_sonidos["lanzamiento"] = _wav(_normalizar(_lanzamiento(), 0.95))
	_sonidos["explosion_cercana"] = _wav(_normalizar(_explosion(false), 0.97))
	_sonidos["explosion_lejana"] = _wav(_normalizar(_explosion(true), 0.97))
	_sonidos["explosion"] = _sonidos["explosion_lejana"]
	_sonidos["motor_helicoptero"] = _wav_loop(_normalizar(_motor_helicoptero(), 0.8))
	_sonidos["motor_avion"] = _wav_loop(_normalizar(_motor_avion(), 0.8))
	_cargar_propios()


## El AudioStream ya fabricado (o cargado de sonidos/), para que otros nodos
## (las aeronaves) lo pongan en su propio AudioStreamPlayer.
func stream(nombre: String) -> AudioStream:
	return _sonidos.get(nombre)


## Si en sonidos/ hay un archivo con el mismo nombre (explosion_cercana.ogg,
## explosion_lejana.wav, lanzamiento.mp3...) se usa ese en vez del fabricado.
func _cargar_propios() -> void:
	var dir := DirAccess.open("res://sonidos")
	if dir == null:
		return
	for a in dir.get_files():
		var nombre := a.get_basename()
		var ext := a.get_extension().to_lower()
		var ruta := ProjectSettings.globalize_path("res://sonidos".path_join(a))
		var s: AudioStream = null
		match ext:
			"ogg":
				s = AudioStreamOggVorbis.load_from_file(ruta)
			"mp3":
				s = AudioStreamMP3.load_from_file(ruta)
			"wav":
				s = AudioStreamWAV.load_from_file(ruta)
		if s != null:
			if nombre in ["motor_helicoptero", "motor_avion"]:
				if s is AudioStreamWAV:
					(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				else:
					s.set("loop", true)
			_sonidos[nombre] = s
			print("sonido propio: ", a)


## El estampido de la cabeza de guerra. De cerca: chasquido seco, golpe
## grave y retumbo. De lejos el aire se come los agudos: queda un "bum"
## sordo con una cola larga que rueda (el eco en el terreno).
func _explosion(lejos: bool) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	if not lejos:
		m = _ruido_env(0.06, 0.0005, 0.04, 0.95, 1.0)
	m = _mezcla(m, _golpe(90.0 if not lejos else 60.0, 30.0, 0.7, 1.0))
	m = _mezcla(m, _ruido_env(1.8, 0.004, 1.2, 0.12 if not lejos else 0.05, 0.9))
	var cola := _ruido_env(5.5 if lejos else 4.0, 0.15, 4.5 if lejos else 3.0, 0.025, 0.7)
	for i in cola.size():
		var t := i / MUESTREO
		cola[i] *= 0.65 + 0.35 * sin(TAU * 0.8 * t + sin(TAU * 0.23 * t) * 2.0)
	return _mezcla(m, cola)


## Salida del tubo: el golpe de la carga de eyeccion y, un instante
## despues, el rugido del motor que se aleja.
func _lanzamiento() -> PackedFloat32Array:
	var m := _mezcla(_ruido_env(0.05, 0.0005, 0.04, 0.9, 0.8), _golpe(140.0, 60.0, 0.18, 0.9))
	var motor := _ruido_env(2.6, 0.08, 2.0, 0.35, 0.8)
	var retardo := PackedFloat32Array()
	retardo.resize(int(0.3 * MUESTREO))
	retardo.append_array(motor)
	return _mezcla(m, _mezcla(retardo, _ruido_env(2.9, 0.3, 2.4, 0.05, 0.6)))


## Rotor y motor de un helicoptero, en loop: el "wop wop" grave de las aspas
## (11 Hz, como un bimotor de 2 palas) modula un zumbido de turbina. Sin
## ataque ni caida, para que no chasquee al repetirse.
func _motor_helicoptero() -> PackedFloat32Array:
	var n := int(2.0 * MUESTREO)
	var m := PackedFloat32Array()
	m.resize(n)
	var zumbido := 0.0
	for i in n:
		var t := float(i) / MUESTREO
		var pala := 0.55 + 0.45 * sin(TAU * 11.0 * t)
		zumbido += 0.08 * (_rng.randf_range(-1.0, 1.0) - zumbido)
		var motor := sin(TAU * 95.0 * t) * 0.3 + zumbido * 0.55
		m[i] = motor * pala
	return m


## Turbina de un avion, en loop: silbido agudo mas ruido de fondo, sin las
## pulsaciones del rotor.
func _motor_avion() -> PackedFloat32Array:
	var n := int(2.0 * MUESTREO)
	var m := PackedFloat32Array()
	m.resize(n)
	var silbido := 0.0
	for i in n:
		var t := float(i) / MUESTREO
		silbido += 0.02 * (_rng.randf_range(-1.0, 1.0) - silbido)
		m[i] = sin(TAU * 210.0 * t) * 0.2 + sin(TAU * 420.0 * t) * 0.09 + silbido * 0.85
	return m


func _wav_loop(m: PackedFloat32Array) -> AudioStreamWAV:
	var w := _wav(m)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = m.size() - 1
	return w


## Un golpe grave: una senoide que baja de tono y se apaga.
func _golpe(f0: float, f1: float, dur: float, vol: float) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	var n := int(dur * MUESTREO)
	var fase := 0.0
	for i in n:
		var k := float(i) / n
		fase += TAU * lerpf(f0, f1, sqrt(k)) / MUESTREO
		m.append(sin(fase) * vol * exp(-k * 5.0) * minf(1.0, i / 40.0))
	return m


func _normalizar(m: PackedFloat32Array, pico: float) -> PackedFloat32Array:
	var mx := 0.0001
	for v in m:
		mx = maxf(mx, absf(v))
	var k := pico / mx
	for i in m.size():
		m[i] *= k
	return m


## Una explosion a `distancia` metros: la version cercana o la lejana, con
## el volumen que corresponde y el retardo del sonido (340 m/s).
func explosion(distancia: float) -> void:
	var db := clampf(-20.0 * log(maxf(distancia, 150.0) / 150.0) / log(10.0) * 0.4, -11.0, 0.0)
	db += Config.num("sonido.volumen_explosion_db", 0.0)
	var retardo := distancia / 340.0 if Config.si("sonido.retardo_realista", true) else 0.0
	reproducir("explosion_lejana" if distancia > 1200.0 else "explosion_cercana", retardo, db)


func _wav(m: PackedFloat32Array) -> AudioStreamWAV:
	var datos := PackedByteArray()
	datos.resize(m.size() * 2)
	for i in m.size():
		datos.encode_s16(i * 2, int(clampf(m[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(MUESTREO)
	w.stereo = false
	w.data = datos
	return w


func _pitidos(frec: float, dur: float, silencio: float, veces: int, vol: float) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	var n_on := int(dur * MUESTREO)
	var n_off := int(silencio * MUESTREO)
	for v in veces:
		for i in n_on:
			var env := minf(1.0, minf(i, n_on - i) / 80.0)
			m.append(sin(TAU * frec * i / MUESTREO) * vol * env)
		for i in n_off:
			m.append(0.0)
	return m


func _cuadrada(frec: float, dur: float, vol: float) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	var n := int(dur * MUESTREO)
	for i in n:
		var env := minf(1.0, minf(i, n - i) / 100.0)
		m.append(signf(sin(TAU * frec * i / MUESTREO)) * vol * env)
	return m


func _barrido(f0: float, f1: float, dur: float, vol: float) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	var n := int(dur * MUESTREO)
	var fase := 0.0
	for i in n:
		var k := float(i) / n
		fase += TAU * lerpf(f0, f1, k) / MUESTREO
		var env := minf(1.0, minf(i, n - i) / 400.0)
		m.append(sin(fase) * vol * env)
	return m


## Ruido pasado por un filtro de un polo: corte cerca de 0 = retumbo sordo,
## cerca de 1 = siseo.
func _ruido_env(dur: float, ataque: float, caida: float, corte: float, vol: float) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	var n := int(dur * MUESTREO)
	var y := 0.0
	for i in n:
		var t := i / MUESTREO
		var env := minf(1.0, t / maxf(ataque, 0.0001)) * exp(-maxf(t - ataque, 0.0) / maxf(caida * 0.35, 0.001))
		y += corte * (_rng.randf_range(-1.0, 1.0) - y)
		m.append(y * vol * env * (1.0 / sqrt(maxf(corte, 0.02))) * 0.5)
	return m


func _mezcla(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var m := a.duplicate()
	if b.size() > m.size():
		var viejo := m.size()
		m.resize(b.size())
		for i in range(viejo, m.size()):
			m[i] = 0.0
	for i in b.size():
		m[i] += b[i]
	return m
