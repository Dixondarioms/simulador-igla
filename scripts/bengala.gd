extends Node3D
## Una bengala senuelo: mucho mas caliente que el avion que la suelta, cae,
## frena en el aire y se apaga en pocos segundos. Si el misil la toma por el
## blanco, se va detras de ella.
##
## Tiene los mismos campos que el buscador y el misil miran en un blanco
## (activo, vivo, terminado, velocidad, firma_hacia...).

const Estela := preload("res://scripts/estela.gd")

var mundo
var velocidad := Vector3.ZERO
var nombre := "bengala"
var amigo := false
var es_bengala := true
var activo := true
var vivo := true
var terminado := false

var _t := 0.0
var _vida := 4.0
var _firma := 2.5
var _estela
var _bola: MeshInstance3D


func _ready() -> void:
	_vida = Config.num("bengala.vida_s", 4.0)
	_firma = Config.num("bengala.firma", 2.5)
	var esfera := SphereMesh.new()
	esfera.radius = 0.5
	esfera.height = 1.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.95, 0.8)
	_bola = MeshInstance3D.new()
	_bola.mesh = esfera
	_bola.material_override = m
	_bola.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bola)
	_estela = Estela.new()
	_estela.color = Color(0.95, 0.95, 0.95, 0.6)
	_estela.vida = 5.0
	_estela.ancho0 = 0.5
	_estela.ancho1 = 4.0
	_estela.paso = 2.0
	mundo.add_child.call_deferred(_estela)


func _physics_process(dt: float) -> void:
	if terminado:
		return
	_t += dt
	velocidad.y -= 9.8 * dt
	velocidad *= 1.0 - 1.2 * dt
	position += velocidad * dt
	_estela.agregar(global_position)
	_bola.scale = Vector3.ONE * maxf(1.0 - _t / _vida, 0.05) * 1.5
	if _t >= _vida:
		terminado = true
		vivo = false
		_estela.emitiendo = false
		queue_free()


func firma_hacia(_punto: Vector3) -> float:
	if terminado:
		return 0.0
	return _firma * (1.0 - _t / _vida)
