extends Node
## Los sonidos del lanzador, fabricados aqui mismo con ondas: el tono del
## buscador (lo que el operador escucha para saber que tiene el blanco), la
## respuesta del IFF, el arranque de la fuente, el lanzamiento y las
## explosiones lejanas. No hace falta ningun archivo de audio.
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
var _sonidos := {}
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
	var s: AudioStreamWAV = _sonidos.get(nombre)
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
	_sonidos["lanzamiento"] = _wav(_mezcla(_ruido_env(0.25, 0.002, 0.2, 0.5, 0.9),
			_ruido_env(2.2, 0.25, 1.9, 0.25, 0.6)))
	_sonidos["explosion"] = _wav(_ruido_env(2.5, 0.01, 2.4, 0.06, 1.0))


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
