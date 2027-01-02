class_name CarExhaust
extends GPUParticles3D
## Дым из выхлопной трубы. На холостых почти не виден, а чем сильнее ревёт мотор под газом, тем дым
## гуще и чернее. Машина добавляет этот узел сама, место трубы задаёт exhaust в её CarSpecs.

const IDLE := Color(0.5, 0.5, 0.52, 0.16)
const HARD := Color(0.035, 0.033, 0.03, 0.85)

var _car: Car
var _load := 0.0


func _ready() -> void:
	_car = get_parent()
	position = _car.specs.exhaust
	process_material = process_material.duplicate()


func _process(delta: float) -> void:
	emitting = _car.is_running()
	if not emitting:
		_load = 0.0
		return
	var roar := clampf(_car.rpm / _car.specs.shift_rpm, 0.0, 1.0) * _car.throttle
	var tired := 1.0 - _car.damage.health if _car.damage else 0.0  # разбитый мотор дымит и без газа
	_load = lerpf(_load, clampf(roar * 1.15 + tired * 0.3, 0.0, 1.0), 1.0 - exp(-7.0 * delta))
	amount_ratio = lerpf(0.12, 1.0, _load)
	var motion: ParticleProcessMaterial = process_material
	motion.color = IDLE.lerp(HARD, smoothstep(0.08, 0.7, _load))
	motion.initial_velocity_min = lerpf(0.5, 2.2, _load)
	motion.initial_velocity_max = lerpf(0.9, 3.6, _load)
